# ----------------------------------------------------------------
# Module: Defaults, Path Discovery & Shell Quoting
# ----------------------------------------------------------------
"""Guest defaults, state lookups, path discovery, and shell quoting helpers."""

from __future__ import annotations

import os
import re
import shlex
import shutil
import subprocess
from pathlib import Path
from typing import TYPE_CHECKING

import _compat

if TYPE_CHECKING:
    from collections.abc import Mapping

_NAME_DEFAULTS: Mapping[str, tuple[tuple[str, ...], str]] = _compat.frozen_mapping({
    "lx": (("LINUX_VM_NAME",), "debian"),
    "fb": (("FREEBSD_VM_NAME",), "freebsd"),
    "ob": (("OPENBSD_VM_NAME",), "openbsd"),
    "nb": (("NETBSD_VM_NAME",), "netbsd"),
    "ix": (("ILLUMOS_VM_NAME",), "omnios"),
    "wn": (("WINDOWS_VM_NAME",), "windows"),
    "mx": (("MACOS_VM_NAME",), "macos"),
    "ad": (("ANDROID_VM_NAME",), "android"),
})

_USER_DEFAULTS: Mapping[str, tuple[tuple[str, ...], str]] = _compat.frozen_mapping({
    "lx": (("LINUX_HOST_USER",), "debian"),
    "fb": (("FREEBSD_HOST_USER", "FREEBSD_USER"), "freebsd"),
    "ob": (("OPENBSD_HOST_USER", "OPENBSD_USER"), "openbsd"),
    "nb": (("NETBSD_HOST_USER", "NETBSD_USER"), "netbsd"),
    "ix": (("ILLUMOS_HOST_USER", "OMNIOS_USER"), "omnios"),
    "wn": (("WINDOWS_HOST_USER", "WINDOWS_USER"), "windows"),
    "mx": (("MACOS_HOST_USER", "MACOS_USER"), "macos"),
})

_CONTAINER_USER_DEFAULTS: Mapping[str, tuple[tuple[str, ...], str]] = _compat.frozen_mapping({
    "freebsd": (("FREEBSD_JAIL_USER", "FREEBSD_CONTAINER_USER"), "freebsd"),
    "devuan": (("DEVUAN_CONTAINER_USER", "LINUX_CONTAINER_USER"), "devuan"),
    "alpine": (("ALPINE_CONTAINER_USER", "LINUX_CONTAINER_USER"), "alpine"),
    "debian": (("DEBIAN_CONTAINER_USER", "LINUX_CONTAINER_USER"), "debian"),
    "rocky": (("ROCKY_CONTAINER_USER", "LINUX_CONTAINER_USER"), "rocky"),
    "almalinux": (("ALMALINUX_CONTAINER_USER", "LINUX_CONTAINER_USER"), "almalinux"),
    "fedora": (("FEDORA_CONTAINER_USER", "LINUX_CONTAINER_USER"), "fedora"),
    "arch": (("ARCH_CONTAINER_USER", "LINUX_CONTAINER_USER"), "arch"),
    "artix": (("ARTIX_CONTAINER_USER", "LINUX_CONTAINER_USER"), "artix"),
    "gentoo": (("GENTOO_CONTAINER_USER", "LINUX_CONTAINER_USER"), "gentoo"),
    "void": (("VOID_CONTAINER_USER", "LINUX_CONTAINER_USER"), "void"),
    "chimera": (("CHIMERA_CONTAINER_USER", "LINUX_CONTAINER_USER"), "chimera"),
    "omnios": (
        (
            "ILLUMOS_ZONE_USER",
            "ILLUMOS_CONTAINER_USER",
            "OMNIOS_CONTAINER_USER",
        ),
        "omnios",
    ),
})

_IP_DEFAULTS: Mapping[str, tuple[tuple[str, ...], str, tuple[str, ...]]] = _compat.frozen_mapping({
    "lx": (("LINUX_HOST_IP",), "192.168.8.2", ("freebsd",)),
    "fb": (("FREEBSD_HOST_IP", "FREEBSD_IP"), "192.168.8.3", ("freebsd",)),
    "ob": (("OPENBSD_HOST_IP", "OPENBSD_IP"), "192.168.8.4", ("freebsd",)),
    "nb": (("NETBSD_HOST_IP", "NETBSD_IP"), "192.168.8.5", ("freebsd", "illumos")),
    "ix": (("ILLUMOS_HOST_IP", "OMNIOS_IP"), "192.168.8.6", ("freebsd", "illumos")),
    "wn": (("WINDOWS_HOST_IP", "WINDOWS_IP"), "192.168.8.7", ("freebsd", "illumos")),
    "mx": (("MACOS_HOST_IP", "MACOS_IP"), "192.168.8.8", ("freebsd", "illumos")),
})

_VM_GUEST_ORDER = ("lx", "fb", "ob", "nb", "ix", "wn", "mx")

