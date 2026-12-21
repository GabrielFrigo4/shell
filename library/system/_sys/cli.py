# ----------------------------------------------------------------
# Module: Internal CLI Dispatcher for System Shell Wrappers
# ----------------------------------------------------------------
"""Subcommand entrypoint bridging thin `library/system/*.sh` wrappers to `_sys`."""

from __future__ import annotations

__lazy_modules__ = [
    "_sys.firewall",
    "_sys.lifecycle",
    "_sys.network",
    "_sys.packages",
    "_sys.restore",
    "_sys.tools",
    "_sys.wifi",
]

import os
import shlex
import sys

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(newline="\n")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(newline="\n")

import _compat

from . import firewall, lifecycle, network, packages, restore, tools, wifi


def _strip_sep(args: list[str]) -> list[str]:
    """Remove a single leading `"--"` separator from ARGS when present.

    Args:
        args: Raw argument slice following group and subcommand tokens.

    Returns:
        Argument list without the leading `"--"`.
    """
    if args and args[0] == "--":
        return args[1:]
    return args


def _arg(args: list[str], index: int, default: str = "") -> str:
    """Return `args[index]` when in range, otherwise DEFAULT.

    Args:
        args: Positional argument list.
        index: Zero-based index.
        default: Fallback string when out of bounds.

    Returns:
        Selected argument string or DEFAULT.
    """
    return args[index] if index < len(args) else default


def _emit_line(value: str) -> int:
    """Write VALUE followed by a newline to stdout when non-empty.

    Args:
        value: Output string.

    Returns:
        Exit code `0`.
    """
    if value:
        sys.stdout.write(f"{value}\n")
    return 0


def _emit_lines(values: list[str]) -> int:
    """Write each item of VALUES on its own line to stdout.

    Args:
        values: Ordered list of output strings.

    Returns:
        Exit code `0`.
    """
    for value in values:
        sys.stdout.write(f"{value}\n")
    return 0


def _read_stdin() -> str:
    """Read all remaining text from standard input.

    Returns:
        Decoded stdin text.
    """
    return sys.stdin.read()


def _fail(message: str, code: int = 1) -> int:
    """Write MESSAGE to stderr and return CODE.

    Args:
        message: Error description.
        code: Non-zero process exit status.

    Returns:
        CODE.
    """
    if message:
        sys.stderr.write(f"{message}\n")
    return code


def _dispatch_wifi(subcmd: str, args: list[str]) -> int:
    """Dispatch `wifi` subcommands.

    Args:
        subcmd: Subcommand name.
        args: Positional arguments after `--`.

    Returns:
        Process exit status (`2` when no `WIFI_SSID_*` variables exist).
    """
    if subcmd == "normalize-type":
        sys.stdout.write(wifi.normalize_type(_arg(args, 0, "WPA")))
        return 0
    if subcmd == "xml-escape":
        sys.stdout.write(wifi.xml_escape(_arg(args, 0)))
        return 0
    if subcmd == "conf-escape":
        sys.stdout.write(wifi.conf_escape(_arg(args, 0)))
        return 0
    if subcmd == "nmcli-plan":
        has_any, script = wifi.emit_nmcli_plan(os.environ)
        if not has_any:
            return 2
        return _emit_line(script)
    if subcmd == "write-wpa":
        target_path = _arg(args, 0)
        if not target_path:
            return _fail("Caminho de destino ausente para wpa_supplicant.")
        has_any, messages = wifi.write_wpa_supplicant(target_path, os.environ)
        if not has_any:
            return 2
        return _emit_lines(messages)
    if subcmd == "write-netsh":
        out_dir = _arg(args, 0)
        if not out_dir:
            return _fail("Diretório de destino ausente para perfis netsh.")
        has_any, script = wifi.write_netsh_profiles(out_dir, os.environ)
        if not has_any:
            return 2
        return _emit_line(script)
    return _fail(f"Subcomando wifi desconhecido: {subcmd}")


