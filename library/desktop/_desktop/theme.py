# ----------------------------------------------------------------
# Module: Atomic Desktop Theme Config Propagation
# ----------------------------------------------------------------
"""Safe, atomic editing of session theme environment files."""

from __future__ import annotations

__lazy_modules__ = ["re", "stat", "tempfile"]

import os
import re
import stat
import tempfile
from pathlib import Path

_IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
_BARE_ENVD_RE = re.compile(r"^[A-Za-z0-9_./:-]+$")
_DEFAULT_FILE_MODE = 0o644
_XPROFILE_MODE = 0o755
_XPROFILE_SHEBANG = "#!/usr/bin/env sh\n"

LEGACY_ENV_VARS: tuple[str, ...] = (
    "GTK_THEME",
    "GTK_APPLICATION_PREFER_DARK_THEME",
    "QT_STYLE_OVERRIDE",
)
DEFAULT_VCL_PLUGIN = "gtk3"


def validate_var_name(name: str) -> str:
    """Validate NAME as a POSIX shell environment variable identifier.

    Args:
        name: Candidate environment variable name.

    Returns:
        The validated variable name unchanged.

    Raises:
        ValueError: When NAME is empty or not a valid POSIX identifier.
    """
    if not _IDENT_RE.fullmatch(name):
        raise ValueError(f"Nome de variável de ambiente inválido: {name!r}")
    return name


def _validate_single_line(value: str) -> str:
    """Reject NUL bytes and line breaks in VALUE.

    Args:
        value: Candidate single-line environment value.

    Returns:
        VALUE unchanged when it contains no NUL, CR, or LF characters.

    Raises:
        ValueError: When VALUE contains NUL, CR, or LF.
    """
    if "\x00" in value or "\n" in value or "\r" in value:
        raise ValueError("Valor de variável de ambiente não pode conter quebras de linha ou NUL.")
    return value


def format_double_quoted(value: str) -> str:
    """Escape VALUE for literal placement inside POSIX double quotes.

    Args:
        value: Raw environment variable value.

    Returns:
        Escaped string safe inside `export VAR="..."` without expansion.

    Raises:
        ValueError: When VALUE contains NUL, CR, or LF.
    """
    _validate_single_line(value)
    return (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("$", "\\$")
        .replace("`", "\\`")
    )


def format_envd_value(value: str) -> str:
    """Format VALUE for a `systemd` `environment.d/*.conf` assignment line.

    Simple alphanumeric/path tokens stay unquoted; values containing spaces or
    shell metacharacters are double-quoted and escaped.

    Args:
        value: Raw environment variable value.

    Returns:
        Formatted value ready for `KEY=<formatted>`.

    Raises:
        ValueError: When VALUE contains NUL, CR, or LF.
    """
    _validate_single_line(value)
    if _BARE_ENVD_RE.fullmatch(value):
        return value
    return f'"{format_double_quoted(value)}"'


def _read_text_preserving_eol(path: Path) -> str:
    """Read PATH as UTF-8 with surrogateescape while keeping exact line endings.

    Args:
        path: Existing file path to read.

    Returns:
        Decoded file contents.
    """
    with path.open("r", encoding="utf-8", errors="surrogateescape", newline="") as fp:
        return fp.read()


def _atomic_write_text(path: Path, content: str, mode: int | None = None) -> None:
    """Write CONTENT to PATH atomically via a same-directory temporary file.

    Preserves the existing permission bits when PATH exists and MODE is `None`.

    Args:
        path: Destination file path.
        content: Text content written verbatim (LF preserved).
        mode: Optional POSIX file mode applied to the temporary file.
    """
    target_mode = mode
    if target_mode is None:
        try:
            target_mode = stat.S_IMODE(path.stat().st_mode)
        except OSError:
            target_mode = _DEFAULT_FILE_MODE

    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{path.name}.",
        suffix=".tmp",
        dir=str(path.parent),
    )
    try:
        with os.fdopen(fd, "w", encoding="utf-8", errors="surrogateescape", newline="") as fp:
            fp.write(content)
        try:
            os.chmod(tmp_name, target_mode)
        except OSError:
            pass
        os.replace(tmp_name, path)
    except BaseException:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def _strip_var_lines(lines: list[str], var_name: str) -> tuple[list[str], bool]:
    """Remove assignment and export lines targeting VAR_NAME from LINES.

    Args:
        lines: Original file lines including trailing newline characters.
        var_name: Validated environment variable identifier.

    Returns:
        Tuple of `(filtered_lines, changed)`.
    """
    pattern = re.compile(rf"^[ \t]*(?:export[ \t]+)?{re.escape(var_name)}=")
    kept = [line for line in lines if not pattern.match(line)]
    return kept, len(kept) != len(lines)


