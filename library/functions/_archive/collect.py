# ----------------------------------------------------------------
# Module: Working-Tree Discovery & Path Filtering
# ----------------------------------------------------------------
"""Git-aware and fallback directory traversal with glob and target resolution."""

from __future__ import annotations

import fnmatch
import os
import shutil
import stat
import subprocess
from typing import TYPE_CHECKING

import _compat

if TYPE_CHECKING:
    from collections.abc import Mapping, Sequence

DEFAULT_IGNORED_DIRS: frozenset[str] = frozenset(
    {
        ".git",
        ".svn",
        ".hg",
        ".bzr",
        "_darcs",
        ".fossil-settings",
        "__pycache__",
        ".pytest_cache",
        ".mypy_cache",
        ".ruff_cache",
        ".tox",
        ".nox",
        ".cache",
        ".parcel-cache",
        ".eslintcache",
        "node_modules",
        ".venv",
        "venv",
        ".direnv",
        ".build",
        "CMakeFiles",
        ".cmake",
        ".gradle",
        ".next",
        ".nuxt",
        ".turbo",
        ".svelte-kit",
        ".angular",
        ".vite",
        ".output",
        "zig-cache",
        ".zig-cache",
        "zig-out",
        "DerivedData",
        ".dart_tool",
        ".eggs",
        ".vs",
    }
)

DEFAULT_IGNORED_FILE_PATTERNS: tuple[str, ...] = (
    ".git",
    ".DS_Store",
    "Thumbs.db",
    "Desktop.ini",
    "*.swp",
    "*.swo",
    "*~",
    "*.tmp",
    "*.bak",
    "*.orig",
    "*.rej",
    "*.o",
    "*.obj",
    "*.a",
    "*.lib",
    "*.so",
    "*.so.*",
    "*.dylib",
    "*.dll",
    "*.exe",
    "*.pdb",
    "*.ilk",
    "*.exp",
    "*.pyc",
    "*.pyo",
    "*.pyd",
    "*.class",
    "*.beam",
    "*.elc",
    "*.hi",
    "*.cmi",
    "*.cmo",
    "*.cmx",
    "*.rlib",
    "*.rmeta",
    "*.suo",
    "*.user",
    "*.core",
    "core.*",
)


def is_git_metadata(rel_path: str) -> bool:
    """Return whether REL_PATH points to or inside a `.git` entry.

    Args:
        rel_path: Forward-slash relative path.

    Returns:
        `True` when REL_PATH is `.git` or traverses a `.git` segment.
    """
    norm = rel_path.replace("\\", "/")
    return (
        norm == ".git"
        or norm.startswith(".git/")
        or norm.endswith("/.git")
        or "/.git/" in norm
    )


def _clean_pattern(pattern: str) -> str:
    """Normalize a user-supplied glob pattern to clean POSIX form.

    Args:
        pattern: Raw glob pattern.

    Returns:
        Trimmed pattern without leading `./` or trailing `/`.
    """
    clean = pattern.replace("\\", "/").strip()
    while clean.startswith("./"):
        clean = clean[2:]
    return clean.rstrip("/")


def matches_glob(rel_path: str, pattern: str) -> bool:
    """Match REL_PATH against PATTERN using shell-compatible segment rules.

    Args:
        rel_path: Relative file or directory path.
        pattern: Glob pattern.

    Returns:
        `True` when REL_PATH or its basename matches PATTERN.
    """
    clean = _clean_pattern(pattern)
    if not clean:
        return False
    norm = rel_path.replace("\\", "/")
    base = norm.rsplit("/", 1)[-1]
    return (
        fnmatch.fnmatchcase(norm, clean)
        or fnmatch.fnmatchcase(norm, f"{clean}/*")
        or fnmatch.fnmatchcase(norm, f"*/{clean}")
        or fnmatch.fnmatchcase(norm, f"*/{clean}/*")
        or fnmatch.fnmatchcase(base, clean)
    )


