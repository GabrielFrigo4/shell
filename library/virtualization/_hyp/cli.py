# ----------------------------------------------------------------
# Module: Internal CLI Dispatcher for Shell Wrappers
# ----------------------------------------------------------------
"""Subcommand entrypoint bridging thin Shell wrappers to `_hyp` modules."""

from __future__ import annotations

__lazy_modules__ = [
    "_hyp._isa",
    "_hyp.cpu",
    "_hyp.defaults",
    "_hyp.help_text",
    "_hyp.images",
    "_hyp.listing",
    "_hyp.ops",
    "_hyp.profile",
]

import sys

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(newline="\n")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(newline="\n")

import _compat

from . import _isa, cpu, defaults, help_text, images, listing, ops, profile


def _strip_sep(args: list[str]) -> list[str]:
    """Remove a single leading `"--"` separator from ARGS when present.

    Args:
        args: Raw argument slice following group and subcommand tokens.

    Returns:
        Argument list without the leading `"--"`, preserving all later tokens.
    """
    if args and args[0] == "--":
        return args[1:]
    return args


def _arg(args: list[str], index: int, default: str = "") -> str:
    """Return `args[index]` when in range, otherwise DEFAULT.

    Args:
        args: Positional argument list.
        index: Zero-based slot index.
        default: Fallback string when INDEX is out of bounds.

    Returns:
        Selected argument string or DEFAULT.
    """
    return args[index] if index < len(args) else default


def _emit_line(value: str) -> int:
    """Write VALUE followed by a newline to stdout when non-empty.

    Args:
        value: Output string.

    Returns:
        Always returns exit code `0`.
    """
    if value:
        sys.stdout.write(f"{value}\n")
    return 0


def _emit_lines(values: list[str]) -> int:
    """Write each element of VALUES on its own line to stdout.

    Args:
        values: Ordered list of output strings.

    Returns:
        Always returns exit code `0`.
    """
    if values:
        sys.stdout.write("\n".join(values) + "\n")
    return 0


