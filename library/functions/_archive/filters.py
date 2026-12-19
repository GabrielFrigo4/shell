# ----------------------------------------------------------------
# Module: Content Profiles & Size-Budget Filtering
# ----------------------------------------------------------------
"""Profile-based classification (`default`, `lean`, `code`) and budget fitting."""

from __future__ import annotations

import mimetypes
import os
import re
import sys
from collections import defaultdict
from typing import TYPE_CHECKING

import _compat

from . import ui

if TYPE_CHECKING:
    from collections.abc import Mapping, Sequence

VALID_PROFILES: frozenset[str] = frozenset({"default", "lean", "code"})

NOISE_TEXT_EXTS: frozenset[str] = frozenset(
    {".log", ".dmp", ".heapsnapshot", ".har", ".trace", ".map"}
)

LEAN_HEAVY_EXTS: frozenset[str] = frozenset(
    {
        ".pdf", ".epub", ".djvu", ".mobi", ".azw3", ".ps", ".eps",
        ".doc", ".docx", ".xls", ".xlsx", ".ppt", ".pptx", ".odt", ".ods", ".odp",
        ".zip", ".tar", ".gz", ".tgz", ".bz2", ".tbz2", ".xz", ".txz", ".zst", ".tzst",
        ".lz4", ".br", ".lz", ".lzma", ".lzo", ".7z", ".rar", ".cab", ".iso", ".img",
        ".dmg", ".ova", ".vmdk", ".qcow2", ".vdi", ".deb", ".rpm", ".apk", ".pkg",
        ".wav", ".wave", ".aiff", ".aif", ".flac", ".ogg", ".oga", ".opus", ".mp3",
        ".m4a", ".aac", ".wma", ".mid", ".midi",
        ".mp4", ".m4v", ".mov", ".avi", ".mkv", ".webm", ".wmv", ".flv", ".mpeg", ".mpg", ".3gp",
        ".jpg", ".jpeg", ".png", ".gif", ".bmp", ".webp", ".avif", ".heic", ".heif",
        ".tif", ".tiff", ".ico", ".icns", ".psd", ".xcf", ".pbm", ".pgm", ".ppm", ".pnm",
        ".exr", ".hdr", ".qoi", ".jp2", ".jxl", ".raw", ".cr2", ".nef", ".dng",
        ".woff", ".woff2", ".ttf", ".otf", ".eot",
        ".sqlite", ".sqlite3", ".db", ".mdb", ".accdb", ".parquet", ".arrow", ".feather",
        ".h5", ".hdf5", ".npy", ".npz", ".pkl", ".pickle", ".joblib",
        ".gguf", ".safetensors", ".onnx", ".ckpt", ".pt", ".pth", ".bin", ".pack", ".idx",
        ".wasm", ".jar", ".war", ".ear", ".pyc", ".pyo", ".so", ".dylib", ".dll", ".exe",
    }
)

LEAN_MIME_PREFIXES: tuple[str, ...] = ("image/", "audio/", "video/", "font/")

MAGIC_PREFIXES: tuple[bytes, ...] = (
    b"PK\x03\x04", b"PK\x05\x06", b"\x1f\x8b", b"BZh", b"\xfd7zXZ\x00",
    b"\x28\xb5\x2f\xfd", b"7z\xbc\xaf\x27\x1c", b"Rar!", b"\x04\"M\x18",
    b"!<arch>\n", b"MSCF",
    b"RIFF", b"\x1a\x45\xdf\xa3", b"OggS", b"fLaC", b"ID3", b"FORM", b"MThd",
    b"\x89PNG\r\n\x1a\n", b"\xff\xd8\xff", b"GIF87a", b"GIF89a", b"BM",
    b"II*\x00", b"MM\x00*", b"8BPS", b"\x00\x00\x01\x00", b"v/1\x01", b"qoif",
    b"%PDF-", b"AT&TFORM", b"\xd0\xcf\x11\xe0",
    b"\x7fELF", b"\xfe\xed\xfa\xce", b"\xce\xfa\xed\xfe", b"\xfe\xed\xfa\xcf",
    b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\x00asm",
    b"SQLite format 3\x00", b"PAR1", b"GGUF", b"\x89HDF\r\n\x1a\n",
    b"wOFF", b"wOF2", b"OTTO",
)