_TYPE_PATTERNS: tuple[tuple[str, tuple[str, ...], tuple[str, ...]], ...] = (
    ("lx", ("debian", "ubuntu", "linux", "arch", "artix", "fedora", "rocky", "alma", "alpine", "devuan", "gentoo", "void", "chimera"), ("lx",)),
    ("fb", ("freebsd",), ("fb",)),
    ("ob", ("openbsd",), ("ob",)),
    ("nb", ("netbsd",), ("nb",)),
    ("ix", ("omnios", "illumos"), ("ix",)),
    ("wn", ("windows",), ("wn",)),
    ("mx", ("macos", "darwin"), ("mx",)),
)

_RAW_TTY_TOKENS = ("1", "true", "yes")
_BHYVE_STATIC_PATH = (
    "${HOME}/.local/bin:${HOME}/.gemini/antigravity-cli/bin:"
    "${HOME}/.cargo/bin:${PATH}"
)


def _env_or_os(env: Mapping[str, str] | None) -> Mapping[str, str]:
    """Return ENV when provided, otherwise the active process environment.

    Args:
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Mapping of environment variable names to string values.
    """
    return os.environ if env is None else env


def _first_env(
    keys: tuple[str, ...], fallback: str, env: Mapping[str, str]
) -> str:
    """Return the first non-empty environment value in KEYS, or FALLBACK.

    Args:
        keys: Ordered environment variable names to inspect.
        fallback: Value returned when none of KEYS is set and non-empty.
        env: Environment mapping to read from.

    Returns:
        First matching non-empty string, or FALLBACK.
    """
    for key in keys:
        value = env.get(key, "")
        if value:
            return value
    return fallback


def _home_dir(env: Mapping[str, str]) -> str:
    """Return the user home directory from ENV, or empty string if unset.

    Args:
        env: Environment mapping to inspect.

    Returns:
        Value of `HOME` without trailing modification, or empty string.
    """
    return env.get("HOME", "")


def state_vms_dir(env: Mapping[str, str] | None = None) -> Path:
    """Return the shared Shell VM state directory path.

    Args:
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Path to `${XDG_STATE_HOME:-$HOME/.local/state}/shell/vms`.
    """
    mapping = _env_or_os(env)
    xdg_state = mapping.get("XDG_STATE_HOME", "") or os.path.join(
        _home_dir(mapping), ".local", "state"
    )
    return Path(xdg_state) / "shell" / "vms"


def state_containers_dir(env: Mapping[str, str] | None = None) -> Path:
    """Return the Shell container metadata directory path.

    Args:
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Path to `${XDG_STATE_HOME:-$HOME/.local/state}/shell/containers`.
    """
    mapping = _env_or_os(env)
    xdg_state = mapping.get("XDG_STATE_HOME", "") or os.path.join(
        _home_dir(mapping), ".local", "state"
    )
    return Path(xdg_state) / "shell" / "containers"


def default_vm_name(guest: str, env: Mapping[str, str] | None = None) -> str:
    """Return the default VM instance name for GUEST.

    Args:
        guest: Short guest identifier (`lx`, `fb`, `ob`, `nb`, `ix`, `wn`,
            `mx`, `ad`) or arbitrary fallback name.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Configured environment override, canonical lowercase default name, or
        GUEST unchanged when unknown.
    """
    mapping = _env_or_os(env)
    spec = _NAME_DEFAULTS.get(guest)
    if spec is None:
        return guest
    return _first_env(spec[0], spec[1], mapping)


def default_vm_user(guest: str, env: Mapping[str, str] | None = None) -> str:
    """Return the default SSH user name for GUEST.

    Args:
        guest: Short guest identifier (`lx`, `fb`, `ob`, `nb`, `ix`, `wn`,
            `mx`) or unknown identifier.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Configured environment override, canonical lowercase guest user, or
        `${USER:-root}` when GUEST is unknown.
    """
    mapping = _env_or_os(env)
    spec = _USER_DEFAULTS.get(guest)
    if spec is None:
        return mapping.get("USER", "") or "root"
    return _first_env(spec[0], spec[1], mapping)


def default_vm_ip(
    guest: str, host_os: str, env: Mapping[str, str] | None = None
) -> str:
    """Return the default IP address for GUEST on HOST_OS.

    Args:
        guest: Short guest identifier (`lx` through `mx`).
        host_os: Canonical host OS name (`freebsd`, `illumos`, `macos`,
            `netbsd`, `linux`, `openbsd`, `windows`).
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Explicit environment override, canonical static IP on supported bhyve
        hosts, `127.0.0.1` on `macos` and `netbsd`, or empty string otherwise.
    """
    mapping = _env_or_os(env)
    spec = _IP_DEFAULTS.get(guest)
    if spec is None:
        return ""
    override = _first_env(spec[0], "", mapping)
    if override:
        return override
    if host_os in spec[2]:
        return spec[1]
    if host_os in ("macos", "netbsd"):
        return "127.0.0.1"
    return ""


