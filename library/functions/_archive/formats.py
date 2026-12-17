# ----------------------------------------------------------------
# Module: Archive Format Registry & Interactive Selector
# ----------------------------------------------------------------
"""Canonical archive formats, extension inference, and TTY prompt."""

from __future__ import annotations

import sys
from typing import TYPE_CHECKING

import _compat

from . import ui

if TYPE_CHECKING:
    from collections.abc import Mapping

FORMATS: tuple[tuple[str, str, str], ...] = (
    ("zip", ".zip", "zip (.zip) [padrão]"),
    ("tar", ".tar", "tar (.tar)"),
    ("tgz", ".tar.gz", "tar.gz (.tar.gz)"),
    ("txz", ".tar.xz", "tar.xz (.tar.xz)"),
    ("tbz2", ".tar.bz2", "tar.bz2 (.tar.bz2)"),
    ("tzst", ".tar.zst", "tar.zst (.tar.zst)"),
    ("tlz4", ".tar.lz4", "tar.lz4 (.tar.lz4)"),
    ("tbr", ".tar.br", "tar.br (.tar.br)"),
    ("tlz", ".tar.lz", "tar.lz (.tar.lz)"),
    ("tlzma", ".tar.lzma", "tar.lzma (.tar.lzma)"),
    ("tlzo", ".tar.lzo", "tar.lzo (.tar.lzo)"),
    ("tZ", ".tar.Z", "tar.Z (.tar.Z)"),
)

_EXTENSIONS: Mapping[str, str] = _compat.frozen_mapping({fmt: ext for fmt, ext, _ in FORMATS})

FORMAT_TO_CODEC: Mapping[str, str] = _compat.frozen_mapping(
    {
        "tgz": "gz",
        "txz": "xz",
        "tbz2": "bz2",
        "tzst": "zst",
        "tlz4": "lz4",
        "tbr": "br",
        "tlz": "lz",
        "tlzma": "lzma",
        "tlzo": "lzo",
        "tZ": "Z",
    }
)

_CASE_SENSITIVE_ALIASES: Mapping[str, str] = _compat.frozen_mapping(
    {
        "tZ": "tZ",
        "Z": "tZ",
        "tar.Z": "tZ",
        ".tar.Z": "tZ",
    }
)

_LOWER_ALIASES: Mapping[str, str] = _compat.frozen_mapping(
    {
        "zip": "zip",
        ".zip": "zip",
        "tar": "tar",
        ".tar": "tar",
        "tgz": "tgz",
        "tar.gz": "tgz",
        ".tar.gz": "tgz",
        "gz": "tgz",
        "gzip": "tgz",
        "txz": "txz",
        "tar.xz": "txz",
        ".tar.xz": "txz",
        "xz": "txz",
        "tbz2": "tbz2",
        "tar.bz2": "tbz2",
        ".tar.bz2": "tbz2",
        "bz2": "tbz2",
        "bzip2": "tbz2",
        "tzst": "tzst",
        "tar.zst": "tzst",
        ".tar.zst": "tzst",
        "zst": "tzst",
        "zstd": "tzst",
        "tlz4": "tlz4",
        "tar.lz4": "tlz4",
        ".tar.lz4": "tlz4",
        "lz4": "tlz4",
        "tbr": "tbr",
        "tar.br": "tbr",
        ".tar.br": "tbr",
        "br": "tbr",
        "brotli": "tbr",
        "tlz": "tlz",
        "tar.lz": "tlz",
        ".tar.lz": "tlz",
        "lz": "tlz",
        "lzip": "tlz",
        "tlzma": "tlzma",
        "tar.lzma": "tlzma",
        ".tar.lzma": "tlzma",
        "lzma": "tlzma",
        "tlzo": "tlzo",
        "tar.lzo": "tlzo",
        ".tar.lzo": "tlzo",
        "lzo": "tlzo",
        "lzop": "tlzo",
        "tz": "tZ",
        "compress": "tZ",
    }
)

_INFER_SUFFIXES: tuple[tuple[str, str], ...] = (
    (".tar.gz", "tgz"),
    (".tgz", "tgz"),
    (".tar.xz", "txz"),
    (".txz", "txz"),
    (".tar.bz2", "tbz2"),
    (".tbz2", "tbz2"),
    (".tar.zst", "tzst"),
    (".tzst", "tzst"),
    (".tar.lz4", "tlz4"),
    (".tlz4", "tlz4"),
    (".tar.br", "tbr"),
    (".tbr", "tbr"),
    (".tar.lz", "tlz"),
    (".tlz", "tlz"),
    (".tar.lzma", "tlzma"),
    (".tar.lzo", "tlzo"),
    (".tlzo", "tlzo"),
    (".tar.z", "tZ"),
    (".tar", "tar"),
    (".zip", "zip"),
)

