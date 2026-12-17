# ----------------------------------------------------------------
# Module: Pure Helpers for Cross-Platform Package Updaters
# ----------------------------------------------------------------
"""Declarative resolution, filtering, and validation for `packages.sh`."""

from __future__ import annotations

import os
import re
import shlex
from collections.abc import Collection, Sequence
from pathlib import Path

import _compat

_PKG_TOKEN_RE = re.compile(r"^[A-Za-z0-9@_+][A-Za-z0-9@._+-]*$")

DEFAULT_XDG_DATA_DIRS = "/usr/local/share:/usr/share"
FLATPAK_EXPORTS_DIR = "/var/lib/flatpak/exports/share"
DEFAULT_COMPAT_GODEBUG = "netdns=go,asyncpreemptoff=1"

_DISTRO_EXACT_FAMILIES = _compat.frozen_mapping(
    {
        "arch": "arch",
        "manjaro": "arch",
        "endeavouros": "arch",
        "garuda": "arch",
        "cachyos": "arch",
        "artix": "arch",
        "debian": "debian",
        "devuan": "debian",
        "ubuntu": "debian",
        "kubuntu": "debian",
        "xubuntu": "debian",
        "lubuntu": "debian",
        "linuxmint": "debian",
        "pop": "debian",
        "raspbian": "debian",
        "kali": "debian",
        "parrot": "debian",
        "tails": "debian",
        "mx": "debian",
        "zorin": "debian",
        "elementary": "debian",
        "neon": "debian",
        "fedora": "fedora",
        "rhel": "fedora",
        "centos": "fedora",
        "rocky": "fedora",
        "nobara": "fedora",
        "ol": "fedora",
        "amzn": "fedora",
        "azurelinux": "fedora",
        "mariner": "fedora",
        "qubes": "fedora",
        "sles": "suse",
        "void": "void",
        "alpine": "alpine",
        "gentoo": "gentoo",
        "funtoo": "gentoo",
        "calculate": "gentoo",
        "nixos": "nixos",
        "solus": "solus",
        "slackware": "slackware",
        "guix": "guix",
        "openwrt": "embedded",
        "freebsd": "bsd",
        "ghostbsd": "bsd",
        "nomadbsd": "bsd",
        "openbsd": "bsd",
        "netbsd": "bsd",
        "omnios": "illumos",
        "smartos": "illumos",
        "openindiana": "illumos",
        "illumos": "illumos",
        "macos": "darwin",
        "windows": "windows",
    }
)

_FAMILY_MANAGERS = _compat.frozen_mapping(
    {
        "arch": (("pacman", "pacman"),),
        "debian": (("apt", "apt"),),
        "fedora": (("dnf", "dnf"), ("tdnf", "tdnf")),
        "suse": (("zypper", "zypper"),),
        "void": (("xbps-install", "xbps"),),
        "alpine": (("apk", "apk"),),
        "gentoo": (("emerge", "emerge"),),
        "nixos": (("nixos-rebuild", "nix"),),
        "solus": (("eopkg", "eopkg"),),
        "slackware": (("slackpkg", "slackpkg"),),
        "guix": (("guix", "guix"),),
        "embedded": (("opkg", "opkg"),),
    }
)

_OS_MANAGERS = _compat.frozen_mapping(
    {
        "freebsd": (("pkg", "pkg"),),
        "openbsd": (("pkg_add", "pkg-add"),),
        "netbsd": (("pkgin", "pkgin"),),
        "macos": (("brew", "brew"),),
        "windows": (("pacman", "pacman"),),
    }
)