def _upsert_export_lines(
    lines: list[str],
    var_name: str,
    var_val: str,
) -> tuple[list[str], bool]:
    """Update or append `export VAR_NAME="VAR_VAL"` in LINES.

    Leaves files unchanged when a non-exported `VAR_NAME=` assignment already
    exists without a matching `export VAR_NAME=` line.

    Args:
        lines: Original file lines including trailing newline characters.
        var_name: Validated environment variable identifier.
        var_val: Raw environment variable value.

    Returns:
        Tuple of `(updated_lines, changed)`.
    """
    escaped = format_double_quoted(var_val)
    export_re = re.compile(rf"^[ \t]*export[ \t]+{re.escape(var_name)}=")
    assign_re = re.compile(rf"^[ \t]*{re.escape(var_name)}=")

    updated = list(lines)
    found_export = False
    changed = False
    for idx, line in enumerate(updated):
        if export_re.match(line):
            found_export = True
            nl = "\r\n" if line.endswith("\r\n") else "\n"
            replacement = f'export {var_name}="{escaped}"{nl}'
            if replacement != line:
                updated[idx] = replacement
                changed = True
    if found_export:
        return updated, changed

    if any(assign_re.match(line) for line in updated):
        return updated, False

    if updated and not updated[-1].endswith(("\n", "\r")):
        updated[-1] = f"{updated[-1]}\n"
    updated.append(f'export {var_name}="{escaped}"\n')
    return updated, True


def strip_env_var_from_file(target_file: str | os.PathLike[str], var_name: str) -> bool:
    """Remove `VAR_NAME=` and `export VAR_NAME=` lines from TARGET_FILE atomically.

    Args:
        target_file: Path to the shell configuration file.
        var_name: Environment variable identifier to remove.

    Returns:
        `True` when the file was modified, `False` when absent or unchanged.

    Raises:
        ValueError: When VAR_NAME is not a valid POSIX identifier.
    """
    validate_var_name(var_name)
    path = Path(target_file)
    if not path.is_file():
        return False
    lines = _read_text_preserving_eol(path).splitlines(keepends=True)
    kept, changed = _strip_var_lines(lines, var_name)
    if not changed:
        return False
    _atomic_write_text(path, "".join(kept))
    return True


def upsert_export_in_file(
    target_file: str | os.PathLike[str],
    var_name: str,
    var_val: str,
) -> bool:
    """Insert or update an `export VAR_NAME="..."` line in TARGET_FILE atomically.

    Args:
        target_file: Path to the shell configuration file.
        var_name: Environment variable identifier.
        var_val: Raw variable value (escaped for POSIX double quotes).

    Returns:
        `True` when the file was modified, `False` when absent or unchanged.

    Raises:
        ValueError: When VAR_NAME is invalid or VAR_VAL contains NUL/CR/LF.
    """
    validate_var_name(var_name)
    _validate_single_line(var_val)
    path = Path(target_file)
    if not path.is_file():
        return False
    lines = _read_text_preserving_eol(path).splitlines(keepends=True)
    updated, changed = _upsert_export_lines(lines, var_name, var_val)
    if not changed:
        return False
    _atomic_write_text(path, "".join(updated))
    return True


