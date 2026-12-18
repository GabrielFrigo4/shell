# ----------------------------------------------------------------
# Module: Openbox & Labwc Application Menu XML Generator
# ----------------------------------------------------------------
"""Discover XDG desktop entries and render a categorized Openbox `menu.xml`."""

from __future__ import annotations

__lazy_modules__ = ["os", "re", "shlex", "shutil", "sys", "tempfile"]

import os
import re
import shlex
import shutil
import sys
import tempfile
from collections.abc import Callable, Sequence
from dataclasses import dataclass
from pathlib import Path

CategorySpec = tuple[str, str, frozenset[str]]

CATEGORIES: tuple[CategorySpec, ...] = (
    ("cat-editors", "Editors", frozenset({"TextEditor", "IDE"})),
    (
        "cat-dev",
        "Development",
        frozenset(
            {
                "Development",
                "Building",
                "Debugger",
                "RevisionControl",
                "Translation",
                "WebDevelopment",
            }
        ),
    ),
    (
        "cat-net",
        "Internet",
        frozenset(
            {
                "Network",
                "WebBrowser",
                "Email",
                "InstantMessaging",
                "Chat",
                "FileTransfer",
                "P2P",
                "RemoteAccess",
                "Feed",
            }
        ),
    ),
    (
        "cat-office",
        "Office",
        frozenset(
            {
                "Office",
                "WordProcessor",
                "Spreadsheet",
                "Presentation",
                "Database",
                "Publishing",
                "Viewer",
                "PDF",
                "Calendar",
                "ContactManagement",
            }
        ),
    ),
    (
        "cat-graphics",
        "Graphics",
        frozenset(
            {
                "Graphics",
                "2DGraphics",
                "3DGraphics",
                "VectorGraphics",
                "RasterGraphics",
                "Photography",
                "Scanning",
                "OCR",
            }
        ),
    ),
    (
        "cat-media",
        "Media Player",
        frozenset(
            {
                "AudioVideo",
                "Audio",
                "Video",
                "Player",
                "Recorder",
                "Midi",
                "Mixer",
                "Sequencer",
                "Tuner",
                "TV",
                "Music",
            }
        ),
    ),
    (
        "cat-tools",
        "Tools",
        frozenset(
            {
                "Utility",
                "Accessories",
                "Archiving",
                "Compression",
                "Calculator",
                "Clock",
                "FileTools",
                "TextTools",
                "Accessibility",
            }
        ),
    ),
    (
        "cat-sys",
        "System",
        frozenset(
            {
                "System",
                "Settings",
                "HardwareSettings",
                "DesktopSettings",
                "PackageManager",
                "TerminalEmulator",
                "FileManager",
                "Monitor",
                "Security",
            }
        ),
    ),
)

_FIELD_CODE_RE = re.compile(r"%[a-zA-Z]")
_FLATPAK_MARKER_RE = re.compile(r"@@[uUfF]?\s*@@?")
_WHITESPACE_RE = re.compile(r"\s+")
_MAX_LABEL_LEN = 36


@dataclass(frozen=True, slots=True)
class MenuApp:
    """Single application entry placed into an Openbox menu submenu."""

    name: str
    command: str
    terminal: bool


@dataclass(frozen=True, slots=True)
class MenuShortcuts:
    """Pinned top-level commands for the generated Openbox root menu."""

    browser_cmd: str
    term_cmd: str
    files_cmd: str
    emacs_cmd: str
    wm_term: str = "xterm"


def default_application_dirs(
    home: str | None = None,
    xdg_data_home: str | None = None,
) -> list[Path]:
    """Return ordered, deduplicated XDG application directories to scan.

    Args:
        home: User home directory; defaults to `os.path.expanduser("~")`.
        xdg_data_home: Optional override for `XDG_DATA_HOME`.

    Returns:
        Ordered list of candidate `applications` directories.
    """
    resolved_home = Path(home) if home else Path(os.path.expanduser("~"))
    data_home_raw = (
        xdg_data_home
        if xdg_data_home is not None
        else os.environ.get("XDG_DATA_HOME", "")
    )
    data_home = Path(data_home_raw) if data_home_raw else resolved_home / ".local" / "share"
    candidates = [
        data_home / "applications",
        data_home / "flatpak" / "exports" / "share" / "applications",
        resolved_home / ".local" / "share" / "applications",
        resolved_home / ".local" / "share" / "flatpak" / "exports" / "share" / "applications",
        Path("/var/lib/flatpak/exports/share/applications"),
        Path("/usr/local/share/applications"),
        Path("/usr/share/applications"),
    ]
    result: list[Path] = []
    seen: set[str] = set()
    for path in candidates:
        key = str(path)
        if key not in seen:
            seen.add(key)
            result.append(path)
    return result


