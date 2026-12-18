# ----------------------------------------------------------------
# Module: Unit Tests for Desktop Python Core (_desktop)
# ----------------------------------------------------------------
"""Unit tests covering the standalone `_desktop` desktop operations package."""

from __future__ import annotations

import contextlib
import io
import os
import stat
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
_DSK_PARENT = str(Path(__file__).resolve().parent.parent / "library" / "desktop")
if _DSK_PARENT not in sys.path:
    sys.path.insert(0, _DSK_PARENT)

from _desktop import MIN_PYTHON, apps, cli, device, theme  # noqa: E402


class TestDesktopPackage(unittest.TestCase):
    """Validate package metadata shared with `_compat`."""

    def test_min_python_floor(self) -> None:
        """Verify `_desktop` re-exports the `(3, 11)` Python floor."""
        self.assertEqual(MIN_PYTHON, (3, 11))


class TestDesktopTheme(unittest.TestCase):
    """Validate atomic theme configuration updates and escaping."""

    def test_validate_var_name(self) -> None:
        """Accept valid POSIX variable names and reject unsafe tokens."""
        self.assertEqual(theme.validate_var_name("QT_QPA_PLATFORMTHEME"), "QT_QPA_PLATFORMTHEME")
        self.assertEqual(theme.validate_var_name("_FOO_1"), "_FOO_1")
        for bad in ("", "1ABC", "FOO-BAR", "FOO;rm", "FOO BAR", "FOO=1"):
            with self.assertRaises(ValueError):
                theme.validate_var_name(bad)

    def test_format_double_quoted_and_envd(self) -> None:
        """Escape shell metacharacters and reject control characters."""
        self.assertEqual(theme.format_double_quoted("kde"), "kde")
        self.assertEqual(
            theme.format_double_quoted('a|b&c\\d"e$f`g'),
            'a|b&c\\\\d\\"e\\$f\\`g',
        )
        self.assertEqual(theme.format_envd_value("qt6ct"), "qt6ct")
        self.assertEqual(theme.format_envd_value("my theme|&"), '"my theme|&"')
        for bad in ("a\nb", "a\rb", "a\x00b"):
            with self.assertRaises(ValueError):
                theme.format_double_quoted(bad)
            with self.assertRaises(ValueError):
                theme.format_envd_value(bad)

    def test_strip_and_upsert_preserve_permissions_and_special_chars(self) -> None:
        """Update exports atomically while preserving file mode and escaping."""
        with tempfile.TemporaryDirectory() as td:
            rc = Path(td) / "profile"
            rc.write_text(
                "export KEEP=1\n  GTK_THEME=old\nexport GTK_THEME=\"old2\"\nexport SPECIAL=\"x\"\nPLAIN=keep",
                encoding="utf-8",
            )
            if os.name != "nt":
                os.chmod(rc, 0o640)

            self.assertTrue(theme.strip_env_var_from_file(rc, "GTK_THEME"))
            self.assertFalse(theme.strip_env_var_from_file(rc, "GTK_THEME"))
            self.assertFalse(theme.strip_env_var_from_file(Path(td) / "missing", "GTK_THEME"))

            self.assertTrue(theme.upsert_export_in_file(rc, "SPECIAL", 'a|b&"c"\\$HOME'))
            self.assertFalse(theme.upsert_export_in_file(rc, "SPECIAL", 'a|b&"c"\\$HOME'))
            self.assertFalse(theme.upsert_export_in_file(rc, "PLAIN", "override"))
            self.assertTrue(theme.upsert_export_in_file(rc, "ADDED", "val"))
            self.assertFalse(theme.upsert_export_in_file(Path(td) / "missing", "ADDED", "val"))

            content = rc.read_text(encoding="utf-8")
            self.assertNotIn("GTK_THEME", content)
            self.assertIn("export KEEP=1\n", content)
            self.assertIn('export SPECIAL="a|b&\\"c\\"\\\\\\$HOME"\n', content)
            self.assertIn("PLAIN=keep\n", content)
            self.assertIn('export ADDED="val"\n', content)
            self.assertEqual(list(Path(td).glob("*.tmp")), [])
            if os.name != "nt":
                self.assertEqual(stat.S_IMODE(rc.stat().st_mode), 0o640)

    def test_propagate_theme_files_create_and_idempotency(self) -> None:
        """Propagate theme files idempotently and drop legacy `gtk-dark.conf`."""
        with tempfile.TemporaryDirectory() as td:
            home = Path(td) / "home"
            xdg = Path(td) / "xdg"
            home.mkdir()
            envd = xdg / "environment.d"
            envd.mkdir(parents=True)
            legacy = envd / "gtk-dark.conf"
            legacy.write_text("GTK_THEME=Adwaita:dark\n", encoding="utf-8")

            profile = home / ".profile"
            profile.write_text(
                "export GTK_THEME=Breeze-Dark\nexport QT_STYLE_OVERRIDE=Breeze\nexport OTHER=ok\n",
                encoding="utf-8",
            )
            zshenv = home / ".zshenv"
            zshenv.write_text("export QT_QPA_PLATFORMTHEME=qt5ct\n", encoding="utf-8")

            touched = theme.propagate_theme_files(home, xdg, "kde")
            self.assertFalse(legacy.exists())
            self.assertEqual(len(touched), 4)

            conf = (envd / "10-theme.conf").read_text(encoding="utf-8")
            self.assertEqual(conf, "QT_QPA_PLATFORMTHEME=kde\nSAL_USE_VCLPLUGIN=gtk3\n")

            xprofile = home / ".xprofile"
            self.assertEqual(
                xprofile.read_text(encoding="utf-8"),
                '#!/usr/bin/env sh\nexport QT_QPA_PLATFORMTHEME="kde"\nexport SAL_USE_VCLPLUGIN="gtk3"\n',
            )
            if os.name != "nt":
                self.assertEqual(stat.S_IMODE(xprofile.stat().st_mode), 0o755)

            prof_text = profile.read_text(encoding="utf-8")
            self.assertNotIn("GTK_THEME", prof_text)
            self.assertNotIn("QT_STYLE_OVERRIDE", prof_text)
            self.assertIn("export OTHER=ok\n", prof_text)
            self.assertIn('export QT_QPA_PLATFORMTHEME="kde"\n', prof_text)
            self.assertIn('export SAL_USE_VCLPLUGIN="gtk3"\n', prof_text)

            zsh_text = zshenv.read_text(encoding="utf-8")
            self.assertIn('export QT_QPA_PLATFORMTHEME="kde"\n', zsh_text)
            self.assertIn('export SAL_USE_VCLPLUGIN="gtk3"\n', zsh_text)

            self.assertEqual(theme.propagate_theme_files(home, xdg, "kde"), [])

            xprofile.write_text("export GTK_APPLICATION_PREFER_DARK_THEME=1\n", encoding="utf-8")
            touched2 = theme.propagate_theme_files(home, xdg, "qt6ct")
            self.assertEqual(len(touched2), 4)
            xp_text = xprofile.read_text(encoding="utf-8")
            self.assertNotIn("GTK_APPLICATION_PREFER_DARK_THEME", xp_text)
            self.assertIn('export QT_QPA_PLATFORMTHEME="qt6ct"\n', xp_text)

    def test_propagate_rejects_empty_home_or_platform(self) -> None:
        """Reject blank `HOME` or platform theme arguments."""
        with self.assertRaises(ValueError):
            theme.propagate_theme_files("", None, "kde")
        with self.assertRaises(ValueError):
            theme.propagate_theme_files("/tmp", None, "   ")


