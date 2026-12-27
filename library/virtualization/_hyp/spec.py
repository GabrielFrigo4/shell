# ----------------------------------------------------------------
# Module: Hypervisor & Container CLI Specification
# ----------------------------------------------------------------
"""Co-located completion and identity metadata for hypervisor commands."""

from __future__ import annotations

from typing import TYPE_CHECKING

import _compat

from . import profile

if TYPE_CHECKING:
    from collections.abc import Mapping, Sequence
    from typing import Any

VM_DISTROS: tuple[tuple[str, str], ...] = (
    ("debian", "Debian + systemd (padrão)"),
    ("devuan", "Devuan + OpenRC"),
    ("rocky", "Rocky Linux + systemd"),
    ("almalinux", "AlmaLinux + systemd"),
    ("fedora", "Fedora Linux + systemd"),
    ("alpine", "Alpine Linux + OpenRC"),
    ("chimera", "Chimera Linux + dinit"),
    ("gentoo", "Gentoo Linux + OpenRC"),
    ("void", "Void Linux + runit"),
    ("arch", "Arch Linux + systemd"),
    ("artix", "Artix Linux + OpenRC"),
)

CONTAINER_DISTROS: tuple[tuple[str, str], ...] = (
    ("debian", "Debian (Incus padrão)"),
    ("rocky", "Rocky Linux (Incus)"),
    ("almalinux", "AlmaLinux (Incus)"),
    ("fedora", "Fedora Linux (Incus)"),
    ("devuan", "Devuan + OpenRC (FreeBSD/OmniOS padrão)"),
    ("alpine", "Alpine Linux + OpenRC"),
    ("chimera", "Chimera Linux + dinit"),
    ("gentoo", "Gentoo Linux + OpenRC"),
    ("void", "Void Linux + runit"),
    ("arch", "Arch Linux + systemd (Incus)"),
    ("artix", "Artix Linux + OpenRC (FreeBSD/OmniOS/Incus)"),
)

CONTAINER_OPENRC_DISTROS: tuple[str, ...] = ("devuan", "alpine", "artix")

ALIAS_FLAGS: frozenset[str] = frozenset(
    {"--bare", "--sbc", "--preset", "--mode", "--nfs", "--no-nfs", "-f"}
)

_SETUP_PROFILE_DESCRIPTIONS: Mapping[str, str] = _compat.frozen_mapping(
    {
        "base": "Perfil base",
        "shells": "Apenas shells",
        "server": "Perfil servidor",
        "dev-host": "Stack dev-host",
        "desktop": "Perfil desktop",
        "dev": "base + dev-host",
        "icpc": "Oficial SBC/ICPC",
        "contest": "Contest poliglota",
    }
)


def format_distro_choices(distros: Sequence[tuple[str, str]] | Sequence[str]) -> str:
    """Join distro identifiers with `|` for CLI usage and description lines.

    Args:
        distros: Sequence of `(name, description)` tuples or bare distro names.

    Returns:
        Pipe-delimited distro list such as `debian|rocky|alpine`.
    """
    names = [item if isinstance(item, str) else item[0] for item in distros]
    return "|".join(names)


def _setup_flag_values() -> list[list[str]]:
    """Build `[profile, description]` pairs from `profile.VALID_SETUP_PROFILES`."""
    return [
        [name, _SETUP_PROFILE_DESCRIPTIONS.get(name, name)]
        for name in profile.VALID_SETUP_PROFILES
    ]


