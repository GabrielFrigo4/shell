# ----------------------------------------------------------------
# Module: Unit Tests for Desktop Kiosk Core (_desktop.kiosk)
# ----------------------------------------------------------------
"""Unit tests for `_desktop` palette, kiosk renderers, tabwatch, and tabbar."""

from __future__ import annotations

import contextlib
import io
import os
import stat
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
_DSK_PARENT = str(Path(__file__).resolve().parent.parent / "library" / "desktop")
if _DSK_PARENT not in sys.path:
    sys.path.insert(0, _DSK_PARENT)

from _desktop import cli, kiosk, palette, sway_tabwatch, xgui_tabbar  # noqa: E402

_NASTY_FONT = 'Font "A&B" <10> \\ Slash'
_IS_WINDOWS = os.name == "nt" or sys.platform.startswith(("win", "cygwin", "msys"))


class TestDesktopPalette(unittest.TestCase):
    """Validate dark/light palette normalization and Openbox `themerc` output."""

    def test_normalize_and_get_palette(self) -> None:
        """Verify scheme normalization defaults to dark and matches light."""
        self.assertEqual(palette.normalize_scheme(None), "dark")
        self.assertEqual(palette.normalize_scheme("DARK"), "dark")
        self.assertEqual(palette.normalize_scheme("  LiGhT "), "light")
        self.assertIs(palette.get_palette("light"), palette.LIGHT_PALETTE)
        self.assertIs(palette.get_palette("unknown"), palette.DARK_PALETTE)

    def test_bare_token_and_invalid_attr(self) -> None:
        """Verify `.bare()` strips leading `#` and rejects unknown attributes."""
        self.assertEqual(palette.DARK_PALETTE.bare("accent"), "3daee9")
        self.assertEqual(palette.LIGHT_PALETTE.bare("root"), "f6f5f4")
        with self.assertRaises(AttributeError):
            palette.DARK_PALETTE.bare("nonexistent")

    def test_render_openbox_themerc(self) -> None:
        """Verify Openbox `themerc` clamps negative borders and applies palette."""
        rendered = palette.render_openbox_themerc(palette.LIGHT_PALETTE, border_width=-4)
        self.assertIn("border.width: 0\n", rendered)
        self.assertIn("window.active.title.bg.color: #ffffff\n", rendered)
        self.assertIn("menu.items.active.bg.color: #3daee9\n", rendered)
        self.assertTrue(rendered.endswith("\n"))