def _handle_defaults(cmd: str, args: list[str]) -> int:
    """Dispatch `defaults` subcommands to `_hyp.defaults`.

    Args:
        cmd: Subcommand name.
        args: Positional arguments after CMD.

    Returns:
        Process exit status code (`0` on success, `1` on miss or error).
    """
    if cmd == "state-vms-dir":
        return _emit_line(str(defaults.state_vms_dir()))
    if cmd == "state-containers-dir":
        return _emit_line(str(defaults.state_containers_dir()))
    if cmd == "vm-name":
        return _emit_line(defaults.default_vm_name(_arg(args, 0)))
    if cmd == "vm-user":
        return _emit_line(defaults.default_vm_user(_arg(args, 0)))
    if cmd == "vm-ip":
        return _emit_line(defaults.default_vm_ip(_arg(args, 0), _arg(args, 1)))
    if cmd == "vm-state-read":
        return _emit_line(defaults.vm_state_read(_arg(args, 0), _arg(args, 1)))
    if cmd == "resolve-vm-ip":
        return _emit_line(
            defaults.resolve_vm_ip(_arg(args, 0), _arg(args, 1), _arg(args, 2))
        )
    if cmd == "resolve-vm-user":
        return _emit_line(defaults.resolve_vm_user(_arg(args, 0), _arg(args, 1)))
    if cmd == "container-user":
        return _emit_line(defaults.default_container_user(_arg(args, 0)))
    if cmd == "container-state-read":
        return _emit_line(
            defaults.container_state_read(
                _arg(args, 0), _arg(args, 1), _arg(args, 2)
            )
        )
    if cmd == "container-state-save":
        defaults.container_state_save(
            _arg(args, 0),
            _arg(args, 1),
            _arg(args, 2),
            _arg(args, 3),
            _arg(args, 4, "0"),
        )
        return 0
    if cmd == "container-state-delete":
        defaults.container_state_delete(_arg(args, 0), _arg(args, 1))
        return 0
    if cmd == "resolve-container-distro":
        return _emit_line(
            defaults.resolve_container_distro(
                _arg(args, 0), _arg(args, 1), _arg(args, 2)
            )
        )
    if cmd == "resolve-container-user":
        return _emit_line(
            defaults.resolve_container_user(
                _arg(args, 0), _arg(args, 1), _arg(args, 2)
            )
        )
    if cmd == "resolve-lx-target":
        vm_name, vm_user, vm_ip = defaults.resolve_lx_target(
            _arg(args, 0), _arg(args, 1), _arg(args, 2)
        )
        return _emit_line(
            profile.to_shell_assignments(
                {
                    "_vm_name": vm_name,
                    "_lx_user": vm_user,
                    "_lx_ip": vm_ip,
                }
            )
        )
    if cmd == "guess-vm-type":
        return _emit_line(defaults.guess_vm_type(_arg(args, 0)))
    if cmd == "validate-share-dir":
        return _emit_line(
            defaults.validate_share_dir(_arg(args, 0), _arg(args, 1, "rw"))
        )
    if cmd == "shell-quote":
        sys.stdout.write(defaults.shell_quote_args(args))
        return 0
    if cmd == "bhyve-cd-prefix":
        sys.stdout.write(defaults.bhyve_cd_prefix(_arg(args, 0)))
        return 0
    if cmd == "container-pwd-cd":
        sys.stdout.write(
            defaults.container_pwd_cd(_arg(args, 0), _arg(args, 1), _arg(args, 2))
        )
        return 0
    if cmd == "bhyve-ssh-env":
        values = defaults.bhyve_ssh_env(
            pwd=_arg(args, 0),
            skip_pwd=_arg(args, 1) == "1",
            is_tty=_arg(args, 2) == "1",
            is_raw_tty=_arg(args, 3) == "1",
        )
        return _emit_line(profile.to_shell_assignments(values))
    if cmd == "find-setup-vm-tool":
        found = defaults.find_setup_vm_tool(_arg(args, 0), _arg(args, 1))
        return _emit_line(found) if found else 1
    if cmd == "find-setup-python-runtime":
        found = defaults.find_setup_python_runtime(_arg(args, 0))
        return _emit_line(found) if found else 1
    if cmd == "find-pwsh":
        found = defaults.find_pwsh(_arg(args, 0))
        return _emit_line(found) if found else 1
    if cmd == "find-vault-dir":
        found = defaults.find_vault_dir()
        return _emit_line(found) if found else 1
    if cmd == "find-vault-key":
        found = defaults.find_vault_key()
        return _emit_line(found) if found else 1
    if cmd == "find-debootstrap-script":
        found = defaults.find_debootstrap_script(_arg(args, 0))
        return _emit_line(found) if found else 1
    if cmd == "read-jail-ip":
        found = defaults.read_jail_ip(
            _arg(args, 0), _arg(args, 1, "/usr/local/bastille/jails")
        )
        return _emit_line(found)
    if cmd == "alloc-jail-ip":
        jls_out = sys.stdin.read()
        return _emit_line(defaults.alloc_jail_ip(_arg(args, 0), jls_out))
    if cmd == "resolve-vm-dir":
        return _emit_line(defaults.resolve_vm_dir(_arg(args, 0), _arg(args, 1)))
    raise ValueError(f"Subcomando defaults desconhecido: '{cmd}'.")


def _handle_cpu(cmd: str) -> int:
    """Dispatch `cpu` subcommands to `_hyp.cpu`.

    Args:
        cmd: Subcommand name (`flags` or `supports-v3`).

    Returns:
        `0` when supported or printing flags, `1` when unsupported.
    """
    if cmd == "flags":
        sys.stdout.write(f"{cpu.cpu_flags()}\n")
        return 0
    if cmd == "supports-v3":
        return 0 if cpu.cpu_supports_x86_64_v3() else 1
    raise ValueError(f"Subcomando cpu desconhecido: '{cmd}'.")


