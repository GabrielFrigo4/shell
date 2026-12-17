# ----------------------------------------------------------------
# Module: Stream Compression & Decompression Backends
# ----------------------------------------------------------------
"""Python stdlib, optional module, ctypes, and CLI stream codec dispatch."""

from __future__ import annotations

__lazy_modules__ = [
    "bz2",
    "ctypes",
    "ctypes.util",
    "gzip",
    "importlib",
    "io",
    "lzma",
    "subprocess",
]

import bz2
import ctypes
import ctypes.util
import gzip
import importlib
import io
import lzma
import os
import shutil
import subprocess
from typing import TYPE_CHECKING

import _compat

if TYPE_CHECKING:
    from collections.abc import Mapping, Sequence

_COMPRESS_CLI: Mapping[str, tuple[tuple[str, tuple[str, ...]], ...]] = _compat.frozen_mapping(
    {
        "gz": (("pigz", ("-c",)), ("gzip", ("-c",))),
        "bz2": (("pbzip2", ("-c",)), ("lbzip2", ("-c",)), ("bzip2", ("-c",))),
        "xz": (("xz", ("-T0", "-c")), ("xz", ("-c",))),
        "zst": (("zstd", ("-T0", "-q", "-c")), ("zstd", ("-q", "-c"))),
        "lz4": (("lz4", ("-q", "-c")), ("lz4", ("-c",))),
        "br": (("brotli", ("-c",)),),
        "lz": (("plzip", ("-c",)), ("lzip", ("-c",))),
        "lzma": (("lzma", ("-c",)), ("xz", ("--format=lzma", "-c"))),
        "lzo": (("lzop", ("-c",)),),
        "Z": (("compress", ("-c",)), ("ncompress", ("-c",))),
    }
)

_DECOMPRESS_CLI: Mapping[str, tuple[tuple[str, tuple[str, ...]], ...]] = _compat.frozen_mapping(
    {
        "gz": (("pigz", ("-dc",)), ("gzip", ("-dc",))),
        "bz2": (("pbzip2", ("-dc",)), ("lbzip2", ("-dc",)), ("bzip2", ("-dc",))),
        "xz": (("xz", ("-dc",)),),
        "zst": (("zstd", ("-dc",)), ("unzstd", ("-c",))),
        "lz4": (("lz4", ("-dc",)), ("unlz4", ("-c",))),
        "br": (("brotli", ("-dc",)),),
        "lz": (("plzip", ("-dc",)), ("lzip", ("-dc",))),
        "lzma": (("lzma", ("-dc",)), ("xz", ("--format=lzma", "-dc"))),
        "lzo": (("lzop", ("-dc",)),),
        "Z": (("uncompress", ("-c",)), ("gzip", ("-dc",))),
    }
)


def find_tool(candidates: Sequence[str]) -> str | None:
    """Return the first executable path found in PATH among CANDIDATES.

    Args:
        candidates: Ordered executable names to resolve.

    Returns:
        Resolved path string, or `None` when none is available.
    """
    for name in candidates:
        found = shutil.which(name)
        if found:
            return found
    return None


def is_nonempty(path: str) -> bool:
    """Return whether PATH exists as a regular file with size greater than zero.

    Args:
        path: Filesystem path to inspect.

    Returns:
        `True` when PATH is a non-empty file.
    """
    try:
        return os.path.isfile(path) and os.path.getsize(path) > 0
    except OSError:
        return False


def _remove_quiet(path: str) -> None:
    """Delete PATH when present without raising on missing files or OS errors.

    Args:
        path: File path to unlink.
    """
    try:
        if os.path.lexists(path):
            os.unlink(path)
    except OSError:
        pass


