#!/usr/bin/env python3
# ----------------------------------------------------------------
# Utility: Universal Shell Completions Drift Auditor
# ----------------------------------------------------------------
"""Audit `completions-spec.json` against co-located specs, CLIs, and aliases."""

from __future__ import annotations

import argparse
import ast
import importlib.util
import json
import re
import sys
from pathlib import Path
from collections.abc import Mapping
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Sequence
    from types import ModuleType
    from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from completions import SHELL_TARGETS, build_parity_matrix, build_shell_specs

SHELL_ROOT = SCRIPT_DIR.parent

_ALIAS_ASSIGN_RX = re.compile(r"([A-Za-z0-9_-]+)=(\"[^\"]*\"|'[^']*')")
_PUBLIC_FN_RX = re.compile(r"^([A-Za-z][A-Za-z0-9_-]*)\s*\(\)\s*\{")
_FLAG_TOKEN_RX = re.compile(r"^--?[A-Za-z][A-Za-z0-9-]*$")
_ARCHIVE_WRAPPER_FLAGS: frozenset[str] = frozenset({"-i", "--info"})
_ARCHIVE_REQUIRED_COMMANDS: frozenset[str] = frozenset({"make-archive", "mkar", "mktz"})
_EXTRACT_REQUIRED_COMMANDS: frozenset[str] = frozenset({"extract-archive", "extract", "x"})
_AGY_REQUIRED_COMMANDS: frozenset[str] = frozenset({"agy-export", "agy-exp", "agye"})


def _configure_stdio() -> None:
    """Reconfigure standard output streams to UTF-8 when supported."""
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            reconfigure(encoding="utf-8", errors="replace")


