# ----------------------------------------------------------------
# Module: Pure Helpers & Specs for Language/CLI Tool Updaters
# ----------------------------------------------------------------
"""Declarative specifications and pure helpers for `tools.sh`."""

from __future__ import annotations

import os
import re
from collections.abc import Sequence
from dataclasses import dataclass

import _compat


@dataclass(frozen=True)
class ToolSpec:
    """Immutable definition for a single opportunistic tool updater.

    Attributes:
        name: Short tool identifier (suffix of `update-<name>`).
        alias_label: Parenthesized alias text for the help usage header.
        summary: One-line summary shown in `--help`.
        status_desc: Description of `-s, --status` shown in `--help`.
        dry_run_desc: Description of `-n, --dry-run` shown in `--help`.
    """

    name: str
    alias_label: str
    summary: str
    status_desc: str
    dry_run_desc: str = "Simula a atualização sem executar"


_TOOL_SPECS_LIST: tuple[ToolSpec, ...] = (
    ToolSpec(
        name="npm",
        alias_label="alias: upnpm",
        summary="Atualiza pacotes globais do npm (npm update -g), elevando privilégios se necessário.",
        status_desc="Exibe versão, prefixo global e pacotes desatualizados",
        dry_run_desc="Simula a atualização sem modificar pacotes",
    ),
    ToolSpec(
        name="pnpm",
        alias_label="alias: uppnpm",
        summary="Atualiza pacotes globais via pnpm (pnpm update -g).",
        status_desc="Exibe versão atual do pnpm",
    ),
    ToolSpec(
        name="bun",
        alias_label="alias: upbun",
        summary="Atualiza pacotes globais via Bun (bun update -g).",
        status_desc="Exibe versão atual do Bun",
    ),
    ToolSpec(
        name="deno",
        alias_label="alias: updeno",
        summary="Atualiza o runtime Deno (deno upgrade).",
        status_desc="Exibe versão atual do Deno",
    ),
    ToolSpec(
        name="uv",
        alias_label="alias: upuv",
        summary="Atualiza ferramentas Python instaladas via uv (uv tool upgrade --all).",
        status_desc="Exibe versão do uv e ferramentas instaladas",
    ),
    ToolSpec(
        name="pipx",
        alias_label="alias: uppipx",
        summary="Atualiza aplicativos Python instalados via pipx (pipx upgrade-all).",
        status_desc="Exibe versão do pipx e lista de pacotes",
    ),
    ToolSpec(
        name="rustup",
        alias_label="aliases: uprust, uprustup",
        summary="Atualiza toolchains Rust via rustup (rustup update).",
        status_desc="Exibe versão e toolchains instalados",
    ),
    ToolSpec(
        name="cargo",
        alias_label="alias: upcargo",
        summary="Atualiza binários instalados via Cargo usando cargo-install-update.",
        status_desc="Exibe versão do cargo e status do cargo-install-update",
    ),
    ToolSpec(
        name="go",
        alias_label="alias: upgo",
        summary="Atualiza binários Go globais via gup (gup update).",
        status_desc="Exibe versão do Go e disponibilidade do gup",
    ),
    ToolSpec(
        name="zig",
        alias_label="alias: upzig",
        summary="Atualiza o toolchain Zig via zvm ou zigup.",
        status_desc="Exibe versão atual do Zig e gerenciador detectado",
    ),
    ToolSpec(
        name="gem",
        alias_label="alias: upgem",
        summary="Atualiza gems Ruby instaladas (gem update), elevando privilégios se necessário.",
        status_desc="Exibe versão do gem e gemdir",
    ),
    ToolSpec(
        name="composer",
        alias_label="alias: upcomposer",
        summary="Atualiza pacotes globais do PHP via Composer (composer global update).",
        status_desc="Exibe versão do Composer",
    ),
    ToolSpec(
        name="mise",
        alias_label="alias: upmise",
        summary="Atualiza runtimes e ferramentas gerenciadas pelo mise (mise upgrade).",
        status_desc="Exibe versão do mise e ferramentas configuradas",
    ),
)

TOOL_SPECS = _compat.frozen_mapping((spec.name, spec) for spec in _TOOL_SPECS_LIST)

_ORCHESTRATOR_HELP = """\
Uso: update-tools [opções] (alias: uptls)

Orquestrador oportunista de ferramentas globais de linguagem e CLIs instalados.
Executa apenas os gerenciadores presentes na máquina:
  - Node/JS:  npm (upnpm), pnpm (uppnpm), bun (upbun), deno (updeno)
  - Python:   uv (upuv), pipx (uppipx)
  - Sistemas: rustup (uprust), cargo-install-update (upcargo), gup/go (upgo), zvm/zigup (upzig)
  - Outros:   gem (upgem), composer (upcomposer), mise (upmise), agy (upagy), wsl (upwsl)

Opções:
  -s, --status    Audita ferramentas instaladas sem atualizar
  -n, --dry-run   Simula as atualizações de todas as ferramentas detectadas
  -y, --yes       Confirma automaticamente
  -h, --help      Exibe esta ajuda"""


def parse_mode(args: Sequence[str]) -> str:
    """Resolve the execution mode from CLI arguments ARGS.

    Args:
        args: Raw CLI flags passed to `update-<tool>` or `update-tools`.

    Returns:
        One of `"help"`, `"info"`, `"status"`, `"dry-run"`, or `"update"`.
    """
    mode = "update"
    for arg in args:
        if arg in ("--help", "-h"):
            return "help"
        if arg in ("--info", "-i"):
            return "info"
        if arg in ("--status", "-s"):
            mode = "status"
        elif arg in ("--dry-run", "-n"):
            mode = "dry-run"
    return mode


