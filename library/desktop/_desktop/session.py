# ----------------------------------------------------------------
# Module: Desktop Session Window Manager Config Renderer
# ----------------------------------------------------------------
"""Generate escaped, atomic Wayland/X11 session WM configs and scripts."""

from __future__ import annotations

__lazy_modules__ = [
    "_desktop.openbox_menu",
    "shlex",
    "tempfile",
    "xml.sax.saxutils",
]

import os
import shlex
import tempfile
from dataclasses import dataclass
from pathlib import Path
from xml.sax.saxutils import quoteattr as xml_quoteattr

from . import openbox_menu
from .kiosk import (
    WAYLAND_WMS,
    X11_WMS,
    _ensure_private_dir,
    _quote_conf_string,
    _single_line,
    _xml_text,
)
from .palette import DesktopPalette, get_palette, normalize_scheme, render_openbox_themerc
from .theme import _atomic_write_text

SESSION_WAYLAND_WMS: frozenset[str] = WAYLAND_WMS
SESSION_X11_WMS: frozenset[str] = frozenset(wm for wm in X11_WMS if wm)

_EXEC_MODE = 0o755
_CONFIG_MODE = 0o644
_OPENBOX_THEME_NAME = "xwm-kiosk"


@dataclass(frozen=True, slots=True)
class WaylandSessionSpec:
    """Input parameters for rendering a standalone Wayland WM workspace."""

    work_dir: Path
    target_wm: str
    scheme: str
    ui_font: str
    cursor_theme: str
    cursor_size: str
    wm_term: str
    log_dir: str
    dsk_dir: str
    python_bin: str
    has_xwayland: bool
    has_swaybg: bool
    enable_bar: bool


@dataclass(frozen=True, slots=True)
class X11SessionSpec:
    """Input parameters for rendering a standalone X11 WM workspace."""

    work_dir: Path
    target_wm: str
    scheme: str
    ui_font: str
    wm_term: str
    dsk_dir: str
    python_bin: str
    home: str
    enable_bar: bool


@dataclass(frozen=True, slots=True)
class _SharedPaths:
    """Resolved file paths shared across generated WM configs and scripts."""

    term: Path
    browser: Path
    files: Path
    emacs: Path
    menu: Path
    rofi: Path
    bar_script: Path
    bar_launcher: Path


def _validate_prefix(prefix: str) -> str:
    """Validate PREFIX as a safe single-component temporary directory prefix.

    Args:
        prefix: Candidate directory name prefix.

    Returns:
        Validated PREFIX unchanged.

    Raises:
        ValueError: When PREFIX is empty or contains unsafe path characters.
    """
    clean = _single_line(prefix, field="prefix")
    if not clean or ".." in clean or not all(ch.isalnum() or ch in "-_." for ch in clean):
        raise ValueError(f"Prefixo de diretório temporário inválido: {prefix!r}")
    return clean


def _quote_term_command(wm_term: str, *, fallback: str) -> str:
    """Parse WM_TERM into shell-escaped tokens suitable for `exec`.

    Args:
        wm_term: Raw terminal command string (for example `"foot -o dpi-aware=no"`).
        fallback: Default terminal binary used when WM_TERM is blank.

    Returns:
        POSIX shell command string joined with `shlex.join`.

    Raises:
        ValueError: When WM_TERM contains control characters or unbalanced quotes.
    """
    clean = _single_line(wm_term, field="wm_term").strip()
    if not clean:
        return shlex.quote(fallback)
    try:
        tokens = shlex.split(clean)
    except ValueError as exc:
        raise ValueError(f"Comando de terminal inválido: {wm_term!r}") from exc
    if not tokens:
        return shlex.quote(fallback)
    return shlex.join(tokens)


def create_private_work_dir(run_dir: str, prefix: str = "wwm-session-") -> Path:
    """Create a fresh private `0700` session work directory inside RUN_DIR.

    Args:
        run_dir: Parent runtime directory (typically `XDG_RUNTIME_DIR` or `/tmp`).
        prefix: Safe filename prefix such as `"wwm-session-"` or `"xwm-session-"`.

    Returns:
        Path to the newly created directory.

    Raises:
        ValueError: When PREFIX is invalid.
    """
    clean_prefix = _validate_prefix(prefix)
    base = Path(run_dir) if run_dir else Path(tempfile.gettempdir())
    if not base.is_dir() or not os.access(base, os.W_OK | os.X_OK):
        base = Path(tempfile.gettempdir())
    created = Path(tempfile.mkdtemp(prefix=clean_prefix, dir=str(base)))
    try:
        os.chmod(created, 0o700)
    except OSError:
        pass
    return created


def _render_wofi_css(palette: DesktopPalette) -> str:
    """Render the Wofi CSS stylesheet styled with PALETTE.

    Args:
        palette: Active color token set.

    Returns:
        LF-terminated CSS document.
    """
    p = palette
    return (
        "window {\n"
        f"    background-color: {p.bg};\n"
        f"    border: 2px solid {p.accent};\n"
        "    border-radius: 6px;\n"
        f"    color: {p.fg};\n"
        "}\n"
        "window #input {\n"
        f"    background-color: {p.panel};\n"
        f"    border: 1px solid {p.border};\n"
        f"    color: {p.fg};\n"
        "    margin: 6px;\n"
        "    padding: 6px;\n"
        "}\n"
        "window #inner-box {\n"
        "    margin: 4px;\n"
        f"    background-color: {p.bg};\n"
        "}\n"
        "window #entry {\n"
        "    padding: 6px;\n"
        f"    color: {p.fg};\n"
        "    border-radius: 4px;\n"
        "}\n"
        "window #entry:selected {\n"
        f"    background-color: {p.accent};\n"
        f"    color: {p.accent_fg};\n"
        "}\n"
    )


def _render_rofi_theme(palette: DesktopPalette) -> str:
    """Render the Rofi theme file styled with PALETTE.

    Args:
        palette: Active color token set.

    Returns:
        LF-terminated Rofi `.rasi` document.
    """
    p = palette
    return (
        '@theme "default"\n'
        "* {\n"
        f"    background: {p.bg};\n"
        f"    lightbg: {p.panel};\n"
        f"    foreground: {p.fg};\n"
        f"    lightfg: {p.accent};\n"
        f"    blue: {p.accent};\n"
        f"    red: {p.urgent};\n"
        f"    separatorcolor: {p.border};\n"
        f"    border-color: {p.accent};\n"
        f"    selected-normal-background: {p.accent};\n"
        f"    selected-normal-foreground: {p.accent_fg};\n"
        f"    selected-active-background: {p.accent};\n"
        f"    selected-active-foreground: {p.accent_fg};\n"
        f"    alternate-normal-background: {p.panel};\n"
        f"    alternate-normal-foreground: {p.fg};\n"
        "}\n"
        "window {\n"
        "    width: 420px;\n"
        "    location: northeast;\n"
        "    anchor: northeast;\n"
        "    x-offset: -6px;\n"
        "    y-offset: 34px;\n"
        f"    background-color: {p.bg};\n"
        "    border: 2px;\n"
        f"    border-color: {p.accent};\n"
        "    border-radius: 6px;\n"
        "    padding: 8px;\n"
        "}\n"
        "listview {\n"
        "    lines: 12;\n"
        "    columns: 1;\n"
        "    fixed-height: false;\n"
        "    scrollbar: true;\n"
        "    border: 1px solid 0px 0px;\n"
        f"    border-color: {p.border};\n"
        "    padding: 6px 0px 0px;\n"
        "    spacing: 4px;\n"
        "}\n"
        "inputbar {\n"
        f"    background-color: {p.panel};\n"
        f"    text-color: {p.fg};\n"
        "    padding: 6px 8px;\n"
        "    margin: 0px 0px 6px 0px;\n"
        "    border: 1px;\n"
        f"    border-color: {p.border};\n"
        "    border-radius: 4px;\n"
        "}\n"
        "element {\n"
        "    padding: 6px 8px;\n"
        "    border-radius: 4px;\n"
        "}\n"
    )


def _render_bar_script(dsk_dir: str) -> str:
    """Render the `wwm-bar.py` Python launcher shim delegating to `_desktop.wwm_bar`.

    Args:
        dsk_dir: Directory containing the `_desktop` package.

    Returns:
        Executable Python script text honoring `WWM_DSK_DIR` overrides.
    """
    clean_dir = _single_line(dsk_dir, field="dsk_dir")
    return (
        "#!/usr/bin/env python3\n"
        '"""Launch the modular desktop top bar runtime."""\n'
        "\n"
        "import os\n"
        "import sys\n"
        "\n"
        "sys.dont_write_bytecode = True\n"
        f'_DSK_DIR = os.environ.get("WWM_DSK_DIR") or {clean_dir!r}\n'
        "if _DSK_DIR and _DSK_DIR not in sys.path:\n"
        "    sys.path.insert(0, _DSK_DIR)\n"
        "\n"
        "from _desktop.wwm_bar import main\n"
        "\n"
        "raise SystemExit(main())\n"
    )