class TestDesktopApps(unittest.TestCase):
    """Validate `open-smart` target classification and opener selection."""

    def test_is_url_and_windows_paths(self) -> None:
        """Distinguish URL schemes from Windows drive-letter paths."""
        self.assertTrue(apps.is_url("https://example.org/doc.pdf"))
        self.assertTrue(apps.is_url("http://localhost:8080/a.md"))
        self.assertTrue(apps.is_url("file:///tmp/notes.org"))
        self.assertTrue(apps.is_url("mailto:user@example.org"))
        self.assertFalse(apps.is_url(""))
        self.assertFalse(apps.is_url("C:\\Users\\demo\\doc.pdf"))
        self.assertFalse(apps.is_url("C:/Users/demo/doc.pdf"))
        self.assertFalse(apps.is_url("/tmp/file.pdf"))

    def test_matches_emacs_extension(self) -> None:
        """Match supported Emacs extensions case-insensitively."""
        for ok in ("a.pdf", "A.PDF", "book.ePub", "dir/notes.ORG", "archive.tar.zst", "C:\\x\\a.Py"):
            self.assertTrue(apps.matches_emacs_extension(ok), ok)
        for no in ("", "https://example.org/a.pdf", "report.docx", "image.png", "dir/", ".sh", ".bashrc"):
            self.assertFalse(apps.matches_emacs_extension(no), no)

    def test_classify_open_target(self) -> None:
        """Route URLs natively and classify files inside or outside Emacs."""
        self.assertEqual(apps.classify_open_target("a.PDF", inside_emacs=False), "emacs-ext")
        self.assertEqual(apps.classify_open_target("a.PDF", inside_emacs=True), "emacs-both")
        self.assertEqual(apps.classify_open_target("report.docx", inside_emacs=False), "native")
        self.assertEqual(apps.classify_open_target("report.docx", inside_emacs=True), "emacs-inside")
        self.assertEqual(
            apps.classify_open_target("https://example.org/a.pdf", inside_emacs=False),
            "native",
        )
        self.assertEqual(
            apps.classify_open_target("https://example.org/a.pdf", inside_emacs=True),
            "native",
        )

    def test_select_native_opener_precedence(self) -> None:
        """Select native desktop openers in platform precedence order."""
        self.assertEqual(apps.select_native_opener("macos", ["xdg-open"]), "open")
        self.assertEqual(apps.select_native_opener("linux", ["gio", "cygstart"]), "cygstart")
        self.assertEqual(apps.select_native_opener("linux", ["xdg-open", "wslview"]), "wslview")
        self.assertEqual(
            apps.select_native_opener("linux", ["explorer.exe", "wslpath"]),
            "explorer-wsl",
        )
        self.assertEqual(apps.select_native_opener("linux", ["explorer.exe"]), "explorer")
        self.assertEqual(apps.select_native_opener("linux", ["gio", "xdg-open"]), "xdg-open")
        self.assertEqual(apps.select_native_opener("linux", ["gio"]), "gio")
        self.assertEqual(apps.select_native_opener("linux", []), "")