def _dispatch_net(subcmd: str, args: list[str]) -> int:
    """Dispatch `net` subcommands.

    Args:
        subcmd: Subcommand name.
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "parse-args":
        return _emit_line(network.parse_switch_args(args))
    if subcmd == "freebsd-list":
        category = _arg(args, 0)
        return _emit_lines(network.freebsd_list_category(_read_stdin().split(), category))
    if subcmd == "freebsd-is-wired":
        return 0 if network.freebsd_is_wired(_arg(args, 0)) else 1
    if subcmd == "resolve-freebsd":
        raw_name = _arg(args, 0)
        raw_index = _arg(args, 1)
        all_ifaces = _arg(args, 2).split()
        active_wired = _arg(args, 3).split()
        has_wlan0 = _arg(args, 4) == "1"
        has_wifibox0 = _arg(args, 5) == "1"
        wifibox_enabled = _arg(args, 6) == "1"
        return _emit_line(
            network.resolve_iface_freebsd(
                raw_name,
                raw_index,
                all_ifaces,
                active_wired,
                has_wlan0,
                has_wifibox0,
                wifibox_enabled,
            )
        )
    if subcmd == "freebsd-isolation":
        target = _arg(args, 0)
        plan = network.freebsd_isolation_plan(_read_stdin().split(), target)
        return _emit_lines([f"{iface}\t{keep_up}" for iface, keep_up in plan])
    if subcmd == "freebsd-should-pin":
        return _emit_line(network.freebsd_should_pin(_arg(args, 0), _arg(args, 1)))
    if subcmd == "linux-is-usb":
        sys_root = _arg(args, 1, "/sys/class/net")
        return 0 if network.linux_is_usb_dev(_arg(args, 0), sys_root) else 1
    if subcmd == "linux-list":
        sys_root = _arg(args, 1, "/sys/class/net")
        return _emit_lines(network.linux_list_category(_arg(args, 0), sys_root))
    if subcmd == "resolve-linux":
        sys_root = _arg(args, 2, "/sys/class/net")
        return _emit_line(
            network.resolve_iface_linux(_arg(args, 0), _arg(args, 1), sys_root)
        )
    if subcmd == "linux-auto":
        sys_root = _arg(args, 0, "/sys/class/net")
        picked = network.linux_select_auto_iface(sys_root)
        if not picked:
            return 1
        return _emit_line(picked)
    if subcmd == "ifconfig-headers":
        return _emit_lines(network.parse_ifconfig_headers(_read_stdin()))
    if subcmd == "openbsd-list":
        category = _arg(args, 0)
        wifi_ifaces = _arg(args, 1).split()
        return _emit_lines(
            network.openbsd_list_category(_read_stdin().split(), category, wifi_ifaces)
        )
    if subcmd == "resolve-openbsd":
        return _emit_line(
            network.resolve_iface_openbsd(
                _arg(args, 0),
                _arg(args, 1),
                _arg(args, 2).split(),
                _arg(args, 3).split(),
            )
        )
    if subcmd == "netbsd-list":
        return _emit_lines(
            network.netbsd_list_category(_read_stdin().split(), _arg(args, 0))
        )
    if subcmd == "resolve-netbsd":
        return _emit_line(
            network.resolve_iface_netbsd(
                _arg(args, 0), _arg(args, 1), _read_stdin().split()
            )
        )
    if subcmd == "resolve-illumos":
        return _emit_line(
            network.resolve_iface_illumos(
                _arg(args, 0), _arg(args, 1), _arg(args, 2), _arg(args, 3)
            )
        )
    if subcmd == "macos-services":
        return _emit_lines(network.macos_list_services(_read_stdin()))
    if subcmd == "macos-order":
        raw_iface = _arg(args, 0)
        raw_index = _arg(args, 1, "0")
        services = network.macos_list_services(_read_stdin())
        target_svc, ordered = network.macos_order_services(
            services, raw_iface, raw_index
        )
        quoted_args = " ".join(shlex.quote(svc) for svc in ordered)
        return _emit_line(
            f"_net_target_svc={shlex.quote(target_svc)}; set -- {quoted_args}"
        )
    if subcmd == "windows-ps":
        return _emit_line(network.render_windows_ps(_arg(args, 0), _arg(args, 1, "0")))
    if subcmd == "route4":
        return _emit_line(
            network.parse_route4(_read_stdin(), include_priority=_arg(args, 0) == "1")
        )
    if subcmd == "route6":
        return _emit_line(network.parse_route6(_read_stdin()))
    if subcmd == "resolv-conf":
        return _emit_line(network.parse_resolv_conf(_arg(args, 0, "/etc/resolv.conf")))
    if subcmd == "freebsd-status":
        return _emit_line(network.parse_freebsd_iface_status(_read_stdin()))
    if subcmd == "freebsd-ipv4":
        return _emit_lines(network.parse_freebsd_iface_ipv4(_read_stdin()))
    if subcmd == "wpa-status":
        state, ssid = network.parse_wpa_status(_read_stdin())
        return _emit_line(
            f"_net_wpa_state={shlex.quote(state)} _net_wpa_ssid={shlex.quote(ssid)}"
        )
    if subcmd == "ports-quarter":
        return _emit_line(network.current_ports_quarter())
    if subcmd == "ports-branch":
        return _emit_line(network.resolve_ports_branch(_arg(args, 0), _arg(args, 1)))
    if subcmd == "ports-obsolete":
        return _emit_lines(
            network.obsolete_ports_branches(
                _read_stdin().splitlines(), _arg(args, 0), _arg(args, 1)
            )
        )
    if subcmd == "select-zvol":
        picked = network.select_freebsd_linux_zvol(
            _arg(args, 0, "debian"),
            _arg(args, 1).splitlines(),
            _arg(args, 2).splitlines(),
        )
        if not picked:
            return 1
        return _emit_line(picked)
    if subcmd == "nmcli-active-uuid":
        return _emit_line(network.parse_nmcli_active_uuid(_read_stdin(), _arg(args, 0)))
    return _fail(f"Subcomando net desconhecido: {subcmd}")


def _dispatch_restore(subcmd: str, args: list[str]) -> int:
    """Dispatch `restore` subcommands.

    Args:
        subcmd: Subcommand name.
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "valid-slot":
        return 0 if restore.valid_slot(_arg(args, 0)) else 1
    if subcmd == "valid-vss":
        return 0 if restore.valid_vss_sequence(_arg(args, 0)) else 1
    if subcmd == "detect-backend":
        backend = restore.detect_backend(
            os_name=_arg(args, 0),
            virt_env=_arg(args, 1),
            override=_arg(args, 2),
            root_zfs=_arg(args, 3),
            has_bectl=_arg(args, 4) == "1",
            has_beadm=_arg(args, 5) == "1",
            has_snapper=_arg(args, 6) == "1",
            has_btrfs_root=_arg(args, 7) == "1",
            has_tmutil=_arg(args, 8) == "1",
            has_pwsh=_arg(args, 9) == "1",
        )
        if not backend:
            return 1
        return _emit_line(backend)
    if subcmd == "timestamp-name":
        return _emit_line(restore.timestamp_name(_arg(args, 0)))
    if subcmd == "be-exists":
        return 0 if restore.be_has_name(_arg(args, 0), _read_stdin(), _arg(args, 1)) else 1
    if subcmd == "active-be":
        found = restore.active_be_name(_arg(args, 0), _read_stdin())
        if not found:
            return 1
        return _emit_line(found)
    if subcmd == "plan-prune":
        return _emit_lines(
            restore.plan_prune(
                backend=_arg(args, 0),
                slot=_arg(args, 1),
                keep=_arg(args, 2),
                listing=_read_stdin(),
                root_ds=_arg(args, 3),
                btrfs_dir=_arg(args, 4),
            )
        )
    if subcmd == "snapshot-target":
        return _emit_line(restore.normalize_snapshot_target(_arg(args, 0), _arg(args, 1)))
    if subcmd == "vss-checkpoint":
        return _emit_line(restore.vss_checkpoint_command(_arg(args, 0)))
    if subcmd == "vss-restore":
        return _emit_line(restore.vss_restore_command(_arg(args, 0)))
    return _fail(f"Subcomando restore desconhecido: {subcmd}")