def is_corepack_path(link_target: str, resolved_path: str = "") -> bool:
    """Return True when either LINK_TARGET or RESOLVED_PATH refers to Corepack.

    Args:
        link_target: Immediate symlink target string (empty if not a symlink).
        resolved_path: Canonical resolved filesystem path.

    Returns:
        True when `"corepack"` appears case-insensitively in either path.
    """
    return "corepack" in link_target.lower() or "corepack" in resolved_path.lower()


def is_real_pnpm(binary_path: str) -> bool:
    """Verify whether BINARY_PATH points to a real `pnpm` instead of a Corepack shim.

    Args:
        binary_path: Filesystem path to the discovered `pnpm` binary.

    Returns:
        False when BINARY_PATH is empty or resolves through Corepack; True otherwise.
    """
    if not binary_path:
        return False
    link_target = ""
    if os.path.islink(binary_path):
        try:
            link_target = os.readlink(binary_path)
        except OSError:
            link_target = ""
    try:
        resolved = os.path.realpath(binary_path)
    except OSError:
        resolved = binary_path
    return not is_corepack_path(link_target, resolved)


def needs_root(os_name: str, uid: int, writable_flags: Sequence[bool]) -> bool:
    """Determine whether updating requires privilege escalation.

    Args:
        os_name: Normalized OS identifier (`linux`, `freebsd`, `macos`, `windows`, ...).
        uid: Effective numeric user ID (`0` for root).
        writable_flags: Boolean writability checks for target directories/binaries.

    Returns:
        True on non-Windows non-root hosts when at least one checked path is read-only.
    """
    if os_name == "windows" or uid == 0:
        return False
    return any(not flag for flag in writable_flags)


def select_zig_manager(has_zvm: bool, has_zigup: bool) -> str:
    """Choose the preferred Zig version manager.

    Args:
        has_zvm: Whether `zvm` is present on `PATH`.
        has_zigup: Whether `zigup` is present on `PATH`.

    Returns:
        `"zvm"`, `"zigup"`, or `""` when neither is available.
    """
    if has_zvm:
        return "zvm"
    if has_zigup:
        return "zigup"
    return ""


def format_dry_run(need_root: bool, escalator: str, command: Sequence[str]) -> str:
    """Format a dry-run command line preview for `update-*` helpers.

    Args:
        need_root: Whether the command requires privilege escalation.
        escalator: Escalator label (defaults to `"doas/sudo"` when empty).
        command: Command and argument tokens.

    Returns:
        Formatted `"[DRY-RUN] ..."` preview string.
    """
    rendered = " ".join(command)
    if need_root:
        prefix = escalator or "doas/sudo"
        return f"[DRY-RUN] {prefix} {rendered}"
    return f"[DRY-RUN] {rendered}"


def render_help(name: str) -> str:
    """Render the localized Portuguese `--help` text for NAME.

    Args:
        name: Tool identifier in `TOOL_SPECS` or `"tools"` for the orchestrator.

    Returns:
        Multi-line help text without a trailing newline.

    Raises:
        ValueError: When NAME is not a recognized tool updater.
    """
    if name == "tools":
        return _ORCHESTRATOR_HELP
    spec = TOOL_SPECS.get(name)
    if spec is None:
        raise ValueError(f"Ferramenta desconhecida: {name}")
    return (
        f"Uso: update-{spec.name} [opções] ({spec.alias_label})\n\n"
        f"{spec.summary}\n\n"
        "Opções:\n"
        f"  -s, --status    {spec.status_desc}\n"
        f"  -n, --dry-run   {spec.dry_run_desc}\n"
        "  -y, --yes       Confirma automaticamente\n"
        "  -h, --help      Exibe esta ajuda"
    )


def has_ruby_headers(hdrdir: str) -> bool:
    """Return True when HDRDIR is empty or contains `ruby.h`.

    Args:
        hdrdir: Directory reported by `RbConfig::CONFIG["rubyhdrdir"]`.

    Returns:
        True when compilation headers are present or HDRDIR is undetermined.
    """
    if not hdrdir:
        return True
    return os.path.isfile(os.path.join(hdrdir, "ruby.h"))


_GEM_INSTALL_ERR_RE = re.compile(r"^ERROR:\s+Error installing ([^:\s]+):")
_GEM_FATAL_MARKERS: tuple[str, ...] = (
    "ERROR:  Failed to build gem native extension",
    "ERROR:  While executing gem",
)


def analyze_gem_update_output(text: str) -> tuple[bool, tuple[str, ...]]:
    """Inspect combined ``gem update`` output for rescued build failures.

    RubyGems may rescue ``Gem::Ext::BuildError`` and exit ``0`` even when one
    or more native extensions fail to compile.

    Args:
        text: Combined stdout/stderr captured from ``gem update``.

    Returns:
        Tuple ``(has_error, failed_gems)`` with deduplicated gem names in
        first-seen order.
    """
    has_error = False
    failed: list[str] = []
    seen: set[str] = set()
    for raw_line in text.splitlines():
        line = raw_line.strip()
        match = _GEM_INSTALL_ERR_RE.match(line)
        if match:
            has_error = True
            gem_name = match.group(1)
            if gem_name not in seen:
                seen.add(gem_name)
                failed.append(gem_name)
            continue
        if any(marker in line for marker in _GEM_FATAL_MARKERS):
            has_error = True
    return has_error, tuple(failed)
