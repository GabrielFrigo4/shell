# ----------------------------------------------------------------
# Module: Ephemeral Kiosk Session & Window Manager Config Renderer
# ----------------------------------------------------------------
"""Generate escaped, atomic Wayland/X11 kiosk configs, scripts, and themes."""

from __future__ import annotations

__lazy_modules__ = ["importlib", "secrets", "shlex", "tempfile", "xml.sax.saxutils"]

import importlib.util
import os
import secrets
import shlex
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from xml.sax.saxutils import escape as xml_escape
from xml.sax.saxutils import quoteattr as xml_quoteattr

from .palette import DesktopPalette, get_palette, normalize_scheme, render_openbox_themerc
from .theme import _atomic_write_text

WAYLAND_WMS: frozenset[str] = frozenset(
    {
        "sway",
        "labwc",
        "river",
        "hyprland",
        "Hyprland",
        "niri",
        "wayfire",
        "dwl",
        "hikari",
        "weston",
        "cage",
    }
)

X11_WMS: frozenset[str] = frozenset(
    {
        "",
        "openbox",
        "cwm",
        "dwm",
        "fvwm3",
        "fvwm",
        "fluxbox",
        "icewm",
        "jwm",
        "pekwm",
        "twm",
        "matchbox",
        "matchbox-window-manager",
    }
)

_EXEC_MODE = 0o700
_SECRET_MODE = 0o600
_CONFIG_MODE = 0o644
_XTERM_BLINK_FLAGS = (
    "-bc -bcf 600 -bcn 600 "
    "-xrm 'XTerm*cursorBlink: always' "
    "-xrm 'XTerm*cursorBlinkXOR: false' "
    "-xrm 'XTerm*vt100.cursorBlink: always' "
    "-xrm '*cursorBlink: always' "
    "-maximized"
)


@dataclass(frozen=True, slots=True)
class WaylandKioskSpec:
    """Input parameters for rendering an ephemeral Wayland kiosk workspace."""

    work_dir: Path
    target_wm: str
    app: str
    app_args: tuple[str, ...]
    is_terminal: bool
    has_xwayland: bool
    scheme: str
    ui_font: str
    cursor_theme: str
    cursor_size: str
    shell_bin: str
    dsk_dir: str
    python_bin: str
    home: str
    xdg_config_home: str
    xdg_data_home: str
    profile_repo_dir: str


@dataclass(frozen=True, slots=True)
class X11KioskSpec:
    """Input parameters for rendering an ephemeral X11 kiosk workspace."""

    work_dir: Path
    target_wm: str
    is_terminal: bool
    scheme: str
    prefer_dark: str
    ui_font: str
    gtk_theme: str
    icon_theme: str
    cursor_theme: str
    cursor_size: str
    xcursor_path: str
    xdg_current_desktop: str
    desktop_session: str
    adw_color_scheme: str
    shell_bin: str
    log_dir: str
    persistent_log: str
    picom_cfg: str
    dsk_dir: str
    python_bin: str
    home: str
    xdg_data_home: str
    root_pixmap_block: str
    compositor_block: str
    enable_tabbar: bool


def _single_line(value: str, *, field: str) -> str:
    """Strip unsafe NUL, CR, and LF control characters from a config value.

    Args:
        value: Candidate string.
        field: Field name used in error reporting.

    Returns:
        Validated single-line string.

    Raises:
        ValueError: When VALUE contains NUL, CR, or LF.
    """
    if "\x00" in value or "\n" in value or "\r" in value:
        raise ValueError(f"Campo '{field}' não pode conter quebras de linha ou NUL.")
    return value


def _quote_conf_string(value: str, *, field: str) -> str:
    """Format VALUE as a double-quoted string for Sway/Niri/KDL/CWM configs.

    Args:
        value: Single-line configuration value.
        field: Field name used in error reporting.

    Returns:
        Double-quoted string with backslashes and quotes escaped.
    """
    clean = _single_line(value, field=field).replace("\\", "\\\\").replace('"', '\\"')
    return f'"{clean}"'


def _xml_text(value: str, *, field: str) -> str:
    """Escape VALUE for placement inside an XML element body.

    Args:
        value: Single-line text content.
        field: Field name used in error reporting.

    Returns:
        XML-escaped single-line text.
    """
    return xml_escape(_single_line(value, field=field))


def _ensure_private_dir(path: Path) -> Path:
    """Ensure PATH exists as a directory with `0700` permissions when supported.

    Args:
        path: Directory path to create or harden.

    Returns:
        PATH unchanged.
    """
    path.mkdir(parents=True, exist_ok=True)
    try:
        os.chmod(path, 0o700)
    except OSError:
        pass
    return path


def create_private_work_dir(run_dir: str) -> Path:
    """Create a fresh private `0700` kiosk work directory inside RUN_DIR.

    Args:
        run_dir: Parent runtime directory (typically `XDG_RUNTIME_DIR` or `/tmp`).

    Returns:
        Path to the newly created directory.
    """
    base = Path(run_dir) if run_dir else Path(tempfile.gettempdir())
    if not base.is_dir() or not os.access(base, os.W_OK | os.X_OK):
        base = Path(tempfile.gettempdir())
    created = Path(tempfile.mkdtemp(prefix="kiosk-", dir=str(base)))
    try:
        os.chmod(created, 0o700)
    except OSError:
        pass
    return created


def has_gtk3(mode: str = "auto") -> bool:
    """Determine whether GTK 3 (`gi.repository.Gtk` 3.0) is usable here.

    Args:
        mode: `"yes"`, `"no"`, or `"auto"` (probe current interpreter).

    Returns:
        `True` when GTK 3 should be enabled for `xgui-tabbar`.
    """
    lowered = mode.strip().lower()
    if lowered == "yes":
        return True
    if lowered == "no":
        return False
    if importlib.util.find_spec("gi") is None:
        return False
    try:
        import gi

        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk

        return Gtk is not None
    except (ImportError, ValueError, RuntimeError):
        return False


def generate_xauth_cookie() -> str:
    """Return a cryptographically random 128-bit hexadecimal MIT-MAGIC-COOKIE.

    Returns:
        Lowercase 32-character hexadecimal string.
    """
    return secrets.token_hex(16)


def sync_foot_config(home: str, xdg_config_home: str, xdg_data_home: str, profile_repo_dir: str) -> Path | None:
    """Synchronize `foot.ini` from Profile into XDG config without appending keys.

    `wayland-runner.sh` passes `-o dpi-aware=no` on the CLI, so appending keys
    at the tail of `foot.ini` (outside `[main]`) is avoided.

    Args:
        home: User home directory.
        xdg_config_home: Optional `XDG_CONFIG_HOME` override.
        xdg_data_home: Optional `XDG_DATA_HOME` override.
        profile_repo_dir: Optional `PROFILE_REPO_DIR` override.

    Returns:
        Destination `foot.ini` path when written, or `None` when unchanged/absent.
    """
    if not home and not xdg_config_home:
        return None
    config_root = Path(xdg_config_home) if xdg_config_home else Path(home) / ".config"
    target = config_root / "foot" / "foot.ini"

    candidates: list[Path] = []
    if xdg_data_home:
        candidates.append(Path(xdg_data_home) / "profile" / "terminals" / "foot" / "foot.ini")
    if home:
        default_src = Path(home) / ".local" / "share" / "profile" / "terminals" / "foot" / "foot.ini"
        if default_src not in candidates:
            candidates.append(default_src)
    if profile_repo_dir:
        repo_src = Path(profile_repo_dir) / "terminals" / "foot" / "foot.ini"
        if repo_src not in candidates:
            candidates.append(repo_src)

    source = next((cand for cand in candidates if cand.is_file()), None)
    if source is None:
        return None

    content = source.read_text(encoding="utf-8", errors="surrogateescape")
    if target.is_file():
        try:
            if target.read_text(encoding="utf-8", errors="surrogateescape") == content:
                return None
        except OSError:
            pass
    target.parent.mkdir(parents=True, exist_ok=True)
    _atomic_write_text(target, content, mode=_CONFIG_MODE)
    return target