def _render_bar_launcher(
    backend: str,
    paths: _SharedPaths,
    ui_font: str,
    scheme: str,
    wm_name: str,
    python_bin: str,
    log_dir: str = "",
) -> str:
    """Render a POSIX wrapper script that launches `wwm-bar.py` with escaped env vars.

    Args:
        backend: GDK backend name (`"wayland"` or `"x11"`).
        paths: Staged workspace script paths.
        ui_font: Resolved UI font family name.
        scheme: Normalized color scheme (`"dark"` or `"light"`).
        wm_name: Active window manager identifier for `WWM_WM`.
        python_bin: Preferred `python3` executable path.
        log_dir: Optional directory for redirecting stdout/stderr to `wwm-bar.log`.

    Returns:
        Executable POSIX `sh` launcher script text.
    """
    env_items = (
        f"GDK_BACKEND={shlex.quote(backend)}",
        f"WWM_TERM={shlex.quote(str(paths.term))}",
        f"WWM_BROWSER={shlex.quote(str(paths.browser))}",
        f"WWM_FILES={shlex.quote(str(paths.files))}",
        f"WWM_EMACS={shlex.quote(str(paths.emacs))}",
        f"WWM_MENU={shlex.quote(str(paths.menu))}",
        f"WWM_FONT={shlex.quote(ui_font)}",
        f"WWM_SCHEME={shlex.quote(scheme)}",
        f"WWM_WM={shlex.quote(wm_name)}",
        "PYTHONDONTWRITEBYTECODE=1",
    )
    env_line = " ".join(env_items)
    q_py = shlex.quote(python_bin) if python_bin else "''"
    q_bar = shlex.quote(str(paths.bar_script))
    redir = ""
    if log_dir:
        q_log = shlex.quote(str(Path(log_dir) / "wwm-bar.log"))
        redir = f" >| {q_log} 2>&1"
    return (
        "#!/usr/bin/env sh\n"
        f"if [ -n {q_py} ] && [ -x {q_py} ]; then\n"
        f"\texec env {env_line} {q_py} -B {q_bar}{redir}\n"
        "fi\n"
        f"exec env {env_line} python3 -B {q_bar}{redir}\n"
    )


def _render_sway_autotile(dsk_dir: str, python_bin: str) -> str:
    """Render the Sway auto-tiling launcher delegating to `_desktop.sway_autotile`.

    Args:
        dsk_dir: Directory containing the `_desktop` package.
        python_bin: Preferred `python3` executable path.

    Returns:
        Executable POSIX `sh` launcher script text.
    """
    q_dir = shlex.quote(dsk_dir) if dsk_dir else "''"
    q_pkg = shlex.quote(f"{dsk_dir}/_desktop") if dsk_dir else "''"
    q_py = shlex.quote(python_bin) if python_bin else "''"
    env_prefix = (
        f"env PYTHONPATH={q_dir} PYTHONDONTWRITEBYTECODE=1 "
        "PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all"
    )
    return (
        "#!/usr/bin/env sh\n"
        f"if [ -n {q_dir} ] && [ -d {q_pkg} ]; then\n"
        f"\tif [ -n {q_py} ] && [ -x {q_py} ]; then\n"
        f"\t\texec {env_prefix} {q_py} -B -m _desktop.sway_autotile\n"
        '\telif command -v python3 > "/dev/null" 2>&1; then\n'
        f"\t\texec {env_prefix} python3 -B -m _desktop.sway_autotile\n"
        "\tfi\n"
        "fi\n"
    )


def _render_status_script(paths: _SharedPaths, palette: DesktopPalette) -> str:
    """Render the interactive `i3bar`-protocol fallback status script for Sway.

    Args:
        paths: Staged workspace script paths.
        palette: Active color token set.

    Returns:
        Executable POSIX `sh` status command script text.
    """
    p = palette
    q_term = shlex.quote(str(paths.term))
    q_browser = shlex.quote(str(paths.browser))
    q_files = shlex.quote(str(paths.files))
    q_emacs = shlex.quote(str(paths.emacs))
    q_menu = shlex.quote(str(paths.menu))
    return (
        "#!/usr/bin/env sh\n"
        f"_term={q_term}\n"
        f"_browser={q_browser}\n"
        f"_files={q_files}\n"
        f"_emacs={q_emacs}\n"
        f"_menu={q_menu}\n"
        "\n"
        "(\n"
        "\tprintf '{\"version\":1,\"click_events\":true}\\n[\\n'\n"
        "\twhile :; do\n"
        '\t\t_date_str="$(date "+%Y-%m-%d %H:%M:%S")"\n'
        f"\t\tprintf '[{{\"name\":\"browser\",\"full_text\":\" Web Browser \",\"background\":\"{p.panel}\",\"color\":\"{p.fg}\",\"border\":\"{p.accent}\"}},'\n"
        f"\t\tprintf '{{\"name\":\"term\",\"full_text\":\" Terminal \",\"background\":\"{p.panel}\",\"color\":\"{p.fg}\",\"border\":\"{p.accent}\"}},'\n"
        f"\t\tprintf '{{\"name\":\"files\",\"full_text\":\" Files \",\"background\":\"{p.panel}\",\"color\":\"{p.fg}\",\"border\":\"{p.accent}\"}},'\n"
        f"\t\tprintf '{{\"name\":\"emacs\",\"full_text\":\" Emacs \",\"background\":\"{p.panel}\",\"color\":\"{p.fg}\",\"border\":\"{p.accent}\"}},'\n"
        f"\t\tprintf '{{\"name\":\"menu\",\"full_text\":\" Menu \",\"background\":\"{p.panel}\",\"color\":\"{p.fg}\",\"border\":\"{p.accent}\"}},'\n"
        f"\t\tprintf '{{\"name\":\"close\",\"full_text\":\" Close \",\"background\":\"{p.panel}\",\"color\":\"{p.fg}\",\"border\":\"{p.urgent}\"}},'\n"
        f"\t\tprintf '{{\"name\":\"exit\",\"full_text\":\" Exit \",\"background\":\"{p.panel}\",\"color\":\"{p.fg}\",\"border\":\"{p.urgent}\"}},'\n"
        f"\t\tprintf '{{\"name\":\"time\",\"full_text\":\" %s \",\"background\":\"{p.bg}\",\"color\":\"{p.muted}\",\"border\":\"{p.border}\"}}],\\n' \"${{_date_str}}\"\n"
        "\t\tsleep 1\n"
        "\tdone\n"
        ") &\n"
        "_clock_pid=$!\n"
        'trap "kill ${_clock_pid} 2> \\"/dev/null\\" || true; exit" EXIT TERM INT\n'
        "\n"
        "while IFS= read -r _click_line; do\n"
        '\tcase "${_click_line}" in\n'
        '\t\t*"\\"name\\""*"\\"browser\\""*) "${_browser}" > "/dev/null" 2>&1 & ;;\n'
        '\t\t*"\\"name\\""*"\\"term\\""*)    "${_term}" > "/dev/null" 2>&1 & ;;\n'
        '\t\t*"\\"name\\""*"\\"files\\""*)   "${_files}" > "/dev/null" 2>&1 & ;;\n'
        '\t\t*"\\"name\\""*"\\"emacs\\""*)   "${_emacs}" > "/dev/null" 2>&1 & ;;\n'
        '\t\t*"\\"name\\""*"\\"menu\\""*)    "${_menu}" > "/dev/null" 2>&1 & ;;\n'
        '\t\t*"\\"name\\""*"\\"close\\""*)   swaymsg kill > "/dev/null" 2>&1 & ;;\n'
        '\t\t*"\\"name\\""*"\\"exit\\""*)    swaymsg exit > "/dev/null" 2>&1 & ;;\n'
        "\tesac\n"
        "done\n"
    )


