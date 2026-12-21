# ----------------------------------------------------------------
# Extractor: Nushell Commands, Aliases & OS Guards
# ----------------------------------------------------------------
"""Extract real Nushell `def` and `alias` definitions with OS guard info."""

from __future__ import annotations

import re
from pathlib import Path
from typing import Any

_NU_DEF_RX = re.compile(
    r"^\s*(?:export\s+)?def\s+(?:--[a-z-]+\s+)*[\"']?([A-Za-z0-9_.-]+)[\"']?\s*(?:\[|\()",
    re.M,
)
_NU_ALIAS_RX = re.compile(
    r"^\s*(?:export\s+)?alias\s+[\"']?([A-Za-z0-9_.-]+)[\"']?\s*=",
    re.M,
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


def _scan_nu_file(path: Path) -> tuple[set[str], set[str]]:
    """Extract commands and `_is_windows`-guarded definitions from a `.nu` file.

    Args:
        path: Path to a Nushell script file.

    Returns:
        Tuple of `(commands, os_guarded_commands)`.
    """
    text = path.read_text(encoding="utf-8", errors="ignore")
    found: set[str] = set(_NU_DEF_RX.findall(text))
    found.update(_NU_ALIAS_RX.findall(text))

    os_guarded: set[str] = set()
    matches = list(_NU_DEF_RX.finditer(text))
    for idx, match in enumerate(matches):
        name = match.group(1)
        start = match.end()
        end = matches[idx + 1].start() if idx + 1 < len(matches) else len(text)
        body = text[start:end]
        if "_is_windows" in body:
            os_guarded.add(name)
    return found, os_guarded


def extract_nu_commands(shell_root: Path) -> dict[str, Any]:
    """Extract all commands exposed by `target/common/nushell/`.

    Args:
        shell_root: Root directory of the `Shell` repository.

    Returns:
        Dictionary with `commands`, `os_guarded`, and `case_insensitive`.
    """
    nu_dir = shell_root / "target" / "common" / "nushell"
    found: set[str] = set()
    os_guarded: set[str] = set()
    loads_vault = False
    if nu_dir.is_dir():
        for script in sorted(nu_dir.glob("*.nu")):
            cmds, guarded = _scan_nu_file(script)
            found.update(cmds)
            os_guarded.update(guarded)
            if "vault.nu" in script.read_text(encoding="utf-8", errors="ignore"):
                loads_vault = True

    if loads_vault:
        sibling_vault = shell_root.parent / "Vault" / "vault.nu"
        if sibling_vault.is_file():
            v_cmds, _ = _scan_nu_file(sibling_vault)
            found.update(v_cmds)
        else:
            found.update(_VAULT_LOADER_CONTRACT)

    return {
        "commands": found,
        "os_guarded": os_guarded,
        "case_insensitive": False,
    }
