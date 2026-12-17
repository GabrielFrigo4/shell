# ----------------------------------------------------------------
# Module: Safe Archive Extraction with Traversal Guards
# ----------------------------------------------------------------
"""Two-pass extraction rejecting zip-slip, unsafe links, and special nodes."""

from __future__ import annotations

__lazy_modules__ = [
    "shutil",
    "subprocess",
    "tarfile",
    "tempfile",
    "zipfile",
]

import os
import re
import shutil
import stat
import subprocess
import tarfile
import tempfile
import zipfile
from pathlib import Path, PurePosixPath

import _compat

from . import formats, streams, ui

_DRIVE_RX = re.compile(r"^[A-Za-z]:")


class UnsafeArchiveError(RuntimeError):
    """Raised when an archive contains a path traversal, unsafe link, or device."""


def is_unsafe_member(member_name: str) -> bool:
    """Return whether MEMBER_NAME attempts absolute placement or `..` traversal.

    Args:
        member_name: Raw member path stored in the archive.

    Returns:
        `True` when MEMBER_NAME must be rejected.
    """
    if not member_name or "\x00" in member_name:
        return True
    norm = member_name.replace("\\", "/")
    if norm.startswith("/") or _DRIVE_RX.match(norm):
        return True
    return ".." in PurePosixPath(norm).parts


def is_unsafe_symlink(member_name: str, target: str) -> bool:
    """Return whether a symlink at MEMBER_NAME pointing to TARGET escapes root.

    Args:
        member_name: Archive-relative path of the symlink entry.
        target: Symlink target stored in the archive.

    Returns:
        `True` when TARGET is empty, absolute, drive-prefixed, or climbs above
        the extraction root.
    """
    if not target or "\x00" in target:
        return True
    norm_t = target.replace("\\", "/")
    if norm_t.startswith("/") or _DRIVE_RX.match(norm_t):
        return True
    parent_parts = PurePosixPath(member_name.replace("\\", "/")).parent.parts
    if ".." in parent_parts:
        return True
    depth = sum(1 for part in parent_parts if part not in ("", "."))
    for seg in PurePosixPath(norm_t).parts:
        if seg in ("", "."):
            continue
        if seg == "..":
            depth -= 1
            if depth < 0:
                return True
        else:
            depth += 1
    return False


def _ensure_within(
    dest_abs: Path,
    candidate: Path,
    label: str,
    *,
    allow_final_symlink: bool = False,
) -> None:
    """Verify CANDIDATE (and its parent) stays strictly inside DEST_ABS.

    Args:
        dest_abs: Resolved extraction root directory.
        candidate: Target filesystem path to check.
        label: Archive member label included in error messages.
        allow_final_symlink: When `True`, resolve only `candidate.parent`.

    Raises:
        UnsafeArchiveError: When the resolved path escapes DEST_ABS.
    """
    parent_resolved = candidate.parent.resolve()
    if not parent_resolved.is_relative_to(dest_abs):
        raise UnsafeArchiveError(f"caminho fora do destino: {label}")
    if not allow_final_symlink and not candidate.is_symlink():
        target_resolved = candidate.resolve()
        if not target_resolved.is_relative_to(dest_abs):
            raise UnsafeArchiveError(f"caminho fora do destino: {label}")


def _create_symlink(link_target: str, dest_path: Path) -> None:
    """Create a symbolic link at DEST_PATH, replacing any existing entry.

    Args:
        link_target: Raw symlink target path.
        dest_path: Destination symlink path.
    """
    if dest_path.is_symlink() or dest_path.exists():
        if dest_path.is_dir() and not dest_path.is_symlink():
            shutil.rmtree(dest_path)
        else:
            dest_path.unlink()
    try:
        os.symlink(link_target, dest_path)
    except OSError as exc:
        if os.name == "nt" and getattr(exc, "winerror", None) == 1314:
            return
        raise


def _apply_mode(path: Path, mode: int) -> None:
    """Apply permission bits MODE to PATH, ignoring platform permission errors.

    Args:
        path: Extracted file path.
        mode: POSIX permission bits (`0o777` mask).
    """
    perm = mode & 0o777
    if perm:
        try:
            os.chmod(path, perm)
        except OSError:
            pass