_DRY_RUN_TEMPLATES = _compat.frozen_mapping(
    {
        "pacman": (True, "pacman --noconfirm -Syu"),
        "apt": (True, "apt update && apt full-upgrade --yes"),
        "dnf": (True, "dnf upgrade --assumeyes"),
        "tdnf": (True, "tdnf upgrade --refresh -y"),
        "zypper": (True, "zypper --non-interactive update"),
        "xbps": (True, "xbps-install --yes -Su"),
        "apk": (True, "apk update && apk upgrade"),
        "emerge": (True, "emerge --sync && emerge -uDN @world"),
        "nix": (True, "nixos-rebuild switch --upgrade"),
        "eopkg": (True, "eopkg upgrade"),
        "slackpkg": (True, "slackpkg update && slackpkg upgrade-all"),
        "guix": (False, "guix pull && guix package -u"),
        "opkg": (True, "opkg update && opkg upgrade"),
        "pkg": (True, "pkg update && pkg upgrade -U --yes"),
        "pkg-add": (True, "pkg_add -u"),
        "pkgin": (True, "pkgin -y update && pkgin -y upgrade"),
        "ips": (True, "pkg refresh && pkg update"),
        "brew": (False, "brew update && brew upgrade"),
    }
)

_UPDATE_AGY_HELP = """\
Uso: update-agy [opções] (alias: upagy)

Atualiza o binário do Antigravity CLI (agy update), elevando privilégios quando necessário.

Opções:
  -s, --status    Exibe a versão atual e o caminho do binário sem atualizar
  -n, --dry-run   Simula o comando de atualização sem executá-lo
  -h, --help      Exibe esta ajuda"""

_UPDATE_SYSTEM_HELP = """\
Uso: update-system [opções] (alias: upsys)

Atualiza pacotes nativos do sistema operacional (dnf, apt, pacman, pkg, brew, etc.).

Opções:
  -s, --status        Audita atualizações disponíveis sem instalar
  -n, --dry-run       Simula a atualização sem aplicar alterações
  -y, --yes           Confirma automaticamente
  -h, --help          Exibe esta ajuda
  -i, --info          Exibe metadados do comando"""


def parse_os_release(text: str) -> dict[str, str]:
    """Parse `KEY=VALUE` assignments from `/etc/os-release` TEXT.

    Args:
        text: Raw file contents of `/etc/os-release`.

    Returns:
        Dictionary mapping uppercase keys to unquoted string values.
    """
    result: dict[str, str] = {}
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
            value = value[1:-1]
        result[key] = value
    return result


def detect_distro_family(
    os_name: str,
    os_release_text: str = "",
    existing_paths: Collection[str] = (),
) -> str:
    """Classify the distribution family matching `core/detect.sh`.

    Args:
        os_name: Normalized OS identifier (`linux`, `freebsd`, `macos`, `windows`, ...).
        os_release_text: Contents of `/etc/os-release` when present.
        existing_paths: Legacy release marker paths present on the filesystem.

    Returns:
        Canonical distro family name or `"unknown"`.
    """
    if os_name in ("freebsd", "openbsd", "netbsd"):
        return "bsd"
    if os_name == "illumos":
        return "illumos"
    if os_name == "macos":
        return "darwin"
    if os_name == "windows":
        return "windows"
    fields = parse_os_release(os_release_text)
    distro_id = fields.get("ID", "").strip().lower()
    distro_like = fields.get("ID_LIKE", "").strip().lower()
    if not distro_id:
        paths = set(existing_paths)
        if "/etc/arch-release" in paths:
            distro_id = "arch"
        elif "/etc/devuan_version" in paths:
            distro_id = "devuan"
        elif "/etc/oracle-release" in paths:
            distro_id = "ol"
        elif "/etc/debian_version" in paths:
            distro_id = "debian"
    if distro_id in _DISTRO_EXACT_FAMILIES:
        return _DISTRO_EXACT_FAMILIES[distro_id]
    if distro_id.startswith("alma"):
        return "fedora"
    if distro_id.startswith("opensuse"):
        return "suse"
    for needle, family in (
        ("arch", "arch"),
        ("debian", "debian"),
        ("ubuntu", "debian"),
        ("fedora", "fedora"),
        ("rhel", "fedora"),
        ("suse", "suse"),
        ("gentoo", "gentoo"),
    ):
        if needle in distro_like:
            return family
    return "unknown"