def _handle_profile(cmd: str, args: list[str]) -> int:
    """Dispatch `profile` subcommands to `_hyp.profile`.

    Args:
        cmd: Subcommand name.
        args: Positional arguments after CMD.

    Returns:
        Exit status `0` on success.
    """
    if cmd == "reset":
        return _emit_line(
            profile.profile_assignments(profile.ProvisionProfile(), include_all=True)
        )
    if cmd == "valid-setup":
        name = _arg(args, 0)
        if not profile.valid_setup_profile(name):
            raise ValueError(
                f"Perfil de setup inválido: '{name}' "
                "(use base, shells, server, dev-host, desktop, dev, icpc ou contest)."
            )
        return 0
    if cmd == "normalize-setup":
        print(profile.normalize_setup_profiles(_arg(args, 0)))
        return 0
    if cmd == "normalize-editors":
        print(profile.normalize_editors(_arg(args, 0)))
        return 0
    if cmd == "apply-setup":
        prof = profile.apply_setup(profile.ProvisionProfile(), _arg(args, 0))
        return _emit_line(profile.profile_assignments(prof))
    if cmd == "apply-with":
        prof = profile.apply_with(profile.ProvisionProfile(), _arg(args, 0))
        return _emit_line(profile.profile_assignments(prof, include_vault=True))
    if cmd == "parse":
        prof, positionals = profile.parse_args(args)
        return _emit_line(
            profile.profile_assignments(
                prof, include_all=True, positionals=positionals
            )
        )
    if cmd == "extract-name-flag":
        name, _, user, shift_n = profile.extract_entry_flags(
            args, allow_distro=False
        )
        return _emit_line(
            profile.to_shell_assignments(
                {
                    "_hyp_custom_name": name,
                    "_hyp_custom_user": user,
                    "_hyp_name_shift": shift_n,
                }
            )
        )
    if cmd == "extract-leading-flags":
        name, distro, user, shift_n = profile.extract_entry_flags(
            args, allow_distro=True
        )
        return _emit_line(
            profile.to_shell_assignments(
                {
                    "_hyp_custom_name": name,
                    "_hyp_custom_distro": distro,
                    "_hyp_custom_user": user,
                    "_hyp_lead_shift": shift_n,
                }
            )
        )
    if cmd == "parse-destroy":
        default_target = _arg(args, 0)
        target, force, has_pos = profile.parse_destroy_args(
            args[1:], default_target
        )
        return _emit_line(
            profile.to_shell_assignments(
                {
                    "_hyp_destroy_target": target,
                    "_force": force,
                    "_has_pos": has_pos,
                }
            )
        )
    raise ValueError(f"Subcomando profile desconhecido: '{cmd}'.")


