# ----------------------------------------------------------------
# Module: Internal CLI Dispatcher for Desktop Shell Wrappers
# ----------------------------------------------------------------
"""Subcommand entrypoint bridging thin `library/desktop/*.sh` wrappers to `_desktop`."""

from __future__ import annotations

__lazy_modules__ = [
    "_desktop.apps",
    "_desktop.device",
    "_desktop.kiosk",
    "_desktop.session",
    "_desktop.theme",
    "argparse",
]

import argparse
import os
import sys

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(newline="\n")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(newline="\n")
from pathlib import Path
from typing import NoReturn

import _compat

from . import apps, device, kiosk, session, theme


class _KioskArgumentParser(argparse.ArgumentParser):
    """ArgumentParser variant that converts CLI usage errors into `ValueError`."""

    def error(self, message: str) -> NoReturn:
        """Raise `ValueError` instead of terminating the interpreter.

        Args:
            message: Diagnostic error text produced by `argparse`.

        Raises:
            ValueError: Always raised with MESSAGE.
        """
        raise ValueError(message)


def _strip_sep(args: list[str]) -> list[str]:
    """Remove a single leading `"--"` separator from ARGS when present.

    Args:
        args: Raw argument slice following group and subcommand tokens.

    Returns:
        Argument list without the leading `"--"`.
    """
    if args and args[0] == "--":
        return args[1:]
    return args


def _arg(args: list[str], index: int, default: str = "") -> str:
    """Return `args[index]` when in range, otherwise DEFAULT.

    Args:
        args: Positional argument list.
        index: Zero-based index.
        default: Fallback string when out of bounds.

    Returns:
        Selected argument string or DEFAULT.
    """
    return args[index] if index < len(args) else default


def _emit_line(value: str) -> int:
    """Write VALUE followed by a newline to stdout when non-empty.

    Args:
        value: Output string.

    Returns:
        Exit code `0`.
    """
    if value:
        sys.stdout.write(f"{value}\n")
    return 0


def _emit_lines(values: list[str]) -> int:
    """Write each item of VALUES on its own line to stdout.

    Args:
        values: Ordered list of output strings.

    Returns:
        Exit code `0`.
    """
    for value in values:
        sys.stdout.write(f"{value}\n")
    return 0


def _fail(message: str, code: int = 1) -> int:
    """Write MESSAGE to stderr and return CODE.

    Args:
        message: Error description.
        code: Non-zero process exit status.

    Returns:
        CODE.
    """
    if message:
        sys.stderr.write(f"{message}\n")
    return code


def _read_optional_snippet(path_str: str) -> str:
    """Read a UTF-8 snippet file when PATH_STR is non-empty and exists.

    Args:
        path_str: Optional path to a generated shell snippet file.

    Returns:
        File contents, or `""` when PATH_STR is empty or absent.
    """
    if not path_str:
        return ""
    candidate = Path(path_str)
    if not candidate.is_file():
        return ""
    return candidate.read_text(encoding="utf-8", errors="replace")


