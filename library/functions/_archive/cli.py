# ----------------------------------------------------------------
# Module: CLI Dispatcher for Archive & Extract Wrappers
# ----------------------------------------------------------------
"""Unified CLI entrypoint bridging thin POSIX sh and PowerShell wrappers."""

from __future__ import annotations

__lazy_modules__ = [
    "tempfile",
    "_archive.collect",
    "_archive.extract",
    "_archive.filters",
    "_archive.formats",
    "_archive.pack",
]

import os
import sys
import tempfile
from collections.abc import Sequence
from pathlib import Path

from . import MIN_PYTHON, collect, extract, filters, formats, pack, ui

MAKE_HELP = """\
Uso: make-archive [opções] [diretório...]
     mkar [opções] [diretório...]
     mkzip | mktar | mktgz | mktxz | mktbz2 | mktzst [opções] [diretório...]
     mktlz4 | mktbr | mktlz | mktlzma | mktlzo | mktZ | mktz [opções] [diretório...]

Empacota o estado atual de um ou mais diretórios ignorando metadados .git e lixo de build.
Respeita .gitignore tanto na raiz quanto em repositórios Git aninhados.

Opções:
  -f, --format <fmt>     Formato: zip, tar, tgz, txz, tbz2, tzst, tlz4,
                         tbr, tlz, tlzma, tlzo, tZ (padrão interativo: menu;
                         não-interativo: zip)
  -o, --output <caminho> Arquivo ou diretório de saída (padrão: ./<dir><ext>)
  -p, --profile <modo>   Perfil de filtragem: default, lean (sem mídia/binários
                         pesados/logs/arquivos compactados) ou code (apenas
                         texto e código-fonte por inspeção real de conteúdo)
  -P, --include-private  Inclui repositórios privados gitignored (com .git)
  --ip                   Atalho para --include-private
  -S, --max-size <tam>   Ignora arquivos maiores que <tam> (ex.: 500K, 2M)
  -B, --max-total <tam>  Orçamento máximo de entrada (ex.: 25M, 50M); sem --fit
                         aborta com diagnóstico Pareto/percentual dos culpados
  --fit                  Com -B, prioriza código/docs e corta excedentes até caber
  -x, --exclude <glob>   Exclusão extra pontual (pode repetir)
  -I, --include <glob>   Inclusão extra pontual mesmo se ignorado (pode repetir)
  --only <subcaminho>    Restringe a seleção a um subcaminho relativo (pode repetir)
  -a, --all              Ignora filtros e inclui tudo exceto .git e auto-inclusão
  -n, --dry-run          Lista arquivos selecionados sem gerar pacote
  -q, --quiet            Reduz saída informativa no sucesso
  -i, --info             Exibe cartão de identidade do comando
  -h, --help             Exibe esta ajuda
"""

EXTRACT_HELP = """\
Uso: extract-archive [opções] <arquivo> [arquivo...]
     extract [opções] <arquivo> [arquivo...]
     x [opções] <arquivo> [arquivo...]

Descompacta arquivos .zip, .tar, .tar.gz/.tgz, .tar.xz/.txz, .tar.bz2/.tbz2,
.tar.zst/.tzst, .tar.lz4/.tlz4, .tar.br/.tbr, .tar.lz/.tlz, .tar.lzma,
.tar.lzo/.tlzo, .tar.Z, streams (.gz, .bz2, .xz, .zst, .lz4, .br, .lz,
.lzma, .lzo, .Z), .7z, .rar e .deb/.ar com cascata automática de fallbacks.

Opções:
  -C, --directory <dir>  Diretório de destino (padrão: diretório atual)
  -q, --quiet            Reduz saída informativa no sucesso
  -i, --info             Exibe cartão de identidade do comando
  -h, --help             Exibe esta ajuda
"""


def _strip_sep(args: Sequence[str]) -> list[str]:
    """Remove a single leading `"--"` delimiter from ARGS when present.

    Args:
        args: Raw argument tokens following the subcommand.

    Returns:
        Argument list without the leading `"--"`.
    """
    items = list(args)
    if items and items[0] == "--":
        return items[1:]
    return items