def _handle_listing(cmd: str, args: list[str]) -> int:
    """Dispatch `listing` subcommands to `_hyp.listing`.

    Args:
        cmd: Subcommand name.
        args: Positional arguments after CMD.

    Returns:
        Exit status `0` on success (or predicate match), `1` on predicate miss.
    """
    use_icons = False
    if args and args[0] == "--icons":
        use_icons = True
        args = args[1:]
    if cmd == "table-header":
        return _emit_line(listing.table_header(use_icons=use_icons))
    if cmd == "format-row":
        return _emit_line(
            listing.format_row(
                _arg(args, 0),
                _arg(args, 1),
                _arg(args, 2),
                _arg(args, 3),
                _arg(args, 4),
                _arg(args, 5),
                use_icons=use_icons,
            )
        )
    if cmd == "zroot-dataset":
        return _emit_line(listing.zroot_dataset(_arg(args, 0)))
    if cmd == "vm-dirs":
        return _emit_lines(listing.list_vm_dirs(_arg(args, 0)))
    if cmd == "qemu-dirs":
        return _emit_lines(listing.list_qemu_dirs(_arg(args, 0)))
    if cmd == "linux-jails":
        return _emit_lines(
            listing.list_linux_jails(
                _arg(args, 0, "/compat/linux-jails"), _arg(args, 1)
            )
        )
    if cmd == "linux-jail-distro":
        return _emit_line(listing.read_linux_jail_distro(_arg(args, 0)))
    if cmd == "android-env-dirs":
        return _emit_lines(listing.list_android_envs(_arg(args, 0)))
    if cmd == "match-vm":
        ok = listing.match_vm_candidate(_arg(args, 0), _arg(args, 1), _arg(args, 2))
        return 0 if ok else 1

    raw = sys.stdin.read()
    if cmd == "dedup":
        return _emit_lines(listing.dedup_lines(raw))
    if cmd == "filter-vm-candidates":
        return _emit_lines(
            listing.filter_vm_candidates(raw, _arg(args, 0), _arg(args, 1))
        )
    if cmd == "virsh-names":
        return _emit_lines([name for name, _ in listing.parse_virsh_list(raw)])
    if cmd == "virsh-pairs":
        return _emit_lines(
            [f"{name}|{state}" for name, state in listing.parse_virsh_list(raw)]
        )
    if cmd == "virsh-domifaddr":
        return _emit_line(listing.parse_virsh_domifaddr(raw))
    if cmd == "vm-list-names":
        return _emit_lines([row[0] for row in listing.parse_vm_list(raw)])
    if cmd == "vm-list-contains":
        return 0 if listing.vm_list_contains(raw, _arg(args, 0)) else 1
    if cmd == "vm-list-state-matches":
        return 0 if listing.vm_list_state_matches(raw, _arg(args, 0), args[1:]) else 1
    if cmd == "vm-info-vnc":
        return _emit_line(listing.parse_vm_info_vnc(raw))
    if cmd == "vmctl-names":
        return _emit_lines([row[0] for row in listing.parse_vmctl_status(raw)])
    if cmd == "vm-conf-names":
        return _emit_lines(listing.parse_vm_conf(raw))
    if cmd == "lume-names":
        return _emit_lines(listing.parse_lume_ls(raw))
    if cmd == "tart-names":
        return _emit_lines(listing.parse_tart_list(raw))
    if cmd == "zadm-bhyve-names":
        return _emit_lines(
            [name for name, _, brand in listing.parse_zadm_list(raw) if brand == "bhyve"]
        )
    if cmd == "zadm-vm-exists":
        return 0 if listing.zadm_vm_exists(raw, _arg(args, 0)) else 1
    if cmd == "zoneadm-bhyve-names":
        return _emit_lines(
            [
                name
                for name, _, brand in listing.parse_zoneadm_list(raw)
                if brand == "bhyve" and name
            ]
        )
    if cmd == "zoneadm-vm-exists":
        return 0 if listing.zoneadm_vm_exists(raw, _arg(args, 0)) else 1
    if cmd == "zoneadm-ct-names":
        mode = _arg(args, 0)
        distro = _arg(args, 1).lower()
        out: list[str] = []
        for name, _, brand in listing.parse_zoneadm_list(raw):
            if not name or name == "global" or brand == "bhyve":
                continue
            if mode == "lxzone" and brand != "lx":
                continue
            if mode == "zone" and brand == "lx":
                continue
            if mode == "lxzone" and distro and not listing.match_container_distro("lxzone", name, distro):
                continue
            out.append(name)
        return _emit_lines(out)
    if cmd == "zone-state":
        return _emit_line(listing.parse_zone_state(raw))
    if cmd == "bastille-names":
        return _emit_lines(listing.parse_bastille_names(raw))
    if cmd == "bastille-exists":
        return 0 if listing.bastille_exists(raw, _arg(args, 0)) else 1
    if cmd == "incus-names":
        return _emit_lines(listing.parse_incus_names(raw, _arg(args, 0)))
    if cmd == "incus-ip":
        return _emit_line(listing.parse_incus_ip(raw))
    if cmd == "pick-prepare":
        return _emit_line(
            profile.to_shell_assignments(
                listing.pick_prepare(
                    raw, _arg(args, 0), use_icons=use_icons, kind_hint=_arg(args, 1)
                )
            )
        )
    if cmd == "pick-resolve":
        return _emit_line(listing.pick_resolve(raw, _arg(args, 0)))
    if cmd == "openrc-mounts":
        return _emit_lines(listing.openrc_mount_targets(raw, _arg(args, 0)))
    if cmd == "format-vms":
        return _format_vms_stdin(
            _arg(args, 0), _arg(args, 1, "all"), _arg(args, 2), raw, use_icons=use_icons
        )
    if cmd == "format-containers":
        return _format_containers_stdin(
            _arg(args, 0), _arg(args, 1, "all"), raw, use_icons=use_icons
        )
    raise ValueError(f"Subcomando listing desconhecido: '{cmd}'.")


