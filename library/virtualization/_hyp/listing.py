# ----------------------------------------------------------------
# Module: Backend Output Parsing, Candidate Filtering & Tables
# ----------------------------------------------------------------
"""Parsers for VM/container backend listings, pickers, and tabular output."""

from __future__ import annotations

import os
import re
import unicodedata

import _compat
import _ui
import re
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Iterable, Mapping

from . import defaults

_VM_CONF_RX = re.compile(r'^vm\s+"([^"]+)"')
_OS_RELEASE_ID_RX = re.compile(r"^ID=(.+)$")


def _strip_root_basename(path: str) -> str:
    """Return the final component of PATH after stripping a trailing `/root`.

    Args:
        path: Filesystem path string reported by a container backend.

    Returns:
        Basename string, or empty string when PATH is empty.
    """
    cleaned = path[:-5] if path.endswith("/root") else path
    cleaned = cleaned.rstrip("/")
    return os.path.basename(cleaned) if cleaned else ""


_CSI_RE = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")
_KIND_TO_OS = _compat.frozen_mapping({
    "lx": "linux",
    "lxc": "linux",
    "fb": "freebsd",
    "fbc": "freebsd",
    "ob": "openbsd",
    "nb": "netbsd",
    "ix": "illumos",
    "ixc": "illumos",
    "wn": "windows",
    "mx": "macos",
    "ad": "android",
})


def _display_width(text: str) -> int:
    """Compute terminal cell width of TEXT ignoring ANSI CSI sequences.

    Args:
        text: Input string possibly containing ANSI SGR or Nerd Font glyphs.

    Returns:
        Estimated monospace display width in terminal cells.
    """
    clean = _CSI_RE.sub("", text)
    width = 0
    for ch in clean:
        cat = unicodedata.category(ch)
        if cat in ("Mn", "Me", "Cf"):
            continue
        if cat == "Co":
            width += 1
        elif unicodedata.east_asian_width(ch) in ("W", "F"):
            width += 2
        else:
            width += 1
    return width


def _pad_cell(text: str, width: int) -> str:
    """Right-pad TEXT with spaces to WIDTH terminal cells.

    Args:
        text: Cell content string.
        width: Minimum terminal cell width.

    Returns:
        Space-padded string preserving alignment with PUA glyphs.
    """
    pad = max(0, width - _display_width(text))
    return f"{text}{' ' * pad}"


def _resolve_row_icon(name: str, kind: str, info: str = "") -> str:
    """Resolve a canonical Nerd Font OS icon prefix for a VM/container row.

    Args:
        name: Instance name.
        kind: Guest/container type code (`lx`, `fb`, `lxc`, `fbc`, etc.).
        info: Optional info column (may contain Linux distro such as `alpine`).

    Returns:
        Nerd Font glyph plus trailing space.
    """
    lower_name = name.lower()
    lower_info = info.lower()
    for token in ("debian", "devuan", "rocky", "alpine", "fedora", "ubuntu", "arch", "artix", "void"):
        if token in lower_name or token in lower_info:
            return _ui.os_icon(token, fallback_os="linux", raw=True)
    os_key = _KIND_TO_OS.get(kind.lower(), "")
    if os_key:
        return _ui.os_icon(os_key, fallback_os=os_key, raw=True)
    return _ui.os_icon("unix", raw=True)


def table_header(use_icons: bool = False) -> str:
    """Return the two-line canonical VM and container listing table header.

    Args:
        use_icons: Widen the NAME column by 2 cells when OS icons are active.

    Returns:
        Header and separator lines joined by a single newline.
    """
    name_w = 18 if use_icons else 16
    header = (
        f"{'NAME':<{name_w}} {'TYPE':<5} {'ENGINE':<8} "
        f"{'STATE':<10} {'IP':<16} INFO"
    )
    sep = (
        f"{'-' * name_w} {'-' * 5} {'-' * 8} "
        f"{'-' * 10} {'-' * 16} {'-' * 20}"
    )
    return f"{header}\n{sep}"


