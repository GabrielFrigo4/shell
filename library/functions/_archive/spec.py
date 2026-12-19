# ----------------------------------------------------------------
# Module: Archive CLI Specification & Help Renderer
# ----------------------------------------------------------------
"""Single source of truth for `make-archive` and `extract-archive` CLI specs."""

from __future__ import annotations

from typing import TYPE_CHECKING

import _compat
import _ui

from . import filters, formats

if TYPE_CHECKING:
    from collections.abc import Mapping, Sequence
    from typing import Any

_PROFILE_DESCRIPTIONS: tuple[tuple[str, str], ...] = (
    ("default", "Ignora apenas .git, .gitignore e lixo de build"),
    ("lean", "Remove mídia, binários pesados, logs e compactados"),
    ("code", "Apenas texto e código-fonte por inspeção real"),
)

_OptionRow = tuple[tuple[tuple[str, str], ...], str, tuple[str, ...]]

_MAKE_OPTIONS: tuple[_OptionRow, ...] = (
    (
        (
            ("-f", "Formato de saída (zip, tar, tgz, txz, tbz2, tzst, tlz4, tbr, tlz, tlzma, tlzo, tZ)"),
            ("--format", "Formato de saída"),
        ),
        "-f, --format <fmt>",
        (),
    ),
    (
        (
            ("-o", "Caminho do arquivo de saída"),
            ("--output", "Caminho do arquivo de saída"),
        ),
        "-o, --output <caminho>",
        ("Arquivo ou diretório de saída (padrão: ./<dir><ext>)",),
    ),
    (
        (
            ("-p", "Perfil de filtragem (default, lean, code)"),
            ("--profile", "Perfil de filtragem (default, lean, code)"),
        ),
        "-p, --profile <modo>",
        (
            "Perfil de filtragem: default, lean (sem mídia/binários",
            "pesados/logs/arquivos compactados) ou code (apenas",
            "texto e código-fonte por inspeção real de conteúdo)",
        ),
    ),
    (
        (
            ("-P", "Inclui repositórios privados gitignorados (ex.: Vault)"),
            ("--include-private", "Inclui repositórios privados gitignorados"),
        ),
        "-P, --include-private",
        ("Inclui repositórios privados gitignored (com .git)",),
    ),
    (
        (("--ip", "Atalho para --include-private"),),
        "--ip",
        ("Atalho para --include-private",),
    ),
    (
        (
            ("-S", "Tamanho máximo por arquivo (ex.: 20M)"),
            ("--max-size", "Tamanho máximo por arquivo"),
        ),
        "-S, --max-size <tam>",
        ("Ignora arquivos maiores que <tam> (ex.: 500K, 2M)",),
    ),
    (
        (
            ("-B", "Orçamento máximo total (ex.: 50M)"),
            ("--max-total", "Orçamento máximo total"),
        ),
        "-B, --max-total <tam>",
        (
            "Orçamento máximo de entrada (ex.: 25M, 50M); sem --fit",
            "aborta com diagnóstico Pareto/percentual dos culpados",
        ),
    ),
    (
        (("--fit", "Recorta automaticamente excedentes para caber no orçamento"),),
        "--fit",
        ("Com -B, prioriza código/docs e corta excedentes até caber",),
    ),
    (
        (
            ("-x", "Padrão extra para excluir"),
            ("--exclude", "Padrão extra para excluir"),
        ),
        "-x, --exclude <glob>",
        ("Exclusão extra pontual (pode repetir)",),
    ),
    (
        (
            ("-I", "Padrão extra para incluir"),
            ("--include", "Padrão extra para incluir"),
        ),
        "-I, --include <glob>",
        ("Inclusão extra pontual mesmo se ignorado (pode repetir)",),
    ),
    (
        (("--only", "Restringe a seleção a um subcaminho relativo (pode repetir)"),),
        "--only <subcaminho>",
        ("Restringe a seleção a um subcaminho relativo (pode repetir)",),
    ),
    (
        (
            ("-a", "Inclui arquivos ignorados (sem .git)"),
            ("--all", "Inclui arquivos ignorados"),
        ),
        "-a, --all",
        ("Ignora filtros e inclui tudo exceto .git e auto-inclusão",),
    ),
    (
        (
            ("-n", "Simula listagem sem criar arquivo"),
            ("--dry-run", "Simula listagem sem criar arquivo"),
        ),
        "-n, --dry-run",
        ("Lista arquivos selecionados sem gerar pacote",),
    ),
    (
        (
            ("-q", "Modo silencioso"),
            ("--quiet", "Modo silencioso"),
        ),
        "-q, --quiet",
        ("Reduz saída informativa no sucesso",),
    ),
    (
        (
            ("--info", "Exibe cartão de identidade do comando (nome por extenso e papel)"),
            ("-i", "Atalho para --info"),
        ),
        "-i, --info",
        ("Exibe cartão de identidade do comando",),
    ),
    (
        (
            ("-h", "Exibe ajuda"),
            ("--help", "Exibe ajuda"),
        ),
        "-h, --help",
        ("Exibe esta ajuda",),
    ),
)

