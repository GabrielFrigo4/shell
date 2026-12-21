# ----------------------------------------------------------------
# Extractor: CMD Doskey & Clink Lua Dispatched Commands
# ----------------------------------------------------------------
"""Extract real CMD `doskey` macros and Clink Lua command tables."""

from __future__ import annotations

import re
from pathlib import Path
from typing import Any

_DOSKEY_RX = re.compile(r"^\s*doskey\s+([A-Za-z0-9_-]+)\s*=", re.M | re.I)
_LUA_TABLE_START_RX = re.compile(
    r"^\s*local\s+(aliases|rewrite_commands|lua_commands|updater_cmd_names)\s*=\s*\{",
    re.M,
)
_LUA_KEY_RX = re.compile(r'\["([A-Za-z0-9_-]+)"\]\s*=')


def _extract_lua_table_keys(text: str) -> set[str]:
    """Extract string keys from Clink command dispatch tables in `profile.lua`.

    Args:
        text: Full source text of `profile.lua`.

    Returns:
        Set of dispatched command names.
    """
    found: set[str] = set()
    for match in _LUA_TABLE_START_RX.finditer(text):
        depth = 0
        pos = match.end() - 1
        end = len(text)
        while pos < len(text):
            ch = text[pos]
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    end = pos
                    break
            pos += 1
        block = text[match.end() : end]
        found.update(_LUA_KEY_RX.findall(block))
    return found


def extract_cmd_commands(shell_root: Path) -> dict[str, Any]:
    """Extract all commands exposed by `target/windows/cmd/`.

    Args:
        shell_root: Root directory of the `Shell` repository.

    Returns:
        Dictionary with `commands` and `case_insensitive`.
    """
    cmd_dir = shell_root / "target" / "windows" / "cmd"
    found: set[str] = set()
    if cmd_dir.is_dir():
        for script in sorted(cmd_dir.glob("*.cmd")):
            text = script.read_text(encoding="utf-8", errors="ignore")
            found.update(_DOSKEY_RX.findall(text))
        profile_lua = cmd_dir / "profile.lua"
        if profile_lua.is_file():
            lua_text = profile_lua.read_text(encoding="utf-8", errors="ignore")
            found.update(_extract_lua_table_keys(lua_text))

    return {
        "commands": found,
        "case_insensitive": True,
    }
