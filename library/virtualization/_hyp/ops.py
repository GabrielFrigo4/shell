# ----------------------------------------------------------------
# Module: Copy, Snapshot, Forward, Resize & Prune Helpers
# ----------------------------------------------------------------
"""Pure helpers for VM/container operations and safe cache pruning."""

from __future__ import annotations

import os
import shutil
from datetime import datetime
from pathlib import Path
from typing import TYPE_CHECKING

import _compat

from . import defaults

if TYPE_CHECKING:
    from collections.abc import Mapping

_ANDROID_ALIASES: Mapping[str, str] = _compat.frozen_mapping({
    "--start": "start",
    "-s": "start",
    "up": "start",
    "--stop": "stop",
    "-c": "stop",
    "down": "stop",
    "--restart": "restart",
    "-r": "restart",
    "--status": "status",
    "info": "status",
    "--console": "console",
    "init": "create",
    "rm": "destroy",
    "delete": "destroy",
})


def resolve_copy_op(
    mode: str,
    src: str,
    dst: str,
    is_container: bool = False,
    engine: str = "",
    target: str = "",
) -> dict[str, str]:
    """Resolve `cp`/`push`/`pull` direction, stripped paths, and rootfs path.

    Args:
        mode: Transfer verb (`cp`, `push`, or `pull`).
        src: Source path argument (may start with `:` when MODE is `cp`).
        dst: Destination path argument (may start with `:` when MODE is `cp`).
        is_container: When True, emit container-specific wording and compute
            `root` for non-Incus engines.
        engine: Container engine identifier (`incus`, `bastille`, `linuxulator`,
            `lxzone`, `zone`).
        target: Container name used to build the host rootfs path.

    Returns:
        Dictionary with `_mode`, `_src`, `_dst`, and (for containers) `_root`.

    Raises:
        ValueError: When arguments are missing, `cp` lacks a `:` marker, or
            ENGINE is unsupported for containers.
    """
    side = "do container" if is_container else "remoto"
    if not src or not dst:
        raise ValueError(
            f"Uso: {mode} <origem> <destino> (em cp use ':' no lado {side})"
        )
    resolved_mode = mode
    resolved_src = src
    resolved_dst = dst
    if mode == "cp":
        if src.startswith(":"):
            resolved_mode = "pull"
            resolved_src = src[1:]
        elif dst.startswith(":"):
            resolved_mode = "push"
            resolved_dst = dst[1:]
        else:
            raise ValueError(
                f"Em 'cp', marque o caminho {side} com ':' "
                "(ex: cp ./arq :/tmp/ ou cp :/tmp/arq .)."
            )
    result = {
        "_mode": resolved_mode,
        "_src": resolved_src,
        "_dst": resolved_dst,
    }
    if is_container:
        if engine == "incus":
            result["_root"] = ""
        elif engine == "bastille":
            result["_root"] = f"/usr/local/bastille/jails/{target}/root"
        elif engine == "linuxulator":
            result["_root"] = f"/compat/linux-jails/{target}"
        elif engine in ("lxzone", "zone"):
            result["_root"] = f"/zones/{target}/root"
        else:
            raise ValueError(f"Cópia não suportada para engine '{engine}'.")
    return result


def normalize_snapshot(
    sub: str = "create",
    snap: str = "",
    now: datetime | None = None,
) -> tuple[str, str]:
    """Normalize a snapshot subcommand and default timestamped snapshot name.

    Args:
        sub: Subcommand (`list`, `ls`, `l`, `restore`, `rollback`, `delete`,
            `rm`, `create`) or shorthand snapshot name treated as `create`.
        snap: Optional explicit snapshot name.
        now: Optional timestamp overriding `datetime.now()` for testing.

    Returns:
        Tuple `(normalized_sub, normalized_snap)`.

    Raises:
        ValueError: When `restore`, `rollback`, `delete`, or `rm` lacks SNAP.
    """
    action = sub or "create"
    if action in ("list", "ls", "l"):
        return action, snap
    if action in ("restore", "rollback", "delete", "rm"):
        if not snap:
            raise ValueError("Informe o nome do snapshot.")
        return action, snap
    if action == "create":
        if snap:
            return "create", snap
        stamp = (now or datetime.now()).strftime("%Y%m%d-%H%M%S")
        return "create", f"snap-{stamp}"
    return "create", action


def parse_forward_spec(spec: str) -> tuple[str, str]:
    """Parse a port-forwarding specification `<port>` or `<local>:<remote>`.

    Args:
        spec: Port forwarding string.

    Returns:
        Tuple `(local_port, remote_port)`.

    Raises:
        ValueError: When SPEC is empty.
    """
    if not spec:
        raise ValueError("Uso: forward <porta|local:remota>")
    if ":" in spec:
        local_port, remote_port = spec.split(":", 1)
        return local_port, remote_port
    return spec, spec