def _resolve_output_path(
    output_arg: str,
    invoked_pwd: str,
    default_name: str,
    extension: str,
) -> tuple[str, str]:
    """Compute resolved output archive path and basename.

    Args:
        output_arg: User-supplied `-o` value, or empty string.
        invoked_pwd: Resolved working directory at invocation time.
        default_name: Default archive stem derived from target directory.
        extension: Canonical archive extension including leading dot.

    Returns:
        Tuple `(output_abs, output_name)`.
    """
    if not output_arg:
        raw_out = os.path.join(invoked_pwd, f"{default_name}{extension}")
    elif os.path.isdir(output_arg) or output_arg.endswith(("/", "\\")):
        raw_out = os.path.join(output_arg.rstrip("/\\"), f"{default_name}{extension}")
    elif formats.infer_format_from_path(output_arg) is not None:
        raw_out = output_arg
    else:
        raw_out = f"{output_arg}{extension}"

    if not os.path.isabs(raw_out):
        raw_out = os.path.abspath(os.path.join(invoked_pwd, raw_out))
    out_dir = os.path.dirname(raw_out) or invoked_pwd
    out_name = os.path.basename(raw_out)
    real_dir = os.path.realpath(out_dir) if os.path.isdir(out_dir) else os.path.abspath(out_dir)
    return (os.path.join(real_dir, out_name), out_name)


