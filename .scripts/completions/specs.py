# ----------------------------------------------------------------
# Compiler: Per-Shell Filtered Specs & Cross-Shell Parity Matrix
# ----------------------------------------------------------------
"""Compile per-shell completion specs and cross-shell parity diagnostics."""

from __future__ import annotations

import copy
from collections.abc import Mapping
from pathlib import Path
from typing import Any

from .extract_cmd import extract_cmd_commands
from .extract_fish import extract_fish_commands
from .extract_nu import extract_nu_commands
from .extract_posix import extract_posix_commands
from .extract_pwsh import extract_pwsh_commands

SHELL_TARGETS: tuple[str, ...] = ("posix", "fish", "nu", "pwsh", "cmd")


def extract_all_shells(shell_root: Path) -> dict[str, dict[str, Any]]:
    """Run all modular per-shell extractors against SHELL_ROOT.

    Args:
        shell_root: Root directory of the `Shell` repository.

    Returns:
        Mapping from shell identifier to its extracted command inventory.
    """
    return {
        "posix": extract_posix_commands(shell_root),
        "fish": extract_fish_commands(shell_root),
        "nu": extract_nu_commands(shell_root),
        "pwsh": extract_pwsh_commands(shell_root),
        "cmd": extract_cmd_commands(shell_root),
    }


def _match_command(cmd: str, available: set[str], available_lower: set[str], case_insensitive: bool) -> bool:
    """Return True when CMD exists in the shell's extracted command set."""
    if case_insensitive:
        return cmd.lower() in available_lower
    return cmd in available


def filter_spec_for_shell(
    canonical_spec: Mapping[str, Any],
    shell_name: str,
    extracted: Mapping[str, Any],
) -> dict[str, Any]:
    """Filter CANONICAL_SPEC strictly to commands present in EXTRACTED.

    Preserves the Homogeneous Interface Contract: every retained command
    inherits the exact canonical `subcommands`, `flags`, and `flag_values`.

    Args:
        canonical_spec: Compiled canonical `completions-spec.json` mapping.
        shell_name: Target shell identifier (`posix`, `fish`, `nu`, `pwsh`, `cmd`).
        extracted: Output mapping from the shell's extractor module.

    Returns:
        Filtered per-shell specification dictionary.
    """
    available = set(extracted.get("commands", set()))
    case_insensitive = bool(extracted.get("case_insensitive", False))
    available_lower = {item.lower() for item in available} if case_insensitive else set()

    filtered_groups: dict[str, Any] = {}
    retained_commands: set[str] = set()
    for gname, gdata in canonical_spec["groups"].items():
        matched_cmds: list[str] = []
        seen_ci: set[str] = set()
        for cmd in gdata.get("commands", []):
            if not _match_command(cmd, available, available_lower, case_insensitive):
                continue
            if case_insensitive:
                key = cmd.lower()
                if key in seen_ci:
                    continue
                seen_ci.add(key)
            matched_cmds.append(cmd)
            retained_commands.add(cmd)
        if not matched_cmds:
            continue
        group_copy = copy.deepcopy(dict(gdata))
        group_copy["commands"] = matched_cmds
        filtered_groups[gname] = group_copy

    meta = canonical_spec.get("info_meta", {})
    g_meta = {k: copy.deepcopy(v) for k, v in meta.get("groups", {}).items() if k in filtered_groups}
    c_meta = {k: copy.deepcopy(v) for k, v in meta.get("commands", {}).items() if k in retained_commands}

    target_meta: dict[str, Any] = {
        "shell": shell_name,
        "case_insensitive": case_insensitive,
        "command_count": len(retained_commands),
        "group_count": len(filtered_groups),
    }
    if "by_os" in extracted:
        common = set(extracted.get("common", set()))
        os_scopes: dict[str, list[str]] = {}
        for os_name, os_cmds in sorted(extracted["by_os"].items()):
            exclusive = sorted(c for c in retained_commands if c in os_cmds and c not in common)
            if exclusive:
                os_scopes[os_name] = exclusive
        if os_scopes:
            target_meta["os_exclusive"] = os_scopes
    if "os_guarded" in extracted:
        guarded = sorted(c for c in retained_commands if c in extracted["os_guarded"])
        if guarded:
            target_meta["os_guarded"] = guarded

    return {
        "version": int(canonical_spec["version"]),
        "target": target_meta,
        "groups": filtered_groups,
        "info_meta": {
            "groups": g_meta,
            "commands": c_meta,
        },
    }


def build_shell_specs(
    shell_root: Path,
    canonical_spec: Mapping[str, Any],
) -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, Any]]]:
    """Extract all shells and compile one filtered JSON spec per shell.

    Args:
        shell_root: Root directory of the `Shell` repository.
        canonical_spec: Compiled canonical `completions-spec.json` mapping.

    Returns:
        Tuple of `(shell_specs, extracted_inventories)`.
    """
    extracted = extract_all_shells(shell_root)
    shell_specs = {
        shell_name: filter_spec_for_shell(canonical_spec, shell_name, extracted[shell_name])
        for shell_name in SHELL_TARGETS
    }
    return shell_specs, extracted


def build_parity_matrix(
    canonical_spec: Mapping[str, Any],
    shell_specs: Mapping[str, Mapping[str, Any]],
) -> dict[str, Any]:
    """Build a cross-shell parity matrix exposing coverage and gaps per group.

    Args:
        canonical_spec: Compiled canonical `completions-spec.json` mapping.
        shell_specs: Mapping of shell name to its filtered specification.

    Returns:
        JSON-serializable parity report dictionary.
    """
    shell_cmd_sets: dict[str, set[str]] = {}
    shell_ci_sets: dict[str, set[str]] = {}
    for shell_name in SHELL_TARGETS:
        spec = shell_specs[shell_name]
        cmds = {cmd for gdata in spec["groups"].values() for cmd in gdata.get("commands", [])}
        shell_cmd_sets[shell_name] = cmds
        shell_ci_sets[shell_name] = {c.lower() for c in cmds}

    total_canonical = sum(len(gdata.get("commands", [])) for gdata in canonical_spec["groups"].values())
    coverage: dict[str, dict[str, Any]] = {}
    for shell_name in SHELL_TARGETS:
        present = len(shell_cmd_sets[shell_name])
        pct = round((present / total_canonical) * 100.0, 1) if total_canonical else 100.0
        coverage[shell_name] = {
            "present": present,
            "canonical_total": total_canonical,
            "percent": pct,
        }

    groups_report: dict[str, Any] = {}
    for gname, gdata in canonical_spec["groups"].items():
        canonical_cmds = list(gdata.get("commands", []))
        per_shell_counts: dict[str, int] = {}
        missing_by_shell: dict[str, list[str]] = {}
        for shell_name in SHELL_TARGETS:
            is_ci = bool(shell_specs[shell_name].get("target", {}).get("case_insensitive", False))
            present_list = [
                cmd
                for cmd in canonical_cmds
                if (cmd.lower() in shell_ci_sets[shell_name] if is_ci else cmd in shell_cmd_sets[shell_name])
            ]
            missing_list = [cmd for cmd in canonical_cmds if cmd not in present_list]
            per_shell_counts[shell_name] = len(present_list)
            if missing_list:
                missing_by_shell[shell_name] = missing_list
        groups_report[gname] = {
            "canonical_count": len(canonical_cmds),
            "present_counts": per_shell_counts,
            "missing_by_shell": missing_by_shell,
        }

    return {
        "version": int(canonical_spec["version"]),
        "shells": list(SHELL_TARGETS),
        "coverage": coverage,
        "groups": groups_report,
    }
