# ----------------------------------------------------------------
# Module: Deterministic Archive Packing & Atomic Output
# ----------------------------------------------------------------
"""ZIP and PAX TAR archive builders with external codec fallback and atomic writes."""

from __future__ import annotations

__lazy_modules__ = [
    "shutil",
    "subprocess",
    "tarfile",
    "tempfile",
    "zipfile",
]

import os
import shutil
import stat
import subprocess
import tarfile
import tempfile
import time
import zipfile
from typing import TYPE_CHECKING

import _compat

from . import formats, streams

if TYPE_CHECKING:
    from collections.abc import Mapping, Sequence

_MIN_ZIP_EPOCH = 315532800

_TAR_NATIVE_FLAGS: Mapping[str, str] = _compat.frozen_mapping(
    {
        "tzst": "--zstd",
        "tlz4": "--lz4",
        "tlz": "--lzip",
        "tlzma": "--lzma",
        "tlzo": "--lzop",
        "tZ": "-Z",
    }
)


def _unlink_quiet(path: str) -> None:
    """Remove PATH if it exists without raising OS errors.

    Args:
        path: File path to unlink.
    """
    try:
        if os.path.lexists(path):
            os.unlink(path)
    except OSError:
        pass


def pack_zip(target_parent: str, entries: Sequence[str], output_file: str) -> bool:
    """Create a deterministic UTF-8 ZIP archive from ENTRIES under TARGET_PARENT.

    Preserves Unix mode bits and symbolic links (stored verbatim with `ZIP_STORED`),
    clamps timestamps to the 1980 DOS epoch, sets the UTF-8 filename flag (`0x800`),
    and streams regular files without buffering them entirely in memory.

    Args:
        target_parent: Base directory from which ENTRIES are resolved.
        entries: Ordered archive-relative POSIX member paths.
        output_file: Destination `.zip` file path.

    Returns:
        `True` when OUTPUT_FILE is created and non-empty.
    """
    _unlink_quiet(output_file)
    try:
        with zipfile.ZipFile(
            output_file, "w", compression=zipfile.ZIP_DEFLATED, allowZip64=True
        ) as archive:
            for rel_path in entries:
                norm_rel = rel_path.replace("\\", "/")
                full_path = os.path.join(target_parent, *norm_rel.split("/"))
                st = os.lstat(full_path)
                mtime = time.localtime(max(st.st_mtime, _MIN_ZIP_EPOCH))[:6]
                info = zipfile.ZipInfo(filename=norm_rel, date_time=mtime)
                info.create_system = 3
                info.flag_bits |= 0x800
                info.external_attr = (st.st_mode & 0xFFFF) << 16
                if stat.S_ISLNK(st.st_mode):
                    info.compress_type = zipfile.ZIP_STORED
                    archive.writestr(info, os.readlink(full_path).encode("utf-8"))
                else:
                    info.compress_type = zipfile.ZIP_DEFLATED
                    use_zip64 = st.st_size >= zipfile.ZIP64_LIMIT
                    with (
                        open(full_path, "rb") as src_fp,
                        archive.open(info, "w", force_zip64=use_zip64) as dst_fp,
                    ):
                        shutil.copyfileobj(src_fp, dst_fp)
    except Exception:
        _unlink_quiet(output_file)
        return False
    return streams.is_nonempty(output_file)


def pack_tar(
    target_parent: str,
    entries: Sequence[str],
    output_file: str,
    mode: str = "w",
) -> bool:
    """Create a PAX-format TAR archive (optionally compressed) via Python stdlib.

    Args:
        target_parent: Base directory from which ENTRIES are resolved.
        entries: Ordered archive-relative POSIX member paths.
        output_file: Destination archive file path.
        mode: `tarfile.open` write mode (`"w"`, `"w:gz"`, `"w:bz2"`, `"w:xz"`, or `"w:zst"`).

    Returns:
        `True` when OUTPUT_FILE is created and non-empty.
    """
    _unlink_quiet(output_file)
    try:
        with tarfile.open(output_file, mode, format=tarfile.PAX_FORMAT) as archive:
            for rel_path in entries:
                norm_rel = rel_path.replace("\\", "/")
                full_path = os.path.join(target_parent, *norm_rel.split("/"))
                archive.add(full_path, arcname=norm_rel, recursive=False)
    except Exception:
        _unlink_quiet(output_file)
        return False
    return streams.is_nonempty(output_file)


