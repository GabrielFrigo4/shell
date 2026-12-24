# ----------------------------------------------------------------
# Module: Unit Tests for Desktop Session WM Renderers (_desktop.session)
# ----------------------------------------------------------------
"""Unit tests for `_desktop.session` Wayland/X11 staging and CLI dispatch."""

from __future__ import annotations

import contextlib
import io
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

sys.dont_write_bytecode = True
_DSK_PARENT = str(Path(__file__).resolve().parent.parent / "library" / "desktop")
if _DSK_PARENT not in sys.path:
    sys.path.insert(0, _DSK_PARENT)

from _desktop import cli, session  # noqa: E402

_IS_WINDOWS = os.name == "nt" or sys.platform.startswith(("win", "cygwin", "msys"))
_NASTY_FONT = 'Font "A&B" <10> \\ $HOME `id` \'q\''
_SH_BIN = shutil.which("sh")


def _assert_sh_syntax(case: unittest.TestCase, path: Path) -> None:
    """Verify PATH parses cleanly with `sh -n` when a POSIX shell is present."""
    if not _SH_BIN:
        return
    proc = subprocess.run([_SH_BIN, "-n", str(path)], capture_output=True, text=True)
    case.assertEqual(proc.returncode, 0, msg=f"{path.name}: {proc.stderr}")


def _assert_mode(case: unittest.TestCase, path: Path, expected: int) -> None:
    """Verify POSIX permission bits on PATH when not running on Windows."""
    if _IS_WINDOWS:
        return
    actual = stat.S_IMODE(path.stat().st_mode)
    case.assertEqual(actual, expected, msg=f"{path}: expected {oct(expected)}, got {oct(actual)}")


class TestSessionWorkDir(unittest.TestCase):
    """Validate private work-directory allocation and prefix validation."""

    def test_create_private_work_dir_and_fallback(self) -> None:
        """Verify `0700` permissions, custom prefixes, and missing-dir fallback."""
        with tempfile.TemporaryDirectory() as tmp:
            created = session.create_private_work_dir(tmp, "wwm-session-")
            self.assertTrue(created.is_dir())
            self.assertTrue(created.name.startswith("wwm-session-"))
            self.assertEqual(created.parent, Path(tmp))
            _assert_mode(self, created, 0o700)

            missing = str(Path(tmp) / "does-not-exist")
            fallback = session.create_private_work_dir(missing, "xwm-session-")
            try:
                self.assertTrue(fallback.is_dir())
                self.assertTrue(fallback.name.startswith("xwm-session-"))
                _assert_mode(self, fallback, 0o700)
            finally:
                shutil.rmtree(fallback, ignore_errors=True)

    def test_reject_unsafe_prefix(self) -> None:
        """Verify traversal, slashes, empty strings, and newlines are rejected."""
        with tempfile.TemporaryDirectory() as tmp:
            for bad in ("", "../escape", "a/b", "a\\b", "bad\nprefix", "bad prefix"):
                with self.assertRaises(ValueError):
                    session.create_private_work_dir(tmp, bad)


