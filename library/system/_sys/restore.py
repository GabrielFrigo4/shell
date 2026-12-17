# ----------------------------------------------------------------
# Module: Multi-OS Restore Point Validation & Planning
# ----------------------------------------------------------------
"""Pure detection, validation, and prune planning for `restore.sh`."""

from __future__ import annotations

import re
from datetime import datetime

_SLOT_RE = re.compile(r"^[a-zA-Z0-9._-]+$")


def valid_slot(slot: str) -> bool:
    """Return whether SLOT is a safe restore-point slot or BE name.

    Args:
        slot: Candidate identifier string.

    Returns:
        `True` when SLOT is non-empty, does not start with `'-'`, and matches
        `^[a-zA-Z0-9._-]+$`.
    """
    return bool(slot and not slot.startswith("-") and _SLOT_RE.match(slot))


def valid_vss_sequence(target: str) -> bool:
    """Return whether TARGET is a valid positive Windows VSS sequence number.

    Args:
        target: Candidate restore-point sequence identifier.

    Returns:
        `True` when TARGET consists strictly of ASCII digits and is `>= 1`.
    """
    return bool(target and target.isascii() and target.isdigit() and int(target) >= 1)


def detect_backend(
    os_name: str,
    virt_env: str,
    override: str,
    root_zfs: str,
    has_bectl: bool,
    has_beadm: bool,
    has_snapper: bool,
    has_btrfs_root: bool,
    has_tmutil: bool,
    has_pwsh: bool,
) -> str:
    """Select the native restore-point backend for the current host capabilities.

    Returns an empty string outside `bare-metal` environments or when no
    supported backend is available. Accepts both `"macos"` (canonical
    `_detect_os` value) and `"darwin"` for APFS Time Machine detection.

    Args:
        os_name: Normalized operating system identifier.
        virt_env: Detected virtualization environment (`"bare-metal"`, etc.).
        override: Explicit `RESTORE_BACKEND_OVERRIDE` value, if any.
        root_zfs: ZFS dataset backing `/`, or empty string.
        has_bectl: Whether both `bectl` and `zfs` are available.
        has_beadm: Whether both `beadm` and `zfs` are available.
        has_snapper: Whether `snapper -c root get-config` succeeded.
        has_btrfs_root: Whether `btrfs` is available and `/` is `btrfs`.
        has_tmutil: Whether `tmutil` is available.
        has_pwsh: Whether PowerShell (`powershell.exe`/`pwsh`) is available.

    Returns:
        Backend name string, or empty string when unsupported.
    """
    if virt_env != "bare-metal":
        return ""
    if override:
        return override
    if os_name == "freebsd":
        if has_bectl and root_zfs and "/ROOT/" in root_zfs:
            return "zfs-bectl"
        if root_zfs:
            return "zfs-snapshot"
        return ""
    if os_name == "illumos":
        if has_beadm and root_zfs and "/ROOT/" in root_zfs:
            return "zfs-beadm"
        if root_zfs:
            return "zfs-snapshot"
        return ""
    if os_name == "linux":
        if root_zfs:
            return "zfs-snapshot"
        if has_snapper:
            return "btrfs-snapper"
        if has_btrfs_root:
            return "btrfs-subvol"
        return ""
    if os_name in ("macos", "darwin"):
        return "apfs-tmutil" if has_tmutil else ""
    if os_name == "windows":
        return "ntfs-vss" if has_pwsh else ""
    return "zfs-snapshot" if root_zfs else ""


def timestamp_name(slot: str, now: datetime | None = None) -> str:
    """Build a timestamped `env-auto-<slot>-YYYYMMDD-HHMMSS` identifier.

    Args:
        slot: Validated restore-point slot name.
        now: Optional timestamp; defaults to `datetime.now()`.

    Returns:
        Formatted checkpoint identifier.
    """
    stamp = (now if now is not None else datetime.now()).strftime("%Y%m%d-%H%M%S")
    return f"env-auto-{slot}-{stamp}"


def be_has_name(backend: str, listing: str, name: str) -> bool:
    """Return whether NAME exists in `bectl list -H` or `beadm list -H`.

    Args:
        backend: Either `"zfs-bectl"` or `"zfs-beadm"`.
        listing: Standard output from the backend `-H` listing command.
        name: Boot Environment name to search for.

    Returns:
        `True` when column 0 matches NAME exactly.
    """
    delim = "\t" if backend == "zfs-bectl" else ";"
    for line in listing.splitlines():
        if not line:
            continue
        fields = line.split(delim)
        if fields and fields[0] == name:
            return True
    return False


def active_be_name(backend: str, listing: str) -> str:
    """Return the currently booted (`N`) Boot Environment name from LISTING.

    Args:
        backend: Either `"zfs-bectl"` or `"zfs-beadm"`.
        listing: Standard output from the backend `-H` listing command.

    Returns:
        Name of the first entry carrying the `N` active flag, or empty string.
    """
    delim = "\t" if backend == "zfs-bectl" else ";"
    flag_col = 1 if backend == "zfs-bectl" else 2
    for line in listing.splitlines():
        if not line:
            continue
        fields = line.split(delim)
        if len(fields) > flag_col and "N" in fields[flag_col]:
            return fields[0]
    return ""


