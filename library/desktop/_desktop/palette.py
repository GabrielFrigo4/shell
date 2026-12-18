# ----------------------------------------------------------------
# Module: Shared Desktop Color Palettes & Openbox Theme Renderer
# ----------------------------------------------------------------
"""Shared dark/light desktop color palettes and Openbox `themerc` rendering."""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class DesktopPalette:
    """Immutable hex color token set for ephemeral and standalone desktop sessions."""

    root: str
    bg: str
    panel: str
    border: str
    fg: str
    muted: str
    menu_bg: str
    hover: str
    accent: str
    accent_fg: str
    urgent: str

    def bare(self, name: str) -> str:
        """Return token NAME without a leading `#` prefix.

        Args:
            name: Attribute name on this palette (for example `"accent"`).

        Returns:
            Six-digit hexadecimal color string without `#`.

        Raises:
            AttributeError: When NAME is not a token on this palette.
        """
        value = getattr(self, name)
        if not isinstance(value, str):
            raise AttributeError(f"Token de paleta inválido: {name!r}")
        return value.removeprefix("#")


DARK_PALETTE = DesktopPalette(
    root="#181b20",
    bg="#1e222a",
    panel="#2a2e38",
    border="#3b404d",
    fg="#ffffff",
    muted="#9a9996",
    menu_bg="#1e222a",
    hover="#5e5c64",
    accent="#3daee9",
    accent_fg="#ffffff",
    urgent="#e05263",
)

LIGHT_PALETTE = DesktopPalette(
    root="#f6f5f4",
    bg="#f6f5f4",
    panel="#ffffff",
    border="#cdc7c2",
    fg="#241f31",
    muted="#5e5c64",
    menu_bg="#ffffff",
    hover="#77767b",
    accent="#3daee9",
    accent_fg="#ffffff",
    urgent="#e05263",
)


def normalize_scheme(scheme: str | None) -> str:
    """Normalize a color-scheme hint to `"light"` or `"dark"`.

    Args:
        scheme: Raw scheme label such as `"light"`, `"dark"`, or `None`.

    Returns:
        `"light"` when SCHEME matches `"light"` (case-insensitive), else `"dark"`.
    """
    if scheme and scheme.strip().lower() == "light":
        return "light"
    return "dark"


def get_palette(scheme: str | None) -> DesktopPalette:
    """Return the canonical desktop palette matching SCHEME.

    Args:
        scheme: Color-scheme hint (`"light"` or `"dark"`).

    Returns:
        `LIGHT_PALETTE` for `"light"`, otherwise `DARK_PALETTE`.
    """
    return LIGHT_PALETTE if normalize_scheme(scheme) == "light" else DARK_PALETTE


