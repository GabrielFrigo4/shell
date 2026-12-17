# ----------------------------------------------------------------
# Module: SSH Key Discovery, Mount Parsing & Device Scanning
# ----------------------------------------------------------------
"""Portable helpers for Vault SSH keys, mount tables, MTP/KIO, KDE Connect, and ADB."""

from __future__ import annotations

__lazy_modules__ = ["fnmatch", "re"]

import fnmatch
import os
import re
from pathlib import Path
from typing import TYPE_CHECKING

import _compat

if TYPE_CHECKING:
    from collections.abc import Iterator, Mapping

_LINUX_MOUNT_RE = re.compile(r"^(.+?)\s+on\s+(.+?)\s+type\s+(\S+)")
_BSD_MOUNT_RE = re.compile(r"^(.+?)\s+on\s+(.+?)\s+\(([^)]*)\)\s*$")
_ILLUMOS_MOUNT_RE = re.compile(r"^(/\S*)\s+on\s+(\S+)\s+")
_KDE_ID_RE = re.compile(r"[A-Za-z0-9_-]{8,}")

_GVFS_PATTERNS: tuple[str, ...] = ("mtp:*", "*mtp*", "sftp:*")
_KIO_PATTERNS: tuple[str, ...] = ("*mtp*", "*kdeconnect*")
_KDE_MOUNT_KEYWORDS: tuple[str, ...] = ("kdeconnect", "sshfs")
_MAX_SCAN_DEPTH = 4


def _dedupe_paths(paths: list[Path]) -> list[Path]:
    """Return PATHS deduplicated while preserving first-seen order.

    Args:
        paths: Candidate directory paths.

    Returns:
        Ordered list without duplicate string representations.
    """
    seen: set[str] = set()
    unique: list[Path] = []
    for path in paths:
        key = str(path)
        if key and key not in seen:
            seen.add(key)
            unique.append(path)
    return unique


def resolve_vault_ssh_key(
    explicit_key: str,
    key_name: str,
    env: Mapping[str, str],
) -> str:
    """Resolve an SSH private key path from EXPLICIT_KEY or Vault locations.

    Never probes `/keys/...` when `VAULT_DIR` is unset or empty, and returns
    `""` when KEY_NAME is empty and no explicit file exists.

    Args:
        explicit_key: Optional direct path to a private key file.
        key_name: Key filename inside the Vault `keys/ssh` or `keys` directory.
        env: Environment mapping providing `VAULT_DIR`, `XDG_DATA_HOME`,
            `XDG_CONFIG_HOME`, and `HOME`.

    Returns:
        String path to the first existing key file, or `""` when not found.
    """
    if explicit_key:
        explicit_path = Path(explicit_key)
        if explicit_path.is_file():
            return str(explicit_path)

    clean_name = key_name.strip()
    if not clean_name or clean_name in (".", "..") or clean_name.startswith(("/", "\\")):
        return ""

    vault_dir = env.get("VAULT_DIR", "").strip()
    home = env.get("HOME", "").strip()
    xdg_data = env.get("XDG_DATA_HOME", "").strip()
    xdg_config = env.get("XDG_CONFIG_HOME", "").strip()

    bases: list[Path] = []
    if vault_dir:
        bases.append(Path(vault_dir))
    if xdg_data:
        bases.append(Path(xdg_data) / "vault")
    elif home:
        bases.append(Path(home) / ".local" / "share" / "vault")
    if xdg_config:
        bases.append(Path(xdg_config) / "vault")
    elif home:
        bases.append(Path(home) / ".config" / "vault")
    if home:
        bases.append(Path(home) / ".vault")

    for base in _dedupe_paths(bases):
        for rel in (Path("keys") / "ssh" / clean_name, Path("keys") / clean_name):
            candidate = base / rel
            if candidate.is_file():
                return str(candidate)
    return ""


def _parse_mount_line(line: str) -> tuple[str, str] | None:
    """Extract `(mount_point, raw_line)` from a single `mount` output line.

    Supports Linux/MSYS2 (`src on mp type fs`), BSD/macOS (`src on mp (fs)`),
    and illumos/Solaris (`mp on src flags`).

    Args:
        line: Single line printed by `mount`.

    Returns:
        Tuple of `(mount_point, line)` or `None` when LINE does not match.
    """
    stripped = line.strip()
    if not stripped:
        return None
    for regex in (_LINUX_MOUNT_RE, _BSD_MOUNT_RE):
        match = regex.match(stripped)
        if match:
            return match.group(2), stripped
    illumos_match = _ILLUMOS_MOUNT_RE.match(stripped)
    if illumos_match:
        return illumos_match.group(1), stripped
    return None