class TestWaylandSessionRendering(unittest.TestCase):
    """Validate all 10 Wayland WM renderers, escaping, permissions, and toggles."""

    def _make_spec(self, work_dir: Path, wm: str, **overrides: object) -> session.WaylandSessionSpec:
        """Build a baseline `WaylandSessionSpec` with optional field overrides."""
        data: dict[str, object] = {
            "work_dir": work_dir,
            "target_wm": wm,
            "scheme": "dark",
            "ui_font": _NASTY_FONT,
            "cursor_theme": "Adwaita",
            "cursor_size": "24",
            "wm_term": "foot -o dpi-aware=no",
            "log_dir": str(work_dir / "logs"),
            "dsk_dir": _DSK_PARENT,
            "python_bin": sys.executable,
            "has_xwayland": True,
            "has_swaybg": True,
            "enable_bar": True,
        }
        data.update(overrides)
        return session.WaylandSessionSpec(**data)  # type: ignore[arg-type]

    def test_all_wayland_wms_and_syntax(self) -> None:
        """Verify all Wayland compositors render valid configs, XML, and `sh` scripts."""
        expected_files = {
            "sway": ["sway.conf", "sway-autotile.sh"],
            "labwc": ["labwc/themerc", "labwc/menu.xml", "labwc/rc.xml", "labwc/autostart"],
            "river": ["river.sh"],
            "hyprland": ["hyprland.conf"],
            "Hyprland": ["hyprland.conf"],
            "niri": ["niri.kdl"],
            "wayfire": ["wayfire.ini"],
            "dwl": ["dwl-startup.sh"],
            "hikari": ["hikari.conf"],
            "weston": ["weston.ini"],
            "cage": [],
        }
        self.assertEqual(set(expected_files), set(session.SESSION_WAYLAND_WMS))

        with tempfile.TemporaryDirectory() as tmp:
            for scheme in ("dark", "light"):
                for wm, rels in expected_files.items():
                    work = Path(tmp) / f"{scheme}-{wm} dir"
                    spec = self._make_spec(work, wm, scheme=scheme)
                    session.stage_wayland_session(spec)
                    _assert_mode(self, work, 0o700)

                    for script_name in ("term.sh", "browser.sh", "files.sh", "emacs.sh", "menu.sh", "status.sh", "bar-launch.sh"):
                        script = work / script_name
                        self.assertTrue(script.is_file(), msg=f"{wm}/{script_name} missing")
                        _assert_mode(self, script, 0o755)
                        _assert_sh_syntax(self, script)

                    self.assertTrue((work / "wofi.css").is_file())
                    self.assertTrue((work / "rofi.rasi").is_file())
                    bar_py = work / "wwm-bar.py"
                    self.assertTrue(bar_py.is_file())
                    _assert_mode(self, bar_py, 0o755)
                    bar_text = bar_py.read_text(encoding="utf-8")
                    self.assertIn("WWM_DSK_DIR", bar_text)
                    self.assertIn("sys.dont_write_bytecode = True", bar_text)

                    for rel in rels:
                        target = work / rel
                        self.assertTrue(target.is_file(), msg=f"{wm}/{rel} missing")
                        if target.suffix == ".sh" or target.name == "autostart":
                            _assert_mode(self, target, 0o755)
                            _assert_sh_syntax(self, target)
                        if target.suffix == ".xml":
                            ET.parse(target)

    def test_sway_and_labwc_feature_toggles(self) -> None:
        """Verify GTK3 bar, Xwayland, and swaybg toggles change generated output."""
        with tempfile.TemporaryDirectory() as tmp:
            sway_on = Path(tmp) / "sway-on"
            session.stage_wayland_session(self._make_spec(sway_on, "sway", enable_bar=True, has_xwayland=True))
            cfg_on = (sway_on / "sway.conf").read_text(encoding="utf-8")
            self.assertIn("xwayland enable\n", cfg_on)
            self.assertIn("gaps top 32\n", cfg_on)
            self.assertIn("bar-launch.sh", cfg_on)
            self.assertNotIn("status_command", cfg_on)
            self.assertIn("GDK_BACKEND=x11", (sway_on / "bar-launch.sh").read_text(encoding="utf-8"))
            self.assertIn("_desktop.sway_autotile", (sway_on / "sway-autotile.sh").read_text(encoding="utf-8"))

            sway_off = Path(tmp) / "sway-off"
            session.stage_wayland_session(self._make_spec(sway_off, "sway", enable_bar=False, has_xwayland=False))
            cfg_off = (sway_off / "sway.conf").read_text(encoding="utf-8")
            self.assertIn("xwayland disable\n", cfg_off)
            self.assertIn("status_command", cfg_off)
            self.assertFalse((sway_off / "wwm-bar.py").exists())
            self.assertFalse((sway_off / "bar-launch.sh").exists())

            labwc_plain = Path(tmp) / "labwc-plain"
            session.stage_wayland_session(
                self._make_spec(labwc_plain, "labwc", enable_bar=False, has_swaybg=False)
            )
            self.assertFalse((labwc_plain / "labwc" / "autostart").exists())

            hypr_wl = Path(tmp) / "hypr-wl"
            session.stage_wayland_session(self._make_spec(hypr_wl, "Hyprland", enable_bar=True, has_xwayland=False))
            launcher = (hypr_wl / "bar-launch.sh").read_text(encoding="utf-8")
            self.assertIn("GDK_BACKEND=wayland", launcher)
            self.assertIn("WWM_WM=hyprland", launcher)

    def test_xml_and_shell_escaping_and_rejections(self) -> None:
        """Verify special characters in paths are escaped and invalid inputs fail."""
        with tempfile.TemporaryDirectory() as tmp:
            nasty_dir = Path(tmp) / ("a&b 'c'" if os.name == "nt" else "a&b 'c' \"d\"")
            session.stage_wayland_session(self._make_spec(nasty_dir, "labwc"))
            ET.parse(nasty_dir / "labwc" / "rc.xml")
            ET.parse(nasty_dir / "labwc" / "menu.xml")
            _assert_sh_syntax(self, nasty_dir / "labwc" / "autostart")
            _assert_sh_syntax(self, nasty_dir / "status.sh")

            if os.name != "nt":
                nasty_niri = Path(tmp) / 'niri "x"'
                session.stage_wayland_session(self._make_spec(nasty_niri, "niri"))
                kdl = (nasty_niri / "niri.kdl").read_text(encoding="utf-8")
                self.assertIn('niri \\"x\\"', kdl)

            with self.assertRaises(ValueError):
                session.stage_wayland_session(self._make_spec(Path(tmp) / "bad", "not-a-wm"))
            self.assertFalse((Path(tmp) / "bad").exists())

            with self.assertRaises(ValueError):
                session.stage_wayland_session(self._make_spec(Path(tmp) / "nl", "sway", ui_font="Bad\nFont"))

            with self.assertRaises(ValueError):
                session.stage_wayland_session(self._make_spec(Path(tmp) / "qt", "sway", wm_term="foot 'unclosed"))