def _render_wayland_runner(shell_bin: str, is_terminal: bool) -> str:
    """Render the POSIX Wayland runner wrapper that exits the compositor afterward.

    Args:
        shell_bin: Interactive shell path used for non-binary terminal commands.
        is_terminal: Whether the target application should run inside `foot`.

    Returns:
        Executable POSIX `sh` script text.
    """
    q_shell = shlex.quote(_single_line(shell_bin or "sh", field="shell_bin"))
    term_flag = "1" if is_terminal else "0"
    return (
        "#!/usr/bin/env sh\n"
        '_app_target="${1:-}"\n'
        '[ "$#" -ge 1 ] && shift\n'
        "_ret=0\n"
        'if [ -z "${_app_target}" ] || [ "${_app_target}" = "foot" ]; then\n'
        '\tif [ "$#" -eq 0 ]; then\n'
        "\t\tfoot -o dpi-aware=no || _ret=$?\n"
        "\telse\n"
        '\t\tfoot -o dpi-aware=no "$@" || _ret=$?\n'
        "\tfi\n"
        f'elif [ "{term_flag}" -eq 1 ]; then\n'
        '\tif command -v "${_app_target}" > "/dev/null" 2>&1; then\n'
        '\t\tfoot -o dpi-aware=no "${_app_target}" "$@" || _ret=$?\n'
        "\telse\n"
        '\t\tcase "${_app_target}" in\n'
        "\t\t\t*[!A-Za-z0-9_./+-]*)\n"
        f'\t\t\t\tfoot -o dpi-aware=no {q_shell} -i -c \'_cmd="$1"; shift; "${{_cmd}}" "$@"\' sh "${{_app_target}}" "$@" || _ret=$?\n'
        "\t\t\t\t;;\n"
        "\t\t\t*)\n"
        f'\t\t\t\tfoot -o dpi-aware=no {q_shell} -i -c "${{_app_target}} \\"\\$@\\"" sh "$@" || _ret=$?\n'
        "\t\t\t\t;;\n"
        "\t\tesac\n"
        "\tfi\n"
        'elif [ "${_app_target}" = "code" ] || [ "${_app_target}" = "code-oss" ] || [ "${_app_target}" = "vscode" ] || [ "${_app_target}" = "codium" ]; then\n'
        '\t"${_app_target}" --ozone-platform-hint=auto "$@" || _ret=$?\n'
        'elif [ "${_app_target}" = "emacs" ]; then\n'
        '\t_emacs_wayland_bin="$(command -v emacs-pgtk 2> "/dev/null" || command -v emacs 2> "/dev/null" || true)"\n'
        '\tif [ -n "${_emacs_wayland_bin}" ]; then\n'
        '\t\t"${_emacs_wayland_bin}" -mm "$@" || _ret=$?\n'
        "\telse\n"
        "\t\t_ret=127\n"
        "\tfi\n"
        "else\n"
        '\t"${_app_target}" "$@" || _ret=$?\n'
        "fi\n"
        'if command -v swaymsg > "/dev/null" 2>&1 && [ -n "${SWAYSOCK:-}" ]; then\n'
        '\tswaymsg exit > "/dev/null" 2>&1 || true\n'
        "fi\n"
        'if command -v riverctl > "/dev/null" 2>&1 && [ -n "${RIVER_SOCKET:-}" ]; then\n'
        '\triverctl exit > "/dev/null" 2>&1 || true\n'
        "fi\n"
        'if command -v labwc > "/dev/null" 2>&1 && [ -n "${LABWC_PID:-}" ]; then\n'
        '\tlabwc --exit > "/dev/null" 2>&1 || true\n'
        "fi\n"
        'if command -v hyprctl > "/dev/null" 2>&1 && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then\n'
        '\thyprctl dispatch exit > "/dev/null" 2>&1 || true\n'
        "fi\n"
        'if command -v niri > "/dev/null" 2>&1 && [ -n "${NIRI_SOCKET:-}" ]; then\n'
        '\tniri msg action quit --skip-confirmation > "/dev/null" 2>&1 || true\n'
        "fi\n"
        'exit "${_ret}"\n'
    )


def _render_wayland_entry(runner_path: Path, app: str, app_args: tuple[str, ...]) -> str:
    """Render the zero-argument entrypoint invoking RUNNER_PATH with quoted args.

    Args:
        runner_path: Path to `wayland-runner.sh`.
        app: Resolved application name or path.
        app_args: Extra positional arguments forwarded to APP.

    Returns:
        Executable POSIX `sh` script text.
    """
    argv = [str(runner_path), app, *app_args]
    quoted = " ".join(shlex.quote(arg) for arg in argv)
    return f"#!/usr/bin/env sh\nexec {quoted}\n"


def _render_sway_tabwatch(dsk_dir: str, python_bin: str) -> str:
    """Render the Sway auto-tabbing launcher script with POSIX fallback.

    Args:
        dsk_dir: Directory containing the `_desktop` package.
        python_bin: Preferred `python3` executable path.

    Returns:
        Executable POSIX `sh` script text.
    """
    q_dir = shlex.quote(_single_line(dsk_dir, field="dsk_dir")) if dsk_dir else "''"
    q_py = shlex.quote(_single_line(python_bin, field="python_bin")) if python_bin else "''"
    env_prefix = (
        f"env PYTHONPATH={q_dir} PYTHONDONTWRITEBYTECODE=1 "
        "PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all"
    )
    return (
        "#!/usr/bin/env sh\n"
        f'if [ -n {q_dir} ] && [ -x {q_py} ]; then\n'
        f"\texec {env_prefix} {q_py} -B -m _desktop.sway_tabwatch\n"
        f'elif [ -n {q_dir} ] && command -v python3 > "/dev/null" 2>&1; then\n'
        f"\texec {env_prefix} python3 -B -m _desktop.sway_tabwatch\n"
        "fi\n"
        '_prev_mode=""\n'
        'swaymsg -t subscribe -m \'["window","workspace"]\' 2> "/dev/null" | while IFS= read -r _; do\n'
        '\t_tree="$(swaymsg -t get_tree 2> "/dev/null" || true)"\n'
        '\t[ -n "${_tree}" ] || continue\n'
        '\t_count="$(printf \'%s\' "${_tree}" | grep -c \'"pid":\' || true)"\n'
        '\tif [ "${_count:-0}" -gt 1 ]; then\n'
        '\t\t_mode="tabbed"\n'
        "\telse\n"
        '\t\t_mode="single"\n'
        "\tfi\n"
        '\tif [ "${_mode}" != "${_prev_mode}" ]; then\n'
        '\t\tif [ "${_mode}" = "tabbed" ]; then\n'
        '\t\t\tswaymsg "[workspace=__focused__] layout tabbed, border normal 2" > "/dev/null" 2>&1 || true\n'
        "\t\telse\n"
        '\t\t\tswaymsg "[workspace=__focused__] layout splith, border pixel 2" > "/dev/null" 2>&1 || true\n'
        "\t\tfi\n"
        '\t\t_prev_mode="${_mode}"\n'
        "\tfi\n"
        "done\n"
    )