_SIZE_RX = re.compile(r"^\s*([0-9]+(?:\.[0-9]+)?)\s*([bkmgt]?)(?:i?b)?\s*$", re.IGNORECASE)
_SIZE_MULT: Mapping[str, int] = _compat.frozen_mapping(
    {
        "": 1,
        "b": 1,
        "k": 1024,
        "m": 1024**2,
        "g": 1024**3,
        "t": 1024**4,
    }
)


class InvalidSizeError(ValueError):
    """Raised when a human-readable size specification cannot be parsed."""


class BudgetExceededError(RuntimeError):
    """Raised when selected input volume exceeds `--max-total` without `--fit`."""


def parse_size(raw: str) -> int | None:
    """Parse a human-readable byte size string such as `"2M"` or `"500K"`.

    Args:
        raw: Size specification string; empty returns `None`.

    Returns:
        Size in bytes, or `None` when RAW is empty.

    Raises:
        InvalidSizeError: When RAW does not match a valid size syntax.
    """
    if not raw:
        return None
    match = _SIZE_RX.match(raw)
    if not match:
        raise InvalidSizeError(f"Erro: tamanho inválido: {raw!r}")
    return int(float(match.group(1)) * _SIZE_MULT[match.group(2).lower()])


def fmt_size(num_bytes: int) -> str:
    """Format NUM_BYTES as a compact binary-unit string.

    Args:
        num_bytes: Non-negative byte count.

    Returns:
        Formatted string such as `"512B"` or `"1.5M"`.
    """
    val = float(num_bytes)
    for unit in ("B", "K", "M", "G", "T"):
        if val < 1024.0 or unit == "T":
            return f"{int(val)}B" if unit == "B" else f"{val:.1f}{unit}"
        val /= 1024.0
    return f"{num_bytes}B"


def is_noise_text_name(name_lower: str) -> bool:
    """Return whether a lowercased basename denotes noisy generated text.

    Args:
        name_lower: Lowercased filename without directory segments.

    Returns:
        `True` for logs, minified bundles, sourcemaps, and dump files.
    """
    if name_lower.endswith((".min.js", ".min.css", ".bundle.js", ".chunk.js")):
        return True
    if ".log." in name_lower:
        return True
    _, ext = os.path.splitext(name_lower)
    return ext in NOISE_TEXT_EXTS


def is_binary_chunk(chunk: bytes) -> bool:
    """Heuristically classify CHUNK as binary using NUL and control-byte ratios.

    Args:
        chunk: Leading bytes read from a file.

    Returns:
        `True` when CHUNK appears to be binary rather than text.
    """
    if not chunk:
        return False
    if chunk.startswith((b"\xff\xfe", b"\xfe\xff")):
        return False
    if b"\x00" in chunk:
        return True
    ctrl = sum(1 for byte in chunk if byte < 9 or (14 <= byte < 32) or byte == 127)
    return (ctrl / len(chunk)) > 0.02


def has_heavy_magic(chunk: bytes) -> bool:
    """Return whether CHUNK starts with a known binary/media/archive signature.

    Args:
        chunk: Leading bytes read from a file.

    Returns:
        `True` when a known heavy-file magic signature is detected.
    """
    if not chunk:
        return False
    for sig in MAGIC_PREFIXES:
        if chunk.startswith(sig):
            return True
    if len(chunk) >= 12 and chunk[4:8] == b"ftyp":
        return True
    if len(chunk) >= 262 and chunk[257:262] == b"ustar":
        return True
    if (
        len(chunk) >= 3
        and chunk[:2] in (b"P4", b"P5", b"P6")
        and chunk[2:3] in (b" ", b"\n", b"\r", b"\t")
    ):
        return True
    return False