def extract_tar_obj(tar_obj: tarfile.TarFile, dest_root: Path) -> None:
    """Safely extract all regular entries of TAR_OBJ into DEST_ROOT.

    Performs a full validation pass over all members before creating or writing
    any file, rejecting path traversal, escaping symlinks, unsafe hardlinks,
    and character/block/FIFO special nodes.

    Args:
        tar_obj: Open `tarfile.TarFile` positioned at the start of the stream.
        dest_root: Target extraction directory.

    Raises:
        UnsafeArchiveError: When any member violates containment rules.
    """
    dest_abs = dest_root.resolve()
    dest_abs.mkdir(parents=True, exist_ok=True)
    members = tar_obj.getmembers()

    for member in members:
        if is_unsafe_member(member.name):
            raise UnsafeArchiveError(f"caminho inseguro: {member.name}")
        if member.issym() and is_unsafe_symlink(member.name, member.linkname):
            raise UnsafeArchiveError(f"symlink inseguro: {member.name} -> {member.linkname}")
        if member.islnk() and (not member.linkname or is_unsafe_member(member.linkname)):
            raise UnsafeArchiveError(f"hardlink inseguro: {member.name} -> {member.linkname}")
        if member.ischr() or member.isblk() or member.isfifo():
            raise UnsafeArchiveError(f"nó especial bloqueado: {member.name}")

    for member in members:
        rel_posix = PurePosixPath(member.name.replace("\\", "/"))
        if rel_posix == PurePosixPath("."):
            continue
        target = dest_abs / rel_posix
        if member.isdir():
            _ensure_within(dest_abs, target, member.name)
            target.mkdir(parents=True, exist_ok=True)
        elif member.issym():
            target.parent.mkdir(parents=True, exist_ok=True)
            _ensure_within(dest_abs, target, member.name, allow_final_symlink=True)
            _create_symlink(member.linkname, target)
        elif member.islnk():
            target.parent.mkdir(parents=True, exist_ok=True)
            _ensure_within(dest_abs, target, member.name, allow_final_symlink=True)
            link_src = dest_abs / PurePosixPath(member.linkname.replace("\\", "/"))
            if link_src.is_symlink() or not link_src.resolve().is_relative_to(dest_abs):
                raise UnsafeArchiveError(f"hardlink inseguro: {member.name} -> {member.linkname}")
            if target.is_symlink() or target.exists():
                target.unlink()
            os.link(link_src, target)
        elif member.isfile():
            target.parent.mkdir(parents=True, exist_ok=True)
            _ensure_within(dest_abs, target, member.name, allow_final_symlink=True)
            if target.is_symlink():
                target.unlink()
            _ensure_within(dest_abs, target, member.name)
            extracted = tar_obj.extractfile(member)
            if extracted is not None:
                with extracted, open(target, "wb") as out_fp:
                    shutil.copyfileobj(extracted, out_fp)
                _apply_mode(target, member.mode)


def extract_zip_file(src_path: str, dest_root: Path) -> None:
    """Safely extract SRC_PATH ZIP archive into DEST_ROOT using two-pass checks.

    Args:
        src_path: Path to the `.zip` archive.
        dest_root: Target extraction directory.

    Raises:
        UnsafeArchiveError: When any entry attempts traversal or escapes via symlink.
    """
    dest_abs = dest_root.resolve()
    dest_abs.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(src_path, "r") as zf:
        infos = zf.infolist()
        symlink_targets: dict[str, str] = {}
        for info in infos:
            if is_unsafe_member(info.filename):
                raise UnsafeArchiveError(f"caminho inseguro no zip: {info.filename}")
            unix_mode = (info.external_attr >> 16) & 0xFFFF
            if stat.S_ISLNK(unix_mode):
                link_target = zf.read(info.filename).decode("utf-8", errors="replace")
                if is_unsafe_symlink(info.filename, link_target):
                    raise UnsafeArchiveError(
                        f"symlink inseguro no zip: {info.filename} -> {link_target}"
                    )
                symlink_targets[info.filename] = link_target

        for info in infos:
            rel_posix = PurePosixPath(info.filename.replace("\\", "/"))
            if rel_posix == PurePosixPath("."):
                continue
            target = dest_abs / rel_posix
            unix_mode = (info.external_attr >> 16) & 0xFFFF
            if info.is_dir():
                _ensure_within(dest_abs, target, info.filename)
                target.mkdir(parents=True, exist_ok=True)
            elif info.filename in symlink_targets:
                target.parent.mkdir(parents=True, exist_ok=True)
                _ensure_within(dest_abs, target, info.filename, allow_final_symlink=True)
                _create_symlink(symlink_targets[info.filename], target)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                _ensure_within(dest_abs, target, info.filename, allow_final_symlink=True)
                if target.is_symlink():
                    target.unlink()
                _ensure_within(dest_abs, target, info.filename)
                with zf.open(info, "r") as src_fp, open(target, "wb") as dst_fp:
                    shutil.copyfileobj(src_fp, dst_fp)
                _apply_mode(target, unix_mode)


