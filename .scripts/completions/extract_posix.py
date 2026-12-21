# ----------------------------------------------------------------
# Extractor: POSIX Shell Commands & Aliases (Zsh/Bash/Sh/Ksh)
# ----------------------------------------------------------------
"""Extract real POSIX function and alias definitions with OS provenance."""

from __future__ import annotations

import re
from pathlib import Path
from typing import Any

_FN_DEF_RX = re.compile(r"^\s*([A-Za-z][A-Za-z0-9_-]*)\s*\(\)\s*\{", re.M)
_EVAL_FN_DEF_RX = re.compile(r"^\s*eval\s+['\"]([A-Za-z][A-Za-z0-9_-]*)\s*\(\)\s*\{", re.M)
_ALIAS_QUOTED_RX = re.compile(r"([A-Za-z0-9_-]+)=(?:\"[^\"]*\"|'[^']*')")
_ALIAS_UNQUOTED_RX = re.compile(r"([A-Za-z0-9_-]+)=([^\s;|&'\"]+)")
_OS_TARGET_DIRS: tuple[str, ...] = (
    "freebsd",
    "linux",
    "macos",
    "openbsd",
    "netbsd",
    "illumos",
    "windows",
)


def _scan_posix_file(path: Path) -> set[str]:
    """Extract function names and alias names from a single POSIX shell file.

    Args:
        path: Path to a `.sh` script file.

    Returns:
        Set of discovered command and alias names.
    """
    found: set[str] = set()
    text = path.read_text(encoding="utf-8", errors="ignore")
    found.update(_FN_DEF_RX.findall(text))
    found.update(_EVAL_FN_DEF_RX.findall(text))
    for raw_line in text.splitlines():
        stripped = raw_line.strip()
        if not stripped.startswith("alias "):
            continue
        rest = stripped[6:].strip()
        if rest.startswith("-- "):
            rest = rest[3:].strip()
        for match in _ALIAS_QUOTED_RX.finditer(rest):
            found.add(match.group(1))
        scrubbed = _ALIAS_QUOTED_RX.sub(" ", rest)
        for match in _ALIAS_UNQUOTED_RX.finditer(scrubbed):
            found.add(match.group(1))
    return found


def extract_posix_commands(shell_root: Path) -> dict[str, Any]:
    """Extract all commands exposed by the POSIX shell layer with OS scopes.

    Args:
        shell_root: Root directory of the `Shell` repository.

    Returns:
        Dictionary with `commands`, `common`, `by_os`, and `case_insensitive`.
    """
    common_cmds: set[str] = set()
    for base in (shell_root / "core", shell_root / "library", shell_root / "target" / "common"):
        if not base.is_dir():
            continue
        for script in sorted(base.rglob("*.sh")):
            common_cmds.update(_scan_posix_file(script))

    by_os: dict[str, set[str]] = {}
    all_cmds: set[str] = set(common_cmds)
    for os_name in _OS_TARGET_DIRS:
        os_dir = shell_root / "target" / os_name
        os_cmds: set[str] = set()
        if os_dir.is_dir():
            for script in sorted(os_dir.rglob("*.sh")):
                os_cmds.update(_scan_posix_file(script))
        if os_cmds:
            by_os[os_name] = os_cmds
            all_cmds.update(os_cmds)

    return {
        "commands": all_cmds,
        "common": common_cmds,
        "by_os": by_os,
        "case_insensitive": False,
    }