def format_row(
    name: str,
    kind: str,
    engine: str,
    state: str,
    ip: str,
    info: str,
    use_icons: bool = False,
) -> str:
    """Format a single VM or container entry aligned to `table_header`.

    Args:
        name: Instance name.
        kind: Short guest/container type code (`lx`, `fb`, `fbc`, `lxc`, etc.).
        engine: Backend identifier (`kvm`, `bhyve`, `incus`, `bastille`, etc.).
        state: Instance state string.
        ip: IPv4/IPv6 address, replaced with `"-"` when empty.
        info: Trailing descriptive metadata column.
        use_icons: Prepend a canonical BMP OS glyph before NAME when True.

    Returns:
        Single formatted table row without a trailing newline.
    """
    display_ip = ip or "-"
    name_w = 18 if use_icons else 16
    display_name = f"{_resolve_row_icon(name, kind, info)}{name}" if use_icons else name
    return (
        f"{_pad_cell(display_name, name_w)} {kind:<5} {engine:<8} "
        f"{state:<10} {display_ip:<16} {info}"
    )


def dedup_lines(raw: str) -> list[str]:
    """Return non-blank lines from RAW in first-seen order without duplicates.

    Args:
        raw: Multiline text string.

    Returns:
        Deduplicated list of lines containing at least one non-whitespace char.
    """
    seen: set[str] = set()
    items: list[str] = []
    for line in raw.splitlines():
        if not line.strip() or line in seen:
            continue
        seen.add(line)
        items.append(line)
    return items


def parse_virsh_list(raw: str) -> list[tuple[str, str]]:
    """Parse `virsh list --all` output into `(name, state)` tuples.

    Tolerates two-column mock rows without a state column.

    Args:
        raw: Stdout from `virsh list --all`.

    Returns:
        List of `(domain_name, state)` pairs skipping the two header lines.
    """
    rows: list[tuple[str, str]] = []
    for line in raw.splitlines()[2:]:
        parts = line.split()
        if len(parts) < 2 or not parts[1]:
            continue
        state = " ".join(parts[2:])
        rows.append((parts[1], state))
    return rows


def parse_virsh_domifaddr(raw: str) -> str:
    """Extract the first IPv4 address (without CIDR) from `virsh domifaddr`.

    Args:
        raw: Stdout from `virsh domifaddr <vm>`.

    Returns:
        IPv4 address string, or empty string when none is listed.
    """
    for line in raw.splitlines():
        parts = line.split()
        if len(parts) >= 4 and parts[2] == "ipv4":
            return parts[3].split("/", 1)[0]
    return ""


def parse_vm_list(raw: str) -> list[tuple[str, str, str, str]]:
    """Parse FreeBSD `vm list` output into `(name, cpu, mem, state)` tuples.

    Args:
        raw: Stdout from `vm list`.

    Returns:
        List of `(name, cpu, memory, state)` tuples skipping the header line.
    """
    rows: list[tuple[str, str, str, str]] = []
    for line in raw.splitlines()[1:]:
        parts = line.split()
        if len(parts) < 2 or not parts[0]:
            continue
        cpu = parts[3] if len(parts) >= 4 else ""
        mem = parts[4] if len(parts) >= 5 else ""
        state = " ".join(parts[7:]) if len(parts) >= 8 else parts[-1]
        rows.append((parts[0], cpu, mem, state))
    return rows


def vm_list_contains(raw: str, target: str) -> bool:
    """Return True when TARGET appears in the `NAME` column of `vm list`.

    Args:
        raw: Stdout from `vm list`.
        target: VM name to search for.

    Returns:
        True when found on any line after the header, else False.
    """
    if not target:
        return False
    for line in raw.splitlines()[1:]:
        parts = line.split()
        if parts and parts[0] == target:
            return True
    return False


def vm_list_state_matches(
    raw: str, target: str, states: Iterable[str]
) -> bool:
    """Return True when TARGET's row in `vm list` mentions any state token.

    Args:
        raw: Stdout from `vm list`.
        target: Exact VM name in column 1.
        states: Case-insensitive state tokens (for example, `("running",)`).

    Returns:
        True if a matching row contains any token in STATES, else False.
    """
    tokens = [tok.lower() for tok in states if tok]
    if not target or not tokens:
        return False
    for line in raw.splitlines():
        parts = line.split()
        if parts and parts[0] == target:
            low = line.lower()
            if any(tok in low for tok in tokens):
                return True
    return False