def _normalize_mount_token(path_text: str) -> str:
    """Normalize a mount-point string without accessing the filesystem.

    Args:
        path_text: Raw mount-point string from `mount` or a caller.

    Returns:
        Trimmed path string with trailing slashes stripped (preserving `/`).
    """
    cleaned = path_text.strip().replace("\\", "/")
    if len(cleaned) > 1:
        cleaned = cleaned.rstrip("/")
    return cleaned or path_text.strip()


def is_mount_point(target: str, mount_output: str) -> bool:
    """Return whether TARGET appears as an active mount point in MOUNT_OUTPUT.

    Args:
        target: Candidate mount-point path.
        mount_output: Complete stdout emitted by `mount`.

    Returns:
        `True` when TARGET matches a parsed mount-point column.
    """
    wanted = _normalize_mount_token(target)
    if not wanted:
        return False
    for line in mount_output.splitlines():
        parsed = _parse_mount_line(line)
        if parsed is None:
            continue
        if _normalize_mount_token(parsed[0]) == wanted:
            return True
    return False


def find_kdeconnect_mounts(mount_output: str) -> list[str]:
    """Return mount-point paths in MOUNT_OUTPUT mentioning `kdeconnect` or `sshfs`.

    Args:
        mount_output: Complete stdout emitted by `mount`.

    Returns:
        Ordered list of deduplicated mount-point strings.
    """
    matches: list[str] = []
    seen: set[str] = set()
    for line in mount_output.splitlines():
        parsed = _parse_mount_line(line)
        if parsed is None:
            continue
        mount_point, raw = parsed
        lowered = raw.lower()
        if any(keyword in lowered for keyword in _KDE_MOUNT_KEYWORDS):
            if mount_point not in seen:
                seen.add(mount_point)
                matches.append(mount_point)
    return matches


def _walk_subdirs_bounded(root: Path, max_depth: int) -> Iterator[tuple[Path, tuple[str, ...]]]:
    """Yield `(dir_path, relative_parts)` for subdirectories up to MAX_DEPTH.

    Uses `_compat.walk_dir` without following symbolic links and skips entries
    that raise `OSError`.

    Args:
        root: Starting directory.
        max_depth: Maximum nesting depth relative to ROOT (`1` = direct children).

    Yields:
        Deterministically sorted `(dir_path, relative_parts)` tuples.
    """
    if max_depth < 1 or not root.is_dir():
        return

    def _ignore_error(_exc: OSError) -> None:
        """Ignore directory traversal errors."""
        return None

    for current, dirnames, _filenames in _compat.walk_dir(
        root,
        top_down=True,
        on_error=_ignore_error,
        follow_symlinks=False,
    ):
        try:
            rel = current.relative_to(root)
        except ValueError:
            dirnames.clear()
            continue
        rel_parts = () if rel == Path(".") else rel.parts
        depth = len(rel_parts)
        dirnames.sort()
        if depth >= max_depth:
            dirnames.clear()
            continue
        kept: list[str] = []
        for name in dirnames:
            child = current / name
            try:
                if not child.is_dir():
                    continue
            except OSError:
                continue
            yield (child, (*rel_parts, name))
            kept.append(name)
        dirnames[:] = kept


def _runtime_roots(runtime_dir: str, uid: str, include_system_roots: bool) -> list[Path]:
    """Build ordered runtime scan roots for KIO-FUSE and KDE Connect.

    Args:
        runtime_dir: Value of `XDG_RUNTIME_DIR` (may be empty).
        uid: Current numeric user identifier (may be empty).
        include_system_roots: When `True`, append POSIX `/var/run/user`,
            `/run/user`, and `/tmp` paths on non-Windows hosts.

    Returns:
        Deduplicated list of runtime root directories.
    """
    roots: list[Path] = []
    if runtime_dir:
        roots.append(Path(runtime_dir))
    if include_system_roots and os.name != "nt":
        if uid:
            roots.append(Path("/var/run/user") / uid)
            roots.append(Path("/run/user") / uid)
        roots.append(Path("/tmp"))
    return _dedupe_paths(roots)


def _matches_any_pattern(name: str, patterns: tuple[str, ...]) -> bool:
    """Return whether NAME matches at least one shell glob in PATTERNS.

    Args:
        name: Directory basename to test.
        patterns: Tuple of `fnmatch` glob patterns.

    Returns:
        `True` on the first matching pattern, otherwise `False`.
    """
    return any(fnmatch.fnmatchcase(name, pattern) for pattern in patterns)