def _write_shared_scripts(
    work_dir: Path,
    palette: DesktopPalette,
    term_cmd: str,
    *,
    emacs_wayland: bool,
) -> _SharedPaths:
    """Write common app launchers and Rofi theme into WORK_DIR.

    Args:
        work_dir: Private session work directory.
        palette: Active color token set.
        term_cmd: Shell-escaped terminal command for `exec`.
        emacs_wayland: Whether to set `GDK_BACKEND=wayland` and prefer `emacs-pgtk`.

    Returns:
        `_SharedPaths` pointing to the staged script and theme paths.
    """
    paths = _SharedPaths(
        term=work_dir / "term.sh",
        browser=work_dir / "browser.sh",
        files=work_dir / "files.sh",
        emacs=work_dir / "emacs.sh",
        menu=work_dir / "menu.sh",
        rofi=work_dir / "rofi.rasi",
        bar_script=work_dir / "wwm-bar.py",
        bar_launcher=work_dir / "bar-launch.sh",
    )
    term_body = f'#!/usr/bin/env sh\nexec {term_cmd} "$@"\n'
    browser_body = (
        "#!/usr/bin/env sh\n"
        "for _b in firefox chromium google-chrome-stable google-chrome brave-browser; do\n"
        '\tif command -v "${_b}" > "/dev/null" 2>&1; then\n'
        '\t\texec "${_b}" "$@"\n'
        "\tfi\n"
        "done\n"
    )
    files_body = (
        "#!/usr/bin/env sh\n"
        "for _fm in nautilus dolphin thunar pcmanfm caja nemo; do\n"
        '\tif command -v "${_fm}" > "/dev/null" 2>&1; then\n'
        '\t\texec "${_fm}" "$@"\n'
        "\tfi\n"
        "done\n"
        f"exec {term_cmd} -e sh -c 'ls -la; exec sh'\n"
    )
    if emacs_wayland:
        emacs_body = (
            "#!/usr/bin/env sh\n"
            'export GDK_BACKEND="wayland"\n'
            "for _e in emacs-pgtk emacs; do\n"
            '\tif command -v "${_e}" > "/dev/null" 2>&1; then\n'
            '\t\texec "${_e}" "$@"\n'
            "\tfi\n"
            "done\n"
        )
    else:
        emacs_body = (
            "#!/usr/bin/env sh\n"
            "for _e in emacs-gtk+x11 emacs-x11 emacs-lucid emacs-gtk emacs-nw emacs; do\n"
            '\tif command -v "${_e}" > "/dev/null" 2>&1; then\n'
            '\t\texec "${_e}" "$@"\n'
            "\tfi\n"
            "done\n"
        )
    _atomic_write_text(paths.term, term_body, mode=_EXEC_MODE)
    _atomic_write_text(paths.browser, browser_body, mode=_EXEC_MODE)
    _atomic_write_text(paths.files, files_body, mode=_EXEC_MODE)
    _atomic_write_text(paths.emacs, emacs_body, mode=_EXEC_MODE)
    _atomic_write_text(paths.rofi, _render_rofi_theme(palette), mode=_CONFIG_MODE)
    return paths


def _write_wayland_menu(
    work_dir: Path,
    palette: DesktopPalette,
    term_cmd: str,
    paths: _SharedPaths,
) -> Path:
    """Write `wofi.css` and `menu.sh` for Wayland sessions.

    Args:
        work_dir: Private session work directory.
        palette: Active color token set.
        term_cmd: Shell-escaped fallback terminal command.
        paths: Staged workspace script paths.

    Returns:
        Path to `wofi.css`.
    """
    p = palette
    wofi_css = work_dir / "wofi.css"
    _atomic_write_text(wofi_css, _render_wofi_css(p), mode=_CONFIG_MODE)
    q_wofi = shlex.quote(str(wofi_css))
    q_rofi = shlex.quote(str(paths.rofi))
    menu_body = (
        "#!/usr/bin/env sh\n"
        'if command -v wofi > "/dev/null" 2>&1; then\n'
        f"\texec wofi --show drun --style {q_wofi} --location top_right --xoffset -6 --yoffset 34 --width 420 --height 420\n"
        'elif command -v fuzzel > "/dev/null" 2>&1; then\n'
        f'\texec fuzzel --background="{p.bare("bg")}ff" --text-color="{p.bare("fg")}ff" '
        f'--match-color="{p.bare("accent")}ff" --selection-color="{p.bare("accent")}ff" '
        '--selection-text-color="ffffffff" --selection-match-color="ffffffff" '
        f'--border-color="{p.bare("accent")}ff" --border-width=2\n'
        'elif command -v rofi > "/dev/null" 2>&1; then\n'
        f"\texec rofi -show drun -theme {q_rofi}\n"
        'elif command -v bemenu-run > "/dev/null" 2>&1; then\n'
        f'\texec bemenu-run --tb "{p.bg}" --tf "{p.accent}" --fb "{p.bg}" --ff "{p.fg}" '
        f'--nb "{p.bg}" --nf "{p.fg}" --hb "{p.accent}" --hf "{p.accent_fg}" '
        f'--sb "{p.accent}" --sf "{p.accent_fg}" --bdr "{p.border}"\n'
        "else\n"
        f"\texec {term_cmd}\n"
        "fi\n"
    )
    _atomic_write_text(paths.menu, menu_body, mode=_EXEC_MODE)
    return wofi_css


def _write_x11_menu(palette: DesktopPalette, term_cmd: str, paths: _SharedPaths) -> None:
    """Write `menu.sh` for X11 sessions.

    Args:
        palette: Active color token set.
        term_cmd: Shell-escaped fallback terminal command.
        paths: Staged workspace script paths.
    """
    p = palette
    q_rofi = shlex.quote(str(paths.rofi))
    menu_body = (
        "#!/usr/bin/env sh\n"
        'if command -v rofi > "/dev/null" 2>&1; then\n'
        f"\texec rofi -show drun -theme {q_rofi}\n"
        'elif command -v dmenu_run > "/dev/null" 2>&1; then\n'
        f'\texec dmenu_run -nb "{p.bg}" -nf "{p.fg}" -sb "{p.accent}" -sf "{p.accent_fg}"\n'
        "else\n"
        f"\texec {term_cmd}\n"
        "fi\n"
    )
    _atomic_write_text(paths.menu, menu_body, mode=_EXEC_MODE)


def _write_sway(
    spec: WaylandSessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
    status_path: Path,
    ui_font: str,
    cur_theme: str,
    cur_size: str,
    dsk_dir: str,
    python_bin: str,
) -> None:
    """Write `sway-autotile.sh` and `sway.conf` into `spec.work_dir`.

    Args:
        spec: Validated Wayland session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
        status_path: Path to the fallback `i3bar` status script.
        ui_font: Validated single-line UI font family name.
        cur_theme: Validated cursor theme name.
        cur_size: Validated cursor size string.
        dsk_dir: Validated directory containing `_desktop`.
        python_bin: Validated preferred `python3` binary path.
    """
    p = palette
    autotile_path = spec.work_dir / "sway-autotile.sh"
    _atomic_write_text(autotile_path, _render_sway_autotile(dsk_dir, python_bin), mode=_EXEC_MODE)
    xwayland_line = "xwayland enable" if spec.has_xwayland else "xwayland disable"
    q_term = shlex.quote(str(paths.term))
    q_browser = shlex.quote(str(paths.browser))
    q_emacs = shlex.quote(str(paths.emacs))
    q_files = shlex.quote(str(paths.files))
    q_menu = shlex.quote(str(paths.menu))
    q_autotile = shlex.quote(str(autotile_path))
    ws_focus = "".join(f"bindsym Mod4+{n} workspace number {n}\n" for n in range(1, 10))
    ws_move = "".join(
        f"bindsym Mod4+Shift+{n} move container to workspace number {n}\n" for n in range(1, 10)
    )
    body = (
        f"output * bg {p.root} solid_color\n"
        f"font pango:{ui_font} Bold 10\n"
        "workspace_layout default\n"
        "gaps inner 4\n"
        "gaps outer 0\n"
        "titlebar_padding 10 6\n"
        "default_border pixel 2\n"
        "default_floating_border pixel 2\n"
        f"client.focused {p.accent} {p.accent} {p.accent_fg} {p.accent} {p.accent}\n"
        f"client.focused_inactive {p.border} {p.panel} {p.fg} {p.border} {p.border}\n"
        f"client.unfocused {p.border} {p.bg} {p.muted} {p.border} {p.border}\n"
        f"client.urgent {p.urgent} {p.urgent} {p.accent_fg} {p.urgent} {p.urgent}\n"
        'for_window [window_type="dialog"] floating enable\n'
        'for_window [window_type="utility"] floating enable\n'
        'for_window [window_type="toolbar"] floating enable\n'
        'for_window [window_type="splash"] floating enable\n'
        'for_window [window_type="menu"] floating enable\n'
        'for_window [window_role="pop-up"] floating enable\n'
        'for_window [window_role="bubble"] floating enable\n'
        'for_window [window_role="dialog"] floating enable\n'
        'for_window [app_id="rofi"] floating enable, sticky enable\n'
        'for_window [class="Rofi"] floating enable, sticky enable\n'
        'for_window [app_id="wofi"] floating enable, sticky enable\n'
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
        "input type:keyboard {\n"
        "    xkb_layout br\n"
        "    xkb_model abnt2\n"
        "    xkb_options numpad:mac\n"
        "    repeat_delay 200\n"
        "    repeat_rate 50\n"
        "    xkb_numlock enabled\n"
        "}\n"
        "focus_follows_mouse yes\n"
        f"{xwayland_line}\n"
        f"bindsym Mod4+Return exec {q_term}\n"
        f"bindsym Ctrl+Mod1+t exec {q_term}\n"
        f"bindsym Mod4+b exec {q_browser}\n"
        f"bindsym Mod4+e exec {q_emacs}\n"
        f"bindsym Mod4+f exec {q_files}\n"
        f"bindsym Mod4+d exec {q_menu}\n"
        f"{ws_focus}"
        f"{ws_move}"
        "bindsym Mod4+Shift+f fullscreen toggle\n"
        "bindsym F11 fullscreen toggle\n"
        "bindsym Mod4+Shift+space floating toggle\n"
        "bindsym Mod4+Left focus left\n"
        "bindsym Mod4+Down focus down\n"
        "bindsym Mod4+Up focus up\n"
        "bindsym Mod4+Right focus right\n"
        "bindsym Mod1+Tab focus next\n"
        "bindsym Mod4+Tab focus next\n"
        "bindsym Mod4+q kill\n"
        "bindsym Mod1+F4 kill\n"
        "bindsym Mod4+Shift+q exec swaymsg exit\n"
    )
    if spec.enable_bar:
        q_bar = shlex.quote(str(paths.bar_launcher))
        body += (
            "floating_minimum_size 1 x 1\n"
            "gaps top 32\n"
            'no_focus [instance="wwm-bar"]\n'
            'no_focus [app_id="wwm-bar"]\n'
            'for_window [instance="wwm-bar"] floating enable, sticky enable, border none, resize set 100 ppt 32 px, move absolute position 0 0\n'
            'for_window [app_id="wwm-bar"] floating enable, sticky enable, border none, resize set 100 ppt 32 px, move absolute position 0 0\n'
            f"exec {q_autotile}\n"
            f"exec {q_bar}\n"
        )
    else:
        q_status = _quote_conf_string(str(status_path), field="status_path")
        body += (
            f"exec {q_autotile}\n"
            "bar {\n"
            "    position bottom\n"
            f"    status_command {q_status}\n"
            f"    font pango:{ui_font} Bold 10\n"
            "    colors {\n"
            f"        background {p.bg}\n"
            f"        statusline {p.fg}\n"
            f"        separator {p.border}\n"
            f"        focused_workspace {p.accent} {p.accent} {p.accent_fg}\n"
            f"        inactive_workspace {p.bg} {p.panel} {p.muted}\n"
            f"        urgent_workspace {p.urgent} {p.urgent} {p.accent_fg}\n"
            "    }\n"
            "}\n"
        )
    _atomic_write_text(spec.work_dir / "sway.conf", body, mode=_CONFIG_MODE)


