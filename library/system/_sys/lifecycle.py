# ----------------------------------------------------------------
# Module: Pure Helpers for Lifecycle, Cleanup & Orchestration
# ----------------------------------------------------------------
"""Declarative planning and help rendering for `lifecycle.sh`."""

from __future__ import annotations

import os
from collections.abc import Collection

import _compat

_HELP_CLEAN_SYSTEM = """\
Uso: clean-system [opções] (alias: cleansys, sysclean, syscls, clear-system, clearsys)

Limpeza de pacotes órfãos, dependências obsoletas e caches do sistema operacional.

Ações por plataforma:
  - Debian / Ubuntu:     apt autoremove --yes && apt clean
  - Fedora / RHEL:       dnf autoremove --assumeyes && dnf clean packages
  - Azure Linux:         tdnf clean all
  - Arch Linux:          pacman -Rns (órfãos) && paccache -r
  - Void Linux:          xbps-remove -o && xbps-remove -O
  - Alpine Linux:        apk cache clean
  - openSUSE:            zypper clean --all
  - Gentoo:              emerge --depclean
  - NixOS:               nix-collect-garbage -d
  - Solus:               eopkg delete-cache
  - Guix:                guix gc
  - OpenWrt:             limpeza de listas do opkg
  - FreeBSD:             pkg autoremove --yes && pkg clean --yes
  - OpenBSD:             pkg_delete -a
  - NetBSD / illumos:    pkgin autoremove && pkgin clean
  - macOS:               brew cleanup --prune=all
  - Flatpak:             flatpak uninstall --unused --assumeyes

Opções:
  -n, --dry-run        Simula a limpeza sem remover pacotes
  -h, --help           Exibe esta ajuda"""

_HELP_UPDATE_PACKAGES = """\
Uso: update-packages [opções] (alias: uppm)

Atualiza gerenciadores de pacotes extras não pertencentes ao sistema base
(AUR, Linuxbrew, Flatpak, Snap, Mac App Store e AppImage/zap).

Opções:
  -s, --status    Audita gerenciadores extras disponíveis sem atualizar
  -n, --dry-run   Simula a atualização sem modificar pacotes
  -y, --yes       Confirma automaticamente
  -h, --help      Exibe esta ajuda"""

_HELP_UPDATE_ENVIRONMENT = """\
Uso: update-environment [opções] (alias: upenv)

Sincroniza os repositórios residentes do Universal Environment
(Setup, Shell, Vault, Editores e Profile).

Opções:
  -s, --status    Audita o status Git de cada componente
  -n, --dry-run   Simula a sincronização sem alterar arquivos
  -h, --help      Exibe esta ajuda"""

_HELP_UPDATE_ALL = """\
Uso: update-all [opções] (alias: upall, u)

Árvore de atualização coordenada do sistema operacional e ecossistema:
  1. update-system      (upsys) - Pacotes nativos do SO (+ Ports no FreeBSD)
  2. update-packages    (uppm)  - Extras (AUR, Linuxbrew, Flatpak, Snap, MAS, AppImage)
  3. update-tools       (uptls) - Ferramentas globais (npm, uv, rustup, cargo, go, agy...)
  4. update-environment (upenv) - Repositórios residentes (Setup, Shell, Vault, Editores, Profile)

Opções:
  -s, --status        Executa auditoria e diagnóstico geral sem atualizar
  -n, --dry-run       Simula a atualização de todos os componentes
  -y, --yes           Confirma automaticamente
  -h, --help          Exibe esta ajuda"""

_HELP_TEXTS = _compat.frozen_mapping(
    {
        "clean-system": _HELP_CLEAN_SYSTEM,
        "update-packages": _HELP_UPDATE_PACKAGES,
        "update-environment": _HELP_UPDATE_ENVIRONMENT,
        "update-all": _HELP_UPDATE_ALL,
    }
)