def vm_state_read(
    name: str, key: str, env: Mapping[str, str] | None = None
) -> str:
    """Read KEY from the shared `.env` state file for VM NAME.

    Args:
        name: VM instance name matching `<name>.env`.
        key: Exact key name preceding the first `=` delimiter.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Raw value after the first `=`, or empty string when missing or
        unreadable.
    """
    if not name or not key:
        return ""
    state_file = state_vms_dir(env) / f"{name}.env"
    try:
        text = state_file.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""
    prefix = f"{key}="
    for line in text.splitlines():
        if line.startswith(prefix):
            return line[len(prefix) :]
    return ""


def resolve_vm_ip(
    guest: str,
    vm_name: str,
    host_os: str,
    env: Mapping[str, str] | None = None,
) -> str:
    """Resolve the IP address of VM_NAME, checking persisted state first.

    Args:
        guest: Short guest identifier.
        vm_name: Optional VM instance name.
        host_os: Canonical host OS identifier.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Persisted `VM_IP` value when present, otherwise `default_vm_ip`.
    """
    if vm_name:
        saved = vm_state_read(vm_name, "VM_IP", env)
        if saved:
            return saved
    return default_vm_ip(guest, host_os, env)


def resolve_vm_user(
    guest: str, vm_name: str, env: Mapping[str, str] | None = None
) -> str:
    """Resolve the SSH user of VM_NAME, checking persisted state first.

    Args:
        guest: Short guest identifier.
        vm_name: Optional VM instance name.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Persisted `VM_USER`, Rocky or Alpine fallback when GUEST is `lx` and
        VM_NAME matches `${ROCKY_VM_NAME:-rocky}` or
        `${ALPINE_VM_NAME:-alpine}`, or `default_vm_user`.
    """
    mapping = _env_or_os(env)
    if vm_name:
        saved = vm_state_read(vm_name, "VM_USER", env)
        if saved:
            return saved
    if guest == "lx":
        devuan_name = mapping.get("DEVUAN_VM_NAME", "") or "devuan"
        if vm_name == devuan_name:
            return mapping.get("DEVUAN_HOST_USER", "") or "devuan"
        rocky_name = mapping.get("ROCKY_VM_NAME", "") or "rocky"
        if vm_name == rocky_name:
            return mapping.get("ROCKY_HOST_USER", "") or "rocky"
        alpine_name = mapping.get("ALPINE_VM_NAME", "") or "alpine"
        if vm_name == alpine_name:
            return mapping.get("ALPINE_HOST_USER", "") or "alpine"
        arch_name = mapping.get("ARCH_VM_NAME", "") or "arch"
        if vm_name == arch_name:
            return mapping.get("ARCH_HOST_USER", "") or "arch"
        artix_name = mapping.get("ARTIX_VM_NAME", "") or "artix"
        if vm_name == artix_name:
            return mapping.get("ARTIX_HOST_USER", "") or "artix"
        for _dk in ("almalinux", "fedora", "gentoo", "void", "chimera"):
            _du = _dk.upper()
            if vm_name == (mapping.get(f"{_du}_VM_NAME", "") or _dk):
                return mapping.get(f"{_du}_HOST_USER", "") or _dk
    return default_vm_user(guest, mapping)


def default_container_user(
    distro: str, env: Mapping[str, str] | None = None
) -> str:
    """Return the default non-root container user for DISTRO.

    Args:
        distro: Canonical distro or OS identifier (`freebsd`, `devuan`,
            `alpine`, `debian`, `rocky`, `omnios`).
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Configured environment override or lowercase canonical distro name.
    """
    mapping = _env_or_os(env)
    key = distro.strip().lower()
    spec = _CONTAINER_USER_DEFAULTS.get(key)
    if spec is not None:
        return _first_env(spec[0], spec[1], mapping)
    return key or "debian"


def _infer_container_distro(
    engine: str, target: str, env: Mapping[str, str]
) -> str:
    """Infer the canonical container distro from ENGINE and TARGET.

    Args:
        engine: Container engine (`bastille`, `zone`, `linuxulator`,
            `lxzone`, `incus`).
        target: Container instance name.
        env: Environment mapping to read default name overrides from.

    Returns:
        Canonical distro identifier matching `_CONTAINER_USER_DEFAULTS`.
    """
    eng = engine.strip().lower()
    if eng == "bastille":
        return "freebsd"
    if eng == "zone":
        return "omnios"
    lower = target.strip().lower()
    alpine_name = (env.get("ALPINE_CONTAINER_NAME", "") or "alpine").lower()
    rocky_name = (env.get("ROCKY_CONTAINER_NAME", "") or "rocky").lower()
    arch_name = (env.get("ARCH_CONTAINER_NAME", "") or "arch").lower()
    artix_name = (env.get("ARTIX_CONTAINER_NAME", "") or "artix").lower()
    if eng in ("linuxulator", "lxzone"):
        for _dk in ("alpine", "artix", "gentoo", "void", "chimera"):
            _dn = (env.get(f"{_dk.upper()}_CONTAINER_NAME", "") or _dk).lower()
            if lower == _dn or lower.startswith(_dk):
                return _dk
        return "devuan"
    for _dk in ("alpine", "rocky", "almalinux", "fedora", "artix", "arch", "gentoo", "void", "chimera"):
        _dn = (env.get(f"{_dk.upper()}_CONTAINER_NAME", "") or _dk).lower()
        if lower == _dn or lower.startswith(_dk):
            return _dk
    if False:
        return "arch"
    return "debian"


