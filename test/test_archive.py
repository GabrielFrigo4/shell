# ----------------------------------------------------------------
# Test: Offline Unit & Security Suite for Archive Engine
# ----------------------------------------------------------------
"""Offline unittest suite for `library/functions/_archive` and wrappers."""

from __future__ import annotations

import io
import os
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import unittest
import zipfile
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

_SHELL_ROOT = Path(__file__).resolve().parent.parent
_FUNCTIONS_DIR = _SHELL_ROOT / "library" / "functions"
if str(_FUNCTIONS_DIR) not in sys.path:
    sys.path.insert(0, str(_FUNCTIONS_DIR))

from _archive import cli, collect, extract, filters, formats, ui  # noqa: E402


def _run_cli(argv: list[str], cwd: Path | None = None, env: dict[str, str] | None = None) -> tuple[int, str, str]:
    """Execute `_archive.cli.main` capturing stdout, stderr, and exit code.

    Args:
        argv: CLI arguments passed to `cli.main`.
        cwd: Optional working directory for the duration of the call.
        env: Optional environment overrides applied with `mock.patch.dict`.

    Returns:
        Tuple `(exit_code, stdout_text, stderr_text)`.
    """
    out_buf = io.StringIO()
    err_buf = io.StringIO()
    saved_cwd = os.getcwd()
    try:
        if cwd is not None:
            os.chdir(cwd)
        if env is not None:
            with mock.patch.dict(os.environ, env, clear=False):
                with redirect_stdout(out_buf), redirect_stderr(err_buf):
                    rc = cli.main(argv)
        else:
            with redirect_stdout(out_buf), redirect_stderr(err_buf):
                rc = cli.main(argv)
        return (rc, out_buf.getvalue(), err_buf.getvalue())
    finally:
        os.chdir(saved_cwd)


class TestFormats(unittest.TestCase):
    """Verify canonical format normalization, extensions, and suffix detection."""

    def test_all_twelve_formats_and_extensions(self) -> None:
        """Confirm all 12 canonical formats normalize and map to expected extensions."""
        expected = {
            "zip": ".zip",
            "tar": ".tar",
            "tgz": ".tar.gz",
            "txz": ".tar.xz",
            "tbz2": ".tar.bz2",
            "tzst": ".tar.zst",
            "tlz4": ".tar.lz4",
            "tbr": ".tar.br",
            "tlz": ".tar.lz",
            "tlzma": ".tar.lzma",
            "tlzo": ".tar.lzo",
            "tZ": ".tar.Z",
        }
        self.assertEqual(len(formats.FORMATS), 12)
        for fmt, ext in expected.items():
            self.assertEqual(formats.normalize_format(fmt), fmt)
            self.assertEqual(formats.format_extension(fmt), ext)
            self.assertEqual(formats.infer_format_from_path(f"pkg{ext}"), fmt)

    def test_aliases_and_case_sensitivity(self) -> None:
        """Confirm format aliases normalize cleanly and reject unknown values."""
        cases = {
            ".zip": "zip",
            "ZIP": "zip",
            "tar.gz": "tgz",
            "gzip": "tgz",
            "tar.xz": "txz",
            "bzip2": "tbz2",
            "zstd": "tzst",
            "lz4": "tlz4",
            "brotli": "tbr",
            "lzip": "tlz",
            "lzma": "tlzma",
            "lzop": "tlzo",
            "tz": "tZ",
            "Z": "tZ",
            "compress": "tZ",
        }
        for raw, canonical in cases.items():
            self.assertEqual(formats.normalize_format(raw), canonical, raw)
        self.assertIsNone(formats.normalize_format("unknown_fmt"))
        self.assertIsNone(formats.format_extension("unknown_fmt"))

    def test_detect_extract_kind(self) -> None:
        """Confirm compound tar archives, single streams, and external archives."""
        expected = {
            "a.zip": "zip",
            "a.tar": "tar",
            "a.tar.gz": "tar:gz",
            "a.tgz": "tar:gz",
            "a.tar.bz2": "tar:bz2",
            "a.tbz2": "tar:bz2",
            "a.tar.xz": "tar:xz",
            "a.txz": "tar:xz",
            "a.tar.zst": "tar:zst",
            "a.tzst": "tar:zst",
            "a.tar.lz4": "tar:lz4",
            "a.tlz4": "tar:lz4",
            "a.tar.br": "tar:br",
            "a.tbr": "tar:br",
            "a.tar.lz": "tar:lz",
            "a.tlz": "tar:lz",
            "a.tar.lzma": "tar:lzma",
            "a.tar.lzo": "tar:lzo",
            "a.tar.Z": "tar:Z",
            "a.gz": "stream:gz",
            "a.bz2": "stream:bz2",
            "a.xz": "stream:xz",
            "a.zst": "stream:zst",
            "a.lz4": "stream:lz4",
            "a.br": "stream:br",
            "a.lz": "stream:lz",
            "a.lzma": "stream:lzma",
            "a.lzo": "stream:lzo",
            "a.Z": "stream:Z",
            "a.7z": "7z",
            "a.rar": "rar",
            "a.deb": "deb",
            "a.ar": "ar",
            "a.a": "ar",
        }
        for name, kind in expected.items():
            detected = formats.detect_extract_kind(name)
            self.assertIsNotNone(detected, name)
            self.assertEqual(detected[0], kind, name)