def classify(full_path: str, rel_path: str, size: int) -> tuple[str, bool]:
    """Classify a file as `text`, `noise`, `heavy`, or `binary`.

    Args:
        full_path: Filesystem path to inspect.
        rel_path: Relative POSIX path used for extension and MIME inspection.
        size: File size in bytes.

    Returns:
        Tuple `(kind, is_clean_text)`.
    """
    if os.path.islink(full_path):
        return ("text", True)
    name_lower = rel_path.rsplit("/", 1)[-1].lower()
    _, ext = os.path.splitext(name_lower)
    mime, _ = mimetypes.guess_type(name_lower)
    try:
        with open(full_path, "rb") as handle:
            chunk = handle.read(8192)
    except OSError:
        return ("binary", False)
    binary = is_binary_chunk(chunk)
    heavy = (
        ext in LEAN_HEAVY_EXTS
        or (mime is not None and mime.startswith(LEAN_MIME_PREFIXES) and ext != ".svg")
        or has_heavy_magic(chunk)
        or (ext == ".svg" and size > 256 * 1024)
    )
    noise = is_noise_text_name(name_lower)
    if not binary and not heavy and not noise:
        return ("text", True)
    if noise:
        return ("noise", False)
    if heavy:
        return ("heavy", False)
    return ("binary", False) if binary else ("text", True)


def _emit_pareto_report(
    kept: Sequence[tuple[int, str, str, str]],
    total_kept: int,
    max_total: int,
) -> None:
    """Print the Pareto directory and file breakdown to stderr.

    Args:
        kept: Selected items as `(size, rel, entry, kind)` tuples.
        total_kept: Combined byte size of KEPT.
        max_total: Configured total budget in bytes.
    """
    ui.err(
        f"Orçamento excedido: {fmt_size(total_kept)} selecionado(s) > "
        f"limite {fmt_size(max_total)} ({len(kept)} arquivos)."
    )
    by_dir: dict[str, int] = defaultdict(int)
    for size, rel, _, _ in kept:
        segs = rel.split("/")
        key = "/".join(segs[:2]) if len(segs) > 2 else (segs[0] if len(segs) > 1 else ".")
        by_dir[key] += size
    ui.sub("Diretórios culpados (Pareto >= 80% do volume):", stream=sys.stderr)
    acc_dir = 0
    for idx, (dname, dsz) in enumerate(sorted(by_dir.items(), key=lambda item: -item[1])):
        acc_dir += dsz
        pct = (dsz / total_kept * 100.0) if total_kept else 0.0
        sys.stderr.write(f"      {fmt_size(dsz):>8} ({pct:4.1f}%)  {dname}\n")
        if idx + 1 >= 5 and (acc_dir / total_kept >= 0.80 or idx + 1 >= 15):
            break

    by_file = sorted(kept, key=lambda item: -item[0])
    min_show = max(5, int(len(by_file) * 0.10))
    max_show = min(25, len(by_file))
    ui.sub("Arquivos culpados (Pareto >= 80% ou top 10% dinâmico):", stream=sys.stderr)
    acc_file = 0
    for idx, (size, rel, _, _) in enumerate(by_file[:max_show]):
        acc_file += size
        pct = (size / total_kept * 100.0) if total_kept else 0.0
        sys.stderr.write(f"      {fmt_size(size):>8} ({pct:4.1f}%)  {rel}\n")
        if idx + 1 >= min_show and (acc_file / total_kept >= 0.80):
            break
    ui.info(
        "Dica: use -p lean, -p code, -S <tam> ou adicione --fit para cortar automaticamente.",
        stream=sys.stderr,
    )


