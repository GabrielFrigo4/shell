#!/usr/bin/env python3
# ----------------------------------------------------------------
# Utility: Universal Multi-Shell Completions Generator
# ----------------------------------------------------------------
"""Compile hybrid CLI specs into `completions-spec.json` and shell targets."""

from __future__ import annotations

import argparse
import copy
import importlib.util
import json
import shutil
import subprocess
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
SPEC_PATH = SCRIPT_DIR / "completions-spec.json"
SPECS_DIR = SHELL_ROOT / "completions" / "specs"
EMACS_AWESHELL_DIR = SHELL_ROOT.parent / "Editor" / "Emacs" / "usr" / "local" / "aweshell"

_AGY_EXPORT_COMMANDS: tuple[str, ...] = ("agy-export", "agy-exp", "agye")

_KNOWN_VALUE_FLAGS: tuple[str, ...] = (
    "-n",
    "--name",
    "--distro",
    "--setup",
    "--with",
    "--fs",
    "--share",
    "--share-ro",
    "-u",
    "--user",
    "--format",
    "--profile",
    "-o",
    "--output",
    "--out",
    "-C",
    "--directory",
    "--id",
    "-S",
    "--max-size",
    "-B",
    "--max-total",
    "-x",
    "--exclude",
    "-I",
    "--include",
    "--only",
    "-m",
    "--mode",
    "--ram",
    "--cpus",
    "--disk",
    "--ip",
    "--engine",
    "--version",
)


def _configure_stdio() -> None:
    """Reconfigure stdout and stderr to UTF-8 when supported."""
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            reconfigure(encoding="utf-8", errors="replace")


