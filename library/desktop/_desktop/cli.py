# ----------------------------------------------------------------
# Module: Internal CLI Dispatcher for Desktop Shell Wrappers
# ----------------------------------------------------------------
"""Subcommand entrypoint bridging thin `library/desktop/*.sh` wrappers to `_desktop`."""

from __future__ import annotations

__lazy_modules__ = [
    "_desktop.apps",
    "_desktop.device",
    "_desktop.theme",
]

import os
import sys

import _compat

from . import apps, device, theme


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


def _dispatch_theme(subcmd: str, args: list[str]) -> int:
    """Dispatch `theme` subcommands.

    Args:
        subcmd: Subcommand name (`strip`, `upsert`, or `propagate`).
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "strip":
        target = _arg(args, 0)
        var_name = _arg(args, 1)
        if not target or not var_name:
            return _fail("Uso: theme strip -- <arquivo> <variavel>")
        theme.strip_env_var_from_file(target, var_name)
        return 0
    if subcmd == "upsert":
        target = _arg(args, 0)
        var_name = _arg(args, 1)
        if not target or not var_name:
            return _fail("Uso: theme upsert -- <arquivo> <variavel> <valor>")
        theme.upsert_export_in_file(target, var_name, _arg(args, 2))
        return 0
    if subcmd == "propagate":
        home = _arg(args, 0, os.environ.get("HOME", ""))
        xdg_cfg = _arg(args, 1, os.environ.get("XDG_CONFIG_HOME", ""))
        qt_platform = _arg(args, 2)
        vcl_plugin = _arg(args, 3, theme.DEFAULT_VCL_PLUGIN)
        touched = theme.propagate_theme_files(home, xdg_cfg or None, qt_platform, vcl_plugin)
        return _emit_lines(touched)
    return _fail(f"Subcomando theme desconhecido: {subcmd}")


def _dispatch_apps(subcmd: str, args: list[str]) -> int:
    """Dispatch `apps` subcommands.

    Args:
        subcmd: Subcommand name (`classify`, `native-opener`, or `plan`).
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    inside_emacs = bool(os.environ.get("INSIDE_EMACS", ""))
    if subcmd == "classify":
        return _emit_lines(apps.route_open_targets(args, inside_emacs=inside_emacs))
    if subcmd == "native-opener":
        os_name = _arg(args, 0)
        avail = _arg(args, 1).split()
        return _emit_line(apps.select_native_opener(os_name, avail))
    if subcmd == "plan":
        if len(args) < 2:
            return _fail("Uso: apps plan -- <os> <bins> [alvos...]")
        os_name = args[0]
        avail = args[1].split()
        targets = args[2:]
        opener = apps.select_native_opener(os_name, avail) or "none"
        routes = apps.route_open_targets(targets, inside_emacs=inside_emacs)
        return _emit_lines([opener, *routes])
    return _fail(f"Subcomando apps desconhecido: {subcmd}")


def _dispatch_device(subcmd: str, args: list[str]) -> int:
    """Dispatch `device` subcommands.

    Args:
        subcmd: Subcommand name.
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "resolve-key":
        resolved = device.resolve_vault_ssh_key(_arg(args, 0), _arg(args, 1), os.environ)
        if not resolved:
            return 1
        return _emit_line(resolved)
    if subcmd == "find-desktop":
        found = device.find_desktop_device(
            os.environ.get("XDG_RUNTIME_DIR", ""),
            os.environ.get("HOME", ""),
            _arg(args, 0),
        )
        return _emit_line(found)
    if subcmd == "parse-kde-id":
        dev_id = device.parse_kdeconnect_device_id(_arg(args, 0), _arg(args, 1), _arg(args, 2))
        return _emit_line(dev_id)
    if subcmd == "kde-mounts":
        return _emit_lines(device.find_kdeconnect_mounts(sys.stdin.read()))
    if subcmd == "find-kde-dir":
        found = device.find_kdeconnect_mount_dir(
            os.environ.get("XDG_RUNTIME_DIR", ""),
            _arg(args, 0),
            _arg(args, 1),
        )
        return _emit_line(found)
    if subcmd == "is-mounted":
        raw = sys.stdin.read()
        target, _, mount_output = raw.partition("\n")
        return 0 if device.is_mount_point(target, mount_output) else 1
    if subcmd == "adb-connected":
        return 0 if device.has_connected_adb_device(sys.stdin.read()) else 1
    return _fail(f"Subcomando device desconhecido: {subcmd}")


def main(argv: list[str] | None = None) -> int:
    """Run the `_desktop.cli` dispatcher with ARGV.

    Args:
        argv: Optional argument list excluding the program name; defaults to
            `sys.argv[1:]`.

    Returns:
        Process exit code (`0` on success, non-zero on error).
    """
    _compat.configure_utf8_stdio((sys.stdin, sys.stdout, sys.stderr))
    tokens = list(sys.argv[1:] if argv is None else argv)
    if len(tokens) < 2:
        return _fail("Uso: python3 -m _desktop.cli <grupo> <subcomando> [-- args...]")
    group = tokens[0]
    subcmd = tokens[1]
    args = _strip_sep(tokens[2:])
    try:
        if group == "theme":
            return _dispatch_theme(subcmd, args)
        if group == "apps":
            return _dispatch_apps(subcmd, args)
        if group == "device":
            return _dispatch_device(subcmd, args)
        return _fail(f"Grupo desconhecido: {group}")
    except ValueError as exc:
        return _fail(str(exc), 1)
    except OSError as exc:
        return _fail(f"Erro de I/O: {exc}", 1)


if __name__ == "__main__":
    raise SystemExit(main())