def find_desktop_device(
    runtime_dir: str,
    home: str,
    uid: str,
    *,
    include_system_roots: bool = True,
) -> str:
    """Locate a mounted GVFS MTP/SFTP or KIO-FUSE device directory.

    Args:
        runtime_dir: Value of `XDG_RUNTIME_DIR` (may be empty).
        home: User home directory (may be empty).
        uid: Current numeric user identifier (may be empty).
        include_system_roots: When `True`, also inspect system POSIX runtime
            directories on non-Windows hosts.

    Returns:
        String path of the first matching directory, or `""` when none is found.
    """
    gvfs_roots: list[Path] = []
    if runtime_dir:
        gvfs_roots.append(Path(runtime_dir) / "gvfs")
    if include_system_roots and os.name != "nt" and uid:
        gvfs_roots.append(Path("/var/run/user") / uid / "gvfs")
        gvfs_roots.append(Path("/run/user") / uid / "gvfs")
    if home:
        gvfs_roots.append(Path(home) / ".gvfs")

    for root in _dedupe_paths(gvfs_roots):
        if not root.is_dir():
            continue
        try:
            entries = sorted(os.scandir(root), key=lambda entry: entry.name)
        except OSError:
            continue
        for entry in entries:
            try:
                is_dir = entry.is_dir(follow_symlinks=True)
            except OSError:
                continue
            if is_dir and _matches_any_pattern(entry.name, _GVFS_PATTERNS):
                return entry.path

    for root in _runtime_roots(runtime_dir, uid, include_system_roots):
        for child, rel_parts in _walk_subdirs_bounded(root, _MAX_SCAN_DEPTH):
            if len(rel_parts) < 2:
                continue
            if not any("kio-fuse" in segment for segment in rel_parts[:-1]):
                continue
            if _matches_any_pattern(rel_parts[-1], _KIO_PATTERNS):
                return str(child)
    return ""


def parse_kdeconnect_device_id(
    id_only_short: str,
    id_only_long: str,
    full_output: str,
) -> str:
    """Extract the first available KDE Connect device ID from CLI outputs.

    Args:
        id_only_short: Output of `kdeconnect-cli -a --id-only`.
        id_only_long: Output of `kdeconnect-cli --list-available --id-only`.
        full_output: Output of `kdeconnect-cli -a`.

    Returns:
        Extracted device identifier, or `""` when none is available.
    """
    for raw in (id_only_short, id_only_long):
        for line in raw.splitlines():
            token = line.strip()
            if token:
                return token

    for line in full_output.splitlines():
        if ":" in line:
            after_colon = line.split(":", 1)[1]
            match = _KDE_ID_RE.search(after_colon)
            if match:
                return match.group(0)
    fallback = _KDE_ID_RE.search(full_output)
    return fallback.group(0) if fallback else ""


def find_kdeconnect_mount_dir(
    runtime_dir: str,
    uid: str,
    device_id: str,
    *,
    include_system_roots: bool = True,
) -> str:
    """Locate a mounted KDE Connect directory inside runtime roots.

    Args:
        runtime_dir: Value of `XDG_RUNTIME_DIR` (may be empty).
        uid: Current numeric user identifier (may be empty).
        device_id: KDE Connect device identifier to match.
        include_system_roots: When `True`, also inspect system POSIX runtime
            directories on non-Windows hosts.

    Returns:
        String path of the first matching directory, or `""` when none is found.
    """
    clean_id = device_id.strip()
    if not clean_id:
        return ""
    for root in _runtime_roots(runtime_dir, uid, include_system_roots):
        for child, rel_parts in _walk_subdirs_bounded(root, _MAX_SCAN_DEPTH):
            parent_parts = rel_parts[:-1]
            leaf = rel_parts[-1]
            in_kio = any("kio-fuse" in segment for segment in parent_parts)
            in_kde = any("kdeconnect" in segment for segment in parent_parts)
            if in_kio or in_kde or clean_id in leaf:
                return str(child)
    return ""


def has_connected_adb_device(adb_output: str) -> bool:
    """Return whether ADB_OUTPUT lists at least one authorized `device` entry.

    Args:
        adb_output: Stdout emitted by `adb devices`.

    Returns:
        `True` when a device row has state column `"device"`.
    """
    for line in adb_output.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("*"):
            continue
        if stripped.lower().startswith("list of devices"):
            continue
        parts = stripped.split()
        if len(parts) >= 2 and parts[1] == "device":
            return True
    return False


def resolve_android_storage_root(mount_dir: str | os.PathLike[str]) -> str:
    """Return the preferred Android shared-storage root under MOUNT_DIR.

    Args:
        mount_dir: Base directory of a mounted Android device.

    Returns:
        `storage/emulated/0`, `sdcard`, or MOUNT_DIR when neither exists.
    """
    base = Path(mount_dir)
    for rel in (Path("storage") / "emulated" / "0", Path("sdcard")):
        candidate = base / rel
        if candidate.is_dir():
            return str(candidate)
    return str(base)
