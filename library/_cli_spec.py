# ----------------------------------------------------------------
# Module: Universal Shell CLI Completion Spec Registry
# ----------------------------------------------------------------
"""Shared schema helpers and build-time registry for domain CLI specs."""

from __future__ import annotations

import importlib.util
import sys
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Mapping, Sequence
    from types import ModuleType
    from typing import Any

SPEC_VERSION: int = 1

COMMON_FLAGS: tuple[tuple[str, str], ...] = (
    ("--help", "Exibe ajuda"),
    ("-h", "Exibe ajuda"),
    ("--info", "Exibe metadados do comando"),
    ("-i", "Exibe metadados do comando"),
)

GROUP_ORDER: tuple[str, ...] = (
    "restore_point",
    "vm_manager",
    "vms_overview",
    "container_manager",
    "archive_maker",
    "extract_archive",
    "userland",
    "runtime",
    "runtime_exec",
    "setup_ecosystem",
    "vault_ecosystem",
    "profile_ecosystem",
    "system_updates",
    "agy_export",
    "agy_cli",
    "firewall_and_net",
    "display_and_editors",
    "vcs_helpers",
)

DOMAIN_SPECS: tuple[tuple[str, str | None], ...] = (
    ("core/spec.py", None),
    ("library/ecosystem/spec.py", None),
    ("library/functions/spec.py", None),
    ("library/functions/_archive/spec.py", "_archive.spec"),
    ("library/desktop/_desktop/spec.py", None),
    ("library/virtualization/_hyp/spec.py", "_hyp.spec"),
    ("library/system/_sys/spec.py", None),
)


def load_spec_module(name: str, path: Path) -> ModuleType:
    """Load a domain spec module from a filesystem path.

    Args:
        name: Synthetic module name for importlib.
        path: Absolute path to the domain ``spec.py`` file.

    Returns:
        Imported Python module object.

    Raises:
        RuntimeError: If importlib cannot locate or execute ``path``.
    """
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load CLI spec module from {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def validate_group(name: str, group: Mapping[str, Any]) -> None:
    """Validate minimal structural invariants of a completion group.

    Args:
        name: Canonical group identifier.
        group: Group mapping with commands, subcommands, and flags.

    Raises:
        ValueError: When required keys are missing or commands are empty.
    """
    cmds = group.get("commands")
    if not isinstance(cmds, (list, tuple)) or not cmds:
        raise ValueError(f"Group '{name}' must define a non-empty 'commands' list")
    if not isinstance(group.get("flags", []), (list, tuple)):
        raise ValueError(f"Group '{name}' has invalid 'flags' field")


def discover_domain_specs(shell_root: Path) -> list[ModuleType]:
    """Load all registered domain ``spec.py`` modules under ``shell_root``.

    Args:
        shell_root: Root directory of the ``Shell`` repository.

    Returns:
        Ordered list of loaded domain spec modules.
    """
    for root_cand in (shell_root / "library", shell_root / "library" / "functions", shell_root / "library" / "virtualization"):
        cand_str = str(root_cand)
        if cand_str not in sys.path:
            sys.path.insert(0, cand_str)
    modules: list[ModuleType] = []
    for idx, (rel, dotted) in enumerate(DOMAIN_SPECS):
        if dotted:
            mod = importlib.import_module(dotted)
        else:
            mod = load_spec_module(f"_cli_domain_spec_{idx}", shell_root / rel)
        modules.append(mod)
    return modules


def merge_domain_specs(
    modules: Sequence[ModuleType],
) -> tuple[dict[str, Any], dict[str, Any], dict[str, Any]]:
    """Merge groups and info metadata from domain spec modules.

    Args:
        modules: Sequence of domain spec modules exposing ``build_cli_spec``
            and ``INFO_META``.

    Returns:
        Tuple of ``(raw_groups, group_meta, command_meta)``.
    """
    raw_groups: dict[str, Any] = {}
    group_meta: dict[str, Any] = {}
    command_meta: dict[str, Any] = {}
    for mod in modules:
        groups = mod.build_cli_spec()
        for gname, gdata in groups.items():
            validate_group(gname, gdata)
            raw_groups[gname] = gdata
        meta = getattr(mod, "INFO_META", {})
        group_meta.update(meta.get("groups", {}))
        command_meta.update(meta.get("commands", {}))
    return raw_groups, group_meta, command_meta