def _write_labwc(
    spec: WaylandSessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
    wm_term: str,
) -> None:
    """Write `labwc/{themerc,menu.xml,rc.xml}` and optional `autostart`.

    Args:
        spec: Validated Wayland session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
        wm_term: Validated terminal command string passed to `openbox_menu`.
    """
    p = palette
    labwc_dir = _ensure_private_dir(spec.work_dir / "labwc")
    themerc = (
        f"window.active.title.bg.color: {p.panel}\n"
        f"window.active.label.text.color: {p.fg}\n"
        f"window.inactive.title.bg.color: {p.bg}\n"
        f"window.inactive.label.text.color: {p.muted}\n"
        "border.width: 2\n"
        f"border.color: {p.border}\n"
        f"window.active.border.color: {p.accent}\n"
        f"window.inactive.border.color: {p.border}\n"
        "menu.border.width: 2\n"
        f"menu.border.color: {p.border}\n"
        f"menu.items.bg.color: {p.bg}\n"
        f"menu.items.text.color: {p.fg}\n"
        f"menu.items.active.bg.color: {p.accent}\n"
        f"menu.items.active.text.color: {p.accent_fg}\n"
    )
    _atomic_write_text(labwc_dir / "themerc", themerc, mode=_CONFIG_MODE)
    shortcuts = openbox_menu.MenuShortcuts(
        browser_cmd=str(paths.browser),
        term_cmd=str(paths.term),
        files_cmd=str(paths.files),
        emacs_cmd=str(paths.emacs),
        wm_term=wm_term or "xterm",
    )
    openbox_menu.write_openbox_menu_xml(labwc_dir / "menu.xml", shortcuts)
    a_term = xml_quoteattr(_single_line(str(paths.term), field="term_script"))
    a_browser = xml_quoteattr(_single_line(str(paths.browser), field="browser_script"))
    a_emacs = xml_quoteattr(_single_line(str(paths.emacs), field="emacs_script"))
    a_files = xml_quoteattr(_single_line(str(paths.files), field="files_script"))
    rc_xml = (
        '<?xml version="1.0"?>\n'
        "<labwc_config>\n"
        "  <theme>\n"
        "    <name>kiosk</name>\n"
        "    <cornerRadius>0</cornerRadius>\n"
        "    <border.width>2</border.width>\n"
        f"    <border.color>{p.border}</border.color>\n"
        "  </theme>\n"
        "  <keyboard>\n"
        "    <repeatRate>50</repeatRate>\n"
        "    <repeatDelay>200</repeatDelay>\n"
        "    <numlock>on</numlock>\n"
        f'    <keybind key="W-Return"><action name="Execute" command={a_term}/></keybind>\n'
        f'    <keybind key="C-A-t"><action name="Execute" command={a_term}/></keybind>\n'
        f'    <keybind key="W-b"><action name="Execute" command={a_browser}/></keybind>\n'
        f'    <keybind key="W-e"><action name="Execute" command={a_emacs}/></keybind>\n'
        f'    <keybind key="W-f"><action name="Execute" command={a_files}/></keybind>\n'
        '    <keybind key="W-m"><action name="ToggleMaximize"/></keybind>\n'
        '    <keybind key="A-Tab"><action name="NextWindow"/></keybind>\n'
        '    <keybind key="W-Tab"><action name="NextWindow"/></keybind>\n'
        '    <keybind key="W-q"><action name="Close"/></keybind>\n'
        '    <keybind key="W-S-q"><action name="Exit"/></keybind>\n'
        '    <keybind key="A-F4"><action name="Close"/></keybind>\n'
        "  </keyboard>\n"
        "  <desktops>\n"
        "    <number>1</number>\n"
        "    <names>\n"
        "      <name>1</name>\n"
        "    </names>\n"
        "  </desktops>\n"
        '  <margin top="32" bottom="0" left="0" right="0"/>\n'
        "  <windowRules>\n"
        '    <windowRule identifier="wwm-bar" serverDecoration="no" skipTaskbar="yes"/>\n'
        "  </windowRules>\n"
        "  <mouse>\n"
        '    <context name="Titlebar">\n'
        '      <mousebind button="Left" action="Drag"><action name="Move"/></mousebind>\n'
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
        "</labwc_config>\n"
    )
    _atomic_write_text(labwc_dir / "rc.xml", rc_xml, mode=_CONFIG_MODE)
    if spec.enable_bar or spec.has_swaybg:
        lines = ["#!/usr/bin/env sh"]
        if spec.has_swaybg:
            lines.append(f'swaybg -c {shlex.quote(p.root)} > "/dev/null" 2>&1 &')
        if spec.enable_bar:
            lines.append(f"{shlex.quote(str(paths.bar_launcher))} &")
        _atomic_write_text(labwc_dir / "autostart", "\n".join(lines) + "\n", mode=_EXEC_MODE)


def _write_river(
    spec: WaylandSessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
    cur_theme: str,
    cur_size: str,
) -> None:
    """Write `river.sh` into `spec.work_dir`.

    Args:
        spec: Validated Wayland session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
        cur_theme: Validated cursor theme name.
        cur_size: Validated cursor size string.
    """
    p = palette
    body = (
        "#!/usr/bin/env sh\n"
        "riverctl border-width 2\n"
        f'riverctl border-color-focused "0x{p.bare("accent")}"\n'
        f'riverctl border-color-unfocused "0x{p.bare("border")}"\n'
        f'riverctl background-color "0x{p.bare("root")}"\n'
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
        f"riverctl map normal Super Return spawn {shlex.quote(str(paths.term))}\n"
        f"riverctl map normal Control+Alt T spawn {shlex.quote(str(paths.term))}\n"
        f"riverctl map normal Super B spawn {shlex.quote(str(paths.browser))}\n"
        f"riverctl map normal Super E spawn {shlex.quote(str(paths.emacs))}\n"
        f"riverctl map normal Super F spawn {shlex.quote(str(paths.files))}\n"
        "riverctl map normal Super Tab focus-view next\n"
        "riverctl map normal Alt Tab focus-view next\n"
        "riverctl map normal Super M toggle-fullscreen\n"
        "riverctl map normal Super Q close\n"
        'riverctl map normal Super+Shift Q spawn "riverctl exit"\n'
    )
    if spec.enable_bar:
        body += f"{shlex.quote(str(paths.bar_launcher))} &\n"
    _atomic_write_text(spec.work_dir / "river.sh", body, mode=_EXEC_MODE)


