# ----------------------------------------------------------------
# Module: Semantic Terminal UI & UTF-8 Stdio Helpers
# ----------------------------------------------------------------
"""Terminal status emission matching `core/ui.sh` and UTF-8 pipe guards."""

from __future__ import annotations

import os
import sys
from typing import TextIO

_ESC = "\x1b"
_RESET = f"{_ESC}[0m"
_CYAN = f"{_ESC}[1;36m"
_BLUE = f"{_ESC}[1;34m"
_GREEN = f"{_ESC}[1;32m"
_YELLOW = f"{_ESC}[1;33m"
_RED = f"{_ESC}[1;31m"


def configure_utf8_stdio() -> None:
    """Reconfigure standard streams to UTF-8 with replacement error handling.

    Avoids encoding failures on Windows consoles and redirected pipes without
    raising when a stream does not expose `reconfigure`.
    """
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if callable(reconfigure):
            try:
                reconfigure(encoding="utf-8", errors="replace")
            except (OSError, ValueError):
                pass


def _has_color(stream: TextIO) -> bool:
    """Return whether ANSI color output is permitted on STREAM.

    Args:
        stream: Target text stream to inspect.

    Returns:
        `True` when STREAM is a color-capable TTY and color is not disabled.
    """
    if os.environ.get("NO_COLOR") or os.environ.get("CLICOLOR") == "0":
        return False
    if os.environ.get("TERM", "") in ("", "dumb"):
        return False
    try:
        return stream.isatty()
    except OSError:
        return False


def _emit(
    color: str,
    tty_prefix: str,
    plain_prefix: str,
    message: str,
    stream: TextIO,
) -> None:
    """Write a formatted status line to STREAM and flush immediately.

    Args:
        color: ANSI escape prefix used on color-capable TTYs.
        tty_prefix: Glyphed prefix emitted when color is enabled.
        plain_prefix: ASCII prefix emitted for pipes or monochrome terminals.
        message: Status message body.
        stream: Destination text stream.
    """
    if _has_color(stream):
        stream.write(f"{color}{tty_prefix}{_RESET} {message}\n")
    else:
        stream.write(f"{plain_prefix} {message}\n")
    stream.flush()


def step(message: str, stream: TextIO | None = None) -> None:
    """Emit a primary step header line.

    Args:
        message: Step description.
        stream: Optional destination stream (defaults to stdout).
    """
    _emit(_CYAN, "==>", "==>", message, sys.stdout if stream is None else stream)


def sub(message: str, stream: TextIO | None = None) -> None:
    """Emit a secondary sub-step line.

    Args:
        message: Sub-step description.
        stream: Optional destination stream (defaults to stdout).
    """
    _emit(_BLUE, "  ↳", "  ->", message, sys.stdout if stream is None else stream)


def ok(message: str, stream: TextIO | None = None) -> None:
    """Emit a success status line.

    Args:
        message: Success description.
        stream: Optional destination stream (defaults to stdout).
    """
    _emit(_GREEN, "  ✅", "  OK", message, sys.stdout if stream is None else stream)


def warn(message: str, stream: TextIO | None = None) -> None:
    """Emit a warning status line to stderr by default.

    Args:
        message: Warning description.
        stream: Optional destination stream (defaults to stderr).
    """
    _emit(_YELLOW, "  ⚠️", "  WARN", message, sys.stderr if stream is None else stream)


def err(message: str, stream: TextIO | None = None) -> None:
    """Emit an error status line to stderr by default.

    Args:
        message: Error description.
        stream: Optional destination stream (defaults to stderr).
    """
    _emit(_RED, "  ❌", "  FAIL", message, sys.stderr if stream is None else stream)