_FAMILY_CLEAN_STEPS = _compat.frozen_mapping(
    {
        "arch": (("pacman", "pacman", "pacman -Rns (órfãos) e paccache -r"),),
        "debian": (("apt", "apt", "apt autoremove --yes && apt clean"),),
        "fedora": (
            ("dnf", "dnf", "dnf autoremove --assumeyes && dnf clean packages"),
            ("tdnf", "tdnf", "tdnf clean all"),
        ),
        "suse": (("zypper", "zypper", "zypper clean --all"),),
        "void": (
            ("xbps-remove", "xbps", "xbps-remove --remove-orphans --clean-cache"),
        ),
        "alpine": (("apk", "apk", "apk cache clean"),),
        "gentoo": (("emerge", "emerge", "emerge --depclean -q"),),
        "nixos": (("nix-collect-garbage", "nixos", "nix-collect-garbage -d"),),
        "solus": (("eopkg", "eopkg", "eopkg delete-cache"),),
        "guix": (("guix", "guix", "guix gc"),),
        "embedded": (("opkg", "opkg", "limpeza de listas em /var/opkg-lists"),),
    }
)

_OS_CLEAN_STEPS = _compat.frozen_mapping(
    {
        "freebsd": (("pkg", "pkg", "pkg autoremove --yes && pkg clean --yes"),),
        "openbsd": (("pkg_delete", "pkg_delete", "pkg_delete -a"),),
        "netbsd": (("pkgin", "pkgin", "pkgin -y autoremove && pkgin -y clean"),),
        "illumos": (("pkgin", "pkgin", "pkgin -y autoremove && pkgin -y clean"),),
        "macos": (("brew", "brew", "brew cleanup --prune=all"),),
        "windows": (("pacman", "pacman-win", "pacman -Rns (órfãos)"),),
    }
)


def resolve_clean_plan(
    distro_family: str,
    os_name: str,
    available_bins: Collection[str],
) -> list[tuple[str, str]]:
    """Build the ordered cleanup steps for DISTRO_FAMILY and OS_NAME.

    Args:
        distro_family: Canonical distro family name.
        os_name: Normalized OS identifier.
        available_bins: Set of executable names present on `PATH`.

    Returns:
        Ordered list of `(step_key, description)` tuples.
    """
    bins = set(available_bins)
    plan: list[tuple[str, str]] = []
    family_steps = _FAMILY_CLEAN_STEPS.get(distro_family)
    if family_steps is not None:
        for binary, key, desc in family_steps:
            if binary in bins:
                plan.append((key, desc))
                break
    else:
        for binary, key, desc in _OS_CLEAN_STEPS.get(os_name, ()):
            if binary in bins:
                plan.append((key, desc))
                break
    if os_name != "macos" and "brew" in bins:
        plan.append(("linuxbrew", "brew cleanup --prune=all"))
    if "flatpak" in bins:
        plan.append(("flatpak", "flatpak uninstall --unused --assumeyes"))
    return plan


def resolve_extra_managers(
    os_name: str,
    available_bins: Collection[str],
) -> list[tuple[str, str, str]]:
    """List detected extra (non-base-OS) package managers in canonical order.

    Args:
        os_name: Normalized OS identifier.
        available_bins: Set of executable names present on `PATH`.

    Returns:
        Ordered list of `(key, label, command_name)` tuples.
    """
    bins = set(available_bins)
    managers: list[tuple[str, str, str]] = []
    if "paru" in bins or "yay" in bins:
        managers.append(("aur", "AUR (paru/yay)", "update-aur"))
    if os_name != "macos" and "brew" in bins:
        managers.append(("brew", "Linuxbrew (brew upgrade)", "update-brew"))
    if "flatpak" in bins:
        managers.append(("flatpak", "Flatpak (flatpak update)", "update-flatpak"))
    if "snap" in bins:
        managers.append(("snap", "Snap (snap refresh)", "update-snap"))
    if "mas" in bins:
        managers.append(("mas", "Mac App Store (mas upgrade)", "update-mas"))
    if "zap" in bins:
        managers.append(("zap", "AppImage (zap update)", "zap"))
    return managers