_EXTRACT_OPTIONS: tuple[_OptionRow, ...] = (
    (
        (
            ("-C", "Diretório de destino"),
            ("--directory", "Diretório de destino"),
        ),
        "-C, --directory <dir>",
        ("Diretório de destino (padrão: diretório atual)",),
    ),
    (
        (
            ("-q", "Modo silencioso"),
            ("--quiet", "Modo silencioso"),
        ),
        "-q, --quiet",
        ("Reduz saída informativa no sucesso",),
    ),
    (
        (
            ("--info", "Exibe cartão de identidade do comando (nome por extenso e papel)"),
            ("-i", "Atalho para --info"),
        ),
        "-i, --info",
        ("Exibe cartão de identidade do comando",),
    ),
    (
        (
            ("-h", "Exibe ajuda"),
            ("--help", "Exibe ajuda"),
        ),
        "-h, --help",
        ("Exibe esta ajuda",),
    ),
)

_HELP_COL = 25


def _format_names() -> tuple[str, ...]:
    """Return canonical archive format identifiers from `formats.FORMATS`."""
    return tuple(fmt for fmt, _, _ in formats.FORMATS)


def _format_value_pairs() -> list[list[str]]:
    """Build `[format, label]` completion value pairs from `formats.FORMATS`."""
    return [[fmt, label] for fmt, _, label in formats.FORMATS]


def _profile_value_pairs() -> list[list[str]]:
    """Build `[profile, description]` completion value pairs validated against `filters`."""
    desc_map = dict(_PROFILE_DESCRIPTIONS)
    ordered = [name for name, _ in _PROFILE_DESCRIPTIONS if name in filters.VALID_PROFILES]
    for extra in sorted(filters.VALID_PROFILES - set(ordered)):
        ordered.append(extra)
    return [[name, desc_map.get(name, name)] for name in ordered]


def _flatten_flags(rows: Sequence[_OptionRow]) -> list[list[str]]:
    """Flatten option metadata rows into `[flag, description]` completion pairs.

    Args:
        rows: Structured CLI option table rows.

    Returns:
        List of `[flag, description]` pairs in declaration order.
    """
    pairs: list[list[str]] = []
    for flag_pairs, _, _ in rows:
        for flag, desc in flag_pairs:
            pairs.append([flag, desc])
    return pairs


def _format_option_lines(label: str, desc_lines: Sequence[str]) -> list[str]:
    """Render one option row aligned to the shared help description column.

    Args:
        label: Left-hand option signature such as `-o, --output <caminho>`.
        desc_lines: Wrapped description lines for the right-hand column.

    Returns:
        Formatted help lines without trailing newlines.
    """
    prefix = f"  {label}"
    pad = max(1, _HELP_COL - len(prefix))
    rendered = [f"{prefix}{' ' * pad}{desc_lines[0]}"]
    indent = " " * _HELP_COL
    for extra in desc_lines[1:]:
        rendered.append(f"{indent}{extra}")
    return rendered


def _style_archive_help(lines: list[str]) -> str:
    """Apply 3-tier terminal styling to archive help LINES.

    Args:
        lines: Plain help lines without trailing newlines.

    Returns:
        Styled help string ending with a single newline.
    """
    tier = _ui.ui_tier()
    if tier == "plain":
        return "\n".join(lines) + "\n"
    bold_cyan = _ui.ANSI_COLORS["cyan"]
    reset = _ui.ANSI_COLORS["reset"]
    icon = "\uf187 " if tier == "rich" else ""
    styled: list[str] = []
    for idx, line in enumerate(lines):
        if idx == 0 and line.startswith("Uso: "):
            styled.append(f"{bold_cyan}{icon}{line}{reset}")
        elif line == "Opções:":
            styled.append(f"{bold_cyan}{line}{reset}")
        else:
            styled.append(line)
    return "\n".join(styled) + "\n"