class TestKioskWaylandRendering(unittest.TestCase):
    """Validate all Wayland kiosk staging outputs, escaping, and shell syntax."""

    def _make_spec(self, work_dir: Path, wm: str, **overrides: object) -> kiosk.WaylandKioskSpec:
        """Build a baseline `WaylandKioskSpec` with optional field overrides."""
        data: dict[str, object] = {
            "work_dir": work_dir,
            "target_wm": wm,
            "app": "emacs",
            "app_args": ("-Q", "--eval", "(message \"hi 'there'\")"),
            "is_terminal": False,
            "has_xwayland": True,
            "scheme": "dark",
            "ui_font": _NASTY_FONT,
            "cursor_theme": "Adwaita",
            "cursor_size": "24",
            "shell_bin": "/bin/sh",
            "dsk_dir": _DSK_PARENT,
            "python_bin": sys.executable,
            "home": str(work_dir / "home"),
            "xdg_config_home": str(work_dir / "cfg"),
            "xdg_data_home": str(work_dir / "data"),
            "profile_repo_dir": str(work_dir / "profile"),
        }
        data.update(overrides)
        return kiosk.WaylandKioskSpec(**data)  # type: ignore[arg-type]

    def test_all_wayland_wms_render_cleanly(self) -> None:
        """Verify every supported Wayland compositor stages valid files and scripts."""
        expected_files = {
            "sway": ["sway-gui.conf", "wgui-tabwatch.sh"],
            "labwc": ["labwc-gui/themerc", "labwc-gui/menu.xml", "labwc-gui/rc.xml"],
            "river": ["river-gui.sh"],
            "hyprland": ["hyprland-gui.conf"],
            "Hyprland": ["hyprland-gui.conf"],
            "niri": ["niri-gui.kdl"],
            "wayfire": ["wayfire-gui.ini"],
            "dwl": ["dwl-gui.sh"],
            "hikari": ["hikari-gui.conf"],
            "weston": ["weston-gui.ini"],
            "cage": [],
        }
        self.assertEqual(set(expected_files), set(kiosk.WAYLAND_WMS))

        with tempfile.TemporaryDirectory() as tmp:
            for wm, rel_paths in expected_files.items():
                wdir = Path(tmp) / wm
                kiosk.stage_wayland_kiosk(self._make_spec(wdir, wm))
                for base in ("wayland-runner.sh", "wayland-entry.sh", *rel_paths):
                    target = wdir / base
                    self.assertTrue(target.is_file(), f"missing {base} for {wm}")
                    if base.endswith(".xml"):
                        ET.fromstring(target.read_text(encoding="utf-8"))
                    if base.endswith(".sh") and not _IS_WINDOWS:
                        res = subprocess.run(["sh", "-n", str(target)], capture_output=True, text=True, check=False)
                        self.assertEqual(res.returncode, 0, f"{wm}/{base}: {res.stderr}")
                if not _IS_WINDOWS:
                    self.assertEqual(stat.S_IMODE(wdir.stat().st_mode), 0o700)

    def test_sway_config_no_duplicate_border_directives(self) -> None:
        """Verify Sway config does not duplicate default border directives."""
        with tempfile.TemporaryDirectory() as tmp:
            wdir = Path(tmp) / "sway"
            kiosk.stage_wayland_kiosk(self._make_spec(wdir, "sway", has_xwayland=False))
            cfg = (wdir / "sway-gui.conf").read_text(encoding="utf-8")
            self.assertEqual(cfg.count("default_border "), 1)
            self.assertEqual(cfg.count("default_floating_border "), 1)
            self.assertIn("xwayland disable\n", cfg)

    def test_rejects_unsupported_wm_and_newlines(self) -> None:
        """Verify invalid WM names and embedded newlines raise `ValueError`."""
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaises(ValueError):
                kiosk.stage_wayland_kiosk(self._make_spec(Path(tmp) / "bad", "nonexistent"))
            with self.assertRaises(ValueError):
                kiosk.stage_wayland_kiosk(self._make_spec(Path(tmp) / "nl", "sway", ui_font="Bad\nexec evil"))

    def test_sync_foot_config_xdg_and_idempotent(self) -> None:
        """Verify `foot.ini` sync respects XDG, skips unchanged writes, and never appends."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            home = root / "home"
            xdg_cfg = root / "xdg_cfg"
            xdg_data = root / "xdg_data"
            prof = root / "profile"
            src = prof / "terminals" / "foot" / "foot.ini"
            src.parent.mkdir(parents=True)
            payload = "[main]\nfont=JetBrainsMono:size=11\n\n[colors]\nalpha=1.0\n"
            src.write_text(payload, encoding="utf-8")

            written = kiosk.sync_foot_config(str(home), str(xdg_cfg), str(xdg_data), str(prof))
            dest = xdg_cfg / "foot" / "foot.ini"
            self.assertEqual(written, dest)
            self.assertEqual(dest.read_text(encoding="utf-8"), payload)
            self.assertNotIn("dpi-aware=no", dest.read_text(encoding="utf-8"))

            second = kiosk.sync_foot_config(str(home), str(xdg_cfg), str(xdg_data), str(prof))
            self.assertIsNone(second)


class TestKioskX11Rendering(unittest.TestCase):
    """Validate all X11 kiosk staging outputs, XML escaping, and cookie generation."""

    def _make_spec(self, work_dir: Path, wm: str, **overrides: object) -> kiosk.X11KioskSpec:
        """Build a baseline `X11KioskSpec` with optional field overrides."""
        data: dict[str, object] = {
            "work_dir": work_dir,
            "target_wm": wm,
            "is_terminal": False,
            "scheme": "light",
            "prefer_dark": "0",
            "ui_font": _NASTY_FONT,
            "gtk_theme": "adw-gtk3",
            "icon_theme": "Adwaita",
            "cursor_theme": "Adwaita",
            "cursor_size": "24",
            "xcursor_path": "/usr/share/icons",
            "xdg_current_desktop": "GNOME",
            "desktop_session": "gnome",
            "adw_color_scheme": "default",
            "shell_bin": "/bin/sh",
            "log_dir": str(work_dir / "logs"),
            "persistent_log": str(work_dir / "logs" / "xorg-kiosk.log"),
            "picom_cfg": str(work_dir / "picom.conf"),
            "dsk_dir": _DSK_PARENT,
            "python_bin": sys.executable,
            "home": str(work_dir / "home"),
            "xdg_data_home": str(work_dir / "data"),
            "root_pixmap_block": 'xsetroot -solid "#f6f5f4" || true\n',
            "compositor_block": 'echo comp > "/dev/null"\n',
            "enable_tabbar": True,
        }
        data.update(overrides)
        return kiosk.X11KioskSpec(**data)  # type: ignore[arg-type]

    def test_all_x11_wms_and_fallback(self) -> None:
        """Verify every X11 WM branch and fallback produce valid configs and scripts."""
        expected_files = {
            "": [],
            "openbox": ["openbox-gui.xml"],
            "cwm": ["cwm-gui.conf"],
            "dwm": [],
            "fvwm3": ["fvwm-gui.cfg"],
            "fvwm": ["fvwm-gui.cfg"],
            "fluxbox": ["fluxbox-gui/keys", "fluxbox-gui/init"],
            "icewm": ["icewm-gui/preferences"],
            "jwm": ["jwm-gui.rc"],
            "pekwm": ["pekwm-gui.cfg"],
            "twm": [],
            "matchbox": [],
            "matchbox-window-manager": [],
        }
        self.assertEqual(set(expected_files), set(kiosk.X11_WMS))

        with tempfile.TemporaryDirectory() as tmp:
            for wm, rel_paths in expected_files.items():
                wdir = Path(tmp) / (wm or "fallback")
                kiosk.stage_x11_kiosk(self._make_spec(wdir, wm))
                xinit = wdir / "xinit-gui.sh"
                cookie = (wdir / "xauth-cookie").read_text(encoding="utf-8").strip()
                self.assertEqual(len(cookie), 32)
                self.assertTrue(all(ch in "0123456789abcdef" for ch in cookie))
                self.assertTrue((wdir / "xsettingsd-gui.conf").is_file())
                self.assertTrue(xinit.is_file())
                theme_file = wdir / "data" / "themes" / "xgui-kiosk" / "openbox-3" / "themerc"
                self.assertTrue(theme_file.is_file())

                for rel in rel_paths:
                    cfg = wdir / rel
                    self.assertTrue(cfg.is_file(), f"missing {rel} for {wm}")
                    if rel.endswith((".xml", ".rc")):
                        ET.fromstring(cfg.read_text(encoding="utf-8"))

                xinit_text = xinit.read_text(encoding="utf-8")
                self.assertNotIn("eval ", xinit_text)
                self.assertIn("_desktop.xgui_tabbar", xinit_text)
                if wm == "matchbox":
                    self.assertIn("matchbox -use_titlebar no", xinit_text)
                if not _IS_WINDOWS:
                    self.assertEqual(stat.S_IMODE((wdir / "xauth-cookie").stat().st_mode), 0o600)
                    res = subprocess.run(["sh", "-n", str(xinit)], capture_output=True, text=True, check=False)
                    self.assertEqual(res.returncode, 0, f"{wm}/xinit: {res.stderr}")

    def test_has_gtk3_explicit_modes(self) -> None:
        """Verify explicit `yes`/`no` modes bypass GI probing."""
        self.assertTrue(kiosk.has_gtk3("yes"))
        self.assertFalse(kiosk.has_gtk3("no"))


class TestSwayTabwatchHelpers(unittest.TestCase):
    """Validate pure Sway IPC tree traversal and layout transition helpers."""

    def test_tree_traversal_and_transitions(self) -> None:
        """Verify leaf counting ignores bars and switches between tabbed and single."""
        single_tree = {
            "type": "root",
            "nodes": [
                {
                    "type": "workspace",
                    "id": 1,
                    "name": "__i3_scratch",
                    "nodes": [{"pid": 9, "focused": True}],
                },
                {
                    "type": "workspace",
                    "id": 2,
                    "name": "1",
                    "layout": "splith",
                    "nodes": [
                        {"pid": 100, "app_id": "foot", "focused": True},
                        {"pid": 101, "app_id": "wwm-bar", "focused": False},
                    ],
                },
            ],
        }
        cmd, key = sway_tabwatch.compute_layout_command(single_tree, None)
        self.assertEqual(cmd, sway_tabwatch.SINGLE_CMD)
        self.assertEqual(key, (2, "single", 1))
        cmd2, key2 = sway_tabwatch.compute_layout_command(single_tree, key)
        self.assertIsNone(cmd2)
        self.assertEqual(key2, key)

        single_tree["nodes"][1]["nodes"].append({"pid": 102, "app_id": "emacs", "focused": False})  # type: ignore[index]
        cmd3, key3 = sway_tabwatch.compute_layout_command(single_tree, key2)
        self.assertEqual(cmd3, sway_tabwatch.TABBED_CMD)
        self.assertEqual(key3, (2, "tabbed", 2))

        single_tree["nodes"][1]["layout"] = "tabbed"  # type: ignore[index]
        cmd4, _ = sway_tabwatch.compute_layout_command(single_tree, key3)
        self.assertIsNone(cmd4)


class TestXguiTabbarHelpers(unittest.TestCase):
    """Validate GTK-free parsing, CSS escaping, and geometry helpers."""

    def test_css_escaping_and_palette(self) -> None:
        """Verify CSS escapes quotes/backslashes, strips newlines, and switches palette."""
        css = xgui_tabbar.build_tabbar_css("light", 'My "Font"\n\\X')
        self.assertIn('font-family: "My \\"Font\\"\\\\X",', css)
        self.assertIn("background-color: #f6f5f4;", css)
        self.assertNotIn("\nX", css)

    def test_clamp_and_geometry_parsing(self) -> None:
        """Verify frame extent subtraction clamps to 64 and geometry parses cleanly."""
        self.assertEqual(xgui_tabbar.clamp_client_bounds(1920, 1052, (2, 2, 0, 2)), (1916, 1050))
        self.assertEqual(xgui_tabbar.clamp_client_bounds(50, 50, (10, 10, 10, 10)), (64, 64))
        self.assertEqual(
            xgui_tabbar.parse_xdotool_geometry("WINDOW=1\nX=-4\nY=28\nWIDTH=800\nHEIGHT=600\n"),
            (-4, 28, 800, 600),
        )
        self.assertIsNone(xgui_tabbar.parse_xdotool_geometry("X=0\nY=0\n"))

    def test_xprop_wmctrl_and_xdotool_parsers(self) -> None:
        """Verify window filtering and fallback parsers ignore self and invalid entries."""
        self.assertEqual(xgui_tabbar.parse_xprop_title('_NET_WM_NAME(UTF8_STRING) = "Emacs"\n'), "Emacs")
        self.assertIsNone(xgui_tabbar.parse_xprop_title('_NET_WM_NAME:  not found.\n'))

        self.assertTrue(xgui_tabbar.is_xprop_normal_window('_NET_WM_WINDOW_TYPE(ATOM) = _NET_WM_WINDOW_TYPE_NORMAL\n'))
        self.assertFalse(xgui_tabbar.is_xprop_normal_window('WM_CLASS(STRING) = "xgui-tabbar", "xgui-tabbar"\n'))
        self.assertFalse(xgui_tabbar.is_xprop_normal_window('_NET_WM_WINDOW_TYPE(ATOM) = _NET_WM_WINDOW_TYPE_DIALOG\n'))
        self.assertFalse(xgui_tabbar.is_xprop_normal_window('WM_TRANSIENT_FOR(WINDOW): window id # 0x10\n'))
        self.assertFalse(xgui_tabbar.is_xprop_normal_window('window state: Withdrawn\n'))
        self.assertFalse(xgui_tabbar.is_xprop_normal_window('xprop: error: BadWindow\n'))

        root_out = "_NET_CLIENT_LIST(WINDOW): window id # 0x10, 0x20, 0x10\n_NET_ACTIVE_WINDOW(WINDOW): window id # 0x20\n"
        self.assertEqual(xgui_tabbar.parse_xprop_root_clients(root_out, self_xid=0x10), ([0x20], 0x20))

        wmctrl_out = "0x00000010  0 host Alpha\n0x00000020  0 host Beta Title\nbad line\n"
        self.assertEqual(
            xgui_tabbar.parse_wmctrl_windows(wmctrl_out, self_xid=0x10),
            ([0x20], {0x20: "Beta Title"}),
        )
        self.assertEqual(xgui_tabbar.parse_xdotool_ids("10\n20\n20\nabc\n0\n", self_xid=10), [20])

    def test_run_tabbar_returns_zero_without_gtk(self) -> None:
        """Verify `run_tabbar` exits cleanly when GTK 3 is unavailable."""
        with mock.patch.object(xgui_tabbar, "_load_gtk_and_xlib", return_value=None):
            self.assertEqual(xgui_tabbar.run_tabbar(), 0)


class TestKioskCliDispatch(unittest.TestCase):
    """Validate `_desktop.cli` kiosk subcommand parsing and dispatch."""

    def test_cli_mkdtemp_and_render(self) -> None:
        """Verify `mkdtemp`, `render-wayland`, and `render-x11` dispatch end-to-end."""
        with tempfile.TemporaryDirectory() as tmp:
            stdout = io.StringIO()
            with contextlib.redirect_stdout(stdout):
                rc = cli.main(["kiosk", "mkdtemp", "--", tmp])
            self.assertEqual(rc, 0)
            wdir = Path(stdout.getvalue().strip())
            self.assertTrue(wdir.is_dir())

            rc_w = cli.main(
                [
                    "kiosk",
                    "render-wayland",
                    "--",
                    "--work-dir",
                    str(wdir),
                    "--wm=cage",
                    "--app=emacs",
                    "--",
                    "-Q",
                    "--debug-init",
                ]
            )
            self.assertEqual(rc_w, 0)
            entry = (wdir / "wayland-entry.sh").read_text(encoding="utf-8")
            self.assertIn("-Q --debug-init", entry)

            xdir = Path(tmp) / "x11"
            xdir.mkdir()
            root_inc = xdir / "root.inc"
            comp_inc = xdir / "comp.inc"
            root_inc.write_text('echo root > "/dev/null"\n', encoding="utf-8")
            comp_inc.write_text('echo comp > "/dev/null"\n', encoding="utf-8")
            rc_x = cli.main(
                [
                    "kiosk",
                    "render-x11",
                    "--",
                    "--work-dir",
                    str(xdir),
                    "--wm=openbox",
                    "--log-dir",
                    str(xdir),
                    "--persistent-log",
                    str(xdir / "x.log"),
                    "--root-pixmap-file",
                    str(root_inc),
                    "--compositor-file",
                    str(comp_inc),
                    "--gtk3=no",
                    "--is-terminal",
                ]
            )
            self.assertEqual(rc_x, 0)
            xinit = (xdir / "xinit-gui.sh").read_text(encoding="utf-8")
            self.assertIn('echo root > "/dev/null"', xinit)
            self.assertNotIn("_desktop.xgui_tabbar", xinit)
            self.assertIn('elif [ "1" -eq 1 ]; then', xinit)

            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                self.assertNotEqual(cli.main(["kiosk", "unknown"]), 0)
                self.assertNotEqual(cli.main(["kiosk", "render-wayland", "--", "--wm=cage"]), 0)

    def test_no_bytecode_created(self) -> None:
        """Verify `_desktop` contains no `__pycache__` artifacts during testing."""
        self.assertFalse((Path(_DSK_PARENT) / "_desktop" / "__pycache__").exists())


if __name__ == "__main__":
    unittest.main()
