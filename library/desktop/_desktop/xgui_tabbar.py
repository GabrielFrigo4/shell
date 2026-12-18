# ----------------------------------------------------------------
# Module: X11 Kiosk Adaptive Tab Bar (GTK 3 / EWMH)
# ----------------------------------------------------------------
"""Floating top tab bar for ephemeral X11 kiosk sessions with 2+ windows."""

from __future__ import annotations

__lazy_modules__ = ["re", "shutil", "subprocess"]

import os
import re
import shutil
import subprocess
from typing import Any

from .palette import get_palette

BAR_H = 28
DEFAULT_FONT = "JetBrainsMono Nerd Font"
POLL_INTERVAL_MS = 200
MIN_CLIENT_DIM = 64
GEOM_TOLERANCE_PX = 6
RESIZE_INC_MASK = 0xC0

SKIP_WINDOW_TYPES: frozenset[str] = frozenset(
    {
        "_NET_WM_WINDOW_TYPE_DOCK",
        "_NET_WM_WINDOW_TYPE_DESKTOP",
        "_NET_WM_WINDOW_TYPE_MENU",
        "_NET_WM_WINDOW_TYPE_TOOLBAR",
        "_NET_WM_WINDOW_TYPE_SPLASH",
        "_NET_WM_WINDOW_TYPE_UTILITY",
        "_NET_WM_WINDOW_TYPE_DIALOG",
        "_NET_WM_WINDOW_TYPE_NOTIFICATION",
        "_NET_WM_WINDOW_TYPE_DROPDOWN_MENU",
        "_NET_WM_WINDOW_TYPE_POPUP_MENU",
        "_NET_WM_WINDOW_TYPE_TOOLTIP",
        "_NET_WM_WINDOW_TYPE_COMBO",
        "_NET_WM_WINDOW_TYPE_DND",
    }
)

_XPROP_TITLE_RE = re.compile(r'=\s*"(.*)"\s*$')
_XPROP_WITHDRAWN_RE = re.compile(r"window state:\s*Withdrawn", re.IGNORECASE)
_HEX_XID_RE = re.compile(r"0x[0-9a-fA-F]+")


def escape_css_string(value: str) -> str:
    """Sanitize VALUE for placement inside a double-quoted CSS string literal.

    Strips NUL, CR, and LF control characters, then escapes backslashes and
    double quotes.

    Args:
        value: Raw string (such as a font family name).

    Returns:
        Escaped CSS literal body without surrounding quotes.
    """
    cleaned = value.replace("\x00", "").replace("\r", "").replace("\n", "")
    return cleaned.replace("\\", "\\\\").replace('"', '\\"')


def build_tabbar_css(scheme: str | None, font_name: str | None = None) -> str:
    """Render GTK 3 CSS styling for the X11 kiosk tab bar.

    Args:
        scheme: Color-scheme hint (`"light"` or `"dark"`).
        font_name: Optional UI font family name; defaults to `DEFAULT_FONT`.

    Returns:
        Complete GTK 3 CSS stylesheet text.
    """
    palette = get_palette(scheme)
    raw_font = (font_name or "").replace("\x00", "").replace("\r", "").replace("\n", "").strip()
    escaped_font = escape_css_string(raw_font or DEFAULT_FONT)
    return (
        "window {\n"
        f"    background-color: {palette.bg};\n"
        "    background-image: none;\n"
        "    border: none;\n"
        "    padding: 0;\n"
        "    margin: 0;\n"
        "}\n"
        "* {\n"
        f'    font-family: "{escaped_font}", "{DEFAULT_FONT}", monospace;\n'
        "    font-size: 10pt;\n"
        "    font-weight: bold;\n"
        "}\n"
        "button {\n"
        "    background-image: none;\n"
        "    box-shadow: none;\n"
        "    text-shadow: none;\n"
        "    border-radius: 0;\n"
        "    border: none;\n"
        f"    border-right: 1px solid {palette.border};\n"
        "    padding: 0 10px;\n"
        "    margin: 0;\n"
        f"    min-height: {BAR_H}px;\n"
        "}\n"
        "button.inactive-tab {\n"
        f"    background-color: {palette.panel};\n"
        "    background-image: none;\n"
        f"    color: {palette.muted};\n"
        f"    border-bottom: 1px solid {palette.border};\n"
        "}\n"
        "button.inactive-tab:hover {\n"
        f"    background-color: {palette.panel};\n"
        "    background-image: none;\n"
        f"    color: {palette.fg};\n"
        f"    border-bottom: 1px solid {palette.accent};\n"
        "}\n"
        "button.active-tab {\n"
        f"    background-color: {palette.accent};\n"
        "    background-image: none;\n"
        f"    color: {palette.accent_fg};\n"
        f"    border-bottom: 1px solid {palette.accent};\n"
        "}\n"
        "button.active-tab:hover {\n"
        f"    background-color: {palette.accent};\n"
        "    background-image: none;\n"
        f"    color: {palette.accent_fg};\n"
        "}\n"
    )