def filter_and_budget(
    filter_root: str,
    filter_base: str,
    entries: Sequence[str],
    profile: str,
    max_size_raw: str,
    max_total_raw: str,
    fit_mode: bool,
    quiet: bool,
) -> list[str]:
    """Filter ENTRIES by profile, per-file size limit, and total byte budget.

    Args:
        filter_root: Root directory backing relative paths.
        filter_base: Top-level entry prefix for single-target runs, or empty string.
        entries: Candidate archive-relative POSIX paths.
        profile: Filtering profile (`default`, `lean`, or `code`).
        max_size_raw: Optional per-file size specification.
        max_total_raw: Optional total budget specification.
        fit_mode: When `True`, prioritize text and drop overflow to fit budget.
        quiet: When `True`, suppress the stderr summary note.

    Returns:
        Filtered list of archive-relative POSIX paths.

    Raises:
        InvalidSizeError: When MAX_SIZE_RAW or MAX_TOTAL_RAW is malformed.
        BudgetExceededError: When total size exceeds MAX_TOTAL_RAW without FIT_MODE.
    """
    if profile == "default" and not max_size_raw and not max_total_raw:
        return list(entries)

    max_size = parse_size(max_size_raw)
    max_total = parse_size(max_total_raw)
    if profile == "code" and max_size is None:
        max_size = 2 * 1024 * 1024

    prefix = f"{filter_base}/" if filter_base else ""
    kept: list[tuple[int, str, str, str]] = []
    skipped_profile: list[tuple[int, str]] = []
    skipped_size: list[tuple[int, str]] = []

    for entry in entries:
        rel = entry[len(prefix) :] if prefix and entry.startswith(prefix) else entry
        full = os.path.join(filter_root, *rel.split("/"))
        try:
            st = os.lstat(full)
            size = 0 if os.path.islink(full) else st.st_size
        except OSError:
            size = 0

        if max_size is not None and size > max_size:
            skipped_size.append((size, rel))
            continue

        if profile in ("lean", "code"):
            kind, is_clean_text = classify(full, rel, size)
            if profile == "lean" and kind in ("heavy", "noise"):
                skipped_profile.append((size, rel))
                continue
            if profile == "code" and not is_clean_text:
                skipped_profile.append((size, rel))
                continue
        else:
            kind = "any"

        kept.append((size, rel, entry, kind))

    total_kept = sum(item[0] for item in kept)
    skipped_budget: list[tuple[int, str]] = []

    if max_total is not None and total_kept > max_total:
        if fit_mode:
            def _priority_key(item: tuple[int, str, str, str]) -> tuple[int, int, str]:
                size, rel, _, kind = item
                if kind == "any":
                    full = os.path.join(filter_root, *rel.split("/"))
                    kind, _ = classify(full, rel, size)
                if kind == "text" and size <= 256 * 1024:
                    tier = 0
                elif kind == "text":
                    tier = 1
                elif kind == "binary":
                    tier = 2
                else:
                    tier = 3
                return (tier, size, rel)

            ordered = sorted(kept, key=_priority_key)
            fitted: list[tuple[int, str, str, str]] = []
            acc = 0
            for item in ordered:
                if acc + item[0] <= max_total:
                    fitted.append(item)
                    acc += item[0]
                else:
                    skipped_budget.append((item[0], item[1]))
            kept = sorted(fitted, key=lambda item: item[2])
            total_kept = acc
        else:
            _emit_pareto_report(kept, total_kept, max_total)
            raise BudgetExceededError("budget exceeded")

    if not quiet:
        notes: list[str] = []
        if skipped_profile:
            notes.append(
                f"perfil {profile}: -{len(skipped_profile)} arq "
                f"({fmt_size(sum(item[0] for item in skipped_profile))})"
            )
        if skipped_size:
            notes.append(
                f"max-size: -{len(skipped_size)} arq "
                f"({fmt_size(sum(item[0] for item in skipped_size))})"
            )
        if skipped_budget:
            notes.append(
                f"fit: -{len(skipped_budget)} arq "
                f"({fmt_size(sum(item[0] for item in skipped_budget))})"
            )
        if notes:
            ui.info(
                f"Filtro ativo -> {len(kept)} arq ({fmt_size(total_kept)}) | "
                f"ignorados: {'; '.join(notes)}",
                stream=sys.stderr,
            )

    return [item[2] for item in kept]
