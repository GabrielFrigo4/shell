# ----------------------------------------------------------------
# Module: Unit Tests for Desktop Session Runtime Helpers
# ----------------------------------------------------------------
"""Unit tests for `_desktop` `x11_root`, `sway_autotile`, `openbox_menu`, and `wwm_bar`."""

from __future__ import annotations

import os
import stat
import sys
import tempfile
import types
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
_DSK_PARENT = str(Path(__file__).resolve().parent.parent / "library" / "desktop")
if _DSK_PARENT not in sys.path:
    sys.path.insert(0, _DSK_PARENT)

from _desktop import openbox_menu, sway_autotile, wwm_bar, x11_root  # noqa: E402

_IS_WINDOWS = os.name == "nt" or sys.platform.startswith(("win", "cygwin", "msys"))


class TestX11Root(unittest.TestCase):
    """Validate hex color parsing, shared library lookup, and best-effort X11 setup."""

    def test_normalize_hex_color(self) -> None:
        """Verify valid hex strings parse to RGB tuples and invalid inputs return `None`."""
        self.assertEqual(x11_root.normalize_hex_color("#181b20"), (0x18, 0x1B, 0x20))
        self.assertEqual(x11_root.normalize_hex_color("  f6F5f4 "), (0xF6, 0xF5, 0xF4))
        self.assertIsNone(x11_root.normalize_hex_color(None))
        self.assertIsNone(x11_root.normalize_hex_color(""))
        self.assertIsNone(x11_root.normalize_hex_color("#fff"))
        self.assertIsNone(x11_root.normalize_hex_color("#12345z"))

    def test_find_shared_library_prefers_ctypes_then_glob(self) -> None:
        """Verify `find_shared_library` returns `ctypes.util` result before probing globs."""
        with mock.patch("ctypes.util.find_library", return_value="libX11.so.6"):
            self.assertEqual(x11_root.find_shared_library("X11", ()), "libX11.so.6")
        with (
            mock.patch("ctypes.util.find_library", return_value=None),
            mock.patch("glob.glob", side_effect=[[], ["/usr/lib/libX11.so.6.4", "/usr/lib/libX11.so"]]),
        ):
            self.assertEqual(
                x11_root.find_shared_library("X11", ("/none/*", "/usr/lib/libX11.so*")),
                "/usr/lib/libX11.so",
            )
        with (
            mock.patch("ctypes.util.find_library", side_effect=OSError("unavailable")),
            mock.patch("glob.glob", return_value=[]),
        ):
            self.assertIsNone(x11_root.find_shared_library("X11", ("/none/*",)))

    def test_set_xcursor_root_missing_libs_and_success(self) -> None:
        """Verify `set_xcursor_root` handles missing libraries and closes the display on success."""
        with mock.patch.object(x11_root, "find_shared_library", return_value=None):
            self.assertFalse(x11_root.set_xcursor_root())

        libx11 = mock.MagicMock()
        libx11.XOpenDisplay.return_value = 0x100
        libx11.XDefaultRootWindow.return_value = 42
        libxc = mock.MagicMock()
        libxc.XcursorLibraryLoadCursor.return_value = 7

        with (
            mock.patch.object(x11_root, "find_shared_library", side_effect=["/a/x11", "/a/xc"]),
            mock.patch("ctypes.CDLL", side_effect=[libx11, libxc]),
        ):
            self.assertTrue(x11_root.set_xcursor_root(b"left_ptr"))
        libx11.XDefineCursor.assert_called_once_with(0x100, 42, 7)
        libx11.XFreeCursor.assert_called_once_with(0x100, 7)
        libx11.XFlush.assert_called_once_with(0x100)
        libx11.XCloseDisplay.assert_called_once_with(0x100)

    def test_set_xcursor_root_closes_display_when_cursor_missing(self) -> None:
        """Verify `set_xcursor_root` returns `False` and closes display when cursor load returns 0."""
        libx11 = mock.MagicMock()
        libx11.XOpenDisplay.return_value = 0x200
        libxc = mock.MagicMock()
        libxc.XcursorLibraryLoadCursor.return_value = 0

        with (
            mock.patch.object(x11_root, "find_shared_library", side_effect=["/a/x11", "/a/xc"]),
            mock.patch("ctypes.CDLL", side_effect=[libx11, libxc]),
        ):
            self.assertFalse(x11_root.set_xcursor_root())
        libx11.XCloseDisplay.assert_called_once_with(0x200)

    def test_set_root_pixmap_invalid_and_mocked_xlib(self) -> None:
        """Verify `set_root_pixmap` rejects invalid colors and writes pixmap atoms with fake `Xlib`."""
        self.assertFalse(x11_root.set_root_pixmap("nope"))

        with mock.patch.dict(sys.modules, {"Xlib": None}):
            self.assertFalse(x11_root.set_root_pixmap("#112233"))

        fake_conn = mock.MagicMock()
        fake_screen = mock.MagicMock()
        fake_screen.root_depth = 24
        fake_screen.default_colormap.alloc_color.return_value = types.SimpleNamespace(pixel=99)
        fake_pixmap = mock.MagicMock()
        fake_pixmap.id = 555
        fake_screen.root.create_pixmap.return_value = fake_pixmap
        fake_conn.screen.return_value = fake_screen
        fake_conn.intern_atom.side_effect = [11, 12]

        fake_xlib = types.ModuleType("Xlib")
        fake_xlib.X = types.SimpleNamespace(RetainPermanent=2)
        fake_xlib.Xatom = types.SimpleNamespace(PIXMAP=20)
        fake_xlib.display = types.SimpleNamespace(Display=mock.Mock(return_value=fake_conn))
        fake_err = types.ModuleType("Xlib.error")

        class _FakeXError(Exception):
            """Stub Xlib error class."""

        fake_err.XError = _FakeXError

        with mock.patch.dict(sys.modules, {"Xlib": fake_xlib, "Xlib.error": fake_err}):
            self.assertTrue(x11_root.set_root_pixmap("#102030"))
        fake_screen.default_colormap.alloc_color.assert_called_once_with(0x10 * 257, 0x20 * 257, 0x30 * 257)
        fake_conn.set_close_down_mode.assert_called_once_with(2)
        fake_conn.sync.assert_called_once_with()
        fake_conn.close.assert_called_once_with()

    def test_main_always_returns_zero(self) -> None:
        """Verify CLI entrypoint forwards the color argument and always returns `0`."""
        with mock.patch.object(x11_root, "apply_x11_root", return_value=(False, False)) as apply_mock:
            self.assertEqual(x11_root.main(["#abcdef"]), 0)
            apply_mock.assert_called_once_with("#abcdef")