def parse_vm_info_vnc(raw: str) -> str:
    """Extract the VNC endpoint token from `vm info` output.

    Args:
        raw: Stdout from `vm info <vm>`.

    Returns:
        Endpoint string following `vnc:`, or empty string when absent.
    """
    for line in raw.splitlines():
        if "vnc:" in line:
            parts = line.split()
            if len(parts) >= 2:
                return parts[1]
    return ""


def zroot_dataset(sysrc_vm_dir: str) -> str:
    """Convert `sysrc -qn vm_dir` output into a ZFS dataset prefix.

    Args:
        sysrc_vm_dir: Raw `vm_dir` value (for example, `zfs:zroot/vm`).

    Returns:
        Dataset path without leading `zfs:` or `/`, defaulting to `"zroot/vm"`.
    """
    cleaned = sysrc_vm_dir.strip()
    if cleaned.startswith("zfs:"):
        cleaned = cleaned[4:]
    cleaned = cleaned.lstrip("/")
    return cleaned or "zroot/vm"


def list_vm_dirs(vm_root: str) -> list[str]:
    """List FreeBSD `vm-bhyve` VM names possessing `<name>/<name>.conf`.

    Args:
        vm_root: Base directory holding per-VM subdirectories.

    Returns:
        Sorted list of non-hidden VM directory names.
    """
    base = Path(vm_root)
    if not base.is_dir():
        return []
    names: list[str] = []
    for entry in sorted(base.iterdir(), key=lambda item: item.name):
        if entry.name.startswith(".") or not entry.is_dir():
            continue
        if (entry / f"{entry.name}.conf").is_file():
            names.append(entry.name)
    return names


def parse_vmctl_status(raw: str) -> list[tuple[str, str, str, str]]:
    """Parse OpenBSD `vmctl status` output into `(name, state, cpu, mem)`.

    Args:
        raw: Stdout from `vmctl status`.

    Returns:
        List of `(name, state, cpu, mem)` tuples skipping the header line.
    """
    rows: list[tuple[str, str, str, str]] = []
    for line in raw.splitlines()[1:]:
        parts = line.split()
        if not parts:
            continue
        name = parts[-1]
        state = parts[-2] if len(parts) >= 2 else ""
        cpu = parts[2] if len(parts) >= 3 else ""
        mem = parts[3] if len(parts) >= 4 else ""
        rows.append((name, state, cpu, mem))
    return rows


def parse_vm_conf(raw: str) -> list[str]:
    """Extract quoted VM names declared in OpenBSD `/etc/vm.conf`.

    Args:
        raw: Contents of `/etc/vm.conf`.

    Returns:
        List of VM names in declaration order.
    """
    names: list[str] = []
    for line in raw.splitlines():
        match = _VM_CONF_RX.match(line)
        if match:
            names.append(match.group(1))
    return names


def parse_lume_ls(raw: str) -> list[str]:
    """Extract VM names from `lume ls` output.

    Args:
        raw: Stdout from `lume ls`.

    Returns:
        List of VM names skipping the header line.
    """
    names: list[str] = []
    for line in raw.splitlines()[1:]:
        parts = line.split()
        if parts and parts[0]:
            names.append(parts[0])
    return names


def parse_tart_list(raw: str) -> list[str]:
    """Extract VM names from column 2 of `tart list` output.

    Args:
        raw: Stdout from `tart list`.

    Returns:
        List of VM names skipping the header line.
    """
    names: list[str] = []
    for line in raw.splitlines()[1:]:
        parts = line.split()
        if len(parts) >= 2 and parts[1]:
            names.append(parts[1])
    return names


def list_qemu_dirs(vms_root: str) -> list[str]:
    """List userland QEMU VM directories containing `disk0.qcow2` or `disk0.raw`.

    Args:
        vms_root: Base directory holding QEMU VM folders.

    Returns:
        Sorted list of VM directory basenames.
    """
    base = Path(vms_root)
    if not base.is_dir():
        return []
    names: list[str] = []
    for entry in sorted(base.iterdir(), key=lambda item: item.name):
        if not entry.is_dir():
            continue
        if (entry / "disk0.qcow2").is_file() or (entry / "disk0.raw").is_file():
            names.append(entry.name)
    return names