def _apply_rc_updates(path: Path, qt_platform: str, vcl_plugin: str) -> bool:
    """Strip legacy theme overrides and upsert Qt/VCL exports in PATH.

    Performs at most one atomic rewrite even when multiple entries change.

    Args:
        path: Existing shell startup file path.
        qt_platform: Value for `QT_QPA_PLATFORMTHEME`.
        vcl_plugin: Value for `SAL_USE_VCLPLUGIN`.

    Returns:
        `True` when PATH was rewritten, otherwise `False`.
    """
    lines = _read_text_preserving_eol(path).splitlines(keepends=True)
    changed = False
    for legacy_var in LEGACY_ENV_VARS:
        lines, did_strip = _strip_var_lines(lines, legacy_var)
        changed = changed or did_strip
    for var_name, var_val in (
        ("QT_QPA_PLATFORMTHEME", qt_platform),
        ("SAL_USE_VCLPLUGIN", vcl_plugin),
    ):
        lines, did_upsert = _upsert_export_lines(lines, var_name, var_val)
        changed = changed or did_upsert
    if not changed:
        return False
    _atomic_write_text(path, "".join(lines))
    return True


def propagate_theme_files(
    home: str | os.PathLike[str],
    xdg_config_home: str | os.PathLike[str] | None,
    qt_platform: str,
    vcl_plugin: str = DEFAULT_VCL_PLUGIN,
) -> list[str]:
    """Synchronize `environment.d/10-theme.conf`, `.xprofile`, `.profile`, and `.zshenv`.

    Removes legacy `environment.d/gtk-dark.conf`, creates `.xprofile` with mode
    `0755` when absent, strips stale `GTK_THEME`/`QT_STYLE_OVERRIDE` pinning,
    and updates `QT_QPA_PLATFORMTHEME` and `SAL_USE_VCLPLUGIN` atomically.

    Args:
        home: User home directory.
        xdg_config_home: Optional XDG config directory; defaults to `HOME/.config`.
        qt_platform: Target `QT_QPA_PLATFORMTHEME` identifier.
        vcl_plugin: Target `SAL_USE_VCLPLUGIN` value (defaults to `"gtk3"`).

    Returns:
        List of paths created or modified.

    Raises:
        ValueError: When HOME or QT_PLATFORM is empty or values contain NUL/CR/LF.
    """
    home_str = os.fspath(home)
    if not home_str:
        raise ValueError("Diretório HOME ausente para propagação de tema.")
    qt_clean = _validate_single_line(qt_platform).strip()
    if not qt_clean:
        raise ValueError("QT_QPA_PLATFORMTHEME ausente para propagação de tema.")
    vcl_clean = _validate_single_line(vcl_plugin).strip() or DEFAULT_VCL_PLUGIN

    home_path = Path(home_str)
    xdg_str = os.fspath(xdg_config_home) if xdg_config_home is not None else ""
    cfg_dir = Path(xdg_str) if xdg_str else home_path / ".config"
    env_dir = cfg_dir / "environment.d"
    env_dir.mkdir(parents=True, exist_ok=True)

    touched: list[str] = []
    legacy_conf = env_dir / "gtk-dark.conf"
    if legacy_conf.exists() or legacy_conf.is_symlink():
        legacy_conf.unlink(missing_ok=True)

    theme_conf = env_dir / "10-theme.conf"
    theme_content = (
        f"QT_QPA_PLATFORMTHEME={format_envd_value(qt_clean)}\n"
        f"SAL_USE_VCLPLUGIN={format_envd_value(vcl_clean)}\n"
    )
    existing_theme = _read_text_preserving_eol(theme_conf) if theme_conf.is_file() else None
    if existing_theme != theme_content:
        _atomic_write_text(theme_conf, theme_content)
        touched.append(str(theme_conf))

    xprofile = home_path / ".xprofile"
    if not xprofile.is_file():
        xprofile_content = (
            f"{_XPROFILE_SHEBANG}"
            f'export QT_QPA_PLATFORMTHEME="{format_double_quoted(qt_clean)}"\n'
            f'export SAL_USE_VCLPLUGIN="{format_double_quoted(vcl_clean)}"\n'
        )
        _atomic_write_text(xprofile, xprofile_content, mode=_XPROFILE_MODE)
        touched.append(str(xprofile))
    elif _apply_rc_updates(xprofile, qt_clean, vcl_clean):
        touched.append(str(xprofile))

    for rc_name in (".profile", ".zshenv"):
        rc_path = home_path / rc_name
        if rc_path.is_file() and _apply_rc_updates(rc_path, qt_clean, vcl_clean):
            touched.append(str(rc_path))

    return touched