def _format_vms_stdin(
    backend: str, guest_filter: str, host_os: str, raw: str, use_icons: bool = False
) -> int:
    """Parse backend output on stdin and print formatted VM table rows.

    Args:
        backend: Backend key (`illumos`, `freebsd`, `openbsd`, `windows`).
        guest_filter: Guest type filter (`all`, `lx`, `fb`, etc.).
        host_os: Canonical host OS used for IP fallback resolution.
        raw: Raw stdout captured from the backend command.

    Returns:
        Exit status `0`.
    """
    records: list[tuple[str, str, str, str, str]] = []
    resolve_ip = backend in ("illumos", "freebsd", "openbsd")
    if backend == "illumos":
        records = [
            (name, "bhyve", state, "", "zone-bhyve")
            for name, state, brand in listing.parse_zoneadm_list(raw)
            if brand == "bhyve" and name
        ]
    elif backend == "freebsd":
        records = [
            (name, "bhyve", state, "", f"{cpu_n}vCPU/{mem}")
            for name, cpu_n, mem, state in listing.parse_vm_list(raw)
        ]
    elif backend == "openbsd":
        records = [
            (name, "vmm", state, "", f"{cpu_n}vCPU/{mem}")
            for name, state, cpu_n, mem in listing.parse_vmctl_status(raw)
        ]
    elif backend == "windows":
        records = [
            (name, "hyperv", state, "-", "vm")
            for name, state in listing.parse_hyperv_list(raw)
        ]
    else:
        raise ValueError(f"Backend format-vms desconhecido: '{backend}'.")
    return _emit_lines(
        listing.filter_and_format_vms(
            records, guest_filter, host_os, resolve_ip, use_icons=use_icons
        )
    )


def _format_containers_stdin(
    backend: str, kind_filter: str, raw: str, use_icons: bool = False
) -> int:
    """Parse backend output on stdin and print formatted container rows.

    Args:
        backend: Backend key (`bastille`, `zoneadm`, `incus`).
        kind_filter: Container filter (`all`, `fbc`, `lxc`, `ixc`).
        raw: Raw stdout captured from the backend command.

    Returns:
        Exit status `0`.
    """
    records: list[tuple[str, str, str, str, str, str]] = []
    if backend == "bastille":
        records = [
            (name, "fbc", "bastille", state, ip or "-", rel)
            for name, state, ip, rel in listing.parse_bastille_list(raw)
        ]
    elif backend == "zoneadm":
        for name, state, brand in listing.parse_zoneadm_list(raw):
            if not name or name == "global" or brand == "bhyve":
                continue
            kind = "lxc" if brand == "lx" else "ixc"
            records.append((name, kind, "zone", state, "-", brand))
    elif backend == "incus":
        records = [
            (name, "lxc", "incus", state, ip or "-", "container")
            for name, state, ip in listing.parse_incus_csv(raw)
        ]
    else:
        raise ValueError(f"Backend format-containers desconhecido: '{backend}'.")
    return _emit_lines(listing.filter_and_format_containers(records, kind_filter, use_icons=use_icons))


def _handle_ops(cmd: str, args: list[str]) -> int:
    """Dispatch `ops` subcommands to `_hyp.ops`.

    Args:
        cmd: Subcommand name.
        args: Positional arguments after CMD.

    Returns:
        Exit status `0` on success.
    """
    if cmd == "resolve-vm-copy":
        data = ops.resolve_copy_op(_arg(args, 0), _arg(args, 1), _arg(args, 2))
        return _emit_line(profile.to_shell_assignments(data))
    if cmd == "resolve-ct-copy":
        data = ops.resolve_copy_op(
            _arg(args, 0),
            _arg(args, 1),
            _arg(args, 2),
            is_container=True,
            engine=_arg(args, 3),
            target=_arg(args, 4),
        )
        return _emit_line(profile.to_shell_assignments(data))
    if cmd == "normalize-snapshot":
        sub, snap = ops.normalize_snapshot(_arg(args, 0, "create"), _arg(args, 1))
        return _emit_line(
            profile.to_shell_assignments({"_sub": sub, "_snap": snap})
        )
    if cmd == "parse-forward":
        lp, rp = ops.parse_forward_spec(_arg(args, 0))
        return _emit_line(profile.to_shell_assignments({"_lp": lp, "_rp": rp}))
    if cmd == "parse-resize":
        ram, cpus, disk = ops.parse_resize_args(args)
        return _emit_line(
            profile.to_shell_assignments(
                {"_ram": ram, "_cpus": cpus, "_disk": disk}
            )
        )
    if cmd == "update-env-file":
        path = _arg(args, 0)
        updates: dict[str, str] = {}
        for pair in args[1:]:
            if "=" in pair:
                key, val = pair.split("=", 1)
                updates[key] = val
        ops.update_env_file(path, updates)
        return 0
    if cmd == "normalize-android-action":
        action, extra = ops.normalize_android_action(_arg(args, 0))
        return _emit_line(
            profile.to_shell_assignments({"_act": action, "_ad_extra": extra})
        )
    if cmd == "prune-all":
        ops.prune_all()
        return 0
    raise ValueError(f"Subcomando ops desconhecido: '{cmd}'.")