def parse_zadm_list(raw: str) -> list[tuple[str, str, str]]:
    """Parse OmniOS `zadm list` output into `(name, state, brand)` tuples.

    Args:
        raw: Stdout from `zadm list`.

    Returns:
        List of `(name, state, brand)` tuples skipping the header line.
    """
    rows: list[tuple[str, str, str]] = []
    for line in raw.splitlines()[1:]:
        parts = line.split()
        if len(parts) >= 3 and parts[0]:
            rows.append((parts[0], parts[1], parts[2]))
    return rows


def zadm_vm_exists(raw: str, target: str) -> bool:
    """Return True when TARGET is a `bhyve` guest in `zadm list` output.

    Args:
        raw: Stdout from `zadm list`.
        target: VM zone name.

    Returns:
        True when TARGET exists with brand `bhyve`, else False.
    """
    return any(
        name == target and brand == "bhyve"
        for name, _, brand in parse_zadm_list(raw)
    )


def parse_zoneadm_list(raw: str) -> list[tuple[str, str, str]]:
    """Parse `zoneadm list -cp` output into `(name, state, brand)` tuples.

    Args:
        raw: Colon-delimited stdout from `zoneadm list -cp`.

    Returns:
        List of `(name, state, brand)` tuples.
    """
    rows: list[tuple[str, str, str]] = []
    for line in raw.splitlines():
        parts = line.split(":")
        if len(parts) >= 6:
            rows.append((parts[1], parts[2], parts[5]))
    return rows


def zoneadm_vm_exists(raw: str, target: str) -> bool:
    """Return True when TARGET is a `bhyve` zone in `zoneadm list -cp`.

    Args:
        raw: Colon-delimited stdout from `zoneadm list -cp`.
        target: Zone name.

    Returns:
        True when TARGET exists with brand `bhyve`, else False.
    """
    return any(
        name == target and brand == "bhyve"
        for name, _, brand in parse_zoneadm_list(raw)
    )


def parse_zone_state(raw: str) -> str:
    """Extract the state field from `zoneadm -z <name> list -p` output.

    Args:
        raw: Colon-delimited stdout from `zoneadm list -p`.

    Returns:
        Third colon-delimited field of the first line, or empty string.
    """
    for line in raw.splitlines():
        parts = line.split(":")
        if len(parts) >= 3:
            return parts[2]
    return ""


def parse_hyperv_list(raw: str) -> list[tuple[str, str]]:
    """Parse pipe-delimited `Name|State` Hyper-V VM rows.

    Args:
        raw: Output emitted by PowerShell `Get-VM`.

    Returns:
        List of `(name, state)` tuples with carriage returns stripped.
    """
    rows: list[tuple[str, str]] = []
    for line in raw.replace("\r", "").splitlines():
        if not line:
            continue
        if "|" in line:
            name, state = line.split("|", 1)
        else:
            name, state = line, ""
        if name:
            rows.append((name, state))
    return rows


def parse_bastille_list(raw: str) -> list[tuple[str, str, str, str]]:
    """Parse `bastille list all` rows into `(name, state, ip, release)`.

    Extracts the jail name from the final path column (stripping `/root`),
    avoiding reliance on JIDs.

    Args:
        raw: Stdout from `bastille list all`.

    Returns:
        List of `(name, state, ip, release)` tuples skipping the header line.
    """
    rows: list[tuple[str, str, str, str]] = []
    for line in raw.splitlines()[1:]:
        parts = line.split()
        if len(parts) < 6 or not parts[0]:
            continue
        name = _strip_root_basename(parts[-1])
        if not name:
            continue
        state = parts[3]
        ip = parts[4]
        rel = parts[-2]
        rows.append((name, state, ip, rel))
    return rows


def parse_bastille_names(raw: str) -> list[str]:
    """Extract jail names from `bastille list all` output.

    Args:
        raw: Stdout from `bastille list all`.

    Returns:
        List of jail directory basenames skipping the header line.
    """
    names: list[str] = []
    for line in raw.splitlines()[1:]:
        parts = line.split()
        if not parts:
            continue
        name = _strip_root_basename(parts[-1])
        if name:
            names.append(name)
    return names