def _dispatch_firewall(subcmd: str, args: list[str]) -> int:
    """Dispatch `firewall` subcommands.

    Args:
        subcmd: Subcommand name.
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "detect-ifaces":
        sys.stdout.write(firewall.detect_ifaces_from_file(_arg(args, 0, "/etc/pf.conf")))
        return 0
    if subcmd == "open-rule":
        ifaces = firewall.detect_ifaces_from_file(_arg(args, 3, "/etc/pf.conf"))
        anchor_name, rule = firewall.build_open_rule(
            _arg(args, 0), _arg(args, 1, "tcp"), _arg(args, 2), ifaces
        )
        return _emit_line(
            f"_pf_name={shlex.quote(anchor_name)} "
            f"_pf_ifaces={shlex.quote(ifaces)} "
            f"_pf_rule={shlex.quote(rule)}"
        )
    if subcmd == "valid-anchor":
        firewall.validate_anchor_name(_arg(args, 0))
        return 0
    if subcmd == "dev-anchors":
        return _emit_lines(firewall.normalize_dev_anchors(_read_stdin()))
    if subcmd == "valid-unban":
        firewall.validate_unban_target(_arg(args, 0))
        return 0
    return _fail(f"Subcomando firewall desconhecido: {subcmd}")


def _dispatch_tools(subcmd: str, args: list[str]) -> int:
    """Dispatch `tools` subcommands.

    Args:
        subcmd: Subcommand name.
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "parse-mode":
        return _emit_line(tools.parse_mode(args))
    if subcmd == "is-real-pnpm":
        return 0 if tools.is_real_pnpm(_arg(args, 0)) else 1
    if subcmd == "help":
        return _emit_line(tools.render_help(_arg(args, 0)))
    if subcmd == "select-zig":
        picked = tools.select_zig_manager(_arg(args, 0) == "1", _arg(args, 1) == "1")
        if not picked:
            return 1
        return _emit_line(picked)
    if subcmd == "dry-run":
        need_root = _arg(args, 0) == "1"
        escalator = _arg(args, 1)
        return _emit_line(tools.format_dry_run(need_root, escalator, args[2:]))
    if subcmd == "ruby-headers":
        return 0 if tools.has_ruby_headers(_arg(args, 0)) else 1
    if subcmd == "gem-check":
        has_err, failed = tools.analyze_gem_update_output(_read_stdin())
        if has_err:
            if failed:
                _emit_line(", ".join(failed))
            return 1
        return 0
    return _fail(f"Subcomando tools desconhecido: {subcmd}")