def build_cli_spec() -> dict[str, dict[str, Any]]:
    """Build mutable completion group dictionaries for hypervisor commands.

    Returns:
        Mapping for `vm_manager`, `vms_overview`, and `container_manager`.
    """
    vm_distro_list = format_distro_choices(VM_DISTROS)
    ct_distro_list = format_distro_choices(CONTAINER_DISTROS)
    return {
        "vm_manager": {
            "commands": [
                "linux",
                "lx",
                "freebsd",
                "fb",
                "openbsd",
                "ob",
                "netbsd",
                "nb",
                "illumos",
                "ix",
                "windows-vm",
                "wn",
                "macos-vm",
                "mx",
                "android",
                "ad",
                "virt",
            ],
            "subcommands": [
                ["create", "Baixa imagem oficial, cria VM e aplica perfil"],
                ["init", "Alias de create"],
                ["bootstrap", "Aplica perfil modular na VM existente"],
                ["destroy", "Remove a VM e seu disco"],
                ["start", "Inicia a VM sob demanda"],
                ["stop", "Desliga a VM"],
                ["restart", "Reinicia a VM"],
                ["status", "Exibe status detalhado do backend nativo"],
                ["ps", "Lista VMs em tabela padronizada"],
                ["list", "Lista VMs em tabela padronizada"],
                ["console", "Abre console serial direto da VM"],
                ["ip", "Exibe o IP resolvido da VM"],
                ["snapshot", "Gerencia snapshots (create|list|restore|delete)"],
                ["push", "Envia arquivo/pasta do host para a VM"],
                ["pull", "Baixa arquivo/pasta da VM para o host"],
                ["cp", "Cópia bidirecional (marque o lado remoto com ':')"],
                ["forward", "Abre túnel SSH de porta local para a VM"],
                ["ports", "Alias de forward"],
                ["clone", "Clona a VM (CoW ZFS no FreeBSD)"],
                ["resize", "Redimensiona --ram, --cpus ou --disk da VM"],
                ["gui", "Abre viewer gráfico (VNC/SPICE/QEMU (WHPX))"],
                ["vnc", "Alias de gui"],
                ["prune", "Limpa cache de imagens e estados órfãos"],
                ["clean", "Alias de prune"],
                ["ssh", "Conecta via SSH ou executa comando remoto"],
            ],
            "flags": [
                ["-n", "Seleciona instância específica por nome"],
                ["--pwd", "Sincroniza $PWD do host ao abrir a VM (opt-in)"],
                ["-C", "Atalho para --pwd"],
                ["--login", "Abre diretamente na $HOME da VM"],
                ["--start", "Inicia a VM sob demanda"],
                ["--stop", "Desliga a VM"],
                ["--restart", "Reinicia a VM"],
                ["--status", "Status do backend"],
                ["--list", "Lista VMs"],
                ["--console", "Abre console serial"],
                ["--name", "Define o nome da VM"],
                ["--ram", "Define memória RAM (ex.: 4G)"],
                ["--cpus", "Define número de vCPUs"],
                ["--disk", "Define tamanho do disco (ex.: 40G)"],
                ["--root", "Conecta como usuário root"],
                ["-u", "Atalho para --user"],
                ["--user", "Define usuário da VM"],
                ["--ip", "Define IP estático"],
                [
                    "--gui",
                    "Habilita saída gráfica (VNC/SPICE/janela; bloqueado no OpenBSD vmm)",
                ],
                ["-g", "Atalho para --gui"],
                ["--cli", "Modo serial headless sem interface gráfica (padrão)"],
                ["--engine", "Seleciona engine Android (waydroid|emulator|x86)"],
                ["--version", "Define versão específica da imagem"],
                ["--fs", "Define filesystem da imagem (ufs ou zfs no fb)"],
                ["--no-verify", "Ignora verificação de checksum"],
                ["--shell", "Habilita Universal Shell (padrão: sim)"],
                ["--no-shell", "Desabilita Universal Shell"],
                ["--setup", "Habilita Setup e receita opcional (dev|server|icpc|contest)"],
                ["--no-setup", "Desabilita Universal Setup"],
                ["--profile", "Habilita Universal Profile (padrão: sim)"],
                ["--no-profile", "Desabilita Universal Profile"],
                ["--editors", "Instala editores (all|emacs,helix,neovim,vim; padrão: não)"],
                ["--no-editors", "Desabilita instalação de editores"],
                ["--agents", "Habilita agentes remotos opt-in (all|antigravity; padrão: não)"],
                ["--no-agents", "Desabilita agentes remotos"],
                ["--vault", "Inclui Vault privado (padrão: não)"],
                ["--no-vault", "Desabilita Vault privado"],
                ["--none", "Desabilita todas as camadas extras"],
                ["--vanilla", "Alias de --none"],
                ["--with", "Composição livre de camadas"],
                ["--share", "Compartilha diretório do host em RW"],
                ["--share-ro", "Compartilha diretório do host em RO"],
                ["--no-share", "Desabilita compartilhamento do host"],
                ["--keep-image", "Mantém imagem base em cache"],
                ["--force", "Força remoção sem confirmação"],
                ["--dry-run", "Simula sem criar VM"],
                ["--all", "Inclui todos os tipos de VM (com ps/list)"],
                ["--help", "Exibe ajuda do comando"],
                ["-h", "Atalho para --help"],
                ["--distro", f"Distro Linux da VM ({vm_distro_list})"],
                ["--info", "Exibe cartão de identidade do comando (nome por extenso e papel)"],
                ["-i", "Atalho para --info"],
            ],
            "flag_values": {
                "--distro": [[name, desc] for name, desc in VM_DISTROS],
                "--setup": _setup_flag_values(),
            },
        },
        "vms_overview": {
            "commands": ["vms"],
            "subcommands": [
                ["ps", "Lista VMs e containers do host"],
                ["--list", "Lista VMs e containers do host"],
            ],
            "flags": [
                ["--help", "Exibe ajuda"],
                ["-h", "Exibe ajuda"],
                ["--info", "Exibe cartão de identidade do comando (nome por extenso e papel)"],
                ["-i", "Atalho para --info"],
            ],
        },
        "container_manager": {
            "commands": [
                "freebsd-container",
                "fbc",
                "linux-container",
                "lxc",
                "illumos-container",
                "ixc",
                "container",
                "cntr",
            ],
            "subcommands": [
                ["create", "Cria e provisiona container"],
                ["init", "Alias de create"],
                ["bootstrap", "Aplica perfil modular no container"],
                ["destroy", "Remove o container"],
                ["start", "Inicia o container"],
                ["stop", "Para o container"],
                ["restart", "Reinicia o container"],
                ["status", "Exibe status nativo do container"],
                ["ps", "Lista containers em tabela padronizada"],
                ["list", "Lista containers em tabela padronizada"],
                ["console", "Abre console interativo do container"],
                ["shell", "Abre shell interativo do container"],
                ["exec", "Executa comando dentro do container"],
                ["ip", "Exibe o IP resolvido do container"],
                ["ssh", "Conecta via SSH no container"],
            ],
            "flags": [
                ["-n", "Seleciona instância específica por nome"],
                ["--name", "Seleciona instância específica por nome"],
                ["--pwd", "Sincroniza $PWD do host ao entrar (opt-in)"],
                ["-C", "Atalho para --pwd"],
                ["--root", "Entra como usuário root"],
                ["-u", "Define usuário do container"],
                ["--user", "Define usuário do container"],
                ["--start", "Inicia o container"],
                ["--stop", "Para o container"],
                ["--restart", "Reinicia o container"],
                ["--status", "Exibe status"],
                ["--list", "Lista containers"],
                ["--console", "Abre console"],
                ["--shell", "Habilita Universal Shell (padrão: sim)"],
                ["--no-shell", "Desabilita Universal Shell"],
                ["--setup", "Habilita Setup e receita opcional (dev|server|icpc|contest)"],
                ["--no-setup", "Desabilita Universal Setup"],
                ["--profile", "Habilita Universal Profile (padrão: sim)"],
                ["--no-profile", "Desabilita Universal Profile"],
                ["--editors", "Instala editores (all|emacs,helix,neovim,vim; padrão: não)"],
                ["--no-editors", "Desabilita instalação de editores"],
                ["--agents", "Habilita agentes remotos opt-in (all|antigravity; padrão: não)"],
                ["--no-agents", "Desabilita agentes remotos"],
                ["--vault", "Inclui Vault privado (padrão: não)"],
                ["--no-vault", "Desabilita Vault privado"],
                ["--none", "Desabilita todas as camadas extras"],
                ["--vanilla", "Alias de --none"],
                ["--with", "Composição livre de camadas"],
                ["--share", "Anexa diretório do host em RW"],
                ["--share-ro", "Anexa diretório do host em RO"],
                ["--no-share", "Desabilita compartilhamento do host"],
                ["--force", "Força remoção sem confirmação (com destroy)"],
                ["--dry-run", "Simula criação e exibe comando sem alterar o host"],
                ["--help", "Exibe ajuda"],
                ["-h", "Exibe ajuda"],
                ["--distro", f"Distro Linux do container ({ct_distro_list})"],
                ["--info", "Exibe cartão de identidade do comando (nome por extenso e papel)"],
                ["-i", "Atalho para --info"],
            ],
            "flag_values": {
                "--distro": [[name, desc] for name, desc in CONTAINER_DISTROS],
                "--setup": _setup_flag_values(),
            },
        },
    }