def matches_any(rel_path: str, patterns: Sequence[str]) -> bool:
    """Return whether REL_PATH matches at least one pattern in PATTERNS.

    Args:
        rel_path: Relative file or directory path.
        patterns: Glob patterns to evaluate.

    Returns:
        `True` if any pattern matches REL_PATH.
    """
    return any(matches_glob(rel_path, pat) for pat in patterns)


def _may_descend_for_include(dir_rel: str, include_patterns: Sequence[str]) -> bool:
    """Return whether an ignored directory should be traversed for INCLUDE_PATTERNS.

    Args:
        dir_rel: Relative path of the candidate directory.
        include_patterns: Explicit re-inclusion patterns.

    Returns:
        `True` when a pattern matches DIR_REL or targets a path nested under it.
    """
    if not include_patterns:
        return False
    prefix = f"{dir_rel}/"
    for raw in include_patterns:
        clean = _clean_pattern(raw)
        if not clean:
            continue
        if matches_glob(dir_rel, clean) or clean.startswith(prefix):
            return True
    return False


def is_default_ignored(rel_path: str) -> bool:
    """Return whether REL_PATH falls under built-in non-Git build-junk filters.

    Args:
        rel_path: Relative file path using `/` separators.

    Returns:
        `True` when REL_PATH should be excluded by default outside Git.
    """
    norm = rel_path.replace("\\", "/")
    parts = norm.split("/")
    for seg in parts[:-1]:
        if seg in DEFAULT_IGNORED_DIRS:
            return True
        if seg.endswith((".egg-info", ".dSYM")):
            return True
    base = parts[-1]
    return any(fnmatch.fnmatchcase(base, pat) for pat in DEFAULT_IGNORED_FILE_PATTERNS)


def _is_reparse_or_symlink(path: str) -> bool:
    """Return whether PATH is a symbolic link or Windows reparse point.

    Args:
        path: Filesystem path to inspect.

    Returns:
        `True` when PATH is a symlink or NTFS junction/reparse point.
    """
    if os.path.islink(path) or _compat.is_junction(path):
        return True
    if os.name == "nt":
        try:
            st = os.lstat(path)
            return bool(
                getattr(st, "st_file_attributes", 0)
                & getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0x400)
            )
        except OSError:
            return False
    return False


GIT_LOCAL_ENV_VARS: frozenset[str] = frozenset(
    {
        "GIT_ALTERNATE_OBJECT_DIRECTORIES",
        "GIT_COMMON_DIR",
        "GIT_CONFIG",
        "GIT_CONFIG_COUNT",
        "GIT_CONFIG_PARAMETERS",
        "GIT_DIR",
        "GIT_GRAFT_FILE",
        "GIT_IMPLICIT_WORK_TREE",
        "GIT_INDEX_FILE",
        "GIT_INTERNAL_SUPER_PREFIX",
        "GIT_NO_REPLACE_OBJECTS",
        "GIT_OBJECT_DIRECTORY",
        "GIT_PREFIX",
        "GIT_REPLACE_REF_BASE",
        "GIT_SHALLOW_FILE",
        "GIT_SUPER_PREFIX",
        "GIT_WORK_TREE",
    }
)

_GIT_CONFIG_ENV_PREFIXES: tuple[str, ...] = ("GIT_CONFIG_KEY_", "GIT_CONFIG_VALUE_")


def clean_git_env(base_env: Mapping[str, str] | None = None) -> dict[str, str]:
    """Return an environment copy without repository-local Git overrides.

    Prevents inherited variables such as ``GIT_DIR`` or ``GIT_WORK_TREE``
    from redirecting ``git -C`` probes away from the requested target directory.

    Args:
        base_env: Source environment mapping; defaults to ``os.environ``.

    Returns:
        Sanitized environment dictionary safe for targeted ``git -C`` calls.
    """
    source = os.environ if base_env is None else base_env
    return {
        key: value
        for key, value in source.items()
        if key not in GIT_LOCAL_ENV_VARS and not key.startswith(_GIT_CONFIG_ENV_PREFIXES)
    }