def _dispatch_packages(subcmd: str, args: list[str]) -> int:
    """Dispatch `packages` subcommands.

    Args:
        subcmd: Subcommand name.
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "distro-family":
        return _emit_line(
            packages.detect_distro_family_from_host(
                _arg(args, 0, "unknown"), _arg(args, 1, "/")
            )
        )
    if subcmd == "resolve-manager":
        manager = packages.resolve_system_manager(
            _arg(args, 0),
            _arg(args, 1),
            _arg(args, 2).split(),
            is_ips_release=_arg(args, 3) == "1",
        )
        if not manager:
            return 1
        return _emit_line(manager)
    if subcmd == "quote-tokens":
        return _emit_line(packages.quote_package_tokens(_read_stdin()))
    if subcmd == "filter-args":
        prefix = _arg(args, 0, "_pkg")
        if not prefix.isascii() or not prefix.isidentifier() or not prefix.startswith("_"):
            return _fail(f"Prefixo de variável inválido: {prefix}")
        mode, extra = packages.filter_system_args(args[1:])
        branch = packages.extract_ports_branch(extra)
        quoted = " ".join(shlex.quote(item) for item in extra)
        return _emit_line(
            f"{prefix}_mode={shlex.quote(mode)} "
            f"{prefix}_pbranch={shlex.quote(branch)} "
            f"{prefix}_extra={shlex.quote(quoted)}"
        )
    if subcmd == "dry-run":
        return _emit_line(
            packages.format_system_dry_run(
                _arg(args, 0), _arg(args, 1), _arg(args, 2), args[3:]
            )
        )
    if subcmd == "ensure-xdg":
        return _emit_line(
            packages.ensure_colon_entry(
                _arg(args, 0),
                _arg(args, 1, packages.FLATPAK_EXPORTS_DIR),
                _arg(args, 2, packages.DEFAULT_XDG_DATA_DIRS),
            )
        )
    if subcmd == "resolve-agy":
        found = packages.resolve_agy_bin(
            _arg(args, 0), _arg(args, 1, os.environ.get("HOME", ""))
        )
        if not found:
            return 1
        return _emit_line(found)
    if subcmd == "has-ports":
        return 0 if packages.has_ports_repo(_arg(args, 0)) else 1
    if subcmd == "help":
        return _emit_line(packages.render_help(_arg(args, 0)))
    return _fail(f"Subcomando packages desconhecido: {subcmd}")


def _dispatch_lifecycle(subcmd: str, args: list[str]) -> int:
    """Dispatch `lifecycle` subcommands.

    Args:
        subcmd: Subcommand name.
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "clean-plan":
        plan = lifecycle.resolve_clean_plan(
            _arg(args, 0), _arg(args, 1), _arg(args, 2).split()
        )
        return _emit_lines([f"{key}\t{desc}" for key, desc in plan])
    if subcmd == "extra-managers":
        managers = lifecycle.resolve_extra_managers(_arg(args, 0), _arg(args, 1).split())
        return _emit_lines([f"{key}\t{label}\t{cmd}" for key, label, cmd in managers])
    if subcmd == "env-components":
        home = _arg(args, 0, os.environ.get("HOME", ""))
        xdg_cfg = _arg(args, 1, os.environ.get("XDG_CONFIG_HOME", ""))
        include_sys = _arg(args, 2, "1") != "0"
        return _emit_lines(lifecycle.detect_env_components(home, xdg_cfg, include_sys))
    if subcmd == "help":
        return _emit_line(lifecycle.render_help(_arg(args, 0)))
    return _fail(f"Subcomando lifecycle desconhecido: {subcmd}")


