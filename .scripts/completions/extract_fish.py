# ----------------------------------------------------------------
# Extractor: Fish Shell Commands, Functions & Aliases
# ----------------------------------------------------------------
"""Extract real Fish functions, aliases, abbreviations, and Vault hooks."""

from __future__ import annotations

import re
from pathlib import Path
from typing import Any

_FISH_FN_RX = re.compile(r"^\s*function\s+([A-Za-z0-9_.-]+)", re.M)
_FISH_ALIAS_RX = re.compile(r"^\s*(?:alias|abbr\s+-a(?:\s+--)?)\s+([A-Za-z0-9_.-]+)(?:\s|=)", re.M)
_VAULT_LOADER_CONTRACT: tuple[str, ...] = (
    "vault-status",
    "vault-lock",
    "vault-unlock",
    "vault-perms",
    "vault-keys",
    "vault-ssh-config",
    "vault-audit",
    "vault-backup",
)


def _scan_fish_file(path: Path) -> set[str]:
    """Extract function, alias, and abbr names from a Fish script.

    Args:
        path: Path to a `.fish` file.

    Returns:
        Set of discovered command names.
    """
    text = path.read_text(encoding="utf-8", errors="ignore")
    found: set[str] = set(_FISH_FN_RX.findall(text))
    found.update(_FISH_ALIAS_RX.findall(text))
    return found


def extract_fish_commands(shell_root: Path) -> dict[str, Any]:
    """Extract all commands exposed by `target/common/fish/`.

    Args:
        shell_root: Root directory of the `Shell` repository.

    Returns:
        Dictionary with `commands` and `case_insensitive`.
    """
    fish_dir = shell_root / "target" / "common" / "fish"
    found: set[str] = set()
    loads_vault = False
    if fish_dir.is_dir():
        for script in sorted(fish_dir.rglob("*.fish")):
            text = script.read_text(encoding="utf-8", errors="ignore")
            found.update(_FISH_FN_RX.findall(text))
            found.update(_FISH_ALIAS_RX.findall(text))
            if "vault.fish" in text:
                loads_vault = True

    if loads_vault:
        sibling_vault = shell_root.parent / "Vault" / "vault.fish"
        if sibling_vault.is_file():
            found.update(_scan_fish_file(sibling_vault))
        else:
            found.update(_VAULT_LOADER_CONTRACT)

    return {
        "commands": found,
        "case_insensitive": False,
    }