def _render_labwc_menu() -> str:
    """Render a valid Openbox/labwc XML root menu with escaped commands.

    Returns:
        Well-formed UTF-8 XML document string.
    """
    browser_cmd = (
        "sh -c '"
        'command -v firefox > "/dev/null" 2>&1 && exec firefox || '
        'command -v chrome > "/dev/null" 2>&1 && exec chrome || '
        'command -v chromium > "/dev/null" 2>&1 && exec chromium'
        "'"
    )
    emacs_cmd = "sh -c 'command -v emacs-pgtk > \"/dev/null\" 2>&1 && exec emacs-pgtk || exec emacs'"
    files_cmd = (
        "sh -c '"
        'command -v pcmanfm > "/dev/null" 2>&1 && exec pcmanfm || '
        'command -v thunar > "/dev/null" 2>&1 && exec thunar || '
        "exec dolphin"
        "'"
    )
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<openbox_menu xmlns="http://openbox.org/3.4/menu">\n'
        '  <menu id="root-menu" label="Universal Labwc">\n'
        '    <item label="Terminal (foot)">\n'
        '      <action name="Execute" command="foot -o dpi-aware=no"/>\n'
        "    </item>\n"
        '    <item label="Web Browser">\n'
        f'      <action name="Execute" command={xml_quoteattr(browser_cmd)}/>\n'
        "    </item>\n"
        '    <item label="Emacs">\n'
        f'      <action name="Execute" command={xml_quoteattr(emacs_cmd)}/>\n'
        "    </item>\n"
        '    <item label="File Manager">\n'
        f'      <action name="Execute" command={xml_quoteattr(files_cmd)}/>\n'
        "    </item>\n"
        "    <separator/>\n"
        '    <item label="Reconfigure">\n'
        '      <action name="Reconfigure"/>\n'
        "    </item>\n"
        '    <item label="Exit">\n'
        '      <action name="Exit"/>\n'
        "    </item>\n"
        "  </menu>\n"
        "</openbox_menu>\n"
    )