class TestX11SessionRendering(unittest.TestCase):
    """Validate all 10 X11 WM renderers, shared `themerc`, XML, and escaping."""

    def _make_spec(self, work_dir: Path, home_dir: Path, wm: str, **overrides: object) -> session.X11SessionSpec:
        """Build a baseline `X11SessionSpec` with optional field overrides."""
        data: dict[str, object] = {
            "work_dir": work_dir,
            "target_wm": wm,
            "scheme": "dark",
            "ui_font": _NASTY_FONT,
            "wm_term": "xterm",
            "dsk_dir": _DSK_PARENT,
            "python_bin": sys.executable,
            "home": str(home_dir),
            "enable_bar": True,
        }
        data.update(overrides)
        return session.X11SessionSpec(**data)  # type: ignore[arg-type]

    def test_all_x11_wms_and_themerc(self) -> None:
        """Verify all X11 WMs render valid configs, `border.width: 2`, and scripts."""
        expected_files = {
            "openbox": ["openbox/menu.xml", "openbox/rc.xml"],
            "cwm": ["cwmrc"],
            "fvwm3": ["fvwm.conf"],
            "fvwm": ["fvwm.conf"],
            "fluxbox": ["fluxbox/keys", "fluxbox/overlay", "fluxbox/apps", "fluxbox/init"],
            "icewm": ["icewm/preferences", "icewm/keys", "icewm/winoptions"],
            "jwm": ["jwm.xml"],
            "pekwm": ["pekwm/config", "pekwm/keys", "pekwm/autoproperties"],
            "dwm": [],
            "twm": [],
            "matchbox": [],
            "matchbox-window-manager": [],
        }
        self.assertEqual(set(expected_files), set(session.SESSION_X11_WMS))

        with tempfile.TemporaryDirectory() as tmp:
            for scheme, expected_bg in (("dark", "#1e222a"), ("light", "#f6f5f4")):
                for wm, rels in expected_files.items():
                    home = Path(tmp) / f"home-{scheme}-{wm}"
                    work = Path(tmp) / f"work-{scheme}-{wm} dir"
                    session.stage_x11_session(self._make_spec(work, home, wm, scheme=scheme))
                    _assert_mode(self, work, 0o700)

                    themerc = home / ".local" / "share" / "themes" / "xwm-kiosk" / "openbox-3" / "themerc"
                    self.assertTrue(themerc.is_file(), msg=f"{wm}: missing themerc")
                    theme_text = themerc.read_text(encoding="utf-8")
                    self.assertIn("border.width: 2\n", theme_text)
                    self.assertIn(f"window.inactive.title.bg.color: {expected_bg}\n", theme_text)

                    for script_name in ("term.sh", "browser.sh", "files.sh", "emacs.sh", "menu.sh", "bar-launch.sh"):
                        script = work / script_name
                        self.assertTrue(script.is_file(), msg=f"{wm}/{script_name} missing")
                        _assert_mode(self, script, 0o755)
                        _assert_sh_syntax(self, script)

                    self.assertNotIn("GDK_BACKEND", (work / "emacs.sh").read_text(encoding="utf-8"))
                    bar_launch = (work / "bar-launch.sh").read_text(encoding="utf-8")
                    self.assertIn("GDK_BACKEND=x11", bar_launch)
                    self.assertNotIn("wwm-bar.log", bar_launch)

                    for rel in rels:
                        target = work / rel
                        self.assertTrue(target.is_file(), msg=f"{wm}/{rel} missing")
                        if target.suffix == ".xml":
                            ET.parse(target)

    def test_x11_bar_disabled_and_invalid_inputs(self) -> None:
        """Verify disabled bar omits bar files and invalid WM fails without writes."""
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "home"
            work = Path(tmp) / "work"
            session.stage_x11_session(self._make_spec(work, home, "dwm", enable_bar=False))
            self.assertFalse((work / "wwm-bar.py").exists())
            self.assertFalse((work / "bar-launch.sh").exists())

            bad_home = Path(tmp) / "bad-home"
            with self.assertRaises(ValueError):
                session.stage_x11_session(self._make_spec(Path(tmp) / "bad", bad_home, "unknown"))
            with self.assertRaises(ValueError):
                session.stage_x11_session(self._make_spec(Path(tmp) / "empty", bad_home, ""))
            self.assertFalse(bad_home.exists())

            with self.assertRaises(ValueError):
                session.stage_x11_session(self._make_spec(Path(tmp) / "nl", bad_home, "openbox", home="bad\nhome"))