def container_state_read(
    engine: str, target: str, key: str, env: Mapping[str, str] | None = None
) -> str:
    """Read KEY from the persisted `.env` state file of a container.

    Args:
        engine: Container engine identifier.
        target: Container instance name.
        key: Exact key name preceding the first `=` delimiter.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Raw value after `=`, or empty string when missing or unreadable.
    """
    if not engine or not target or not key:
        return ""
    state_file = state_containers_dir(env) / f"{engine}-{target}.env"
    try:
        text = state_file.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""
    prefix = f"{key}="
    for line in text.splitlines():
        if line.startswith(prefix):
            return line[len(prefix) :]
    return ""


def container_state_save(
    engine: str,
    target: str,
    user: str,
    distro: str,
    server: str = "0",
    env: Mapping[str, str] | None = None,
) -> Path:
    """Persist container user, distro, and server flag to `.env` state.

    Args:
        engine: Container engine identifier.
        target: Container instance name.
        user: Default login user provisioned inside the container.
        distro: Canonical distro identifier.
        server: Truthy marker (`1`, `true`, `yes`, `server`) or `0`.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Path to the written `${state_containers_dir}/<engine>-<target>.env`.

    Raises:
        ValueError: When ENGINE or TARGET is empty.
    """
    if not engine or not target:
        raise ValueError("Engine e nome do container são obrigatórios.")
    clean_user = user.replace("\r", "").replace("\n", "")
    clean_distro = distro.replace("\r", "").replace("\n", "")
    srv_flag = (
        "1"
        if str(server).strip().lower() in ("1", "true", "yes", "server")
        else "0"
    )
    state_dir = state_containers_dir(env)
    state_dir.mkdir(parents=True, exist_ok=True)
    state_file = state_dir / f"{engine}-{target}.env"
    payload = (
        f"CT_USER={clean_user}\n"
        f"CT_DISTRO={clean_distro}\n"
        f"CT_SERVER={srv_flag}\n"
    )
    state_file.write_text(payload, encoding="utf-8", newline="\n")
    try:
        os.chmod(state_file, 0o644)
    except OSError:
        pass
    return state_file


def container_state_delete(
    engine: str, target: str, env: Mapping[str, str] | None = None
) -> None:
    """Remove the persisted `.env` state file of a container if present.

    Args:
        engine: Container engine identifier.
        target: Container instance name.
        env: Optional environment mapping overriding `os.environ`.
    """
    if not engine or not target:
        return
    try:
        (state_containers_dir(env) / f"{engine}-{target}.env").unlink()
    except OSError:
        pass


def resolve_container_distro(
    engine: str,
    target: str,
    distro: str = "",
    env: Mapping[str, str] | None = None,
) -> str:
    """Resolve the canonical distro for a container instance.

    Args:
        engine: Container engine identifier.
        target: Container instance name.
        distro: Optional explicit distro override.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Explicit distro, saved `CT_DISTRO`, or inferred distro from ENGINE
        and TARGET.
    """
    mapping = _env_or_os(env)
    chosen = distro.strip().lower()
    if chosen:
        return chosen
    if engine and target:
        saved = container_state_read(engine, target, "CT_DISTRO", mapping).strip().lower()
        if saved:
            return saved
    return _infer_container_distro(engine, target, mapping)


def resolve_container_user(
    engine: str,
    target: str,
    distro: str = "",
    env: Mapping[str, str] | None = None,
) -> str:
    """Resolve the default login user of a container.

    Args:
        engine: Container engine identifier.
        target: Container instance name.
        distro: Optional explicit distro identifier.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Saved `CT_USER` when present, otherwise `default_container_user` for
        the resolved distro.
    """
    mapping = _env_or_os(env)
    if engine and target:
        saved = container_state_read(engine, target, "CT_USER", mapping)
        if saved:
            return saved
    chosen = resolve_container_distro(engine, target, distro, mapping)
    return default_container_user(chosen, mapping)