def clamp_client_bounds(
    width: int,
    height: int,
    extents: tuple[int, int, int, int],
) -> tuple[int, int]:
    """Subtract WM frame EXTENTS from WIDTH/HEIGHT and clamp to `MIN_CLIENT_DIM`.

    Args:
        width: Target outer width in pixels.
        height: Target outer height in pixels.
        extents: Four-tuple `(left, right, top, bottom)` of frame widths.

    Returns:
        Clamped `(client_width, client_height)` pair.
    """
    left, right, top, bottom = extents
    return (
        max(MIN_CLIENT_DIM, int(width) - int(left) - int(right)),
        max(MIN_CLIENT_DIM, int(height) - int(top) - int(bottom)),
    )


def parse_xdotool_geometry(output: str) -> tuple[int, int, int, int] | None:
    """Parse `xdotool getwindowgeometry --shell` output into `(x, y, w, h)`.

    Args:
        output: Raw stdout text from `xdotool`.

    Returns:
        Four-tuple `(x, y, width, height)`, or `None` when incomplete.
    """
    values: dict[str, int] = {}
    for line in output.splitlines():
        if "=" not in line:
            continue
        key, raw_val = line.split("=", 1)
        cleaned = raw_val.strip()
        if cleaned and (cleaned.isdigit() or (cleaned.startswith("-") and cleaned[1:].isdigit())):
            values[key.strip()] = int(cleaned)
    if all(name in values for name in ("X", "Y", "WIDTH", "HEIGHT")):
        return (values["X"], values["Y"], values["WIDTH"], values["HEIGHT"])
    return None


def parse_xprop_title(output: str) -> str | None:
    """Extract the first non-empty quoted title from `xprop` output.

    Args:
        output: Raw stdout text from `xprop -id <xid> _NET_WM_NAME WM_NAME`.

    Returns:
        Extracted title string, or `None` when absent.
    """
    for line in output.splitlines():
        match = _XPROP_TITLE_RE.search(line)
        if match and match.group(1):
            return match.group(1)
    return None


def is_xprop_normal_window(output: str) -> bool:
    """Determine whether `xprop` window properties describe a normal client window.

    Args:
        output: Raw stdout text from `xprop -id <xid>`.

    Returns:
        `False` for withdrawn, transient, dock/dialog/skip-type, invalid, or
        self tab-bar windows; otherwise `True`.
    """
    if "BadWindow" in output or _XPROP_WITHDRAWN_RE.search(output):
        return False
    for line in output.splitlines():
        if line.startswith("WM_TRANSIENT_FOR("):
            return False
        if line.startswith("WM_CLASS(") and "xgui-tabbar" in line.lower():
            return False
        if line.startswith("_NET_WM_WINDOW_TYPE("):
            if any(skip_type in line for skip_type in SKIP_WINDOW_TYPES):
                return False
    return True


def parse_xprop_root_clients(output: str, self_xid: int = 0) -> tuple[list[int], int | None]:
    """Parse `_NET_CLIENT_LIST` and `_NET_ACTIVE_WINDOW` from `xprop -root`.

    Args:
        output: Raw stdout text from `xprop -root`.
        self_xid: Optional X11 window ID of the tab bar itself to exclude.

    Returns:
        Pair `(client_xids, active_xid)` preserving order without duplicates.
    """
    clients: list[int] = []
    seen: set[int] = set()
    active_xid: int | None = None
    for line in output.splitlines():
        if line.startswith("_NET_CLIENT_LIST") and "not found" not in line:
            for token in _HEX_XID_RE.findall(line):
                wid = int(token, 16)
                if wid > 0 and wid != self_xid and wid not in seen:
                    seen.add(wid)
                    clients.append(wid)
        elif line.startswith("_NET_ACTIVE_WINDOW"):
            match = _HEX_XID_RE.search(line)
            if match:
                candidate = int(match.group(0), 16)
                if candidate > 0:
                    active_xid = candidate
    return clients, active_xid


def parse_wmctrl_windows(output: str, self_xid: int = 0) -> tuple[list[int], dict[int, str]]:
    """Parse `wmctrl -l` output into ordered window IDs and title mapping.

    Args:
        output: Raw stdout text from `wmctrl -l`.
        self_xid: Optional X11 window ID of the tab bar itself to exclude.

    Returns:
        Pair `(client_xids, titles_by_xid)`.
    """
    clients: list[int] = []
    titles: dict[int, str] = {}
    for line in output.splitlines():
        parts = line.split(None, 3)
        if len(parts) < 4:
            continue
        try:
            wid = int(parts[0], 16)
        except ValueError:
            continue
        if wid <= 0 or wid == self_xid:
            continue
        clients.append(wid)
        titles[wid] = parts[3].strip() or "Window"
    return clients, titles


