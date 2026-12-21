# ----------------------------------------------------------------
# Package: Modular Per-Shell Completion Extractors & Specs
# ----------------------------------------------------------------
"""Extract real commands per shell and compile filtered per-shell specs."""

from __future__ import annotations

from .extract_cmd import extract_cmd_commands
from .extract_fish import extract_fish_commands
from .extract_nu import extract_nu_commands
from .extract_posix import extract_posix_commands
from .extract_pwsh import extract_pwsh_commands
from .specs import (
    SHELL_TARGETS,
    build_parity_matrix,
    build_shell_specs,
    extract_all_shells,
    filter_spec_for_shell,
)

__all__ = [
    "SHELL_TARGETS",
    "build_parity_matrix",
    "build_shell_specs",
    "extract_all_shells",
    "extract_cmd_commands",
    "extract_fish_commands",
    "extract_nu_commands",
    "extract_posix_commands",
    "extract_pwsh_commands",
    "filter_spec_for_shell",
]