def resolve_lx_target(
    custom_name: str,
    custom_distro: str,
    host_os: str,
    env: Mapping[str, str] | None = None,
) -> tuple[str, str, str]:
    """Resolve VM name, user, and IP for a Linux (`lx`) invocation.

    Args:
        custom_name: Explicit `-n`/`--name` value, or empty string.
        custom_distro: Explicit `--distro` value (`debian`, `rocky`, `alpine`,
            or `""`).
        host_os: Canonical host OS identifier.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Tuple `(vm_name, vm_user, vm_ip)`.

    Raises:
        ValueError: When CUSTOM_DISTRO is non-empty and not in `debian`,
            `rocky`, or `alpine`.
    """
    mapping = _env_or_os(env)
    distro_key = custom_distro.strip().lower()
    if distro_key and distro_key not in ("debian", "devuan", "rocky", "almalinux", "fedora", "alpine", "arch", "artix", "gentoo", "void", "chimera"):
        raise ValueError(
            f"Distro inválida: '{custom_distro}' (use debian, devuan, rocky, almalinux, fedora, alpine, arch, artix, gentoo, void ou chimera)."
        )
    if custom_name:
        vm_name = custom_name
    elif distro_key == "devuan":
        vm_name = mapping.get("DEVUAN_VM_NAME", "") or "devuan"
    elif distro_key == "rocky":
        vm_name = mapping.get("ROCKY_VM_NAME", "") or "rocky"
    elif distro_key == "alpine":
        vm_name = mapping.get("ALPINE_VM_NAME", "") or "alpine"
    elif distro_key == "arch":
        vm_name = mapping.get("ARCH_VM_NAME", "") or "arch"
    elif distro_key in ("artix", "almalinux", "fedora", "gentoo", "void", "chimera"):
        vm_name = mapping.get(f"{distro_key.upper()}_VM_NAME", "") or distro_key
    else:
        vm_name = default_vm_name("lx", mapping)
    vm_user = resolve_vm_user("lx", vm_name, mapping)
    if distro_key in ("devuan", "rocky", "almalinux", "fedora", "alpine", "arch", "artix", "gentoo", "void", "chimera") and vm_user == "debian":
        vm_user = mapping.get(f"{distro_key.upper()}_HOST_USER", "") or distro_key
    vm_ip = resolve_vm_ip("lx", vm_name, host_os, mapping)
    return vm_name, vm_user, vm_ip


def guess_vm_type(raw_name: str, env: Mapping[str, str] | None = None) -> str:
    """Infer the guest type code for RAW_NAME.

    Checks persisted `VM_GUEST_ID`, then configured default names, then
    case-insensitive substring and prefix patterns.

    Args:
        raw_name: VM instance name.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Short guest identifier (`lx`, `fb`, `ob`, `nb`, `ix`, `wn`, `mx`) or
        `"vm"` when unrecognized.
    """
    saved = vm_state_read(raw_name, "VM_GUEST_ID", env)
    if saved:
        return saved
    for guest in _VM_GUEST_ORDER:
        if raw_name == default_vm_name(guest, env):
            return guest
    low = raw_name.lower()
    for guest, needles, exacts in _TYPE_PATTERNS:
        if any(needle in low for needle in needles):
            return guest
        for token in exacts:
            if low == token or low.startswith(f"{token}-") or low.startswith(f"{token}_"):
                return guest
    return "vm"


def validate_share_dir(
    share_dir: str = "",
    mode: str = "rw",
    env: Mapping[str, str] | None = None,
) -> str:
    """Normalize SHARE_DIR and reject writable mounts of host root `/`.

    Args:
        share_dir: Requested host directory; defaults to `HOME` when empty.
        mode: Mount mode (`rw` or `ro`).
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Normalized path without trailing slashes (except `"/"`).

    Raises:
        ValueError: When normalized path is `"/"` and MODE is not `"ro"`.
    """
    mapping = _env_or_os(env)
    target = share_dir or _home_dir(mapping)
    normalized = target.rstrip("/") or "/"
    if normalized == "/" and mode != "ro":
        raise ValueError(
            "Montagem em escrita da raiz '/' do host bloqueada por segurança. "
            "Use --share <dir> ou --share-ro <dir>."
        )
    return normalized


def shell_quote_args(args: list[str]) -> str:
    """Join ARGS into a single POSIX shell-quoted string.

    Args:
        args: Sequence of raw argument strings.

    Returns:
        Space-separated POSIX-escaped arguments, or empty string if ARGS is
        empty.
    """
    return " ".join(shlex.quote(arg) for arg in args)


def _is_under_base(pwd: str, base: str) -> bool:
    """Return True when PWD equals BASE or lies directly beneath it.

    Args:
        pwd: Current working directory path.
        base: Normalized ancestor directory path.

    Returns:
        True when PWD is equal to or a descendant of BASE.
    """
    if base == "/":
        return pwd.startswith("/")
    clean = base.rstrip("/")
    return pwd == clean or pwd.startswith(f"{clean}/")


def cd_prefix_if_under(pwd: str, base: str) -> str:
    """Return a guarded `cd --` prefix when PWD is inside BASE.

    Args:
        pwd: Current working directory path.
        base: Allowed root directory path.

    Returns:
        Shell fragment ending in `"; "` when PWD is under BASE, else `""`.
    """
    if not base or not pwd:
        return ""
    if not _is_under_base(pwd, base):
        return ""
    return f'cd -- {shlex.quote(pwd)} 2> "/dev/null" || true; '