def _write_hyprland(
    spec: WaylandSessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
    cur_theme: str,
    cur_size: str,
) -> None:
    """Write `hyprland.conf` into `spec.work_dir`.

    Args:
        spec: Validated Wayland session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
        cur_theme: Validated cursor theme name.
        cur_size: Validated cursor size string.
    """
    p = palette
    ws_focus = "".join(f"bind = SUPER, {n}, workspace, {n}\n" for n in range(1, 10))
    ws_move = "".join(f"bind = SUPER SHIFT, {n}, movetoworkspace, {n}\n" for n in range(1, 10))
    body = (
        "monitor=,preferred,auto,1\n"
        f"env = XCURSOR_THEME,{cur_theme}\n"
        f"env = XCURSOR_SIZE,{cur_size}\n"
        f"env = HYPRCURSOR_THEME,{cur_theme}\n"
        f"env = HYPRCURSOR_SIZE,{cur_size}\n"
        f"exec-once = hyprctl setcursor {shlex.quote(cur_theme)} {shlex.quote(cur_size)}\n"
        "general {\n"
        "    border_size = 2\n"
        "    gaps_in = 2\n"
        "    gaps_out = 4\n"
        f"    col.active_border = rgb({p.bare('accent')})\n"
        f"    col.inactive_border = rgb({p.bare('border')})\n"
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
        f"bind = SUPER, Return, exec, {shlex.quote(str(paths.term))}\n"
        f"bind = CTRL ALT, T, exec, {shlex.quote(str(paths.term))}\n"
        f"bind = SUPER, B, exec, {shlex.quote(str(paths.browser))}\n"
        f"bind = SUPER, E, exec, {shlex.quote(str(paths.emacs))}\n"
        f"bind = SUPER, F, exec, {shlex.quote(str(paths.files))}\n"
        f"bind = SUPER, D, exec, {shlex.quote(str(paths.menu))}\n"
        "bind = SUPER, Tab, cyclenext\n"
        "bind = ALT, Tab, cyclenext\n"
        "bind = SUPER, M, fullscreen, 1\n"
        "bind = SUPER, Q, killactive\n"
        "bind = SUPER SHIFT, Q, exit\n"
        f"{ws_focus}"
        f"{ws_move}"
    )
    if spec.enable_bar:
        body += (
            "windowrulev2 = float, class:^(wwm-bar)$\n"
            "windowrulev2 = pin, class:^(wwm-bar)$\n"
            "windowrulev2 = noborder, class:^(wwm-bar)$\n"
            "windowrulev2 = nofocus, class:^(wwm-bar)$\n"
            "windowrulev2 = move 0 0, class:^(wwm-bar)$\n"
            "windowrulev2 = float, title:^(wwm-bar)$\n"
            "windowrulev2 = pin, title:^(wwm-bar)$\n"
            "windowrulev2 = noborder, title:^(wwm-bar)$\n"
            "windowrulev2 = nofocus, title:^(wwm-bar)$\n"
            "windowrulev2 = move 0 0, title:^(wwm-bar)$\n"
            f"exec-once = {shlex.quote(str(paths.bar_launcher))}\n"
        )
    _atomic_write_text(spec.work_dir / "hyprland.conf", body, mode=_CONFIG_MODE)


def _write_niri(
    spec: WaylandSessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
) -> None:
    """Write `niri.kdl` into `spec.work_dir`.

    Args:
        spec: Validated Wayland session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
    """
    p = palette
    q_term = _quote_conf_string(str(paths.term), field="term_script")
    q_browser = _quote_conf_string(str(paths.browser), field="browser_script")
    q_emacs = _quote_conf_string(str(paths.emacs), field="emacs_script")
    q_files = _quote_conf_string(str(paths.files), field="files_script")
    q_menu = _quote_conf_string(str(paths.menu), field="menu_script")
    ws_focus = "".join(f"    Mod+{n} {{ focus-workspace {n}; }}\n" for n in range(1, 10))
    ws_move = "".join(
        f"    Mod+Shift+{n} {{ move-column-to-workspace {n}; }}\n" for n in range(1, 10)
    )
    body = (
        "prefer-no-csd\n"
        "layout {\n"
        "    border {\n"
        "        width 2\n"
        f'        active-color "{p.accent}"\n'
        f'        inactive-color "{p.border}"\n'
        "    }\n"
        "}\n"
        "binds {\n"
        f"    Mod+Return {{ spawn {q_term}; }}\n"
        f"    Ctrl+Alt+T {{ spawn {q_term}; }}\n"
        f"    Mod+B {{ spawn {q_browser}; }}\n"
        f"    Mod+E {{ spawn {q_emacs}; }}\n"
        f"    Mod+F {{ spawn {q_files}; }}\n"
        f"    Mod+D {{ spawn {q_menu}; }}\n"
        f"{ws_focus}"
        f"{ws_move}"
        "    Mod+Q { close-window; }\n"
        "    Mod+Shift+Q { quit; }\n"
        "}\n"
        "window-rule {\n"
        '    match app-id="^wwm-bar$"\n'
        '    match title="^wwm-bar$"\n'
        "    open-floating true\n"
        "    open-focused false\n"
        "}\n"
    )
    if spec.enable_bar:
        q_bar = _quote_conf_string(str(paths.bar_launcher), field="bar_launcher")
        body += f"spawn-at-startup {q_bar}\n"
    _atomic_write_text(spec.work_dir / "niri.kdl", body, mode=_CONFIG_MODE)


def _write_wayfire(spec: WaylandSessionSpec, paths: _SharedPaths) -> None:
    """Write `wayfire.ini` into `spec.work_dir`.

    Args:
        spec: Validated Wayland session specification.
        paths: Staged workspace script paths.
    """
    body = (
        "[core]\n"
        "plugins = autostart command wm-actions resize move grid\n"
        "close_top_view = <super> KEY_Q\n"
        "[command]\n"
        "binding_term = <super> KEY_ENTER\n"
        f"command_term = {shlex.quote(str(paths.term))}\n"
        "binding_browser = <super> KEY_B\n"
        f"command_browser = {shlex.quote(str(paths.browser))}\n"
        "binding_emacs = <super> KEY_E\n"
        f"command_emacs = {shlex.quote(str(paths.emacs))}\n"
        "binding_files = <super> KEY_F\n"
        f"command_files = {shlex.quote(str(paths.files))}\n"
        "binding_menu = <super> KEY_D\n"
        f"command_menu = {shlex.quote(str(paths.menu))}\n"
    )
    if spec.enable_bar:
        body += f"[autostart]\nbar = {shlex.quote(str(paths.bar_launcher))}\n"
    _atomic_write_text(spec.work_dir / "wayfire.ini", body, mode=_CONFIG_MODE)


def _write_dwl(spec: WaylandSessionSpec, term_cmd: str, paths: _SharedPaths) -> None:
    """Write `dwl-startup.sh` into `spec.work_dir`.

    Args:
        spec: Validated Wayland session specification.
        term_cmd: Shell-escaped terminal command for `exec`.
        paths: Staged workspace script paths.
    """
    lines = ["#!/usr/bin/env sh"]
    if spec.enable_bar:
        lines.append(f"{shlex.quote(str(paths.bar_launcher))} &")
    lines.append(f"exec {term_cmd}")
    _atomic_write_text(spec.work_dir / "dwl-startup.sh", "\n".join(lines) + "\n", mode=_EXEC_MODE)


def _write_hikari(
    spec: WaylandSessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
) -> None:
    """Write `hikari.conf` into `spec.work_dir`.

    Args:
        spec: Validated Wayland session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
    """
    p = palette
    body = (
        "ui {\n"
        "  border = 2\n"
        "  gap = 4\n"
        f"  active = 0x{p.bare('accent')}\n"
        f"  inactive = 0x{p.bare('border')}\n"
        "}\n"
        "actions {\n"
        f"  terminal = {_quote_conf_string(str(paths.term), field='term_script')}\n"
        f"  browser = {_quote_conf_string(str(paths.browser), field='browser_script')}\n"
        f"  emacs = {_quote_conf_string(str(paths.emacs), field='emacs_script')}\n"
        f"  files = {_quote_conf_string(str(paths.files), field='files_script')}\n"
        "}\n"
        "bindings {\n"
        "  keyboard {\n"
        '    "L+Return" = action-terminal\n'
        '    "CA+t" = action-terminal\n'
        '    "L+b" = action-browser\n'
        '    "L+e" = action-emacs\n'
        '    "L+f" = action-files\n'
        '    "L+q" = view-quit\n'
        '    "LS+q" = quit\n'
        "  }\n"
        "}\n"
    )
    _atomic_write_text(spec.work_dir / "hikari.conf", body, mode=_CONFIG_MODE)


def _write_weston(
    spec: WaylandSessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
) -> None:
    """Write `weston.ini` into `spec.work_dir`.

    Args:
        spec: Validated Wayland session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
    """
    p = palette
    body = (
        "[core]\n"
        "xwayland=true\n"
        "[shell]\n"
        f"background-color=0xff{p.bare('root')}\n"
        "panel-position=top\n"
        "[keyboard]\n"
        "keymap_layout=br\n"
        "keymap_model=abnt2\n"
        "repeat-delay=200\n"
        "repeat-rate=50\n"
        "[launcher]\n"
        f"path={paths.term}\n"
        "[launcher]\n"
        f"path={paths.browser}\n"
        "[launcher]\n"
        f"path={paths.emacs}\n"
    )
    _atomic_write_text(spec.work_dir / "weston.ini", body, mode=_CONFIG_MODE)