def main(argv: list[str] | None = None) -> int:
    """Run the `_sys.cli` dispatcher with ARGV.

    Args:
        argv: Optional argument list excluding the program name; defaults to
            `sys.argv[1:]`.

    Returns:
        Process exit code (`0` on success, non-zero on error).
    """
    _compat.configure_utf8_stdio((sys.stdin, sys.stdout, sys.stderr))
    tokens = list(sys.argv[1:] if argv is None else argv)
    if len(tokens) < 2:
        return _fail("Uso: python3 -m _sys.cli <grupo> <subcomando> [-- args...]")
    group = tokens[0]
    subcmd = tokens[1]
    args = _strip_sep(tokens[2:])
    try:
        if group == "wifi":
            return _dispatch_wifi(subcmd, args)
        if group == "net":
            return _dispatch_net(subcmd, args)
        if group == "restore":
            return _dispatch_restore(subcmd, args)
        if group == "firewall":
            return _dispatch_firewall(subcmd, args)
        if group == "tools":
            return _dispatch_tools(subcmd, args)
        if group == "packages":
            return _dispatch_packages(subcmd, args)
        if group == "lifecycle":
            return _dispatch_lifecycle(subcmd, args)
        return _fail(f"Grupo desconhecido: {group}")
    except ValueError as exc:
        return _fail(str(exc), 1)
    except OSError as exc:
        return _fail(f"Erro de I/O: {exc}", 1)


if __name__ == "__main__":
    raise SystemExit(main())
