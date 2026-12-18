# ----------------------------------------------------------------
# Module: X11 Root Pixmap & Xcursor Initialization Helper
# ----------------------------------------------------------------
"""Set an X11 solid root background pixmap and `left_ptr` Xcursor."""

from __future__ import annotations

__lazy_modules__ = ["ctypes", "glob", "sys"]

import ctypes
import ctypes.util
import glob
import sys
from collections.abc import Sequence

DEFAULT_ROOT_BG = "#181b20"

_X11_LIB_GLOBS: tuple[str, ...] = (
    "/usr/local/lib/libX11.so*",
    "/usr/lib/*/libX11.so*",
    "/usr/lib/libX11.so*",
)

_XCURSOR_LIB_GLOBS: tuple[str, ...] = (
    "/usr/local/lib/libXcursor.so*",
    "/usr/lib/*/libXcursor.so*",
    "/usr/lib/libXcursor.so*",
)


def normalize_hex_color(value: str | None) -> tuple[int, int, int] | None:
    """Parse VALUE into an 8-bit `(r, g, b)` tuple when valid six-digit hex.

    Args:
        value: Hexadecimal RGB color string with or without leading `#`.

    Returns:
        Tuple `(red, green, blue)` with values in `0..255`, or `None` when
        VALUE is empty or malformed.
    """
    if not value:
        return None
    cleaned = value.strip().removeprefix("#")
    if len(cleaned) != 6:
        return None
    try:
        return (
            int(cleaned[0:2], 16),
            int(cleaned[2:4], 16),
            int(cleaned[4:6], 16),
        )
    except ValueError:
        return None


def find_shared_library(name: str, fallback_globs: Sequence[str]) -> str | None:
    """Locate shared library NAME via `ctypes.util` or fallback glob patterns.

    Args:
        name: Logical library name passed to `ctypes.util.find_library`.
        fallback_globs: Ordered filesystem glob patterns probed on failure.

    Returns:
        Resolved library name or path, or `None` when unavailable.
    """
    try:
        found = ctypes.util.find_library(name)
    except (OSError, RuntimeError, ValueError):
        found = None
    if found:
        return found
    for pattern in fallback_globs:
        matches = sorted(glob.glob(pattern))
        if matches:
            return matches[0]
    return None


def set_xcursor_root(cursor_name: bytes = b"left_ptr") -> bool:
    """Assign CURSOR_NAME on the default X11 root window via `libXcursor`.

    Args:
        cursor_name: Encoded Xcursor glyph name to load and bind.

    Returns:
        `True` when the cursor was bound and flushed, otherwise `False`.
    """
    x11_path = find_shared_library("X11", _X11_LIB_GLOBS)
    xcursor_path = find_shared_library("Xcursor", _XCURSOR_LIB_GLOBS)
    if not x11_path or not xcursor_path:
        return False
    try:
        libx11 = ctypes.CDLL(x11_path)
        libxc = ctypes.CDLL(xcursor_path)
        libx11.XOpenDisplay.argtypes = [ctypes.c_char_p]
        libx11.XOpenDisplay.restype = ctypes.c_void_p
        libx11.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
        libx11.XDefaultRootWindow.restype = ctypes.c_ulong
        libxc.XcursorLibraryLoadCursor.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
        libxc.XcursorLibraryLoadCursor.restype = ctypes.c_ulong
        libx11.XDefineCursor.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong]
        libx11.XDefineCursor.restype = ctypes.c_int
        libx11.XFreeCursor.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
        libx11.XFreeCursor.restype = ctypes.c_int
        libx11.XFlush.argtypes = [ctypes.c_void_p]
        libx11.XFlush.restype = ctypes.c_int
        libx11.XCloseDisplay.argtypes = [ctypes.c_void_p]
        libx11.XCloseDisplay.restype = ctypes.c_int
    except (OSError, AttributeError):
        return False

    display_ptr = libx11.XOpenDisplay(None)
    if not display_ptr:
        return False
    try:
        root_win = libx11.XDefaultRootWindow(display_ptr)
        cursor_id = libxc.XcursorLibraryLoadCursor(display_ptr, cursor_name)
        if not cursor_id:
            return False
        libx11.XDefineCursor(display_ptr, root_win, cursor_id)
        libx11.XFreeCursor(display_ptr, cursor_id)
        libx11.XFlush(display_ptr)
        return True
    finally:
        libx11.XCloseDisplay(display_ptr)


def set_root_pixmap(color: str | None) -> bool:
    """Create a retained 1x1 solid root pixmap using `python-xlib`.

    Args:
        color: Six-digit hex color string (with or without `#`).

    Returns:
        `True` when `_XROOTPMAP_ID` and `ESETROOT_PMAP_ID` were updated.
    """
    rgb = normalize_hex_color(color)
    if rgb is None:
        return False
    try:
        from Xlib import X, Xatom, display
        from Xlib.error import XError
    except ImportError:
        return False
    red, green, blue = rgb
    try:
        conn = display.Display()
    except (OSError, XError, RuntimeError):
        return False
    try:
        screen = conn.screen()
        root = screen.root
        colormap = screen.default_colormap
        pixel = colormap.alloc_color(red * 257, green * 257, blue * 257).pixel
        pixmap = root.create_pixmap(1, 1, screen.root_depth)
        gc = pixmap.create_gc(foreground=pixel, background=pixel)
        pixmap.fill_rectangle(gc, 0, 0, 1, 1)
        gc.free()
        atom_xroot = conn.intern_atom("_XROOTPMAP_ID")
        atom_esetroot = conn.intern_atom("ESETROOT_PMAP_ID")
        root.change_property(atom_xroot, Xatom.PIXMAP, 32, [pixmap.id])
        root.change_property(atom_esetroot, Xatom.PIXMAP, 32, [pixmap.id])
        root.change_attributes(background_pixmap=pixmap.id)
        root.clear_area(0, 0, 0, 0, False)
        conn.set_close_down_mode(X.RetainPermanent)
        conn.sync()
        return True
    except (OSError, XError, RuntimeError, AttributeError):
        return False
    finally:
        try:
            conn.close()
        except (OSError, XError, RuntimeError):
            pass


def apply_x11_root(color: str | None = DEFAULT_ROOT_BG) -> tuple[bool, bool]:
    """Apply the solid root pixmap for COLOR and reset the root Xcursor.

    Args:
        color: Hex RGB background color passed to `set_root_pixmap`.

    Returns:
        Pair `(pixmap_applied, cursor_applied)` reporting each best-effort step.
    """
    pixmap_ok = set_root_pixmap(color)
    cursor_ok = set_xcursor_root()
    return pixmap_ok, cursor_ok


def main(argv: Sequence[str] | None = None) -> int:
    """Run the `x11_root` CLI entrypoint on best-effort basis.

    Args:
        argv: Optional command-line arguments where element 0 is a hex color.

    Returns:
        Always `0` because root styling is strictly best-effort.
    """
    args = list(sys.argv[1:] if argv is None else argv)
    color = args[0] if args else DEFAULT_ROOT_BG
    apply_x11_root(color)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