def parse_resize_args(args: list[str]) -> tuple[str, str, str]:
    """Parse `--ram`, `--cpus`, and `--disk` flags for VM resize.

    Args:
        args: Raw argument vector after `resize`.

    Returns:
        Tuple `(ram, cpus, disk)` with empty strings for omitted flags.

    Raises:
        ValueError: On missing values or unrecognized arguments.
    """
    ram = ""
    cpus = ""
    disk = ""
    idx = 0
    total = len(args)
    while idx < total:
        arg = args[idx]
        if arg in ("--ram", "--cpus", "--disk"):
            if idx + 1 >= total:
                raise ValueError(
                    "Uso: resize [--ram 4G] [--cpus 4] [--disk +10G]"
                )
            value = args[idx + 1]
            if arg == "--ram":
                ram = value
            elif arg == "--cpus":
                cpus = value
            else:
                disk = value
            idx += 2
        else:
            raise ValueError("Uso: resize [--ram 4G] [--cpus 4] [--disk +10G]")
    return ram, cpus, disk


def update_env_file(path: str, updates: Mapping[str, str]) -> bool:
    """Update existing `KEY=...` lines in PATH atomically without `.bak` files.

    Args:
        path: Path to a `vm.env` file.
        updates: Mapping of variable names to replacement unquoted values.
            Empty values are skipped.

    Returns:
        True when PATH existed and was updated cleanly, False otherwise.

    Side effects:
        Rewrites PATH via a sibling temporary file when readable and writable.
    """
    target = Path(path)
    if not target.is_file():
        return False
    active = {k: v for k, v in updates.items() if v}
    if not active:
        return True
    try:
        lines = target.read_text(encoding="utf-8", errors="replace").splitlines(
            keepends=True
        )
        new_lines: list[str] = []
        for line in lines:
            replaced = False
            for key, val in active.items():
                if line.startswith(f"{key}="):
                    ending = "\n" if line.endswith("\n") else ""
                    new_lines.append(f'{key}="{val}"{ending}')
                    replaced = True
                    break
            if not replaced:
                new_lines.append(line)
        tmp = target.with_name(f".{target.name}.{os.getpid()}.tmp")
        tmp.write_text("".join(new_lines), encoding="utf-8")
        os.replace(tmp, target)
        return True
    except OSError:
        return False


def normalize_android_action(action: str) -> tuple[str, str]:
    """Normalize an `ad`/`android` subcommand and optional prepended flag.

    Args:
        action: First positional argument (or empty string defaulting to
            `"status"`).

    Returns:
        Tuple `(normalized_action, extra_flag)` where `extra_flag` is
        `"--gui"`, `"--cli"`, or `""`.
    """
    verb = action or "status"
    if verb in ("--gui", "-g"):
        return "create", "--gui"
    if verb == "--cli":
        return "create", "--cli"
    return _ANDROID_ALIASES.get(verb, verb), ""


def prune_all(env: Mapping[str, str] | None = None) -> tuple[int, int]:
    """Remove cached VM images and `shell/vms/*.env` state files.

    Never touches `setup/vms/` or non-`.env` files inside `shell/vms/`.

    Args:
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Tuple `(removed_cache_entries, removed_state_files)`.

    Side effects:
        Deletes entries inside `${XDG_CACHE_HOME:-$HOME/.cache}/vm-images` (and
        the empty directory itself) plus `*.env` files recursively inside
        `${XDG_STATE_HOME:-$HOME/.local/state}/shell/vms`.
    """
    mapping = os.environ if env is None else env
    home = mapping.get("HOME", "")
    xdg_cache = mapping.get("XDG_CACHE_HOME", "") or os.path.join(home, ".cache")
    cache_dir = Path(xdg_cache) / "vm-images"
    state_dir = defaults.state_vms_dir(mapping)

    removed_cache = 0
    if cache_dir.is_dir():
        for entry in list(cache_dir.iterdir()):
            try:
                if entry.is_dir() and not entry.is_symlink():
                    shutil.rmtree(entry)
                else:
                    entry.unlink()
                removed_cache += 1
            except OSError:
                continue
        try:
            cache_dir.rmdir()
        except OSError:
            pass

    removed_state = 0
    if state_dir.is_dir():
        for env_file in list(state_dir.rglob("*.env")):
            if env_file.is_file() or env_file.is_symlink():
                try:
                    env_file.unlink()
                    removed_state += 1
                except OSError:
                    continue

    return removed_cache, removed_state