def bastille_exists(raw: str, target: str) -> bool:
    """Return True when TARGET matches a jail row in `bastille list all`.

    Matches the path basename (without `/root`), column 1, or column 2.

    Args:
        raw: Stdout from `bastille list all`.
        target: Jail name to verify.

    Returns:
        True when TARGET appears after the header line, else False.
    """
    if not target:
        return False
    for line in raw.splitlines()[1:]:
        parts = line.split()
        if not parts:
            continue
        if _strip_root_basename(parts[-1]) == target:
            return True
        if parts[0] == target or (len(parts) > 1 and parts[1] == target):
            return True
    return False


def _read_os_release_id(jail_dir: Path) -> str:
    """Read lowercase `ID` from `JAIL_DIR/etc/os-release`, or empty string.

    Args:
        jail_dir: Root directory of a Linuxulator jail.

    Returns:
        Unquoted lowercase distribution ID, or empty string when unreadable.
    """
    os_release = jail_dir / "etc" / "os-release"
    try:
        text = os_release.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""
    for line in text.splitlines():
        match = _OS_RELEASE_ID_RX.match(line)
        if match:
            return match.group(1).replace('"', "").strip().lower()
    return ""


def read_linux_jail_distro(jail_dir: str) -> str:
    """Return `"alpine-openrc"`, `"artix-openrc"`, or `"devuan-openrc"` for a Linuxulator jail.

    Args:
        jail_dir: Root directory of the Linuxulator jail.

    Returns:
        `"alpine-openrc"` when `ID=alpine`, `"artix-openrc"` when `ID=artix`,
        otherwise `"devuan-openrc"`.
    """
    os_id = _read_os_release_id(Path(jail_dir))
    if os_id == "alpine":
        return "alpine-openrc"
    if os_id == "artix":
        return "artix-openrc"
    return "devuan-openrc"


def list_linux_jails(
    root: str = "/compat/linux-jails",
    custom_distro: str = "",
    env: Mapping[str, str] | None = None,
) -> list[str]:
    """List FreeBSD Linuxulator jail names under ROOT, optionally filtered.

    Args:
        root: Base directory holding Linuxulator jails.
        custom_distro: Optional distro filter matching `CT_DISTRO`, `ID=`, or name.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Sorted list of matching jail directory names.
    """
    base = Path(root)
    if not base.is_dir():
        return []
    needle = custom_distro.strip().lower()
    names: list[str] = []
    for entry in sorted(base.iterdir(), key=lambda item: item.name):
        if not entry.is_dir():
            continue
        if needle:
            saved = defaults.container_state_read("linuxulator", entry.name, "CT_DISTRO", env).strip().lower()
            if saved:
                if saved != needle:
                    continue
            elif _read_os_release_id(entry) != needle and needle not in entry.name.lower():
                continue
        names.append(entry.name)
    return names


def match_container_distro(
    engine: str,
    name: str,
    custom_distro: str = "",
    env: Mapping[str, str] | None = None,
) -> bool:
    """Return whether container NAME matches CUSTOM_DISTRO.

    Prefers persisted `CT_DISTRO` metadata over legacy substring matching on
    NAME so custom-named containers resolve accurately.

    Args:
        engine: Container engine identifier (`incus`, `lxzone`, etc.).
        name: Candidate container instance name.
        custom_distro: Optional case-insensitive distro filter.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        True when CUSTOM_DISTRO is empty or matches the candidate.
    """
    needle = custom_distro.strip().lower()
    if not needle:
        return True
    saved = defaults.container_state_read(engine, name, "CT_DISTRO", env).strip().lower()
    if saved:
        return saved == needle
    return needle in name.lower()