def _write_wayland_wm_files(
    spec: WaylandKioskSpec,
    palette: DesktopPalette,
    entry_path: Path,
) -> None:
    """Write compositor-specific configuration files for SPEC.target_wm.

    Args:
        spec: Validated Wayland kiosk specification.
        palette: Active color palette.
        entry_path: Path to the executable `wayland-entry.sh` launcher.

    Raises:
        ValueError: When `spec.target_wm` is unsupported or fields are invalid.
    """
    wm = spec.target_wm
    if wm not in WAYLAND_WMS:
        raise ValueError(f"Compositor Wayland não suportado: {wm!r}")

    ui_font = _single_line(spec.ui_font, field="ui_font")
    cur_theme = _single_line(spec.cursor_theme, field="cursor_theme")
    cur_size = _single_line(spec.cursor_size, field="cursor_size")
    entry_str = _single_line(str(entry_path), field="entry_path")
    xwayland_sway = "enable" if spec.has_xwayland else "disable"
    xwayland_ini = "true" if spec.has_xwayland else "false"
    p = palette

    if wm == "sway":
        tabwatch_path = spec.work_dir / "wgui-tabwatch.sh"
        _atomic_write_text(tabwatch_path, _render_sway_tabwatch(spec.dsk_dir, spec.python_bin), mode=_EXEC_MODE)
        q_tabwatch = _quote_conf_string(str(tabwatch_path), field="tabwatch_path")
        q_entry = _quote_conf_string(entry_str, field="entry_path")
        sway_cfg = (
            f"output * bg {p.root} solid_color\n"
            f"font pango:{ui_font} Bold 10\n"
            "titlebar_padding 10 6\n"
            "titlebar_border_thickness 0\n"
            "gaps inner 0\n"
            "gaps outer 0\n"
            "workspace_layout default\n"
            "default_border pixel 2\n"
            "default_floating_border pixel 2\n"
            "hide_edge_borders smart\n"
            "popup_during_fullscreen smart\n"
            f"client.focused {p.accent} {p.accent} {p.accent_fg} {p.accent} {p.accent}\n"
            f"client.focused_inactive {p.border} {p.panel} {p.fg} {p.border} {p.border}\n"
            f"client.unfocused {p.border} {p.panel} {p.muted} {p.border} {p.border}\n"
            f"client.urgent {p.urgent} {p.urgent} {p.accent_fg} {p.urgent} {p.urgent}\n"
            f"seat * xcursor_theme {cur_theme} {cur_size}\n"
            "seat * fallback true\n"
            "seat * hide_cursor when-typing disable\n"
            "seat * pointer_constraint enable\n"
            "input type:pointer {\n"
            "    accel_profile adaptive\n"
            "    pointer_accel 0.35\n"
            "    natural_scroll disabled\n"
            "}\n"
            "input type:touchpad {\n"
            "    accel_profile adaptive\n"
            "    pointer_accel 0.4\n"
            "    tap enabled\n"
            "    natural_scroll enabled\n"
            "    dwt enabled\n"
            "}\n"
            "focus_follows_mouse yes\n"
            f"xwayland {xwayland_sway}\n"
            'for_window [window_type="dialog"] floating enable\n'
            'for_window [window_type="utility"] floating enable\n'
            'for_window [window_type="toolbar"] floating enable\n'
            'for_window [window_type="splash"] floating enable\n'
            'for_window [window_type="menu"] floating enable\n'
            'for_window [window_role="pop-up"] floating enable\n'
            'for_window [window_role="bubble"] floating enable\n'
            'for_window [window_role="dialog"] floating enable\n'
            'for_window [app_id=".*"] focus\n'
            "bindsym Mod1+Tab focus next\n"
            "bindsym Mod4+Tab focus next\n"
            "bindsym Mod4+Shift+q exec swaymsg exit\n"
            "bindsym Mod4+q exec swaymsg exit\n"
            "input type:keyboard {\n"
            "    xkb_layout br\n"
            "    xkb_model abnt2\n"
            "    xkb_options numpad:mac\n"
            "    repeat_delay 200\n"
            "    repeat_rate 50\n"
            "    xkb_numlock enabled\n"
            "}\n"
            f"exec {q_tabwatch}\n"
            f"exec {q_entry}\n"
        )
        _atomic_write_text(spec.work_dir / "sway-gui.conf", sway_cfg, mode=_CONFIG_MODE)
        return

    if wm == "labwc":
        labwc_dir = _ensure_private_dir(spec.work_dir / "labwc-gui")
        themerc = (
            f"window.active.title.bg.color: {p.panel}\n"
            f"window.active.label.text.color: {p.fg}\n"
            f"window.inactive.title.bg.color: {p.bg}\n"
            f"window.inactive.label.text.color: {p.muted}\n"
            "border.width: 2\n"
            f"border.color: {p.border}\n"
            f"window.active.border.color: {p.accent}\n"
            f"window.inactive.border.color: {p.border}\n"
            "menu.border.width: 1\n"
            f"menu.border.color: {p.border}\n"
            f"menu.items.bg.color: {p.bg}\n"
            f"menu.items.text.color: {p.fg}\n"
            f"menu.items.active.bg.color: {p.accent}\n"
            f"menu.items.active.text.color: {p.accent_fg}\n"
        )
        x_font = _xml_text(ui_font, field="ui_font")
        rc_xml = (
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            "<labwc_config>\n"
            "  <theme>\n"
            "    <name>kiosk</name>\n"
            "    <cornerRadius>0</cornerRadius>\n"
            "    <border.width>2</border.width>\n"
            f"    <border.color>{p.border}</border.color>\n"
            f'    <font place="ActiveWindow"><name>{x_font}</name><size>10</size><weight>Bold</weight></font>\n'
            f'    <font place="InactiveWindow"><name>{x_font}</name><size>10</size><weight>Normal</weight></font>\n'
            "  </theme>\n"
            "  <keyboard>\n"
            "    <repeatRate>50</repeatRate>\n"
            "    <repeatDelay>200</repeatDelay>\n"
            "    <numlock>on</numlock>\n"
            '    <keybind key="W-Return"><action name="Execute" command="foot -o dpi-aware=no"/></keybind>\n'
            '    <keybind key="A-Tab"><action name="NextWindow"/></keybind>\n'
            '    <keybind key="W-Tab"><action name="NextWindow"/></keybind>\n'
            '    <keybind key="W-m"><action name="ToggleMaximize"/></keybind>\n'
            '    <keybind key="W-q"><action name="Close"/></keybind>\n'
            '    <keybind key="W-S-q"><action name="Exit"/></keybind>\n'
            '    <keybind key="A-F4"><action name="Close"/></keybind>\n'
            "  </keyboard>\n"
            "  <mouse>\n"
            '    <context name="Titlebar">\n'
            '      <mousebind button="Left" action="Drag"><action name="Move"/></mousebind>\n'
            '      <mousebind button="Left" action="DoubleClick"><action name="ToggleMaximize"/></mousebind>\n'
            "    </context>\n"
            '    <context name="Root">\n'
            '      <mousebind button="Middle" action="Press">\n'
            '        <action name="ShowMenu"><menu>client-list-combined-menu</menu></action>\n'
            "      </mousebind>\n"
            '      <mousebind button="Right" action="Press">\n'
            '        <action name="ShowMenu"><menu>root-menu</menu></action>\n'
            "      </mousebind>\n"
            "    </context>\n"
            "  </mouse>\n"
            "  <libinput>\n"
            '    <device category="default">\n'
            "      <accelProfile>adaptive</accelProfile>\n"
            "      <accelSpeed>0.35</accelSpeed>\n"
            "      <tap>yes</tap>\n"
            "    </device>\n"
            '    <device category="touchpad">\n'
            "      <accelProfile>adaptive</accelProfile>\n"
            "      <accelSpeed>0.4</accelSpeed>\n"
            "      <tap>yes</tap>\n"
            "      <naturalScroll>yes</naturalScroll>\n"
            "    </device>\n"
            "  </libinput>\n"
            "  <desktops>\n"
            "    <number>1</number>\n"
            "    <names>\n"
            "      <name>1</name>\n"
            "    </names>\n"
            "  </desktops>\n"
            "  <windowRules>\n"
            '    <windowRule identifier="*">\n'
            '      <action name="Maximize"/>\n'
            "    </windowRule>\n"
            "  </windowRules>\n"
            "</labwc_config>\n"
        )
        _atomic_write_text(labwc_dir / "themerc", themerc, mode=_CONFIG_MODE)
        _atomic_write_text(labwc_dir / "menu.xml", _render_labwc_menu(), mode=_CONFIG_MODE)
        _atomic_write_text(labwc_dir / "rc.xml", rc_xml, mode=_CONFIG_MODE)
        return

    if wm == "river":
        river_init = (
            "#!/usr/bin/env sh\n"
            f"riverctl background-color 0x{p.bare('root')}\n"
            "riverctl border-width 2\n"
            f"riverctl border-color-focused 0x{p.bare('accent')}\n"
            f"riverctl border-color-unfocused 0x{p.bare('border')}\n"
            f"riverctl xcursor-theme {shlex.quote(cur_theme)} {shlex.quote(cur_size)}\n"
            "riverctl input pointer-* accel-profile adaptive\n"
            "riverctl input pointer-* pointer-accel 0.35\n"
            "riverctl input touchpad-* accel-profile adaptive\n"
            "riverctl input touchpad-* pointer-accel 0.4\n"
            "riverctl input touchpad-* tap enabled\n"
            "riverctl input touchpad-* natural-scroll enabled\n"
            "riverctl keyboard-layout -model abnt2 -options numpad:mac br\n"
            "riverctl set-repeat 50 200\n"
            "riverctl default-attach-mode top\n"
            "riverctl map normal Alt Tab focus-view next\n"
            "riverctl map normal Super Tab focus-view next\n"
            "riverctl map normal Super F toggle-fullscreen\n"
            'riverctl map normal Super Q spawn "riverctl exit"\n'
            f"{shlex.quote(entry_str)} &\n"
        )
        _atomic_write_text(spec.work_dir / "river-gui.sh", river_init, mode=_EXEC_MODE)
        return

    if wm in ("hyprland", "Hyprland"):
        q_entry = _quote_conf_string(entry_str, field="entry_path")
        hypr_cfg = (
            "monitor=,preferred,auto,1\n"
            f"env = XCURSOR_THEME,{cur_theme}\n"
            f"env = XCURSOR_SIZE,{cur_size}\n"
            f"env = HYPRCURSOR_THEME,{cur_theme}\n"
            f"env = HYPRCURSOR_SIZE,{cur_size}\n"
            f"exec-once = hyprctl setcursor {cur_theme} {cur_size}\n"
            "general {\n"
            "    border_size = 2\n"
            "    gaps_in = 0\n"
            "    gaps_out = 0\n"
            f"    col.active_border = rgb({p.bare('accent')})\n"
            f"    col.inactive_border = rgb({p.bare('border')})\n"
            "}\n"
            "decoration {\n"
            "    rounding = 0\n"
            "    drop_shadow = false\n"
            "}\n"
            "misc {\n"
            "    disable_hyprland_logo = true\n"
            f"    background_color = rgb({p.bare('root')})\n"
            "}\n"
            "input {\n"
            "    kb_layout = br\n"
            "    kb_model = abnt2\n"
            "    kb_options = numpad:mac\n"
            "    repeat_rate = 50\n"
            "    repeat_delay = 200\n"
            "    touchpad {\n"
            "        natural_scroll = true\n"
            "        tap-to-click = true\n"
            "    }\n"
            "}\n"
            "bind = ALT, Tab, cyclenext\n"
            "bind = SUPER, Tab, cyclenext\n"
            "bind = SUPER, Q, killactive\n"
            "bind = SUPER SHIFT, Q, exit\n"
            f"exec-once = {q_entry}\n"
        )
        _atomic_write_text(spec.work_dir / "hyprland-gui.conf", hypr_cfg, mode=_CONFIG_MODE)
        return

    if wm == "niri":
        q_entry = _quote_conf_string(entry_str, field="entry_path")
        niri_cfg = (
            "prefer-no-csd\n"
            "layout {\n"
            "    border {\n"
            "        width 2\n"
            f'        active-color "{p.accent}"\n'
            f'        inactive-color "{p.border}"\n'
            "    }\n"
            "}\n"
            "binds {\n"
            "    Mod+Tab { focus-window-or-workspace-down; }\n"
            "    Alt+Tab { focus-window-or-workspace-down; }\n"
            "    Mod+Q { close-window; }\n"
            "    Mod+Shift+Q { quit; }\n"
            "}\n"
            f"spawn-at-startup {q_entry}\n"
        )
        _atomic_write_text(spec.work_dir / "niri-gui.kdl", niri_cfg, mode=_CONFIG_MODE)
        return

    if wm == "wayfire":
        wf_cfg = (
            "[core]\n"
            "plugins = command vswitch place autostart\n"
            f"xwayland = {xwayland_ini}\n"
            "[autostart]\n"
            f"app = {entry_str}\n"
        )
        _atomic_write_text(spec.work_dir / "wayfire-gui.ini", wf_cfg, mode=_CONFIG_MODE)
        return

    if wm == "dwl":
        dwl_startup = f"#!/usr/bin/env sh\nexec {shlex.quote(entry_str)}\n"
        _atomic_write_text(spec.work_dir / "dwl-gui.sh", dwl_startup, mode=_EXEC_MODE)
        return

    if wm == "hikari":
        q_entry = _quote_conf_string(entry_str, field="entry_path")
        hikari_cfg = (
            "ui {\n"
            "  border = 2\n"
            "  gap = 0\n"
            f"  active = 0x{p.bare('accent')}\n"
            f"  inactive = 0x{p.bare('border')}\n"
            "}\n"
            "actions {\n"
            f"  quit-app = {q_entry}\n"
            "}\n"
            "bindings {\n"
            "  keyboard {\n"
            '    "L+q" = view-quit\n'
            '    "LS+q" = quit\n'
            "  }\n"
            "}\n"
        )
        _atomic_write_text(spec.work_dir / "hikari-gui.conf", hikari_cfg, mode=_CONFIG_MODE)
        return

    if wm == "weston":
        weston_cfg = (
            "[core]\n"
            f"xwayland={xwayland_ini}\n"
            "[shell]\n"
            f"background-color=0xff{p.bare('root')}\n"
            "panel-position=none\n"
            "[keyboard]\n"
            "keymap_layout=br\n"
            "keymap_model=abnt2\n"
            "repeat-delay=200\n"
            "repeat-rate=50\n"
            "[autostart]\n"
            f"path={entry_str}\n"
        )
        _atomic_write_text(spec.work_dir / "weston-gui.ini", weston_cfg, mode=_CONFIG_MODE)