class TestSwayAutotile(unittest.TestCase):
    """Validate Sway IPC focus traversal and split-direction decisions."""

    def test_find_focused_with_parent(self) -> None:
        """Verify nested and floating focused nodes return their immediate parent."""
        leaf = {"id": 9, "type": "con", "focused": True}
        parent = {"id": 2, "type": "workspace", "nodes": [], "floating_nodes": [leaf]}
        root = {"id": 1, "type": "root", "nodes": [parent]}
        self.assertEqual(sway_autotile.find_focused_with_parent(root), (leaf, parent))
        self.assertIsNone(sway_autotile.find_focused_with_parent({"id": 1, "nodes": []}))

    def test_compute_split_command_orientation_and_dedup(self) -> None:
        """Verify wide containers pick `splith`, tall pick `splitv`, and repeats are skipped."""
        wide_tree = {
            "id": 1,
            "layout": "splith",
            "nodes": [{"id": 10, "type": "con", "focused": True, "rect": {"width": 800, "height": 600}}],
        }
        key1, cmd1 = sway_autotile.compute_split_command(wide_tree)
        self.assertEqual((key1, cmd1), ((10, "splith"), "splith"))
        self.assertEqual(sway_autotile.compute_split_command(wide_tree, key1), ((10, "splith"), None))

        tall_tree = {
            "id": 1,
            "layout": "splith",
            "nodes": [{"id": 10, "type": "con", "focused": True, "rect": {"width": 400, "height": 900}}],
        }
        self.assertEqual(sway_autotile.compute_split_command(tall_tree, key1), ((10, "splitv"), "splitv"))

    def test_compute_split_command_skips_ignored_and_tabbed(self) -> None:
        """Verify fullscreen, ignored apps, stacked/tabbed parents, and non-con nodes are skipped."""
        cases = [
            {"id": 1, "nodes": [{"id": 2, "type": "workspace", "focused": True, "rect": {"width": 10, "height": 5}}]},
            {"id": 1, "nodes": [{"id": 2, "type": "con", "focused": True, "fullscreen_mode": 1, "rect": {"width": 10, "height": 5}}]},
            {"id": 1, "nodes": [{"id": 2, "type": "con", "focused": True, "app_id": "rofi", "rect": {"width": 10, "height": 5}}]},
            {"id": 1, "layout": "tabbed", "nodes": [{"id": 2, "type": "con", "focused": True, "rect": {"width": 10, "height": 5}}]},
            {"id": 1, "layout": "stacked", "nodes": [{"id": 2, "type": "con", "focused": True, "rect": {"width": 10, "height": 5}}]},
            {"id": 1, "nodes": [{"id": 2, "type": "con", "focused": True, "rect": {"width": 0, "height": 10}}]},
        ]
        for tree in cases:
            self.assertEqual(sway_autotile.compute_split_command(tree, (99, "splith")), ((99, "splith"), None))

    def test_sync_split_dispatches_only_on_change(self) -> None:
        """Verify `sync_split` invokes dispatch callback only when the command changes."""
        tree = {
            "id": 1,
            "nodes": [{"id": 5, "type": "con", "focused": True, "rect": {"width": 640, "height": 480}}],
        }
        sent: list[str] = []
        key = sway_autotile.sync_split(None, fetch_tree=lambda: tree, dispatch=sent.append)
        self.assertEqual(key, (5, "splith"))
        self.assertEqual(sent, ["splith"])
        key2 = sway_autotile.sync_split(key, fetch_tree=lambda: tree, dispatch=sent.append)
        self.assertEqual(key2, key)
        self.assertEqual(sent, ["splith"])
        self.assertEqual(sway_autotile.sync_split(key, fetch_tree=lambda: None, dispatch=sent.append), key)