class TestSessionCliDispatch(unittest.TestCase):
    """Validate `_desktop.cli` dispatch for `session` subcommands."""

    def _run_cli(self, argv: list[str]) -> tuple[int, str, str]:
        """Invoke `cli.main(argv)` capturing stdout and stderr."""
        out = io.StringIO()
        err = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = cli.main(argv)
        return code, out.getvalue(), err.getvalue()

    def test_mkdtemp_and_render_subcommands(self) -> None:
        """Verify `session mkdtemp`, `render-wayland`, and `render-x11` succeed via CLI."""
        with tempfile.TemporaryDirectory() as tmp:
            code, out, err = self._run_cli(["session", "mkdtemp", "--", tmp, "wwm-session-"])
            self.assertEqual(code, 0, msg=err)
            w_dir = Path(out.strip())
            self.assertTrue(w_dir.is_dir())
            self.assertTrue(w_dir.name.startswith("wwm-session-"))

            code, _, err = self._run_cli(
                [
                    "session",
                    "render-wayland",
                    "--",
                    "--work-dir",
                    str(w_dir),
                    "--wm=sway",
                    "--scheme=light",
                    "--ui-font=Inter",
                    "--dsk-dir",
                    _DSK_PARENT,
                    "--gtk3=no",
                    "--has-xwayland",
                ]
            )
            self.assertEqual(code, 0, msg=err)
            self.assertTrue((w_dir / "sway.conf").is_file())
            self.assertFalse((w_dir / "wwm-bar.py").exists())

            x_dir = Path(tmp) / "x-work"
            x_home = Path(tmp) / "x-home"
            code, _, err = self._run_cli(
                [
                    "session",
                    "render-x11",
                    "--",
                    "--work-dir",
                    str(x_dir),
                    "--wm=jwm",
                    "--home",
                    str(x_home),
                    "--dsk-dir",
                    _DSK_PARENT,
                    "--gtk3=yes",
                ]
            )
            self.assertEqual(code, 0, msg=err)
            ET.parse(x_dir / "jwm.xml")
            self.assertTrue((x_dir / "wwm-bar.py").is_file())
            self.assertTrue((x_home / ".local" / "share" / "themes" / "xwm-kiosk" / "openbox-3" / "themerc").is_file())

    def test_cli_errors_and_zero_bytecode(self) -> None:
        """Verify unknown subcommands, invalid WMs, and newlines return exit code 1."""
        with tempfile.TemporaryDirectory() as tmp:
            code, _, err = self._run_cli(["session", "bogus"])
            self.assertEqual(code, 1)
            self.assertIn("Subcomando session desconhecido", err)

            code, _, err = self._run_cli(
                ["session", "render-wayland", "--", "--work-dir", tmp, "--wm=bogus"]
            )
            self.assertEqual(code, 1)
            self.assertIn("não suportado", err)

            code, _, err = self._run_cli(
                ["session", "render-x11", "--", "--work-dir", tmp, "--wm=openbox", "--ui-font=a\nb"]
            )
            self.assertEqual(code, 1)
            self.assertIn("quebras de linha", err)

        pycache = Path(_DSK_PARENT) / "_desktop" / "__pycache__"
        self.assertFalse(pycache.exists())


if __name__ == "__main__":
    unittest.main()