def bhyve_cd_prefix(pwd: str, env: Mapping[str, str] | None = None) -> str:
    """Return a `cd --` prefix when PWD lies within the user's `HOME`.

    Args:
        pwd: Current working directory path.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Shell fragment ending in `"; "`, or empty string when outside `HOME`.
    """
    return cd_prefix_if_under(pwd, _home_dir(_env_or_os(env)))


def container_pwd_cd(
    engine: str,
    target: str,
    pwd: str,
    env: Mapping[str, str] | None = None,
) -> str:
    """Return a `cd --` prefix when PWD lies under a container's shared path.

    Args:
        engine: Container engine identifier (`bastille`, `incus`, `linuxulator`,
            `zone`, `lxzone`).
        target: Container name.
        pwd: Current working directory path on the host.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Shell fragment ending in `"; "`, or empty string when no share metadata
        matches PWD.
    """
    meta = state_containers_dir(env) / f"{engine}-{target}.share"
    try:
        with meta.open("r", encoding="utf-8", errors="replace") as handle:
            share_dir = handle.readline().rstrip("\r\n")
    except OSError:
        return ""
    if not share_dir:
        return ""
    return cd_prefix_if_under(pwd, share_dir)


def bhyve_ssh_env(
    pwd: str,
    skip_pwd: bool,
    is_tty: bool,
    is_raw_tty: bool,
    env: Mapping[str, str] | None = None,
) -> dict[str, str]:
    """Compute SSH and remote-shell environment variables for `bhyve.sh`.

    Args:
        pwd: Host current working directory.
        skip_pwd: When True, switch to `~` instead of mirroring PWD/workdir.
        is_tty: Whether both stdin and stdout are attached to a TTY.
        is_raw_tty: Whether shell detected a raw TTY via `_is_raw_tty`.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Dictionary with `_bhyve_target_dir`, `_bhyve_tty`, `_bhyve_tty_env`,
        `_bhyve_ssh_opts`, `_bhyve_tty_term`, `_bhyve_path_prefix`, and
        `_bhyve_cd_cmd`.
    """
    mapping = _env_or_os(env)
    workdir = mapping.get("BHYVE_LINUX_WORKDIR", "")
    home = _home_dir(mapping)
    target_dir = ""
    if not skip_pwd:
        if workdir:
            base = workdir.rstrip("/") or "/"
            target_dir = pwd if _is_under_base(pwd, base) else workdir
        elif home and _is_under_base(pwd, home):
            target_dir = pwd

    combined_raw = (
        mapping.get("RAW_TTY", "")
        + mapping.get("LC_RAW_TTY", "")
        + mapping.get("UNIVERSAL_RAW_TTY", "")
    )
    raw = is_raw_tty or any(tok in combined_raw for tok in _RAW_TTY_TOKENS)

    null_known_hosts = "NUL" if os.name == "nt" else "/dev/null"
    tty_env = "export HOST_OS=FreeBSD; "
    ssh_opts = (
        "-o ConnectTimeout=5 -o StrictHostKeyChecking=no "
        f"-o UserKnownHostsFile={null_known_hosts} "
        f"-o GlobalKnownHostsFile={null_known_hosts} -o LogLevel=ERROR "
        "-o SendEnv=HOST_OS -o SetEnv=HOST_OS=FreeBSD"
    )
    if raw:
        tty_env += (
            "export RAW_TTY=1 LC_RAW_TTY=1 UNIVERSAL_RAW_TTY=1; "
            "unset COLORTERM; "
        )
        ssh_opts += " -o SendEnv=LC_RAW_TTY -o SetEnv=LC_RAW_TTY=1"

    term = mapping.get("TERM", "")
    if raw:
        tty_term = ""
    elif mapping.get("INSIDE_EMACS", ""):
        tty_term = "export TERM=xterm-256color COLORTERM=truecolor; "
    elif term == "linux" or term.startswith(("cons25", "wvt25")):
        tty_term = 'export COLORTERM="${COLORTERM:-truecolor}"; '
    else:
        tty_term = "export TERM=xterm-256color COLORTERM=truecolor; "

    path_prefix = f'{tty_env}{tty_term}export PATH="{_BHYVE_STATIC_PATH}";'
    if skip_pwd:
        cd_cmd = 'cd ~ 2> "/dev/null" || true; '
    elif target_dir:
        cd_cmd = f'cd -- {shlex.quote(target_dir)} 2> "/dev/null" || true; '
    else:
        cd_cmd = ""

    return {
        "_bhyve_target_dir": target_dir,
        "_bhyve_tty": "-t" if is_tty else "",
        "_bhyve_tty_env": tty_env,
        "_bhyve_ssh_opts": ssh_opts,
        "_bhyve_tty_term": tty_term,
        "_bhyve_path_prefix": path_prefix,
        "_bhyve_cd_cmd": cd_cmd,
    }