def stage_wayland_kiosk(spec: WaylandKioskSpec) -> Path:
    """Write all runtime files for an ephemeral Wayland kiosk session.

    Args:
        spec: Wayland kiosk specification.

    Returns:
        Path to `spec.work_dir`.
    """
    _ensure_private_dir(spec.work_dir)
    palette = get_palette(spec.scheme)
    runner_path = spec.work_dir / "wayland-runner.sh"
    entry_path = spec.work_dir / "wayland-entry.sh"
    _atomic_write_text(runner_path, _render_wayland_runner(spec.shell_bin, spec.is_terminal), mode=_EXEC_MODE)
    _atomic_write_text(entry_path, _render_wayland_entry(runner_path, spec.app, spec.app_args), mode=_EXEC_MODE)
    if spec.app == "foot" or spec.is_terminal:
        sync_foot_config(spec.home, spec.xdg_config_home, spec.xdg_data_home, spec.profile_repo_dir)
    _write_wayland_wm_files(spec, palette, entry_path)
    return spec.work_dir


def _write_x11_wm_config(
    work_dir: Path,
    target_wm: str,
    palette: DesktopPalette,
    ui_font: str,
) -> str:
    """Write X11 window manager config files and return its shell launch block.

    Args:
        work_dir: Private kiosk runtime directory.
        target_wm: Selected X11 WM binary name, or `""` for automatic fallback.
        palette: Active color palette.
        ui_font: Resolved UI font family name.

    Returns:
        POSIX shell snippet launching the selected WM in the background.

    Raises:
        ValueError: When TARGET_WM is unsupported.
    """
    if target_wm not in X11_WMS:
        raise ValueError(f"Gerenciador X11 não suportado: {target_wm!r}")

    p = palette
    if target_wm == "openbox":
        cfg_path = work_dir / "openbox-gui.xml"
        xf = _xml_text(ui_font, field="ui_font")
        xml_body = (
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            '<openbox_config xmlns="http://openbox.org/3.4/rc">\n'
            "  <theme>\n"
            "    <name>xgui-kiosk</name>\n"
            "    <titleLayout>NLIMC</titleLayout>\n"
            "    <keepBorder>no</keepBorder>\n"
            "    <animateIconify>no</animateIconify>\n"
            f'    <font place="ActiveWindow"><name>{xf}</name><size>10</size><weight>Bold</weight><slant>Normal</slant></font>\n'
            f'    <font place="InactiveWindow"><name>{xf}</name><size>10</size><weight>Normal</weight><slant>Normal</slant></font>\n'
            f'    <font place="MenuHeader"><name>{xf}</name><size>10</size><weight>Bold</weight><slant>Normal</slant></font>\n'
            f'    <font place="MenuItem"><name>{xf}</name><size>10</size><weight>Normal</weight><slant>Normal</slant></font>\n'
            f'    <font place="ActiveOnScreenDisplay"><name>{xf}</name><size>10</size><weight>Bold</weight><slant>Normal</slant></font>\n'
            f'    <font place="InactiveOnScreenDisplay"><name>{xf}</name><size>10</size><weight>Normal</weight><slant>Normal</slant></font>\n'
            "  </theme>\n"
            "  <focus>\n"
            "    <focusNew>yes</focusNew>\n"
            "    <followMouse>no</followMouse>\n"
            "    <focusLast>yes</focusLast>\n"
            "    <underMouse>no</underMouse>\n"
            "    <focusModel>Smart</focusModel>\n"
            "  </focus>\n"
            "  <mouse>\n"
            "    <dragThreshold>0</dragThreshold>\n"
            "    <doubleClickTime>500</doubleClickTime>\n"
            "    <screenEdgeWarpTime>0</screenEdgeWarpTime>\n"
            "    <screenEdgeWarpMouse>false</screenEdgeWarpMouse>\n"
            '    <context name="Root">\n'
            '      <mousebind button="Middle" action="Press"><action name="ShowMenu"><menu>client-list-combined-menu</menu></action></mousebind>\n'
            "    </context>\n"
            '    <context name="Titlebar">\n'
            '      <mousebind button="Left" action="Drag"><action name="Move"/></mousebind>\n'
            '      <mousebind button="Left" action="DoubleClick"><action name="ToggleMaximize"/></mousebind>\n'
            "    </context>\n"
            '    <context name="Iconify">\n'
            '      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
            '      <mousebind button="Left" action="Click"><action name="Iconify"/></mousebind>\n'
            "    </context>\n"
            '    <context name="Maximize">\n'
            '      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
            '      <mousebind button="Left" action="Click"><action name="ToggleMaximize"/></mousebind>\n'
            "    </context>\n"
            '    <context name="Close">\n'
            '      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
            '      <mousebind button="Left" action="Click"><action name="Close"/></mousebind>\n'
            "    </context>\n"
            '    <context name="Client">\n'
            '      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
            '      <mousebind button="Middle" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
            '      <mousebind button="Right" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
            "    </context>\n"
            "  </mouse>\n"
            "  <keyboard>\n"
            '    <keybind key="A-Tab"><action name="NextWindow"/></keybind>\n'
            '    <keybind key="W-Tab"><action name="NextWindow"/></keybind>\n'
            '    <keybind key="A-F4"><action name="Close"/></keybind>\n'
            '    <keybind key="W-q"><action name="Close"/></keybind>\n'
            "  </keyboard>\n"
            "  <applications>\n"
            '    <application type="normal">\n'
            "      <decor>no</decor>\n"
            "      <shade>no</shade>\n"
            "      <focus>yes</focus>\n"
            "      <maximized>yes</maximized>\n"
            "      <fullscreen>no</fullscreen>\n"
            "    </application>\n"
            '    <application type="dialog">\n'
            "      <decor>yes</decor>\n"
            "      <focus>yes</focus>\n"
            "      <maximized>no</maximized>\n"
            "    </application>\n"
            '    <application name="xgui-tabbar">\n'
            "      <decor>no</decor>\n"
            "      <position><x>0</x><y>0</y></position>\n"
            "      <desktop>all</desktop>\n"
            "      <layer>above</layer>\n"
            "      <skip_taskbar>yes</skip_taskbar>\n"
            "      <skip_pager>yes</skip_pager>\n"
            "      <focus>no</focus>\n"
            "    </application>\n"
            '    <application class="xgui-tabbar" name="xgui-tabbar">\n'
            "      <decor>no</decor>\n"
            "      <position><x>0</x><y>0</y></position>\n"
            "      <desktop>all</desktop>\n"
            "      <layer>above</layer>\n"
            "      <skip_taskbar>yes</skip_taskbar>\n"
            "      <skip_pager>yes</skip_pager>\n"
            "      <focus>no</focus>\n"
            "    </application>\n"
            "  </applications>\n"
            "  <desktops>\n"
            "    <number>1</number>\n"
            "    <firstdesk>1</firstdesk>\n"
            "    <names>\n"
            "      <name>1</name>\n"
            "    </names>\n"
            "    <popupTime>0</popupTime>\n"
            "  </desktops>\n"
            "</openbox_config>\n"
        )
        _atomic_write_text(cfg_path, xml_body, mode=_CONFIG_MODE)
        return f'openbox --config-file {shlex.quote(str(cfg_path))} >> "${{_wm_log}}" 2>&1 &'

    if target_wm == "cwm":
        cfg_path = work_dir / "cwm-gui.conf"
        q_font = _quote_conf_string(f"{ui_font}:pixelsize=12:bold", field="ui_font")
        cwm_cfg = (
            "borderwidth 2\n"
            f"fontname {q_font}\n"
            f'color activeborder "{p.accent}"\n'
            f'color inactiveborder "{p.border}"\n'
            f'color groupborder "{p.accent}"\n'
            f'color urgencyborder "{p.urgent}"\n'
            f'color menubg "{p.bg}"\n'
            f'color menufg "{p.fg}"\n'
            f'color font "{p.fg}"\n'
            f'color selfont "{p.accent_fg}"\n'
            "sticky yes\n"
            "gap 0 0 0 0\n"
            "ignore xgui-tabbar\n"
            'autogroup 1 "xterm,XTerm"\n'
            'autogroup 1 "emacs,Emacs"\n'
            "bind-key M-Tab window-cycle\n"
            "bind-key 4-Tab window-cycle\n"
            "bind-key 4-m window-maximize\n"
            "bind-key 4-q window-close\n"
            "bind-key M-F4 window-close\n"
            "bind-key 4S-q quit\n"
        )
        _atomic_write_text(cfg_path, cwm_cfg, mode=_CONFIG_MODE)
        return f'cwm -c {shlex.quote(str(cfg_path))} >> "${{_wm_log}}" 2>&1 &'

    if target_wm == "dwm":
        return 'dwm >> "${_wm_log}" 2>&1 &'

    if target_wm in ("fvwm3", "fvwm"):
        cfg_path = work_dir / "fvwm-gui.cfg"
        fvwm_cfg = (
            "EdgeThickness 0\n"
            f"Colorset 1 bg {p.bg}, fg {p.fg}\n"
            f"Colorset 2 bg {p.accent}, fg {p.accent_fg}\n"
            'Style "*" NoTitle, BorderWidth 0, HandleWidth 0, Colorset 1, HilightColorset 2, Maximizable\n'
            'Style "xgui-tabbar" NoTitle, BorderWidth 0, HandleWidth 0, StaysOnTop, Sticky, WindowListSkip, NeverFocus\n'
            "Key Tab A M Next (CurrentPage, AcceptsFocus) Focus\n"
            "Key Tab A 4 Next (CurrentPage, AcceptsFocus) Focus\n"
            "Key q A 4 Close\n"
            "Key F4 A M Close\n"
        )
        _atomic_write_text(cfg_path, fvwm_cfg, mode=_CONFIG_MODE)
        return f'{shlex.quote(target_wm)} -f {shlex.quote(str(cfg_path))} >> "${{_wm_log}}" 2>&1 &'

    if target_wm == "fluxbox":
        fb_dir = _ensure_private_dir(work_dir / "fluxbox-gui")
        keys_path = fb_dir / "keys"
        init_path = fb_dir / "init"
        _atomic_write_text(
            keys_path,
            "Mod1 Tab :NextWindow\nMod4 Tab :NextWindow\nMod4 q :Close\nMod1 F4 :Close\n",
            mode=_CONFIG_MODE,
        )
        _atomic_write_text(
            init_path,
            (
                "session.screen0.workspaces: 1\n"
                "session.screen0.toolbar.visible: false\n"
                "session.screen0.tabs.intitlebar: false\n"
                "session.screen0.defaultDeco: NONE\n"
                "session.screen0.maxDisableMove: false\n"
                f"session.keyFile: {keys_path}\n"
            ),
            mode=_CONFIG_MODE,
        )
        return f'fluxbox -rc {shlex.quote(str(init_path))} >> "${{_wm_log}}" 2>&1 &'

    if target_wm == "icewm":
        ice_dir = _ensure_private_dir(work_dir / "icewm-gui")
        _atomic_write_text(
            ice_dir / "preferences",
            (
                'WorkspaceNames=" 1 "\n'
                "ShowTaskBar=0\n"
                "TaskBarShowWindows=0\n"
                "BorderSizeX=0\n"
                "BorderSizeY=0\n"
                "TitleBarHeight=0\n"
                f'ColorActiveTitleBar="{p.panel}"\n'
                f'ColorNormalTitleBar="{p.bg}"\n'
                f'ColorActiveBorder="{p.accent}"\n'
                f'ColorNormalBorder="{p.border}"\n'
            ),
            mode=_CONFIG_MODE,
        )
        return f'ICEWM_PRIVCFG={shlex.quote(str(ice_dir))} icewm >> "${{_wm_log}}" 2>&1 &'

    if target_wm == "jwm":
        cfg_path = work_dir / "jwm-gui.rc"
        jwm_rc = (
            "<JWM>\n"
            '  <Desktops width="1" height="1"/>\n'
            "  <WindowStyle>\n"
            "    <Width>0</Width>\n"
            "    <Height>0</Height>\n"
            f"    <Active><Background>{p.panel}</Background><Outline>{p.accent}</Outline></Active>\n"
            f"    <Inactive><Background>{p.bg}</Background><Outline>{p.border}</Outline></Inactive>\n"
            "  </WindowStyle>\n"
            "  <Group><Option>maximized</Option><Option>noborder</Option><Option>notitle</Option></Group>\n"
            "  <Group><Name>xgui-tabbar</Name><Option>sticky</Option><Option>noborder</Option><Option>notitle</Option><Option>nolist</Option><Option>nopager</Option><Option>layer:above</Option></Group>\n"
            '  <Key mask="A" key="Tab">next</Key>\n'
            '  <Key mask="4" key="Tab">next</Key>\n'
            '  <Key mask="4" key="q">close</Key>\n'
            '  <Key mask="A" key="F4">close</Key>\n'
            "</JWM>\n"
        )
        _atomic_write_text(cfg_path, jwm_rc, mode=_CONFIG_MODE)
        return f'jwm -f {shlex.quote(str(cfg_path))} >> "${{_wm_log}}" 2>&1 &'

    if target_wm == "pekwm":
        cfg_path = work_dir / "pekwm-gui.cfg"
        pek_cfg = (
            "Files {\n"
            '    Keys = "~/.pekwm/keys"\n'
            '    Mouse = "~/.pekwm/mouse"\n'
            '    Menu = "~/.pekwm/menu"\n'
            '    Start = "~/.pekwm/start"\n'
            '    AutoProps = "~/.pekwm/autoproperties"\n'
            '    Theme = "~/.pekwm/themes/default"\n'
            "}\n"
            "Screen {\n"
            '    Workspaces = "1"\n'
            "}\n"
        )
        _atomic_write_text(cfg_path, pek_cfg, mode=_CONFIG_MODE)
        return f'pekwm --config {shlex.quote(str(cfg_path))} >> "${{_wm_log}}" 2>&1 &'

    if target_wm == "twm":
        return 'twm >> "${_wm_log}" 2>&1 &'

    if target_wm in ("matchbox", "matchbox-window-manager"):
        return f'{shlex.quote(target_wm)} -use_titlebar no >> "${{_wm_log}}" 2>&1 &'

    return (
        'if command -v openbox > "/dev/null" 2>&1; then\n'
        '\topenbox >> "${_wm_log}" 2>&1 &\n'
        'elif command -v matchbox-window-manager > "/dev/null" 2>&1; then\n'
        '\tmatchbox-window-manager -use_titlebar no >> "${_wm_log}" 2>&1 &\n'
        'elif command -v matchbox > "/dev/null" 2>&1; then\n'
        '\tmatchbox -use_titlebar no >> "${_wm_log}" 2>&1 &\n'
        'elif command -v cwm > "/dev/null" 2>&1; then\n'
        '\tcwm >> "${_wm_log}" 2>&1 &\n'
        'elif command -v fvwm3 > "/dev/null" 2>&1; then\n'
        '\tfvwm3 >> "${_wm_log}" 2>&1 &\n'
        'elif command -v fvwm > "/dev/null" 2>&1; then\n'
        '\tfvwm >> "${_wm_log}" 2>&1 &\n'
        "fi"
    )


