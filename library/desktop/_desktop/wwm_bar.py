# ----------------------------------------------------------------
# Module: Unified Desktop Top Bar & X11 Master-Stack Tiler
# ----------------------------------------------------------------
"""GTK 3 top dock bar for Wayland/X11 window managers with X11 tiling."""

from __future__ import annotations

__lazy_modules__ = ["datetime", "json", "re", "shutil", "subprocess", "time"]

import datetime
import json
import os
import re
import shutil
import subprocess
import time
from collections.abc import Sequence
from typing import Any

from .palette import get_palette
from .sway_tabwatch import find_focused_workspace
from .xgui_tabbar import (
    DEFAULT_FONT,
    MIN_CLIENT_DIM,
    RESIZE_INC_MASK,
    SKIP_WINDOW_TYPES,
    _load_gtk_and_xlib,
    _run_capture,
    _run_quiet,
    clamp_client_bounds,
    escape_css_string,
    parse_xdotool_geometry,
    parse_xdotool_ids,
    parse_xprop_root_clients,
)

BAR_HEIGHT = 32
TILE_GAP = 4
DEFAULT_SCREEN_W = 1920
DEFAULT_SCREEN_H = 1080
OPENBOX_DEFAULT_EXTENTS: tuple[int, int, int, int] = (2, 2, 27, 2)
ALL_DESKTOPS = 0xFFFFFFFF

WAYLAND_WMS: frozenset[str] = frozenset(
    {
        "sway",
        "labwc",
        "river",
        "hyprland",
        "niri",
        "wayfire",
        "dwl",
        "hikari",
        "weston",
        "cage",
    }
)

_CARDINAL_EQ_RE = re.compile(r"=\s*(\d+)")
_DIGITS_RE = re.compile(r"\d+")
_XPROP_INACTIVE_STATE_RE = re.compile(r"window state:\s*(Withdrawn|Iconic)", re.IGNORECASE)


def build_bar_css(scheme: str | None, font_name: str | None = None) -> str:
    """Render the GTK 3 CSS stylesheet for the desktop top bar.

    Args:
        scheme: Color-scheme hint (`"light"` or `"dark"`).
        font_name: Optional font family name; defaults to `DEFAULT_FONT`.

    Returns:
        Complete GTK 3 CSS stylesheet string with sanitized font literal.
    """
    palette = get_palette(scheme)
    raw_font = (font_name or "").replace("\x00", "").replace("\r", "").replace("\n", "").strip()
    escaped_font = escape_css_string(raw_font or DEFAULT_FONT)
    return (
        "window {\n"
        f"    background-color: {palette.bg};\n"
        "    background-image: none;\n"
        f"    border-bottom: 1px solid {palette.border};\n"
        "    padding: 0;\n"
        "    margin: 0;\n"
        "}\n"
        "* {\n"
        f'    font-family: "{escaped_font}", "{DEFAULT_FONT}", monospace;\n'
        "    font-size: 11px;\n"
        "}\n"
        "button {\n"
        "    background-image: none;\n"
        "    box-shadow: none;\n"
        "    text-shadow: none;\n"
        "    border-radius: 6px;\n"
        "}\n"
        "button.app-btn {\n"
        f"    background-color: {palette.panel};\n"
        "    background-image: none;\n"
        f"    color: {palette.fg};\n"
        f"    border: 1px solid {palette.border};\n"
        "    border-radius: 6px;\n"
        "    padding: 2px 10px;\n"
        "    margin: 3px 2px;\n"
        "    min-height: 22px;\n"
        "}\n"
        "button.app-btn:hover {\n"
        f"    background-color: {palette.accent};\n"
        "    background-image: none;\n"
        f"    color: {palette.accent_fg};\n"
        f"    border-color: {palette.accent};\n"
        "}\n"
        "button.ws-inactive {\n"
        f"    background-color: {palette.panel};\n"
        "    background-image: none;\n"
        f"    color: {palette.muted};\n"
        f"    border: 1px solid {palette.border};\n"
        "    border-radius: 6px;\n"
        "    padding: 2px 8px;\n"
        "    margin: 3px 2px;\n"
        "    min-width: 24px;\n"
        "    min-height: 22px;\n"
        "}\n"
        "button.ws-inactive:hover {\n"
        f"    background-color: {palette.panel};\n"
        "    background-image: none;\n"
        f"    color: {palette.fg};\n"
        f"    border-color: {palette.accent};\n"
        "}\n"
        "button.ws-active {\n"
        f"    background-color: {palette.accent};\n"
        "    background-image: none;\n"
        f"    color: {palette.accent_fg};\n"
        f"    border: 1px solid {palette.accent};\n"
        "    border-radius: 6px;\n"
        "    padding: 2px 8px;\n"
        "    margin: 3px 2px;\n"
        "    min-width: 24px;\n"
        "    min-height: 22px;\n"
        "    font-weight: bold;\n"
        "}\n"
        "button.ws-active:hover {\n"
        f"    background-color: {palette.accent};\n"
        "    background-image: none;\n"
        f"    color: {palette.accent_fg};\n"
        f"    border-color: {palette.accent};\n"
        "}\n"
        "button.ws-ctrl-btn {\n"
        f"    background-color: {palette.panel};\n"
        "    background-image: none;\n"
        f"    color: {palette.fg};\n"
        f"    border: 1px solid {palette.border};\n"
        "    border-radius: 6px;\n"
        "    padding: 2px 7px;\n"
        "    margin: 3px 2px;\n"
        "    min-width: 22px;\n"
        "    min-height: 22px;\n"
        "    font-weight: bold;\n"
        "}\n"
        "button.ws-ctrl-btn:hover {\n"
        f"    background-color: {palette.accent};\n"
        "    background-image: none;\n"
        f"    color: {palette.accent_fg};\n"
        f"    border-color: {palette.accent};\n"
        "}\n"
        "button.win-tab {\n"
        f"    background-color: {palette.panel};\n"
        "    background-image: none;\n"
        f"    color: {palette.muted};\n"
        f"    border: 1px solid {palette.border};\n"
        "    border-radius: 6px;\n"
        "    padding: 2px 10px;\n"
        "    margin: 3px 2px;\n"
        "    min-height: 22px;\n"
        "}\n"
        "button.win-tab:hover {\n"
        f"    background-color: {palette.panel};\n"
        "    background-image: none;\n"
        f"    color: {palette.fg};\n"
        f"    border-color: {palette.accent};\n"
        "}\n"
        "button.win-tab-active {\n"
        f"    background-color: {palette.accent};\n"
        "    background-image: none;\n"
        f"    color: {palette.accent_fg};\n"
        f"    border: 1px solid {palette.accent};\n"
        "    border-radius: 6px;\n"
        "    padding: 2px 10px;\n"
        "    margin: 3px 2px;\n"
        "    min-height: 22px;\n"
        "    font-weight: bold;\n"
        "}\n"
        "button.win-tab-active:hover {\n"
        f"    background-color: {palette.accent};\n"
        "    background-image: none;\n"
        f"    color: {palette.accent_fg};\n"
        f"    border-color: {palette.accent};\n"
        "}\n"
        "button.danger-btn {\n"
        f"    background-color: {palette.panel};\n"
        "    background-image: none;\n"
        f"    color: {palette.fg};\n"
        f"    border: 1px solid {palette.border};\n"
        "    border-radius: 6px;\n"
        "    padding: 2px 10px;\n"
        "    margin: 3px 2px;\n"
        "    min-height: 22px;\n"
        "}\n"
        "button.danger-btn:hover {\n"
        f"    background-color: {palette.urgent};\n"
        "    background-image: none;\n"
        f"    color: {palette.accent_fg};\n"
        f"    border-color: {palette.urgent};\n"
        "}\n"
        "label.clock-lbl {\n"
        f"    color: {palette.muted};\n"
        "    font-size: 11px;\n"
        "    margin: 0 10px;\n"
        "}\n"
    )


def truncate_tab_title(title: str, max_len: int = 31) -> str:
    """Truncate TITLE with an ASCII ellipsis when it exceeds MAX_LEN characters.

    Args:
        title: Original window title string.
        max_len: Maximum allowed display length (minimum 4).

    Returns:
        Original TITLE when short enough, otherwise truncated with `"..."`.
    """
    limit = max(4, int(max_len))
    return (title[: limit - 3] + "...") if len(title) > limit else title


def is_bar_node(node: dict[str, Any]) -> bool:
    """Return `True` when a Sway IPC node represents `wwm-bar` itself.

    Args:
        node: Sway IPC node dictionary.

    Returns:
        Whether the node name, `app_id`, or XWayland instance is `"wwm-bar"`.
    """
    name = str(node.get("name") or "")
    app_id = str(node.get("app_id") or "")
    win_props = node.get("window_properties") or {}
    instance = str(win_props.get("instance") or "") if isinstance(win_props, dict) else ""
    return name == "wwm-bar" or app_id == "wwm-bar" or instance == "wwm-bar"


def collect_sway_app_leaves(node: dict[str, Any]) -> list[dict[str, Any]]:
    """Collect all non-bar leaf application nodes under a Sway IPC subtree.

    Args:
        node: Root or workspace Sway IPC node dictionary.

    Returns:
        Ordered list of leaf application container dictionaries.
    """
    leaves: list[dict[str, Any]] = []
    children = list(node.get("nodes", [])) + list(node.get("floating_nodes", []))
    if not children:
        if not is_bar_node(node) and node.get("id") and node.get("type") not in (
            "workspace",
            "output",
            "root",
        ):
            leaves.append(node)
        return leaves
    for child in children:
        if isinstance(child, dict):
            leaves.extend(collect_sway_app_leaves(child))
    return leaves