def stage_wayland_session(spec: WaylandSessionSpec) -> Path:
    """Write all runtime files for a standalone Wayland WM session.

    Args:
        spec: Wayland session specification.

    Returns:
        Path to `spec.work_dir`.

    Raises:
        ValueError: When `spec.target_wm` is unsupported or any field contains
            disallowed control characters or invalid terminal syntax.
    """
    wm = spec.target_wm
    if wm not in SESSION_WAYLAND_WMS:
        raise ValueError(f"Compositor Wayland não suportado: {wm!r}")

    _single_line(str(spec.work_dir), field="work_dir")
    ui_font = _single_line(spec.ui_font, field="ui_font") or "JetBrainsMono Nerd Font"
    cur_theme = _single_line(spec.cursor_theme, field="cursor_theme") or "Adwaita"
    cur_size = _single_line(spec.cursor_size, field="cursor_size") or "24"
    log_dir = _single_line(spec.log_dir, field="log_dir")
    dsk_dir = _single_line(spec.dsk_dir, field="dsk_dir")
    python_bin = _single_line(spec.python_bin, field="python_bin")
    raw_term = _single_line(spec.wm_term, field="wm_term")
    term_cmd = _quote_term_command(raw_term, fallback="xterm")
    scheme = normalize_scheme(spec.scheme)
    palette = get_palette(scheme)

    _ensure_private_dir(spec.work_dir)
    paths = _write_shared_scripts(spec.work_dir, palette, term_cmd, emacs_wayland=True)
    _write_wayland_menu(spec.work_dir, palette, term_cmd, paths)
    status_path = spec.work_dir / "status.sh"
    _atomic_write_text(status_path, _render_status_script(paths, palette), mode=_EXEC_MODE)

    if spec.enable_bar:
        bar_backend = "x11" if spec.has_xwayland else "wayland"
        wm_label = "hyprland" if wm == "Hyprland" else wm
        _atomic_write_text(paths.bar_script, _render_bar_script(dsk_dir), mode=_EXEC_MODE)
        _atomic_write_text(
            paths.bar_launcher,
            _render_bar_launcher(
                bar_backend,
                paths,
                ui_font,
                scheme,
                wm_label,
                python_bin,
                log_dir,
            ),
            mode=_EXEC_MODE,
        )

    if wm == "sway":
        _write_sway(spec, palette, paths, status_path, ui_font, cur_theme, cur_size, dsk_dir, python_bin)
    elif wm == "labwc":
        _write_labwc(spec, palette, paths, raw_term)
    elif wm == "river":
        _write_river(spec, palette, paths, cur_theme, cur_size)
    elif wm in ("Hyprland", "hyprland"):
        _write_hyprland(spec, palette, paths, cur_theme, cur_size)
    elif wm == "niri":
        _write_niri(spec, palette, paths)
    elif wm == "wayfire":
        _write_wayfire(spec, paths)
    elif wm == "dwl":
        _write_dwl(spec, term_cmd, paths)
    elif wm == "hikari":
        _write_hikari(spec, palette, paths)
    elif wm == "weston":
        _write_weston(spec, palette, paths)
    return spec.work_dir


def _openbox_bar_rule(attr_name: str, attr_value: str) -> str:
    """Render a single Openbox `<application>` block for `wwm-bar`.

    Args:
        attr_name: Attribute selector (`"name"` or `"class"`).
        attr_value: Attribute value matching the bar window.

    Returns:
        Indented XML `<application>` block.
    """
    return (
        f'    <application {attr_name}="{attr_value}">\n'
        "      <decor>no</decor>\n"
        "      <position><x>0</x><y>0</y></position>\n"
        "      <desktop>all</desktop>\n"
        "      <layer>above</layer>\n"
        "      <skip_taskbar>yes</skip_taskbar>\n"
        "      <skip_pager>yes</skip_pager>\n"
        "      <focus>no</focus>\n"
        "    </application>\n"
    )


def _write_openbox(
    spec: X11SessionSpec,
    paths: _SharedPaths,
    ui_font: str,
    wm_term: str,
) -> None:
    """Write `openbox/{menu.xml,rc.xml}` into `spec.work_dir`.

    Args:
        spec: Validated X11 session specification.
        paths: Staged workspace script paths.
        ui_font: Validated single-line UI font family name.
        wm_term: Validated terminal command string passed to `openbox_menu`.
    """
    ob_dir = _ensure_private_dir(spec.work_dir / "openbox")
    menu_path = ob_dir / "menu.xml"
    shortcuts = openbox_menu.MenuShortcuts(
        browser_cmd=str(paths.browser),
        term_cmd=str(paths.term),
        files_cmd=str(paths.files),
        emacs_cmd=str(paths.emacs),
        wm_term=wm_term or "xterm",
    )
    openbox_menu.write_openbox_menu_xml(menu_path, shortcuts)
    xf = _xml_text(ui_font, field="ui_font")
    x_menu = _xml_text(str(menu_path), field="menu_path")
    x_term = _xml_text(str(paths.term), field="term_script")
    x_browser = _xml_text(str(paths.browser), field="browser_script")
    x_emacs = _xml_text(str(paths.emacs), field="emacs_script")
    x_files = _xml_text(str(paths.files), field="files_script")
    edges = "".join(
        f'    <context name="{ctx}">\n'
        '      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
        f'      <mousebind button="Left" action="Drag"><action name="Resize"><edge>{edge}</edge></action></mousebind>\n'
        "    </context>\n"
        for ctx, edge in (
            ("Top", "top"),
            ("Bottom", "bottom"),
            ("Left", "left"),
            ("Right", "right"),
        )
    )
    corners = "".join(
        f'    <context name="{ctx}">\n'
        '      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
        '      <mousebind button="Left" action="Drag"><action name="Resize"/></mousebind>\n'
        "    </context>\n"
        for ctx in ("TLCorner", "TRCorner", "BLCorner", "BRCorner")
    )
    grips = "".join(
        f'    <context name="{ctx}">\n'
        '      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
        '      <mousebind button="Left" action="Drag"><action name="Resize"/></mousebind>\n'
        "    </context>\n"
        for ctx in ("BLGrip", "BRGrip")
    )
    goto_keys = "".join(
        f'    <keybind key="W-{n}"><action name="GoToDesktop"><to>{n}</to></action></keybind>\n'
        for n in range(1, 10)
    )
    send_keys = "".join(
        f'    <keybind key="W-S-{n}"><action name="SendToDesktop"><to>{n}</to></action></keybind>\n'
        for n in range(1, 10)
    )
    bar_rules = (
        _openbox_bar_rule("name", "wwm-bar")
        + _openbox_bar_rule("class", "wwm-bar")
        + _openbox_bar_rule("class", "Wwm-bar")
    )
    rc_xml = (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<openbox_config xmlns="http://openbox.org/3.4/rc">\n'
        "  <theme>\n"
        f"    <name>{_OPENBOX_THEME_NAME}</name>\n"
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
        "  <margins>\n"
        "    <top>32</top>\n"
        "    <bottom>0</bottom>\n"
        "    <left>0</left>\n"
        "    <right>0</right>\n"
        "  </margins>\n"
        "  <mouse>\n"
        "    <dragThreshold>1</dragThreshold>\n"
        "    <doubleClickTime>500</doubleClickTime>\n"
        "    <screenEdgeWarpTime>0</screenEdgeWarpTime>\n"
        "    <screenEdgeWarpMouse>false</screenEdgeWarpMouse>\n"
        '    <context name="Frame">\n'
        '      <mousebind button="A-Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
        '      <mousebind button="A-Left" action="Drag"><action name="Move"/></mousebind>\n'
        '      <mousebind button="A-Right" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
        '      <mousebind button="A-Right" action="Drag"><action name="Resize"/></mousebind>\n'
        "    </context>\n"
        '    <context name="Titlebar">\n'
        '      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
        '      <mousebind button="Left" action="Drag"><action name="Move"/></mousebind>\n'
        '      <mousebind button="Left" action="DoubleClick"><action name="ToggleMaximize"/></mousebind>\n'
        "    </context>\n"
        f"{edges}"
        f"{corners}"
        '    <context name="Handle">\n'
        '      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>\n'
        '      <mousebind button="Left" action="Drag"><action name="Resize"><edge>bottom</edge></action></mousebind>\n'
        "    </context>\n"
        f"{grips}"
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
        '    <context name="Root">\n'
        '      <mousebind button="Middle" action="Press">\n'
        '        <action name="ShowMenu"><menu>client-list-combined-menu</menu></action>\n'
        "      </mousebind>\n"
        '      <mousebind button="Right" action="Press">\n'
        '        <action name="ShowMenu"><menu>root-menu</menu></action>\n'
        "      </mousebind>\n"
        "    </context>\n"
        "  </mouse>\n"
        "  <menu>\n"
        f"    <file>{x_menu}</file>\n"
        "  </menu>\n"
        "  <keyboard>\n"
        f'    <keybind key="W-Return"><action name="Execute"><command>{x_term}</command></action></keybind>\n'
        f'    <keybind key="C-A-t"><action name="Execute"><command>{x_term}</command></action></keybind>\n'
        f'    <keybind key="W-b"><action name="Execute"><command>{x_browser}</command></action></keybind>\n'
        f'    <keybind key="W-e"><action name="Execute"><command>{x_emacs}</command></action></keybind>\n'
        f'    <keybind key="W-f"><action name="Execute"><command>{x_files}</command></action></keybind>\n'
        '    <keybind key="W-m"><action name="ToggleMaximize"/></keybind>\n'
        '    <keybind key="A-F4"><action name="Close"/></keybind>\n'
        '    <keybind key="W-q"><action name="Close"/></keybind>\n'
        '    <keybind key="A-Tab"><action name="NextWindow"/></keybind>\n'
        '    <keybind key="W-Tab"><action name="NextWindow"/></keybind>\n'
        f"{goto_keys}"
        f"{send_keys}"
        '    <keybind key="W-S-q"><action name="Exit"/></keybind>\n'
        "  </keyboard>\n"
        "  <desktops>\n"
        "    <number>1</number>\n"
        "    <firstdesk>1</firstdesk>\n"
        "    <names>\n"
        "      <name>1</name>\n"
        "    </names>\n"
        "    <popupTime>0</popupTime>\n"
        "  </desktops>\n"
        "  <applications>\n"
        f"{bar_rules}"
        "  </applications>\n"
        "</openbox_config>\n"
    )
    _atomic_write_text(ob_dir / "rc.xml", rc_xml, mode=_CONFIG_MODE)