def _dispatch_theme(subcmd: str, args: list[str]) -> int:
    """Dispatch `theme` subcommands.

    Args:
        subcmd: Subcommand name (`strip`, `upsert`, or `propagate`).
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "strip":
        target = _arg(args, 0)
        var_name = _arg(args, 1)
        if not target or not var_name:
            return _fail("Uso: theme strip -- <arquivo> <variavel>")
        theme.strip_env_var_from_file(target, var_name)
        return 0
    if subcmd == "upsert":
        target = _arg(args, 0)
        var_name = _arg(args, 1)
        if not target or not var_name:
            return _fail("Uso: theme upsert -- <arquivo> <variavel> <valor>")
        theme.upsert_export_in_file(target, var_name, _arg(args, 2))
        return 0
    if subcmd == "propagate":
        home = _arg(args, 0, os.environ.get("HOME", ""))
        xdg_cfg = _arg(args, 1, os.environ.get("XDG_CONFIG_HOME", ""))
        qt_platform = _arg(args, 2)
        vcl_plugin = _arg(args, 3, theme.DEFAULT_VCL_PLUGIN)
        touched = theme.propagate_theme_files(home, xdg_cfg or None, qt_platform, vcl_plugin)
        return _emit_lines(touched)
    return _fail(f"Subcomando theme desconhecido: {subcmd}")


def _dispatch_apps(subcmd: str, args: list[str]) -> int:
    """Dispatch `apps` subcommands.

    Args:
        subcmd: Subcommand name (`classify`, `native-opener`, or `plan`).
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    inside_emacs = bool(os.environ.get("INSIDE_EMACS", ""))
    if subcmd == "classify":
        return _emit_lines(apps.route_open_targets(args, inside_emacs=inside_emacs))
    if subcmd == "native-opener":
        os_name = _arg(args, 0)
        avail = _arg(args, 1).split()
        return _emit_line(apps.select_native_opener(os_name, avail))
    if subcmd == "plan":
        if len(args) < 2:
            return _fail("Uso: apps plan -- <os> <bins> [alvos...]")
        os_name = args[0]
        avail = args[1].split()
        targets = args[2:]
        opener = apps.select_native_opener(os_name, avail) or "none"
        routes = apps.route_open_targets(targets, inside_emacs=inside_emacs)
        return _emit_lines([opener, *routes])
    return _fail(f"Subcomando apps desconhecido: {subcmd}")


def _dispatch_device(subcmd: str, args: list[str]) -> int:
    """Dispatch `device` subcommands.

    Setting `_DSK_NO_SYSTEM_ROOTS=1` disables scanning `/var/run/user`,
    `/run/user`, and `/tmp` in `find-desktop` and `find-kde-dir`.

    Args:
        subcmd: Subcommand name.
        args: Positional arguments after `--`.

    Returns:
        Process exit status.
    """
    include_system_roots = os.environ.get("_DSK_NO_SYSTEM_ROOTS", "") != "1"
    if subcmd == "resolve-key":
        resolved = device.resolve_vault_ssh_key(_arg(args, 0), _arg(args, 1), os.environ)
        if not resolved:
            return 1
        return _emit_line(resolved)
    if subcmd == "find-desktop":
        found = device.find_desktop_device(
            os.environ.get("XDG_RUNTIME_DIR", ""),
            os.environ.get("HOME", ""),
            _arg(args, 0),
            include_system_roots=include_system_roots,
        )
        return _emit_line(found)
    if subcmd == "parse-kde-id":
        dev_id = device.parse_kdeconnect_device_id(_arg(args, 0), _arg(args, 1), _arg(args, 2))
        return _emit_line(dev_id)
    if subcmd == "kde-mounts":
        return _emit_lines(device.find_kdeconnect_mounts(sys.stdin.read()))
    if subcmd == "find-kde-dir":
        found = device.find_kdeconnect_mount_dir(
            os.environ.get("XDG_RUNTIME_DIR", ""),
            _arg(args, 0),
            _arg(args, 1),
            include_system_roots=include_system_roots,
        )
        return _emit_line(found)
    if subcmd == "is-mounted":
        raw = sys.stdin.read()
        target, _, mount_output = raw.partition("\n")
        return 0 if device.is_mount_point(target, mount_output) else 1
    if subcmd == "adb-connected":
        return 0 if device.has_connected_adb_device(sys.stdin.read()) else 1
    return _fail(f"Subcomando device desconhecido: {subcmd}")