def pick_sway_target_con_id(tree: dict[str, Any]) -> Any:
    """Select the preferred Sway container ID to close on the focused workspace.

    Args:
        tree: Parsed JSON tree from `swaymsg -t get_tree`.

    Returns:
        Container ID of the focused, most-recently-focused, or first client
        window, or `None` when none exist.
    """
    workspace = find_focused_workspace(tree)
    if workspace is None:
        return None
    candidates = collect_sway_app_leaves(workspace)
    if not candidates:
        return None
    for candidate in candidates:
        if candidate.get("focused"):
            return candidate.get("id")
    for focus_id in workspace.get("focus", []):
        for candidate in candidates:
            if candidate.get("id") == focus_id:
                return focus_id
    return candidates[0].get("id")


def extract_sway_windows(tree: dict[str, Any]) -> list[tuple[str, str, bool]]:
    """Extract `(con_id, title, is_focused)` tuples for the focused Sway workspace.

    Args:
        tree: Parsed JSON tree from `swaymsg -t get_tree`.

    Returns:
        Ordered list of `(id_str, title, is_focused)` window descriptors.
    """
    workspace = find_focused_workspace(tree) or tree
    windows: list[tuple[str, str, bool]] = []
    for leaf in collect_sway_app_leaves(workspace):
        win_props = leaf.get("window_properties") or {}
        wm_class = win_props.get("class") if isinstance(win_props, dict) else ""
        title = str(leaf.get("name") or leaf.get("app_id") or wm_class or "Window")
        windows.append((str(leaf.get("id")), title, bool(leaf.get("focused"))))
    return windows


def choose_sway_output_size(outputs: Sequence[dict[str, Any]]) -> tuple[int, int] | None:
    """Return `(width, height)` for the focused or first active Sway output.

    Args:
        outputs: Parsed list from `swaymsg -t get_outputs`.

    Returns:
        Positive `(width, height)` pair, or `None` when unavailable.
    """
    chosen: dict[str, Any] | None = None
    for output in outputs:
        if not isinstance(output, dict):
            continue
        if output.get("focused"):
            chosen = output
            break
        if chosen is None and output.get("active"):
            chosen = output
    if chosen is None or not isinstance(chosen.get("rect"), dict):
        return None
    try:
        width = int(chosen["rect"].get("width") or 0)
        height = int(chosen["rect"].get("height") or 0)
    except (TypeError, ValueError):
        return None
    return (width, height) if width > 0 and height > 0 else None


def parse_wmctrl_desktops(output: str) -> tuple[list[int], int]:
    """Parse `wmctrl -d` output into `(one_based_indices, focused_index)`.

    Args:
        output: Raw stdout text from `wmctrl -d`.

    Returns:
        Pair `(all_ws, focused_num)` with 1-based workspace numbers; empty list
        when no desktop rows are parsed.
    """
    all_ws: list[int] = []
    focused_num = 1
    for raw_line in output.splitlines():
        parts = raw_line.split()
        if len(parts) < 2:
            continue
        try:
            idx = int(parts[0]) + 1
        except ValueError:
            continue
        all_ws.append(idx)
        if "*" in parts[1]:
            focused_num = idx
    return all_ws, focused_num


def parse_xprop_frame_extents(output: str) -> tuple[int, int, int, int] | None:
    """Extract non-zero `(left, right, top, bottom)` extents from `xprop` output.

    Args:
        output: Raw stdout from `xprop -id <xid> _NET_FRAME_EXTENTS`.

    Returns:
        Four-tuple of frame widths when at least one side is positive, else `None`.
    """
    for line in output.splitlines():
        if line.startswith("_NET_FRAME_EXTENTS("):
            nums = [int(tok) for tok in _DIGITS_RE.findall(line.split("=", 1)[-1])]
            if len(nums) >= 4 and any(val > 0 for val in nums[:4]):
                return (nums[0], nums[1], nums[2], nums[3])
    return None


def parse_xprop_current_desktop(output: str, default: int = 0) -> int:
    """Extract `_NET_CURRENT_DESKTOP` integer index from root `xprop` output.

    Args:
        output: Raw stdout from `xprop -root ...`.
        default: Fallback desktop index when absent.

    Returns:
        Parsed desktop index or DEFAULT.
    """
    for line in output.splitlines():
        if line.startswith("_NET_CURRENT_DESKTOP"):
            match = _CARDINAL_EQ_RE.search(line)
            if match:
                return int(match.group(1))
    return default


def should_skip_xprop_window(output: str, cur_desk: int) -> bool:
    """Determine whether an X11 window inspected via `xprop` should skip tiling.

    Args:
        output: Raw stdout from `xprop -id <xid> ...`.
        cur_desk: Zero-based active virtual desktop index.

    Returns:
        `True` when the window is withdrawn, iconic, transient, dock/dialog,
        hidden/fullscreen, the bar itself, or on another desktop.
    """
    if "BadWindow" in output or _XPROP_INACTIVE_STATE_RE.search(output):
        return True
    for line in output.splitlines():
        if line.startswith("WM_TRANSIENT_FOR("):
            return True
        if line.startswith("WM_CLASS(") and "wwm-bar" in line.lower():
            return True
        if line.startswith("_NET_WM_STATE(") and (
            "_NET_WM_STATE_HIDDEN" in line or "_NET_WM_STATE_FULLSCREEN" in line
        ):
            return True
        if line.startswith("_NET_WM_WINDOW_TYPE("):
            if any(wtype in line for wtype in SKIP_WINDOW_TYPES):
                return True
        if line.startswith("_NET_WM_DESKTOP("):
            match = _CARDINAL_EQ_RE.search(line)
            if match:
                wdesk = int(match.group(1))
                if wdesk != cur_desk and wdesk != ALL_DESKTOPS:
                    return True
    return False


def compute_master_stack_rects(
    tile_wids: Sequence[int],
    screen_w: int,
    screen_h: int,
    *,
    bar_height: int = BAR_HEIGHT,
    gap: int = TILE_GAP,
) -> list[tuple[int, int, int, int, int]]:
    """Compute recursive aspect-ratio split rectangles for TILE_WIDS.

    Args:
        tile_wids: Ordered window IDs to tile inside the work area.
        screen_w: Total screen width in pixels.
        screen_h: Total screen height in pixels.
        bar_height: Reserved top bar height in pixels.
        gap: Inner and outer tile gap in pixels.

    Returns:
        List of `(wid, x, y, width, height)` outer placement tuples.
    """
    if not tile_wids:
        return []
    work_x = gap
    work_y = bar_height + gap
    work_w = max(128, int(screen_w) - 2 * gap)
    work_h = max(128, int(screen_h) - bar_height - 2 * gap)
    placements: list[tuple[int, int, int, int, int]] = []

    def _split(wids: Sequence[int], rx: int, ry: int, rw: int, rh: int) -> None:
        """Recursively bisect the remaining area into master-stack tiles."""
        if not wids:
            return
        if len(wids) == 1:
            placements.append((wids[0], rx, ry, rw, rh))
            return
        if rw >= rh:
            first_w = (rw - gap) // 2
            rest_w = max(MIN_CLIENT_DIM, rw - gap - first_w)
            placements.append((wids[0], rx, ry, first_w, rh))
            _split(wids[1:], rx + first_w + gap, ry, rest_w, rh)
        else:
            first_h = (rh - gap) // 2
            rest_h = max(MIN_CLIENT_DIM, rh - gap - first_h)
            placements.append((wids[0], rx, ry, rw, first_h))
            _split(wids[1:], rx, ry + first_h + gap, rw, rest_h)

    _split(tile_wids, work_x, work_y, work_w, work_h)
    return placements


def plan_delete_workspace(
    all_ws: Sequence[int],
    focused_num: int,
) -> tuple[int, list[int]] | None:
    """Choose the fallback workspace when deleting FOCUSED_NUM from ALL_WS.

    Args:
        all_ws: Current 1-based workspace numbers.
        focused_num: Active workspace number to remove.

    Returns:
        Pair `(target_num, remaining)` when more than one workspace exists,
        otherwise `None`.
    """
    if len(all_ws) <= 1:
        return None
    remaining = [ws for ws in all_ws if ws != focused_num]
    if not remaining:
        return None
    lower = [ws for ws in remaining if ws < focused_num]
    target_num = max(lower) if lower else min(remaining)
    return target_num, remaining


def _spawn_command(args: str | Sequence[str], *, shell: bool = False) -> None:
    """Spawn a detached command discarding stdio and OS errors.

    Args:
        args: Argument vector or shell command string when SHELL is `True`.
        shell: Whether to invoke the system shell.
    """
    try:
        subprocess.Popen(
            args,
            shell=shell,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            stdin=subprocess.DEVNULL,
        )
    except OSError:
        pass


def _load_json_command(argv: list[str], timeout: float = 1.0) -> Any:
    """Run ARGV and decode stdout as JSON, returning `None` on failure.

    Args:
        argv: Command argument vector.
        timeout: Maximum execution time in seconds.

    Returns:
        Decoded JSON value, or `None` when command execution or parsing fails.
    """
    result = _run_capture(argv, timeout=timeout)
    if result is None or not result[1]:
        return None
    try:
        return json.loads(result[1])
    except json.JSONDecodeError:
        return None


