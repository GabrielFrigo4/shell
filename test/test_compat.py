# ----------------------------------------------------------------
# Test: Offline Suite for Python Runtime Capability Dispatch
# ----------------------------------------------------------------
"""Unit tests covering both native fast paths and fallbacks in `library/_compat.py`."""

from __future__ import annotations

import io
import os
import stat
import sys
import tarfile
import tempfile
import types
import unittest
from collections.abc import Mapping
from pathlib import Path
from unittest import mock

_SHELL_ROOT = Path(__file__).resolve().parent.parent
_LIBRARY_DIR = _SHELL_ROOT / "library"
_FUNCTIONS_DIR = _LIBRARY_DIR / "functions"
for _entry in (str(_LIBRARY_DIR), str(_FUNCTIONS_DIR)):
    if _entry not in sys.path:
        sys.path.insert(0, _entry)

import _compat  # noqa: E402
from _archive import collect, extract, formats, pack, streams  # noqa: E402


class _FakeFrozenDict(dict):
    """Minimal mapping stub simulating Python 3.15 `builtins.frozendict`."""


class TestCompatHelpers(unittest.TestCase):
    """Verify fast-path and fallback behavior for every `_compat` helper."""

    def test_capabilities_snapshot_reflects_flags(self) -> None:
        """Confirm `capabilities()` exposes all expected keys and mirrors overrides."""
        expected_keys = {
            "zstd",
            "tarfile_zstd",
            "data_filter",
            "isjunction",
            "process_cpu_count",
            "path_copy",
            "path_move",
            "path_walk",
            "frozendict",
            "lazy_imports",
        }
        snap = _compat.capabilities()
        self.assertIsInstance(snap, Mapping)
        self.assertEqual(set(snap.keys()), expected_keys)
        self.assertTrue(all(isinstance(val, bool) for val in snap.values()))
        with mock.patch.object(_compat, "HAS_ZSTD", True), mock.patch.object(
            _compat, "HAS_FROZENDICT", False
        ):
            updated = _compat.capabilities()
            self.assertTrue(updated["zstd"])
            self.assertFalse(updated["frozendict"])

    def test_configure_utf8_stdio_reconfigures_and_tolerates_plain_streams(self) -> None:
        """Confirm UTF-8 reconfiguration applies and ignores non-reconfigurable objects."""
        raw = io.BytesIO()
        stream = io.TextIOWrapper(raw, encoding="ascii")
        plain = io.StringIO()
        broken = mock.Mock()
        broken.reconfigure.side_effect = OSError("not supported")
        _compat.configure_utf8_stdio((stream, plain, broken, None))
        self.assertEqual(stream.encoding.lower(), "utf-8")
        stream.write("ação")
        stream.flush()
        self.assertEqual(raw.getvalue().decode("utf-8"), "ação")

    def test_configure_lazy_imports_dispatch_and_validation(self) -> None:
        """Confirm `configure_lazy_imports` validates mode and delegates when available."""
        with self.assertRaises(ValueError):
            _compat.configure_lazy_imports("none")
        with mock.patch.object(_compat, "HAS_LAZY_IMPORTS", False):
            self.assertFalse(_compat.configure_lazy_imports("all"))
        fake_setter = mock.Mock()
        with (
            mock.patch.object(_compat, "HAS_LAZY_IMPORTS", True),
            mock.patch.object(sys, "set_lazy_imports", fake_setter, create=True),
        ):
            self.assertTrue(_compat.configure_lazy_imports("all"))
            self.assertTrue(_compat.configure_lazy_imports("normal"))
        self.assertEqual(fake_setter.call_args_list, [mock.call("all"), mock.call("normal")])

    def test_open_zstd_fast_path_and_unavailable(self) -> None:
        """Confirm `open_zstd` forwards `level` only when provided and fails when absent."""
        with mock.patch.object(_compat, "HAS_ZSTD", False):
            with self.assertRaises(ModuleNotFoundError):
                _compat.open_zstd("sample.zst", "rb")
        fake_mod = types.SimpleNamespace(open=mock.Mock(return_value="HANDLE"))
        with (
            mock.patch.object(_compat, "HAS_ZSTD", True),
            mock.patch.object(_compat, "_ZSTD_MODULE", fake_mod),
        ):
            self.assertEqual(_compat.open_zstd("in.zst", "rb"), "HANDLE")
            self.assertEqual(_compat.open_zstd("out.zst", "wb", level=3), "HANDLE")
        self.assertEqual(
            fake_mod.open.call_args_list,
            [mock.call("in.zst", "rb"), mock.call("out.zst", "wb", level=3)],
        )

    def test_safe_tar_filter_fast_and_fallback(self) -> None:
        """Confirm `safe_tar_filter` returns callable only when `HAS_DATA_FILTER` is true."""
        with mock.patch.object(_compat, "HAS_DATA_FILTER", False):
            self.assertIsNone(_compat.safe_tar_filter())
        sentinel_fn = mock.Mock()
        with (
            mock.patch.object(_compat, "HAS_DATA_FILTER", True),
            mock.patch.object(tarfile, "data_filter", sentinel_fn, create=True),
        ):
            self.assertIs(_compat.safe_tar_filter(), sentinel_fn)

    def test_is_junction_native_and_windows_fallback(self) -> None:
        """Confirm `is_junction` handles native 3.12+, POSIX fallback, and Windows lstat."""
        fake_isj = mock.Mock(return_value=True)
        with (
            mock.patch.object(_compat, "HAS_ISJUNCTION", True),
            mock.patch.object(os.path, "isjunction", fake_isj, create=True),
        ):
            self.assertTrue(_compat.is_junction("/tmp/junc"))
            fake_isj.assert_called_once_with("/tmp/junc")

        with (
            mock.patch.object(_compat, "HAS_ISJUNCTION", False),
            mock.patch.object(os, "name", "posix"),
        ):
            self.assertFalse(_compat.is_junction("/tmp/regular"))

        junc_stat = types.SimpleNamespace(
            st_mode=stat.S_IFDIR,
            st_file_attributes=0x400,
            st_reparse_tag=0xA0000003,
        )
        other_reparse = types.SimpleNamespace(
            st_mode=stat.S_IFDIR,
            st_file_attributes=0x400,
            st_reparse_tag=0xA000000C,
        )
        with (
            mock.patch.object(_compat, "HAS_ISJUNCTION", False),
            mock.patch.object(os, "name", "nt"),
            mock.patch.object(os, "lstat", return_value=junc_stat),
        ):
            self.assertTrue(_compat.is_junction("C:\\junc"))
            self.assertTrue(collect._is_reparse_or_symlink("C:\\junc"))
        with (
            mock.patch.object(_compat, "HAS_ISJUNCTION", False),
            mock.patch.object(os, "name", "nt"),
            mock.patch.object(os, "lstat", return_value=other_reparse),
        ):
            self.assertFalse(_compat.is_junction("C:\\symlink"))

    def test_process_cpu_count_cascade(self) -> None:
        """Confirm `process_cpu_count` uses native helper, affinity, then `cpu_count`."""
        with (
            mock.patch.object(_compat, "HAS_PROCESS_CPU_COUNT", True),
            mock.patch.object(os, "process_cpu_count", return_value=6, create=True),
        ):
            self.assertEqual(_compat.process_cpu_count(), 6)

        with (
            mock.patch.object(_compat, "HAS_PROCESS_CPU_COUNT", False),
            mock.patch.object(os, "sched_getaffinity", return_value={0, 1, 2}, create=True),
        ):
            self.assertEqual(_compat.process_cpu_count(), 3)

        with (
            mock.patch.object(_compat, "HAS_PROCESS_CPU_COUNT", False),
            mock.patch.object(os, "sched_getaffinity", side_effect=OSError("n/a"), create=True),
            mock.patch.object(os, "cpu_count", return_value=8),
        ):
            self.assertEqual(_compat.process_cpu_count(), 8)

    def test_frozen_mapping_fallback_and_native(self) -> None:
        """Confirm `frozen_mapping` returns immutable `MappingProxyType` or `frozendict`."""
        with mock.patch.object(_compat, "HAS_FROZENDICT", False):
            proxy = _compat.frozen_mapping({"a": 1})
            self.assertIsInstance(proxy, types.MappingProxyType)
            self.assertEqual(proxy["a"], 1)
            with self.assertRaises(TypeError):
                proxy["a"] = 2

        with (
            mock.patch.object(_compat, "HAS_FROZENDICT", True),
            mock.patch.object(_compat, "_FROZENDICT", _FakeFrozenDict),
        ):
            frozen = _compat.frozen_mapping([("k", "v")])
            self.assertIsInstance(frozen, _FakeFrozenDict)
            self.assertEqual(frozen["k"], "v")

        self.assertIsInstance(formats.FORMAT_TO_CODEC, Mapping)
        self.assertIsInstance(pack._TAR_NATIVE_FLAGS, Mapping)
        self.assertIsInstance(streams._COMPRESS_CLI, Mapping)

    def test_copy_file_and_move_path_fallback_and_native(self) -> None:
        """Confirm `copy_file` and `move_path` work in both fallback and native branches."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            src = root / "src.txt"
            dst = root / "dst.txt"
            moved = root / "moved.txt"
            src.write_text("payload", encoding="utf-8")

            with mock.patch.object(_compat, "HAS_PATH_COPY", False):
                out = _compat.copy_file(src, dst)
                self.assertEqual(out, dst)
                self.assertEqual(dst.read_text(encoding="utf-8"), "payload")

            moved.write_text("stale", encoding="utf-8")
            with mock.patch.object(_compat, "HAS_PATH_MOVE", False):
                out_move = _compat.move_path(dst, moved)
                self.assertEqual(out_move, moved)
                self.assertFalse(dst.exists())
                self.assertEqual(moved.read_text(encoding="utf-8"), "payload")

            native_copy = mock.Mock(return_value=dst)
            native_move = mock.Mock(return_value=src)
            with (
                mock.patch.object(_compat, "HAS_PATH_COPY", True),
                mock.patch.object(Path, "copy", native_copy, create=True),
            ):
                self.assertEqual(_compat.copy_file(src, dst), dst)
                native_copy.assert_called_once_with(dst, follow_symlinks=True)
            with (
                mock.patch.object(_compat, "HAS_PATH_MOVE", True),
                mock.patch.object(Path, "move", native_move, create=True),
            ):
                self.assertEqual(_compat.move_path(moved, src), src)
                self.assertFalse(src.exists())
                native_move.assert_called_once_with(src)

    def test_walk_dir_fallback_and_native(self) -> None:
        """Confirm `walk_dir` yields `(Path, dirs, files)` in both modes."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            sub = root / "sub"
            sub.mkdir()
            (sub / "a.txt").write_text("x", encoding="utf-8")

            with mock.patch.object(_compat, "HAS_PATH_WALK", False):
                rows = list(_compat.walk_dir(root))
            self.assertEqual(len(rows), 2)
            self.assertIsInstance(rows[0][0], Path)
            self.assertEqual(rows[0][1], ["sub"])
            self.assertEqual(rows[1][2], ["a.txt"])

            fake_rows = [(root, ["sub"], []), (sub, [], ["a.txt"])]
            fake_walk = mock.Mock(return_value=iter(fake_rows))
            with (
                mock.patch.object(_compat, "HAS_PATH_WALK", True),
                mock.patch.object(Path, "walk", fake_walk, create=True),
            ):
                self.assertEqual(list(_compat.walk_dir(root)), fake_rows)
                fake_walk.assert_called_once_with(
                    top_down=True, on_error=None, follow_symlinks=False
                )