class TestDesktopDevice(unittest.TestCase):
    """Validate SSH key lookup, mount parsing, device discovery, and ADB parsing."""

    def test_resolve_vault_ssh_key_precedence_and_empty_guards(self) -> None:
        """Resolve Vault SSH keys by precedence and skip empty bases."""
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            vault = root / "vault"
            xdg_data = root / "xdg_data"
            home = root / "home"
            explicit = root / "explicit.key"
            explicit.write_text("k", encoding="utf-8")

            k_home = home / ".vault" / "keys" / "srv.key"
            k_home.parent.mkdir(parents=True)
            k_home.write_text("h", encoding="utf-8")

            k_data = xdg_data / "vault" / "keys" / "ssh" / "srv.key"
            k_data.parent.mkdir(parents=True)
            k_data.write_text("d", encoding="utf-8")

            k_vault = vault / "keys" / "ssh" / "srv.key"
            k_vault.parent.mkdir(parents=True)
            k_vault.write_text("v", encoding="utf-8")

            env = {
                "VAULT_DIR": str(vault),
                "XDG_DATA_HOME": str(xdg_data),
                "HOME": str(home),
            }
            self.assertEqual(device.resolve_vault_ssh_key(str(explicit), "srv.key", env), str(explicit))
            self.assertEqual(device.resolve_vault_ssh_key("", "srv.key", env), str(k_vault))
            self.assertEqual(
                device.resolve_vault_ssh_key("", "srv.key", {**env, "VAULT_DIR": ""}),
                str(k_data),
            )
            self.assertEqual(
                device.resolve_vault_ssh_key("", "srv.key", {"HOME": str(home)}),
                str(k_home),
            )
            self.assertEqual(device.resolve_vault_ssh_key("", "", env), "")
            self.assertEqual(device.resolve_vault_ssh_key("", "/etc/passwd", env), "")
            self.assertEqual(device.resolve_vault_ssh_key("", "..", env), "")
            self.assertEqual(device.resolve_vault_ssh_key("", "missing.key", {"VAULT_DIR": ""}), "")

    def test_mount_parsing_linux_bsd_illumos_and_spaces(self) -> None:
        """Parse Linux, BSD, illumos, and space-containing mount lines."""
        sample = "\n".join(
            [
                "devtmpfs on /dev type devtmpfs (rw,nosuid)",
                "adbfs on /home/alice/Device type fuse.adbfs (rw,nosuid)",
                "adbfs on /home/my user/Device type fuse.adbfs (rw)",
                "kdeconnect@phone: on /run/user/1000/kio-fuse-1/kdeconnect (fusefs, local)",
                "sshfs#box: on /mnt/ssh box (fusefs, nosuid)",
                "/opt/data on rpool/data read/write/setuid/devices/nonbmand",
            ]
        )
        self.assertTrue(device.is_mount_point("/home/alice/Device", sample))
        self.assertTrue(device.is_mount_point("/home/alice/Device/", sample))
        self.assertTrue(device.is_mount_point("/home/my user/Device", sample))
        self.assertTrue(device.is_mount_point("/opt/data", sample))
        self.assertFalse(device.is_mount_point("/home/alice/Dev", sample))
        self.assertFalse(device.is_mount_point("", sample))
        self.assertEqual(
            device.find_kdeconnect_mounts(sample),
            ["/run/user/1000/kio-fuse-1/kdeconnect", "/mnt/ssh box"],
        )

    def test_find_desktop_and_kdeconnect_dirs_bounded(self) -> None:
        """Discover GVFS, KIO-FUSE, and KDE Connect paths within depth limits."""
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            rt = root / "rt"
            gvfs_name = "mtp-host-Phone_1" if os.name == "nt" else "mtp:host=Phone_1"
            gvfs = rt / "gvfs" / gvfs_name
            gvfs.mkdir(parents=True)
            self.assertEqual(
                device.find_desktop_device(str(rt), str(root / "home"), "1000", include_system_roots=False),
                str(gvfs),
            )

            rt2 = root / "rt2"
            kio = rt2 / "kio-fuse-abc" / "mtp" / "Pixel"
            kio.mkdir(parents=True)
            self.assertEqual(
                device.find_desktop_device(str(rt2), "", "1000", include_system_roots=False),
                str(rt2 / "kio-fuse-abc" / "mtp"),
            )

            rt3 = root / "rt3"
            too_deep = rt3 / "kio-fuse-abc" / "a" / "b" / "c" / "mtp"
            too_deep.mkdir(parents=True)
            self.assertEqual(
                device.find_desktop_device(str(rt3), "", "1000", include_system_roots=False),
                "",
            )

            rt4 = root / "rt4"
            kdev = rt4 / "dev-12345678"
            kdev.mkdir(parents=True)
            self.assertEqual(
                device.find_kdeconnect_mount_dir(str(rt4), "1000", "12345678", include_system_roots=False),
                str(kdev),
            )
            self.assertEqual(
                device.find_kdeconnect_mount_dir(str(rt4), "1000", "", include_system_roots=False),
                "",
            )

    def test_parse_kdeconnect_id(self) -> None:
        """Extract KDE Connect device IDs from terse and verbose outputs."""
        self.assertEqual(device.parse_kdeconnect_device_id("abc12345\n", "", ""), "abc12345")
        self.assertEqual(device.parse_kdeconnect_device_id("", "def67890\n", ""), "def67890")
        self.assertEqual(
            device.parse_kdeconnect_device_id("", "", "- MyPixelPhone: 9988aabbccdd (paired)\n"),
            "9988aabbccdd",
        )
        self.assertEqual(device.parse_kdeconnect_device_id("", "", "no devices"), "")

    def test_has_connected_adb_device(self) -> None:
        """Detect connected ADB devices while ignoring headers and offline rows."""
        self.assertTrue(
            device.has_connected_adb_device(
                "* daemon started successfully\nList of devices attached\nABC123\tdevice\n"
            )
        )
        self.assertFalse(
            device.has_connected_adb_device(
                "List of devices attached\nABC123\tunauthorized\nmy-device\toffline\n"
            )
        )
        self.assertFalse(device.has_connected_adb_device("List of devices attached\n"))

    def test_resolve_android_storage_root(self) -> None:
        """Prefer emulated internal storage over `sdcard` and base mount."""
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            self.assertEqual(device.resolve_android_storage_root(base), str(base))
            sdcard = base / "sdcard"
            sdcard.mkdir()
            self.assertEqual(device.resolve_android_storage_root(base), str(sdcard))
            emulated = base / "storage" / "emulated" / "0"
            emulated.mkdir(parents=True)
            self.assertEqual(device.resolve_android_storage_root(base), str(emulated))