def _write_cwm(
    spec: X11SessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
    ui_font: str,
) -> None:
    """Write `cwmrc` into `spec.work_dir`.

    Args:
        spec: Validated X11 session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
        ui_font: Validated single-line UI font family name.
    """
    p = palette
    q_font = _quote_conf_string(f"{ui_font}:pixelsize=11:bold", field="ui_font")
    q_term = _quote_conf_string(str(paths.term), field="term_script")
    q_browser = _quote_conf_string(str(paths.browser), field="browser_script")
    q_emacs = _quote_conf_string(str(paths.emacs), field="emacs_script")
    q_files = _quote_conf_string(str(paths.files), field="files_script")
    body = (
        "borderwidth 2\n"
        f'color activeborder "{p.accent}"\n'
        f'color inactiveborder "{p.border}"\n'
        f'color groupborder "{p.accent}"\n'
        f'color urgencyborder "{p.urgent}"\n'
        f'color menubg "{p.bg}"\n'
        f'color menufg "{p.fg}"\n'
        f'color font "{p.fg}"\n'
        f'color selfont "{p.accent_fg}"\n'
        f"fontname {q_font}\n"
        "gap 32 0 0 0\n"
        "ignore wwm-bar\n"
        "sticky yes\n"
        'autogroup 1 "xterm,XTerm"\n'
        'autogroup 1 "emacs,Emacs"\n'
        f"bind-key 4-Return {q_term}\n"
        f"bind-key CM-t {q_term}\n"
        f"bind-key 4-b {q_browser}\n"
        f"bind-key 4-e {q_emacs}\n"
        f"bind-key 4-f {q_files}\n"
        "bind-key 4-m window-maximize\n"
        "bind-key M-Tab window-cycle\n"
        "bind-key 4-Tab window-cycle\n"
        "bind-key 4-q window-close\n"
        "bind-key M-F4 window-close\n"
        "bind-key 4S-q quit\n"
    )
    _atomic_write_text(spec.work_dir / "cwmrc", body, mode=_CONFIG_MODE)


def _write_fvwm(
    spec: X11SessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
    ui_font: str,
) -> None:
    """Write `fvwm.conf` into `spec.work_dir`.

    Args:
        spec: Validated X11 session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
        ui_font: Validated single-line UI font family name.
    """
    p = palette
    q_font = _quote_conf_string(f"xft:{ui_font}:size=10:bold", field="ui_font")
    body = (
        "DesktopSize 1x1\n"
        "EwmhBaseStruts 0 0 32 0\n"
        "Style * BorderWidth 2, HandleWidth 2\n"
        f"Style * HilightBorderColor {p.accent}, BorderColor {p.border}\n"
        f"Style * HilightFore {p.fg}, HilightBack {p.panel}\n"
        f"Style * ForeColor {p.muted}, BackColor {p.bg}\n"
        f"Style * Font {q_font}\n"
        'Style "wwm-bar" !Title, !Borders, !Handles, Sticky, WindowListSkip, CirculateSkip, StaysOnTop, PositionPlacement 0 0, FixedPosition\n'
        f"Key Return A 4 Exec exec {shlex.quote(str(paths.term))}\n"
        f"Key b A 4 Exec exec {shlex.quote(str(paths.browser))}\n"
        f"Key e A 4 Exec exec {shlex.quote(str(paths.emacs))}\n"
        f"Key f A 4 Exec exec {shlex.quote(str(paths.files))}\n"
        "Key m A 4 Maximize 100 100\n"
        "Key Tab A 4 Next (AcceptsFocus) Focus\n"
        "Key Tab A M Next (AcceptsFocus) Focus\n"
        "Key q A 4 Close\n"
        "Key F4 A M Close\n"
        "Key q A 4S Quit\n"
    )
    _atomic_write_text(spec.work_dir / "fvwm.conf", body, mode=_CONFIG_MODE)


def _write_fluxbox(
    spec: X11SessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
) -> None:
    """Write `fluxbox/{keys,overlay,apps,init}` into `spec.work_dir`.

    Args:
        spec: Validated X11 session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
    """
    p = palette
    fb_dir = _ensure_private_dir(spec.work_dir / "fluxbox")
    keys = (
        f"Mod4 Return :Exec {shlex.quote(str(paths.term))}\n"
        f"Control Mod1 t :Exec {shlex.quote(str(paths.term))}\n"
        f"Mod4 b :Exec {shlex.quote(str(paths.browser))}\n"
        f"Mod4 e :Exec {shlex.quote(str(paths.emacs))}\n"
        f"Mod4 f :Exec {shlex.quote(str(paths.files))}\n"
        "Mod4 m :Maximize\n"
        "Mod1 Tab :NextWindow\n"
        "Mod4 Tab :NextWindow\n"
        "Mod4 q :Close\n"
        "Mod1 F4 :Close\n"
        "Mod4 Shift q :Exit\n"
    )
    overlay = (
        "background: solid\n"
        f"background.color: {p.root}\n"
        "window.borderWidth: 2\n"
        f"window.borderColor: {p.border}\n"
        f"window.title.focus.color: {p.panel}\n"
        f"window.title.unfocus.color: {p.bg}\n"
        f"window.label.focus.textColor: {p.fg}\n"
        f"window.label.unfocus.textColor: {p.muted}\n"
        f"window.frame.focusColor: {p.accent}\n"
        f"window.frame.unfocusColor: {p.border}\n"
    )
    apps = (
        "[app] (name=wwm-bar)\n"
        "  [Sticky] {yes}\n"
        "  [Layer] {AboveDock}\n"
        "  [Deco] {NONE}\n"
        "  [Position] (UPPERLEFT) {0 0}\n"
        "[end]\n"
        "[app] (class=wwm-bar)\n"
        "  [Sticky] {yes}\n"
        "  [Layer] {AboveDock}\n"
        "  [Deco] {NONE}\n"
        "  [Position] (UPPERLEFT) {0 0}\n"
        "[end]\n"
    )
    init = (
        "session.screen0.workspaces: 1\n"
        "session.screen0.toolbar.visible: false\n"
        "session.screen0.struts: 0,0,32,0\n"
        f"session.keyFile: {fb_dir / 'keys'}\n"
        f"session.styleOverlay: {fb_dir / 'overlay'}\n"
        f"session.appsFile: {fb_dir / 'apps'}\n"
    )
    _atomic_write_text(fb_dir / "keys", keys, mode=_CONFIG_MODE)
    _atomic_write_text(fb_dir / "overlay", overlay, mode=_CONFIG_MODE)
    _atomic_write_text(fb_dir / "apps", apps, mode=_CONFIG_MODE)
    _atomic_write_text(fb_dir / "init", init, mode=_CONFIG_MODE)


def _write_icewm(
    spec: X11SessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
) -> None:
    """Write `icewm/{preferences,keys,winoptions}` into `spec.work_dir`.

    Args:
        spec: Validated X11 session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
    """
    p = palette
    ice_dir = _ensure_private_dir(spec.work_dir / "icewm")
    prefs = (
        'WorkspaceNames=" 1 "\n'
        "ShowTaskBar=0\n"
        "BorderSizeX=2\n"
        "BorderSizeY=2\n"
        f'DesktopBackgroundColor="{p.root}"\n'
        f'ColorActiveTitleBar="{p.panel}"\n'
        f'ColorNormalTitleBar="{p.bg}"\n'
        f'ColorActiveTitleBarText="{p.fg}"\n'
        f'ColorNormalTitleBarText="{p.muted}"\n'
        f'ColorActiveBorder="{p.accent}"\n'
        f'ColorNormalBorder="{p.border}"\n'
    )
    keys = (
        f'key "Super+Return" {shlex.quote(str(paths.term))}\n'
        f'key "Ctrl+Alt+t" {shlex.quote(str(paths.term))}\n'
        f'key "Super+b" {shlex.quote(str(paths.browser))}\n'
        f'key "Super+e" {shlex.quote(str(paths.emacs))}\n'
        f'key "Super+f" {shlex.quote(str(paths.files))}\n'
    )
    winoptions = (
        "wwm-bar.ignoreTaskBar: 1\n"
        "wwm-bar.dTitleBar: 0\n"
        "wwm-bar.dBorder: 0\n"
        "wwm-bar.allWorkspaces: 1\n"
    )
    _atomic_write_text(ice_dir / "preferences", prefs, mode=_CONFIG_MODE)
    _atomic_write_text(ice_dir / "keys", keys, mode=_CONFIG_MODE)
    _atomic_write_text(ice_dir / "winoptions", winoptions, mode=_CONFIG_MODE)