def _load_module(name: str, path: Path) -> ModuleType:
    """Load a standalone Python module from PATH without relying on `sys.path`.

    Args:
        name: Synthetic module name registered during execution.
        path: Absolute filesystem path to the Python source file.

    Returns:
        Executed module object.

    Raises:
        RuntimeError: When importlib cannot construct a loader for PATH.
    """
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load module from {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def _flag_names(raw_flags: Sequence[Any]) -> list[str]:
    """Extract flag names from normalized `[flag, desc]` or bare `str` entries.

    Args:
        raw_flags: Raw `flags` list from a completion group dictionary.

    Returns:
        Ordered list of flag strings.
    """
    return [str(item[0]) if isinstance(item, (list, tuple)) else str(item) for item in raw_flags]


def _extract_flags_from_functions(source_path: Path, function_names: set[str]) -> dict[str, set[str]]:
    """Scan selected function ASTs for CLI flag string literals.

    Args:
        source_path: Python file containing argument parsing functions.
        function_names: Names of top-level functions to inspect.

    Returns:
        Mapping from each requested function name to the set of flag tokens found.
    """
    tree = ast.parse(source_path.read_text(encoding="utf-8"), filename=str(source_path))
    found: dict[str, set[str]] = {name: set() for name in function_names}
    for node in tree.body:
        if not isinstance(node, ast.FunctionDef) or node.name not in found:
            continue
        bucket = found[node.name]
        for child in ast.walk(node):
            if isinstance(child, ast.Constant) and isinstance(child.value, str):
                value = child.value
                if value.endswith("=") and value.startswith("--"):
                    value = value[:-1]
                if _FLAG_TOKEN_RX.match(value):
                    bucket.add(value)
    return found


def _collect_shell_aliases(paths: Sequence[Path]) -> list[tuple[Path, int, str, str]]:
    """Parse `alias` assignments (including multi-alias lines) from POSIX sh files.

    Args:
        paths: Shell script files to scan.

    Returns:
        List of `(path, line_number, alias_name, target_command)` tuples.
    """
    records: list[tuple[Path, int, str, str]] = []
    for path in paths:
        for lineno, raw_line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            stripped = raw_line.strip()
            if not stripped.startswith("alias "):
                continue
            rest = stripped[6:].strip()
            if rest.startswith("-- "):
                rest = rest[3:].strip()
            for match in _ALIAS_ASSIGN_RX.finditer(rest):
                alias_name = match.group(1)
                rhs = match.group(2)[1:-1].strip()
                parts = rhs.split()
                if parts:
                    records.append((path, lineno, alias_name, parts[0]))
    return records


def _audit_schema(spec: Mapping[str, Any]) -> list[str]:
    """Validate structural integrity, duplicates, flag values, and `info_meta`.

    Args:
        spec: Parsed completion specification dictionary.

    Returns:
        List of human-readable error strings.
    """
    errors: list[str] = []
    if spec.get("version") != 1:
        errors.append(f"schema: expected version 1, got {spec.get('version')!r}")
    groups = spec.get("groups")
    if not isinstance(groups, Mapping) or not groups:
        return [*errors, "schema: 'groups' must be a non-empty object"]

    seen_exact: dict[str, str] = {}
    seen_ci_group: dict[str, str] = {}
    for gname, gdata in groups.items():
        if not isinstance(gdata, Mapping):
            errors.append(f"schema: group '{gname}' must be an object")
            continue
        cmds = gdata.get("commands")
        if not isinstance(cmds, list) or not cmds or not all(isinstance(c, str) and c for c in cmds):
            errors.append(f"schema: group '{gname}' must define a non-empty list of command strings")
            cmds = []
        for cmd in cmds:
            if cmd in seen_exact:
                errors.append(f"duplicate command '{cmd}' in '{gname}' and '{seen_exact[cmd]}'")
            else:
                seen_exact[cmd] = gname
            lower = cmd.lower()
            prev_group = seen_ci_group.get(lower)
            if prev_group is not None and prev_group != gname:
                errors.append(
                    f"case-insensitive cross-group collision for '{cmd}' in '{gname}' and '{prev_group}'"
                )
            else:
                seen_ci_group[lower] = gname
        if not isinstance(gdata.get("subcommands", []), list):
            errors.append(f"schema: group '{gname}' field 'subcommands' must be a list")
        raw_flags = gdata.get("flags", [])
        if not isinstance(raw_flags, list):
            errors.append(f"schema: group '{gname}' field 'flags' must be a list")
            raw_flags = []
        flag_list = _flag_names(raw_flags)
        seen_flags: set[str] = set()
        for flag in flag_list:
            if flag in seen_flags:
                errors.append(f"duplicate flag '{flag}' in group '{gname}'")
            seen_flags.add(flag)
        fvals = gdata.get("flag_values", {})
        if not isinstance(fvals, Mapping):
            errors.append(f"schema: group '{gname}' field 'flag_values' must be an object")
            continue
        for fkey, values in fvals.items():
            if fkey not in seen_flags:
                errors.append(f"flag_values key '{fkey}' is missing from '{gname}' flags")
            if not isinstance(values, list) or not values:
                errors.append(f"flag_values['{fkey}'] in '{gname}' must be a non-empty list")

    meta = spec.get("info_meta")
    if not isinstance(meta, Mapping):
        return [*errors, "schema: 'info_meta' must be an object"]
    g_meta = meta.get("groups")
    c_meta = meta.get("commands")
    if not isinstance(g_meta, Mapping) or not isinstance(c_meta, Mapping):
        return [*errors, "schema: 'info_meta.groups' and 'info_meta.commands' must be objects"]
    for gname in groups:
        entry = g_meta.get(gname)
        if not isinstance(entry, Mapping) or not entry.get("title") or not entry.get("category"):
            errors.append(f"info_meta.groups['{gname}'] must define non-empty title and category")
    for gname in g_meta:
        if gname not in groups:
            errors.append(f"orphan info_meta.groups entry '{gname}'")
    for cmd in c_meta:
        if cmd not in seen_exact:
            errors.append(f"orphan info_meta.commands entry '{cmd}'")
    return errors


def _ensure_import_paths(shell_root: Path) -> None:
    """Insert `Shell/library` package roots into `sys.path` when absent.

    Args:
        shell_root: Root directory of the `Shell` repository.
    """
    for candidate in (
        shell_root / "library",
        shell_root / "library" / "functions",
        shell_root / "library" / "virtualization",
    ):
        text = str(candidate)
        if text not in sys.path:
            sys.path.insert(0, text)


def _audit_archive(shell_root: Path, groups: Mapping[str, Any]) -> list[str]:
    """Verify `_archive` commands, flags, formats, and profiles match the spec.

    Args:
        shell_root: Root directory of the `Shell` repository.
        groups: `spec["groups"]` mapping.

    Returns:
        List of human-readable drift messages.
    """
    from _archive import filters, formats

    errors: list[str] = []
    cli_path = shell_root / "library" / "functions" / "_archive" / "cli.py"
    scanned = _extract_flags_from_functions(cli_path, {"run_make", "run_extract"})

    make_grp = groups.get("archive_maker")
    if not isinstance(make_grp, Mapping):
        errors.append("archive: missing group 'archive_maker'")
    else:
        expected_make_flags = scanned["run_make"] | _ARCHIVE_WRAPPER_FLAGS
        actual_make_flags = set(_flag_names(make_grp.get("flags", [])))
        missing = sorted(expected_make_flags - actual_make_flags)
        extra = sorted(actual_make_flags - expected_make_flags)
        if missing:
            errors.append(f"archive_maker missing flags: {', '.join(missing)}")
        if extra:
            errors.append(f"archive_maker unexpected flags: {', '.join(extra)}")

        expected_formats = [fmt for fmt, _, _ in formats.FORMATS]
        fvals = make_grp.get("flag_values", {})
        for fkey in ("-f", "--format"):
            actual_vals = _flag_names(fvals.get(fkey, []))
            if actual_vals != expected_formats:
                errors.append(
                    f"archive_maker flag_values['{fkey}'] mismatch: expected {expected_formats}, got {actual_vals}"
                )
        for fkey in ("-p", "--profile"):
            actual_set = set(_flag_names(fvals.get(fkey, [])))
            if actual_set != filters.VALID_PROFILES:
                errors.append(
                    f"archive_maker flag_values['{fkey}'] mismatch: expected {sorted(filters.VALID_PROFILES)}, got {sorted(actual_set)}"
                )
        expected_cmds = _ARCHIVE_REQUIRED_COMMANDS | {f"mk{fmt}" for fmt in expected_formats}
        actual_cmds = set(make_grp.get("commands", []))
        missing_cmds = sorted(expected_cmds - actual_cmds)
        if missing_cmds:
            errors.append(f"archive_maker missing commands: {', '.join(missing_cmds)}")

    ext_grp = groups.get("extract_archive")
    if not isinstance(ext_grp, Mapping):
        errors.append("archive: missing group 'extract_archive'")
    else:
        expected_ext_flags = scanned["run_extract"] | _ARCHIVE_WRAPPER_FLAGS
        actual_ext_flags = set(_flag_names(ext_grp.get("flags", [])))
        missing = sorted(expected_ext_flags - actual_ext_flags)
        extra = sorted(actual_ext_flags - expected_ext_flags)
        if missing:
            errors.append(f"extract_archive missing flags: {', '.join(missing)}")
        if extra:
            errors.append(f"extract_archive unexpected flags: {', '.join(extra)}")
        actual_cmds = set(ext_grp.get("commands", []))
        missing_cmds = sorted(_EXTRACT_REQUIRED_COMMANDS - actual_cmds)
        if missing_cmds:
            errors.append(f"extract_archive missing commands: {', '.join(missing_cmds)}")
    return errors


def _audit_hypervisor(shell_root: Path, groups: Mapping[str, Any]) -> list[str]:
    """Verify `_hyp` setup profiles, parser flags, and public shell functions.

    Args:
        shell_root: Root directory of the `Shell` repository.
        groups: `spec["groups"]` mapping.

    Returns:
        List of human-readable drift messages.
    """
    from _hyp import profile, spec as hyp_spec

    errors: list[str] = []
    profile_path = shell_root / "library" / "virtualization" / "_hyp" / "profile.py"
    scanned = _extract_flags_from_functions(
        profile_path, {"parse_args", "extract_name_flag", "parse_destroy_args"}
    )
    required_flags = (
        scanned["parse_args"] | scanned["extract_name_flag"] | scanned["parse_destroy_args"]
    ) - hyp_spec.ALIAS_FLAGS
    expected_setup = list(profile.VALID_SETUP_PROFILES)

    for gname in ("vm_manager", "container_manager"):
        grp = groups.get(gname)
        if not isinstance(grp, Mapping):
            errors.append(f"hypervisor: missing group '{gname}'")
            continue
        actual_setup = _flag_names(grp.get("flag_values", {}).get("--setup", []))
        if actual_setup != expected_setup:
            errors.append(
                f"{gname} flag_values['--setup'] mismatch: expected {expected_setup}, got {actual_setup}"
            )
        actual_flags = set(_flag_names(grp.get("flags", [])))
        missing = sorted(required_flags - actual_flags)
        if missing:
            errors.append(f"{gname} missing _hyp/profile.py flags: {', '.join(missing)}")

    hyp_sh = shell_root / "library" / "hypervisor.sh"
    public_fns: set[str] = set()
    for line in hyp_sh.read_text(encoding="utf-8").splitlines():
        match = _PUBLIC_FN_RX.match(line)
        if match:
            public_fns.add(match.group(1))
    spec_hyp_cmds: set[str] = set()
    for gname in ("vm_manager", "vms_overview", "container_manager"):
        grp = groups.get(gname)
        if isinstance(grp, Mapping):
            spec_hyp_cmds.update(grp.get("commands", []))
    missing_fns = sorted(public_fns - spec_hyp_cmds)
    if missing_fns:
        errors.append(f"hypervisor.sh public functions missing from spec: {', '.join(missing_fns)}")
    extra_fns = sorted(spec_hyp_cmds - public_fns)
    if extra_fns:
        errors.append(f"hypervisor spec commands missing from hypervisor.sh: {', '.join(extra_fns)}")
    return errors


def _audit_agy_export(shell_root: Path, groups: Mapping[str, Any]) -> list[str]:
    """Verify `agy_export` matches `agy-export.py`'s `argparse` definitions.

    Args:
        shell_root: Root directory of the `Shell` repository.
        groups: `spec["groups"]` mapping.

    Returns:
        List of human-readable drift messages.
    """
    errors: list[str] = []
    grp = groups.get("agy_export")
    if not isinstance(grp, Mapping):
        return ["agy_export: missing group 'agy_export'"]
    agy_mod = _load_module("_ushell_agy_export", shell_root / ".scripts" / "agy-export.py")
    parser = agy_mod.build_parser()
    expected_flags: set[str] = set()
    for action in parser._actions:
        if action.help is argparse.SUPPRESS:
            continue
        expected_flags.update(action.option_strings)
    actual_flags = set(_flag_names(grp.get("flags", [])))
    missing = sorted(expected_flags - actual_flags)
    extra = sorted(actual_flags - expected_flags)
    if missing:
        errors.append(f"agy_export missing argparse flags: {', '.join(missing)}")
    if extra:
        errors.append(f"agy_export unexpected flags: {', '.join(extra)}")
    missing_cmds = sorted(_AGY_REQUIRED_COMMANDS - set(grp.get("commands", [])))
    if missing_cmds:
        errors.append(f"agy_export missing commands: {', '.join(missing_cmds)}")
    return errors


def _audit_aliases(shell_root: Path, groups: Mapping[str, Any]) -> list[str]:
    """Ensure aliases targeting known completion commands belong to their group.

    Args:
        shell_root: Root directory of the `Shell` repository.
        groups: `spec["groups"]` mapping.

    Returns:
        List of human-readable drift messages.
    """
    errors: list[str] = []
    cmd_to_group: dict[str, str] = {}
    for gname, gdata in groups.items():
        if isinstance(gdata, Mapping):
            for cmd in gdata.get("commands", []):
                cmd_to_group[cmd] = gname
    alias_files = (
        shell_root / "core" / "environment.sh",
        shell_root / "library" / "functions.sh",
    )
    for path, lineno, alias_name, target in _collect_shell_aliases(alias_files):
        target_group = cmd_to_group.get(target)
        if target_group is None:
            continue
        alias_group = cmd_to_group.get(alias_name)
        if alias_group != target_group:
            rel = path.relative_to(shell_root)
            errors.append(
                f"alias '{alias_name}' -> '{target}' ({rel}:{lineno}) missing from group '{target_group}'"
            )
    return errors


def audit_spec(shell_root: Path, spec: Mapping[str, Any]) -> list[str]:
    """Run all drift and integrity checks against an in-memory SPEC mapping.

    Args:
        shell_root: Root directory of the `Shell` repository.
        spec: Parsed completion specification dictionary.

    Returns:
        List of drift or schema errors; empty when fully synchronized.
    """
    _ensure_import_paths(shell_root)
    errors = _audit_schema(spec)
    groups = spec.get("groups")
    if isinstance(groups, Mapping):
        errors.extend(_audit_archive(shell_root, groups))
        errors.extend(_audit_hypervisor(shell_root, groups))
        errors.extend(_audit_agy_export(shell_root, groups))
        errors.extend(_audit_aliases(shell_root, groups))
    return errors


def _audit_per_shell_specs(shell_root: Path, canonical: Mapping[str, Any]) -> list[str]:
    """Verify per-shell specs and parity matrix are synced and ghost-free.

    Args:
        shell_root: Root directory of the `Shell` repository.
        canonical: Compiled canonical `completions-spec.json` mapping.

    Returns:
        List of drift, ghost-command, or interface-mismatch errors.
    """
    errors: list[str] = []
    specs_dir = shell_root / "completions" / "specs"
    expected_specs, extracted = build_shell_specs(shell_root, canonical)
    expected_parity = build_parity_matrix(canonical, expected_specs)
    canonical_groups = canonical.get("groups", {})

    for shell_name in SHELL_TARGETS:
        path = specs_dir / f"{shell_name}.json"
        if not path.is_file():
            errors.append(f"missing per-shell spec {path.relative_to(shell_root)}")
            continue
        try:
            committed = json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            errors.append(f"invalid JSON in {path.relative_to(shell_root)}: {exc}")
            continue
        if committed != expected_specs[shell_name]:
            errors.append(f"{path.relative_to(shell_root)} is out of sync with shell sources")

        avail = extracted[shell_name]["commands"]
        is_ci = bool(extracted[shell_name].get("case_insensitive", False))
        avail_ci = {item.lower() for item in avail} if is_ci else set()
        for gname, gdata in committed.get("groups", {}).items():
            ref = canonical_groups.get(gname)
            if not isinstance(ref, Mapping):
                errors.append(f"{shell_name}.json: unknown group '{gname}'")
                continue
            for field in ("subcommands", "flags", "flag_values"):
                if gdata.get(field, []) != ref.get(field, []):
                    errors.append(f"{shell_name}.json: group '{gname}' violates homogeneous '{field}' contract")
            for cmd in gdata.get("commands", []):
                present = (cmd.lower() in avail_ci) if is_ci else (cmd in avail)
                if not present:
                    errors.append(f"{shell_name}.json: ghost command '{cmd}' not defined in {shell_name} sources")

    parity_path = specs_dir / "parity-matrix.json"
    if not parity_path.is_file():
        errors.append(f"missing parity matrix {parity_path.relative_to(shell_root)}")
    else:
        try:
            committed_parity = json.loads(parity_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            errors.append(f"invalid JSON in {parity_path.relative_to(shell_root)}: {exc}")
        else:
            if committed_parity != expected_parity:
                errors.append(f"{parity_path.relative_to(shell_root)} is out of sync with per-shell specs")
    return errors


def run_audit(shell_root: Path = SHELL_ROOT) -> list[str]:
    """Validate the committed `completions-spec.json` inside SHELL_ROOT.

    Args:
        shell_root: Root directory of the `Shell` repository.

    Returns:
        List of drift or schema errors; empty when fully synchronized.
    """
    spec_path = shell_root / ".scripts" / "completions-spec.json"
    if not spec_path.is_file():
        return [f"missing {spec_path}"]
    try:
        committed = json.loads(spec_path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        return [f"invalid JSON in {spec_path}: {exc}"]

    errors: list[str] = []
    gen_mod = _load_module("_ushell_gen_completions", shell_root / ".scripts" / "gen-completions.py")
    compiled = gen_mod.build_spec(shell_root)
    if committed != compiled:
        errors.append("completions-spec.json is semantically out of sync with compiled sources")
    errors.extend(audit_spec(shell_root, committed))
    errors.extend(_audit_per_shell_specs(shell_root, committed))
    return errors


def main(argv: Sequence[str] | None = None) -> int:
    """CLI entrypoint for `audit-completions.py`.

    Args:
        argv: Optional argument list excluding the program name.

    Returns:
        `0` when no drift is found, otherwise `1`.
    """
    _configure_stdio()
    parser = argparse.ArgumentParser(description="Audit Universal Shell completion specs for drift.")
    parser.add_argument("--root", type=Path, default=SHELL_ROOT, help="Path to Shell repository root.")
    args = parser.parse_args(argv)
    errors = run_audit(args.root.resolve())
    if errors:
        sys.stderr.write(f"❌ Found {len(errors)} completion drift issue(s):\n")
        for err in errors:
            sys.stderr.write(f"  - {err}\n")
        return 1
    sys.stdout.write("✅ Completions spec audit passed (0 drift issues).\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