def _load_module(name: str, path: Path) -> ModuleType:
    """Load a Python module directly from PATH.

    Args:
        name: Synthetic module name.
        path: Absolute filesystem path to the Python file.

    Returns:
        Executed module object.

    Raises:
        RuntimeError: When importlib cannot load PATH.
    """
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load module from {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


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


def _to_plain(value: Any) -> Any:
    """Recursively convert `Mapping` / `tuple` structures into plain JSON types.

    Args:
        value: Arbitrarily nested mapping, sequence, or scalar.

    Returns:
        JSON-serializable structure composed of dicts, lists, and scalars.
    """
    if isinstance(value, Mapping):
        return {str(k): _to_plain(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [_to_plain(item) for item in value]
    return copy.deepcopy(value)


def extract_argparse_flags(parser: argparse.ArgumentParser) -> list[list[str]]:
    """Introspect public option flags from an `argparse.ArgumentParser`.

    Positional arguments and options marked `help=argparse.SUPPRESS` are
    excluded. Help flags (`--help`, `-h`) are appended at the end with a
    Portuguese default description when using `argparse`'s built-in text.

    Args:
        parser: Configured `ArgumentParser` instance.

    Returns:
        Ordered list of `[flag, description]` pairs.
    """
    flags: list[list[str]] = []
    help_flags: list[list[str]] = []
    for action in parser._actions:
        if not action.option_strings or action.help is argparse.SUPPRESS:
            continue
        desc = str(action.help or "").strip()
        if isinstance(action, argparse._HelpAction):
            if desc == "show this help message and exit":
                desc = "Exibe ajuda"
            ordered_opts = sorted(action.option_strings, key=lambda opt: (not opt.startswith("--"), opt))
            for opt in ordered_opts:
                help_flags.append([opt, desc])
        else:
            for opt in action.option_strings:
                flags.append([opt, desc])
    flags.extend(help_flags)
    return flags


def build_spec(shell_root: Path = SHELL_ROOT) -> dict[str, Any]:
    """Assemble the complete completion IR from co-located domain Python specs.

    Args:
        shell_root: Root directory of the `Shell` repository.

    Returns:
        Compiled `completions-spec.json` dictionary.

    Raises:
        KeyError: When `GROUP_ORDER` references an undefined group.
    """
    _ensure_import_paths(shell_root)
    cli_spec = _load_module("_cli_spec", shell_root / "library" / "_cli_spec.py")
    modules = cli_spec.discover_domain_specs(shell_root)
    raw_groups, merged_g_meta, merged_c_meta = cli_spec.merge_domain_specs(modules)
    raw_groups = _to_plain(raw_groups)
    merged_g_meta = _to_plain(merged_g_meta)
    merged_c_meta = _to_plain(merged_c_meta)

    agy_mod = _load_module("_gen_agy_export", shell_root / ".scripts" / "agy-export.py")
    raw_groups["agy_export"] = {
        "commands": list(_AGY_EXPORT_COMMANDS),
        "subcommands": [],
        "flags": extract_argparse_flags(agy_mod.build_parser()),
    }

    order = list(cli_spec.GROUP_ORDER)
    ordered_groups: dict[str, Any] = {}
    for gname in order:
        if gname not in raw_groups:
            raise KeyError(f"GROUP_ORDER entry '{gname}' has no definition")
        ordered_groups[gname] = raw_groups[gname]
    for gname, gdata in raw_groups.items():
        if gname not in ordered_groups:
            ordered_groups[gname] = gdata

    ordered_g_meta = {gname: merged_g_meta[gname] for gname in ordered_groups if gname in merged_g_meta}
    for gname, meta_val in merged_g_meta.items():
        if gname not in ordered_g_meta:
            ordered_g_meta[gname] = meta_val

    return {
        "version": int(cli_spec.SPEC_VERSION),
        "groups": ordered_groups,
        "info_meta": {
            "groups": ordered_g_meta,
            "commands": merged_c_meta,
        },
    }


def _norm_items(raw_list: Sequence[Any]) -> list[tuple[str, str]]:
    """Normalize `[token, description]` pairs or bare token strings.

    Args:
        raw_list: Sequence of strings or two-element sequences.

    Returns:
        List of `(token, description)` tuples.
    """
    out: list[tuple[str, str]] = []
    for item in raw_list:
        if isinstance(item, (list, tuple)):
            out.append((str(item[0]), str(item[1]) if len(item) > 1 else ""))
        else:
            out.append((str(item), ""))
    return out


def _value_flag_pattern(gdata: Mapping[str, Any]) -> str:
    """Build a POSIX `case` alternation of value-taking flags for one group.

    Args:
        gdata: Single completion group dictionary.

    Returns:
        Pipe-joined flag pattern, or empty string when the group has none.
    """
    flags = [k for k, _ in _norm_items(gdata.get("flags", []))]
    flag_set = set(flags)
    fvals = gdata.get("flag_values", {})
    chosen: list[str] = []
    seen: set[str] = set()
    for candidate in flags:
        if (candidate in fvals or candidate in _KNOWN_VALUE_FLAGS) and candidate not in seen:
            chosen.append(candidate)
            seen.add(candidate)
    for candidate in fvals:
        if candidate in flag_set and candidate not in seen:
            chosen.append(candidate)
            seen.add(candidate)
    return "|".join(chosen)


def _esc_single(text: str) -> str:
    """Escape TEXT for inclusion inside single-quoted POSIX shell strings."""
    return text.replace("'", "'\"'\"'")


def _esc_zsh_desc(text: str) -> str:
    """Escape TEXT for Zsh `_describe` `'token:description'` entries."""
    return text.replace("\\", "\\\\").replace(":", "\\:").replace("'", "'\"'\"'")


def _esc_elisp(text: str) -> str:
    """Escape TEXT for Emacs Lisp double-quoted string literals."""
    return text.replace("\\", "\\\\").replace('"', '\\"')


def _esc_lua(text: str) -> str:
    """Escape TEXT for Lua double-quoted string literals."""
    return text.replace("\\", "\\\\").replace('"', '\\"')


def gen_zsh(spec: Mapping[str, Any]) -> str:
    """Render the Zsh `_universal-shell` completion script from SPEC.

    Args:
        spec: Compiled completion specification dictionary.

    Returns:
        Zsh completion script text using LF line endings.
    """
    lines = [
        "#compdef _universal-shell",
        "# Generated by Shell/.scripts/gen-completions.py from completions-spec.json",
        "# Do not edit manually; run 'make completions'.",
        "",
        "_universal_shell_rp_targets() {",
        "  local -a targets",
        '  if command -v bectl > "/dev/null" 2>&1; then',
        "    targets=(${(f)\"$(bectl list -H 2> \"/dev/null\" | awk '{print $1}')\"})",
        '  elif command -v beadm > "/dev/null" 2>&1; then',
        "    targets=(${(f)\"$(beadm list -H 2> \"/dev/null\" | awk -F';' '{print $1}')\"})",
        "  fi",
        "  (( ${#targets[@]} )) && _describe -t targets 'restore point' targets",
        "}",
        "",
        "_universal_shell_vm_targets() {",
        "  local -a targets",
        '  local _vm_root="${VM_ROOT:-/zroot/vm}"',
        "  local _d",
        '  if [[ -d "${_vm_root}" ]]; then',
        '    for _d in "${_vm_root}"/*(N/:t); do',
        '      case "${_d}" in .*|iso|templates) ;; *) targets+=("${_d}") ;; esac',
        "    done",
        "  fi",
        '  local _q_root="${XDG_DATA_HOME:-${HOME}/.local/share}/vm"',
        '  if [[ -d "${_q_root}" ]]; then',
        '    for _d in "${_q_root}"/*(N/:t); do',
        '      case "${_d}" in .*|iso) ;; *) targets+=("${_d}") ;; esac',
        "    done",
        "  fi",
        '  if command -v virsh > "/dev/null" 2>&1; then',
        "    targets+=(${(f)\"$(virsh list --all --name 2> \"/dev/null\" | awk 'NF')\"})",
        "  fi",
        '  if command -v vmctl > "/dev/null" 2>&1; then',
        "    targets+=(${(f)\"$(vmctl status 2> \"/dev/null\" | awk 'NR>1 && $NF!=\"\" {print $NF}')\"})",
        "  fi",
        '  if command -v zadm > "/dev/null" 2>&1; then',
        "    targets+=(${(f)\"$(zadm list -H -b bhyve 2> \"/dev/null\" | awk '{print $1}')\"})",
        "  fi",
        "  typeset -U targets",
        "  (( ${#targets[@]} )) && _describe -t targets 'VM' targets",
        "}",
        "",
        "_universal_shell_ct_targets() {",
        "  local -a targets",
        "  local _d",
        '  if [[ -d "/compat/linux-jails" ]]; then',
        '    for _d in /compat/linux-jails/*(N/:t); do targets+=("${_d}"); done',
        "  fi",
        '  if [[ -d "/usr/local/bastille/jails" ]]; then',
        '    for _d in /usr/local/bastille/jails/*(N/:t); do targets+=("${_d}"); done',
        "  fi",
        '  if command -v incus > "/dev/null" 2>&1; then',
        "    targets+=(${(f)\"$(incus list -c n --format csv 2> \"/dev/null\" | awk 'NF')\"})",
        "  fi",
        '  if command -v zoneadm > "/dev/null" 2>&1; then',
        "    targets+=(${(f)\"$(zoneadm list -c 2> \"/dev/null\" | awk '$1!=\"global\" && NF {print $1}')\"})",
        "  fi",
        "  typeset -U targets",
        "  (( ${#targets[@]} )) && _describe -t targets 'container' targets",
        "}",
        "",
    ]
    compdef_lines: list[str] = []
    for gname, gdata in spec["groups"].items():
        fn = f"_ushell_comp_{gname}"
        subs = _norm_items(gdata.get("subcommands", []))
        flags = _norm_items(gdata.get("flags", []))
        lines.append(f"{fn}() {{")
        if gname == "restore_point":
            lines.append("  if [[ ${words[2]:-} == (restore|activate) ]] && (( CURRENT == 3 )); then")
            lines.append("    _universal_shell_rp_targets")
            lines.append("    return 0")
            lines.append("  fi")
        fvals = gdata.get("flag_values", {})
        if fvals:
            lines.append('  local _prev="${words[CURRENT-1]:-}"')
            lines.append('  case "${_prev}" in')
            for fk, fv_raw in fvals.items():
                fv_items = _norm_items(fv_raw)
                fv_entries = " ".join(f"'{k}:{_esc_zsh_desc(d)}'" for k, d in fv_items)
                lines.append(f"    {fk})")
                lines.append(f"      local -a _vals=({fv_entries})")
                lines.append("      _describe -t values 'valor' _vals")
                lines.append("      return 0")
                lines.append("      ;;")
            lines.append("  esac")
        lines.append("  local -a _subs _flags")
        if subs:
            entries = " ".join(f"'{k}:{_esc_zsh_desc(d)}'" for k, d in subs)
            lines.append(f"  _subs=({entries})")
        if flags:
            entries = " ".join(f"'{k}:{_esc_zsh_desc(d)}'" for k, d in flags)
            lines.append(f"  _flags=({entries})")
        if gname in ("vm_manager", "container_manager"):
            helper = "_universal_shell_vm_targets" if gname == "vm_manager" else "_universal_shell_ct_targets"
            lines.append('  case "${words[CURRENT-1]:-}" in')
            lines.append("    -n|--name|destroy|rm|delete|bootstrap|start|stop|restart|status|console|ip|ssh|snapshot|snap)")
            lines.append(f"      {helper}")
            lines.append("      (( ${#_flags[@]} )) && _describe -t flags 'opção' _flags")
            lines.append("      return 0")
            lines.append("      ;;")
            lines.append("  esac")
        skip_pat = _value_flag_pattern(gdata)
        lines.append("  local _has_sub=0 _i=2 _w")
        lines.append("  while (( _i < CURRENT )); do")
        lines.append('    _w="${words[_i]:-}"')
        lines.append('    case "${_w}" in')
        if skip_pat:
            lines.append(f"      {skip_pat}) (( _i += 2 )); continue ;;")
        lines.append("      -*) (( _i += 1 )); continue ;;")
        lines.append("      *) _has_sub=1; break ;;")
        lines.append("    esac")
        lines.append("  done")
        lines.append("  if [[ ${PREFIX} == -* ]]; then")
        lines.append("    (( ${#_flags[@]} )) && _describe -t flags 'opção' _flags")
        lines.append("  elif (( ! _has_sub )) && (( ${#_subs[@]} )); then")
        lines.append("    _describe -t subcommands 'subcomando' _subs")
        lines.append("    (( ${#_flags[@]} )) && _describe -t flags 'opção' _flags")
        lines.append("  else")
        lines.append("    (( ${#_flags[@]} )) && _describe -t flags 'opção' _flags")
        lines.append("    _files")
        lines.append("  fi")
        lines.append("}")
        lines.append("")
        cmds = " ".join(gdata["commands"])
        compdef_lines.append(f"compdef {fn} {cmds}")

    lines.append("if (( $+functions[compdef] )); then")
    for cl in compdef_lines:
        lines.append(f"  {cl}")
    lines.append("fi")
    lines.append("")
    return "\n".join(lines)


def gen_bash(spec: Mapping[str, Any]) -> str:
    """Render the Bash completion script from SPEC.

    Args:
        spec: Compiled completion specification dictionary.

    Returns:
        Bash completion script text using LF line endings.
    """
    lines = [
        "# ----------------------------------------------------------------",
        "# Completions: Universal Shell Bash Completions (Generated)",
        "# ----------------------------------------------------------------",
        "",
    ]
    for gname, gdata in spec["groups"].items():
        fn = f"_ushell_bash_{gname}"
        subs = [k for k, _ in _norm_items(gdata.get("subcommands", []))]
        flags = [k for k, _ in _norm_items(gdata.get("flags", []))]
        all_words = " ".join(subs + flags)
        flag_words = " ".join(flags)
        lines.append(f"{fn}() {{")
        lines.append('  local cur="${COMP_WORDS[COMP_CWORD]}"')
        lines.append('  local prev="${COMP_WORDS[COMP_CWORD-1]}"')
        if gname == "restore_point":
            lines.append('  if [[ "${prev}" == "restore" || "${prev}" == "activate" ]] && command -v bectl > "/dev/null" 2>&1; then')
            lines.append('    COMPREPLY=( $(compgen -W "$(bectl list -H 2> "/dev/null" | awk \'{print $1}\')" -- "${cur}") )')
            lines.append("    return 0")
            lines.append("  fi")
        fvals = gdata.get("flag_values", {})
        if fvals:
            lines.append('  case "${prev}" in')
            for fk, fv_raw in fvals.items():
                fv_words = " ".join(k for k, _ in _norm_items(fv_raw))
                lines.append(f"    {fk})")
                lines.append(f'      COMPREPLY=( $(compgen -W "{fv_words}" -- "${{cur}}") )')
                lines.append("      return 0")
                lines.append("      ;;")
            lines.append("  esac")
        if gname == "vm_manager":
            lines.append('  case "${prev}" in')
            lines.append("    -n|--name|destroy|rm|delete|bootstrap|start|stop|restart|status|console|ip|ssh|snapshot|snap)")
            lines.append('      local _vms="" _d')
            lines.append('      for _d in "${VM_ROOT:-/zroot/vm}"/* "${XDG_DATA_HOME:-${HOME}/.local/share}/vm"/*; do')
            lines.append('        [ -d "${_d}" ] && _vms="${_vms} $(basename "${_d}")"')
            lines.append("      done")
            lines.append('      COMPREPLY=( $(compgen -W "${_vms}" -- "${cur}") )')
            lines.append("      return 0")
            lines.append("      ;;")
            lines.append("  esac")
        elif gname == "container_manager":
            lines.append('  case "${prev}" in')
            lines.append("    -n|--name|destroy|rm|delete|bootstrap|start|stop|restart|status|console|ip|ssh)")
            lines.append('      local _cts="" _d')
            lines.append('      for _d in /compat/linux-jails/* /usr/local/bastille/jails/*; do')
            lines.append('        [ -d "${_d}" ] && _cts="${_cts} $(basename "${_d}")"')
            lines.append("      done")
            lines.append('      COMPREPLY=( $(compgen -W "${_cts}" -- "${cur}") )')
            lines.append("      return 0")
            lines.append("      ;;")
            lines.append("  esac")
        skip_pat = _value_flag_pattern(gdata)
        lines.append("  local _has_sub=0 _i=1 _w")
        lines.append("  while (( _i < COMP_CWORD )); do")
        lines.append('    _w="${COMP_WORDS[_i]}"')
        lines.append('    case "${_w}" in')
        if skip_pat:
            lines.append(f"      {skip_pat}) (( _i += 2 )); continue ;;")
        lines.append("      -*) (( _i += 1 )); continue ;;")
        lines.append("      *) _has_sub=1; break ;;")
        lines.append("    esac")
        lines.append("  done")
        lines.append('  if [[ "${cur}" == -* ]]; then')
        lines.append(f'    COMPREPLY=( $(compgen -W "{flag_words}" -- "${{cur}}") )')
        lines.append("  elif [[ ${_has_sub} -eq 0 ]]; then")
        lines.append(f'    COMPREPLY=( $(compgen -W "{all_words}" -- "${{cur}}") )')
        lines.append("  else")
        lines.append(f'    COMPREPLY=( $(compgen -W "{flag_words}" -- "${{cur}}") $(compgen -f -- "${{cur}}") )')
        lines.append("  fi")
        lines.append("}")
        cmds = " ".join(gdata["commands"])
        lines.append(f"complete -o default -F {fn} {cmds}")
        lines.append("")
    return "\n".join(lines)


def gen_fish(spec: Mapping[str, Any]) -> str:
    """Render the Fish completion script from SPEC.

    Args:
        spec: Compiled completion specification dictionary.

    Returns:
        Fish completion script text using LF line endings.
    """
    lines = [
        "# Generated by Shell/.scripts/gen-completions.py from completions-spec.json",
        "# Do not edit manually; run 'make completions'.",
        "",
    ]
    for gname, gdata in spec["groups"].items():
        subs = _norm_items(gdata.get("subcommands", []))
        flags = _norm_items(gdata.get("flags", []))
        fvals = gdata.get("flag_values", {})
        lines.append(f"# Group: {gname}")
        for cmd in gdata["commands"]:
            for k, d in subs:
                desc = d.replace("'", "\\'")
                lines.append(f"complete -c {cmd} -n '__fish_use_subcommand' -a '{k}' -d '{desc}'")
            for k, d in flags:
                desc = d.replace("'", "\\'")
                if k.startswith("--"):
                    if k in fvals:
                        fv_str = " ".join(vk for vk, _ in _norm_items(fvals[k]))
                        lines.append(f"complete -c {cmd} -l '{k[2:]}' -x -a '{fv_str}' -d '{desc}'")
                    else:
                        lines.append(f"complete -c {cmd} -l '{k[2:]}' -d '{desc}'")
                elif k.startswith("-") and len(k) == 2:
                    if k in fvals:
                        fv_str = " ".join(vk for vk, _ in _norm_items(fvals[k]))
                        lines.append(f"complete -c {cmd} -s '{k[1:]}' -x -a '{fv_str}' -d '{desc}'")
                    else:
                        lines.append(f"complete -c {cmd} -s '{k[1:]}' -d '{desc}'")
        lines.append("")
    return "\n".join(lines)


def gen_pwsh(spec: Mapping[str, Any]) -> str:
    """Render the PowerShell argument completer script from SPEC.

    Args:
        spec: Compiled completion specification dictionary.

    Returns:
        PowerShell script text (written to disk with CRLF line endings).
    """
    lines = [
        "# ----------------------------------------------------------------",
        "# Completions: Universal Shell PowerShell Completions (Generated)",
        "# ----------------------------------------------------------------",
        "",
        "$script:_UShellCompletionMap = @{",
    ]
    for gname, gdata in spec["groups"].items():
        subs = _norm_items(gdata.get("subcommands", []))
        flags = _norm_items(gdata.get("flags", []))
        entries = []
        for k, d in subs + flags:
            d_esc = d.replace("'", "''")
            entries.append(f"@{{ Text = '{k}'; Tip = '{d_esc}' }}")
        joined = ", ".join(entries)
        lines.append(f"    '{gname}' = @({joined})")
    lines.append("}")
    lines.append("")
    lines.append("$script:_UShellFlagValueMap = @{")
    for gname, gdata in spec["groups"].items():
        fvals = gdata.get("flag_values", {})
        if not fvals:
            continue
        fv_parts = []
        for fk, fv_raw in fvals.items():
            entries = ", ".join(
                f"@{{ Text = '{k}'; Tip = '{d.replace(chr(39), chr(39) * 2)}' }}"
                for k, d in _norm_items(fv_raw)
            )
            fv_parts.append(f"'{fk}' = @({entries})")
        lines.append(f"    '{gname}' = @{{ {'; '.join(fv_parts)} }}")
    lines.append("}")
    lines.append("")
    lines.append("$script:_UShellCommandGroup = @{")
    seen_ps_ci: set[str] = set()
    for gname, gdata in spec["groups"].items():
        for cmd in gdata["commands"]:
            if cmd.lower() in seen_ps_ci:
                continue
            seen_ps_ci.add(cmd.lower())
            lines.append(f"    '{cmd}' = '{gname}'")
    lines.append("}")
    lines.append("")
    lines.append("$script:_UShellCompleterBlock = {")
    lines.append("    param($wordToComplete, $commandAst, $cursorPosition)")
    lines.append("    $cmdName = $commandAst.GetCommandName()")
    lines.append("    $grp = $script:_UShellCommandGroup[$cmdName]")
    lines.append("    if (-not $grp) { return }")
    lines.append("    $elems = $commandAst.CommandElements")
    lines.append("    $prev = if ($elems.Count -ge 2) { $elems[$elems.Count - $(if ($wordToComplete) { 2 } else { 1 })].Extent.Text } else { '' }")
    lines.append("    $src = if ($script:_UShellFlagValueMap.ContainsKey($grp) -and $script:_UShellFlagValueMap[$grp].ContainsKey($prev)) { $script:_UShellFlagValueMap[$grp][$prev] } else { $script:_UShellCompletionMap[$grp] }")
    lines.append("    foreach ($item in $src) {")
    lines.append("        if ($item.Text -like \"$wordToComplete*\") {")
    lines.append("            $tip = if ($item.Tip) { $item.Tip } else { $item.Text }")
    lines.append("            [System.Management.Automation.CompletionResult]::new($item.Text, $item.Text, 'ParameterValue', $tip)")
    lines.append("        }")
    lines.append("    }")
    lines.append("}")
    lines.append("Register-ArgumentCompleter -Native -CommandName @($script:_UShellCommandGroup.Keys) -ScriptBlock $script:_UShellCompleterBlock")
    lines.append("Register-ArgumentCompleter -CommandName @($script:_UShellCommandGroup.Keys) -ScriptBlock {")
    lines.append("    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)")
    lines.append("    & $script:_UShellCompleterBlock $wordToComplete $commandAst 0")
    lines.append("}")
    lines.append("")
    return "\n".join(lines)


def gen_nushell(spec: Mapping[str, Any]) -> str:
    """Render the Nushell completion module from SPEC.

    Args:
        spec: Compiled completion specification dictionary.

    Returns:
        Nushell module text using LF line endings.
    """
    lines = [
        "# Generated by Shell/.scripts/gen-completions.py from completions-spec.json",
        "# Do not edit manually; run 'make completions'.",
        "",
        "export def ushell-completions-map [] {",
        "    {",
    ]
    for gdata in spec["groups"].values():
        subs = _norm_items(gdata.get("subcommands", []))
        flags = _norm_items(gdata.get("flags", []))
        items = ", ".join(f'"{k}"' for k, _ in subs + flags)
        for cmd in gdata["commands"]:
            lines.append(f'        "{cmd}": [{items}]')
    lines.append("    }")
    lines.append("}")
    lines.append("")
    lines.append("export def ushell-flag-values-map [] {")
    lines.append("    {")
    for gdata in spec["groups"].values():
        fvals = gdata.get("flag_values", {})
        if not fvals:
            continue
        fv_entries = ", ".join(
            f'"{fk}": [' + ", ".join(f'"{k}"' for k, _ in _norm_items(fv_raw)) + "]"
            for fk, fv_raw in fvals.items()
        )
        for cmd in gdata["commands"]:
            lines.append(f'        "{cmd}": {{{fv_entries}}}')
    lines.append("    }")
    lines.append("}")
    lines.append("")
    lines.append("export def ushell-complete [spans: list<string>] {")
    lines.append("    let cmd = ($spans | get 0)")
    lines.append("    let cur = ($spans | last)")
    lines.append("    let fval_map = (ushell-flag-values-map)")
    lines.append("    if (($spans | length) >= 2) and ($cmd in $fval_map) {")
    lines.append("        let prev = ($spans | get (($spans | length) - 2))")
    lines.append("        let cmd_fvals = ($fval_map | get $cmd)")
    lines.append("        if ($prev in $cmd_fvals) {")
    lines.append("            return ($cmd_fvals | get $prev | where { |it| $it | str starts-with $cur })")
    lines.append("        }")
    lines.append("    }")
    lines.append("    let map = (ushell-completions-map)")
    lines.append("    if ($cmd in $map) {")
    lines.append("        $map | get $cmd | where { |it| $it | str starts-with $cur }")
    lines.append("    } else {")
    lines.append("        []")
    lines.append("    }")
    lines.append("}")
    lines.append("")
    return "\n".join(lines)


def gen_clink_lua(spec: Mapping[str, Any]) -> str:
    """Render the Clink/CMD Lua argmatcher script from SPEC.

    Args:
        spec: Compiled completion specification dictionary.

    Returns:
        Lua completion script text using LF line endings.
    """
    lines = [
        "-- ----------------------------------------------------------------",
        "-- Completions: Universal Shell Clink/CMD Completions (Generated)",
        "-- ----------------------------------------------------------------",
        "if not clink or not clink.argmatcher then return end",
        "",
    ]
    for gname, gdata in spec["groups"].items():
        subs = [k for k, _ in _norm_items(gdata.get("subcommands", []))]
        flags = [k for k, _ in _norm_items(gdata.get("flags", []))]
        cmd_args = ", ".join(f'"{_esc_lua(c)}"' for c in gdata["commands"])
        lines.append(f"local p_{gname} = clink.argmatcher({cmd_args})")
        if subs:
            sub_args = ", ".join(f'"{_esc_lua(s)}"' for s in subs)
            lines.append(f"p_{gname}:addarg({sub_args})")
        if flags:
            fvals = gdata.get("flag_values", {})
            flag_tokens = []
            for flag in flags:
                if flag in fvals:
                    va = ", ".join(f'"{_esc_lua(k)}"' for k, _ in _norm_items(fvals[flag]))
                    flag_tokens.append(f'"{_esc_lua(flag)}" .. clink.argmatcher():addarg({va})')
                else:
                    flag_tokens.append(f'"{_esc_lua(flag)}"')
            flag_args = ", ".join(flag_tokens)
            lines.append(f"p_{gname}:addflags({flag_args})")
        lines.append("")
    return "\n".join(lines)


def gen_emacs_aweshell(spec: Mapping[str, Any]) -> str:
    """Render the Emacs Eshell/Aweshell `pcomplete` file from SPEC.

    Args:
        spec: Compiled completion specification dictionary.

    Returns:
        Emacs Lisp source text using LF line endings.
    """
    lines = [
        ";;; aweshell-completions.el --- Universal Shell pcomplete definitions -*- lexical-binding: t; -*-",
        ";; Generated by Shell/.scripts/gen-completions.py from completions-spec.json",
        ";; Do not edit manually; run 'make completions' in Shell.",
        "",
        "(require 'pcomplete)",
        "",
        "(defconst aweshell-universal-completions-alist",
        "  '(",
    ]
    for gdata in spec["groups"].values():
        subs = [k for k, _ in _norm_items(gdata.get("subcommands", []))]
        flags = [k for k, _ in _norm_items(gdata.get("flags", []))]
        tokens = " ".join(f'"{_esc_elisp(t)}"' for t in subs + flags)
        for cmd in gdata["commands"]:
            lines.append(f'    ("{_esc_elisp(cmd)}" . ({tokens}))')
    lines.append("    )")
    lines.append('  "Alist mapping Universal Shell commands to their subcommands and flags.")')
    lines.append("")
    lines.append("(defconst aweshell-universal-flag-values-alist")
    lines.append("  '(")
    for gdata in spec["groups"].values():
        fvals = gdata.get("flag_values", {})
        if not fvals:
            continue
        fv_s = " ".join(
            f'("{_esc_elisp(fk)}" . (' + " ".join(f'"{_esc_elisp(k)}"' for k, _ in _norm_items(fv_raw)) + "))"
            for fk, fv_raw in fvals.items()
        )
        for cmd in gdata["commands"]:
            lines.append(f'    ("{_esc_elisp(cmd)}" . ({fv_s}))')
    lines.append("    )")
    lines.append('  "Alist mapping Universal Shell commands and flags to their allowed values.")')
    lines.append("")
    lines.append("(defun aweshell--pcomplete-for (cmd)")
    lines.append('  "Complete arguments for Universal Shell CMD inside Eshell/Aweshell."')
    lines.append("  (let ((opts (cdr (assoc cmd aweshell-universal-completions-alist)))")
    lines.append("        (fvals (cdr (assoc cmd aweshell-universal-flag-values-alist))))")
    lines.append("    (while t")
    lines.append("      (let* ((prev (ignore-errors (pcomplete-arg 'last -1)))")
    lines.append("             (vals (and prev fvals (cdr (assoc prev fvals)))))")
    lines.append("        (if vals")
    lines.append("            (pcomplete-here* vals)")
    lines.append("          (pcomplete-here* (append opts (pcomplete-entries))))))))")
    lines.append("")
    lines.append("(dolist (entry aweshell-universal-completions-alist)")
    lines.append("  (let* ((cmd (car entry))")
    lines.append('         (fn (intern (concat "pcomplete/" cmd))))')
    lines.append("    (unless (fboundp fn)")
    lines.append("      (fset fn (let ((c cmd)) (lambda () (aweshell--pcomplete-for c)))))))")
    lines.append("")
    lines.append("(provide 'aweshell-completions)")
    lines.append(";;; aweshell-completions.el ends here")
    lines.append("")
    return "\n".join(lines)


def _resolve_info_entries(spec: Mapping[str, Any]) -> dict[str, tuple[str, str, str, str]]:
    """Resolve `(title, category, summary, aliases)` tuples per command.

    Args:
        spec: Compiled completion specification dictionary.

    Returns:
        Mapping from command name to identity card metadata tuple.
    """
    meta = spec.get("info_meta", {})
    g_meta = meta.get("groups", {})
    c_meta = meta.get("commands", {})
    entries: dict[str, tuple[str, str, str, str]] = {}
    for gname, gdata in spec["groups"].items():
        ginfo = g_meta.get(gname, {"title": gname, "category": "Shell", "summary": ""})
        cmds = gdata.get("commands", [])
        aliases_str = ", ".join(cmds)
        for cmd in cmds:
            info = c_meta.get(cmd, ginfo)
            entries[cmd] = (
                info.get("title", ginfo.get("title", cmd)),
                info.get("category", ginfo.get("category", "Shell")),
                info.get("summary", ginfo.get("summary", "")),
                aliases_str,
            )
    return entries


def gen_cmd_info_posix(spec: Mapping[str, Any]) -> str:
    """Render `core/cmd-info.sh` (`_shell_cmd_info`) from SPEC.

    Args:
        spec: Compiled completion specification dictionary.

    Returns:
        Shell script text using LF line endings.
    """
    entries = _resolve_info_entries(spec)
    lines = [
        "# ----------------------------------------------------------------",
        "# Core: Standardized Command Identity Card (--info / -i)",
        "# ----------------------------------------------------------------",
        "",
        "### ================================",
        "### CARTAO DE IDENTIDADE",
        "### ================================",
        "_shell_cmd_info() {",
        '\tlocal _cmd="${1:-}" _title="" _cat="" _sum="" _als=""',
        '\tcase "${_cmd}" in',
    ]
    for cmd, (title, cat, summary, aliases_str) in entries.items():
        t_e = _esc_single(title)
        c_e = _esc_single(cat)
        s_e = _esc_single(summary)
        a_e = _esc_single(aliases_str)
        lines.append(f"\t\t'{_esc_single(cmd)}') _title='{t_e}'; _cat='{c_e}'; _sum='{s_e}'; _als='{a_e}' ;;")
    lines.extend(
        [
            "\t\t*) _title=\"${_cmd}\"; _cat='Universal Shell'; _sum='Comando do ecossistema Universal Shell'; _als=\"${_cmd}\" ;;",
            "\tesac",
            '\tlocal _icon="" _c_title="" _c_rst=""',
            '\tif command -v _ui_has_color > "/dev/null" 2>&1 && _ui_has_color 1; then',
            '\t\t_c_title="${_UI_BOLD_CYAN:-}"',
            '\t\t_c_rst="${_UI_RESET:-}"',
            '\tfi',
            '\tif command -v _ui_has_icons > "/dev/null" 2>&1 && _ui_has_icons 1; then',
            '\t\tcase "${_cmd}" in',
            '\t\t\tlx|lxc|linux|linux-container) _icon="$(_ui_os_icon --raw linux)" ;;',
            '\t\t\tfb|fbc|freebsd|freebsd-container) _icon="$(_ui_os_icon --raw freebsd)" ;;',
            '\t\t\tob|openbsd) _icon="$(_ui_os_icon --raw openbsd)" ;;',
            '\t\t\tnb|netbsd) _icon="$(_ui_os_icon --raw netbsd)" ;;',
            '\t\t\tix|ixc|illumos|illumos-container) _icon="$(_ui_os_icon --raw illumos)" ;;',
            '\t\t\twn|windows) _icon="$(_ui_os_icon --raw windows)" ;;',
            '\t\t\tmx|macos-vm) _icon="$(_ui_os_icon --raw macos)" ;;',
            '\t\t\tad|android) _icon="$(_ui_os_icon --raw android)" ;;',
            '\t\t\t*)',
            '\t\t\t\tcase "${_cat}" in',
            '\t\t\t\t\t*Arquivo*|*Archive*) _icon=" " ;;',
            '\t\t\t\t\t*Rede*|*Network*|*Firewall*) _icon=" " ;;',
            '\t\t\t\t\t*Hypervisor*|*Container*|*Virtual*) _icon=" " ;;',
            '\t\t\t\t\t*Sistema*|*System*|*Update*) _icon=" " ;;',
            '\t\t\t\t\t*) _icon=" " ;;',
            '\t\t\t\tesac',
            '\t\t\t\t;;',
            '\t\tesac',
            '\tfi',
            '\tprintf "%s%s%s (%s)%s\\n" "${_c_title}" "${_icon}" "${_title}" "${_cmd}" "${_c_rst}"',
            '\tprintf "  Categoria : %s\\n" "${_cat}"',
            '\tprintf "  Aliases   : %s\\n" "${_als}"',
            '\t[ -n "${_sum}" ] && printf "  Resumo    : %s\\n" "${_sum}"',
            '\tcase "${_cmd}" in',
            '\t\tlx|lxc|fb|fbc|ob|nb|ix|ixc|wn|linux|linux-container|freebsd|freebsd-container|openbsd|netbsd|illumos|illumos-container|windows-vm)',
            '\t\t\tif command -v _hyp_py > "/dev/null" 2>&1; then',
            '\t\t\t\tlocal _isa_out=""',
            '\t\t\t\tif ! _isa_out="$(_hyp_py isa check -- "${_cmd}" 2> "/dev/null")"; then',
            '\t\t\t\t\tlocal _c_red=""',
            '\t\t\t\t\tcommand -v _ui_has_color > "/dev/null" 2>&1 && _ui_has_color 1 && _c_red="${_UI_RED:-}"',
            '\t\t\t\t\tprintf "  %sCompat    : %s%s\\n" "${_c_red}" "${_isa_out}" "${_c_rst}"',
            '\t\t\t\tfi',
            '\t\t\tfi',
            '\t\t\t;;',
            '\tesac',
            "\treturn 0",
            "}",
            "",
        ]
    )
    return "\n".join(lines)


def gen_cmd_info_pwsh(spec: Mapping[str, Any]) -> str:
    """Render `cmd-info.ps1` (`Show-ShellCmdInfo`) with case-insensitive dedup.

    Args:
        spec: Compiled completion specification dictionary.

    Returns:
        PowerShell script text (written to disk with CRLF line endings).
    """
    entries = _resolve_info_entries(spec)
    lines = [
        "# ----------------------------------------------------------------",
        "# Library: Standardized Command Identity Card (--info / -i)",
        "# ----------------------------------------------------------------",
        "",
        "function Show-ShellCmdInfo {",
        '\tparam([string]$Cmd = "")',
        "\tswitch ($Cmd) {",
    ]
    seen_ps_ci: set[str] = set()
    for cmd, (title, cat, summary, aliases_str) in entries.items():
        if cmd.lower() in seen_ps_ci:
            continue
        seen_ps_ci.add(cmd.lower())
        t_e = title.replace("'", "''")
        c_e = cat.replace("'", "''")
        s_e = summary.replace("'", "''")
        a_e = aliases_str.replace("'", "''")
        c_k = cmd.replace("'", "''")
        lines.append(f"\t\t'{c_k}' {{ $title = '{t_e}'; $cat = '{c_e}'; $sum = '{s_e}'; $als = '{a_e}' }}")
    lines.extend(
        [
            "\t\tdefault { $title = $Cmd; $cat = 'Universal Shell'; $sum = 'Comando do ecossistema Universal Shell'; $als = $Cmd }",
            "\t}",
            '\tWrite-Output "$title ($Cmd)"',
            '\tWrite-Output "  Categoria : $cat"',
            '\tWrite-Output "  Aliases   : $als"',
            '\tif ($sum) { Write-Output "  Resumo    : $sum" }',
            "}",
            "",
        ]
    )
    return "\n".join(lines)


def _spec_is_synced(spec_path: Path, compiled: Mapping[str, Any]) -> bool:
    """Return True when SPEC_PATH contains JSON semantically equal to COMPILED."""
    if not spec_path.is_file():
        return False
    try:
        existing = json.loads(spec_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return False
    return existing == compiled


def build_all_specs(shell_root: Path = SHELL_ROOT) -> tuple[dict[str, Any], dict[str, dict[str, Any]], dict[str, Any]]:
    """Compile canonical IR, per-shell filtered specs, and parity matrix.

    Args:
        shell_root: Root directory of the `Shell` repository.

    Returns:
        Tuple of `(canonical_spec, shell_specs, parity_matrix)`.
    """
    canonical = build_spec(shell_root)
    shell_specs, _ = build_shell_specs(shell_root, canonical)
    parity = build_parity_matrix(canonical, shell_specs)
    return canonical, shell_specs, parity


def main(argv: Sequence[str] | None = None) -> int:
    """Generate or verify canonical/per-shell JSON specs and shell targets.

    Args:
        argv: Optional argument list excluding the program name.

    Returns:
        `0` on success, `1` when `--check` detects stale outputs.
    """
    _configure_stdio()
    ap = argparse.ArgumentParser(description="Generate or verify Universal Shell completions.")
    ap.add_argument("--check", action="store_true", help="Verify generated files are up to date")
    args = ap.parse_args(argv)

    spec, shell_specs, parity_matrix = build_all_specs(SHELL_ROOT)
    json_targets: dict[Path, Mapping[str, Any]] = {SPEC_PATH: spec}
    for shell_name in SHELL_TARGETS:
        json_targets[SPECS_DIR / f"{shell_name}.json"] = shell_specs[shell_name]
    json_targets[SPECS_DIR / "parity-matrix.json"] = parity_matrix

    emacs_content = gen_emacs_aweshell(spec)
    targets = {
        SHELL_ROOT / "completions" / "zsh" / "_universal-shell": gen_zsh(shell_specs["posix"]),
        SHELL_ROOT / "completions" / "bash" / "universal-shell.bash": gen_bash(shell_specs["posix"]),
        SHELL_ROOT / "completions" / "fish" / "universal-shell.fish": gen_fish(shell_specs["fish"]),
        SHELL_ROOT / "completions" / "pwsh" / "universal-shell.ps1": gen_pwsh(shell_specs["pwsh"]),
        SHELL_ROOT / "completions" / "nu" / "universal-shell.nu": gen_nushell(shell_specs["nu"]),
        SHELL_ROOT / "completions" / "cmd" / "universal-shell.lua": gen_clink_lua(shell_specs["cmd"]),
        SHELL_ROOT / "completions" / "emacs" / "aweshell-completions.el": emacs_content,
        SHELL_ROOT / "core" / "cmd-info.sh": gen_cmd_info_posix(shell_specs["posix"]),
        SHELL_ROOT / "target" / "windows" / "powershell" / "lib" / "cmd-info.ps1": gen_cmd_info_pwsh(shell_specs["pwsh"]),
    }
    if EMACS_AWESHELL_DIR.is_dir():
        targets[EMACS_AWESHELL_DIR / "aweshell-completions.el"] = emacs_content

    stale: list[str] = []
    if args.check:
        for path, expected_obj in json_targets.items():
            if not _spec_is_synced(path, expected_obj):
                stale.append(str(path))
        for path, content in targets.items():
            if not path.is_file() or path.read_text(encoding="utf-8").replace("\r\n", "\n") != content.replace("\r\n", "\n"):
                stale.append(str(path))
        if stale:
            print("❌ Outdated completion files (run 'python3 -B .scripts/gen-completions.py'):", file=sys.stderr)
            for item in stale:
                print(f"  - {item}", file=sys.stderr)
            return 1
        print(f"✅ All {len(json_targets)} spec JSONs and {len(targets)} completion files are synchronized.")
        return 0

    for path, obj in json_targets.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(obj, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    prettier_bin = shutil.which("prettier")
    spec_json_paths = [str(path) for path in json_targets if path != SPEC_PATH]
    if prettier_bin and spec_json_paths:
        subprocess.run([prettier_bin, "--write", "--log-level", "error", *spec_json_paths], check=False)
    for path, content in targets.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        newline = "\r\n" if path.suffix == ".ps1" else "\n"
        path.write_text(content, encoding="utf-8", newline=newline)

    print(f"✅ Generated {len(json_targets)} spec JSONs and {len(targets)} completion files.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