class TestOpenboxMenu(unittest.TestCase):
    """Validate XDG desktop scanning, XML escaping, and atomic Openbox menu generation."""

    def test_default_application_dirs_honors_xdg_and_deduplicates(self) -> None:
        """Verify custom `XDG_DATA_HOME` comes first and default paths are deduplicated."""
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "home"
            xdg = Path(tmp) / "xdg"
            dirs = openbox_menu.default_application_dirs(str(home), str(xdg))
            self.assertEqual(dirs[0], xdg / "applications")
            self.assertEqual(dirs[1], xdg / "flatpak" / "exports" / "share" / "applications")
            self.assertEqual(dirs[2], home / ".local" / "share" / "applications")
            self.assertEqual(len(dirs), len({str(p) for p in dirs}))

            same = openbox_menu.default_application_dirs(str(home), str(home / ".local" / "share"))
            self.assertEqual(len(same), len({str(p) for p in same}))

    def test_xml_escape_strip_and_extract_binary(self) -> None:
        """Verify XML escaping, placeholder stripping, and `env` prefix skipping."""
        self.assertEqual(
            openbox_menu.xml_escape("""A & <B> "C" 'D'"""),
            "A &amp; &lt;B&gt; &quot;C&quot; &apos;D&apos;",
        )
        self.assertEqual(
            openbox_menu.strip_field_codes("flatpak run --file-forwarding @@u %U @@"),
            "flatpak run --file-forwarding",
        )
        self.assertEqual(openbox_menu.extract_binary("env FOO=1 BAR=2 -- firefox %u"), "firefox")
        self.assertEqual(openbox_menu.extract_binary("FOO=bar kitty"), "kitty")
        self.assertIsNone(openbox_menu.extract_binary("env ONLY=1"))
        self.assertIsNone(openbox_menu.extract_binary(""))

    def test_parse_desktop_entry_and_classify(self) -> None:
        """Verify only `[Desktop Entry]` first-seen keys are kept and categories map cleanly."""
        sample = (
            "[Desktop Entry]\n"
            "Type=Application\n"
            "Name=First Name\n"
            "Name=Duplicate\n"
            "Exec=app --flag\n"
            "[Desktop Action New]\n"
            "Name=Action Name\n"
        )
        parsed = openbox_menu.parse_desktop_entry(sample)
        self.assertEqual(parsed, {"Type": "Application", "Name": "First Name", "Exec": "app --flag"})
        self.assertEqual(openbox_menu.classify_category("GTK;WebBrowser;"), "cat-net")
        self.assertEqual(openbox_menu.classify_category("UnknownCategory;"), "cat-sys")

    def test_collect_render_and_write_menu_xml(self) -> None:
        """Verify `.desktop` filtering, `emacsclient` rewrite, escaping, and atomic write."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            d1 = root / "d1"
            d2 = root / "d2"
            d1.mkdir()
            d2.mkdir()
            (d1 / "browser.desktop").write_text(
                "[Desktop Entry]\nType=Application\nName=Fox & Friends\nExec=firefox %U\nCategories=WebBrowser;\n",
                encoding="utf-8",
            )
            (d1 / "hidden.desktop").write_text(
                "[Desktop Entry]\nType=Application\nName=Hidden\nExec=firefox\nNoDisplay=true\n",
                encoding="utf-8",
            )
            (d1 / "emacs.desktop").write_text(
                "[Desktop Entry]\nType=Application\nName=Emacs\nExec=emacsclient -c %F\nCategories=TextEditor;\n",
                encoding="utf-8",
            )
            (d1 / "top.desktop").write_text(
                "[Desktop Entry]\nType=Application\nName=Top's Monitor\nExec=htop\nTerminal=true\nCategories=Monitor;\n",
                encoding="utf-8",
            )
            (d1 / "missing.desktop").write_text(
                "[Desktop Entry]\nType=Application\nName=Ghost\nExec=ghostbin\n",
                encoding="utf-8",
            )
            (d2 / "browser.desktop").write_text(
                "[Desktop Entry]\nType=Application\nName=Shadowed\nExec=firefox\nCategories=WebBrowser;\n",
                encoding="utf-8",
            )

            present = {"firefox", "emacsclient", "htop"}
            out_path = root / "nested" / "menu.xml"
            shortcuts = openbox_menu.MenuShortcuts(
                browser_cmd="/bin/b & 1",
                term_cmd="/bin/t",
                files_cmd="/bin/f",
                emacs_cmd="/bin/emacs-wrap",
                wm_term="xterm",
            )
            openbox_menu.write_openbox_menu_xml(
                out_path,
                shortcuts,
                app_dirs=[d1, d2],
                which=lambda b: f"/usr/bin/{b}" if b in present else None,
            )
            self.assertTrue(out_path.is_file())
            if not _IS_WINDOWS:
                self.assertEqual(stat.S_IMODE(out_path.stat().st_mode), 0o644)
            text = out_path.read_text(encoding="utf-8")
            parsed = ET.fromstring(text)
            self.assertTrue(parsed.tag.endswith("openbox_menu"))
            self.assertIn("Fox &amp; Friends", text)
            self.assertIn("/bin/b &amp; 1", text)
            self.assertIn("sh -c &apos;/bin/emacs-wrap&apos;", text)
            self.assertIn("xterm -e sh -c &apos;htop&apos;", text)
            self.assertNotIn("Hidden", text)
            self.assertNotIn("Ghost", text)
            self.assertNotIn("Shadowed", text)

    def test_main_arg_validation(self) -> None:
        """Verify CLI returns `2` when required positional arguments are missing."""
        self.assertEqual(openbox_menu.main(["only", "four", "args", "here"]), 2)


class TestWwmBarHelpers(unittest.TestCase):
    """Validate pure CSS, Sway IPC, `wmctrl`, `xprop`, and tiling helpers in `wwm_bar`."""

    def test_build_bar_css_and_truncate_title(self) -> None:
        """Verify CSS uses the palette and sanitizes font names, and titles truncate cleanly."""
        css = wwm_bar.build_bar_css("light", 'My "Font"\nInjected')
        self.assertIn("#f6f5f4", css)
        self.assertNotIn("\nInjected", css)
        self.assertEqual(wwm_bar.truncate_tab_title("short", 10), "short")
        self.assertEqual(wwm_bar.truncate_tab_title("abcdefghijk", 8), "abcde...")
        self.assertEqual(wwm_bar.truncate_tab_title("abcdefgh", 2), "a...")

    def test_sway_window_extraction_and_target_pick(self) -> None:
        """Verify `wwm-bar` nodes are filtered and target container respects focus history."""
        tree = {
            "id": 1,
            "type": "root",
            "nodes": [
                {
                    "id": 2,
                    "type": "workspace",
                    "focused": False,
                    "focus": [12, 11],
                    "nodes": [
                        {"id": 10, "type": "con", "app_id": "wwm-bar", "focused": True, "nodes": []},
                        {"id": 11, "type": "con", "name": "Term", "focused": False, "nodes": []},
                        {"id": 12, "type": "con", "app_id": "firefox", "focused": False, "nodes": []},
                    ],
                }
            ],
        }
        self.assertEqual(wwm_bar.pick_sway_target_con_id(tree), 12)
        self.assertEqual(
            wwm_bar.extract_sway_windows(tree),
            [("11", "Term", False), ("12", "firefox", False)],
        )

    def test_choose_sway_output_size(self) -> None:
        """Verify focused output wins over active output and invalid rects yield `None`."""
        outputs = [
            {"active": True, "focused": False, "rect": {"width": 1280, "height": 720}},
            {"active": True, "focused": True, "rect": {"width": 2560, "height": 1440}},
        ]
        self.assertEqual(wwm_bar.choose_sway_output_size(outputs), (2560, 1440))
        self.assertEqual(wwm_bar.choose_sway_output_size(outputs[:1]), (1280, 720))
        self.assertIsNone(wwm_bar.choose_sway_output_size([{"active": True, "rect": {"width": 0, "height": 100}}]))

    def test_wmctrl_and_xprop_parsers(self) -> None:
        """Verify `wmctrl -d` and `xprop` outputs parse accurately and filter non-tileable windows."""
        wmctrl_out = "0  - DG: 1920x1080\n1  * DG: 1920x1080\n2  - DG: 1920x1080\n"
        self.assertEqual(wwm_bar.parse_wmctrl_desktops(wmctrl_out), ([1, 2, 3], 2))
        self.assertEqual(wwm_bar.parse_xprop_frame_extents("_NET_FRAME_EXTENTS(CARDINAL) = 2, 2, 27, 2\n"), (2, 2, 27, 2))
        self.assertIsNone(wwm_bar.parse_xprop_frame_extents("_NET_FRAME_EXTENTS(CARDINAL) = 0, 0, 0, 0\n"))
        self.assertEqual(wwm_bar.parse_xprop_current_desktop("_NET_CURRENT_DESKTOP(CARDINAL) = 3\n"), 3)
        self.assertEqual(wwm_bar.parse_xprop_current_desktop("no match\n", default=1), 1)

        self.assertFalse(wwm_bar.should_skip_xprop_window("_NET_WM_DESKTOP(CARDINAL) = 1\n", 1))
        self.assertFalse(wwm_bar.should_skip_xprop_window(f"_NET_WM_DESKTOP(CARDINAL) = {wwm_bar.ALL_DESKTOPS}\n", 1))
        self.assertTrue(wwm_bar.should_skip_xprop_window("_NET_WM_DESKTOP(CARDINAL) = 2\n", 1))
        self.assertTrue(wwm_bar.should_skip_xprop_window("WM_CLASS(STRING) = \"wwm-bar\", \"Wwm-bar\"\n", 0))
        self.assertTrue(wwm_bar.should_skip_xprop_window("_NET_WM_STATE(ATOM) = _NET_WM_STATE_FULLSCREEN\n", 0))
        self.assertTrue(wwm_bar.should_skip_xprop_window("WM_TRANSIENT_FOR(WINDOW): window id # 0x1\n", 0))
        self.assertTrue(wwm_bar.should_skip_xprop_window("window state: Iconic\n", 0))

    def test_compute_master_stack_rects_and_delete_workspace(self) -> None:
        """Verify recursive tiling geometry and workspace deletion fallback selection."""
        self.assertEqual(wwm_bar.compute_master_stack_rects([], 1920, 1080), [])
        single = wwm_bar.compute_master_stack_rects([1], 1000, 500, bar_height=30, gap=10)
        self.assertEqual(single, [(1, 10, 40, 980, 450)])
        pair = wwm_bar.compute_master_stack_rects([1, 2], 1000, 500, bar_height=30, gap=10)
        self.assertEqual(pair, [(1, 10, 40, 485, 450), (2, 505, 40, 485, 450)])
        triple = wwm_bar.compute_master_stack_rects([1, 2, 3], 1000, 900, bar_height=30, gap=10)
        self.assertEqual(len(triple), 3)
        self.assertEqual(triple[1][3], triple[2][3])

        self.assertIsNone(wwm_bar.plan_delete_workspace([1], 1))
        self.assertEqual(wwm_bar.plan_delete_workspace([1, 2, 3], 2), (1, [1, 3]))
        self.assertEqual(wwm_bar.plan_delete_workspace([1, 2, 3], 1), (2, [2, 3]))


if __name__ == "__main__":
    unittest.main()