_EXTRACT_SUFFIXES: tuple[tuple[str, str, str], ...] = (
    (".zip", "zip", ".zip"),
    (".tar.gz", "tar:gz", ".tar.gz"),
    (".tgz", "tar:gz", ".tgz"),
    (".tar.bz2", "tar:bz2", ".tar.bz2"),
    (".tbz2", "tar:bz2", ".tbz2"),
    (".tar.xz", "tar:xz", ".tar.xz"),
    (".txz", "tar:xz", ".txz"),
    (".tar.zst", "tar:zst", ".tar.zst"),
    (".tzst", "tar:zst", ".tzst"),
    (".tar.lz4", "tar:lz4", ".tar.lz4"),
    (".tlz4", "tar:lz4", ".tlz4"),
    (".tar.br", "tar:br", ".tar.br"),
    (".tbr", "tar:br", ".tbr"),
    (".tar.lz", "tar:lz", ".tar.lz"),
    (".tlz", "tar:lz", ".tlz"),
    (".tar.lzma", "tar:lzma", ".tar.lzma"),
    (".tar.lzo", "tar:lzo", ".tar.lzo"),
    (".tlzo", "tar:lzo", ".tlzo"),
    (".tar", "tar", ".tar"),
    (".gz", "stream:gz", ".gz"),
    (".bz2", "stream:bz2", ".bz2"),
    (".xz", "stream:xz", ".xz"),
    (".zst", "stream:zst", ".zst"),
    (".lz4", "stream:lz4", ".lz4"),
    (".br", "stream:br", ".br"),
    (".lz", "stream:lz", ".lz"),
    (".lzma", "stream:lzma", ".lzma"),
    (".lzo", "stream:lzo", ".lzo"),
    (".7z", "7z", ".7z"),
    (".rar", "rar", ".rar"),
    (".deb", "deb", ".deb"),
    (".ar", "ar", ".ar"),
    (".a", "ar", ".a"),
)

_MISSING_HINTS: Mapping[str, str] = _compat.frozen_mapping(
    {
        "zip": "python3 (zipfile), zip, bsdtar ou 7z",
        "tar": "python3 (tarfile), bsdtar, tar ou 7z",
        "tgz": "python3 (gzip), pigz, gzip, tar ou 7z",
        "txz": "python3 (lzma), xz, tar ou 7z",
        "tbz2": "python3 (bz2), pbzip2, lbzip2, bzip2, tar ou 7z",
        "tzst": "zstd, bsdtar, 7zz ou python3 (compression.zstd/zstandard/libzstd)",
        "tlz4": "lz4, bsdtar ou python3 (lz4/liblz4)",
        "tbr": "brotli ou python3 (brotli/brotlicffi)",
        "tlz": "plzip, lzip ou bsdtar",
        "tlzma": "python3 (lzma), lzma, xz ou bsdtar",
        "tlzo": "lzop ou bsdtar",
        "tZ": "compress, ncompress ou tar -Z",
    }
)


def normalize_format(raw: str) -> str | None:
    """Normalize a format token or alias to its canonical short identifier.

    Args:
        raw: User-supplied format string (for example `"tar.gz"` or `"tZ"`).

    Returns:
        Canonical format key or `None` when unsupported.
    """
    token = raw.strip()
    if not token:
        return None
    if token in _CASE_SENSITIVE_ALIASES:
        return _CASE_SENSITIVE_ALIASES[token]
    return _LOWER_ALIASES.get(token.lower())


def format_extension(fmt: str) -> str | None:
    """Return the canonical filename extension for FMT.

    Args:
        fmt: Canonical format identifier.

    Returns:
        Leading-dot extension such as `".tar.gz"`, or `None` if unknown.
    """
    return _EXTENSIONS.get(fmt)


def infer_format_from_path(path_value: str) -> str | None:
    """Infer a canonical creation format from an output file path.

    Args:
        path_value: Candidate output file path.

    Returns:
        Canonical format key when matched, otherwise `None`.
    """
    if not path_value or not path_value.strip():
        return None
    if path_value.endswith(".tar.Z"):
        return "tZ"
    lower = path_value.lower()
    for suffix, fmt in _INFER_SUFFIXES:
        if lower.endswith(suffix):
            return fmt
    return None


def detect_extract_kind(path_value: str) -> tuple[str, str] | None:
    """Detect extraction dispatch kind and matched suffix for PATH_VALUE.

    Args:
        path_value: Archive or compressed stream path.

    Returns:
        Tuple `(kind, matched_suffix)` or `None` when unsupported.
    """
    if path_value.endswith(".tar.Z"):
        return ("tar:Z", ".tar.Z")
    if path_value.endswith(".Z"):
        return ("stream:Z", ".Z")
    lower = path_value.lower()
    for suffix, kind, _ in _EXTRACT_SUFFIXES:
        if lower.endswith(suffix):
            return (kind, suffix)
    return None


def missing_hint(fmt: str) -> str:
    """Return a user-facing hint listing compatible tools for FMT.

    Args:
        fmt: Canonical format identifier.

    Returns:
        Human-readable hint string.
    """
    return _MISSING_HINTS.get(fmt, "ferramenta compatível")


def prompt_format() -> str | None:
    """Prompt the user on stderr for a creation format when running in a TTY.

    Returns `"zip"` automatically in non-interactive sessions.

    Returns:
        Canonical format identifier, or `None` on EOF, interrupt, or invalid
        input.
    """
    try:
        interactive = sys.stdin.isatty() and sys.stdout.isatty()
    except OSError:
        interactive = False
    if not interactive:
        return "zip"

    ui.step("Escolha o formato do arquivo (Enter = 0):", stream=sys.stderr)
    for idx, (_, _, label) in enumerate(FORMATS):
        tag = f"[{idx}]"
        sys.stderr.write(f"  {tag:<4} {label}\n")
    sys.stderr.write("Formato [0]: ")
    sys.stderr.flush()

    try:
        raw = sys.stdin.readline()
    except KeyboardInterrupt:
        sys.stderr.write("\n")
        return None
    if raw == "":
        return None

    selection = raw.strip()
    if selection == "":
        return "zip"
    if selection.isdigit():
        choice = int(selection)
        if 0 <= choice < len(FORMATS):
            return FORMATS[choice][0]
    resolved = normalize_format(selection)
    if resolved is not None:
        return resolved
    ui.err(f"Formato inválido: '{selection}'")
    return None