def parse_incus_names(
    raw: str,
    custom_distro: str = "",
    env: Mapping[str, str] | None = None,
) -> list[str]:
    """Parse `incus list -c n -f csv` output with optional distro filter.

    Args:
        raw: One-name-per-line stdout from `incus list -c n -f csv`.
        custom_distro: Optional case-insensitive distro filter checked against
            persisted `CT_DISTRO` before falling back to NAME substring.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        List of matching container names.
    """
    names: list[str] = []
    for line in raw.splitlines():
        name = line.strip()
        if not name:
            continue
        if not match_container_distro("incus", name, custom_distro, env):
            continue
        names.append(name)
    return names


def parse_incus_csv(raw: str) -> list[tuple[str, str, str]]:
    """Parse `incus list -c ns4 --format csv` into `(name, state, ip)`.

    Args:
        raw: CSV stdout from `incus list -c ns4 --format csv`.

    Returns:
        List of `(name, state, ipv4)` tuples with interface suffixes removed.
    """
    rows: list[tuple[str, str, str]] = []
    for line in raw.splitlines():
        if not line:
            continue
        parts = line.split(",", 2)
        name = parts[0]
        if not name:
            continue
        state = parts[1] if len(parts) >= 2 else ""
        ip_raw = parts[2] if len(parts) >= 3 else ""
        ip = ip_raw.split()[0] if ip_raw.strip() else ""
        rows.append((name, state, ip))
    return rows


def parse_incus_ip(raw: str) -> str:
    """Extract the first IPv4 token from `incus list <name> -c 4 --format csv`.

    Args:
        raw: Stdout from `incus list <name> -c 4 --format csv`.

    Returns:
        First whitespace-delimited token of the first line, or empty string.
    """
    for line in raw.splitlines():
        parts = line.split()
        if parts:
            return parts[0]
    return ""


def list_android_envs(state_dir: str) -> list[str]:
    """List Android instance names from `android-*.env` files in STATE_DIR.

    Uses ASCII/codepoint ordering matching `LC_ALL=C sort`.

    Args:
        state_dir: Setup state directory (`${XDG_STATE_HOME}/setup`).

    Returns:
        Sorted list of non-empty Android instance names.
    """
    base = Path(state_dir)
    if not base.is_dir():
        return []
    names: list[str] = []
    for entry in base.iterdir():
        if not entry.is_file():
            continue
        fname = entry.name
        if fname.startswith("android-") and fname.endswith(".env"):
            stem = fname[len("android-") : -len(".env")]
            if stem:
                names.append(stem)
    return sorted(names)


def match_vm_candidate(
    guest_id: str,
    name: str,
    custom_distro: str = "",
    env: Mapping[str, str] | None = None,
) -> bool:
    """Return True when VM NAME belongs to GUEST_ID and optional CUSTOM_DISTRO.

    Args:
        guest_id: Target short guest identifier (`lx`, `fb`, etc.).
        name: Candidate VM instance name.
        custom_distro: Optional Linux distro filter (`debian`, `rocky`, or `alpine`).
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        True when the candidate matches, else False.
    """
    if not name:
        return False
    if defaults.guess_vm_type(name, env) != guest_id:
        return False
    if guest_id == "lx" and custom_distro:
        needle = custom_distro.strip().lower()
        saved_distro = defaults.vm_state_read(name, "VM_DISTRO", env).strip().lower()
        if saved_distro:
            return saved_distro == needle
        saved_user = defaults.vm_state_read(name, "VM_USER", env).strip().lower()
        return saved_user == needle or needle in name.lower()
    return True


def filter_vm_candidates(
    raw: str,
    guest_id: str,
    custom_distro: str = "",
    env: Mapping[str, str] | None = None,
) -> list[str]:
    """Deduplicate RAW VM names and keep only those matching GUEST_ID.

    Args:
        raw: Multiline candidate VM names.
        guest_id: Short guest identifier.
        custom_distro: Optional Linux distro filter.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Filtered, deduplicated list of VM names in original order.
    """
    return [
        name
        for name in dedup_lines(raw)
        if match_vm_candidate(guest_id, name, custom_distro, env)
    ]