def _audit_staged_tree(stage_root: Path) -> None:
    """Verify every extracted entry inside STAGE_ROOT stays strictly contained.

    Args:
        stage_root: Temporary staging directory populated by an external CLI.

    Raises:
        UnsafeArchiveError: When an escaping symlink or special node is found.
    """
    stage_abs = stage_root.resolve()
    for cur_path, dirnames, filenames in _compat.walk_dir(stage_abs, follow_symlinks=False):
        for name in list(dirnames) + list(filenames):
            entry = cur_path / name
            rel = entry.relative_to(stage_abs).as_posix()
            st = os.lstat(entry)
            if stat.S_ISLNK(st.st_mode):
                target = os.readlink(entry)
                if is_unsafe_symlink(rel, target):
                    raise UnsafeArchiveError(f"symlink inseguro: {rel} -> {target}")
            elif stat.S_ISCHR(st.st_mode) or stat.S_ISBLK(st.st_mode) or stat.S_ISFIFO(st.st_mode):
                raise UnsafeArchiveError(f"nó especial bloqueado: {rel}")


def _merge_staged_tree(stage_root: Path, dest_root: Path) -> None:
    """Move audited entries from STAGE_ROOT into DEST_ROOT preserving symlinks.

    Args:
        stage_root: Audited temporary extraction directory.
        dest_root: Final destination directory.
    """
    dest_abs = dest_root.resolve()
    dest_abs.mkdir(parents=True, exist_ok=True)
    for cur_path, dirnames, filenames in _compat.walk_dir(stage_root, follow_symlinks=False):
        rel_dir = cur_path.relative_to(stage_root)
        out_dir = dest_abs / rel_dir
        out_dir.mkdir(parents=True, exist_ok=True)
        for dname in dirnames:
            src_d = cur_path / dname
            dst_d = out_dir / dname
            if src_d.is_symlink():
                _create_symlink(os.readlink(src_d), dst_d)
            else:
                dst_d.mkdir(parents=True, exist_ok=True)
        for fname in filenames:
            src_f = cur_path / fname
            dst_f = out_dir / fname
            if dst_f.is_symlink() or dst_f.exists():
                dst_f.unlink()
            if src_f.is_symlink():
                _create_symlink(os.readlink(src_f), dst_f)
            else:
                _compat.move_path(src_f, dst_f)


