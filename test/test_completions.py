# ----------------------------------------------------------------
# Test: Universal Shell Completions Pipeline & Drift Auditor
# ----------------------------------------------------------------
"""Unit tests for the hybrid completion IR generator and drift auditor."""

from __future__ import annotations

import argparse
import copy
import importlib.util
import json
import re
import sys
import unittest
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from types import ModuleType

SHELL_ROOT = Path(__file__).resolve().parent.parent
SCRIPTS_DIR = SHELL_ROOT / ".scripts"


def _load_script(name: str, filename: str) -> ModuleType:
    """Load a hyphenated Python script from `Shell/.scripts/` by filename.

    Args:
        name: Synthetic module name.
        filename: Script basename inside `Shell/.scripts/`.

    Returns:
        Executed module object.
    """
    path = SCRIPTS_DIR / filename
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


GEN = _load_script("_test_gen_completions", "gen-completions.py")
AUDIT = _load_script("_test_audit_completions", "audit-completions.py")


class CompletionsPipelineTests(unittest.TestCase):
    """Verify hybrid spec compilation, target generators, and drift checks."""

    def test_compiled_spec_matches_committed_json(self) -> None:
        """Compiled hybrid IR matches `completions-spec.json` semantically."""
        committed = json.loads((SCRIPTS_DIR / "completions-spec.json").read_text(encoding="utf-8"))
        compiled = GEN.build_spec(SHELL_ROOT)
        self.assertEqual(committed, compiled)
        self.assertEqual(len(compiled["groups"]), 18)

    def test_audit_passes_on_repository(self) -> None:
        """Repository completions pass all schema, CLI, and alias checks."""
        self.assertEqual(AUDIT.run_audit(SHELL_ROOT), [])

    def test_audit_detects_drift_mutations(self) -> None:
        """Auditor flags missing flags, missing aliases, duplicates, and orphan flag values."""
        base = GEN.build_spec(SHELL_ROOT)

        mut_flag = copy.deepcopy(base)
        mut_flag["groups"]["archive_maker"]["flags"] = [
            pair for pair in mut_flag["groups"]["archive_maker"]["flags"] if pair[0] != "--fit"
        ]
        errs_flag = AUDIT.audit_spec(SHELL_ROOT, mut_flag)
        self.assertTrue(any("--fit" in err for err in errs_flag), errs_flag)

        mut_alias = copy.deepcopy(base)
        mut_alias["groups"]["vcs_helpers"]["commands"].remove("grev")
        errs_alias = AUDIT.audit_spec(SHELL_ROOT, mut_alias)
        self.assertTrue(any("grev" in err for err in errs_alias), errs_alias)

        mut_dup = copy.deepcopy(base)
        mut_dup["groups"]["userland"]["commands"].append("userland")
        errs_dup = AUDIT.audit_spec(SHELL_ROOT, mut_dup)
        self.assertTrue(any("duplicate command" in err for err in errs_dup), errs_dup)

        mut_fval = copy.deepcopy(base)
        mut_fval["groups"]["userland"]["flag_values"] = {"--ghost": [["a", "A"]]}
        errs_fval = AUDIT.audit_spec(SHELL_ROOT, mut_fval)
        self.assertTrue(any("--ghost" in err for err in errs_fval), errs_fval)

        mut_agy = copy.deepcopy(base)
        mut_agy["groups"]["agy_export"]["flags"].append(["--output", "Phantom"])
        errs_agy = AUDIT.audit_spec(SHELL_ROOT, mut_agy)
        self.assertTrue(any("--output" in err for err in errs_agy), errs_agy)

    def test_extract_argparse_flags_skips_suppressed(self) -> None:
        """`extract_argparse_flags` excludes positionals and `argparse.SUPPRESS` options."""
        parser = argparse.ArgumentParser(prog="demo")
        parser.add_argument("target", nargs="?")
        parser.add_argument("-v", "--verbose", action="store_true", help="Verbose output")
        parser.add_argument("--secret", help=argparse.SUPPRESS)
        extracted = GEN.extract_argparse_flags(parser)
        names = [flag for flag, _ in extracted]
        self.assertIn("-v", names)
        self.assertIn("--verbose", names)
        self.assertIn("-h", names)
        self.assertIn("--help", names)
        self.assertNotIn("--secret", names)
        self.assertNotIn("target", names)

    def test_fish_emits_short_flag_values(self) -> None:
        """Fish generator attaches `-x -a` completions to short value flags `-f` and `-p`."""
        fish_src = GEN.gen_fish(GEN.build_spec(SHELL_ROOT))
        self.assertRegex(
            fish_src,
            r"complete -c make-archive -s 'f' -x -a '[^']*zip[^']*tZ[^']*'",
        )
        self.assertRegex(
            fish_src,
            r"complete -c make-archive -s 'p' -x -a '[^']*default[^']*code[^']*'",
        )

    def test_pwsh_cmd_info_deduplicates_case_insensitive(self) -> None:
        """PowerShell `Show-ShellCmdInfo` emits one switch branch per lowercase command."""
        pwsh_src = GEN.gen_cmd_info_pwsh(GEN.build_spec(SHELL_ROOT))
        mktz_matches = re.findall(r"^\t\t'(mkt[zZ])' \{", pwsh_src, re.M)
        self.assertEqual(len(mktz_matches), 1)
        upall_matches = re.findall(r"^\t\t'(update-all|Update-All)' \{", pwsh_src, re.M)
        self.assertEqual(len(upall_matches), 1)

    def test_zsh_and_bash_value_flag_skip_is_scoped(self) -> None:
        """Vault's boolean `-f` is not skipped as value-taking while `extract_archive` skips `-C`."""
        spec = GEN.build_spec(SHELL_ROOT)
        zsh_src = GEN.gen_zsh(spec)
        bash_src = GEN.gen_bash(spec)
        for src, fn_name in (
            (zsh_src, "_ushell_comp_vault_ecosystem"),
            (bash_src, "_ushell_bash_vault_ecosystem"),
        ):
            block = src.split(f"{fn_name}() {{", 1)[1].split("\n}\n", 1)[0]
            self.assertNotIn("(( _i += 2 ))", block)
        for src, fn_name in (
            (zsh_src, "_ushell_comp_extract_archive"),
            (bash_src, "_ushell_bash_extract_archive"),
        ):
            block = src.split(f"{fn_name}() {{", 1)[1].split("\n}\n", 1)[0]
            self.assertIn("-C|--directory", block)
        for src, fn_name in (
            (zsh_src, "_ushell_comp_archive_maker"),
            (bash_src, "_ushell_bash_archive_maker"),
        ):
            block = src.split(f"{fn_name}() {{", 1)[1].split("\n}\n", 1)[0]
            self.assertIn("-f|--format", block)
            self.assertIn("-p|--profile", block)

    def test_archive_help_derived_from_spec(self) -> None:
        """`_archive.cli` help strings expose canonical usage and all formats."""
        fn_dir = str(SHELL_ROOT / "library" / "functions")
        if fn_dir not in sys.path:
            sys.path.insert(0, fn_dir)
        from _archive import cli, formats

        self.assertIn("Uso: make-archive", cli.MAKE_HELP)
        self.assertIn("Uso: extract-archive", cli.EXTRACT_HELP)
        for fmt, _, _ in formats.FORMATS:
            self.assertIn(f"mk{fmt}", cli.MAKE_HELP)
        self.assertIn("mktz", cli.MAKE_HELP)

    def test_ps1_targets_use_crlf_on_disk(self) -> None:
        """Generated PowerShell files persist CRLF line endings with no bare LF."""
        for rel in (
            Path("completions/pwsh/universal-shell.ps1"),
            Path("target/windows/powershell/lib/cmd-info.ps1"),
        ):
            raw = (SHELL_ROOT / rel).read_bytes()
            self.assertIn(b"\r\n", raw, rel)
            self.assertNotIn(b"\n", raw.replace(b"\r\n", b""), rel)

    def test_emacs_aweshell_copy_in_sync(self) -> None:
        """Sibling Emacs `aweshell-completions.el` stays identical when present."""
        sibling = SHELL_ROOT.parent / "Editor" / "Emacs" / "usr" / "local" / "aweshell" / "aweshell-completions.el"
        if not sibling.is_file():
            self.skipTest("Sibling Editor/Emacs repository not present")
        local_copy = SHELL_ROOT / "completions" / "emacs" / "aweshell-completions.el"
        self.assertEqual(sibling.read_bytes(), local_copy.read_bytes())


    def test_per_shell_specs_and_parity_matrix_synced(self) -> None:
        """All per-shell JSON specs and parity matrix match live extraction."""
        canonical, shell_specs, parity = GEN.build_all_specs(SHELL_ROOT)
        specs_dir = SHELL_ROOT / "completions" / "specs"
        for shell_name, expected in shell_specs.items():
            committed = json.loads((specs_dir / f"{shell_name}.json").read_text(encoding="utf-8"))
            self.assertEqual(committed, expected, f"drift in {shell_name}.json")
        committed_parity = json.loads((specs_dir / "parity-matrix.json").read_text(encoding="utf-8"))
        self.assertEqual(committed_parity, parity)
        self.assertEqual(committed_parity["version"], canonical["version"])

    def test_zero_ghost_completions_across_shells(self) -> None:
        """Windows-only commands never leak into UNIX shells and vice versa."""
        zsh_src = (SHELL_ROOT / "completions" / "zsh" / "_universal-shell").read_text(encoding="utf-8")
        fish_src = (SHELL_ROOT / "completions" / "fish" / "universal-shell.fish").read_text(encoding="utf-8")
        nu_src = (SHELL_ROOT / "completions" / "nu" / "universal-shell.nu").read_text(encoding="utf-8")
        pwsh_src = (SHELL_ROOT / "completions" / "pwsh" / "universal-shell.ps1").read_text(encoding="utf-8")
        cmd_src = (SHELL_ROOT / "completions" / "cmd" / "universal-shell.lua").read_text(encoding="utf-8")

        for unix_src in (zsh_src, fish_src, nu_src):
            self.assertNotIn("Invoke-Setup", unix_src)
            self.assertNotIn("Update-Windows", unix_src)

        for win_src in (pwsh_src, cmd_src):
            self.assertNotIn("'upapt'", win_src)
            self.assertNotIn('"upapt"', win_src)
            self.assertNotIn("'pf-status'", win_src)
            self.assertNotIn('"pf-status"', win_src)
            self.assertNotIn("'window-manager'", win_src)
            self.assertNotIn('"window-manager"', win_src)
            self.assertNotIn("'be-save'", win_src)
            self.assertNotIn('"be-save"', win_src)

    def test_homogeneous_interface_contract_across_shells(self) -> None:
        """Shared commands preserve identical canonical flags and subcommands."""
        canonical, shell_specs, _ = GEN.build_all_specs(SHELL_ROOT)
        for shell_name, spec in shell_specs.items():
            for gname, gdata in spec["groups"].items():
                ref = canonical["groups"][gname]
                self.assertEqual(gdata.get("subcommands", []), ref.get("subcommands", []), f"{shell_name}:{gname}")
                self.assertEqual(gdata.get("flags", []), ref.get("flags", []), f"{shell_name}:{gname}")
                self.assertEqual(gdata.get("flag_values", {}), ref.get("flag_values", {}), f"{shell_name}:{gname}")


if __name__ == "__main__":
    unittest.main()