class TestSizesAndFilters(unittest.TestCase):
    """Verify size parsing, classification profiles, and Pareto budget checks."""

    def test_parse_size_and_invalid(self) -> None:
        """Confirm byte suffix parsing and rejection of malformed inputs."""
        self.assertEqual(filters.parse_size("512"), 512)
        self.assertEqual(filters.parse_size("2K"), 2048)
        self.assertEqual(filters.parse_size("1M"), 1024 * 1024)
        self.assertEqual(filters.parse_size("1G"), 1024**3)
        with self.assertRaises(filters.InvalidSizeError):
            filters.parse_size("abc")
        with self.assertRaises(filters.InvalidSizeError):
            filters.parse_size("-5K")

    def test_profiles_mkar_env_and_budget_codes(self) -> None:
        """Confirm profiles, MKAR_PROFILE, exit 2 invalid size, and exit 3 budget."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "proj"
            root.mkdir()
            (root / "main.py").write_text("print('ok')\n", encoding="utf-8")
            (root / "notes.log").write_text("line\n", encoding="utf-8")
            (root / "blob.bin").write_bytes(b"\x7fELF\x02\x01\x01\x00" + b"\x00" * 512)
            (root / "big.txt").write_text("x" * 16000, encoding="utf-8")

            rc, out, _ = _run_cli(["make", "-f", "zip", "-n", "-q", str(root)], env={"MKAR_PROFILE": "code"})
            self.assertEqual(rc, 0)
            self.assertIn("proj/main.py", out)
            self.assertNotIn("blob.bin", out)
            self.assertNotIn("notes.log", out)

            rc_bad, _, _ = _run_cli(["make", "-f", "zip", "-n", "-q", "-S", "nope", str(root)])
            self.assertEqual(rc_bad, 2)

            rc_bud, _, err_bud = _run_cli(["make", "-f", "zip", "-n", "-q", "-B", "2K", str(root)])
            self.assertEqual(rc_bud, 3)
            self.assertIn("big.txt", err_bud)

            rc_fit, out_fit, _ = _run_cli(
                ["make", "-f", "zip", "-n", "-q", "-p", "code", "-B", "2K", "--fit", str(root)]
            )
            self.assertEqual(rc_fit, 0)
            self.assertIn("proj/main.py", out_fit)
            self.assertNotIn("big.txt", out_fit)


class TestPackExtractRoundTrip(unittest.TestCase):
    """Verify stdlib archive round-trips, metadata, UTF-8, symlinks, and streams."""

    def test_zip_metadata_and_stdlib_formats(self) -> None:
        """Confirm ZIP 0x800/create_system=3, symlinks, perms, and tar round-trips."""
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            proj = base / "proj"
            (proj / "pasta com espaço").mkdir(parents=True)
            (proj / "node_modules" / "pkg").mkdir(parents=True)
            (proj / "node_modules" / "pkg" / "x.js").write_text("junk\n", encoding="utf-8")
            utf_file = proj / "pasta com espaço" / "ação.txt"
            utf_file.write_text("olá mundo\n", encoding="utf-8")
            script = proj / "run.sh"
            script.write_text("#!/usr/bin/env sh\necho ok\n", encoding="utf-8")
            os.chmod(script, 0o755)
            link = proj / "link.txt"
            os.symlink("pasta com espaço/ação.txt", link)

            self_zip = proj / "self.zip"
            rc, _, err = _run_cli(["make", "-f", "zip", "-q", "-o", str(self_zip), str(proj)])
            self.assertEqual(rc, 0, err)
            with zipfile.ZipFile(self_zip, "r") as zf:
                names = set(zf.namelist())
                self.assertIn("proj/pasta com espaço/ação.txt", names)
                self.assertNotIn("proj/self.zip", names)
                self.assertNotIn("proj/node_modules/pkg/x.js", names)
                for info in zf.infolist():
                    self.assertEqual(info.create_system, 3)
                    if not info.filename.isascii():
                        self.assertTrue(info.flag_bits & 0x800)

            for fmt, ext in (
                ("zip", ".zip"),
                ("tar", ".tar"),
                ("tgz", ".tar.gz"),
                ("tbz2", ".tar.bz2"),
                ("txz", ".tar.xz"),
                ("tlzma", ".tar.lzma"),
            ):
                arc = base / f"out_{fmt}{ext}"
                rc, _, err = _run_cli(["make", "-f", fmt, "-q", "-o", str(arc), str(proj)])
                self.assertEqual(rc, 0, f"{fmt}: {err}")
                dest = base / f"ext_{fmt}"
                rc_e, _, err_e = _run_cli(["extract", "-q", "-C", str(dest), str(arc)])
                self.assertEqual(rc_e, 0, f"{fmt}: {err_e}")
                self.assertEqual(
                    (dest / "proj" / "pasta com espaço" / "ação.txt").read_text(encoding="utf-8"),
                    "olá mundo\n",
                )
                self.assertTrue((dest / "proj" / "link.txt").is_symlink(), fmt)
                self.assertEqual(os.readlink(dest / "proj" / "link.txt"), "pasta com espaço/ação.txt")
                if os.name != "nt":
                    mode = stat.S_IMODE((dest / "proj" / "run.sh").lstat().st_mode)
                    self.assertTrue(mode & 0o111, f"{fmt} lost exec bit: {oct(mode)}")

    def test_include_all_multi_target_and_relative_extract(self) -> None:
        """Confirm -a, multi-target packing, and relative-path extraction."""
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            a_dir = base / "Alpha"
            b_dir = base / "Beta"
            (a_dir / "node_modules").mkdir(parents=True)
            (a_dir / "node_modules" / "keep.js").write_text("1\n", encoding="utf-8")
            (a_dir / ".git").mkdir()
            (a_dir / ".git" / "HEAD").write_text("ref: refs/heads/main\n", encoding="utf-8")
            b_dir.mkdir()
            (b_dir / "b.txt").write_text("2\n", encoding="utf-8")

            rc, out, _ = _run_cli(["make", "-f", "zip", "-a", "-n", "-q", str(a_dir)])
            self.assertEqual(rc, 0)
            self.assertIn("Alpha/node_modules/keep.js", out)
            self.assertNotIn(".git", out)

            arc = base / "sub" / "combo.tar.gz"
            arc.parent.mkdir()
            rc, _, err = _run_cli(["make", "-q", "-o", str(arc), str(a_dir / "node_modules"), str(b_dir)])
            self.assertEqual(rc, 0, err)
            dest = base / "rel_out"
            rc_e, _, err_e = _run_cli(["extract", "-q", "-C", str(dest), "sub/combo.tar.gz"], cwd=base)
            self.assertEqual(rc_e, 0, err_e)
            self.assertTrue((dest / "Beta" / "b.txt").is_file())

    def test_single_stream_extraction(self) -> None:
        """Confirm .gz, .bz2, and .xz single-file streams decompress cleanly."""
        import bz2
        import gzip
        import lzma

        payload = b"stream content 12345\n"
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            cases = [
                ("doc.txt.gz", gzip.compress(payload)),
                ("doc.txt.bz2", bz2.compress(payload)),
                ("doc.txt.xz", lzma.compress(payload)),
            ]
            for name, raw in cases:
                src = base / name
                src.write_bytes(raw)
                dest = base / f"out_{name}"
                rc, _, err = _run_cli(["extract", "-q", "-C", str(dest), str(src)])
                self.assertEqual(rc, 0, f"{name}: {err}")
                self.assertEqual((dest / "doc.txt").read_bytes(), payload)


class TestGitCollection(unittest.TestCase):
    """Verify nested git, .gitignore, --ip, -I, -x, and --only semantics."""

    @unittest.skipUnless(shutil.which("git"), "git not installed")
    def test_nested_git_private_and_overrides(self) -> None:
        """Confirm private nested repo exclusion, --ip, -I, -x, and --only."""
        with tempfile.TemporaryDirectory() as tmp:
            hub = Path(tmp) / "Hub"
            priv = hub / "Vault"
            (hub / "src").mkdir(parents=True)
            (hub / "docs").mkdir(parents=True)
            (priv / "keys").mkdir(parents=True)
            git_env = collect.clean_git_env()
            subprocess.run(["git", "-C", str(hub), "init", "-q"], env=git_env, check=True)
            (hub / ".gitignore").write_text("/Vault/\nsecret.env\n*.tmp\n", encoding="utf-8")
            (hub / "src" / "app.c").write_text("int main(void){return 0;}\n", encoding="utf-8")
            (hub / "secret.env").write_text("TOKEN=1\n", encoding="utf-8")
            (hub / "docs" / "drop.md").write_text("skip\n", encoding="utf-8")
            (hub / "src" / "x.tmp").write_text("tmp\n", encoding="utf-8")
            subprocess.run(["git", "-C", str(priv), "init", "-q"], env=git_env, check=True)
            (priv / ".gitignore").write_text("*.bak\n", encoding="utf-8")
            (priv / "keys" / "id.pub").write_text("pub\n", encoding="utf-8")
            (priv / "keys" / "old.bak").write_text("bak\n", encoding="utf-8")

            rc, out, _ = _run_cli(
                ["make", "-f", "zip", "-n", "-q", "-I", "secret.env", "-x", "docs/drop.md", str(hub)]
            )
            self.assertEqual(rc, 0)
            self.assertIn("Hub/src/app.c", out)
            self.assertIn("Hub/secret.env", out)
            self.assertNotIn("drop.md", out)
            self.assertNotIn("x.tmp", out)
            self.assertNotIn("Vault", out)

            rc_p, out_p, _ = _run_cli(["make", "-f", "zip", "-n", "-q", "--ip", str(hub)])
            self.assertEqual(rc_p, 0)
            self.assertIn("Hub/Vault/keys/id.pub", out_p)
            self.assertNotIn("old.bak", out_p)

            rc_o, out_o, _ = _run_cli(["make", "-f", "zip", "-n", "-q", "--only", "src", str(hub)])
            self.assertEqual(rc_o, 0)
            self.assertIn("Hub/src/app.c", out_o)
            self.assertNotIn("Hub/docs", out_o)

    @unittest.skipUnless(shutil.which("git"), "git not installed")
    def test_git_collection_ignores_inherited_git_dir(self) -> None:
        """Ignore inherited ``GIT_DIR`` so private repos stay excluded and outer config stays intact."""
        sample = collect.clean_git_env(
            {
                "PATH": "/usr/bin",
                "GIT_AUTHOR_NAME": "Tester",
                "GIT_DIR": "/tmp/x",
                "GIT_CONFIG_COUNT": "1",
                "GIT_CONFIG_KEY_0": "core.bare",
                "GIT_CONFIG_VALUE_0": "true",
            }
        )
        self.assertEqual(sample, {"PATH": "/usr/bin", "GIT_AUTHOR_NAME": "Tester"})

        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            git_env = collect.clean_git_env()
            outer_git = base / "outer" / ".git" / "modules" / "Shell"
            outer_wt = base / "outer" / "Shell"
            outer_git.mkdir(parents=True)
            outer_wt.mkdir(parents=True)
            subprocess.run(["git", "init", "-q", "--bare", str(outer_git)], env=git_env, check=True)
            subprocess.run(
                ["git", "config", "--file", str(outer_git / "config"), "core.bare", "false"],
                env=git_env,
                check=True,
            )
            subprocess.run(
                ["git", "config", "--file", str(outer_git / "config"), "core.worktree", str(outer_wt)],
                env=git_env,
                check=True,
            )

            hub = base / "Hub"
            priv = hub / "Vault"
            (hub / "src").mkdir(parents=True)
            (priv / "keys").mkdir(parents=True)
            subprocess.run(["git", "-C", str(hub), "init", "-q"], env=git_env, check=True)
            (hub / ".gitignore").write_text("/Vault/\n", encoding="utf-8")
            (hub / "src" / "app.c").write_text("int main(void){return 0;}\n", encoding="utf-8")
            subprocess.run(["git", "-C", str(priv), "init", "-q"], env=git_env, check=True)
            (priv / "keys" / "id.pub").write_text("pub\n", encoding="utf-8")

            poisoned = {
                "GIT_DIR": str(outer_git),
                "GIT_INDEX_FILE": str(outer_git / "index"),
                "GIT_COMMON_DIR": str(outer_git),
                "GIT_PREFIX": "",
            }
            rc, out, _ = _run_cli(["make", "-f", "zip", "-n", "-q", str(hub)], env=poisoned)
            self.assertEqual(rc, 0)
            self.assertIn("Hub/src/app.c", out)
            self.assertNotIn("Vault", out)
            bare = subprocess.check_output(
                ["git", "config", "--file", str(outer_git / "config"), "--get", "core.bare"],
                env=git_env,
                text=True,
            ).strip()
            self.assertEqual(bare, "false")


class TestExtractionSecurity(unittest.TestCase):
    """Verify strict rejection of zip-slip, unsafe links, and special nodes."""

    def test_unsafe_member_and_symlink_predicates(self) -> None:
        """Confirm path traversal predicates reject malicious names and targets."""
        for bad in ("../evil", "a/../../evil", "/etc/passwd", "C:\\evil.txt", "a\x00b", ""):
            self.assertTrue(extract.is_unsafe_member(bad), bad)
        for bad_link in (
            ("a/link", "../../outside"),
            ("link", "/etc/passwd"),
            ("link", "C:\\Windows\\win.ini"),
            ("link", "foo\x00bar"),
            ("link", ""),
        ):
            self.assertTrue(extract.is_unsafe_symlink(*bad_link), bad_link)
        self.assertFalse(extract.is_unsafe_symlink("a/b/link", "../c.txt"))

    def test_zip_slip_and_unsafe_zip_symlink_rejected(self) -> None:
        """Confirm malicious ZIP archives fail without creating escaped files."""
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            dest = base / "dest"

            for idx, bad_name in enumerate(("../evil.txt", "/etc/passwd", "C:\\evil.txt")):
                zpath = base / f"bad_{idx}.zip"
                with zipfile.ZipFile(zpath, "w") as zf:
                    zf.writestr("ok.txt", "safe")
                    zf.writestr(bad_name, "boom")
                rc, _, _ = _run_cli(["extract", "-q", "-C", str(dest), str(zpath)])
                self.assertEqual(rc, 1, bad_name)
                self.assertFalse((base / "evil.txt").exists())
                self.assertFalse((dest / "ok.txt").exists())

            zsym = base / "bad_sym.zip"
            with zipfile.ZipFile(zsym, "w") as zf:
                info = zipfile.ZipInfo("sub/link")
                info.create_system = 3
                info.external_attr = (stat.S_IFLNK | 0o777) << 16
                zf.writestr(info, "../../escape.txt")
            rc_s, _, _ = _run_cli(["extract", "-q", "-C", str(dest), str(zsym)])
            self.assertEqual(rc_s, 1)

    def test_tar_unsafe_entries_rejected(self) -> None:
        """Confirm tar traversal, unsafe symlink, hardlink, and FIFO are rejected."""
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            dest = base / "dest"

            def _make_tar(name: str, setup_fn) -> Path:
                tpath = base / name
                with tarfile.open(tpath, "w") as tf:
                    setup_fn(tf)
                return tpath

            def add_traversal(tf: tarfile.TarFile) -> None:
                ti = tarfile.TarInfo("../escape.txt")
                data = b"x"
                ti.size = len(data)
                tf.addfile(ti, io.BytesIO(data))

            def add_symlink(tf: tarfile.TarFile) -> None:
                ti = tarfile.TarInfo("sub/bad")
                ti.type = tarfile.SYMTYPE
                ti.linkname = "../../etc/passwd"
                tf.addfile(ti)

            def add_hardlink(tf: tarfile.TarFile) -> None:
                ti = tarfile.TarInfo("bad_hard")
                ti.type = tarfile.LNKTYPE
                ti.linkname = "/etc/passwd"
                tf.addfile(ti)

            def add_fifo(tf: tarfile.TarFile) -> None:
                ti = tarfile.TarInfo("bad_fifo")
                ti.type = tarfile.FIFOTYPE
                tf.addfile(ti)

            for fname, fn in (
                ("trav.tar", add_traversal),
                ("sym.tar", add_symlink),
                ("hard.tar", add_hardlink),
                ("fifo.tar", add_fifo),
            ):
                tpath = _make_tar(fname, fn)
                rc, _, _ = _run_cli(["extract", "-q", "-C", str(dest), str(tpath)])
                self.assertEqual(rc, 1, fname)
                self.assertFalse((base / "escape.txt").exists())


class TestWrappersAndRuntime(unittest.TestCase):
    """Verify POSIX wrapper smoke tests and Python 3.11+ floor guard."""

    @unittest.skipUnless(shutil.which("bash"), "bash not installed")
    @unittest.skipIf(os.name == "nt", "POSIX bash path smoke test")
    def test_archive_sh_wrapper_smoke(self) -> None:
        """Confirm archive.sh loads with _repo only and runs help/info/extension."""
        cmd = (
            f'_repo="{_SHELL_ROOT.as_posix()}"; unset SHELL_REPO_DIR _SHELL_ROOT _ROOT _MKAR_DIR; '
            '. "${_repo}/library/functions/archive.sh"; '
            'test "$(_mkar_format_extension tzst)" = ".tar.zst"; '
            'make-archive -h | grep -q "Uso: make-archive"; '
            'extract-archive -h | grep -q "Uso: extract-archive"; '
            'make-archive -i > "/dev/null"'
        )
        env = dict(os.environ)
        env.pop("BASH_ENV", None)
        res = subprocess.run(
            ["bash", "-eu", "-c", cmd],
            env=env,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        self.assertEqual(res.returncode, 0, res.stderr)

    @unittest.skipUnless(shutil.which("sh"), "sh not installed")
    @unittest.skipIf(os.name == "nt", "POSIX symlink/PATH stub test")
    def test_python_runtime_rejects_old_python(self) -> None:
        """Confirm python-runtime.sh fails closed when only Python < 3.11 exists."""
        pyrt = _SHELL_ROOT.parent / "Setup" / "common" / "cli" / "python-runtime.sh"
        if not pyrt.is_file():
            self.skipTest("Setup sibling repo not present")
        with tempfile.TemporaryDirectory() as tmp:
            fake_bin = Path(tmp) / "bin"
            fake_bin.mkdir()
            for tool in ("sh", "dirname", "pwd", "awk", "sort", "tail", "cut", "sed", "grep", "cat", "tr", "id", "env"):
                src = shutil.which(tool)
                if src:
                    os.symlink(src, fake_bin / tool)
            fake_uname = fake_bin / "uname"
            fake_uname.write_text("#!/bin/sh\necho Linux\n", encoding="utf-8")
            os.chmod(fake_uname, 0o755)
            fake_py = fake_bin / "python3"
            fake_py.write_text(
                "#!/bin/sh\n"
                "case \"$*\" in\n"
                "  *SystemExit*) exit 1 ;;\n"
                "  *version_info*) echo 3.9.6 ;;\n"
                "  *) exit 0 ;;\n"
                "esac\n",
                encoding="utf-8",
            )
            os.chmod(fake_py, 0o755)
            env = {
                "PATH": str(fake_bin),
                "HOME": tmp,
                "DETECTED_OS": "linux",
                "DETECTED_PKG_MGR": "none",
            }
            res = subprocess.run(
                ["sh", str(pyrt)],
                env=env,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
            )
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("3.9.6", res.stdout + res.stderr)


    @unittest.skipUnless(shutil.which("bash"), "bash not installed")
    @unittest.skipIf(os.name == "nt", "POSIX symlink/PATH stub test")
    def test_archive_sh_rejects_old_python(self) -> None:
        """Confirm archive.sh fails closed with version message when python3 < 3.11."""
        with tempfile.TemporaryDirectory() as tmp:
            fake_bin = Path(tmp) / "bin"
            fake_bin.mkdir()
            for tool in ("bash", "sh", "dirname", "pwd", "env"):
                src = shutil.which(tool)
                if src:
                    os.symlink(src, fake_bin / tool)
            fake_uname = fake_bin / "uname"
            fake_uname.write_text("#!/bin/sh\necho Linux\n", encoding="utf-8")
            os.chmod(fake_uname, 0o755)
            fake_py = fake_bin / "python3"
            fake_py.write_text(
                "#!/bin/sh\n"
                "case \"$*\" in\n"
                "  *SystemExit*) exit 1 ;;\n"
                "  *version_info*) echo 3.9.6 ;;\n"
                "  *) exit 0 ;;\n"
                "esac\n",
                encoding="utf-8",
            )
            os.chmod(fake_py, 0o755)
            iso_shell = Path(tmp) / "iso_shell"
            shutil.copytree(_FUNCTIONS_DIR, iso_shell / "library" / "functions")
            shutil.copy2(_SHELL_ROOT / "library" / "_compat.py", iso_shell / "library" / "_compat.py")
            shutil.copy2(_SHELL_ROOT / "library" / "_ui.py", iso_shell / "library" / "_ui.py")
            cmd = (
                f'export SHELL_REPO_DIR="{iso_shell}"; unset SETUP_DIR; '
                '. "${SHELL_REPO_DIR}/library/functions/archive.sh"; '
                "make-archive -h"
            )
            env = {"PATH": str(fake_bin), "HOME": tmp, "WORKSPACE_DIR": tmp, "_MKAR_NO_SYSTEM_ROOTS": "1"}
            res = subprocess.run(
                ["bash", "-u", "-c", cmd],
                env=env,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
            )
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("3.9.6", res.stdout + res.stderr)

    @unittest.skipUnless(shutil.which("bash"), "bash not installed")
    @unittest.skipIf(os.name == "nt", "POSIX Darwin Homebrew stub test")
    def test_archive_sh_darwin_homebrew_fallback(self) -> None:
        """Confirm archive.sh probes Homebrew python3 on Darwin when PATH has < 3.11."""
        with tempfile.TemporaryDirectory() as tmp:
            fake_bin = Path(tmp) / "bin"
            fake_bin.mkdir()
            for tool in ("bash", "sh", "dirname", "pwd", "env"):
                src = shutil.which(tool)
                if src:
                    os.symlink(src, fake_bin / tool)
            fake_uname = fake_bin / "uname"
            fake_uname.write_text("#!/bin/sh\necho Darwin\n", encoding="utf-8")
            os.chmod(fake_uname, 0o755)
            fake_py = fake_bin / "python3"
            fake_py.write_text(
                "#!/bin/sh\n"
                "case \"$*\" in\n"
                "  *SystemExit*) exit 1 ;;\n"
                "  *version_info*) echo 3.9.6 ;;\n"
                "  *) exit 1 ;;\n"
                "esac\n",
                encoding="utf-8",
            )
            os.chmod(fake_py, 0o755)
            brew_prefix = Path(tmp) / "homebrew"
            (brew_prefix / "bin").mkdir(parents=True)
            brew_py = brew_prefix / "bin" / "python3"
            brew_py.write_text(
                f"#!/bin/sh\nexec \"{sys.executable}\" \"$@\"\n",
                encoding="utf-8",
            )
            os.chmod(brew_py, 0o755)
            fake_brew = fake_bin / "brew"
            fake_brew.write_text(
                f"#!/bin/sh\necho \"{brew_prefix}\"\n",
                encoding="utf-8",
            )
            os.chmod(fake_brew, 0o755)
            iso_shell = Path(tmp) / "iso_shell"
            shutil.copytree(_FUNCTIONS_DIR, iso_shell / "library" / "functions")
            shutil.copy2(_SHELL_ROOT / "library" / "_compat.py", iso_shell / "library" / "_compat.py")
            shutil.copy2(_SHELL_ROOT / "library" / "_ui.py", iso_shell / "library" / "_ui.py")
            cmd = (
                f'export SHELL_REPO_DIR="{iso_shell}"; unset SETUP_DIR; '
                '. "${SHELL_REPO_DIR}/library/functions/archive.sh"; '
                "make-archive -h"
            )
            env = {"PATH": str(fake_bin), "HOME": tmp, "WORKSPACE_DIR": tmp, "_MKAR_NO_SYSTEM_ROOTS": "1"}
            res = subprocess.run(
                ["bash", "-u", "-c", cmd],
                env=env,
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
            )
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertIn("Uso: make-archive", res.stdout)
            self.assertNotIn("3.9.6", res.stderr)

    def test_archive_ui_raw_tty_degrades_icons(self) -> None:
        """Confirm `_archive.ui` keeps ANSI color without icons on RAW_TTY."""

        class _TtyBuf(io.StringIO):
            def __init__(self, tty: bool) -> None:
                super().__init__()
                self._tty = tty

            def isatty(self) -> bool:
                return self._tty

        base = {"TERM": "xterm-256color"}
        for extra, has_ansi, has_icon in (
            ({}, True, True),
            ({"RAW_TTY": "1"}, True, False),
            ({"TERM": "linux"}, True, False),
            ({"NO_ICONS": "1"}, True, False),
            ({"NO_COLOR": "1"}, False, False),
            ({"CLICOLOR": "0"}, False, False),
        ):
            buf = _TtyBuf(True)
            with mock.patch.dict(os.environ, {**base, **extra}, clear=True):
                ui.ok("ok", stream=buf)
            out = buf.getvalue()
            self.assertEqual("\x1b[" in out, has_ansi, extra)
            self.assertEqual("\u2714" in out, has_icon, extra)
            self.assertNotIn("\u2705", out, extra)
            self.assertEqual("OK" in out, not has_icon, extra)

if __name__ == "__main__":
    unittest.main()