def _try_tar_native(
    target_parent: str,
    entries: Sequence[str],
    work_dir: str,
    output_file: str,
    flag: str,
) -> bool:
    """Fallback to external `bsdtar`/`gtar`/`tar` with a native compression flag.

    Args:
        target_parent: Working directory passed as `cwd`.
        entries: Ordered archive-relative POSIX paths.
        work_dir: Temporary directory for the file list.
        output_file: Destination archive path.
        flag: Compression flag such as `"--zstd"` or `"-Z"`.

    Returns:
        `True` on success.
    """
    list_path = os.path.join(work_dir, "files.list")
    with open(list_path, "w", encoding="utf-8", newline="\n") as handle:
        for entry in entries:
            handle.write(f"{entry}\n")

    invocations: list[list[str]] = []
    bsdtar = streams.find_tool(("bsdtar",))
    if bsdtar:
        invocations.append([bsdtar, flag, "-n", "-T", list_path, "-cf", output_file])
    tar_bin = streams.find_tool(("gtar", "tar"))
    if tar_bin:
        invocations.extend(
            [
                [
                    tar_bin,
                    flag,
                    "--no-recursion",
                    "--verbatim-files-from",
                    "-T",
                    list_path,
                    "-cf",
                    output_file,
                ],
                [tar_bin, flag, "-n", "-T", list_path, "-cf", output_file],
                [tar_bin, flag, "-I", list_path, "-cf", output_file],
            ]
        )

    for cmd in invocations:
        _unlink_quiet(output_file)
        try:
            proc = subprocess.run(
                cmd,
                cwd=target_parent,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
        except OSError:
            continue
        if proc.returncode == 0 and streams.is_nonempty(output_file):
            return True
    _unlink_quiet(output_file)
    return False


def pack_archive(
    fmt: str,
    target_parent: str,
    entries: Sequence[str],
    work_dir: str,
    output_file: str,
) -> bool:
    """Pack ENTRIES into OUTPUT_FILE using the canonical format FMT.

    Args:
        fmt: Canonical format identifier from `formats.FORMATS`.
        target_parent: Base directory from which ENTRIES are resolved.
        entries: Ordered archive-relative POSIX paths.
        work_dir: Temporary scratch directory for intermediate tar payloads.
        output_file: Destination archive file path.

    Returns:
        `True` when OUTPUT_FILE is created and non-empty.
    """
    if fmt == "zip":
        return pack_zip(target_parent, entries, output_file)
    if fmt == "tar":
        return pack_tar(target_parent, entries, output_file, mode="w")
    if fmt in ("tgz", "tbz2", "txz"):
        codec = formats.FORMAT_TO_CODEC[fmt]
        return pack_tar(target_parent, entries, output_file, mode=f"w:{codec}")
    if fmt == "tzst" and _compat.HAS_TARFILE_ZSTD:
        if pack_tar(target_parent, entries, output_file, mode="w:zst"):
            return True

    codec = formats.FORMAT_TO_CODEC.get(fmt)
    if codec is None:
        return False
    payload_tar = os.path.join(work_dir, "payload.tar")
    if pack_tar(target_parent, entries, payload_tar, mode="w"):
        if streams.compress_file(codec, payload_tar, output_file):
            return True
    flag = _TAR_NATIVE_FLAGS.get(fmt)
    if flag:
        return _try_tar_native(target_parent, entries, work_dir, output_file, flag)
    return False


def move_atomic(src_path: str, dst_path: str) -> None:
    """Move SRC_PATH to DST_PATH atomically, supporting cross-filesystem copies.

    Args:
        src_path: Completed temporary archive path.
        dst_path: Final destination path.

    Raises:
        OSError: When the destination cannot be written.
    """
    dst_dir = os.path.dirname(dst_path) or "."
    os.makedirs(dst_dir, exist_ok=True)
    try:
        os.replace(src_path, dst_path)
        return
    except OSError:
        pass

    fd, tmp_dst = tempfile.mkstemp(prefix=".mkar_tmp_", dir=dst_dir)
    os.close(fd)
    try:
        _compat.copy_file(src_path, tmp_dst)
        os.replace(tmp_dst, dst_path)
        _unlink_quiet(src_path)
    except Exception:
        _unlink_quiet(tmp_dst)
        raise