def detect_distro_family_from_host(os_name: str, root: str = "/") -> str:
    """Detect distro family by reading release markers beneath ROOT.

    Args:
        os_name: Normalized OS identifier.
        root: Filesystem root (defaults to `"/"`).

    Returns:
        Canonical distro family name or `"unknown"`.
    """
    if os_name != "linux":
        return detect_distro_family(os_name)
    base = Path(root)
    os_release_path = base / "etc" / "os-release"
    os_release_text = ""
    try:
        os_release_text = os_release_path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        os_release_text = ""
    markers = (
        "/etc/arch-release",
        "/etc/devuan_version",
        "/etc/oracle-release",
        "/etc/debian_version",
    )
    existing = [marker for marker in markers if (base / marker.lstrip("/")).is_file()]
    return detect_distro_family(os_name, os_release_text, existing)


def resolve_system_manager(
    distro_family: str,
    os_name: str,
    available_bins: Collection[str],
    is_ips_release: bool = False,
) -> str:
    """Select the native package manager key for DISTRO_FAMILY and OS_NAME.

    Args:
        distro_family: Canonical distro family from `detect_distro_family`.
        os_name: Normalized OS identifier.
        available_bins: Set of executable names found on `PATH`.
        is_ips_release: Whether `/etc/release` identifies OmniOS/OpenIndiana/Solaris.

    Returns:
        Manager key (suffix of `update-<key>`) or `""` when unsupported.
    """
    bins = set(available_bins)
    family_candidates = _FAMILY_MANAGERS.get(distro_family)
    if family_candidates is not None:
        for binary, key in family_candidates:
            if binary in bins:
                return key
        return ""
    if os_name == "illumos":
        if is_ips_release and "pkg" in bins:
            return "ips"
        if "pkgin" in bins:
            return "pkgin"
        if "pkg" in bins:
            return "ips"
        return ""
    for binary, key in _OS_MANAGERS.get(os_name, ()):
        if binary in bins:
            return key
    return ""


def parse_package_tokens(raw_text: str) -> list[str]:
    """Extract validated, deduplicated package names from RAW_TEXT.

    Args:
        raw_text: Whitespace- or newline-separated output (e.g. `pacman -Qtdq`).

    Returns:
        Ordered list of package names matching safe package identifier syntax.
    """
    seen: set[str] = set()
    tokens: list[str] = []
    for token in raw_text.split():
        if token in seen:
            continue
        if not _PKG_TOKEN_RE.match(token):
            continue
        seen.add(token)
        tokens.append(token)
    return tokens


def quote_package_tokens(raw_text: str) -> str:
    """Return a POSIX-shell-quoted argument string for package tokens in RAW_TEXT.

    Args:
        raw_text: Whitespace- or newline-separated package listing.

    Returns:
        Space-separated `shlex.quote`d package names, or `""` when empty.
    """
    return " ".join(shlex.quote(tok) for tok in parse_package_tokens(raw_text))


def filter_system_args(args: Sequence[str]) -> tuple[str, list[str]]:
    """Parse common flags and return `(mode, passthrough_args)`.

    Consumes `-h`/`--help`, `-i`/`--info`, `-s`/`--status`, `-n`/`--dry-run`,
    and `-y`/`--yes` so native managers and `update-ports` never receive
    unsupported generic flags.

    Args:
        args: Raw CLI arguments passed to `update-system` or `update-packages`.

    Returns:
        Tuple `(mode, passthrough_args)`.
    """
    mode = "update"
    passthrough: list[str] = []
    for arg in args:
        if arg in ("--help", "-h"):
            return "help", []
        if arg in ("--info", "-i"):
            return "info", []
        if arg in ("--status", "-s"):
            mode = "status"
        elif arg in ("--dry-run", "-n"):
            mode = "dry-run"
        elif arg in ("--yes", "-y"):
            continue
        else:
            passthrough.append(arg)
    return mode, passthrough


def extract_ports_branch(args: Sequence[str]) -> str:
    """Return the last non-flag positional token from ARGS for `update-ports`.

    Args:
        args: Raw or filtered arguments passed to `update-system`.

    Returns:
        Positional branch token, or `""` when only flags or no arguments exist.
    """
    branch = ""
    for arg in args:
        if arg.startswith("-"):
            continue
        branch = arg
    return branch


