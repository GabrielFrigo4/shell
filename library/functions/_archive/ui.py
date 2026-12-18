# ----------------------------------------------------------------
# Module: Semantic Terminal UI & UTF-8 Stdio Helpers
# ----------------------------------------------------------------
"""Terminal status emission delegated to ``_ui`` and UTF-8 pipe guards."""

from __future__ import annotations

import _compat
import _ui
from _ui import (
    OS_ICONS,
    STATUS_ASCII,
    STATUS_GLYPHS,
    banner,
    emit,
    err,
    has_color,
    has_icons,
    info,
    ok,
    os_icon,
    step,
    sub,
    ui_tier,
    warn,
)

_has_color = has_color
_has_icons = has_icons
_emit = emit
_UI_MODULE = _ui

__all__ = [
    "OS_ICONS",
    "STATUS_ASCII",
    "STATUS_GLYPHS",
    "banner",
    "configure_utf8_stdio",
    "emit",
    "err",
    "has_color",
    "has_icons",
    "info",
    "ok",
    "os_icon",
    "step",
    "sub",
    "ui_tier",
    "warn",
]


def configure_utf8_stdio() -> None:
    """Reconfigure standard streams to UTF-8 with replacement error handling.

    Avoids encoding failures on Windows consoles and redirected pipes without
    raising when a stream does not expose ``reconfigure``.
    """
    _compat.configure_utf8_stdio()