def env_component_git_paths(
    home: str,
    xdg_config_home: str = "",
    include_system: bool = True,
) -> tuple[tuple[str, tuple[str, ...]], ...]:
    """Return ordered `(component, git_marker_paths)` pairs for `update-environment`.

    Args:
        home: User home directory path.
        xdg_config_home: Optional `XDG_CONFIG_HOME` override.
        include_system: Whether to include `/usr/local/share/*` system paths.

    Returns:
        Tuple of `(component_name, candidate_dot_git_paths)`.
    """
    cfg = xdg_config_home or os.path.join(home, ".config")
    setup_paths = [
        os.path.join(home, ".local", "share", "setup", ".git"),
        os.path.join(home, ".config", "setup", ".git"),
        os.path.join(home, ".setup", ".git"),
    ]
    shell_paths = [
        os.path.join(home, ".local", "share", "shell", ".git"),
        os.path.join(home, ".config", "shell", ".git"),
        os.path.join(home, ".shell", ".git"),
    ]
    if include_system:
        setup_paths.insert(0, "/usr/local/share/setup/.git")
        shell_paths.insert(0, "/usr/local/share/shell/.git")
    vault_paths = (
        os.path.join(home, ".local", "share", "vault", ".git"),
        os.path.join(home, ".config", "vault", ".git"),
        os.path.join(home, ".vault", ".git"),
    )
    editor_paths = (
        os.path.join(home, ".emacs.d", ".git"),
        os.path.join(cfg, "emacs", ".git"),
        os.path.join(cfg, "nvim", ".git"),
        os.path.join(cfg, "helix", ".git"),
        os.path.join(home, "vimfiles", ".git"),
        os.path.join(home, ".vim", ".git"),
    )
    profile_paths = (
        os.path.join(home, ".local", "share", "profile", ".git"),
        os.path.join(home, ".config", "profile", ".git"),
    )
    return (
        ("setup", tuple(setup_paths)),
        ("shell", tuple(shell_paths)),
        ("vault", vault_paths),
        ("editors", editor_paths),
        ("profile", profile_paths),
    )


def match_env_components(
    existing_paths: Collection[str],
    home: str,
    xdg_config_home: str = "",
    include_system: bool = True,
) -> list[str]:
    """Return resident environment components whose `.git` marker is in EXISTING_PATHS.

    Args:
        existing_paths: Set of `.git` paths known to exist.
        home: User home directory path.
        xdg_config_home: Optional `XDG_CONFIG_HOME` override.
        include_system: Whether to include `/usr/local/share/*` paths.

    Returns:
        Ordered list of component names (`setup`, `shell`, `vault`, `editors`, `profile`).
    """
    present = set(existing_paths)
    found: list[str] = []
    for name, candidates in env_component_git_paths(home, xdg_config_home, include_system):
        if any(path in present for path in candidates):
            found.append(name)
    return found


def detect_env_components(
    home: str,
    xdg_config_home: str = "",
    include_system: bool = True,
) -> list[str]:
    """Inspect the filesystem for resident Universal Environment Git repositories.

    Uses `os.path.exists` so `.git` gitlink files (submodules/worktrees) are detected.

    Args:
        home: User home directory path.
        xdg_config_home: Optional `XDG_CONFIG_HOME` override.
        include_system: Whether to include `/usr/local/share/*` paths.

    Returns:
        Ordered list of detected component names.
    """
    found: list[str] = []
    for name, candidates in env_component_git_paths(home, xdg_config_home, include_system):
        if any(os.path.exists(path) for path in candidates):
            found.append(name)
    return found


def render_help(command: str) -> str:
    """Render the localized Portuguese `--help` text for COMMAND.

    Args:
        command: One of `clean-system`, `update-packages`, `update-environment`,
            or `update-all`.

    Returns:
        Multi-line help text without a trailing newline.

    Raises:
        ValueError: When COMMAND is not recognized.
    """
    text = _HELP_TEXTS.get(command)
    if text is None:
        raise ValueError(f"Comando de ciclo de vida desconhecido: {command}")
    return text