def render_make_help() -> str:
    """Render the `make-archive` usage block from the canonical option table.

    Returns:
        Complete `make-archive` help text ending with a single newline.
    """
    names = _format_names()
    first_half = " | ".join(f"mk{fmt}" for fmt in names[:6])
    second_half = " | ".join([*(f"mk{fmt}" for fmt in names[6:]), "mktz"])
    fmt_first = ", ".join(names[:7])
    fmt_second = ", ".join(names[7:])
    lines = [
        "Uso: make-archive [opções] [diretório...]",
        "     mkar [opções] [diretório...]",
        f"     {first_half} [opções] [diretório...]",
        f"     {second_half} [opções] [diretório...]",
        "",
        "Empacota o estado atual de um ou mais diretórios ignorando metadados .git e lixo de build.",
        "Respeita .gitignore tanto na raiz quanto em repositórios Git aninhados.",
        "",
        "Opções:",
    ]
    for _, label, desc_lines in _MAKE_OPTIONS:
        if label.startswith("-f, --format"):
            desc_lines = (
                f"Formato: {fmt_first},",
                f"{fmt_second} (padrão interativo: menu;",
                "não-interativo: zip)",
            )
        lines.extend(_format_option_lines(label, desc_lines))
    return _style_archive_help(lines)


def render_extract_help() -> str:
    """Render the `extract-archive` usage block from the canonical option table.

    Returns:
        Complete `extract-archive` help text ending with a single newline.
    """
    lines = [
        "Uso: extract-archive [opções] <arquivo> [arquivo...]",
        "     extract [opções] <arquivo> [arquivo...]",
        "     x [opções] <arquivo> [arquivo...]",
        "",
        "Descompacta arquivos .zip, .tar, .tar.gz/.tgz, .tar.xz/.txz, .tar.bz2/.tbz2,",
        ".tar.zst/.tzst, .tar.lz4/.tlz4, .tar.br/.tbr, .tar.lz/.tlz, .tar.lzma,",
        ".tar.lzo/.tlzo, .tar.Z, streams (.gz, .bz2, .xz, .zst, .lz4, .br, .lz,",
        ".lzma, .lzo, .Z), .7z, .rar e .deb/.ar com cascata automática de fallbacks.",
        "",
        "Opções:",
    ]
    for _, label, desc_lines in _EXTRACT_OPTIONS:
        lines.extend(_format_option_lines(label, desc_lines))
    return _style_archive_help(lines)


def build_cli_spec() -> dict[str, dict[str, Any]]:
    """Build mutable completion group dictionaries for archive commands.

    Returns:
        Mapping containing `archive_maker` and `extract_archive` group specs.
    """
    fmt_values = _format_value_pairs()
    prof_values = _profile_value_pairs()
    make_commands = ["make-archive", "mkar", *(f"mk{fmt}" for fmt in _format_names()), "mktz"]
    return {
        "archive_maker": {
            "commands": make_commands,
            "subcommands": [],
            "flags": _flatten_flags(_MAKE_OPTIONS),
            "flag_values": {
                "-f": [list(pair) for pair in fmt_values],
                "--format": [list(pair) for pair in fmt_values],
                "-p": [list(pair) for pair in prof_values],
                "--profile": [list(pair) for pair in prof_values],
            },
        },
        "extract_archive": {
            "commands": ["extract-archive", "extract", "x"],
            "subcommands": [],
            "flags": _flatten_flags(_EXTRACT_OPTIONS),
        },
    }


CLI_SPEC: Mapping[str, Mapping[str, Any]] = _compat.frozen_mapping(build_cli_spec())

INFO_META: Mapping[str, Mapping[str, Mapping[str, str]]] = _compat.frozen_mapping(
    {
        "groups": {
            "archive_maker": {
                "title": "Universal Archive Maker",
                "category": "Files / Archive",
                "summary": "Empacotador inteligente respeitando .gitignore",
            },
            "extract_archive": {
                "title": "Universal Archive Extractor",
                "category": "Files / Archive",
                "summary": "Extrator universal multi-formato com proteção contra zip-slip",
            },
        },
        "commands": {
            "mkar": {
                "title": "Universal Archive Maker",
                "category": "Files / Archive",
                "summary": "Compacta projetos ignorando .gitignore (-I para incluir exceções)",
            },
            "make-archive": {
                "title": "Universal Archive Maker",
                "category": "Files / Archive",
                "summary": "Compacta projetos ignorando .gitignore (-I para incluir exceções)",
            },
        },
    }
)