def xml_escape(value: str) -> str:
    """Escape XML special characters in VALUE for text nodes and attributes.

    Args:
        value: Raw text string.

    Returns:
        XML-escaped string with `&`, `<`, `>`, `"`, and `'` replaced.
    """
    return (
        value.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
        .replace("'", "&apos;")
    )


def strip_field_codes(exec_value: str) -> str:
    """Remove freedesktop `%x` and Flatpak `@@` placeholders from EXEC_VALUE.

    Args:
        exec_value: Raw `Exec=` line payload from a desktop entry.

    Returns:
        Normalized command string with placeholders stripped and spaces collapsed.
    """
    cleaned = _FIELD_CODE_RE.sub("", exec_value).strip()
    cleaned = _FLATPAK_MARKER_RE.sub("", cleaned).strip()
    return _WHITESPACE_RE.sub(" ", cleaned)


def extract_binary(command: str) -> str | None:
    """Extract the leading executable token from COMMAND, skipping `env` assignments.

    Args:
        command: Shell-like command string.

    Returns:
        First executable token, or `None` when COMMAND has none.
    """
    try:
        parts = shlex.split(command)
    except ValueError:
        parts = command.split()
    if not parts:
        return None
    idx = 0
    if parts[0] == "env":
        idx = 1
        while idx < len(parts) and ("=" in parts[idx] or parts[idx] == "--"):
            if parts[idx] == "--":
                idx += 1
                break
            idx += 1
    elif "=" in parts[0]:
        while idx < len(parts) and "=" in parts[idx]:
            idx += 1
    return parts[idx] if idx < len(parts) else None


def parse_desktop_entry(text: str) -> dict[str, str]:
    """Parse key/value pairs from the `[Desktop Entry]` group of TEXT.

    Args:
        text: Raw contents of a `.desktop` file.

    Returns:
        Mapping of first-seen keys within `[Desktop Entry]` to stripped values.
    """
    in_entry = False
    data: dict[str, str] = {}
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if line.startswith("["):
            in_entry = line == "[Desktop Entry]"
            continue
        if not in_entry or "=" not in line or line.startswith("#"):
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip()
        if key not in data:
            data[key] = val
    return data


def classify_category(categories_value: str) -> str:
    """Map a semicolon-delimited `Categories=` field to a canonical submenu ID.

    Args:
        categories_value: Raw `Categories=` string from a desktop entry.

    Returns:
        Matching category ID from `CATEGORIES`, defaulting to `"cat-sys"`.
    """
    app_cats = {token for token in categories_value.split(";") if token}
    for cat_id, _, cat_keys in CATEGORIES:
        if app_cats.intersection(cat_keys):
            return cat_id
    return "cat-sys"


def collect_applications(
    app_dirs: Sequence[Path],
    emacs_cmd: str,
    *,
    which: Callable[[str], str | None] = shutil.which,
) -> dict[str, list[MenuApp]]:
    """Scan APP_DIRS for visible runnable desktop entries grouped by category.

    Args:
        app_dirs: Ordered directories to inspect for `.desktop` files.
        emacs_cmd: Replacement command used for `emacsclient` entries.
        which: Executable lookup callable matching `shutil.which`.

    Returns:
        Dictionary mapping each category ID in `CATEGORIES` to sorted `MenuApp`
        instances.
    """
    cat_map: dict[str, list[MenuApp]] = {cat_id: [] for cat_id, _, _ in CATEGORIES}
    seen_files: set[str] = set()
    seen_names: set[str] = set()

    for directory in app_dirs:
        if not directory.is_dir():
            continue
        try:
            entries = sorted(os.listdir(directory))
        except OSError:
            continue
        for fname in entries:
            if not fname.endswith(".desktop") or fname in seen_files:
                continue
            seen_files.add(fname)
            fpath = directory / fname
            try:
                content = fpath.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            data = parse_desktop_entry(content)
            if data.get("Type") != "Application":
                continue
            if data.get("NoDisplay", "false").lower() == "true":
                continue
            if data.get("Hidden", "false").lower() == "true":
                continue
            name = data.get("Name", "").strip()
            exec_cmd = data.get("Exec", "")
            if not name or not exec_cmd:
                continue
            try_exec = data.get("TryExec", "")
            if try_exec and not which(try_exec):
                continue
            clean_exec = strip_field_codes(exec_cmd)
            target_bin = extract_binary(clean_exec)
            if not target_bin or not which(target_bin):
                continue
            if Path(target_bin).name == "emacsclient" or clean_exec.startswith("emacsclient"):
                clean_exec = emacs_cmd
            name_key = name.lower()
            if name_key in seen_names:
                continue
            seen_names.add(name_key)
            cat_id = classify_category(data.get("Categories", ""))
            terminal = data.get("Terminal", "false").lower() == "true"
            cat_map[cat_id].append(MenuApp(name=name, command=clean_exec, terminal=terminal))

    for apps in cat_map.values():
        apps.sort(key=lambda item: item.name.lower())
    return cat_map