def parse_xdotool_ids(output: str, self_xid: int = 0) -> list[int]:
    """Parse newline-delimited decimal X11 window IDs from `xdotool search`.

    Args:
        output: Raw stdout text from `xdotool`.
        self_xid: Optional X11 window ID of the tab bar itself to exclude.

    Returns:
        Ordered list of positive unique window IDs excluding SELF_XID.
    """
    clients: list[int] = []
    seen: set[int] = set()
    for line in output.splitlines():
        token = line.strip()
        if not token.isdigit():
            continue
        wid = int(token)
        if wid > 0 and wid != self_xid and wid not in seen:
            seen.add(wid)
            clients.append(wid)
    return clients


def _run_quiet(argv: list[str], timeout: float = 1.0) -> None:
    """Execute ARGV ignoring stdout, stderr, and subprocess errors.

    Args:
        argv: Command argument vector.
        timeout: Maximum execution time in seconds.
    """
    try:
        subprocess.run(
            argv,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=timeout,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        pass


def _run_capture(argv: list[str], timeout: float = 1.0) -> tuple[int, str] | None:
    """Execute ARGV and return `(returncode, stdout)` or `None` on failure.

    Args:
        argv: Command argument vector.
        timeout: Maximum execution time in seconds.

    Returns:
        Pair `(returncode, stdout_text)`, or `None` when invocation fails.
    """
    try:
        result = subprocess.run(
            argv,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return result.returncode, result.stdout or ""
    except (OSError, subprocess.SubprocessError):
        return None


def _spawn_detached(argv: list[str]) -> None:
    """Launch ARGV detached from stdio in a new session, ignoring OS errors.

    Args:
        argv: Command argument vector.
    """
    try:
        subprocess.Popen(
            argv,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            stdin=subprocess.DEVNULL,
            start_new_session=True,
        )
    except OSError:
        pass


def _load_gtk_and_xlib() -> dict[str, Any] | None:
    """Import GTK 3 bindings and optional GdkX11, Pango, and python-xlib.

    Returns:
        Dictionary of loaded runtime bindings, or `None` if GTK 3 is missing.
    """
    try:
        import gi

        gi.require_version("Gtk", "3.0")
        from gi.repository import Gdk, GLib, Gtk
    except (ImportError, ValueError, RuntimeError):
        return None

    try:
        from gi.repository import GdkX11
    except (ImportError, ValueError):
        GdkX11 = None

    try:
        from gi.repository import Pango
    except (ImportError, ValueError):
        Pango = None

    x_display = None
    x_const = None
    x_atom = None
    x_event = None
    x_error: type[BaseException] = RuntimeError
    try:
        from Xlib import X, Xatom, display
        from Xlib.error import XError
        from Xlib.protocol import event as xlib_event

        x_display = display
        x_const = X
        x_atom = Xatom
        x_event = xlib_event
        x_error = XError
    except ImportError:
        pass

    return {
        "Gtk": Gtk,
        "Gdk": Gdk,
        "GLib": GLib,
        "GdkX11": GdkX11,
        "Pango": Pango,
        "display": x_display,
        "X": x_const,
        "Xatom": x_atom,
        "x_event": x_event,
        "XError": x_error,
    }


def _has_cli_fallback() -> bool:
    """Return `True` when at least one X11 inspection CLI tool is on `PATH`."""
    return bool(shutil.which("wmctrl") or shutil.which("xdotool") or shutil.which("xprop"))


def _build_tabbar_class(rt: dict[str, Any]) -> type[Any]:
    """Construct the `XguiTabBar` GTK 3 window subclass bound to RT.

    Args:
        rt: Runtime bindings dictionary returned by `_load_gtk_and_xlib`.

    Returns:
        Configured `Gtk.Window` subclass ready to instantiate.
    """
    Gtk = rt["Gtk"]
    Gdk = rt["Gdk"]
    GLib = rt["GLib"]
    GdkX11 = rt["GdkX11"]
    Pango = rt["Pango"]
    x_display_mod = rt["display"]
    x_const = rt["X"]
    x_atom = rt["Xatom"]
    x_event = rt["x_event"]
    x_errors = (rt["XError"], OSError, AttributeError, ValueError, RuntimeError)

    class XguiTabBar(Gtk.Window):
        """Top-docked EWMH tab bar displayed whenever two or more windows exist."""

        def __init__(self) -> None:
            """Initialize the dock window, EWMH atoms, CSS styling, and poll timer."""
            super().__init__(type=Gtk.WindowType.TOPLEVEL)
            self.set_type_hint(Gdk.WindowTypeHint.DOCK)
            self.set_decorated(False)
            self.set_resizable(False)
            self.set_accept_focus(False)
            self.set_focus_on_map(False)
            self.set_keep_above(True)
            self.set_skip_taskbar_hint(True)
            self.set_skip_pager_hint(True)
            self.stick()
            self.set_title("xgui-tabbar")
            self.set_wmclass("xgui-tabbar", "xgui-tabbar")

            self.bar_h = BAR_H
            self.d: Any = None
            self.screen_obj: Any = None
            self.root: Any = None
            self.supports_moveresize = False
            self.available = True

            if x_display_mod is not None:
                try:
                    self.d = x_display_mod.Display()
                    self.screen_obj = self.d.screen()
                    self.root = self.screen_obj.root
                    self.screen_w = int(self.screen_obj.width_in_pixels)
                    self.screen_h = int(self.screen_obj.height_in_pixels)
                except x_errors:
                    self.d = None

            if self.d is None:
                gdk_screen = Gdk.Screen.get_default()
                self.screen_w = int(gdk_screen.get_width()) if gdk_screen else 1920
                self.screen_h = int(gdk_screen.get_height()) if gdk_screen else 1080
                if not _has_cli_fallback():
                    self.available = False
                    return

            self.set_default_size(self.screen_w, self.bar_h)
            self.set_size_request(self.screen_w, self.bar_h)
            self.move(0, 0)
            self.connect("map-event", self._on_map_event)
            self.realize()

            self.self_xid = 0
            self.self_xwin: Any = None
            self._capture_self_xid()

            if self.d is not None:
                self._init_atoms()

            css_provider = Gtk.CssProvider()
            css_text = build_tabbar_css(
                os.environ.get("XGUI_SCHEME", "dark"),
                os.environ.get("XGUI_FONT", DEFAULT_FONT),
            )
            css_provider.load_from_data(css_text.encode("utf-8"))
            default_screen = Gdk.Screen.get_default()
            if default_screen is not None:
                Gtk.StyleContext.add_provider_for_screen(
                    default_screen,
                    css_provider,
                    Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
                )

            self.box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
            self.box.set_homogeneous(True)
            self.add(self.box)

            self.is_bar_visible = False
            self.last_windows: list[int] = []
            self.last_active: int | None = None
            self.positioned_wids: set[int] = set()
            self.positioned_single_wids: set[int] = set()

            self.poll()
            GLib.timeout_add(POLL_INTERVAL_MS, self.poll)

        def _init_atoms(self) -> None:
            """Intern EWMH/ICCCM atoms and probe `_NET_MOVERESIZE_WINDOW` support."""
            self.atom_net_supported = self.d.intern_atom("_NET_SUPPORTED")
            self.atom_net_client_list = self.d.intern_atom("_NET_CLIENT_LIST")
            self.atom_net_active = self.d.intern_atom("_NET_ACTIVE_WINDOW")
            self.atom_net_wm_name = self.d.intern_atom("_NET_WM_NAME")
            self.atom_utf8_string = self.d.intern_atom("UTF8_STRING")
            self.atom_net_wm_type = self.d.intern_atom("_NET_WM_WINDOW_TYPE")
            self.atom_wm_state = self.d.intern_atom("WM_STATE")
            self.atom_normal_hints = self.d.intern_atom("WM_NORMAL_HINTS")
            self.atom_size_hints = self.d.intern_atom("WM_SIZE_HINTS")
            self.atom_frame_extents = self.d.intern_atom("_NET_FRAME_EXTENTS")
            self.atom_moveresize = self.d.intern_atom("_NET_MOVERESIZE_WINDOW")
            self.atom_net_strut = self.d.intern_atom("_NET_WM_STRUT")
            self.atom_net_strut_partial = self.d.intern_atom("_NET_WM_STRUT_PARTIAL")
            self.atom_cardinal = self.d.intern_atom("CARDINAL")
            self.atom_net_wm_state = self.d.intern_atom("_NET_WM_STATE")
            self.atom_max_vert = self.d.intern_atom("_NET_WM_STATE_MAXIMIZED_VERT")
            self.atom_max_horz = self.d.intern_atom("_NET_WM_STATE_MAXIMIZED_HORZ")
            self.atom_fullscreen = self.d.intern_atom("_NET_WM_STATE_FULLSCREEN")
            self.atom_above = self.d.intern_atom("_NET_WM_STATE_ABOVE")
            self.atom_sticky = self.d.intern_atom("_NET_WM_STATE_STICKY")
            self.skip_types = {self.d.intern_atom(name) for name in SKIP_WINDOW_TYPES}

            try:
                supported = self.root.get_full_property(self.atom_net_supported, x_atom.ATOM)
                if supported and supported.value:
                    self.supports_moveresize = self.atom_moveresize in set(supported.value)
            except x_errors:
                self.supports_moveresize = False

        def _capture_self_xid(self) -> int:
            """Cache and return the underlying X11 window identifier of this bar."""
            if not self.self_xid:
                try:
                    gdk_win = self.get_window()
                    if gdk_win is not None:
                        if GdkX11 is not None and hasattr(GdkX11.X11Window, "get_xid"):
                            self.self_xid = int(GdkX11.X11Window.get_xid(gdk_win))
                        elif hasattr(gdk_win, "get_xid"):
                            self.self_xid = int(gdk_win.get_xid())
                except (AttributeError, TypeError, ValueError, RuntimeError):
                    self.self_xid = 0
            if self.d is not None and self.self_xid and self.self_xwin is None:
                try:
                    self.self_xwin = self.d.create_resource_object("window", self.self_xid)
                except x_errors:
                    self.self_xwin = None
            return self.self_xid

        def _send_root_message(self, window: Any, client_type: Any, payload: list[int]) -> None:
            """Send a 32-bit EWMH ClientMessage event targeting the root window."""
            mask = x_const.SubstructureRedirectMask | x_const.SubstructureNotifyMask
            msg = x_event.ClientMessage(window=window, client_type=client_type, data=(32, payload))
            self.root.send_event(msg, event_mask=mask)

        def _enforce_bar(self) -> None:
            """Pin the tab bar to `(0, 0)` across the top edge and keep it above."""
            self.move(0, 0)
            self.resize(self.screen_w, self.bar_h)
            self.set_keep_above(True)
            xid = self._capture_self_xid()
            if self.d is not None and self.self_xwin is not None:
                try:
                    self.self_xwin.configure(x=0, y=0, width=self.screen_w, height=self.bar_h)
                    self.self_xwin.change_property(
                        self.atom_net_wm_state,
                        x_atom.ATOM,
                        32,
                        [self.atom_above, self.atom_sticky],
                    )
                    self._send_root_message(
                        self.self_xwin,
                        self.atom_net_wm_state,
                        [1, self.atom_above, self.atom_sticky, 2, 0],
                    )
                    self.self_xwin.raise_window()
                    self.d.sync()
                    return
                except x_errors:
                    pass
            if not xid:
                return
            if shutil.which("wmctrl"):
                _run_quiet(["wmctrl", "-i", "-r", hex(xid), "-b", "add,above,sticky"])
                _run_quiet(["wmctrl", "-i", "-r", hex(xid), "-e", f"0,0,0,{self.screen_w},{self.bar_h}"])
            if shutil.which("xdotool"):
                _run_quiet(["xdotool", "windowmove", str(xid), "0", "0"])
                _run_quiet(["xdotool", "windowsize", str(xid), str(self.screen_w), str(self.bar_h)])
                _run_quiet(["xdotool", "windowraise", str(xid)])

        def _on_map_event(self, _widget: Any = None, _event: Any = None) -> bool:
            """Reapply struts and stacking order when the tab bar window is mapped."""
            self.set_struts(True)
            self._enforce_bar()
            return False

        def set_struts(self, enable: bool) -> None:
            """Reserve or release the top `BAR_H` pixels via EWMH strut hints."""
            xid = self._capture_self_xid()
            if not xid:
                return
            end_x = max(0, self.screen_w - 1)
            if self.d is not None and self.self_xwin is not None:
                try:
                    if enable:
                        strut = [0, 0, self.bar_h, 0]
                        strut_p = [0, 0, self.bar_h, 0, 0, 0, 0, 0, 0, end_x, 0, 0]
                        self.self_xwin.change_property(self.atom_net_strut, self.atom_cardinal, 32, strut)
                        self.self_xwin.change_property(
                            self.atom_net_strut_partial,
                            self.atom_cardinal,
                            32,
                            strut_p,
                        )
                    else:
                        self.self_xwin.delete_property(self.atom_net_strut)
                        self.self_xwin.delete_property(self.atom_net_strut_partial)
                    self.d.sync()
                    return
                except x_errors:
                    pass
            if not shutil.which("xprop"):
                return
            if enable:
                sp = f"0, 0, {self.bar_h}, 0, 0, 0, 0, 0, 0, {end_x}, 0, 0"
                st = f"0, 0, {self.bar_h}, 0"
                _run_quiet(["xprop", "-id", str(xid), "-f", "_NET_WM_STRUT_PARTIAL", "32c", "-set", "_NET_WM_STRUT_PARTIAL", sp])
                _run_quiet(["xprop", "-id", str(xid), "-f", "_NET_WM_STRUT", "32c", "-set", "_NET_WM_STRUT", st])
            else:
                _run_quiet(["xprop", "-id", str(xid), "-remove", "_NET_WM_STRUT"])
                _run_quiet(["xprop", "-id", str(xid), "-remove", "_NET_WM_STRUT_PARTIAL"])

        def unmaximize_window(self, xid: int) -> None:
            """Clear maximized and fullscreen EWMH state flags on XID."""
            if self.d is not None:
                try:
                    self._send_root_message(xid, self.atom_net_wm_state, [0, self.atom_max_vert, self.atom_max_horz, 1, 0])
                    self._send_root_message(xid, self.atom_net_wm_state, [0, self.atom_fullscreen, 0, 1, 0])
                    self.d.sync()
                    return
                except x_errors:
                    pass
            if shutil.which("wmctrl"):
                _run_quiet(["wmctrl", "-i", "-r", hex(xid), "-b", "remove,maximized_vert,maximized_horz"])
                _run_quiet(["wmctrl", "-i", "-r", hex(xid), "-b", "remove,fullscreen"])
            elif shutil.which("xdotool"):
                _run_quiet(
                    [
                        "xdotool",
                        "windowstate",
                        "--remove",
                        "MAXIMIZED_VERT",
                        "--remove",
                        "MAXIMIZED_HORZ",
                        "--remove",
                        "FULLSCREEN",
                        str(xid),
                    ]
                )

        def maximize_window(self, xid: int) -> None:
            """Request vertical and horizontal maximization for XID."""
            if self.d is not None:
                try:
                    self._send_root_message(xid, self.atom_net_wm_state, [1, self.atom_max_vert, self.atom_max_horz, 1, 0])
                    self.d.sync()
                    return
                except x_errors:
                    pass
            if shutil.which("wmctrl"):
                _run_quiet(["wmctrl", "-i", "-r", hex(xid), "-b", "add,maximized_vert,maximized_horz"])
            elif shutil.which("xdotool"):
                _run_quiet(["xdotool", "windowstate", "--add", "MAXIMIZED_VERT", "--add", "MAXIMIZED_HORZ", str(xid)])

        def _strip_resize_inc(self, xid: int) -> None:
            """Clear `PResizeInc` bits on `WM_NORMAL_HINTS` so terminals tile flush."""
            if self.d is None:
                return
            try:
                xwin = self.d.create_resource_object("window", xid)
                prop = xwin.get_full_property(self.atom_normal_hints, self.atom_size_hints)
                if prop and prop.value and len(prop.value) >= 11:
                    vals = [int(v) for v in prop.value]
                    flags = vals[0]
                    if (flags & RESIZE_INC_MASK) or vals[9] > 1 or vals[10] > 1:
                        vals[0] = flags & ~RESIZE_INC_MASK
                        vals[9] = 1
                        vals[10] = 1
                        xwin.change_property(self.atom_normal_hints, self.atom_size_hints, 32, vals)
            except x_errors:
                pass

        def _read_frame_extents(self, xid: int) -> tuple[int, int, int, int]:
            """Read `(left, right, top, bottom)` decoration extents for XID."""
            if self.d is not None:
                try:
                    xwin = self.d.create_resource_object("window", xid)
                    prop = xwin.get_full_property(self.atom_frame_extents, self.atom_cardinal)
                    if prop and prop.value and len(prop.value) >= 4:
                        return (int(prop.value[0]), int(prop.value[1]), int(prop.value[2]), int(prop.value[3]))
                    geom = xwin.get_geometry()
                    bw = int(getattr(geom, "border_width", 0) or 0)
                    if bw > 0:
                        return (bw, bw, bw, bw)
                except x_errors:
                    pass
            return (0, 0, 0, 0)

        def _read_win_geom(self, xid: int) -> tuple[int, int, int, int] | None:
            """Return `(x, y, width, height)` for XID in root coordinates."""
            if self.d is not None:
                try:
                    xwin = self.d.create_resource_object("window", xid)
                    geom = xwin.get_geometry()
                    pos = self.root.translate_coords(xwin, 0, 0)
                    return (int(pos.x), int(pos.y), int(geom.width), int(geom.height))
                except x_errors:
                    return None
            if shutil.which("xdotool"):
                res = _run_capture(["xdotool", "getwindowgeometry", "--shell", str(xid)], timeout=0.5)
                if res is not None:
                    return parse_xdotool_geometry(res[1])
            return None

        def maximize_to_bounds(
            self,
            xid: int,
            y: int,
            width: int,
            height: int,
            *,
            maximize_hint: bool = True,
        ) -> None:
            """Resize and position XID to cover `(0, y, width, height)`."""
            self._strip_resize_inc(xid)
            self.unmaximize_window(xid)
            extents = self._read_frame_extents(xid)
            cw, ch = clamp_client_bounds(width, height, extents)
            apply_max = maximize_hint and y <= 0
            if self.d is not None:
                try:
                    w_obj = self.d.create_resource_object("window", xid)
                    if self.supports_moveresize:
                        flags = 1 | (0xF << 8) | (2 << 12)
                        self._send_root_message(xid, self.atom_moveresize, [flags, 0, int(y), cw, ch])
                    w_obj.configure(x=0, y=int(y), width=cw, height=ch)
                    self.d.sync()
                except x_errors:
                    pass
                if apply_max:
                    self.maximize_window(xid)
                return
            if shutil.which("wmctrl"):
                _run_quiet(["wmctrl", "-i", "-r", hex(xid), "-e", f"0,0,{y},{cw},{ch}"])
                if apply_max:
                    self.maximize_window(xid)
            elif shutil.which("xdotool"):
                _run_quiet(["xdotool", "windowmove", str(xid), "0", str(y)])
                _run_quiet(["xdotool", "windowsize", str(xid), str(cw), str(ch)])

        def activate_window(self, xid: int) -> None:
            """Focus and raise window XID."""
            if self.d is not None:
                try:
                    self._send_root_message(xid, self.atom_net_active, [1, x_const.CurrentTime, 0, 0, 0])
                    w_obj = self.d.create_resource_object("window", xid)
                    w_obj.raise_window()
                    self.d.sync()
                    return
                except x_errors:
                    pass
            if shutil.which("wmctrl"):
                _spawn_detached(["wmctrl", "-i", "-a", hex(xid)])
            elif shutil.which("xdotool"):
                _spawn_detached(["xdotool", "windowactivate", str(xid)])

        def get_title(self, xid: int) -> str:
            """Read a display title for XID, falling back to `"Window"`."""
            if self.d is not None:
                try:
                    xwin = self.d.create_resource_object("window", xid)
                    prop = xwin.get_full_property(self.atom_net_wm_name, self.atom_utf8_string)
                    if prop and prop.value:
                        val = prop.value
                        return val.decode("utf-8", errors="replace") if isinstance(val, bytes) else str(val)
                    name = xwin.get_wm_name()
                    if name:
                        return str(name)
                except x_errors:
                    pass
            if shutil.which("xdotool"):
                res = _run_capture(["xdotool", "getwindowname", str(xid)], timeout=0.5)
                if res is not None and res[1].strip():
                    return res[1].strip()
            if shutil.which("xprop"):
                res = _run_capture(["xprop", "-id", hex(xid), "_NET_WM_NAME", "WM_NAME"], timeout=0.5)
                if res is not None:
                    parsed = parse_xprop_title(res[1])
                    if parsed:
                        return parsed
            return "Window"

        def is_normal(self, xid: int) -> bool:
            """Return `True` when XID is a regular top-level application window."""
            self._capture_self_xid()
            if xid <= 0 or xid == self.self_xid:
                return False
            if self.d is None:
                if shutil.which("xprop"):
                    res = _run_capture(
                        ["xprop", "-id", hex(xid), "_NET_WM_WINDOW_TYPE", "WM_TRANSIENT_FOR", "WM_STATE", "WM_CLASS"],
                        timeout=0.5,
                    )
                    if res is not None:
                        if res[0] != 0:
                            return False
                        return is_xprop_normal_window(res[1])
                return True
            try:
                xwin = self.d.create_resource_object("window", xid)
                attrs = xwin.get_attributes()
                if attrs and getattr(attrs, "override_redirect", False):
                    return False
                wclass = xwin.get_wm_class()
                if wclass and any("xgui-tabbar" in str(item).lower() for item in wclass):
                    return False
                if xwin.get_wm_transient_for():
                    return False
                type_prop = xwin.get_full_property(self.atom_net_wm_type, x_atom.ATOM)
                if type_prop and type_prop.value and any(t in self.skip_types for t in type_prop.value):
                    return False
                state_prop = xwin.get_full_property(self.atom_wm_state, 0)
                if state_prop and state_prop.value and state_prop.value[0] == 0:
                    return False
                return True
            except x_errors:
                return False

        def _list_windows_fallback(self) -> tuple[list[int], int | None, dict[int, str]]:
            """Enumerate client windows via `xprop`, `wmctrl`, or `xdotool`."""
            self._capture_self_xid()
            normal: list[int] = []
            titles: dict[int, str] = {}
            active_xid: int | None = None
            if shutil.which("xprop"):
                res = _run_capture(["xprop", "-root", "_NET_CLIENT_LIST", "_NET_ACTIVE_WINDOW"])
                if res is not None:
                    normal, active_xid = parse_xprop_root_clients(res[1], self_xid=self.self_xid)
            if not normal:
                if shutil.which("wmctrl"):
                    res = _run_capture(["wmctrl", "-l"])
                    if res is not None:
                        normal, titles = parse_wmctrl_windows(res[1], self_xid=self.self_xid)
                elif shutil.which("xdotool"):
                    res = _run_capture(["xdotool", "search", "--onlyvisible", "--maxdepth", "2", "--name", ""])
                    if res is not None:
                        normal = parse_xdotool_ids(res[1], self_xid=self.self_xid)
            if active_xid is None and shutil.which("xdotool"):
                res = _run_capture(["xdotool", "getactivewindow"], timeout=0.5)
                if res is not None and res[1].strip().isdigit():
                    active_xid = int(res[1].strip())
            return normal, active_xid, titles

        def _collect_clients(self) -> tuple[list[int], int | None, dict[int, str]]:
            """Collect candidate client XIDs, active window ID, and cached titles."""
            titles_cache: dict[int, str] = {}
            all_xids: list[int] = []
            active_xid: int | None = None
            if self.d is not None:
                try:
                    prop = self.root.get_full_property(self.atom_net_client_list, x_atom.WINDOW)
                    all_xids = [int(x) for x in prop.value] if prop and prop.value else []
                except x_errors:
                    all_xids = []
                try:
                    act_prop = self.root.get_full_property(self.atom_net_active, x_atom.WINDOW)
                    if act_prop and act_prop.value:
                        active_xid = int(act_prop.value[0])
                except x_errors:
                    active_xid = None
            if not all_xids:
                fb_xids, fb_active, titles_cache = self._list_windows_fallback()
                if fb_xids:
                    all_xids = fb_xids
                elif self.d is not None:
                    try:
                        tree = self.root.query_tree()
                        for child in tree.children:
                            cid = getattr(child, "id", None)
                            if not cid or cid == self.self_xid:
                                continue
                            attrs = child.get_attributes()
                            if attrs and attrs.map_state == x_const.IsViewable and not attrs.override_redirect:
                                all_xids.append(int(cid))
                    except x_errors:
                        pass
                if active_xid is None:
                    active_xid = fb_active
            return all_xids, active_xid, titles_cache

        def _rebuild_buttons(
            self,
            normal_windows: list[int],
            active_xid: int | None,
            titles_cache: dict[int, str],
        ) -> None:
            """Rebuild the homogeneous row of tab buttons for NORMAL_WINDOWS."""
            for child in self.box.get_children():
                self.box.remove(child)
            for wid in normal_windows:
                title = titles_cache.get(wid) or self.get_title(wid)
                btn = Gtk.Button()
                lbl = Gtk.Label(label=title)
                if Pango is not None:
                    lbl.set_ellipsize(Pango.EllipsizeMode.END)
                btn.add(lbl)
                ctx = btn.get_style_context()
                ctx.add_class("active-tab" if wid == active_xid else "inactive-tab")
                btn.connect("clicked", lambda _widget, target=wid: self.activate_window(target))
                self.box.pack_start(btn, True, True, 0)
            self.box.show_all()

        def poll(self) -> bool:
            """Synchronize tab-bar visibility, window bounds, and tab labels."""
            all_xids, active_xid, titles_cache = self._collect_clients()
            normal_windows = [x for x in all_xids if self.is_normal(x)]
            self.positioned_single_wids.intersection_update(normal_windows)

            if len(normal_windows) < 2:
                if self.is_bar_visible:
                    self.hide()
                    self.set_struts(False)
                    self.is_bar_visible = False
                    self.positioned_wids.clear()
                    self.positioned_single_wids.clear()
                    self.last_windows = []
                    self.last_active = None
                for wid in normal_windows:
                    if wid not in self.positioned_single_wids:
                        self.maximize_to_bounds(wid, 0, self.screen_w, self.screen_h, maximize_hint=True)
                        self.positioned_single_wids.add(wid)
                return True

            self.positioned_single_wids.clear()
            self.positioned_wids.intersection_update(normal_windows)

            if not self.is_bar_visible:
                self.move(0, 0)
                self.resize(self.screen_w, self.bar_h)
                self.show_all()
                self.set_struts(True)
                self._enforce_bar()
                self.is_bar_visible = True

            target_h = self.screen_h - self.bar_h
            for wid in normal_windows:
                needs_pos = wid not in self.positioned_wids
                if not needs_pos:
                    geom = self._read_win_geom(wid)
                    if geom is not None:
                        _, wy, _, wh = geom
                        _, target_ch = clamp_client_bounds(
                            self.screen_w,
                            target_h,
                            self._read_frame_extents(wid),
                        )
                        if wy < self.bar_h or abs(wh - target_ch) > GEOM_TOLERANCE_PX:
                            needs_pos = True
                if needs_pos:
                    self.maximize_to_bounds(wid, self.bar_h, self.screen_w, target_h, maximize_hint=False)
                    self.positioned_wids.add(wid)

            if normal_windows != self.last_windows or active_xid != self.last_active:
                self.last_windows = list(normal_windows)
                self.last_active = active_xid
                self._rebuild_buttons(normal_windows, active_xid, titles_cache)

            return True

    return XguiTabBar


def run_tabbar() -> int:
    """Start the GTK 3 X11 kiosk tab bar main loop when runtime deps exist.

    Returns:
        Exit status `0` on normal exit or when GTK 3/X11 tooling is unavailable.
    """
    runtime = _load_gtk_and_xlib()
    if runtime is None:
        return 0
    tabbar_cls = _build_tabbar_class(runtime)
    window = tabbar_cls()
    if not getattr(window, "available", False):
        return 0
    try:
        runtime["Gtk"].main()
    except KeyboardInterrupt:
        pass
    return 0


def main() -> int:
    """Run the `xgui_tabbar` CLI entrypoint.

    Returns:
        Process exit status `0`.
    """
    return run_tabbar()


if __name__ == "__main__":
    raise SystemExit(main())