def _run_git_nul(git_bin: str, directory: str, args: Sequence[str]) -> list[str] | None:
    """Execute a Git command emitting NUL-delimited paths.

    Args:
        git_bin: Resolved path to the `git` executable.
        directory: Working directory passed to `git -C`.
        args: Additional Git subcommand arguments including `-z`.

    Returns:
        Decoded list of POSIX-normalized paths, or `None` on failure.
    """
    cmd = [git_bin, "-C", directory, "-c", "core.quotePath=false", *args]
    try:
        proc = subprocess.run(
            cmd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            env=clean_git_env(),
            check=False,
        )
    except OSError:
        return None
    if proc.returncode != 0:
        return None
    items: list[str] = []
    for raw in proc.stdout.split(b"\x00"):
        if not raw:
            continue
        items.append(os.fsdecode(raw).replace("\\", "/"))
    return items


def _is_git_worktree(git_bin: str, directory: str) -> bool:
    """Return whether DIRECTORY resides inside a Git working tree.

    Args:
        git_bin: Resolved path to the `git` executable.
        directory: Directory to probe.

    Returns:
        `True` when `git rev-parse --is-inside-work-tree` returns `true`.
    """
    try:
        proc = subprocess.run(
            [git_bin, "-C", directory, "rev-parse", "--is-inside-work-tree"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            env=clean_git_env(),
            check=False,
        )
    except OSError:
        return False
    return proc.returncode == 0 and proc.stdout.strip() == b"true"


def _emit_git_tree(
    git_bin: str,
    directory: str,
    prefix: str,
    include_private: bool,
    out: list[str],
) -> None:
    """Collect tracked and unignored files from DIRECTORY, recursing into nested repos.

    Args:
        git_bin: Resolved path to the `git` executable.
        directory: Git repository directory to inspect.
        prefix: Relative prefix prepended to emitted entries.
        include_private: When `True`, recurse into gitignored directories that
            contain a `.git` entry.
        out: Accumulator list receiving relative POSIX paths.
    """
    entries = _run_git_nul(
        git_bin, directory, ["ls-files", "--cached", "--others", "--exclude-standard", "-z"]
    )
    if entries is not None:
        for entry in entries:
            full = os.path.join(directory, *entry.split("/"))
            if os.path.islink(full) or os.path.isfile(full):
                out.append(f"{prefix}{entry}")
            elif os.path.isdir(full) and not _is_reparse_or_symlink(full):
                if os.path.exists(os.path.join(full, ".git")):
                    _emit_git_tree(git_bin, full, f"{prefix}{entry}/", include_private, out)

    if include_private:
        ignored = _run_git_nul(
            git_bin,
            directory,
            ["ls-files", "--others", "--ignored", "--exclude-standard", "--directory", "-z"],
        )
        if ignored is not None:
            for raw_dir in ignored:
                ign_dir = raw_dir.rstrip("/")
                if not ign_dir:
                    continue
                full = os.path.join(directory, *ign_dir.split("/"))
                if os.path.isdir(full) and not _is_reparse_or_symlink(full):
                    if os.path.exists(os.path.join(full, ".git")):
                        _emit_git_tree(
                            git_bin, full, f"{prefix}{ign_dir}/", include_private, out
                        )


def _walk_nongit_tree(
    directory: str,
    prefix: str,
    include_all: bool,
    include_private: bool,
    include_patterns: Sequence[str],
    git_bin: str | None,
    out: list[str],
) -> None:
    """Walk DIRECTORY using filesystem traversal and switch to Git on nested repos.

    Args:
        directory: Current directory path.
        prefix: Relative prefix for entries inside DIRECTORY.
        include_all: When `True`, keep every entry except `.git`.
        include_private: Forwarded to `_emit_git_tree` for nested Git repos.
        include_patterns: Explicit re-inclusion globs bypassing default ignores.
        git_bin: Resolved `git` path, or `None` when unavailable.
        out: Accumulator list receiving relative POSIX paths.
    """
    try:
        scanner = os.scandir(directory)
    except OSError:
        return
    with scanner:
        for item in scanner:
            name = item.name
            if name == ".git":
                continue
            full = item.path
            rel = f"{prefix}{name}"
            if _is_reparse_or_symlink(full):
                try:
                    is_dir_link = item.is_dir(follow_symlinks=True) and os.name == "nt"
                except OSError:
                    is_dir_link = False
                if is_dir_link:
                    continue
                if include_all or matches_any(rel, include_patterns) or not is_default_ignored(rel):
                    out.append(rel)
                continue
            try:
                if item.is_file(follow_symlinks=False):
                    if (
                        include_all
                        or matches_any(rel, include_patterns)
                        or not is_default_ignored(rel)
                    ):
                        out.append(rel)
                elif item.is_dir(follow_symlinks=False):
                    if not include_all and git_bin and os.path.exists(os.path.join(full, ".git")):
                        _emit_git_tree(git_bin, full, f"{rel}/", include_private, out)
                    elif (
                        include_all
                        or not is_default_ignored(f"{rel}/x")
                        or _may_descend_for_include(rel, include_patterns)
                    ):
                        _walk_nongit_tree(
                            full,
                            f"{rel}/",
                            include_all,
                            include_private,
                            include_patterns,
                            git_bin,
                            out,
                        )
            except OSError:
                continue


def collect_target(
    target_abs: str,
    target_prefix: str,
    self_relative: str,
    include_all: bool,
    include_private: bool,
    exclude_patterns: Sequence[str],
    include_patterns: Sequence[str],
) -> list[str]:
    """Collect sorted, deduplicated archive member paths for a single directory.

    Args:
        target_abs: Resolved absolute path to the target directory.
        target_prefix: Leading POSIX path prefix inside the archive.
        self_relative: Relative POSIX path of the output archive when inside
            TARGET_ABS, or empty string otherwise.
        include_all: When `True`, disable ignore filters except `.git` and self.
        include_private: When `True`, include gitignored nested Git repos.
        exclude_patterns: Glob patterns to exclude.
        include_patterns: Glob patterns to force-include.

    Returns:
        Sorted list of unique archive-relative POSIX paths.
    """
    git_bin = shutil.which("git")
    raw: list[str] = []
    use_git = not include_all and git_bin is not None and _is_git_worktree(git_bin, target_abs)
    if use_git and git_bin is not None:
        _emit_git_tree(git_bin, target_abs, "", include_private, raw)
        if include_patterns:
            ignored = _run_git_nul(
                git_bin, target_abs, ["ls-files", "--others", "--ignored", "--exclude-standard", "-z"]
            )
            if ignored is not None:
                for entry in ignored:
                    full = os.path.join(target_abs, *entry.split("/"))
                    if (os.path.islink(full) or os.path.isfile(full)) and matches_any(
                        entry, include_patterns
                    ):
                        raw.append(entry)
    else:
        _walk_nongit_tree(
            target_abs, "", include_all, include_private, include_patterns, git_bin, raw
        )

    self_cmp = self_relative.lower() if os.name == "nt" else self_relative
    unique_raw = sorted(set(raw))
    final: list[str] = []
    for candidate in unique_raw:
        if not candidate or is_git_metadata(candidate):
            continue
        if self_cmp:
            cand_cmp = candidate.lower() if os.name == "nt" else candidate
            if cand_cmp == self_cmp:
                continue
        if exclude_patterns and matches_any(candidate, exclude_patterns):
            continue
        full = os.path.join(target_abs, *candidate.split("/"))
        if os.path.islink(full) or os.path.isfile(full):
            final.append(f"{target_prefix}/{candidate}")
    return final


def apply_only_filter(
    entries: Sequence[str],
    only_patterns: Sequence[str],
    root_prefix: str,
) -> list[str]:
    """Restrict ENTRIES to subpaths matching ONLY_PATTERNS.

    Args:
        entries: Candidate archive-relative POSIX entries.
        only_patterns: Relative file or directory subpaths to retain.
        root_prefix: Single-target top-level prefix, or empty string for multi-target.

    Returns:
        Filtered list preserving the original order of ENTRIES.
    """
    cleaned: list[str] = []
    for raw in only_patterns:
        norm = raw.replace("\\", "/").strip().strip("/")
        while norm.startswith("./"):
            norm = norm[2:]
        if norm:
            cleaned.append(norm)
    if not cleaned:
        return list(entries)

    prefix_slash = f"{root_prefix}/" if root_prefix else ""
    kept: list[str] = []
    for entry in entries:
        rel = (
            entry[len(prefix_slash) :]
            if prefix_slash and entry.startswith(prefix_slash)
            else entry
        )
        if any(
            rel == pat
            or rel.startswith(f"{pat}/")
            or entry == pat
            or entry.startswith(f"{pat}/")
            for pat in cleaned
        ):
            kept.append(entry)
    return kept


def resolve_targets(
    raw_targets: Sequence[str],
) -> tuple[list[str], str, str, str, str, str]:
    """Validate and resolve one or more target directories and their common root.

    Args:
        raw_targets: User-supplied directory paths.

    Returns:
        Tuple `(target_abs_list, target_parent, target_base, filter_root,
        filter_base, default_name)`.

    Raises:
        ValueError: When a target does not exist, points to a filesystem root,
            or spans incompatible Windows drives.
    """
    resolved: list[str] = []
    for raw in raw_targets:
        if not os.path.isdir(raw):
            raise ValueError(f"Diretório alvo não encontrado: '{raw}'")
        abs_path = os.path.realpath(raw)
        trimmed = abs_path.rstrip("\\/")
        if not trimmed or os.path.dirname(abs_path) == abs_path:
            raise ValueError(f"Recusado empacotar a raiz do sistema '{abs_path}'.")
        resolved.append(trimmed)

    if len(resolved) == 1:
        target_abs = resolved[0]
        target_parent = os.path.dirname(target_abs)
        target_base = os.path.basename(target_abs)
        return (resolved, target_parent, target_base, target_abs, target_base, target_base)

    try:
        common = os.path.commonpath(resolved)
    except ValueError as exc:
        raise ValueError("Diretórios alvo em volumes diferentes não podem ser combinados.") from exc
    if common in resolved:
        common = os.path.dirname(common)
    if not common:
        common = os.sep
    target_base = os.path.basename(common.rstrip("\\/")) or "archive"
    return (resolved, common, target_base, common, "", target_base)


def relative_prefix_for_target(
    target_abs: str,
    target_parent: str,
    single_base: str,
) -> str:
    """Compute the POSIX archive prefix for TARGET_ABS relative to TARGET_PARENT.

    Args:
        target_abs: Resolved target directory path.
        target_parent: Packing root directory.
        single_base: Target basename when packing a single directory, else empty.

    Returns:
        Forward-slash prefix without leading or trailing slashes.
    """
    if single_base:
        return single_base
    rel = os.path.relpath(target_abs, target_parent).replace("\\", "/")
    return rel.strip("/")


def compute_self_relative(target_abs: str, output_abs: str) -> str:
    """Return OUTPUT_ABS relative to TARGET_ABS when nested inside it.

    Args:
        target_abs: Resolved target directory path.
        output_abs: Resolved output archive path.

    Returns:
        Forward-slash relative path if OUTPUT_ABS lies within TARGET_ABS,
        otherwise an empty string.
    """
    try:
        common = os.path.commonpath([target_abs, output_abs])
    except ValueError:
        return ""
    if os.path.normcase(common) != os.path.normcase(target_abs):
        return ""
    if os.path.normcase(output_abs) == os.path.normcase(target_abs):
        return ""
    return os.path.relpath(output_abs, target_abs).replace("\\", "/")