def _parse_render_wayland(args: list[str]) -> kiosk.WaylandKioskSpec:
    """Parse CLI flags for `kiosk render-wayland` into a `WaylandKioskSpec`.

    Args:
        args: Argument tokens following `kiosk render-wayland`.

    Returns:
        Populated `WaylandKioskSpec`.
    """
    parser = _KioskArgumentParser(prog="kiosk render-wayland", add_help=False, allow_abbrev=False)
    parser.add_argument("--work-dir", required=True)
    parser.add_argument("--wm", required=True)
    parser.add_argument("--app", default="foot")
    parser.add_argument("--is-terminal", action="store_true")
    parser.add_argument("--has-xwayland", action="store_true")
    parser.add_argument("--scheme", default="dark")
    parser.add_argument("--ui-font", default="JetBrainsMono Nerd Font")
    parser.add_argument("--cursor-theme", default="Adwaita")
    parser.add_argument("--cursor-size", default="24")
    parser.add_argument("--shell-bin", default=os.environ.get("SHELL", "") or "sh")
    parser.add_argument("--dsk-dir", default="")
    parser.add_argument("--python-bin", default=sys.executable or "python3")
    parser.add_argument("--home", default=os.environ.get("HOME", ""))
    parser.add_argument("--xdg-config-home", default=os.environ.get("XDG_CONFIG_HOME", ""))
    parser.add_argument("--xdg-data-home", default=os.environ.get("XDG_DATA_HOME", ""))
    parser.add_argument("--profile-repo-dir", default=os.environ.get("PROFILE_REPO_DIR", ""))
    parser.add_argument("app_args", nargs="*")
    ns = parser.parse_args(args)
    return kiosk.WaylandKioskSpec(
        work_dir=Path(ns.work_dir),
        target_wm=ns.wm,
        app=ns.app or "foot",
        app_args=tuple(ns.app_args),
        is_terminal=bool(ns.is_terminal),
        has_xwayland=bool(ns.has_xwayland),
        scheme=ns.scheme,
        ui_font=ns.ui_font or "JetBrainsMono Nerd Font",
        cursor_theme=ns.cursor_theme or "Adwaita",
        cursor_size=ns.cursor_size or "24",
        shell_bin=ns.shell_bin or "sh",
        dsk_dir=ns.dsk_dir,
        python_bin=ns.python_bin or sys.executable or "python3",
        home=ns.home,
        xdg_config_home=ns.xdg_config_home,
        xdg_data_home=ns.xdg_data_home,
        profile_repo_dir=ns.profile_repo_dir,
    )


def _parse_render_x11(args: list[str]) -> kiosk.X11KioskSpec:
    """Parse CLI flags for `kiosk render-x11` into an `X11KioskSpec`.

    Args:
        args: Argument tokens following `kiosk render-x11`.

    Returns:
        Populated `X11KioskSpec`.
    """
    parser = _KioskArgumentParser(prog="kiosk render-x11", add_help=False, allow_abbrev=False)
    parser.add_argument("--work-dir", required=True)
    parser.add_argument("--wm", default="")
    parser.add_argument("--is-terminal", action="store_true")
    parser.add_argument("--scheme", default="dark")
    parser.add_argument("--prefer-dark", default="1")
    parser.add_argument("--ui-font", default="JetBrainsMono Nerd Font")
    parser.add_argument("--gtk-theme", default="adw-gtk3-dark")
    parser.add_argument("--icon-theme", default="Adwaita")
    parser.add_argument("--cursor-theme", default="Adwaita")
    parser.add_argument("--cursor-size", default="24")
    parser.add_argument("--xcursor-path", default="")
    parser.add_argument("--xdg-current-desktop", default="GNOME")
    parser.add_argument("--desktop-session", default="gnome")
    parser.add_argument("--adw-color-scheme", default="prefer-dark")
    parser.add_argument("--shell-bin", default=os.environ.get("SHELL", "") or "sh")
    parser.add_argument("--log-dir", default="")
    parser.add_argument("--persistent-log", default="")
    parser.add_argument("--picom-cfg", default="")
    parser.add_argument("--dsk-dir", default="")
    parser.add_argument("--python-bin", default=sys.executable or "python3")
    parser.add_argument("--home", default=os.environ.get("HOME", ""))
    parser.add_argument("--xdg-data-home", default=os.environ.get("XDG_DATA_HOME", ""))
    parser.add_argument("--root-pixmap-file", default="")
    parser.add_argument("--compositor-file", default="")
    parser.add_argument("--gtk3", choices=("auto", "yes", "no"), default="auto")
    ns = parser.parse_args(args)
    return kiosk.X11KioskSpec(
        work_dir=Path(ns.work_dir),
        target_wm=ns.wm,
        is_terminal=bool(ns.is_terminal),
        scheme=ns.scheme,
        prefer_dark=ns.prefer_dark or "1",
        ui_font=ns.ui_font or "JetBrainsMono Nerd Font",
        gtk_theme=ns.gtk_theme or "adw-gtk3-dark",
        icon_theme=ns.icon_theme or "Adwaita",
        cursor_theme=ns.cursor_theme or "Adwaita",
        cursor_size=ns.cursor_size or "24",
        xcursor_path=ns.xcursor_path,
        xdg_current_desktop=ns.xdg_current_desktop or "GNOME",
        desktop_session=ns.desktop_session or "gnome",
        adw_color_scheme=ns.adw_color_scheme or "prefer-dark",
        shell_bin=ns.shell_bin or "sh",
        log_dir=ns.log_dir,
        persistent_log=ns.persistent_log,
        picom_cfg=ns.picom_cfg,
        dsk_dir=ns.dsk_dir,
        python_bin=ns.python_bin or sys.executable or "python3",
        home=ns.home,
        xdg_data_home=ns.xdg_data_home,
        root_pixmap_block=_read_optional_snippet(ns.root_pixmap_file),
        compositor_block=_read_optional_snippet(ns.compositor_file),
        enable_tabbar=kiosk.has_gtk3(ns.gtk3),
    )