def _wrap_shell_command(raw_cmd: str, wm_term: str, *, terminal: bool) -> str:
    """Wrap RAW_CMD in `sh -c '...'`, optionally prefixed by WM_TERM.

    Args:
        raw_cmd: Command line to execute.
        wm_term: Terminal command prefix used when TERMINAL is `True`.
        terminal: Whether the application requires a terminal emulator.

    Returns:
        Wrapped command string ready for XML escaping.
    """
    escaped = raw_cmd.replace("'", "'\\''")
    if terminal:
        return f"{wm_term} -e sh -c '{escaped}'"
    return f"sh -c '{escaped}'"


def render_openbox_menu_xml(
    shortcuts: MenuShortcuts,
    cat_map: dict[str, list[MenuApp]],
) -> str:
    """Render an Openbox 3.4 `menu.xml` document for SHORTCUTS and CAT_MAP.

    Args:
        shortcuts: Pinned top-level commands and terminal wrapper.
        cat_map: Categorized applications returned by `collect_applications`.

    Returns:
        Complete LF-terminated UTF-8 XML document string.
    """
    lines = [
        '<?xml version="1.0" encoding="UTF-8"?>',
        '<openbox_menu xmlns="http://openbox.org/3.4/menu">',
        '  <menu id="root-menu" label="Universal Environment">',
        '    <item label="Web Browser">',
        f'      <action name="Execute"><command>{xml_escape(shortcuts.browser_cmd)}</command></action>',
        "    </item>",
        '    <item label="Terminal">',
        f'      <action name="Execute"><command>{xml_escape(shortcuts.term_cmd)}</command></action>',
        "    </item>",
        '    <item label="Files">',
        f'      <action name="Execute"><command>{xml_escape(shortcuts.files_cmd)}</command></action>',
        "    </item>",
        '    <item label="Emacs">',
        f'      <action name="Execute"><command>{xml_escape(shortcuts.emacs_cmd)}</command></action>',
        "    </item>",
        "    <separator/>",
    ]
    for cat_id, cat_title, _ in CATEGORIES:
        apps = cat_map.get(cat_id)
        if not apps:
            continue
        lines.append(f'    <menu id="{cat_id}" label="{cat_title}">')
        for app in apps:
            safe_name = xml_escape(app.name[:_MAX_LABEL_LEN])
            wrapped = _wrap_shell_command(app.command, shortcuts.wm_term, terminal=app.terminal)
            safe_cmd = xml_escape(wrapped)
            lines.append(
                f'      <item label="{safe_name}"><action name="Execute"><command>{safe_cmd}</command></action></item>'
            )
        lines.append("    </menu>")
    lines.extend(
        [
            "    <separator/>",
            '    <item label="Reconfigure">',
            '      <action name="Reconfigure"/>',
            "    </item>",
            '    <item label="Exit">',
            '      <action name="Exit"/>',
            "    </item>",
            "  </menu>",
            "</openbox_menu>",
        ]
    )
    return "\n".join(lines) + "\n"


def write_openbox_menu_xml(
    output_path: Path,
    shortcuts: MenuShortcuts,
    app_dirs: Sequence[Path] | None = None,
    *,
    which: Callable[[str], str | None] = shutil.which,
) -> Path:
    """Generate and atomically write the Openbox menu XML file to OUTPUT_PATH.

    Args:
        output_path: Destination file path for the generated XML.
        shortcuts: Pinned top-level commands and terminal prefix.
        app_dirs: Optional custom list of application directories.
        which: Executable lookup callable matching `shutil.which`.

    Returns:
        Resolved OUTPUT_PATH written on disk.
    """
    dirs = default_application_dirs() if app_dirs is None else list(app_dirs)
    cat_map = collect_applications(dirs, shortcuts.emacs_cmd, which=which)
    xml_text = render_openbox_menu_xml(shortcuts, cat_map)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=".openbox-menu-", dir=str(output_path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(xml_text)
        os.chmod(tmp_name, 0o644)
        os.replace(tmp_name, output_path)
    except OSError:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise
    return output_path


def main(argv: Sequence[str] | None = None) -> int:
    """Run the `openbox_menu` CLI entrypoint.

    Expects `<out_menu> <browser_cmd> <term_cmd> <files_cmd> <emacs_cmd> [wm_term]`.

    Args:
        argv: Optional positional arguments; defaults to `sys.argv[1:]`.

    Returns:
        `0` on success, `2` on missing positional arguments, `1` on I/O failure.
    """
    args = list(sys.argv[1:] if argv is None else argv)
    if len(args) < 5:
        return 2
    shortcuts = MenuShortcuts(
        browser_cmd=args[1],
        term_cmd=args[2],
        files_cmd=args[3],
        emacs_cmd=args[4],
        wm_term=args[5] if len(args) > 5 else "xterm",
    )
    try:
        write_openbox_menu_xml(Path(args[0]), shortcuts)
    except OSError:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