def _extract_via_cli_staged(
    commands: list[tuple[list[str], str | None]],
    dest_root: Path,
    work_dir: str,
) -> bool:
    """Run external extractor COMMANDS into an isolated staging directory.

    Args:
        commands: Sequence of `(argv, cwd)` pairs where `{stage}` placeholders
            are replaced with the fresh staging directory path.
        dest_root: Final destination directory.
        work_dir: Parent scratch directory.

    Returns:
        `True` when a command succeeds and passes `_audit_staged_tree`.

    Raises:
        UnsafeArchiveError: Propagated without retrying fallback tools.
    """
    for idx, (template, cwd_tpl) in enumerate(commands):
        stage_dir = Path(work_dir) / f"stage_{idx}"
        stage_dir.mkdir(parents=True, exist_ok=True)
        stage_str = str(stage_dir)
        argv = [tok.replace("{stage}", stage_str) for tok in template]
        cwd = cwd_tpl.replace("{stage}", stage_str) if cwd_tpl else None
        try:
            proc = subprocess.run(
                argv,
                cwd=cwd,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
        except OSError:
            continue
        if proc.returncode == 0:
            _audit_staged_tree(stage_dir)
            _merge_staged_tree(stage_dir, dest_root)
            return True
    return False


def _cli_commands_for(kind: str, src_abs: str) -> list[tuple[list[str], str | None]]:
    """Build ordered external extraction commands for KIND using absolute SRC_ABS.

    Args:
        kind: Format identifier (`zip`, `7z`, `rar`, `deb`, or `ar`).
        src_abs: Absolute path to the source archive.

    Returns:
        List of `(argv_template, cwd_template)` tuples.
    """
    cmds: list[tuple[list[str], str | None]] = []
    sevenzip = streams.find_tool(("7zz", "7z", "7za"))
    tar_bin = streams.find_tool(("bsdtar", "tar"))
    has_bsdtar = bool(tar_bin and streams.is_bsdtar(tar_bin))

    if kind == "zip":
        if has_bsdtar and tar_bin:
            cmds.append(([tar_bin, "-xf", src_abs, "-C", "{stage}"], None))
        if sevenzip:
            cmds.append(([sevenzip, "x", "-y", "-o{stage}", src_abs], None))
        unzip_bin = streams.find_tool(("unzip",))
        if unzip_bin:
            cmds.append(([unzip_bin, "-oq", src_abs, "-d", "{stage}"], None))
    elif kind == "7z":
        if sevenzip:
            cmds.append(([sevenzip, "x", "-y", "-o{stage}", src_abs], None))
        if has_bsdtar and tar_bin:
            cmds.append(([tar_bin, "-xf", src_abs, "-C", "{stage}"], None))
    elif kind == "rar":
        unrar = streams.find_tool(("unrar",))
        if unrar:
            cmds.append(([unrar, "x", "-o+", src_abs, "{stage}" + os.sep], None))
        if sevenzip:
            cmds.append(([sevenzip, "x", "-y", "-o{stage}", src_abs], None))
        if has_bsdtar and tar_bin:
            cmds.append(([tar_bin, "-xf", src_abs, "-C", "{stage}"], None))
    elif kind == "deb":
        dpkg = streams.find_tool(("dpkg-deb",))
        if dpkg:
            cmds.append(([dpkg, "-x", src_abs, "{stage}"], None))
        ar_bin = streams.find_tool(("ar",))
        if ar_bin:
            cmds.append(([ar_bin, "x", src_abs], "{stage}"))
    elif kind == "ar":
        ar_bin = streams.find_tool(("ar",))
        if ar_bin:
            cmds.append(([ar_bin, "x", src_abs], "{stage}"))
    return cmds


def extract_single(src_path: str, dest_dir: Path, quiet: bool) -> bool:
    """Extract a single archive or compressed stream SRC_PATH into DEST_DIR.

    Args:
        src_path: User-supplied path to the archive file.
        dest_dir: Destination directory path.
        quiet: When `True`, suppress the success message.

    Returns:
        `True` on success, `False` on error or security rejection.
    """
    if not os.path.isfile(src_path):
        ui.err(f"Arquivo '{src_path}' não encontrado.")
        return False

    src_abs = os.path.abspath(src_path)
    detected = formats.detect_extract_kind(src_abs)
    if detected is None:
        ui.err(f"Formato não suportado para extração: '{src_path}'")
        return False
    kind, suffix = detected

    with tempfile.TemporaryDirectory(prefix="extar_") as work_dir:
        try:
            ok = False
            if kind == "zip":
                try:
                    extract_zip_file(src_abs, dest_dir)
                    ok = True
                except NotImplementedError:
                    ok = _extract_via_cli_staged(
                        _cli_commands_for("zip", src_abs), dest_dir, work_dir
                    )
                except (zipfile.BadZipFile, OSError):
                    ok = False
            elif kind == "tar":
                with tarfile.open(src_abs, "r:") as tf:
                    extract_tar_obj(tf, dest_dir)
                ok = True
            elif kind.startswith("tar:"):
                codec = kind.split(":", 1)[1]
                if codec in ("gz", "bz2", "xz") or (
                    codec == "zst" and _compat.HAS_TARFILE_ZSTD
                ):
                    with tarfile.open(src_abs, f"r:{codec}") as tf:
                        extract_tar_obj(tf, dest_dir)
                    ok = True
                else:
                    tmp_tar = os.path.join(work_dir, "payload.tar")
                    if streams.decompress_file(codec, src_abs, tmp_tar):
                        with tarfile.open(tmp_tar, "r:") as tf:
                            extract_tar_obj(tf, dest_dir)
                        ok = True
            elif kind.startswith("stream:"):
                codec = kind.split(":", 1)[1]
                base = os.path.basename(src_abs)
                stem = base[: -len(suffix)]
                if not stem or stem in (".", "..") or is_unsafe_member(stem):
                    raise UnsafeArchiveError(f"nome de saída inválido: {stem!r}")
                tmp_out = os.path.join(work_dir, "stream.out")
                if streams.decompress_file(codec, src_abs, tmp_out):
                    dest_dir.mkdir(parents=True, exist_ok=True)
                    _compat.move_path(tmp_out, dest_dir / stem)
                    ok = True
            else:
                ok = _extract_via_cli_staged(
                    _cli_commands_for(kind, src_abs), dest_dir, work_dir
                )
        except UnsafeArchiveError as exc:
            ui.err(f"Extração bloqueada por segurança em '{src_path}': {exc}")
            return False
        except (tarfile.TarError, zipfile.BadZipFile, OSError, EOFError):
            ok = False

    if not ok:
        ui.err(
            f"Falha ao extrair '{src_path}' "
            "(ferramenta compatível indisponível ou arquivo corrompido)."
        )
        return False

    if not quiet:
        ui.ok(f"Extraído com sucesso: {src_path} -> {dest_dir}")
    return True