def run_make(args: Sequence[str]) -> int:
    """Execute the `make-archive` command with raw CLI ARGS.

    Args:
        args: Command-line tokens passed to `make-archive`.

    Returns:
        Exit status (`0` success, `1` error, `2` invalid size, `3` budget exceeded).
    """
    fmt = ""
    output_arg = ""
    profile = os.environ.get("MKAR_PROFILE", "default") or "default"
    include_private = False
    max_size = ""
    max_total = ""
    fit_budget = False
    include_all = False
    dry_run = False
    quiet = False
    end_of_opts = False
    excludes: list[str] = []
    includes: list[str] = []
    only_paths: list[str] = []
    raw_targets: list[str] = []

    idx = 0
    total = len(args)
    while idx < total:
        tok = args[idx]
        if end_of_opts:
            raw_targets.append(tok)
            idx += 1
            continue
        if tok in ("-h", "--help"):
            sys.stdout.write(MAKE_HELP)
            return 0
        if tok in ("-f", "--format"):
            if idx + 1 >= total:
                ui.err(f"A opção '{tok}' requer um argumento de formato.")
                return 1
            norm = formats.normalize_format(args[idx + 1])
            if norm is None:
                ui.err(f"Formato não suportado: '{args[idx + 1]}'")
                return 1
            fmt = norm
            idx += 2
        elif tok.startswith("--format="):
            val = tok[9:]
            norm = formats.normalize_format(val)
            if norm is None:
                ui.err(f"Formato não suportado: '{val}'")
                return 1
            fmt = norm
            idx += 1
        elif tok in ("-o", "--output"):
            if idx + 1 >= total:
                ui.err(f"A opção '{tok}' requer um caminho de saída.")
                return 1
            output_arg = args[idx + 1]
            idx += 2
        elif tok.startswith("--output="):
            output_arg = tok[9:]
            idx += 1
        elif tok in ("-x", "--exclude"):
            if idx + 1 >= total:
                ui.err(f"A opção '{tok}' requer um padrão.")
                return 1
            excludes.append(args[idx + 1])
            idx += 2
        elif tok.startswith("--exclude="):
            excludes.append(tok[10:])
            idx += 1
        elif tok in ("-I", "--include"):
            if idx + 1 >= total:
                ui.err(f"A opção '{tok}' requer um padrão.")
                return 1
            includes.append(args[idx + 1])
            idx += 2
        elif tok.startswith("--include="):
            includes.append(tok[10:])
            idx += 1
        elif tok == "--only":
            if idx + 1 >= total:
                ui.err(f"A opção '{tok}' requer um subcaminho.")
                return 1
            only_paths.append(args[idx + 1])
            idx += 2
        elif tok.startswith("--only="):
            only_paths.append(tok[7:])
            idx += 1
        elif tok in ("-p", "--profile"):
            if idx + 1 >= total:
                ui.err(f"A opção '{tok}' requer um perfil (default, lean ou code).")
                return 1
            profile = args[idx + 1]
            idx += 2
        elif tok.startswith("--profile="):
            profile = tok[10:]
            idx += 1
        elif tok in ("-P", "--include-private", "--ip"):
            include_private = True
            idx += 1
        elif tok in ("-S", "--max-size"):
            if idx + 1 >= total:
                ui.err(f"A opção '{tok}' requer um tamanho (ex.: 2M, 500K).")
                return 1
            max_size = args[idx + 1]
            idx += 2
        elif tok.startswith("--max-size="):
            max_size = tok[11:]
            idx += 1
        elif tok in ("-B", "--max-total"):
            if idx + 1 >= total:
                ui.err(f"A opção '{tok}' requer um orçamento (ex.: 25M, 50M).")
                return 1
            max_total = args[idx + 1]
            idx += 2
        elif tok.startswith("--max-total="):
            max_total = tok[12:]
            idx += 1
        elif tok == "--fit":
            fit_budget = True
            idx += 1
        elif tok in ("-a", "--all"):
            include_all = True
            idx += 1
        elif tok in ("-n", "--dry-run"):
            dry_run = True
            idx += 1
        elif tok in ("-q", "--quiet"):
            quiet = True
            idx += 1
        elif tok == "--":
            end_of_opts = True
            idx += 1
        elif tok.startswith("-"):
            ui.err(f"Opção desconhecida: '{tok}' (use -h para ajuda)")
            return 1
        else:
            raw_targets.append(tok)
            idx += 1

    if profile not in filters.VALID_PROFILES:
        ui.err(f"Perfil inválido: '{profile}' (use: default, lean ou code)")
        return 1

    if not raw_targets:
        raw_targets = ["."]
    first_target = raw_targets[0]
    invoked_pwd = os.path.realpath(os.getcwd())

    try:
        (
            target_abs_list,
            target_parent,
            target_base,
            filter_root,
            filter_base,
            default_name,
        ) = collect.resolve_targets(raw_targets)
    except ValueError as exc:
        ui.err(str(exc))
        return 1

    if not fmt and output_arg:
        fmt = formats.infer_format_from_path(output_arg) or ""
    if not fmt:
        chosen = formats.prompt_format()
        if chosen is None:
            return 1
        fmt = chosen

    extension = formats.format_extension(fmt)
    if extension is None:
        ui.err(f"Formato não suportado: '{fmt}'")
        return 1

    output_abs, output_name = _resolve_output_path(
        output_arg, invoked_pwd, default_name, extension
    )

    single_base = target_base if len(target_abs_list) == 1 else ""
    entries: list[str] = []
    for target_abs in target_abs_list:
        t_prefix = collect.relative_prefix_for_target(target_abs, target_parent, single_base)
        self_rel = collect.compute_self_relative(target_abs, output_abs)
        entries.extend(
            collect.collect_target(
                target_abs,
                t_prefix,
                self_rel,
                include_all,
                include_private,
                excludes,
                includes,
            )
        )

    if len(target_abs_list) > 1 and entries:
        entries = list(dict.fromkeys(entries))

    if only_paths and entries:
        entries = collect.apply_only_filter(entries, only_paths, filter_base)

    try:
        entries = filters.filter_and_budget(
            filter_root,
            filter_base,
            entries,
            profile,
            max_size,
            max_total,
            fit_budget,
            quiet,
        )
    except filters.InvalidSizeError as exc:
        sys.stderr.write(f"{exc}\n")
        return 2
    except filters.BudgetExceededError:
        return 3

    if not entries:
        ui.warn(f"Nenhum arquivo elegível encontrado em '{first_target}'.")
        return 1

    if dry_run:
        if not quiet:
            ui.step(f"Simulação ({fmt}): {len(entries)} arquivo(s) -> {output_abs}")
        for entry in entries:
            sys.stdout.write(f"{entry}\n")
        return 0

    if not quiet:
        ui.step(
            f"Empacotando {len(entries)} arquivo(s) de '{target_base}' "
            f"em '{output_name}' ({fmt})..."
        )

    with tempfile.TemporaryDirectory(prefix="mkar_") as work_dir:
        tmp_archive = os.path.join(work_dir, f"archive{extension}")
        if not pack.pack_archive(fmt, target_parent, entries, work_dir, tmp_archive):
            ui.err(
                f"Falha ao gerar arquivo '{output_name}' "
                f"(verifique se possui: {formats.missing_hint(fmt)})."
            )
            return 1
        try:
            pack.move_atomic(tmp_archive, output_abs)
        except OSError:
            ui.err(f"Falha ao gravar arquivo de destino: '{output_abs}'")
            return 1

    if not quiet:
        ui.ok(f"Arquivo criado com sucesso: {output_abs}")
    return 0