def render_openbox_themerc(palette: DesktopPalette, *, border_width: int = 0) -> str:
    """Render an Openbox 3 `themerc` document styled with PALETTE.

    Args:
        palette: Color token set to apply across window, OSD, and menu entries.
        border_width: Outer frame border thickness in pixels (non-negative).

    Returns:
        Complete LF-terminated `themerc` text.
    """
    bw = max(0, int(border_width))
    p = palette
    return (
        f"border.width: {bw}\n"
        f"border.color: {p.border}\n"
        "padding.width: 8\n"
        "padding.height: 5\n"
        "window.handle.width: 0\n"
        "window.client.padding.width: 0\n"
        "\n"
        f"window.active.border.color: {p.accent}\n"
        "window.active.title.bg: flat solid\n"
        f"window.active.title.bg.color: {p.panel}\n"
        "window.active.label.bg: flat solid\n"
        f"window.active.label.bg.color: {p.panel}\n"
        f"window.active.label.text.color: {p.fg}\n"
        "window.active.handle.bg: flat solid\n"
        f"window.active.handle.bg.color: {p.panel}\n"
        "window.active.grip.bg: flat solid\n"
        f"window.active.grip.bg.color: {p.accent}\n"
        "window.active.button.unpressed.bg: parentrelative\n"
        f"window.active.button.unpressed.image.color: {p.fg}\n"
        "window.active.button.pressed.bg: flat solid\n"
        f"window.active.button.pressed.bg.color: {p.accent}\n"
        f"window.active.button.pressed.image.color: {p.accent_fg}\n"
        "window.active.button.hover.bg: flat solid\n"
        f"window.active.button.hover.bg.color: {p.accent}\n"
        f"window.active.button.hover.image.color: {p.accent_fg}\n"
        "window.active.button.disabled.bg: parentrelative\n"
        f"window.active.button.disabled.image.color: {p.hover}\n"
        f"window.inactive.border.color: {p.border}\n"
        "window.inactive.title.bg: flat solid\n"
        f"window.inactive.title.bg.color: {p.bg}\n"
        "window.inactive.label.bg: flat solid\n"
        f"window.inactive.label.bg.color: {p.bg}\n"
        f"window.inactive.label.text.color: {p.muted}\n"
        "window.inactive.handle.bg: flat solid\n"
        f"window.inactive.handle.bg.color: {p.bg}\n"
        "window.inactive.grip.bg: flat solid\n"
        f"window.inactive.grip.bg.color: {p.panel}\n"
        "window.inactive.button.unpressed.bg: parentrelative\n"
        f"window.inactive.button.unpressed.image.color: {p.muted}\n"
        "window.inactive.button.pressed.bg: flat solid\n"
        f"window.inactive.button.pressed.bg.color: {p.border}\n"
        f"window.inactive.button.pressed.image.color: {p.fg}\n"
        "window.inactive.button.hover.bg: flat solid\n"
        f"window.inactive.button.hover.bg.color: {p.border}\n"
        f"window.inactive.button.hover.image.color: {p.fg}\n"
        "window.inactive.button.disabled.bg: parentrelative\n"
        f"window.inactive.button.disabled.image.color: {p.hover}\n"
        "osd.border.width: 2\n"
        f"osd.border.color: {p.accent}\n"
        "osd.bg: flat solid\n"
        f"osd.bg.color: {p.panel}\n"
        "osd.label.bg: parentrelative\n"
        f"osd.label.text.color: {p.fg}\n"
        "osd.hilight.bg: flat solid\n"
        f"osd.hilight.bg.color: {p.accent}\n"
        "osd.unhilight.bg: flat solid\n"
        f"osd.unhilight.bg.color: {p.bg}\n"
        "osd.button.unpressed.bg: flat solid\n"
        f"osd.button.unpressed.bg.color: {p.bg}\n"
        f"osd.button.unpressed.text.color: {p.fg}\n"
        f"osd.button.unpressed.border.color: {p.border}\n"
        "osd.button.pressed.bg: flat solid\n"
        f"osd.button.pressed.bg.color: {p.accent}\n"
        f"osd.button.pressed.text.color: {p.accent_fg}\n"
        f"osd.button.pressed.border.color: {p.accent}\n"
        "osd.button.focused.bg: flat solid\n"
        f"osd.button.focused.bg.color: {p.accent}\n"
        f"osd.button.focused.text.color: {p.accent_fg}\n"
        f"osd.button.focused.border.color: {p.accent}\n"
        "menu.border.width: 2\n"
        f"menu.border.color: {p.border}\n"
        "menu.title.bg: flat solid\n"
        f"menu.title.bg.color: {p.bg}\n"
        f"menu.title.text.color: {p.accent}\n"
        "menu.items.bg: flat solid\n"
        f"menu.items.bg.color: {p.menu_bg}\n"
        f"menu.items.text.color: {p.fg}\n"
        f"menu.items.disabled.text.color: {p.hover}\n"
        "menu.items.active.bg: flat solid\n"
        f"menu.items.active.bg.color: {p.accent}\n"
        f"menu.items.active.text.color: {p.accent_fg}\n"
        f"menu.separator.color: {p.border}\n"
    )
