# ----------------------------------------------------------------
# Extractor: PowerShell Functions, Aliases & Vault Hooks
# ----------------------------------------------------------------
"""Extract real PowerShell functions and aliases from Windows targets."""

from __future__ import annotations

import re
from pathlib import Path
from typing import Any

_PS_FN_RX = re.compile(r"^\s*function\s+(?:global:|script:)?([A-Za-z0-9_-]+)", re.M | re.I)
_PS_ALIAS_RX = re.compile(
    r"^\s*Set-Alias\s+(?:-Name\s+)?['\"]?([A-Za-z0-9_-]+)['\"]?",
    re.M | re.I,
)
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


def _scan_ps1_file(path: Path) -> set[str]:
    """Extract function and `Set-Alias` names from a PowerShell script.

    Args:
        path: Path to a `.ps1` file.

    Returns:
        Set of discovered command names.
    """
    text = path.read_text(encoding="utf-8", errors="ignore")
    found: set[str] = set(_PS_FN_RX.findall(text))
    found.update(_PS_ALIAS_RX.findall(text))
    return found


def extract_pwsh_commands(shell_root: Path) -> dict[str, Any]:
    """Extract all commands exposed by `target/windows/powershell/`.

    Args:
        shell_root: Root directory of the `Shell` repository.

    Returns:
        Dictionary with `commands` and `case_insensitive`.
    """
    ps_dir = shell_root / "target" / "windows" / "powershell"
    found: set[str] = set()
    loads_vault = False
    if ps_dir.is_dir():
        for script in sorted(ps_dir.rglob("*.ps1")):
            if script.name == "cmd-info.ps1":
                continue
            text = script.read_text(encoding="utf-8", errors="ignore")
            found.update(_PS_FN_RX.findall(text))
            found.update(_PS_ALIAS_RX.findall(text))
            if "vault.ps1" in text:
                loads_vault = True

    if loads_vault:
        sibling_vault = shell_root.parent / "Vault" / "vault.ps1"
        if sibling_vault.is_file():
            found.update(_scan_ps1_file(sibling_vault))
            vault_core = sibling_vault.parent / "core"
            if vault_core.is_dir():
                for core_ps1 in sorted(vault_core.glob("*.ps1")):
                    found.update(_scan_ps1_file(core_ps1))
        else:
            found.update(_VAULT_LOADER_CONTRACT)

    return {
        "commands": found,
        "case_insensitive": True,
    }