def _cygpath_unix(win_path: str) -> str:
    """Convert a Windows path to a POSIX path via `cygpath` when available.

    Args:
        win_path: Windows-formatted path string.

    Returns:
        Converted POSIX path, or empty string if conversion is unavailable.
    """
    if not win_path or not shutil.which("cygpath"):
        return ""
    try:
        proc = subprocess.run(
            ["cygpath", "-u", win_path],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            check=False,
        )
        return proc.stdout.strip() if proc.returncode == 0 else ""
    except OSError:
        return ""


def _setup_roots(
    env: Mapping[str, str], win_home: str = ""
) -> list[str]:
    """Return ordered candidate directories for a Setup repository clone.

    Args:
        env: Environment mapping to inspect.
        win_home: Optional MSYS2/Cygwin POSIX path for `USERPROFILE`.

    Returns:
        List of non-empty candidate Setup root paths in precedence order.
    """
    home = _home_dir(env)
    ws_root = env.get("WORKSPACE_DIR", "") or os.path.join(home, "Workspace")
    raw = [
        env.get("SETUP_DIR", ""),
        "/usr/local/share/setup",
        os.path.join(home, ".local", "share", "setup") if home else "",
        os.path.join(win_home, ".local", "share", "setup") if win_home else "",
        os.path.join(ws_root, "Environment", "Setup"),
        os.path.join(home, "Workspace", "Environment", "Setup") if home else "",
        (
            os.path.join(win_home, "Workspace", "Environment", "Setup")
            if win_home
            else ""
        ),
        os.path.join(home, ".config", "setup") if home else "",
        os.path.join(home, ".setup") if home else "",
    ]
    return [item for item in raw if item]


def find_setup_vm_tool(
    script_name: str,
    win_home: str = "",
    env: Mapping[str, str] | None = None,
) -> str:
    """Locate SCRIPT_NAME under `common/vm/` in standard Setup directories.

    Args:
        script_name: File basename inside `Setup/common/vm/`.
        win_home: Optional POSIX path derived from `USERPROFILE` on Windows.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        First matching existing file path, or empty string when not found.
    """
    mapping = _env_or_os(env)
    resolved_win = win_home or _cygpath_unix(mapping.get("USERPROFILE", ""))
    for root in _setup_roots(mapping, resolved_win):
        candidate = os.path.join(root, "common", "vm", script_name)
        if os.path.isfile(candidate):
            return candidate
    return ""


def find_setup_python_runtime(
    win_home: str = "", env: Mapping[str, str] | None = None
) -> str:
    """Locate `common/cli/python-runtime.sh` across standard Setup paths.

    Args:
        win_home: Optional POSIX path derived from `USERPROFILE` on Windows.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        First matching existing file path, or empty string when not found.
    """
    mapping = _env_or_os(env)
    resolved_win = win_home or _cygpath_unix(mapping.get("USERPROFILE", ""))
    for root in _setup_roots(mapping, resolved_win):
        candidate = os.path.join(root, "common", "cli", "python-runtime.sh")
        if os.path.isfile(candidate):
            return candidate
    return ""


def find_pwsh(
    local_app_data: str = "", env: Mapping[str, str] | None = None
) -> str:
    """Locate a PowerShell executable in PATH or standard Windows locations.

    Args:
        local_app_data: Optional POSIX path derived from `LOCALAPPDATA`.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Executable name or path, or empty string when unavailable.
    """
    mapping = _env_or_os(env)
    path_env = mapping.get("PATH")
    for exe in ("pwsh.exe", "pwsh"):
        if shutil.which(exe, path=path_env):
            return exe
    resolved_la = local_app_data or _cygpath_unix(
        mapping.get("LOCALAPPDATA", "")
    )
    fallbacks = [
        (
            os.path.join(resolved_la, "Microsoft", "WindowsApps", "pwsh.exe")
            if resolved_la
            else ""
        ),
        "/c/Program Files/PowerShell/7/pwsh.exe",
        "powershell.exe",
        "/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe",
    ]
    for candidate in fallbacks:
        if not candidate:
            continue
        if (os.path.isfile(candidate) and os.access(candidate, os.X_OK)) or (
            shutil.which(candidate, path=path_env)
        ):
            return candidate
    return ""


def find_vault_dir(env: Mapping[str, str] | None = None) -> str:
    """Locate a local Vault Git repository directory.

    Args:
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        First directory containing a `.git` entry, or empty string when absent.
    """
    mapping = _env_or_os(env)
    home = _home_dir(mapping)
    ws_root = mapping.get("WORKSPACE_DIR", "") or os.path.join(home, "Workspace")
    candidates = [
        mapping.get("VAULT_DIR", ""),
        os.path.join(home, ".local", "share", "vault") if home else "",
        os.path.join(ws_root, "Environment", "Vault"),
        os.path.join(home, "Workspace", "Environment", "Vault") if home else "",
    ]
    for candidate in candidates:
        if candidate and os.path.exists(os.path.join(candidate, ".git")):
            return candidate
    return ""