def _dispatch_kiosk(subcmd: str, args: list[str]) -> int:
    """Dispatch `kiosk` subcommands (`mkdtemp`, `render-wayland`, `render-x11`).

    Args:
        subcmd: Subcommand name.
        args: Positional or flag arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "mkdtemp":
        run_dir = _arg(args, 0, os.environ.get("XDG_RUNTIME_DIR", ""))
        return _emit_line(str(kiosk.create_private_work_dir(run_dir)))
    if subcmd == "render-wayland":
        kiosk.stage_wayland_kiosk(_parse_render_wayland(args))
        return 0
    if subcmd == "render-x11":
        kiosk.stage_x11_kiosk(_parse_render_x11(args))
        return 0
    return _fail(f"Subcomando kiosk desconhecido: {subcmd}")


def _parse_session_wayland(args: list[str]) -> session.WaylandSessionSpec:
    """Parse CLI flags for `session render-wayland` into a `WaylandSessionSpec`.

    Args:
        args: Argument tokens following `session render-wayland`.

    Returns:
        Populated `WaylandSessionSpec`.
    """
    parser = _KioskArgumentParser(prog="session render-wayland", add_help=False, allow_abbrev=False)
    parser.add_argument("--work-dir", required=True)
    parser.add_argument("--wm", required=True)
    parser.add_argument("--scheme", default="dark")
    parser.add_argument("--ui-font", default="JetBrainsMono Nerd Font")
    parser.add_argument("--cursor-theme", default="Adwaita")
    parser.add_argument("--cursor-size", default="24")
    parser.add_argument("--wm-term", default="foot -o dpi-aware=no")
    parser.add_argument("--log-dir", default="")
    parser.add_argument("--dsk-dir", default="")
    parser.add_argument("--python-bin", default=sys.executable or "python3")
    parser.add_argument("--has-xwayland", action="store_true")
    parser.add_argument("--has-swaybg", action="store_true")
    parser.add_argument("--gtk3", choices=("auto", "yes", "no"), default="auto")
    ns = parser.parse_args(args)
    return session.WaylandSessionSpec(
        work_dir=Path(ns.work_dir),
        target_wm=ns.wm,
        scheme=ns.scheme,
        ui_font=ns.ui_font or "JetBrainsMono Nerd Font",
        cursor_theme=ns.cursor_theme or "Adwaita",
        cursor_size=ns.cursor_size or "24",
        wm_term=ns.wm_term or "foot -o dpi-aware=no",
        log_dir=ns.log_dir,
        dsk_dir=ns.dsk_dir,
        python_bin=ns.python_bin or sys.executable or "python3",
        has_xwayland=bool(ns.has_xwayland),
        has_swaybg=bool(ns.has_swaybg),
        enable_bar=kiosk.has_gtk3(ns.gtk3),
    )


def _parse_session_x11(args: list[str]) -> session.X11SessionSpec:
    """Parse CLI flags for `session render-x11` into an `X11SessionSpec`.

    Args:
        args: Argument tokens following `session render-x11`.

    Returns:
        Populated `X11SessionSpec`.
    """
    parser = _KioskArgumentParser(prog="session render-x11", add_help=False, allow_abbrev=False)
    parser.add_argument("--work-dir", required=True)
    parser.add_argument("--wm", required=True)
    parser.add_argument("--scheme", default="dark")
    parser.add_argument("--ui-font", default="JetBrainsMono Nerd Font")
    parser.add_argument("--wm-term", default="xterm")
    parser.add_argument("--dsk-dir", default="")
    parser.add_argument("--python-bin", default=sys.executable or "python3")
    parser.add_argument("--home", default=os.environ.get("HOME", ""))
    parser.add_argument("--gtk3", choices=("auto", "yes", "no"), default="auto")
    ns = parser.parse_args(args)
    return session.X11SessionSpec(
        work_dir=Path(ns.work_dir),
        target_wm=ns.wm,
        scheme=ns.scheme,
        ui_font=ns.ui_font or "JetBrainsMono Nerd Font",
        wm_term=ns.wm_term or "xterm",
        dsk_dir=ns.dsk_dir,
        python_bin=ns.python_bin or sys.executable or "python3",
        home=ns.home,
        enable_bar=kiosk.has_gtk3(ns.gtk3),
    )


def _dispatch_session(subcmd: str, args: list[str]) -> int:
    """Dispatch `session` subcommands (`mkdtemp`, `render-wayland`, `render-x11`).

    Args:
        subcmd: Subcommand name.
        args: Positional or flag arguments after `--`.

    Returns:
        Process exit status.
    """
    if subcmd == "mkdtemp":
        run_dir = _arg(args, 0, os.environ.get("XDG_RUNTIME_DIR", ""))
        prefix = _arg(args, 1, "wwm-session-")
        return _emit_line(str(session.create_private_work_dir(run_dir, prefix)))
    if subcmd == "render-wayland":
        session.stage_wayland_session(_parse_session_wayland(args))
        return 0
    if subcmd == "render-x11":
        session.stage_x11_session(_parse_session_x11(args))
        return 0
    return _fail(f"Subcomando session desconhecido: {subcmd}")


def main(argv: list[str] | None = None) -> int:
    """Run the `_desktop.cli` dispatcher with ARGV.

    Args:
        argv: Optional argument list excluding the program name; defaults to
            `sys.argv[1:]`.

    Returns:
        Process exit code (`0` on success, non-zero on error).
    """
    _compat.configure_utf8_stdio((sys.stdin, sys.stdout, sys.stderr))
    tokens = list(sys.argv[1:] if argv is None else argv)
    if len(tokens) < 2:
        return _fail("Uso: python3 -m _desktop.cli <grupo> <subcomando> [-- args...]")
    group = tokens[0]
    subcmd = tokens[1]
    args = _strip_sep(tokens[2:])
    try:
        if group == "theme":
            return _dispatch_theme(subcmd, args)
        if group == "apps":
            return _dispatch_apps(subcmd, args)
        if group == "device":
            return _dispatch_device(subcmd, args)
        if group == "kiosk":
            return _dispatch_kiosk(subcmd, args)
        if group == "session":
            return _dispatch_session(subcmd, args)
        return _fail(f"Grupo desconhecido: {group}")
    except ValueError as exc:
        return _fail(str(exc), 1)
    except OSError as exc:
        return _fail(f"Erro de I/O: {exc}", 1)


if __name__ == "__main__":
    raise SystemExit(main())