def pick_prepare(
    raw_list: str,
    default_name: str,
    use_icons: bool = False,
    kind_hint: str = "",
) -> dict[str, str | int]:
    """Deduplicate RAW_LIST and compute metadata for `_hyp_pick_from_list`.

    Args:
        raw_list: Multiline string of candidate names.
        default_name: Fallback item when zero or multiple candidates exist.
        use_icons: Prepend canonical BMP OS icons in `_opts` labels when True.
        kind_hint: Optional command/kind hint (`lx`, `fb`, `lxc`, `fbc`, etc.).

    Returns:
        Dictionary containing `_clean`, `_n`, `_csv`, `_opts`, and `_item`.
    """
    items = dedup_lines(raw_list)
    count = len(items)
    chosen = items[0] if count == 1 else default_name
    if use_icons:
        opts = " ".join(
            f"{idx}:{_resolve_row_icon(val, kind_hint)}{val}"
            for idx, val in enumerate(items, 1)
        )
    else:
        opts = " ".join(f"{idx}:{val}" for idx, val in enumerate(items, 1))
    return {
        "_clean": "\n".join(items),
        "_n": count,
        "_csv": ", ".join(items),
        "_opts": opts,
        "_item": chosen,
    }


def pick_resolve(clean_list: str, pick: str) -> str:
    """Resolve an interactive picker answer by exact name or 1-based index.

    Args:
        clean_list: Deduplicated newline-delimited candidate list.
        pick: User input string.

    Returns:
        Matched candidate name, or empty string when PICK is invalid.
    """
    if not pick:
        return ""
    items = [line for line in clean_list.splitlines() if line]
    if pick in items:
        return pick
    if pick.isdigit():
        index = int(pick)
        if 1 <= index <= len(items):
            return items[index - 1]
    return ""


def openrc_mount_targets(mount_output: str, jroot: str) -> list[str]:
    """Return active mountpoints under JROOT sorted in reverse unmount order.

    Args:
        mount_output: Stdout from `mount`.
        jroot: Jail root directory path.

    Returns:
        Reverse-sorted list of mountpoint paths starting with `JROOT/`.
    """
    prefix = f"{jroot}/"
    targets: list[str] = []
    for line in mount_output.splitlines():
        parts = line.split()
        if len(parts) >= 3 and parts[2].startswith(prefix):
            targets.append(parts[2])
    return sorted(targets, reverse=True)


def filter_and_format_vms(
    records: Iterable[tuple[str, str, str, str, str]],
    guest_filter: str = "all",
    host_os: str = "",
    resolve_ip: bool = False,
    env: Mapping[str, str] | None = None,
    use_icons: bool = False,
) -> list[str]:
    """Filter VM records by inferred guest type and render aligned rows.

    Args:
        records: Iterable of `(name, engine, state, ip, info)` tuples.
        guest_filter: Guest type filter (`all`, `lx`, `fb`, etc.).
        host_os: Canonical host OS used when RESOLVE_IP is True.
        resolve_ip: When True and record `ip` is empty, call `resolve_vm_ip`.
        env: Optional environment mapping overriding `os.environ`.
        use_icons: Prepend canonical BMP OS icons in NAME cells when True.

    Returns:
        List of formatted table row strings.
    """
    lines: list[str] = []
    for name, engine, state, ip, info in records:
        kind = defaults.guess_vm_type(name, env)
        if guest_filter != "all" and kind != guest_filter:
            continue
        row_ip = ip
        if resolve_ip and not row_ip:
            row_ip = defaults.resolve_vm_ip(kind, name, host_os, env) or "-"
        lines.append(format_row(name, kind, engine, state, row_ip, info, use_icons=use_icons))
    return lines


def filter_and_format_containers(
    records: Iterable[tuple[str, str, str, str, str, str]],
    kind_filter: str = "all",
    use_icons: bool = False,
) -> list[str]:
    """Filter container records by kind and render aligned table rows.

    Args:
        records: Iterable of `(name, kind, engine, state, ip, info)` tuples.
        kind_filter: Container filter (`all`, `fbc`, `lxc`, `ixc`).
        use_icons: Prepend canonical BMP OS icons in NAME cells when True.

    Returns:
        List of formatted table row strings.
    """
    lines: list[str] = []
    for name, kind, engine, state, ip, info in records:
        if kind_filter != "all" and kind != kind_filter:
            continue
        lines.append(format_row(name, kind, engine, state, ip, info, use_icons=use_icons))
    return lines