def format_system_dry_run(
    manager: str,
    os_name: str,
    escalator: str,
    extra_args: Sequence[str] = (),
) -> str:
    """Format the `[DRY-RUN]` preview line for native MANAGER.

    Args:
        manager: Resolved package manager key.
        os_name: Normalized OS identifier.
        escalator: Escalator label (defaults to `"doas/sudo"` when empty).
        extra_args: Optional pass-through arguments.

    Returns:
        Formatted preview string.

    Raises:
        ValueError: When MANAGER is unknown.
    """
    entry = _DRY_RUN_TEMPLATES.get(manager)
    if entry is None:
        raise ValueError(f"Gerenciador desconhecido: {manager}")
    need_root, template = entry
    if manager == "pacman" and os_name == "windows":
        need_root = False
    suffix = (" " + " ".join(extra_args)) if extra_args else ""
    if need_root:
        prefix = escalator or "doas/sudo"
        return f"[DRY-RUN] {prefix} {template}{suffix}"
    return f"[DRY-RUN] {template}{suffix}"


def ensure_colon_entry(
    current: str,
    entry: str,
    default: str = DEFAULT_XDG_DATA_DIRS,
) -> str:
    """Append ENTRY to colon-separated CURRENT only when not already present.

    Args:
        current: Existing colon-separated path string (may be empty).
        entry: Directory path to ensure.
        default: Base string used when CURRENT is empty.

    Returns:
        Colon-separated path string containing ENTRY without duplicating it.
    """
    base = current or default
    parts = base.split(":") if base else []
    if entry in parts:
        return base
    if not base:
        return entry
    return f"{base}:{entry}"


def agy_candidate_paths(home: str) -> tuple[str, ...]:
    """Return the fallback executable paths searched for `agy`.

    Args:
        home: User home directory path.

    Returns:
        Ordered tuple of candidate `agy` binary paths.
    """
    return (
        "/usr/local/bin/agy",
        os.path.join(home, ".gemini", "antigravity-cli", "bin", "agy"),
        os.path.join(home, ".local", "bin", "agy"),
    )


def resolve_agy_bin(
    pre_resolved: str,
    home: str,
    candidates: Sequence[str] | None = None,
) -> str:
    """Locate the first executable `agy` binary from PRE_RESOLVED or fallback paths.

    Args:
        pre_resolved: Path returned by shell binary resolver (may be empty).
        home: User home directory path.
        candidates: Optional override candidate sequence for testing.

    Returns:
        Path to an executable `agy` file, or `""` when none is found.
    """
    if pre_resolved and os.access(pre_resolved, os.X_OK):
        return pre_resolved
    search_list = agy_candidate_paths(home) if candidates is None else candidates
    for candidate in search_list:
        if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    return ""


def agy_godebug(env_value: str) -> str:
    """Return the effective `GODEBUG` setting for running `agy` on FreeBSD.

    Args:
        env_value: Current `COMPAT_GODEBUG` value (may be empty).

    Returns:
        ENV_VALUE when non-empty, otherwise `DEFAULT_COMPAT_GODEBUG`.
    """
    return env_value or DEFAULT_COMPAT_GODEBUG


def has_ports_repo(
    portsdir: str = "",
    extra_roots: Sequence[str] | None = None,
) -> bool:
    """Return True when any FreeBSD Ports directory contains a `.git` entry.

    Uses `os.path.exists` so `.git` gitlink files (submodules/worktrees) count.

    Args:
        portsdir: Optional `PORTSDIR` override path.
        extra_roots: Optional override root directories for testing.

    Returns:
        True when at least one candidate Ports tree has a `.git` file or directory.
    """
    roots = (
        ["/usr/ports", "/usr/local/ports"]
        if extra_roots is None
        else list(extra_roots)
    )
    if portsdir:
        roots.append(portsdir)
    return any(os.path.exists(os.path.join(root, ".git")) for root in roots if root)


def render_help(command: str) -> str:
    """Render the localized Portuguese `--help` text for COMMAND.

    Args:
        command: Either `"agy"` or `"system"`.

    Returns:
        Multi-line help text without a trailing newline.

    Raises:
        ValueError: When COMMAND is not recognized.
    """
    if command == "agy":
        return _UPDATE_AGY_HELP
    if command == "system":
        return _UPDATE_SYSTEM_HELP
    raise ValueError(f"Comando de pacotes desconhecido: {command}")