def is_bsdtar(tar_bin: str) -> bool:
    """Return whether TAR_BIN reports `bsdtar` or `libarchive` in `--version`.

    Args:
        tar_bin: Path to a `tar` executable.

    Returns:
        `True` when TAR_BIN is backed by libarchive.
    """
    try:
        proc = subprocess.run(
            [tar_bin, "--version"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            check=False,
        )
    except OSError:
        return False
    text = proc.stdout.decode("utf-8", errors="ignore").lower()
    return "bsdtar" in text or "libarchive" in text


def _run_stream_cli(
    binary: str,
    args: Sequence[str],
    src_path: str,
    dst_path: str,
    *,
    require_nonempty: bool,
) -> bool:
    """Pipe SRC_PATH through BINARY into DST_PATH without invoking a shell.

    Args:
        binary: Resolved path to the external compressor/decompressor.
        args: CLI arguments directing output to stdout.
        src_path: Input file path.
        dst_path: Output file path.
        require_nonempty: When `True`, reject empty outputs as failures.

    Returns:
        `True` when the process exited cleanly and produced DST_PATH.
    """
    _remove_quiet(dst_path)
    try:
        with open(src_path, "rb") as src_fp, open(dst_path, "wb") as dst_fp:
            proc = subprocess.run(
                [binary, *args],
                stdin=src_fp,
                stdout=dst_fp,
                stderr=subprocess.DEVNULL,
                check=False,
            )
    except OSError:
        _remove_quiet(dst_path)
        return False
    if proc.returncode == 0 and (
        is_nonempty(dst_path) if require_nonempty else os.path.isfile(dst_path)
    ):
        return True
    _remove_quiet(dst_path)
    return False


def _load_shared_lib(name: str, fallbacks: Sequence[str]) -> ctypes.CDLL | None:
    """Load a shared library via `ctypes.util.find_library` or fallback sonames.

    Args:
        name: Logical library name (for example `"zstd"`).
        fallbacks: Candidate sonames tried when `find_library` returns `None`.

    Returns:
        Loaded `ctypes.CDLL` handle, or `None` when unavailable.
    """
    found = ctypes.util.find_library(name)
    candidates = (found, *fallbacks) if found else tuple(fallbacks)
    for cand in candidates:
        if not cand:
            continue
        try:
            return ctypes.CDLL(cand)
        except OSError:
            continue
    return None


def _compress_stdlib(codec: str, src_path: str, dst_path: str) -> bool:
    """Compress SRC_PATH into DST_PATH using Python stdlib streaming codecs.

    Args:
        codec: One of `gz`, `bz2`, `xz`, `lzma`, or `zst` (Python 3.14+).
        src_path: Input file path.
        dst_path: Output file path.

    Returns:
        `True` on success, `False` when unavailable or on I/O failure.
    """
    _remove_quiet(dst_path)
    try:
        if codec == "gz":
            with open(src_path, "rb") as src, gzip.open(dst_path, "wb") as dst:
                shutil.copyfileobj(src, dst)
        elif codec == "bz2":
            with open(src_path, "rb") as src, bz2.open(dst_path, "wb") as dst:
                shutil.copyfileobj(src, dst)
        elif codec == "xz":
            with (
                open(src_path, "rb") as src,
                lzma.open(dst_path, "wb", format=lzma.FORMAT_XZ) as dst,
            ):
                shutil.copyfileobj(src, dst)
        elif codec == "lzma":
            with (
                open(src_path, "rb") as src,
                lzma.open(dst_path, "wb", format=lzma.FORMAT_ALONE) as dst,
            ):
                shutil.copyfileobj(src, dst)
        elif codec == "zst" and _compat.HAS_ZSTD:
            with open(src_path, "rb") as src, _compat.open_zstd(dst_path, "wb", level=3) as dst:
                shutil.copyfileobj(src, dst)
        else:
            return False
    except Exception:
        _remove_quiet(dst_path)
        return False
    return is_nonempty(dst_path)


def _decompress_stdlib(codec: str, src_path: str, dst_path: str) -> bool:
    """Decompress SRC_PATH into DST_PATH using Python stdlib streaming codecs.

    Args:
        codec: One of `gz`, `bz2`, `xz`, `lzma`, or `zst` (Python 3.14+).
        src_path: Input file path.
        dst_path: Output file path.

    Returns:
        `True` on success, `False` when unavailable or on error.
    """
    _remove_quiet(dst_path)
    try:
        if codec == "gz":
            with gzip.open(src_path, "rb") as src, open(dst_path, "wb") as dst:
                shutil.copyfileobj(src, dst)
        elif codec == "bz2":
            with bz2.open(src_path, "rb") as src, open(dst_path, "wb") as dst:
                shutil.copyfileobj(src, dst)
        elif codec == "xz":
            with (
                lzma.open(src_path, "rb", format=lzma.FORMAT_XZ) as src,
                open(dst_path, "wb") as dst,
            ):
                shutil.copyfileobj(src, dst)
        elif codec == "lzma":
            with (
                lzma.open(src_path, "rb", format=lzma.FORMAT_AUTO) as src,
                open(dst_path, "wb") as dst,
            ):
                shutil.copyfileobj(src, dst)
        elif codec == "zst" and _compat.HAS_ZSTD:
            with _compat.open_zstd(src_path, "rb") as src, open(dst_path, "wb") as dst:
                shutil.copyfileobj(src, dst)
        else:
            return False
    except Exception:
        _remove_quiet(dst_path)
        return False
    return os.path.isfile(dst_path)


def _compress_zstd_ctypes(raw: bytes) -> bytes | None:
    """Compress RAW bytes using `libzstd` via `ctypes`.

    Args:
        raw: Uncompressed input bytes.

    Returns:
        Compressed frame bytes, or `None` when `libzstd` fails or is absent.
    """
    lib = _load_shared_lib("zstd", ("libzstd.so.1", "libzstd.dylib"))
    if lib is None:
        return None
    try:
        lib.ZSTD_compressBound.argtypes = [ctypes.c_size_t]
        lib.ZSTD_compressBound.restype = ctypes.c_size_t
        lib.ZSTD_compress.argtypes = [
            ctypes.c_void_p,
            ctypes.c_size_t,
            ctypes.c_void_p,
            ctypes.c_size_t,
            ctypes.c_int,
        ]
        lib.ZSTD_compress.restype = ctypes.c_size_t
        lib.ZSTD_isError.argtypes = [ctypes.c_size_t]
        lib.ZSTD_isError.restype = ctypes.c_uint
        src_buf = ctypes.create_string_buffer(raw, len(raw))
        bound = lib.ZSTD_compressBound(len(raw))
        dst_buf = ctypes.create_string_buffer(bound)
        written = lib.ZSTD_compress(dst_buf, bound, src_buf, len(raw), 3)
        if not lib.ZSTD_isError(written):
            return dst_buf.raw[:written]
    except Exception:
        return None
    return None


def _decompress_zstd_ctypes(raw: bytes) -> bytes | None:
    """Decompress RAW zstd bytes using `libzstd` streaming API via `ctypes`.

    Args:
        raw: Compressed zstd payload.

    Returns:
        Decompressed bytes, or `None` when `libzstd` fails or is absent.
    """
    if not raw:
        return None
    lib = _load_shared_lib("zstd", ("libzstd.so.1", "libzstd.dylib"))
    if lib is None:
        return None

    class _ZIn(ctypes.Structure):
        _fields_ = [
            ("src", ctypes.c_void_p),
            ("size", ctypes.c_size_t),
            ("pos", ctypes.c_size_t),
        ]

    class _ZOut(ctypes.Structure):
        _fields_ = [
            ("dst", ctypes.c_void_p),
            ("size", ctypes.c_size_t),
            ("pos", ctypes.c_size_t),
        ]

    try:
        lib.ZSTD_createDStream.restype = ctypes.c_void_p
        lib.ZSTD_initDStream.argtypes = [ctypes.c_void_p]
        lib.ZSTD_initDStream.restype = ctypes.c_size_t
        lib.ZSTD_decompressStream.argtypes = [
            ctypes.c_void_p,
            ctypes.POINTER(_ZOut),
            ctypes.POINTER(_ZIn),
        ]
        lib.ZSTD_decompressStream.restype = ctypes.c_size_t
        lib.ZSTD_isError.argtypes = [ctypes.c_size_t]
        lib.ZSTD_isError.restype = ctypes.c_uint
        lib.ZSTD_freeDStream.argtypes = [ctypes.c_void_p]
        stream = lib.ZSTD_createDStream()
        if not stream:
            return None
        try:
            if lib.ZSTD_isError(lib.ZSTD_initDStream(stream)):
                return None
            src_buf = ctypes.create_string_buffer(raw, len(raw))
            in_buf = _ZIn(ctypes.addressof(src_buf), len(raw), 0)
            chunk = ctypes.create_string_buffer(65536)
            parts: list[bytes] = []
            while True:
                prev = in_buf.pos
                out_buf = _ZOut(ctypes.addressof(chunk), len(chunk), 0)
                rc = lib.ZSTD_decompressStream(stream, ctypes.byref(out_buf), ctypes.byref(in_buf))
                if lib.ZSTD_isError(rc):
                    return None
                if out_buf.pos:
                    parts.append(chunk.raw[: out_buf.pos])
                if in_buf.pos == in_buf.size and rc == 0:
                    break
                if in_buf.pos == prev and out_buf.pos == 0:
                    return None
            return b"".join(parts)
        finally:
            lib.ZSTD_freeDStream(stream)
    except Exception:
        return None


def _compress_lz4_ctypes(raw: bytes) -> bytes | None:
    """Compress RAW bytes into an LZ4 frame using `liblz4` via `ctypes`.

    Args:
        raw: Uncompressed input bytes.

    Returns:
        Compressed frame bytes, or `None` when `liblz4` fails or is absent.
    """
    lib = _load_shared_lib("lz4", ("liblz4.so.1", "liblz4.dylib"))
    if lib is None:
        return None
    try:
        lib.LZ4F_compressFrameBound.argtypes = [ctypes.c_size_t, ctypes.c_void_p]
        lib.LZ4F_compressFrameBound.restype = ctypes.c_size_t
        lib.LZ4F_compressFrame.argtypes = [
            ctypes.c_void_p,
            ctypes.c_size_t,
            ctypes.c_void_p,
            ctypes.c_size_t,
            ctypes.c_void_p,
        ]
        lib.LZ4F_compressFrame.restype = ctypes.c_size_t
        lib.LZ4F_isError.argtypes = [ctypes.c_size_t]
        lib.LZ4F_isError.restype = ctypes.c_uint
        src_buf = ctypes.create_string_buffer(raw, len(raw))
        bound = lib.LZ4F_compressFrameBound(len(raw), None)
        dst_buf = ctypes.create_string_buffer(bound)
        written = lib.LZ4F_compressFrame(dst_buf, bound, src_buf, len(raw), None)
        if not lib.LZ4F_isError(written):
            return dst_buf.raw[:written]
    except Exception:
        return None
    return None


def _decompress_lz4_ctypes(raw: bytes) -> bytes | None:
    """Decompress RAW LZ4 frame bytes using `liblz4` via `ctypes`.

    Args:
        raw: Compressed LZ4 frame payload.

    Returns:
        Decompressed bytes, or `None` when `liblz4` fails or is absent.
    """
    if not raw:
        return None
    lib = _load_shared_lib("lz4", ("liblz4.so.1", "liblz4.dylib"))
    if lib is None:
        return None
    try:
        lib.LZ4F_createDecompressionContext.argtypes = [
            ctypes.POINTER(ctypes.c_void_p),
            ctypes.c_uint,
        ]
        lib.LZ4F_createDecompressionContext.restype = ctypes.c_size_t
        lib.LZ4F_freeDecompressionContext.argtypes = [ctypes.c_void_p]
        lib.LZ4F_freeDecompressionContext.restype = ctypes.c_size_t
        lib.LZ4F_decompress.argtypes = [
            ctypes.c_void_p,
            ctypes.c_void_p,
            ctypes.POINTER(ctypes.c_size_t),
            ctypes.c_void_p,
            ctypes.POINTER(ctypes.c_size_t),
            ctypes.c_void_p,
        ]
        lib.LZ4F_decompress.restype = ctypes.c_size_t
        lib.LZ4F_isError.argtypes = [ctypes.c_size_t]
        lib.LZ4F_isError.restype = ctypes.c_uint
        ctx = ctypes.c_void_p()
        if lib.LZ4F_isError(lib.LZ4F_createDecompressionContext(ctypes.byref(ctx), 100)):
            return None
        try:
            src_buf = ctypes.create_string_buffer(raw, len(raw))
            chunk = ctypes.create_string_buffer(65536)
            offset = 0
            parts: list[bytes] = []
            while True:
                rem = ctypes.c_size_t(len(raw) - offset)
                cap = ctypes.c_size_t(len(chunk))
                rc = lib.LZ4F_decompress(
                    ctx, chunk, ctypes.byref(cap), ctypes.byref(src_buf, offset), ctypes.byref(rem), None
                )
                if lib.LZ4F_isError(rc):
                    return None
                if cap.value:
                    parts.append(chunk.raw[: cap.value])
                offset += rem.value
                if offset == len(raw) and rc == 0:
                    break
                if rem.value == 0 and cap.value == 0:
                    return None
            return b"".join(parts)
        finally:
            lib.LZ4F_freeDecompressionContext(ctx)
    except Exception:
        return None


def _try_sevenzip_compress(archive_type: str, src_path: str, dst_path: str) -> bool:
    """Compress SRC_PATH via `7zz`, `7z`, or `7za` when installed.

    Args:
        archive_type: 7-Zip `-t` type token (for example `"zstd"`).
        src_path: Input file path.
        dst_path: Output file path.

    Returns:
        `True` on success.
    """
    sevenzip = find_tool(("7zz", "7z", "7za"))
    if not sevenzip:
        return False
    _remove_quiet(dst_path)
    try:
        proc = subprocess.run(
            [sevenzip, "a", f"-t{archive_type}", "-bb0", "-bd", dst_path, src_path],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    except OSError:
        _remove_quiet(dst_path)
        return False
    if proc.returncode == 0 and is_nonempty(dst_path):
        return True
    _remove_quiet(dst_path)
    return False


def _compress_optional_python(codec: str, src_path: str, dst_path: str) -> bool:
    """Compress SRC_PATH via optional third-party modules or `ctypes`.

    Args:
        codec: Codec identifier (`zst`, `lz4`, or `br`).
        src_path: Input file path.
        dst_path: Output file path.

    Returns:
        `True` on success.
    """
    _remove_quiet(dst_path)
    try:
        with open(src_path, "rb") as src_fp:
            raw = src_fp.read()
    except OSError:
        return False

    payload: bytes | None = None
    if codec == "zst":
        try:
            mod = importlib.import_module("zstandard")
            payload = mod.ZstdCompressor(level=3).compress(raw)
        except Exception:
            payload = _compress_zstd_ctypes(raw)
    elif codec == "lz4":
        try:
            mod = importlib.import_module("lz4.frame")
            payload = mod.compress(raw)
        except Exception:
            payload = _compress_lz4_ctypes(raw)
    elif codec == "br":
        for mod_name in ("brotli", "brotlicffi"):
            try:
                payload = importlib.import_module(mod_name).compress(raw)
                break
            except Exception:
                continue

    if payload is None:
        return False
    try:
        with open(dst_path, "wb") as dst_fp:
            dst_fp.write(payload)
    except OSError:
        _remove_quiet(dst_path)
        return False
    return is_nonempty(dst_path)


def _decompress_optional_python(codec: str, src_path: str, dst_path: str) -> bool:
    """Decompress SRC_PATH via optional third-party modules or `ctypes`.

    Args:
        codec: Codec identifier (`zst`, `lz4`, or `br`).
        src_path: Input file path.
        dst_path: Output file path.

    Returns:
        `True` on success.
    """
    _remove_quiet(dst_path)
    try:
        with open(src_path, "rb") as src_fp:
            raw = src_fp.read()
    except OSError:
        return False

    payload: bytes | None = None
    if codec == "zst":
        try:
            mod = importlib.import_module("zstandard")
            payload = mod.ZstdDecompressor().stream_reader(io.BytesIO(raw)).read()
        except Exception:
            payload = _decompress_zstd_ctypes(raw)
    elif codec == "lz4":
        try:
            mod = importlib.import_module("lz4.frame")
            payload = mod.decompress(raw)
        except Exception:
            payload = _decompress_lz4_ctypes(raw)
    elif codec == "br":
        for mod_name in ("brotli", "brotlicffi"):
            try:
                payload = importlib.import_module(mod_name).decompress(raw)
                break
            except Exception:
                continue

    if payload is None:
        return False
    try:
        with open(dst_path, "wb") as dst_fp:
            dst_fp.write(payload)
    except OSError:
        _remove_quiet(dst_path)
        return False
    return os.path.isfile(dst_path)


def compress_file(codec: str, src_path: str, dst_path: str) -> bool:
    """Compress SRC_PATH to DST_PATH using the best available backend for CODEC.

    Prefers Python stdlib streaming codecs (`gz`, `bz2`, `xz`, `lzma`, and
    `compression.zstd` on Python 3.14+), then external CLI tools, 7-Zip (for
    `zst`), optional Python modules, and `ctypes` bindings.

    Args:
        codec: Codec identifier (`gz`, `bz2`, `xz`, `lzma`, `zst`, `lz4`,
            `br`, `lz`, `lzo`, `Z`).
        src_path: Source uncompressed file path.
        dst_path: Destination compressed file path.

    Returns:
        `True` when compression succeeds and DST_PATH is non-empty.
    """
    if _compress_stdlib(codec, src_path, dst_path):
        return True
    for bin_name, args in _COMPRESS_CLI.get(codec, ()):
        binary = find_tool((bin_name,))
        if binary and _run_stream_cli(binary, args, src_path, dst_path, require_nonempty=True):
            return True
    if codec == "zst" and _try_sevenzip_compress("zstd", src_path, dst_path):
        return True
    return _compress_optional_python(codec, src_path, dst_path)


def decompress_file(codec: str, src_path: str, dst_path: str) -> bool:
    """Decompress SRC_PATH to DST_PATH using the best available backend for CODEC.

    Prefers Python stdlib streaming codecs, then external CLI tools, optional
    Python modules, and `ctypes` bindings.

    Args:
        codec: Codec identifier (`gz`, `bz2`, `xz`, `lzma`, `zst`, `lz4`,
            `br`, `lz`, `lzo`, `Z`).
        src_path: Source compressed file path.
        dst_path: Destination uncompressed file path.

    Returns:
        `True` when decompression succeeds.
    """
    if _decompress_stdlib(codec, src_path, dst_path):
        return True
    for bin_name, args in _DECOMPRESS_CLI.get(codec, ()):
        binary = find_tool((bin_name,))
        if binary and _run_stream_cli(binary, args, src_path, dst_path, require_nonempty=False):
            return True
    return _decompress_optional_python(codec, src_path, dst_path)