def _handle_images(cmd: str, args: list[str]) -> int:
    """Dispatch `images` subcommands to `_hyp.images`.

    Args:
        cmd: Subcommand name.
        args: Positional arguments after CMD.

    Returns:
        Exit status `0` on success.
    """
    if cmd == "devuan-suite":
        return _emit_line(images.resolve_devuan_suite())
    if cmd == "devuan-mirror":
        return _emit_line(images.resolve_devuan_mirror(_arg(args, 0)))
    if cmd == "debian-stable":
        return _emit_line(images.resolve_debian_stable_image())
    if cmd == "rocky-stable":
        return _emit_line(images.resolve_rocky_stable_image())
    if cmd == "arch-image":
        return _emit_line(images.resolve_arch_image())
    if cmd == "artix-image":
        return _emit_line(images.resolve_artix_image())
    if cmd == "alpine-minirootfs":
        base, tgz = images.resolve_alpine_minirootfs(_arg(args, 0))
        return _emit_line(
            profile.to_shell_assignments({"_alp_base": base, "_alp_tgz": tgz})
        )
    raise ValueError(f"Subcomando images desconhecido: '{cmd}'.")


def _handle_isa(cmd: str, args: list[str]) -> int:
    """Dispatch `isa` subcommands to `_hyp._isa`.

    Args:
        cmd: Subcommand name (`detect` or `check`).
        args: Positional arguments after CMD.

    Returns:
        Exit status `0` when compatible/detected, `1` otherwise.
    """
    if cmd == "detect":
        host = _isa.detect_host_isa()
        return _emit_line(f"{host.arch}:{host.level}")
    if cmd == "check":
        res = _isa.check_compat(_arg(args, 0))
        if res.status == "OK":
            return _emit_line("OK")
        _emit_line(f"{res.status}: {res.reason}")
        return 1
    raise ValueError(f"Subcomando isa desconhecido: '{cmd}'.")


def _handle_help(args: list[str]) -> int:
    """Dispatch `help` rendering to `_hyp.help_text`.

    Args:
        args: Topic and optional `(cmd, alias, label)` strings.

    Returns:
        Exit status `0` on success.
    """
    return _emit_line(
        help_text.render_help(
            _arg(args, 0), _arg(args, 1), _arg(args, 2), _arg(args, 3)
        )
    )


def _configure_utf8_stdio() -> None:
    """Reconfigure `sys.stdout` and `sys.stderr` to emit UTF-8 when supported.

    Prevents legacy console code pages on Windows pipes from corrupting accented
    text into invalid UTF-8 byte sequences.
    """
    _compat.configure_utf8_stdio((sys.stdout, sys.stderr))


def main(argv: list[str] | None = None) -> int:
    """Run the `_hyp.cli` dispatcher with ARGV (defaulting to `sys.argv[1:]`).

    Args:
        argv: Optional argument list excluding the program name.

    Returns:
        Process exit status (`0` on success, `1` on operational or input error).
    """
    _configure_utf8_stdio()
    tokens = list(sys.argv[1:] if argv is None else argv)
    if not tokens:
        sys.stderr.write("Uso: python3 -m _hyp.cli <grupo> <acao> [args...]\n")
        return 1
    group = tokens[0]
    try:
        if group == "help":
            return _handle_help(_strip_sep(tokens[1:]))
        if len(tokens) < 2:
            raise ValueError(f"Grupo '{group}' exige uma ação.")
        cmd = tokens[1]
        rest = _strip_sep(tokens[2:])
        if group == "defaults":
            return _handle_defaults(cmd, rest)
        if group == "cpu":
            return _handle_cpu(cmd)
        if group == "profile":
            return _handle_profile(cmd, rest)
        if group == "listing":
            return _handle_listing(cmd, rest)
        if group == "ops":
            return _handle_ops(cmd, rest)
        if group == "images":
            return _handle_images(cmd, rest)
        if group == "isa":
            return _handle_isa(cmd, rest)
        raise ValueError(f"Grupo desconhecido: '{group}'.")
    except (ValueError, RuntimeError) as exc:
        sys.stderr.write(f"{exc}\n")
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