def _write_jwm(
    spec: X11SessionSpec,
    palette: DesktopPalette,
    paths: _SharedPaths,
    ui_font: str,
) -> None:
    """Write `jwm.xml` into `spec.work_dir`.

    Args:
        spec: Validated X11 session specification.
        palette: Active color token set.
        paths: Staged workspace script paths.
        ui_font: Validated single-line UI font family name.
    """
    p = palette
    xf = _xml_text(f"{ui_font}-10:bold", field="ui_font")
    x_term = _xml_text(str(paths.term), field="term_script")
    x_browser = _xml_text(str(paths.browser), field="browser_script")
    x_emacs = _xml_text(str(paths.emacs), field="emacs_script")
    x_files = _xml_text(str(paths.files), field="files_script")
    body = (
        '<?xml version="1.0"?>\n'
        "<JWM>\n"
        '  <Desktops width="1" height="1">\n'
        f'    <Background type="solid">{p.root}</Background>\n'
        "  </Desktops>\n"
        "  <WindowStyle>\n"
        f"    <Font>{xf}</Font>\n"
        "    <Width>2</Width>\n"
        "    <Height>22</Height>\n"
        f"    <Foreground>{p.muted}</Foreground>\n"
        f"    <Background>{p.bg}</Background>\n"
        f"    <Outline>{p.border}</Outline>\n"
        "    <Active>\n"
        f"      <Foreground>{p.fg}</Foreground>\n"
        f"      <Background>{p.panel}</Background>\n"
        f"      <Outline>{p.accent}</Outline>\n"
        "    </Active>\n"
        "  </WindowStyle>\n"
        "  <Group>\n"
        "    <Name>wwm-bar</Name>\n"
        "    <Option>nolist</Option>\n"
        "    <Option>noborder</Option>\n"
        "    <Option>notitle</Option>\n"
        "    <Option>sticky</Option>\n"
        "    <Option>layer:above</Option>\n"
        "  </Group>\n"
        f'  <Key mask="4" key="Return">exec:{x_term}</Key>\n'
        f'  <Key mask="CA" key="t">exec:{x_term}</Key>\n'
        f'  <Key mask="4" key="b">exec:{x_browser}</Key>\n'
        f'  <Key mask="4" key="e">exec:{x_emacs}</Key>\n'
        f'  <Key mask="4" key="f">exec:{x_files}</Key>\n'
        '  <Key mask="4" key="m">maximize</Key>\n'
        '  <Key mask="A" key="Tab">next</Key>\n'
        '  <Key mask="4" key="Tab">next</Key>\n'
        '  <Key mask="4" key="q">close</Key>\n'
        '  <Key mask="A" key="F4">close</Key>\n'
        '  <Key mask="4S" key="q">exit</Key>\n'
        "</JWM>\n"
    )
    _atomic_write_text(spec.work_dir / "jwm.xml", body, mode=_CONFIG_MODE)


def _write_pekwm(spec: X11SessionSpec, paths: _SharedPaths) -> None:
    """Write `pekwm/{config,keys,autoproperties}` into `spec.work_dir`.

    Args:
        spec: Validated X11 session specification.
        paths: Staged workspace script paths.
    """
    pekwm_dir = _ensure_private_dir(spec.work_dir / "pekwm")
    q_keys = _quote_conf_string(str(pekwm_dir / "keys"), field="pekwm_keys")
    q_auto = _quote_conf_string(str(pekwm_dir / "autoproperties"), field="pekwm_autoproperties")
    cfg = (
        "Files {\n"
        f"    Keys = {q_keys}\n"
        f"    AutoProps = {q_auto}\n"
        "}\n"
        "Screen {\n"
        '    Workspaces = "1"\n'
        '    EdgeSize = "2"\n'
        '    EdgeIndent = "True"\n'
        "}\n"
    )
    a_term = _quote_conf_string(f"Exec {shlex.quote(str(paths.term))}", field="term_script")
    a_browser = _quote_conf_string(f"Exec {shlex.quote(str(paths.browser))}", field="browser_script")
    a_emacs = _quote_conf_string(f"Exec {shlex.quote(str(paths.emacs))}", field="emacs_script")
    a_files = _quote_conf_string(f"Exec {shlex.quote(str(paths.files))}", field="files_script")
    keys = (
        "Global {\n"
        f'    KeyPress = "Mod4 Return" {{ Actions = {a_term} }}\n'
        f'    KeyPress = "Ctrl Mod1 t" {{ Actions = {a_term} }}\n'
        f'    KeyPress = "Mod4 b" {{ Actions = {a_browser} }}\n'
        f'    KeyPress = "Mod4 e" {{ Actions = {a_emacs} }}\n'
        f'    KeyPress = "Mod4 f" {{ Actions = {a_files} }}\n'
        '    KeyPress = "Mod4 m" { Actions = "Toggle Maximized True True" }\n'
        '    KeyPress = "Mod1 Tab" { Actions = "NextFrame EndRaise" }\n'
        '    KeyPress = "Mod4 Tab" { Actions = "NextFrame EndRaise" }\n'
        '    KeyPress = "Mod4 q" { Actions = "Close" }\n'
        '    KeyPress = "Mod4 Shift q" { Actions = "Exit" }\n'
        "}\n"
    )
    autoprops = (
        'Property = "wwm-bar,wwm-bar" {\n'
        '    Titlebar = "False";\n'
        '    Border = "False";\n'
        '    Sticky = "True";\n'
        '    Skip = "Taskbar FocusToggle";\n'
        '    Layer = "AboveDock";\n'
        "}\n"
    )
    _atomic_write_text(pekwm_dir / "config", cfg, mode=_CONFIG_MODE)
    _atomic_write_text(pekwm_dir / "keys", keys, mode=_CONFIG_MODE)
    _atomic_write_text(pekwm_dir / "autoproperties", autoprops, mode=_CONFIG_MODE)


def stage_x11_session(spec: X11SessionSpec) -> Path:
    """Write all runtime files and Openbox `themerc` for a standalone X11 WM session.

    Args:
        spec: X11 session specification.

    Returns:
        Path to `spec.work_dir`.

    Raises:
        ValueError: When `spec.target_wm` is unsupported or any field contains
            disallowed control characters or invalid terminal syntax.
    """
    wm = spec.target_wm
    if wm not in SESSION_X11_WMS:
        raise ValueError(f"Gerenciador X11 não suportado: {wm!r}")

    _single_line(str(spec.work_dir), field="work_dir")
    ui_font = _single_line(spec.ui_font, field="ui_font") or "JetBrainsMono Nerd Font"
    dsk_dir = _single_line(spec.dsk_dir, field="dsk_dir")
    python_bin = _single_line(spec.python_bin, field="python_bin")
    home = _single_line(spec.home, field="home")
    raw_term = _single_line(spec.wm_term, field="wm_term")
    term_cmd = _quote_term_command(raw_term, fallback="xterm")
    scheme = normalize_scheme(spec.scheme)
    palette = get_palette(scheme)

    if home:
        theme_dir = Path(home) / ".local" / "share" / "themes" / _OPENBOX_THEME_NAME / "openbox-3"
        theme_dir.mkdir(parents=True, exist_ok=True)
        _atomic_write_text(
            theme_dir / "themerc",
            render_openbox_themerc(palette, border_width=2),
            mode=_CONFIG_MODE,
        )

    _ensure_private_dir(spec.work_dir)
    paths = _write_shared_scripts(spec.work_dir, palette, term_cmd, emacs_wayland=False)
    _write_x11_menu(palette, term_cmd, paths)

    if spec.enable_bar:
        _atomic_write_text(paths.bar_script, _render_bar_script(dsk_dir), mode=_EXEC_MODE)
        _atomic_write_text(
            paths.bar_launcher,
            _render_bar_launcher("x11", paths, ui_font, scheme, wm, python_bin),
            mode=_EXEC_MODE,
        )

    if wm == "openbox":
        _write_openbox(spec, paths, ui_font, raw_term)
    elif wm == "cwm":
        _write_cwm(spec, palette, paths, ui_font)
    elif wm in ("fvwm3", "fvwm"):
        _write_fvwm(spec, palette, paths, ui_font)
    elif wm == "fluxbox":
        _write_fluxbox(spec, palette, paths)
    elif wm == "icewm":
        _write_icewm(spec, palette, paths)
    elif wm == "jwm":
        _write_jwm(spec, palette, paths, ui_font)
    elif wm == "pekwm":
        _write_pekwm(spec, paths)
    return spec.work_dir