def _build_bar_class(runtime: dict[str, Any]) -> type[Any]:
    """Construct the `WwmBar` GTK 3 window subclass bound to RUNTIME.

    Args:
        runtime: Binding dictionary returned by `_load_gtk_and_xlib`.

    Returns:
        Configured `WwmBar` class inheriting from `Gtk.Window`.
    """
    gtk = runtime["Gtk"]
    gdk = runtime["Gdk"]
    glib = runtime["GLib"]
    gdk_x11 = runtime["GdkX11"]
    xlib_display = runtime["display"]
    xlib_x = runtime["X"]
    xlib_xatom = runtime["Xatom"]
    xlib_event = runtime["x_event"]
    xlib_error = runtime["XError"]
    x_errors = (OSError, ValueError, TypeError, AttributeError, RuntimeError, xlib_error)
    has_xlib = xlib_display is not None and xlib_x is not None and xlib_xatom is not None

    class WwmBar(gtk.Window):
        """Top-edge GTK 3 dock providing workspace tabs, launchers, and X11 tiling."""

        def __init__(self) -> None:
            """Initialize window chrome, WM backends, CSS, widgets, and timers."""
            super().__init__(type=gtk.WindowType.TOPLEVEL)
            self.set_wmclass("wwm-bar", "wwm-bar")
            self.set_title("wwm-bar")
            self.set_decorated(False)
            self.set_resizable(False)
            self.set_accept_focus(False)
            self.set_focus_on_map(False)
            self.set_type_hint(gdk.WindowTypeHint.DOCK)
            self.set_keep_above(True)
            self.set_skip_taskbar_hint(True)
            self.set_skip_pager_hint(True)
            self.stick()

            screen = gdk.Screen.get_default()
            self.screen_w = screen.get_width() if screen else DEFAULT_SCREEN_W
            self.screen_h = screen.get_height() if screen else DEFAULT_SCREEN_H

            self.has_sway = bool(os.environ.get("SWAYSOCK") and shutil.which("swaymsg"))
            self.has_hypr = bool(
                os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl")
            )
            self.has_niri = bool(os.environ.get("NIRI_SOCKET") and shutil.which("niri"))
            wm_env = os.environ.get("WWM_WM", "").strip().lower()
            self.is_wayland = bool(
                os.environ.get("WAYLAND_DISPLAY")
                or wm_env in WAYLAND_WMS
                or self.has_sway
                or self.has_hypr
                or self.has_niri
            )
            self.is_x11 = bool(
                os.environ.get("DISPLAY")
                and not self.is_wayland
                and not self.has_sway
                and not self.has_hypr
                and not self.has_niri
            )
            self.is_x11_tiling = bool(
                os.environ.get("DISPLAY") and not self.is_wayland and wm_env != "dwm"
            )

            if self.has_sway:
                outputs = _load_json_command(["swaymsg", "-t", "get_outputs"], timeout=1.0)
                if isinstance(outputs, list):
                    size = choose_sway_output_size(outputs)
                    if size is not None:
                        self.screen_w, self.screen_h = size

            self.set_default_size(self.screen_w, BAR_HEIGHT)
            self.set_size_request(self.screen_w, BAR_HEIGHT)
            self.move(0, 0)

            self.xdisp: Any = None
            if has_xlib and os.environ.get("DISPLAY") and not self.is_wayland:
                try:
                    self.xdisp = xlib_display.Display()
                    xscreen = self.xdisp.screen()
                    if xscreen.width_in_pixels > 0 and xscreen.height_in_pixels > 0:
                        self.screen_w = xscreen.width_in_pixels
                        self.screen_h = xscreen.height_in_pixels
                        self.set_default_size(self.screen_w, BAR_HEIGHT)
                        self.set_size_request(self.screen_w, BAR_HEIGHT)
                except x_errors:
                    self.xdisp = None

            self.supports_moveresize = False
            self.skip_types: set[Any] = set()
            self._init_x11_atoms()

            self.managed_workspaces: set[int] = {1}
            self.current_fallback_ws = 1
            self.last_ws_state: tuple[tuple[int, ...], int] | None = None
            self.last_win_state: tuple[tuple[str, str, bool], ...] | None = None
            self.tiling_state_key: tuple[int, tuple[int, ...]] | None = None
            self.manual_override = False
            self.tile_settle_deadline = 0.0
            self.settled_geoms: dict[int, tuple[int, int, int, int]] = {}
            self.target_client_geoms: dict[int, tuple[int, int, int, int]] = {}
            self.last_extents: dict[int, tuple[int, int, int, int]] = {}
            self.learned_extents = (
                OPENBOX_DEFAULT_EXTENTS if wm_env == "openbox" else (0, 0, 0, 0)
            )
            self._reactive_source_id = 0

            self.connect("map-event", self._on_map_event)
            self.realize()
            self.pin_bar()
            self.setup_struts()

            self._apply_css()
            self._build_widgets()

            self.show_all()
            self.pin_bar()
            self.setup_struts()
            self._setup_x11_watch()
            self.refresh_tick()
            self.update_clock()
            glib.timeout_add(250, self.refresh_tick)
            glib.timeout_add(1000, self.update_clock)
            glib.timeout_add(300, self._deferred_pin)

        def _init_x11_atoms(self) -> None:
            """Intern EWMH/ICCCM atoms and probe `_NET_MOVERESIZE_WINDOW` support."""
            if self.xdisp is None:
                return
            self.atom_supported = self.xdisp.intern_atom("_NET_SUPPORTED")
            self.atom_client_list = self.xdisp.intern_atom("_NET_CLIENT_LIST")
            self.atom_active = self.xdisp.intern_atom("_NET_ACTIVE_WINDOW")
            self.atom_num_desks = self.xdisp.intern_atom("_NET_NUMBER_OF_DESKTOPS")
            self.atom_cur_desk = self.xdisp.intern_atom("_NET_CURRENT_DESKTOP")
            self.atom_wm_desk = self.xdisp.intern_atom("_NET_WM_DESKTOP")
            self.atom_wtype = self.xdisp.intern_atom("_NET_WM_WINDOW_TYPE")
            self.atom_dock = self.xdisp.intern_atom("_NET_WM_WINDOW_TYPE_DOCK")
            self.atom_wm_state = self.xdisp.intern_atom("_NET_WM_STATE")
            self.atom_icccm_state = self.xdisp.intern_atom("WM_STATE")
            self.atom_normal_hints = self.xdisp.intern_atom("WM_NORMAL_HINTS")
            self.atom_size_hints = self.xdisp.intern_atom("WM_SIZE_HINTS")
            self.atom_hidden = self.xdisp.intern_atom("_NET_WM_STATE_HIDDEN")
            self.atom_fullscreen = self.xdisp.intern_atom("_NET_WM_STATE_FULLSCREEN")
            self.atom_max_vert = self.xdisp.intern_atom("_NET_WM_STATE_MAXIMIZED_VERT")
            self.atom_max_horz = self.xdisp.intern_atom("_NET_WM_STATE_MAXIMIZED_HORZ")
            self.atom_frame_extents = self.xdisp.intern_atom("_NET_FRAME_EXTENTS")
            self.atom_moveresize = self.xdisp.intern_atom("_NET_MOVERESIZE_WINDOW")
            self.atom_net_name = self.xdisp.intern_atom("_NET_WM_NAME")
            self.atom_utf8 = self.xdisp.intern_atom("UTF8_STRING")
            self.skip_types = {self.xdisp.intern_atom(name) for name in SKIP_WINDOW_TYPES}
            try:
                sup = self.xdisp.screen().root.get_full_property(
                    self.atom_supported, xlib_xatom.ATOM
                )
                if sup and sup.value and self.atom_moveresize in set(sup.value):
                    self.supports_moveresize = True
            except x_errors:
                self.supports_moveresize = False

        def _apply_css(self) -> None:
            """Load themed CSS onto the default GDK screen."""
            css = build_bar_css(
                os.environ.get("WWM_SCHEME", "dark"),
                os.environ.get("WWM_FONT", DEFAULT_FONT),
            )
            provider = gtk.CssProvider()
            provider.load_from_data(css.encode("utf-8"))
            gtk.StyleContext.add_provider_for_screen(
                gdk.Screen.get_default(),
                provider,
                gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
            )

        def _build_widgets(self) -> None:
            """Construct workspace switcher, window tabs, launchers, and clock."""
            main_box = gtk.Box(orientation=gtk.Orientation.HORIZONTAL)
            self.add(main_box)

            self.ws_box = gtk.Box(orientation=gtk.Orientation.HORIZONTAL)
            main_box.pack_start(self.ws_box, False, False, 4)

            ws_ctrl_box = gtk.Box(orientation=gtk.Orientation.HORIZONTAL)
            btn_add = gtk.Button(label="+")
            btn_add.get_style_context().add_class("ws-ctrl-btn")
            btn_add.connect("clicked", self.on_add_ws)
            ws_ctrl_box.pack_start(btn_add, False, False, 0)

            btn_del = gtk.Button(label="-")
            btn_del.get_style_context().add_class("ws-ctrl-btn")
            btn_del.connect("clicked", self.on_del_ws)
            ws_ctrl_box.pack_start(btn_del, False, False, 0)
            main_box.pack_start(ws_ctrl_box, False, False, 2)

            center_box = gtk.Box(orientation=gtk.Orientation.HORIZONTAL)
            scroll = gtk.ScrolledWindow()
            scroll.set_policy(gtk.PolicyType.AUTOMATIC, gtk.PolicyType.NEVER)
            scroll.set_shadow_type(gtk.ShadowType.NONE)
            self.tabs_box = gtk.Box(orientation=gtk.Orientation.HORIZONTAL)
            scroll.add(self.tabs_box)
            center_box.pack_start(scroll, True, True, 4)
            main_box.pack_start(center_box, True, True, 0)

            actions_box = gtk.Box(orientation=gtk.Orientation.HORIZONTAL)
            main_box.pack_end(actions_box, False, False, 4)

            self.clock_lbl = gtk.Label()
            self.clock_lbl.get_style_context().add_class("clock-lbl")
            actions_box.pack_end(self.clock_lbl, False, False, 0)

            btn_exit = gtk.Button(label="Exit")
            btn_exit.get_style_context().add_class("danger-btn")
            btn_exit.connect("clicked", self.on_exit_session)
            actions_box.pack_end(btn_exit, False, False, 0)

            btn_close = gtk.Button(label="Close")
            btn_close.get_style_context().add_class("danger-btn")
            btn_close.connect("clicked", self.on_close_app)
            actions_box.pack_end(btn_close, False, False, 0)

            actions = (
                ("Menu", os.environ.get("WWM_MENU", "")),
                ("Emacs", os.environ.get("WWM_EMACS", "")),
                ("Files", os.environ.get("WWM_FILES", "")),
                ("Terminal", os.environ.get("WWM_TERM", "")),
                ("Web Browser", os.environ.get("WWM_BROWSER", "")),
            )
            for label, cmd in actions:
                if not cmd:
                    continue
                button = gtk.Button(label=label)
                button.get_style_context().add_class("app-btn")
                button.connect("clicked", lambda _w, c=cmd: self.run_cmd(c))
                actions_box.pack_end(button, False, False, 0)

        def _send_client_message(
            self,
            target_win: Any,
            client_type: Any,
            payload: Sequence[int],
        ) -> None:
            """Send a 32-bit EWMH `ClientMessage` to the X11 root window.

            Args:
                target_win: Xlib window resource targeted by the message.
                client_type: Interned X11 atom identifying the message type.
                payload: Five-element integer sequence.
            """
            if self.xdisp is None or xlib_event is None:
                return
            root = self.xdisp.screen().root
            message = xlib_event.ClientMessage(
                window=target_win,
                client_type=client_type,
                data=(32, list(payload)),
            )
            root.send_event(
                message,
                event_mask=xlib_x.SubstructureRedirectMask | xlib_x.SubstructureNotifyMask,
            )

        def _deferred_pin(self) -> bool:
            """Re-apply dock pinning and struts once after initial map."""
            self.pin_bar()
            self.setup_struts()
            return False

        def _on_map_event(self, _widget: Any = None, _event: Any = None) -> bool:
            """Re-assert dock position and struts when mapped."""
            self.pin_bar()
            self.setup_struts()
            return False

        def _setup_x11_watch(self) -> None:
            """Attach a GLib IO watch to the X11 connection for reactive updates."""
            if not self.is_x11 or self.xdisp is None:
                return
            try:
                root = self.xdisp.screen().root
                root.change_attributes(
                    event_mask=xlib_x.SubstructureNotifyMask | xlib_x.PropertyChangeMask
                )
                self.xdisp.flush()
                glib.io_add_watch(self.xdisp.fileno(), glib.IO_IN, self._on_x11_io)
            except x_errors:
                pass

        def _run_reactive_tick(self) -> bool:
            """Execute a debounced refresh tick scheduled by X11 events."""
            self._reactive_source_id = 0
            self.refresh_tick()
            return False

        def _on_x11_io(self, _source: Any = None, _condition: Any = None) -> bool:
            """Drain queued X11 events and schedule a debounced refresh if relevant."""
            if self.xdisp is None:
                return False
            relevant = False
            self_xid = self._self_xid()
            watched_atoms = (
                self.atom_client_list,
                self.atom_active,
                self.atom_cur_desk,
                self.atom_wm_desk,
                self.atom_wm_state,
                self.atom_icccm_state,
                self.atom_frame_extents,
                self.atom_net_name,
            )
            watched_types = (
                xlib_x.MapNotify,
                xlib_x.UnmapNotify,
                xlib_x.DestroyNotify,
                xlib_x.ConfigureNotify,
                xlib_x.ReparentNotify,
            )
            try:
                while self.xdisp.pending_events() > 0:
                    ev = self.xdisp.next_event()
                    ev_win = getattr(ev, "window", None)
                    ev_wid = getattr(ev_win, "id", 0) if ev_win else 0
                    if self_xid and ev_wid == self_xid:
                        continue
                    etype = getattr(ev, "type", None)
                    if etype in watched_types:
                        relevant = True
                    elif etype == xlib_x.PropertyNotify and getattr(ev, "atom", None) in watched_atoms:
                        relevant = True
            except x_errors:
                return False
            if relevant and not self._reactive_source_id:
                self._reactive_source_id = glib.timeout_add(20, self._run_reactive_tick)
            return True

        def _self_xid(self) -> int:
            """Return this bar window's X11 ID, or `0` when unavailable."""
            try:
                gdk_win = self.get_window()
                if gdk_win is not None:
                    if gdk_x11 is not None and hasattr(gdk_x11.X11Window, "get_xid"):
                        return int(gdk_x11.X11Window.get_xid(gdk_win))
                    if hasattr(gdk_win, "get_xid"):
                        return int(gdk_win.get_xid())
            except x_errors:
                pass
            return 0

        def _read_x11_title(self, win: Any, wclass: Any, fallback: str) -> str:
            """Read UTF-8 `_NET_WM_NAME`, ICCCM name, or WM_CLASS for WIN."""
            nprop = win.get_full_property(self.atom_net_name, self.atom_utf8)
            title = ""
            if nprop and nprop.value:
                raw = nprop.value
                title = raw.decode("utf-8", "replace") if isinstance(raw, bytes) else str(raw)
            if not title:
                title = win.get_wm_name() or ""
            if not title and wclass:
                title = wclass[1] or wclass[0]
            return title or fallback

        def pin_bar(self) -> None:
            """Pin the bar at `(0, 0)` across all desktops and above normal windows."""
            try:
                self.move(0, 0)
                self.resize(self.screen_w, BAR_HEIGHT)
                self.stick()
                self.set_keep_above(True)
                self.set_skip_taskbar_hint(True)
                self.set_skip_pager_hint(True)
            except x_errors:
                pass
            if self.has_sway:
                _spawn_command(
                    [
                        "swaymsg",
                        f'[instance="wwm-bar"] floating enable, sticky enable, border none, '
                        f"move absolute position 0 0, resize set {self.screen_w} px {BAR_HEIGHT} px",
                    ]
                )
            if not self.is_x11:
                return
            xid = self._self_xid()
            if not xid:
                return
            if self.xdisp is not None:
                try:
                    win = self.xdisp.create_resource_object("window", xid)
                    atom_sticky = self.xdisp.intern_atom("_NET_WM_STATE_STICKY")
                    atom_above = self.xdisp.intern_atom("_NET_WM_STATE_ABOVE")
                    atom_skip_tb = self.xdisp.intern_atom("_NET_WM_STATE_SKIP_TASKBAR")
                    atom_skip_pg = self.xdisp.intern_atom("_NET_WM_STATE_SKIP_PAGER")
                    win.configure(x=0, y=0, width=self.screen_w, height=BAR_HEIGHT)
                    win.change_property(self.atom_wm_desk, xlib_xatom.CARDINAL, 32, [ALL_DESKTOPS])
                    self._send_client_message(win, self.atom_wm_desk, (ALL_DESKTOPS, 2, 0, 0, 0))
                    win.change_property(
                        self.atom_wm_state,
                        xlib_xatom.ATOM,
                        32,
                        [atom_sticky, atom_above, atom_skip_tb, atom_skip_pg],
                    )
                    for first, second in ((atom_sticky, atom_above), (atom_skip_tb, atom_skip_pg)):
                        self._send_client_message(
                            win, self.atom_wm_state, (1, first, second, 2, 0)
                        )
                    win.raise_window()
                    self.xdisp.flush()
                    return
                except x_errors:
                    pass
            if shutil.which("xprop"):
                _run_quiet(
                    [
                        "xprop",
                        "-id",
                        str(xid),
                        "-f",
                        "_NET_WM_DESKTOP",
                        "32c",
                        "-set",
                        "_NET_WM_DESKTOP",
                        "0xffffffff",
                    ]
                )
            if shutil.which("wmctrl"):
                _run_quiet(["wmctrl", "-i", "-r", hex(xid), "-t", "-1"])
                _run_quiet(["wmctrl", "-i", "-r", hex(xid), "-b", "add,sticky,above"])
                _run_quiet(["wmctrl", "-i", "-r", hex(xid), "-b", "add,skip_taskbar,skip_pager"])
                _run_quiet(
                    ["wmctrl", "-i", "-r", hex(xid), "-e", f"0,0,0,{self.screen_w},{BAR_HEIGHT}"]
                )
            elif shutil.which("xdotool"):
                _run_quiet(["xdotool", "windowmove", str(xid), "0", "0"])
                _run_quiet(["xdotool", "windowsize", str(xid), str(self.screen_w), str(BAR_HEIGHT)])
                _run_quiet(["xdotool", "windowraise", str(xid)])

        def setup_struts(self) -> None:
            """Publish top-edge EWMH strut properties on X11."""
            if not self.is_x11:
                return
            xid = self._self_xid()
            if not xid:
                return
            end_x = max(0, self.screen_w - 1)
            if self.xdisp is not None:
                try:
                    win = self.xdisp.create_resource_object("window", xid)
                    atom_sp = self.xdisp.intern_atom("_NET_WM_STRUT_PARTIAL")
                    atom_st = self.xdisp.intern_atom("_NET_WM_STRUT")
                    win.change_property(
                        atom_sp,
                        xlib_xatom.CARDINAL,
                        32,
                        [0, 0, BAR_HEIGHT, 0, 0, 0, 0, 0, 0, end_x, 0, 0],
                    )
                    win.change_property(atom_st, xlib_xatom.CARDINAL, 32, [0, 0, BAR_HEIGHT, 0])
                    self.xdisp.flush()
                    return
                except x_errors:
                    pass
            if shutil.which("xprop"):
                strut_partial = f"0, 0, {BAR_HEIGHT}, 0, 0, 0, 0, 0, 0, {end_x}, 0, 0"
                strut = f"0, 0, {BAR_HEIGHT}, 0"
                _run_quiet(
                    [
                        "xprop",
                        "-id",
                        str(xid),
                        "-f",
                        "_NET_WM_STRUT_PARTIAL",
                        "32c",
                        "-set",
                        "_NET_WM_STRUT_PARTIAL",
                        strut_partial,
                    ]
                )
                _run_quiet(
                    [
                        "xprop",
                        "-id",
                        str(xid),
                        "-f",
                        "_NET_WM_STRUT",
                        "32c",
                        "-set",
                        "_NET_WM_STRUT",
                        strut,
                    ]
                )

        def run_cmd(self, cmd: str) -> None:
            """Launch an action button command via Sway IPC or the system shell."""
            if not cmd:
                return
            if self.has_sway:
                _spawn_command(["swaymsg", "exec", cmd])
            else:
                _spawn_command(cmd, shell=True)

        def on_exit_session(self, _widget: Any = None) -> None:
            """Request a graceful exit from the active window manager or bar."""
            exit_cmd = os.environ.get("WWM_EXIT_CMD", "")
            wm_hint = os.environ.get("WWM_WM", "")
            if exit_cmd:
                _spawn_command(exit_cmd, shell=True)
            elif self.has_sway:
                _spawn_command(["swaymsg", "exit"])
            elif self.has_hypr:
                _spawn_command(["hyprctl", "dispatch", "exit"])
            elif self.has_niri:
                _spawn_command(["niri", "msg", "action", "quit", "--skip-confirmation"])
            elif os.environ.get("RIVER_SOCKET") and shutil.which("riverctl"):
                _spawn_command(["riverctl", "exit"])
            elif wm_hint == "labwc" and shutil.which("labwc"):
                _spawn_command(["labwc", "--exit"])
            elif wm_hint == "openbox" and shutil.which("openbox"):
                _spawn_command(["openbox", "--exit"])
            elif os.environ.get("DISPLAY") and wm_hint == "jwm" and shutil.which("jwm"):
                _spawn_command(["jwm", "-exit"])
            elif os.environ.get("DISPLAY") and wm_hint and shutil.which("pkill"):
                _spawn_command(["pkill", "-TERM", "-x", wm_hint])
            else:
                gtk.main_quit()

        def on_close_app(self, _widget: Any = None) -> None:
            """Close the currently focused non-bar application window."""
            if self.has_sway:
                tree = _load_json_command(["swaymsg", "-t", "get_tree"], timeout=1.0)
                target_id = pick_sway_target_con_id(tree) if isinstance(tree, dict) else None
                if target_id is not None:
                    _spawn_command(["swaymsg", f"[con_id={target_id}] kill"])
            elif self.has_hypr:
                _spawn_command(["hyprctl", "dispatch", "killactive"])
            elif self.has_niri:
                _spawn_command(["niri", "msg", "action", "close-window"])
            elif os.environ.get("RIVER_SOCKET") and shutil.which("riverctl"):
                _spawn_command(["riverctl", "close"])
            else:
                if shutil.which("xdotool"):
                    res = _run_capture(["xdotool", "getactivewindow"], timeout=0.8)
                    if res is not None:
                        act_id = res[1].strip()
                        self_xid = str(self._self_xid() or "")
                        if act_id and act_id != self_xid:
                            _spawn_command(["xdotool", "windowclose", act_id])
                            return
                if shutil.which("wmctrl"):
                    _spawn_command(["wmctrl", "-c", ":ACTIVE:"])
                elif shutil.which("wlrctl"):
                    _spawn_command(["wlrctl", "window", "close"])

        def update_clock(self) -> bool:
            """Refresh the bar clock label with the current local minute."""
            self.clock_lbl.set_text(datetime.datetime.now().strftime("%Y-%m-%d %H:%M"))
            return True

        def _get_cwm_workspaces(self) -> tuple[list[int], int]:
            """Collect active and occupied 1-based workspace numbers for `cwm`."""
            used_nums = set(self.managed_workspaces)
            focused_num = self.current_fallback_ws
            if self.xdisp is not None:
                try:
                    cur_p = self.xdisp.screen().root.get_full_property(
                        self.atom_cur_desk, xlib_xatom.CARDINAL
                    )
                    if cur_p and cur_p.value:
                        focused_num = max(1, int(cur_p.value[0]) + 1)
                        used_nums.add(focused_num)
                except x_errors:
                    pass
            elif shutil.which("wmctrl"):
                dres = _run_capture(["wmctrl", "-d"], timeout=1.0)
                if dres is not None:
                    _, parsed_focus = parse_wmctrl_desktops(dres[1])
                    if dres[1].strip():
                        focused_num = parsed_focus
                        used_nums.add(focused_num)
            if shutil.which("wmctrl"):
                lres = _run_capture(["wmctrl", "-l"], timeout=1.0)
                if lres is not None:
                    self_xid = self._self_xid()
                    for line in lres[1].splitlines():
                        parts = line.split(None, 3)
                        if len(parts) < 3:
                            continue
                        try:
                            wid = int(parts[0], 16)
                            wdesk = int(parts[1])
                        except ValueError:
                            continue
                        title = parts[3] if len(parts) == 4 else ""
                        if wid == self_xid or title == "wwm-bar":
                            continue
                        if wdesk >= 0:
                            used_nums.add(wdesk + 1)
            return sorted(used_nums or {1}), focused_num

        def get_workspaces_info(self) -> tuple[list[int], int]:
            """Return `(sorted_workspaces, focused_workspace)` using 1-based indices."""
            if self.has_sway:
                focused_num = 1
                used_nums: set[int] = set()
                ws_list = _load_json_command(["swaymsg", "-t", "get_workspaces"], timeout=1.0)
                if isinstance(ws_list, list):
                    for ws in ws_list:
                        num = ws.get("num") if isinstance(ws, dict) else None
                        if isinstance(num, int):
                            used_nums.add(num)
                            if ws.get("focused"):
                                focused_num = num
                else:
                    used_nums = {1}
                return sorted(self.managed_workspaces.union(used_nums)), focused_num

            if self.has_hypr:
                focused_num = 1
                used_nums = set()
                ws_list = _load_json_command(["hyprctl", "workspaces", "-j"], timeout=1.0)
                act = _load_json_command(["hyprctl", "activeworkspace", "-j"], timeout=1.0)
                if isinstance(ws_list, list):
                    for ws in ws_list:
                        wid = ws.get("id") if isinstance(ws, dict) else None
                        if isinstance(wid, int) and wid > 0:
                            used_nums.add(wid)
                else:
                    used_nums = {1}
                if isinstance(act, dict) and isinstance(act.get("id"), int) and act["id"] > 0:
                    focused_num = act["id"]
                return sorted(self.managed_workspaces.union(used_nums)), focused_num

            if self.has_niri:
                focused_num = 1
                used_nums = set()
                ws_list = _load_json_command(["niri", "msg", "-j", "workspaces"], timeout=1.0)
                if isinstance(ws_list, list):
                    for ws in ws_list:
                        idx = ws.get("idx") if isinstance(ws, dict) else None
                        if isinstance(idx, int) and idx > 0:
                            used_nums.add(idx)
                            if ws.get("is_focused"):
                                focused_num = idx
                else:
                    used_nums = {1}
                return sorted(self.managed_workspaces.union(used_nums)), focused_num

            if os.environ.get("WWM_WM", "") == "cwm":
                return self._get_cwm_workspaces()

            if shutil.which("wmctrl"):
                res = _run_capture(["wmctrl", "-d"], timeout=1.0)
                if res is not None:
                    all_ws, focused_num = parse_wmctrl_desktops(res[1])
                    if all_ws:
                        return all_ws, focused_num

            if self.xdisp is not None:
                try:
                    root = self.xdisp.screen().root
                    num_p = root.get_full_property(self.atom_num_desks, xlib_xatom.CARDINAL)
                    cur_p = root.get_full_property(self.atom_cur_desk, xlib_xatom.CARDINAL)
                    total = int(num_p.value[0]) if num_p and num_p.value else 1
                    cur = int(cur_p.value[0]) if cur_p and cur_p.value else 0
                    if total >= 1:
                        return list(range(1, total + 1)), max(1, min(total, cur + 1))
                except x_errors:
                    pass

            return sorted(self.managed_workspaces), self.current_fallback_ws

        def _get_x11_windows_xlib(self, self_xid: int) -> list[tuple[str, str, bool]] | None:
            """List non-bar X11 windows on the active desktop via `python-xlib`."""
            if self.xdisp is None:
                return None
            windows: list[tuple[str, str, bool]] = []
            try:
                root = self.xdisp.screen().root
                cur_desk: int | None = None
                cur_prop = root.get_full_property(self.atom_cur_desk, xlib_xatom.CARDINAL)
                if cur_prop and cur_prop.value:
                    cur_desk = int(cur_prop.value[0])
                act_prop = root.get_full_property(self.atom_active, xlib_xatom.WINDOW)
                active_wid = act_prop.value[0] if act_prop and act_prop.value else 0
                if not active_wid:
                    try:
                        focus_win = self.xdisp.get_input_focus().focus
                        if hasattr(focus_win, "id"):
                            active_wid = focus_win.id
                    except x_errors:
                        pass
                prop = root.get_full_property(self.atom_client_list, xlib_xatom.WINDOW)
                wids = list(prop.value) if prop and prop.value else []
                if not wids:
                    for child in root.query_tree().children:
                        try:
                            attrs = child.get_attributes()
                            if attrs.map_state == xlib_x.IsViewable and not attrs.override_redirect:
                                wids.append(child.id)
                        except x_errors:
                            continue
                for wid in wids:
                    if wid == self_xid:
                        continue
                    try:
                        win = self.xdisp.create_resource_object("window", wid)
                        wtype = win.get_full_property(self.atom_wtype, xlib_xatom.ATOM)
                        if wtype and self.atom_dock in wtype.value:
                            continue
                        wclass = win.get_wm_class()
                        if wclass and "wwm-bar" in wclass:
                            continue
                        if cur_desk is not None:
                            dprop = win.get_full_property(self.atom_wm_desk, xlib_xatom.CARDINAL)
                            if dprop and dprop.value:
                                wdesk = int(dprop.value[0])
                                if wdesk != cur_desk and wdesk != ALL_DESKTOPS:
                                    continue
                        title = self._read_x11_title(win, wclass, f"Window {wid}")
                        if title == "wwm-bar":
                            continue
                        windows.append((str(wid), title, wid == active_wid))
                    except x_errors:
                        continue
                return windows
            except x_errors:
                return None

        def get_windows(self) -> list[tuple[str, str, bool]]:
            """Return `(id_str, title, is_active)` windows for the active workspace."""
            if self.has_sway:
                tree = _load_json_command(["swaymsg", "-t", "get_tree"], timeout=1.0)
                return extract_sway_windows(tree) if isinstance(tree, dict) else []

            if self.has_hypr:
                windows: list[tuple[str, str, bool]] = []
                clients = _load_json_command(["hyprctl", "clients", "-j"], timeout=1.0)
                active = _load_json_command(["hyprctl", "activewindow", "-j"], timeout=1.0)
                active_ws = _load_json_command(["hyprctl", "activeworkspace", "-j"], timeout=1.0)
                active_addr = active.get("address", "") if isinstance(active, dict) else ""
                active_ws_id = active_ws.get("id") if isinstance(active_ws, dict) else None
                if isinstance(clients, list):
                    for client in clients:
                        if not isinstance(client, dict):
                            continue
                        ws_info = client.get("workspace") or {}
                        if active_ws_id is not None and ws_info.get("id") != active_ws_id:
                            continue
                        cls = str(client.get("class") or "")
                        title = str(client.get("title") or cls or "Window")
                        if cls == "wwm-bar" or title == "wwm-bar":
                            continue
                        addr = str(client.get("address") or "")
                        if addr:
                            windows.append((addr, title, addr == active_addr))
                return windows

            if self.has_niri:
                windows = []
                ws_list = _load_json_command(["niri", "msg", "-j", "workspaces"], timeout=1.0)
                active_ws_id = None
                if isinstance(ws_list, list):
                    for ws in ws_list:
                        if isinstance(ws, dict) and ws.get("is_focused"):
                            active_ws_id = ws.get("id")
                            break
                win_list = _load_json_command(["niri", "msg", "-j", "windows"], timeout=1.0)
                if isinstance(win_list, list):
                    for item in win_list:
                        if not isinstance(item, dict):
                            continue
                        if active_ws_id is not None and item.get("workspace_id") != active_ws_id:
                            continue
                        app_id = str(item.get("app_id") or "")
                        title = str(item.get("title") or app_id or "Window")
                        if app_id == "wwm-bar" or title == "wwm-bar":
                            continue
                        wid = item.get("id")
                        if wid is not None:
                            windows.append((str(wid), title, bool(item.get("is_focused"))))
                return windows

            self_xid = self._self_xid()
            xlib_windows = self._get_x11_windows_xlib(self_xid)
            if xlib_windows is not None:
                return xlib_windows

            windows = []
            if shutil.which("wmctrl"):
                active_wid = 0
                cur_desk: int | None = None
                dres = _run_capture(["wmctrl", "-d"], timeout=1.0)
                if dres is not None and dres[1].strip():
                    _, focused_one = parse_wmctrl_desktops(dres[1])
                    cur_desk = focused_one - 1
                if shutil.which("xprop"):
                    ap = _run_capture(["xprop", "-root", "_NET_ACTIVE_WINDOW"], timeout=0.8)
                    if ap is not None and "0x" in ap[1]:
                        _, parsed_act = parse_xprop_root_clients(ap[1], self_xid=self_xid)
                        active_wid = parsed_act or 0
                lres = _run_capture(["wmctrl", "-l"], timeout=1.0)
                if lres is not None:
                    for line in lres[1].splitlines():
                        parts = line.split(None, 3)
                        if len(parts) < 3:
                            continue
                        try:
                            wid = int(parts[0], 16)
                        except ValueError:
                            continue
                        if wid == self_xid:
                            continue
                        try:
                            wdesk = int(parts[1])
                            if cur_desk is not None and wdesk not in (-1, cur_desk):
                                continue
                        except ValueError:
                            pass
                        title = parts[3] if len(parts) == 4 else "Window"
                        if title == "wwm-bar":
                            continue
                        windows.append((str(wid), title, wid == active_wid))
                return windows

            if shutil.which("xdotool"):
                act_res = _run_capture(["xdotool", "getactivewindow"], timeout=0.8)
                active_str = act_res[1].strip() if act_res is not None else ""
                sres = _run_capture(
                    ["xdotool", "search", "--onlyvisible", "--name", ""], timeout=1.0
                )
                if sres is not None:
                    for wid in parse_xdotool_ids(sres[1], self_xid=self_xid):
                        w_str = str(wid)
                        nres = _run_capture(["xdotool", "getwindowname", w_str], timeout=0.5)
                        title = nres[1].strip() if nres is not None else ""
                        if not title or title == "wwm-bar":
                            continue
                        windows.append((w_str, title, w_str == active_str))
            return windows

        def focus_window(self, wid: str) -> None:
            """Activate and raise the window identified by WID."""
            if self.has_sway:
                _spawn_command(["swaymsg", f"[con_id={wid}]", "focus"])
            elif self.has_hypr:
                _spawn_command(["hyprctl", "dispatch", "focuswindow", f"address:{wid}"])
            elif self.has_niri:
                _spawn_command(["niri", "msg", "action", "focus-window", "--id", str(wid)])
            else:
                focused = False
                if self.xdisp is not None:
                    try:
                        win = self.xdisp.create_resource_object("window", int(wid))
                        self._send_client_message(
                            win, self.atom_active, (2, xlib_x.CurrentTime, 0, 0, 0)
                        )
                        win.raise_window()
                        win.set_input_focus(xlib_x.RevertToPointerRoot, xlib_x.CurrentTime)
                        self.xdisp.flush()
                        focused = True
                    except x_errors:
                        pass
                if shutil.which("wmctrl"):
                    try:
                        _spawn_command(["wmctrl", "-i", "-a", hex(int(wid))])
                    except ValueError:
                        pass
                elif not focused and shutil.which("xdotool"):
                    _spawn_command(["xdotool", "windowactivate", str(wid)])

        def set_desktop_count(self, count: int) -> None:
            """Update `_NET_NUMBER_OF_DESKTOPS` on EWMH X11 window managers."""
            target = max(1, int(count))
            wm_name = os.environ.get("WWM_WM", "")
            if self.has_sway or self.has_hypr or self.has_niri or wm_name == "cwm":
                return
            if self.xdisp is not None:
                try:
                    root = self.xdisp.screen().root
                    self._send_client_message(root, self.atom_num_desks, (target, 0, 0, 0, 0))
                    self.xdisp.sync()
                except x_errors:
                    pass
            if shutil.which("wmctrl"):
                _run_quiet(["wmctrl", "-n", str(target)], timeout=1.5)

        def _move_x11_window_desk(self, wid: int, target_desk: int) -> None:
            """Move X11 window WID to zero-based virtual desktop TARGET_DESK."""
            if self.xdisp is not None:
                try:
                    win = self.xdisp.create_resource_object("window", int(wid))
                    self._send_client_message(
                        win, self.atom_wm_desk, (int(target_desk), 2, 0, 0, 0)
                    )
                    self.xdisp.sync()
                    return
                except x_errors:
                    pass
            if shutil.which("wmctrl"):
                _run_quiet(
                    ["wmctrl", "-i", "-r", hex(int(wid)), "-t", str(int(target_desk))],
                    timeout=1.5,
                )

        def _list_x11_window_desks(self) -> list[tuple[int, int]]:
            """Return `(xid, desktop_index)` pairs for non-bar X11 clients."""
            items: list[tuple[int, int]] = []
            self_xid = self._self_xid()
            if self.xdisp is not None:
                try:
                    root = self.xdisp.screen().root
                    prop = root.get_full_property(self.atom_client_list, xlib_xatom.WINDOW)
                    wids = list(prop.value) if prop and prop.value else []
                    for wid in wids:
                        if wid == self_xid:
                            continue
                        try:
                            win = self.xdisp.create_resource_object("window", wid)
                            wtype = win.get_full_property(self.atom_wtype, xlib_xatom.ATOM)
                            if wtype and self.atom_dock in wtype.value:
                                continue
                            wclass = win.get_wm_class()
                            if wclass and "wwm-bar" in wclass:
                                continue
                            dprop = win.get_full_property(self.atom_wm_desk, xlib_xatom.CARDINAL)
                            if dprop and dprop.value:
                                items.append((wid, int(dprop.value[0])))
                        except x_errors:
                            continue
                    return items
                except x_errors:
                    pass
            if shutil.which("wmctrl"):
                res = _run_capture(["wmctrl", "-l"], timeout=1.5)
                if res is not None:
                    for line in res[1].splitlines():
                        parts = line.split(None, 3)
                        if len(parts) < 3:
                            continue
                        try:
                            wid = int(parts[0], 16)
                            desk = int(parts[1])
                        except ValueError:
                            continue
                        title = parts[3] if len(parts) == 4 else ""
                        if wid == self_xid or title == "wwm-bar":
                            continue
                        items.append((wid, desk))
            return items

        def switch_ws(self, num: int) -> None:
            """Switch focus to 1-based workspace NUM and refresh bar state."""
            if self.has_sway:
                _spawn_command(["swaymsg", "workspace", "number", str(num)])
            elif self.has_hypr:
                _spawn_command(["hyprctl", "dispatch", "workspace", str(num)])
            elif self.has_niri:
                _spawn_command(["niri", "msg", "action", "focus-workspace", str(num)])
            else:
                zero_idx = max(0, int(num) - 1)
                if self.xdisp is not None:
                    try:
                        root = self.xdisp.screen().root
                        self._send_client_message(
                            root, self.atom_cur_desk, (zero_idx, xlib_x.CurrentTime, 0, 0, 0)
                        )
                        self.xdisp.sync()
                    except x_errors:
                        pass
                if shutil.which("wmctrl"):
                    _run_quiet(["wmctrl", "-s", str(zero_idx)], timeout=1.5)
                elif shutil.which("xdotool"):
                    _run_quiet(["xdotool", "set_desktop", str(zero_idx)], timeout=1.5)
            self.current_fallback_ws = num
            self.refresh_tick()

        def on_add_ws(self, _widget: Any = None) -> None:
            """Create and focus the next sequential workspace."""
            all_ws, _ = self.get_workspaces_info()
            next_num = (max(all_ws) + 1) if all_ws else 1
            self.managed_workspaces.add(next_num)
            self.set_desktop_count(max(next_num, len(all_ws) + 1))
            self.switch_ws(next_num)

        def on_del_ws(self, _widget: Any = None) -> None:
            """Move windows off the focused workspace and delete it when possible."""
            all_ws, focused_num = self.get_workspaces_info()
            plan = plan_delete_workspace(all_ws, focused_num)
            if plan is None:
                return
            target_num, remaining = plan
            if self.has_sway:
                _run_quiet(
                    [
                        "swaymsg",
                        f"[workspace=__focused__] move container to workspace number {target_num}",
                    ],
                    timeout=1.5,
                )
                self.managed_workspaces.discard(focused_num)
                self.switch_ws(target_num)
            elif self.has_hypr or self.has_niri:
                self.managed_workspaces.discard(focused_num)
                self.switch_ws(target_num)
            else:
                wm_name = os.environ.get("WWM_WM", "")
                del_idx = focused_num - 1
                if wm_name == "cwm":
                    for wid, wdesk in self._list_x11_window_desks():
                        if wdesk == del_idx:
                            self._move_x11_window_desk(wid, target_num - 1)
                    self.managed_workspaces.discard(focused_num)
                    self.switch_ws(target_num)
                else:
                    final_num = target_num if target_num < focused_num else max(1, target_num - 1)
                    final_idx = final_num - 1
                    for wid, wdesk in self._list_x11_window_desks():
                        if wdesk < 0 or wdesk == ALL_DESKTOPS:
                            continue
                        if wdesk == del_idx:
                            if final_idx != del_idx:
                                self._move_x11_window_desk(wid, final_idx)
                        elif wdesk > del_idx:
                            self._move_x11_window_desk(wid, wdesk - 1)
                    self.switch_ws(final_num)
                    self.set_desktop_count(len(remaining))
                    self.managed_workspaces = set(range(1, len(remaining) + 1))
                    self.refresh_tick()

        def update_workspaces(self) -> None:
            """Rebuild workspace switcher buttons when the workspace snapshot changes."""
            all_ws, focused_num = self.get_workspaces_info()
            current_state = (tuple(all_ws), focused_num)
            if current_state == self.last_ws_state:
                return
            self.last_ws_state = current_state
            for child in self.ws_box.get_children():
                self.ws_box.remove(child)
            for num in all_ws:
                button = gtk.Button(label=str(num))
                css_class = "ws-active" if num == focused_num else "ws-inactive"
                button.get_style_context().add_class(css_class)
                button.connect("clicked", lambda _w, n=num: self.switch_ws(n))
                self.ws_box.pack_start(button, False, False, 0)
            self.ws_box.show_all()

        def update_windows(self) -> None:
            """Rebuild window tab buttons when the active workspace window list changes."""
            windows = self.get_windows()
            current_state = tuple((str(w), str(t), bool(f)) for w, t, f in windows)
            if current_state == self.last_win_state:
                return
            self.last_win_state = current_state
            for child in self.tabs_box.get_children():
                self.tabs_box.remove(child)
            for wid, title, is_active in windows:
                button = gtk.Button(label=truncate_tab_title(title))
                button.set_tooltip_text(title)
                css_class = "win-tab-active" if is_active else "win-tab"
                button.get_style_context().add_class(css_class)
                button.connect("clicked", lambda _w, w=wid: self.focus_window(w))
                self.tabs_box.pack_start(button, False, False, 0)
            self.tabs_box.show_all()

        def _get_tile_state(self) -> tuple[int, list[int]]:
            """Return `(current_desktop, tileable_xids)` for the active X11 desktop."""
            self_xid = self._self_xid()
            cur_desk = 0
            tile_wids: list[int] = []
            if self.xdisp is not None:
                try:
                    root = self.xdisp.screen().root
                    cur_prop = root.get_full_property(self.atom_cur_desk, xlib_xatom.CARDINAL)
                    if cur_prop and cur_prop.value:
                        cur_desk = int(cur_prop.value[0])
                    prop = root.get_full_property(self.atom_client_list, xlib_xatom.WINDOW)
                    wids = list(prop.value) if prop and prop.value else []
                    if not wids:
                        wids = [
                            cid
                            for child in root.query_tree().children
                            if (cid := getattr(child, "id", 0))
                        ]
                    for wid in wids:
                        if not wid or wid == self_xid:
                            continue
                        try:
                            win = self.xdisp.create_resource_object("window", wid)
                            attrs = win.get_attributes()
                            if (
                                not attrs
                                or attrs.override_redirect
                                or attrs.map_state != xlib_x.IsViewable
                            ):
                                continue
                            wclass = win.get_wm_class()
                            if wclass and any("wwm-bar" in str(c).lower() for c in wclass):
                                continue
                            if self._read_x11_title(win, None, "") == "wwm-bar":
                                continue
                            if win.get_wm_transient_for():
                                continue
                            wtype = win.get_full_property(self.atom_wtype, xlib_xatom.ATOM)
                            if wtype and wtype.value and any(t in self.skip_types for t in wtype.value):
                                continue
                            istate = win.get_full_property(self.atom_icccm_state, 0)
                            if istate and istate.value and int(istate.value[0]) != 1:
                                continue
                            sprop = win.get_full_property(self.atom_wm_state, xlib_xatom.ATOM)
                            if sprop and sprop.value:
                                states = set(sprop.value)
                                if self.atom_hidden in states or self.atom_fullscreen in states:
                                    continue
                            dprop = win.get_full_property(self.atom_wm_desk, xlib_xatom.CARDINAL)
                            if dprop and dprop.value:
                                wdesk = int(dprop.value[0])
                                if wdesk != cur_desk and wdesk != ALL_DESKTOPS:
                                    continue
                            tile_wids.append(wid)
                        except x_errors:
                            continue
                    return cur_desk, tile_wids
                except x_errors:
                    pass

            if shutil.which("xprop"):
                rp = _run_capture(
                    ["xprop", "-root", "_NET_CURRENT_DESKTOP", "_NET_CLIENT_LIST"], timeout=1.0
                )
                if rp is not None:
                    cur_desk = parse_xprop_current_desktop(rp[1], default=0)
                    cand_wids, _ = parse_xprop_root_clients(rp[1], self_xid=self_xid)
                    for wid in cand_wids:
                        wp = _run_capture(
                            [
                                "xprop",
                                "-id",
                                hex(wid),
                                "_NET_WM_WINDOW_TYPE",
                                "_NET_WM_STATE",
                                "WM_TRANSIENT_FOR",
                                "WM_STATE",
                                "_NET_WM_DESKTOP",
                                "WM_CLASS",
                            ],
                            timeout=0.5,
                        )
                        if wp is None or wp[0] != 0:
                            continue
                        if not should_skip_xprop_window(wp[1], cur_desk):
                            tile_wids.append(wid)
            return cur_desk, tile_wids

        def _read_frame_extents(self, wid: int) -> tuple[int, int, int, int]:
            """Read `(left, right, top, bottom)` frame extents for X11 window WID."""
            if self.xdisp is not None:
                try:
                    win = self.xdisp.create_resource_object("window", wid)
                    prop = win.get_full_property(self.atom_frame_extents, xlib_xatom.CARDINAL)
                    if prop and prop.value and len(prop.value) >= 4:
                        ext = (
                            int(prop.value[0]),
                            int(prop.value[1]),
                            int(prop.value[2]),
                            int(prop.value[3]),
                        )
                        if any(val > 0 for val in ext):
                            self.learned_extents = ext
                            return ext
                    geom = win.get_geometry()
                    bw = int(getattr(geom, "border_width", 0) or 0)
                    if bw > 0:
                        return (bw, bw, bw, bw)
                except x_errors:
                    pass
                return self.learned_extents
            if shutil.which("xprop"):
                res = _run_capture(["xprop", "-id", hex(wid), "_NET_FRAME_EXTENTS"], timeout=0.5)
                if res is not None:
                    ext = parse_xprop_frame_extents(res[1])
                    if ext is not None:
                        self.learned_extents = ext
                        return ext
            return self.learned_extents

        def _strip_resize_inc(self, wid: int) -> None:
            """Clear `PResizeInc`/`PBaseSize` hints on WID so terminals tile flush."""
            if self.xdisp is None:
                return
            try:
                win = self.xdisp.create_resource_object("window", wid)
                prop = win.get_full_property(self.atom_normal_hints, self.atom_size_hints)
                if prop and prop.value and len(prop.value) >= 11:
                    vals = [int(v) for v in prop.value]
                    flags = vals[0]
                    if (flags & RESIZE_INC_MASK) or vals[9] > 1 or vals[10] > 1:
                        vals[0] = flags & ~RESIZE_INC_MASK
                        vals[9] = 1
                        vals[10] = 1
                        win.change_property(self.atom_normal_hints, self.atom_size_hints, 32, vals)
            except x_errors:
                pass

        def _read_win_geom(self, wid: int) -> tuple[int, int, int, int] | None:
            """Read root-relative `(x, y, width, height)` geometry of X11 window WID."""
            if self.xdisp is not None:
                try:
                    win = self.xdisp.create_resource_object("window", wid)
                    root = self.xdisp.screen().root
                    geom = win.get_geometry()
                    pos = root.translate_coords(win, 0, 0)
                    return (int(pos.x), int(pos.y), int(geom.width), int(geom.height))
                except x_errors:
                    return None
            if shutil.which("xdotool"):
                res = _run_capture(
                    ["xdotool", "getwindowgeometry", "--shell", str(wid)], timeout=0.5
                )
                if res is not None:
                    return parse_xdotool_geometry(res[1])
            return None

        def _unmaximize_win(self, wid: int) -> None:
            """Clear vertical and horizontal maximized EWMH states on WID."""
            if self.xdisp is not None:
                try:
                    win = self.xdisp.create_resource_object("window", wid)
                    sprop = win.get_full_property(self.atom_wm_state, xlib_xatom.ATOM)
                    if sprop and sprop.value:
                        states = set(sprop.value)
                        if self.atom_max_vert in states or self.atom_max_horz in states:
                            self._send_client_message(
                                win,
                                self.atom_wm_state,
                                (0, self.atom_max_vert, self.atom_max_horz, 2, 0),
                            )
                            self.xdisp.sync()
                    return
                except x_errors:
                    pass
            if shutil.which("wmctrl"):
                _run_quiet(
                    ["wmctrl", "-i", "-r", hex(wid), "-b", "remove,maximized_vert,maximized_horz"],
                    timeout=0.8,
                )
            elif shutil.which("xdotool"):
                _run_quiet(
                    [
                        "xdotool",
                        "windowstate",
                        "--remove",
                        "MAXIMIZED_VERT",
                        "--remove",
                        "MAXIMIZED_HORZ",
                        str(wid),
                    ],
                    timeout=0.8,
                )

        def _place_win(
            self,
            wid: int,
            sx: int,
            sy: int,
            sw: int,
            sh: int,
            extents: tuple[int, int, int, int],
        ) -> None:
            """Move and resize WID to fit `(sx, sy, sw, sh)` accounting for EXTENTS."""
            left, _, top, _ = extents
            cw, ch = clamp_client_bounds(sw, sh, extents)
            pos_x = int(sx)
            pos_y = max(BAR_HEIGHT, int(sy))
            self.target_client_geoms[wid] = (pos_x + left, pos_y + top, cw, ch)
            self._strip_resize_inc(wid)
            self._unmaximize_win(wid)
            if self.xdisp is not None:
                try:
                    win = self.xdisp.create_resource_object("window", wid)
                    if self.supports_moveresize:
                        flags = 1 | (0xF << 8) | (2 << 12)
                        self._send_client_message(
                            win, self.atom_moveresize, (flags, pos_x, pos_y, cw, ch)
                        )
                    else:
                        win.configure(x=pos_x, y=pos_y, width=cw, height=ch)
                    self.xdisp.sync()
                    return
                except x_errors:
                    pass
            if shutil.which("wmctrl"):
                _run_quiet(
                    ["wmctrl", "-i", "-r", hex(wid), "-e", f"0,{pos_x},{pos_y},{cw},{ch}"],
                    timeout=0.8,
                )
                return
            if shutil.which("xdotool"):
                _run_quiet(["xdotool", "windowmove", str(wid), str(pos_x), str(pos_y)], timeout=0.8)
                _run_quiet(["xdotool", "windowsize", str(wid), str(cw), str(ch)], timeout=0.8)

        def _apply_master_stack(
            self,
            tile_wids: Sequence[int],
            extents_map: dict[int, tuple[int, int, int, int]],
        ) -> None:
            """Tile TILE_WIDS using recursive master-stack geometry."""
            for wid, rx, ry, rw, rh in compute_master_stack_rects(
                tile_wids, self.screen_w, self.screen_h
            ):
                self._place_win(wid, rx, ry, rw, rh, extents_map.get(wid, self.learned_extents))

        def _settle_recheck(self) -> bool:
            """Re-run tiling once during the post-layout settle window."""
            self.apply_x11_tiling()
            return False

        def _record_settled_geoms(self, tile_wids: Sequence[int]) -> None:
            """Snapshot current client geometries to detect later manual moves."""
            self.settled_geoms = {}
            for wid in tile_wids:
                geom = self._read_win_geom(wid)
                if geom is not None:
                    self.settled_geoms[wid] = geom

        def _schedule_settle(self, tile_wids: Sequence[int], now: float) -> None:
            """Start the settle window and queue delayed geometry rechecks."""
            self.tile_settle_deadline = now + 0.65
            self._record_settled_geoms(tile_wids)
            for delay in (60, 160, 350):
                glib.timeout_add(delay, self._settle_recheck)

        def apply_x11_tiling(self) -> None:
            """Maintain X11 master-stack tiling while honoring manual user moves."""
            if not self.is_x11_tiling:
                return
            cur_desk, tile_wids = self._get_tile_state()
            state_key = (cur_desk, tuple(tile_wids))
            now = time.monotonic()
            extents_map = {wid: self._read_frame_extents(wid) for wid in tile_wids}

            if state_key != self.tiling_state_key:
                self.tiling_state_key = state_key
                self.manual_override = False
                self.last_extents = dict(extents_map)
                self.target_client_geoms = {}
                self._apply_master_stack(tile_wids, extents_map)
                self._schedule_settle(tile_wids, now)
                return

            if not tile_wids:
                return

            if not self.manual_override and extents_map != self.last_extents:
                self.last_extents = dict(extents_map)
                self.target_client_geoms = {}
                self._apply_master_stack(tile_wids, extents_map)
                self._schedule_settle(tile_wids, now)
                return

            if now < self.tile_settle_deadline:
                if not self.manual_override:
                    for wid in tile_wids:
                        geom = self._read_win_geom(wid)
                        target = self.target_client_geoms.get(wid)
                        if (
                            geom is not None
                            and target is not None
                            and any(abs(geom[idx] - target[idx]) > 4 for idx in range(4))
                        ):
                            self._apply_master_stack(tile_wids, extents_map)
                            break
                self._record_settled_geoms(tile_wids)
                return

            if not self.manual_override:
                for wid in tile_wids:
                    geom = self._read_win_geom(wid)
                    if geom is None:
                        continue
                    prev = self.settled_geoms.get(wid)
                    if prev is None:
                        self.settled_geoms[wid] = geom
                    elif any(abs(geom[idx] - prev[idx]) > 16 for idx in range(4)):
                        self.manual_override = True
                        break

        def refresh_tick(self) -> bool:
            """Synchronize X11 tiling, workspace buttons, and window tabs."""
            self.apply_x11_tiling()
            self.update_workspaces()
            self.update_windows()
            return True

    return WwmBar


def run_bar() -> int:
    """Start the GTK 3 desktop bar main loop when GTK 3 bindings are installed.

    Returns:
        Exit status `0` on normal exit or when GTK 3 is unavailable.
    """
    runtime = _load_gtk_and_xlib()
    if runtime is None:
        return 0
    bar_cls = _build_bar_class(runtime)
    bar_cls()
    try:
        runtime["Gtk"].main()
    except KeyboardInterrupt:
        pass
    return 0


def main() -> int:
    """Run the `wwm_bar` CLI entrypoint.

    Returns:
        Process exit status `0`.
    """
    return run_bar()


if __name__ == "__main__":
    raise SystemExit(main())