def _render_xsettingsd_conf(spec: X11KioskSpec) -> str:
    """Render an escaped `xsettingsd` configuration file for SPEC.

    Args:
        spec: X11 kiosk specification.

    Returns:
        LF-terminated `xsettingsd` configuration text.
    """
    prefer_dark = "0" if str(spec.prefer_dark).strip() == "0" else "1"
    cur_size = _single_line(spec.cursor_size, field="cursor_size")
    return (
        f"Net/ThemeName {_quote_conf_string(spec.gtk_theme, field='gtk_theme')}\n"
        f"Net/IconThemeName {_quote_conf_string(spec.icon_theme, field='icon_theme')}\n"
        f"Gtk/ApplicationPreferDarkTheme {prefer_dark}\n"
        f"Gtk/CursorThemeName {_quote_conf_string(spec.cursor_theme, field='cursor_theme')}\n"
        f"Gtk/CursorThemeSize {cur_size}\n"
        f"Gtk/FontName {_quote_conf_string(spec.ui_font, field='ui_font')}\n"
    )


def _render_xinit_script(
    spec: X11KioskSpec,
    xsettings_cfg: Path,
    wm_launch_block: str,
) -> str:
    """Render the complete escaped `xinit-gui.sh` POSIX session script.

    Args:
        spec: X11 kiosk specification.
        xsettings_cfg: Path to the pre-rendered `xsettingsd` configuration.
        wm_launch_block: POSIX shell block starting the chosen X11 WM.

    Returns:
        Executable POSIX `sh` script text.
    """
    def q(val: str, fld: str) -> str:
        """Validate and POSIX-quote VAL for FLD."""
        return shlex.quote(_single_line(val, field=fld))

    q_cur_desktop = q(spec.xdg_current_desktop or "GNOME", "xdg_current_desktop")
    q_desk_sess = q(spec.desktop_session or "gnome", "desktop_session")
    q_gtk_theme = q(spec.gtk_theme or "adw-gtk3-dark", "gtk_theme")
    q_prefer_dark = q(spec.prefer_dark or "1", "prefer_dark")
    q_adw_scheme = q(spec.adw_color_scheme or "prefer-dark", "adw_color_scheme")
    q_xcursor_path = q(spec.xcursor_path, "xcursor_path")
    q_cur_theme = q(spec.cursor_theme or "Adwaita", "cursor_theme")
    q_cur_size = q(spec.cursor_size or "24", "cursor_size")
    q_plog = q(spec.persistent_log, "persistent_log")
    q_xset_cfg = shlex.quote(str(xsettings_cfg))
    q_xset_log = q(os.path.join(spec.log_dir, "xsettingsd-kiosk.log"), "xsettingsd_log")
    q_wm_log = q(os.path.join(spec.log_dir, "xorg-wm-kiosk.log"), "wm_log")
    q_shell = q(spec.shell_bin or "sh", "shell_bin")
    term_flag = "1" if spec.is_terminal else "0"

    tabbar_block = ""
    if spec.enable_tabbar and spec.dsk_dir:
        q_dsk = q(spec.dsk_dir, "dsk_dir")
        q_py = q(spec.python_bin or sys.executable or "python3", "python_bin")
        q_font = q(spec.ui_font, "ui_font")
        q_scheme = shlex.quote(normalize_scheme(spec.scheme))
        q_tlog = q(os.path.join(spec.log_dir, "xgui-tabbar.log"), "tabbar_log")
        tabbar_block = (
            f"if [ -x {q_py} ] || command -v {q_py} > \"/dev/null\" 2>&1; then\n"
            f"\tenv GDK_BACKEND=x11 PYTHONPATH={q_dsk} PYTHONDONTWRITEBYTECODE=1 "
            f"PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all "
            f"XGUI_FONT={q_font} XGUI_SCHEME={q_scheme} "
            f"{q_py} -B -m _desktop.xgui_tabbar >| {q_tlog} 2>&1 &\n"
            "fi\n\n"
        )

    root_block = spec.root_pixmap_block.rstrip("\n")
    comp_block = spec.compositor_block.rstrip("\n")
    if root_block:
        root_block += "\n"
    if comp_block:
        comp_block += "\n"

    return (
        "#!/usr/bin/env sh\n"
        "unset DBUS_SESSION_BUS_ADDRESS SYSTEMD_EXEC_PID MANAGERPID\n"
        "export MOZ_DBUS_REMOTE=0 MOZ_NO_REMOTE=1\n"
        "export vblank_mode=3\n"
        "export __GL_SYNC_TO_VBLANK=1\n"
        f"export XDG_CURRENT_DESKTOP={q_cur_desktop}\n"
        f"export DESKTOP_SESSION={q_desk_sess}\n"
        'export SAL_USE_VCLPLUGIN="gtk3"\n'
        f"export GTK_THEME={q_gtk_theme}\n"
        f"export GTK_APPLICATION_PREFER_DARK_THEME={q_prefer_dark}\n"
        f"export ADW_DEBUG_COLOR_SCHEME={q_adw_scheme}\n"
        "\n"
        'if [ -z "${ENVIRONMENT_SESSION_WRAPPED:-}" ]; then\n'
        "\texport ENVIRONMENT_SESSION_WRAPPED=1\n"
        "\t_ck=0\n"
        '\t[ "$(uname -s)" = "FreeBSD" ] && command -v ck-launch-session > "/dev/null" 2>&1 && _ck=1\n'
        '\tif command -v dbus-run-session > "/dev/null" 2>&1; then\n'
        '\t\tif [ "${_ck}" -eq 1 ]; then\n'
        '\t\t\texec dbus-run-session -- ck-launch-session "$0" "$@"\n'
        "\t\telse\n"
        '\t\t\texec dbus-run-session -- "$0" "$@"\n'
        "\t\tfi\n"
        '\telif command -v dbus-launch > "/dev/null" 2>&1; then\n'
        '\t\tif [ "${_ck}" -eq 1 ]; then\n'
        '\t\t\texec dbus-launch --exit-with-session ck-launch-session "$0" "$@"\n'
        "\t\telse\n"
        '\t\t\texec dbus-launch --exit-with-session "$0" "$@"\n'
        "\t\tfi\n"
        '\telif [ "${_ck}" -eq 1 ]; then\n'
        '\t\texec ck-launch-session "$0" "$@"\n'
        "\tfi\n"
        "fi\n"
        "unset ENVIRONMENT_SESSION_WRAPPED\n"
        "\n"
        'export XDG_SESSION_TYPE="x11"\n'
        "unset WAYLAND_DISPLAY\n"
        'export GDK_BACKEND="x11"\n'
        'export QT_QPA_PLATFORM="xcb"\n'
        'export SDL_VIDEODRIVER="x11"\n'
        'export CLUTTER_BACKEND="x11"\n'
        "export GTK_CSD=0\n"
        'export QT_QPA_PLATFORMTHEME="${QT_QPA_PLATFORMTHEME:-qt6ct}"\n'
        f"export XCURSOR_PATH={q_xcursor_path}\n"
        f"export XCURSOR_THEME={q_cur_theme}\n"
        f"export XCURSOR_SIZE={q_cur_size}\n"
        'export XCURSOR_THEME_CORE="true"\n'
        'export MOZ_GTK_TITLEBAR_DECORATION="system"\n'
        "export QT_WAYLAND_DISABLE_WINDOWDECORATION=1\n"
        "\n"
        'if [ -f "${HOME}/.Xresources" ] && command -v xrdb > "/dev/null" 2>&1; then\n'
        '\txrdb -merge "${HOME}/.Xresources" > "/dev/null" 2>&1 || true\n'
        "fi\n"
        'if command -v xrdb > "/dev/null" 2>&1; then\n'
        f'\tprintf "Xcursor.theme: %s\\nXcursor.size: %s\\nXcursor.theme_core: true\\n" {q_cur_theme} {q_cur_size} | xrdb -merge - > "/dev/null" 2>&1 || true\n'
        "fi\n"
        f"{root_block}"
        'if command -v setxkbmap > "/dev/null" 2>&1; then\n'
        '\tsetxkbmap -model abnt2 -layout br -option numpad:mac > "/dev/null" 2>&1 || true\n'
        "fi\n"
        'if command -v xset > "/dev/null" 2>&1; then\n'
        '\txset r rate 200 50 > "/dev/null" 2>&1 || true\n'
        '\txset led named "Num Lock" > "/dev/null" 2>&1 || true\n'
        "fi\n"
        'if command -v numlockx > "/dev/null" 2>&1; then\n'
        '\tnumlockx on > "/dev/null" 2>&1 || true\n'
        "fi\n"
        "\n"
        'if command -v gnome-keyring-daemon > "/dev/null" 2>&1; then\n'
        "\twhile IFS='=' read -r _gk_key _gk_val; do\n"
        '\t\tcase "${_gk_key}" in\n'
        '\t\t\tSSH_AUTH_SOCK)         export SSH_AUTH_SOCK="${_gk_val}" ;;\n'
        '\t\t\tGNOME_KEYRING_CONTROL) export GNOME_KEYRING_CONTROL="${_gk_val}" ;;\n'
        '\t\t\tGNOME_KEYRING_PID)     export GNOME_KEYRING_PID="${_gk_val}" ;;\n'
        '\t\t\tGPG_AGENT_INFO)        export GPG_AGENT_INFO="${_gk_val}" ;;\n'
        "\t\tesac\n"
        "\tdone << EOF_GKD\n"
        f"$(gnome-keyring-daemon --start --components=secrets,ssh,pkcs11 2>> {q_plog} || true)\n"
        "EOF_GKD\n"
        '\tif command -v dbus-update-activation-environment > "/dev/null" 2>&1; then\n'
        f"\t\tdbus-update-activation-environment --systemd SSH_AUTH_SOCK DISPLAY XDG_CURRENT_DESKTOP >> {q_plog} 2>&1 || \\\n"
        f"\t\tdbus-update-activation-environment SSH_AUTH_SOCK DISPLAY XDG_CURRENT_DESKTOP >> {q_plog} 2>&1 || true\n"
        "\tfi\n"
        "fi\n"
        "\n"
        'if command -v xrandr > "/dev/null" 2>&1; then\n'
        '\txrandr 2> "/dev/null" | grep " connected" | cut -d \' \' -f1 | while IFS= read -r _out; do\n'
        '\t\t[ -n "${_out}" ] && { xrandr --output "${_out}" --set "TearFree" "on" > "/dev/null" 2>&1 || true; }\n'
        "\tdone\n"
        "fi\n"
        "\n"
        'if command -v xsettingsd > "/dev/null" 2>&1; then\n'
        f"\txsettingsd -c {q_xset_cfg} >| {q_xset_log} 2>&1 &\n"
        "fi\n"
        f"{comp_block}"
        f"{tabbar_block}"
        f"_wm_log={q_wm_log}\n"
        ': >| "${_wm_log}" 2> "/dev/null" || true\n'
        f"{wm_launch_block}\n"
        "\n"
        '_target_bin="${1:-}"\n'
        '[ "$#" -ge 1 ] && shift\n'
        "\n"
        'if [ -z "${_target_bin}" ] || [ "${_target_bin}" = "xterm" ]; then\n'
        f'\texec xterm {_XTERM_BLINK_FLAGS} "$@"\n'
        f'elif [ "{term_flag}" -eq 1 ]; then\n'
        '\tif command -v "${_target_bin}" > "/dev/null" 2>&1; then\n'
        f'\t\texec xterm {_XTERM_BLINK_FLAGS} -e "${{_target_bin}}" "$@"\n'
        "\telse\n"
        '\t\tcase "${_target_bin}" in\n'
        "\t\t\t*[!A-Za-z0-9_./+-]*)\n"
        f'\t\t\t\texec xterm {_XTERM_BLINK_FLAGS} -e {q_shell} -i -c \'_cmd="$1"; shift; "${{_cmd}}" "$@"\' sh "${{_target_bin}}" "$@"\n'
        "\t\t\t\t;;\n"
        "\t\t\t*)\n"
        f'\t\t\t\texec xterm {_XTERM_BLINK_FLAGS} -e {q_shell} -i -c "${{_target_bin}} \\"\\$@\\"" sh "$@"\n'
        "\t\t\t\t;;\n"
        "\t\tesac\n"
        "\tfi\n"
        'elif [ "${_target_bin}" = "emacs" ]; then\n'
        '\t_emacs_kiosk_bin="$(command -v emacs-gtk+x11 2> "/dev/null" || command -v emacs-x11 2> "/dev/null" || command -v emacs-lucid 2> "/dev/null" || command -v emacs-gtk 2> "/dev/null" || command -v emacs-nw 2> "/dev/null" || command -v emacs 2> "/dev/null" || true)"\n'
        '\t[ -n "${_emacs_kiosk_bin}" ] || exit 127\n'
        '\texec "${_emacs_kiosk_bin}" -mm "$@"\n'
        "else\n"
        '\texec "${_target_bin}" "$@"\n'
        "fi\n"
    )