class TestArchiveZstdDispatch(unittest.TestCase):
    """Verify `_archive` dispatches `tzst` directly via `tarfile` when supported."""

    def test_pack_tzst_direct_skips_payload_tar(self) -> None:
        """Confirm `pack_archive('tzst')` uses `w:zst` directly without `payload.tar`."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            proj = root / "proj"
            proj.mkdir()
            (proj / "hello.txt").write_text("hi", encoding="utf-8")
            work = root / "work"
            work.mkdir()
            out = root / "out.tar.zst"

            def _fake_pack_tar(parent: str, entries: list[str], output: str, mode: str = "w") -> bool:
                self.assertEqual(mode, "w:zst")
                Path(output).write_bytes(b"ZSTD_TAR")
                return True

            with (
                mock.patch.object(_compat, "HAS_TARFILE_ZSTD", True),
                mock.patch.object(pack, "pack_tar", side_effect=_fake_pack_tar) as spy_tar,
                mock.patch.object(streams, "compress_file") as spy_comp,
            ):
                ok = pack.pack_archive("tzst", str(root), ["proj/hello.txt"], str(work), str(out))

            self.assertTrue(ok)
            spy_tar.assert_called_once()
            spy_comp.assert_not_called()
            self.assertFalse((work / "payload.tar").exists())

    def test_pack_tzst_fallback_uses_payload_tar(self) -> None:
        """Confirm `pack_archive('tzst')` stages `payload.tar` when `HAS_TARFILE_ZSTD` is false."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            proj = root / "proj"
            proj.mkdir()
            (proj / "hello.txt").write_text("hi", encoding="utf-8")
            work = root / "work"
            work.mkdir()
            out = root / "out.tar.zst"

            def _fake_compress(codec: str, src: str, dst: str) -> bool:
                self.assertEqual(codec, "zst")
                self.assertTrue(Path(src).is_file())
                Path(dst).write_bytes(b"COMPRESSED")
                return True

            with (
                mock.patch.object(_compat, "HAS_TARFILE_ZSTD", False),
                mock.patch.object(streams, "compress_file", side_effect=_fake_compress) as spy_comp,
            ):
                ok = pack.pack_archive("tzst", str(root), ["proj/hello.txt"], str(work), str(out))

            self.assertTrue(ok)
            spy_comp.assert_called_once()
            self.assertTrue((work / "payload.tar").is_file())

    def test_extract_tzst_direct_uses_r_zst_and_audits(self) -> None:
        """Confirm `extract_single` opens `.tar.zst` with `r:zst` directly when supported."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            sample_tar = root / "raw.tar"
            payload = root / "hello.txt"
            payload.write_text("ok", encoding="utf-8")
            with tarfile.open(sample_tar, "w") as tf:
                tf.add(payload, arcname="proj/hello.txt")

            archive_zst = root / "sample.tar.zst"
            archive_zst.write_bytes(sample_tar.read_bytes())
            dest = root / "dest"

            real_open = tarfile.open

            def _fake_open(name: str, mode: str = "r", *args: object, **kwargs: object) -> tarfile.TarFile:
                self.assertEqual(mode, "r:zst")
                return real_open(sample_tar, "r:")

            with (
                mock.patch.object(_compat, "HAS_TARFILE_ZSTD", True),
                mock.patch.object(tarfile, "open", side_effect=_fake_open),
                mock.patch.object(streams, "decompress_file") as spy_dec,
            ):
                ok = extract.extract_single(str(archive_zst), dest, quiet=True)

            self.assertTrue(ok)
            spy_dec.assert_not_called()
            self.assertEqual((dest / "proj" / "hello.txt").read_text(encoding="utf-8"), "ok")


if __name__ == "__main__":
    unittest.main()