CLI_SPEC: Mapping[str, Mapping[str, Any]] = _compat.frozen_mapping(build_cli_spec())

INFO_META: Mapping[str, Mapping[str, Mapping[str, str]]] = _compat.frozen_mapping(
    {
        "groups": {
            "vm_manager": {
                "title": "Virtual Machine Manager",
                "category": "Hypervisor / VM",
                "summary": "Orquestrador multiplataforma de máquinas virtuais bare-metal",
            },
            "vms_overview": {
                "title": "Unified VM & Container Overview",
                "category": "Hypervisor / Overview",
                "summary": "Lista em tabela unificada todas as VMs e containers do host",
            },
            "container_manager": {
                "title": "Container Manager",
                "category": "Container",
                "summary": "Orquestrador nativo de containers e Jails/Zones",
            },
        },
        "commands": {
            "lx": {
                "title": "Linux (Debian | Devuan | Rocky Linux | Alpine Linux | Arch Linux | Artix Linux)",
                "category": "Hypervisor / VM",
                "summary": "VM Linux (Bhyve/KVM/QEMU (WHPX)/QEMU/vmm)",
            },
            "linux": {
                "title": "Linux (Debian | Devuan | Rocky Linux | Alpine Linux | Arch Linux | Artix Linux)",
                "category": "Hypervisor / VM",
                "summary": "VM Linux (Bhyve/KVM/QEMU (WHPX)/QEMU/vmm)",
            },
            "fb": {
                "title": "FreeBSD",
                "category": "Hypervisor / VM",
                "summary": "VM FreeBSD (Bhyve/KVM/QEMU (WHPX)/QEMU/vmm)",
            },
            "freebsd": {
                "title": "FreeBSD",
                "category": "Hypervisor / VM",
                "summary": "VM FreeBSD (Bhyve/KVM/QEMU (WHPX)/QEMU/vmm)",
            },
            "ob": {
                "title": "OpenBSD",
                "category": "Hypervisor / VM",
                "summary": "VM OpenBSD via PXE/HTTP autoinstall (serial --cli)",
            },
            "openbsd": {
                "title": "OpenBSD",
                "category": "Hypervisor / VM",
                "summary": "VM OpenBSD via PXE/HTTP autoinstall (serial --cli)",
            },
            "nb": {
                "title": "NetBSD",
                "category": "Hypervisor / VM",
                "summary": "VM NetBSD via console serial / QEMU",
            },
            "netbsd": {
                "title": "NetBSD",
                "category": "Hypervisor / VM",
                "summary": "VM NetBSD via console serial / QEMU",
            },
            "ix": {
                "title": "illumos UNIX (OmniOS)",
                "category": "Hypervisor / VM",
                "summary": "VM OmniOS/illumos UNIX (Bhyve/KVM/QEMU (WHPX)/QEMU)",
            },
            "illumos": {
                "title": "illumos UNIX (OmniOS)",
                "category": "Hypervisor / VM",
                "summary": "VM OmniOS/illumos UNIX (Bhyve/KVM/QEMU (WHPX)/QEMU)",
            },
            "wn": {
                "title": "Windows",
                "category": "Hypervisor / VM",
                "summary": "VM Windows unattended (PowerShell 7 + MSYS2 + Environment)",
            },
            "windows-vm": {
                "title": "Windows",
                "category": "Hypervisor / VM",
                "summary": "VM Windows unattended (PowerShell 7 + MSYS2 + Environment)",
            },
            "mx": {
                "title": "macOS XNU",
                "category": "Hypervisor / VM",
                "summary": "VM macOS XNU via Apple Virtualization.framework (lume/tart)",
            },
            "macos-vm": {
                "title": "macOS XNU",
                "category": "Hypervisor / VM",
                "summary": "VM macOS XNU via Apple Virtualization.framework (lume/tart)",
            },
            "ad": {
                "title": "Android (Waydroid | Emulator | x86)",
                "category": "Hypervisor / VM",
                "summary": "Runtime Android multi-engine (Waydroid / AVD Emulator / Android-x86)",
            },
            "android": {
                "title": "Android (Waydroid | Emulator | x86)",
                "category": "Hypervisor / VM",
                "summary": "Runtime Android multi-engine (Waydroid / AVD Emulator / Android-x86)",
            },
            "virt": {
                "title": "Native Host Virtual Machine",
                "category": "Hypervisor / VM",
                "summary": "Despachante automático para a VM nativa do SO hospedeiro",
            },
            "fbc": {
                "title": "FreeBSD Jails (BastilleBSD)",
                "category": "Container",
                "summary": "Containers FreeBSD nativos via BastilleBSD",
            },
            "freebsd-container": {
                "title": "FreeBSD Jails (BastilleBSD)",
                "category": "Container",
                "summary": "Containers FreeBSD nativos via BastilleBSD",
            },
            "lxc": {
                "title": "Linux Containers (Incus | Linuxulator | LX Zone)",
                "category": "Container",
                "summary": "Containers Linux cross-OS (Devuan/Alpine/Artix OpenRC ou Incus)",
            },
            "linux-container": {
                "title": "Linux Containers (Incus | Linuxulator | LX Zone)",
                "category": "Container",
                "summary": "Containers Linux cross-OS (Devuan/Alpine/Artix OpenRC ou Incus)",
            },
            "ixc": {
                "title": "illumos UNIX Zones (OmniOS)",
                "category": "Container",
                "summary": "Zones nativas sparse/lipkg no OmniOS/illumos UNIX",
            },
            "illumos-container": {
                "title": "illumos UNIX Zones (OmniOS)",
                "category": "Container",
                "summary": "Zones nativas sparse/lipkg no OmniOS/illumos UNIX",
            },
        },
    }
)