def stage_x11_kiosk(spec: X11KioskSpec) -> Path:
    """Write all runtime files, Openbox theme, and xauth cookie for X11 kiosk.

    Args:
        spec: X11 kiosk specification.

    Returns:
        Path to `spec.work_dir`.
    """
    _ensure_private_dir(spec.work_dir)
    palette = get_palette(spec.scheme)

    if spec.xdg_data_home or spec.home:
        data_root = Path(spec.xdg_data_home) if spec.xdg_data_home else Path(spec.home) / ".local" / "share"
        theme_file = data_root / "themes" / "xgui-kiosk" / "openbox-3" / "themerc"
        theme_text = render_openbox_themerc(palette, border_width=0)
        needs_write = True
        if theme_file.is_file():
            try:
                needs_write = theme_file.read_text(encoding="utf-8") != theme_text
            except OSError:
                needs_write = True
        if needs_write:
            try:
                theme_file.parent.mkdir(parents=True, exist_ok=True)
                _atomic_write_text(theme_file, theme_text, mode=_CONFIG_MODE)
            except OSError:
                pass

    xsettings_cfg = spec.work_dir / "xsettingsd-gui.conf"
    _atomic_write_text(xsettings_cfg, _render_xsettingsd_conf(spec), mode=_CONFIG_MODE)
    wm_launch_block = _write_x11_wm_config(spec.work_dir, spec.target_wm, palette, spec.ui_font)
    xinit_script = _render_xinit_script(spec, xsettings_cfg, wm_launch_block)
    _atomic_write_text(spec.work_dir / "xinit-gui.sh", xinit_script, mode=_EXEC_MODE)
    _atomic_write_text(spec.work_dir / "xauth-cookie", f"{generate_xauth_cookie()}\n", mode=_SECRET_MODE)
    return spec.work_dir
