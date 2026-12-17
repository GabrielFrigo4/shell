# ----------------------------------------------------------------
# Module: Smart File Opener Routing & Opener Selection
# ----------------------------------------------------------------
"""Target classification and native platform opener selection for `open-smart`."""

from __future__ import annotations

__lazy_modules__ = ["re"]

import re
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Iterable, Sequence

_URL_SCHEME_RE = re.compile(r"^[A-Za-z][A-Za-z0-9+.-]*://")
_INLINE_URI_PREFIXES: tuple[str, ...] = ("mailto:", "magnet:", "tel:")

EMACS_EXTENSIONS: frozenset[str] = frozenset(
    {
        "pdf",
        "epub",
        "djvu",
        "sqlite",
        "sqlite3",
        "db",
        "org",
        "md",
        "txt",
        "tex",
        "el",
        "sh",
        "py",
        "c",
        "h",
        "rs",
        "go",
        "js",
        "ts",
        "json",
        "yaml",
        "yml",
        "toml",
        "xml",
        "csv",
        "log",
        "diff",
        "patch",
        "zip",
        "tar",
        "gz",
        "xz",
        "zst",
        "7z",
    }
)


def is_url(target: str) -> bool:
    """Return whether TARGET uses a URI/URL scheme rather than a filesystem path.

    Requires `://` (or an explicit `mailto:`/`magnet:`/`tel:` prefix) so Windows
    drive letters such as `C:\\doc.pdf` are never mistaken for URL schemes.

    Args:
        target: Candidate file path, directory, or URL.

    Returns:
        `True` when TARGET is a URL/URI, otherwise `False`.
    """
    if not target:
        return False
    if _URL_SCHEME_RE.match(target):
        return True
    return target.lower().startswith(_INLINE_URI_PREFIXES)


def matches_emacs_extension(target: str) -> bool:
    """Return whether TARGET has a case-insensitive extension routed to Emacs.

    Always returns `False` for URLs, empty strings, and bare dotfiles without
    a secondary suffix.

    Args:
        target: Candidate file path or URL.

    Returns:
        `True` when TARGET ends with a supported Emacs extension.
    """
    if not target or is_url(target):
        return False
    basename = target.replace("\\", "/").rstrip("/")
    if not basename or basename != target.replace("\\", "/"):
        return False
    leaf = basename.rsplit("/", 1)[-1]
    suffix = Path(leaf).suffix.lower().lstrip(".")
    return bool(suffix) and suffix in EMACS_EXTENSIONS


def classify_open_target(target: str, inside_emacs: bool = False) -> str:
    """Classify TARGET into its `open-smart` dispatch route token.

    URLs always resolve to `"native"` even when their path ends with an Emacs
    extension (such as `https://example.org/file.pdf`) or when `INSIDE_EMACS`
    is active.

    Args:
        target: File path, directory, or URL passed to `open-smart`.
        inside_emacs: Whether the current shell runs inside Emacs.

    Returns:
        One of `"native"`, `"emacs-ext"`, `"emacs-inside"`, or `"emacs-both"`.
    """
    if is_url(target):
        return "native"
    ext_match = matches_emacs_extension(target)
    if ext_match and inside_emacs:
        return "emacs-both"
    if ext_match:
        return "emacs-ext"
    if inside_emacs:
        return "emacs-inside"
    return "native"


def route_open_targets(targets: Sequence[str], inside_emacs: bool = False) -> list[str]:
    """Classify every entry of TARGETS in order.

    Args:
        targets: Sequence of paths, directories, or URLs.
        inside_emacs: Whether the current shell runs inside Emacs.

    Returns:
        Ordered list of route tokens aligned 1-to-1 with TARGETS.
    """
    return [classify_open_target(target, inside_emacs=inside_emacs) for target in targets]


def select_native_opener(os_name: str, available_bins: Iterable[str]) -> str:
    """Select the highest-priority native platform opener.

    Args:
        os_name: Canonical OS token from `_dsk_get_os` (e.g. `"macos"`, `"linux"`).
        available_bins: Iterable of executable names present on `PATH`.

    Returns:
        One of `"open"`, `"cygstart"`, `"wslview"`, `"explorer-wsl"`,
        `"explorer"`, `"xdg-open"`, `"gio"`, or `""` when none are available.
    """
    bins = set(available_bins)
    if os_name.lower() in ("macos", "darwin"):
        return "open"
    if "cygstart" in bins:
        return "cygstart"
    if "wslview" in bins:
        return "wslview"
    if "explorer.exe" in bins:
        return "explorer-wsl" if "wslpath" in bins else "explorer"
    if "xdg-open" in bins:
        return "xdg-open"
    if "gio" in bins:
        return "gio"
    return ""