def find_vault_key(env: Mapping[str, str] | None = None) -> str:
    """Locate the first readable Vault unlock key file.

    Args:
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Path to the first readable key file, or empty string when absent.
    """
    mapping = _env_or_os(env)
    home = _home_dir(mapping)
    candidates = [
        mapping.get("VAULT_KEY_PATH", ""),
        os.path.join(home, ".config", "vault", "vault.key") if home else "",
        os.path.join(home, ".local", "share", "vault.key") if home else "",
        os.path.join(home, ".ssh", "vault.key") if home else "",
        os.path.join(home, "vault.key") if home else "",
    ]
    for candidate in candidates:
        if candidate and os.path.isfile(candidate) and os.access(candidate, os.R_OK):
            return candidate
    return ""


def find_debootstrap_script(suite: str, roots: tuple[str, ...] | None = None) -> str:
    """Locate a debootstrap script matching SUITE, `sid`, or `stable`.

    Args:
        suite: Target distribution codename.
        roots: Optional base directories overriding standard debootstrap paths.

    Returns:
        First matching script path, or empty string when none exists.
    """
    search_roots = roots or (
        "/usr/local/share/debootstrap/scripts",
        "/usr/share/debootstrap/scripts",
    )
    for base in search_roots:
        for name in (suite, "sid", "stable"):
            if not name:
                continue
            candidate = os.path.join(base, name)
            if os.path.isfile(candidate):
                return candidate
    return ""


def read_jail_ip(
    jail_name: str,
    bastille_root: str = "/usr/local/bastille/jails",
) -> str:
    """Extract the `ip4.addr` IPv4 string from a Bastille jail configuration.

    Args:
        jail_name: Bastille jail name.
        bastille_root: Base directory holding `<jail>/jail.conf`.

    Returns:
        Digits-and-dots IPv4 string, or empty string when missing or unreadable.
    """
    conf = Path(bastille_root) / jail_name / "jail.conf"
    try:
        text = conf.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""
    for line in text.splitlines():
        if "ip4.addr" in line and "=" in line:
            rhs = line.split("=", 1)[1]
            cleaned = re.sub(r"[^0-9.]", "", rhs)
            if cleaned:
                return cleaned
    return ""


def alloc_jail_ip(
    target_name: str = "",
    jls_output: str = "",
    bastille_root: str = "/usr/local/bastille/jails",
    linux_jails_root: str = "/compat/linux-jails",
    env: Mapping[str, str] | None = None,
) -> str:
    """Allocate a free `192.168.10.10..250` IPv4 address for a FreeBSD jail.

    Args:
        target_name: Optional jail name receiving `.10` when matching
            `${FREEBSD_JAIL_NAME:-freebsd}` and unused.
        jls_output: Raw whitespace-delimited IP output from `jls ip4.addr`.
        bastille_root: Directory containing Bastille `<jail>/jail.conf` files.
        linux_jails_root: Directory containing Linuxulator `<jail>/.lxc-ip`.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        First unused address in `192.168.10.10..250`, falling back to
        `"192.168.10.10"` when the range is exhausted.
    """
    mapping = _env_or_os(env)
    used: set[str] = set()
    bastille_path = Path(bastille_root)
    if bastille_path.is_dir():
        for conf in sorted(bastille_path.glob("*/jail.conf")):
            ip = read_jail_ip(conf.parent.name, bastille_root)
            if ip:
                used.add(ip)
    linux_path = Path(linux_jails_root)
    if linux_path.is_dir():
        for ip_file in sorted(linux_path.glob("*/.lxc-ip")):
            try:
                ip = ip_file.read_text(encoding="utf-8", errors="replace").strip()
            except OSError:
                continue
            if ip.startswith("192.168.10."):
                used.add(ip)
    for token in jls_output.split():
        if token.startswith("192.168.10."):
            used.add(token)

    default_jail = mapping.get("FREEBSD_JAIL_NAME", "") or "freebsd"
    if target_name == default_jail and "192.168.10.10" not in used:
        return "192.168.10.10"
    for octet in range(10, 251):
        candidate = f"192.168.10.{octet}"
        if candidate not in used:
            return candidate
    return "192.168.10.10"


def resolve_vm_dir(
    sysrc_vm_dir: str = "",
    zfs_mountpoint: str = "",
    env: Mapping[str, str] | None = None,
) -> str:
    """Resolve the FreeBSD `vm-bhyve` datastore root directory.

    Args:
        sysrc_vm_dir: Output of `sysrc -qn vm_dir`.
        zfs_mountpoint: Output of `zfs get -H -o value mountpoint <dataset>`.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Resolved absolute directory path, defaulting to `"/zroot/vm"`.
    """
    mapping = _env_or_os(env)
    explicit = mapping.get("VM_ROOT", "")
    if explicit:
        return explicit
    cleaned = sysrc_vm_dir.strip()
    if cleaned.startswith("zfs:"):
        dataset = cleaned[4:]
        mp = zfs_mountpoint.strip()
        if mp and mp not in ("none", "legacy"):
            return mp
        return f"/{dataset}"
    if cleaned.startswith("/"):
        return cleaned
    return "/zroot/vm"