def run_extract(args: Sequence[str]) -> int:
    """Execute the `extract-archive` command with raw CLI ARGS.

    Args:
        args: Command-line tokens passed to `extract-archive`.

    Returns:
        `0` when all archives extract cleanly, otherwise `1`.
    """
    dest = "."
    quiet = False
    end_of_opts = False
    files: list[str] = []

    idx = 0
    total = len(args)
    while idx < total:
        tok = args[idx]
        if end_of_opts:
            files.append(tok)
            idx += 1
            continue
        if tok in ("-h", "--help"):
            sys.stdout.write(EXTRACT_HELP)
            return 0
        if tok in ("-C", "--directory"):
            if idx + 1 >= total:
                ui.err(f"A opção '{tok}' requer um diretório de destino.")
                return 1
            dest = args[idx + 1]
            idx += 2
        elif tok.startswith("--directory="):
            dest = tok[12:]
            idx += 1
        elif tok in ("-q", "--quiet"):
            quiet = True
            idx += 1
        elif tok == "--":
            end_of_opts = True
            idx += 1
        elif tok.startswith("-"):
            ui.err(f"Opção desconhecida: '{tok}' (use -h para ajuda)")
            return 1
        else:
            files.append(tok)
            idx += 1

    if not files:
        ui.err("Uso: extract [-C <dir>] <arquivo> [arquivo...]")
        return 1

    dest_path = Path(dest)
    try:
        dest_path.mkdir(parents=True, exist_ok=True)
    except OSError:
        ui.err(f"Falha ao criar diretório de destino: '{dest}'")
        return 1

    all_ok = True
    for item in files:
        if not extract.extract_single(item, dest_path, quiet):
            all_ok = False
    return 0 if all_ok else 1


def main(argv: Sequence[str] | None = None) -> int:
    """Dispatch `_archive.cli` subcommands (`make`, `extract`, `format-ext`).

    Args:
        argv: Optional argument list excluding the program name.

    Returns:
        Process exit status code.
    """
    ui.configure_utf8_stdio()
    if sys.version_info < MIN_PYTHON:
        found = ".".join(map(str, sys.version_info[:3]))
        req = f"{MIN_PYTHON[0]}.{MIN_PYTHON[1]}"
        ui.err(f"python3 >= {req} requerido; encontrado {found}.")
        return 1

    tokens = list(sys.argv[1:] if argv is None else argv)
    if not tokens:
        sys.stderr.write("Uso: python3 -m _archive.cli <make|extract|format-ext> [args...]\n")
        return 1

    cmd = tokens[0]
    rest = _strip_sep(tokens[1:])
    if cmd == "make":
        return run_make(rest)
    if cmd == "extract":
        return run_extract(rest)
    if cmd == "format-ext":
        if not rest:
            return 1
        ext = formats.format_extension(rest[0])
        if ext is None:
            return 1
        sys.stdout.write(f"{ext}\n")
        return 0
    ui.err(f"Subcomando desconhecido: '{cmd}'.")
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