def _matches_slot(label: str, slot: str, prefix: str = "") -> bool:
    """Return whether LABEL belongs to the prune selector SLOT.

    Args:
        label: Entry name or description.
        slot: `"ALL"`, `"*"`, or a specific slot identifier.
        prefix: Optional dataset/path prefix preceding `env-auto-`.

    Returns:
        `True` when LABEL matches SLOT.
    """
    if slot == "ALL":
        return True
    if slot == "*":
        return label.startswith(f"{prefix}env-auto-")
    return label.startswith(f"{prefix}env-auto-{slot}-")


def plan_prune(
    backend: str,
    slot: str,
    keep: str,
    listing: str,
    root_ds: str = "",
    btrfs_dir: str = "",
) -> list[str]:
    """Compute prune actions as tab-separated `KEEP_WARN` or `DELETE` records.

    Args:
        backend: Active restore-point backend name.
        slot: `"ALL"`, `"*"`, or a specific slot identifier.
        keep: Newly created entry name to preserve, or empty string.
        listing: Raw listing text collected from the backend tool.
        root_ds: ZFS root dataset (required for `"zfs-snapshot"`).
        btrfs_dir: Snapshot directory path (required for `"btrfs-subvol"`).

    Returns:
        List of `KEEP_WARN\\t<name>\\t<flags>` or `DELETE\\t<target>` strings.
    """
    actions: list[str] = []
    if backend in ("zfs-bectl", "zfs-beadm"):
        delim = "\t" if backend == "zfs-bectl" else ";"
        flag_col = 1 if backend == "zfs-bectl" else 2
        for line in listing.splitlines():
            if not line:
                continue
            fields = line.split(delim)
            name = fields[0]
            active = fields[flag_col] if len(fields) > flag_col else ""
            if not name or not _matches_slot(name, slot):
                continue
            if keep and name == keep:
                continue
            if "N" in active or "R" in active:
                actions.append(f"KEEP_WARN\t{name}\t{active}")
            else:
                actions.append(f"DELETE\t{name}")
        return actions

    if backend == "zfs-snapshot":
        if not root_ds:
            return actions
        prefix = f"{root_ds}@"
        keep_full = f"{prefix}{keep}" if keep else ""
        for raw_line in listing.splitlines():
            name = raw_line.strip()
            if not name or not _matches_slot(name, slot, prefix=prefix):
                continue
            if keep_full and name == keep_full:
                continue
            actions.append(f"DELETE\t{name}")
        return actions

    if backend == "btrfs-snapper":
        for raw_line in listing.splitlines():
            line = raw_line.strip()
            if not line:
                continue
            row_id, _, desc = line.partition(",")
            if not (row_id.isascii() and row_id.isdigit()):
                continue
            if slot == "ALL":
                if row_id == "0":
                    continue
            elif not _matches_slot(desc, slot):
                continue
            if keep and desc == keep:
                continue
            actions.append(f"DELETE\t{row_id}")
        return actions

    if backend == "btrfs-subvol":
        base_dir = btrfs_dir.rstrip("/") or "/.snapshots"
        prefix = "env-auto-" if slot in ("ALL", "*") else f"env-auto-{slot}-"
        for raw_line in sorted(listing.splitlines()):
            entry = raw_line.strip()
            if not entry or not entry.startswith(prefix):
                continue
            if keep and entry == keep:
                continue
            actions.append(f"DELETE\t{base_dir}/{entry}")
        return actions

    return actions


def normalize_snapshot_target(root_ds: str, target: str) -> str:
    """Ensure a ZFS snapshot target includes its dataset prefix.

    Args:
        root_ds: ZFS root dataset name.
        target: User-supplied snapshot identifier or full `ds@snap`.

    Returns:
        Full `dataset@snapshot` identifier.
    """
    if "@" in target:
        return target
    return f"{root_ds}@{target}"


def vss_checkpoint_command(name: str) -> str:
    """Build the PowerShell `Checkpoint-Computer` command for NAME.

    Args:
        name: Validated restore-point identifier.

    Returns:
        PowerShell command string.

    Raises:
        ValueError: When NAME fails `valid_slot`.
    """
    if not valid_slot(name):
        raise ValueError(f"Identificador de checkpoint inválido: '{name}'.")
    return (
        f"Checkpoint-Computer -Description '{name}' "
        "-RestorePointType 'MODIFY_SETTINGS'"
    )


def vss_restore_command(target: str) -> str:
    """Build a validated PowerShell `Restore-Computer` command for TARGET.

    Args:
        target: Candidate positive integer VSS sequence number.

    Returns:
        PowerShell command string.

    Raises:
        ValueError: When TARGET is not a positive integer.
    """
    if not valid_vss_sequence(target):
        raise ValueError(
            f"Número de sequência VSS inválido: '{target}'. "
            "Use um inteiro positivo (ex.: 42)."
        )
    return f"Restore-Computer -RestorePoint {int(target)}"