class TestDesktopCli(unittest.TestCase):
    """Validate CLI dispatch exit codes and stdout/stderr wiring."""

    def _run_cli(
        self,
        argv: list[str],
        *,
        stdin_text: str = "",
        env: dict[str, str] | None = None,
    ) -> tuple[int, str, str]:
        """Invoke `cli.main` capturing exit code, stdout, and stderr."""
        out = io.StringIO()
        err = io.StringIO()
        patch_env = mock.patch.dict(os.environ, env or {}, clear=env is not None)
        with (
            patch_env,
            mock.patch.object(sys, "stdin", io.StringIO(stdin_text)),
            contextlib.redirect_stdout(out),
            contextlib.redirect_stderr(err),
        ):
            rc = cli.main(argv)
        return rc, out.getvalue(), err.getvalue()

    def test_cli_apps_plan(self) -> None:
        """Emit opener and per-target routing lines for `apps plan`."""
        rc, out, err = self._run_cli(
            ["apps", "plan", "--", "linux", "gio xdg-open", "a.PDF", "https://x.org/b.pdf", "c.docx"],
            env={"INSIDE_EMACS": "29.4"},
        )
        self.assertEqual(rc, 0)
        self.assertEqual(err, "")
        self.assertEqual(out.splitlines(), ["xdg-open", "emacs-both", "native", "emacs-inside"])

    def test_cli_device_is_mounted_and_adb(self) -> None:
        """Check `device is-mounted` and `device adb-connected` exit codes."""
        rc, _, _ = self._run_cli(
            ["device", "is-mounted"],
            stdin_text="/home/u/Device\nadbfs on /home/u/Device type fuse (rw)\n",
        )
        self.assertEqual(rc, 0)
        rc2, _, _ = self._run_cli(
            ["device", "is-mounted"],
            stdin_text="/home/u/Device\ndevtmpfs on /dev type devtmpfs (rw)\n",
        )
        self.assertEqual(rc2, 1)
        rc3, _, _ = self._run_cli(
            ["device", "adb-connected"],
            stdin_text="List of devices attached\nSER001\tdevice\n",
        )
        self.assertEqual(rc3, 0)

    def test_cli_device_no_system_roots_env(self) -> None:
        """Disable host system runtime root scans when `_DSK_NO_SYSTEM_ROOTS=1`."""
        with (
            mock.patch.object(device, "find_desktop_device", return_value="") as mock_desktop,
            mock.patch.object(device, "find_kdeconnect_mount_dir", return_value="") as mock_kde,
        ):
            rc1, _, _ = self._run_cli(
                ["device", "find-desktop", "--", "1000"],
                env={"XDG_RUNTIME_DIR": "/rt", "HOME": "/home/u", "_DSK_NO_SYSTEM_ROOTS": "1"},
            )
            rc2, _, _ = self._run_cli(
                ["device", "find-kde-dir", "--", "1000", "dev12345"],
                env={"XDG_RUNTIME_DIR": "/rt", "_DSK_NO_SYSTEM_ROOTS": "1"},
            )
            rc3, _, _ = self._run_cli(
                ["device", "find-desktop", "--", "1000"],
                env={"XDG_RUNTIME_DIR": "/rt", "HOME": "/home/u"},
            )
        self.assertEqual((rc1, rc2, rc3), (0, 0, 0))
        mock_desktop.assert_any_call("/rt", "/home/u", "1000", include_system_roots=False)
        mock_desktop.assert_any_call("/rt", "/home/u", "1000", include_system_roots=True)
        mock_kde.assert_called_once_with("/rt", "1000", "dev12345", include_system_roots=False)

    def test_cli_errors(self) -> None:
        """Return exit `1` for missing, unknown, or invalid CLI invocations."""
        rc, _, err = self._run_cli([])
        self.assertEqual(rc, 1)
        self.assertIn("Uso:", err)
        rc2, _, _ = self._run_cli(["unknown", "cmd"])
        self.assertEqual(rc2, 1)
        rc3, _, _ = self._run_cli(["theme", "strip", "--", "/tmp/x", "BAD-VAR"])
        self.assertEqual(rc3, 1)


if __name__ == "__main__":
    unittest.main()
