# ----------------------------------------------------------------
# Module: Hypervisor & Container CLI Help Texts
# ----------------------------------------------------------------
"""Canonical help text rendering for hypervisor and container commands."""

from __future__ import annotations

from typing import TYPE_CHECKING

import _compat
import _ui

from . import _isa, spec

if TYPE_CHECKING:
    from collections.abc import Mapping

_STATIC_HELP: Mapping[str, str] = _compat.frozen_mapping({
    "ad": (
        "Uso: ad [subcomando] [argumentos...] (alias: android)\n"
        "\n"
        "Orquestrador multi-engine de Android (exclusivo bare-metal):\n"
        "  - Linux:   waydroid (padrão) | emulator | x86\n"
        "  - Windows: emulator (padrão) | x86\n"
        "  - macOS:   emulator (padrão) | x86\n"
        "  - FreeBSD / NetBSD / illumos / OpenBSD: x86 (OpenBSD apenas --cli)\n"
        "\n"
        "Subcomandos:\n"
        "  create | start | stop | restart | status | console | adb | ip | destroy\n"
        "  --engine <waydroid|emulator|x86>   Seleciona engine explícita\n"
        "  --gui, -g | --cli                  Interface gráfica ou headless (padrão: --cli)\n"
        "  --name NOME | --ram 4G | --cpus 4 | --disk 32G | --iso CAMINHO | --dry-run"
    ),
    "mx": (
        "Uso: mx [subcomando] [argumentos...] (alias: macos-vm)\n"
        "\n"
        "Orquestrador nativo de Máquina Virtual macOS XNU (exclusivo macOS bare-metal):\n"
        "  - Engine: Apple Virtualization.framework (IPSW oficial automático, sem --iso)\n"
        "\n"
        "Subcomandos:\n"
        "  create [opções]            Baixa IPSW oficial, cria VM e aplica perfil selecionado\n"
        "  bootstrap [opções]         Provisiona perfil modular na VM existente\n"
        "  destroy [--force]          Remove a VM e seu armazenamento\n"
        "  --start, -s, start, up     Inicia a VM sob demanda\n"
        "  --stop, -c, stop, down     Desliga a VM\n"
        "  --restart, -r, restart     Reinicia a VM\n"
        "  ps, -ps, --list [-a]       Lista VMs em tabela\n"
        "  --status, status, info     Exibe status detalhado\n"
        "  --console, console         Abre o console serial da VM\n"
        "  ip                         Exibe o IP resolvido da VM\n"
        "  ssh [...]                  Conecta via SSH ou executa comando remoto\n"
        "  --root | -u, --user <u>    Conecta como root ou usuário específico\n"
        "\n"
        "Perfis (create/bootstrap):\n"
        "  --shell/--no-shell | --setup[=receita]/--no-setup | --profile/--no-profile\n"
        "  --editors[=lista]/--no-editors | --vault/--no-vault | --none | --with <camadas>"
    ),
    "vms": (
        "Uso: vms [ps|--list]\n"
        "\n"
        "Lista em tabela unificada todas as VMs e containers do host atual."
    ),
    "virt": (
        "Uso: virt [subcomando] [argumentos...]\n"
        "\n"
        "Despachante unificado da VM nativa do SO atual (bare-metal):\n"
        "  - FreeBSD -> fb       - Linux   -> lx      - OpenBSD -> ob\n"
        "  - NetBSD  -> nb       - illumos -> ix      - macOS   -> mx\n"
        "  - Windows -> wn"
    ),
    "fbc": (
        "Uso: fbc [-n <nome>] [subcomando] [argumentos...] (alias: freebsd-container)\n"
        "\n"
        "Orquestrador nativo de FreeBSD Jails via BastilleBSD (exclusivo FreeBSD):\n"
        "\n"
        "Subcomandos:\n"
        "  create [nome] [release] [ip] [opções]  Cria Jail FreeBSD configurada\n"
        "  bootstrap [nome] [opções]              Aplica perfil (shell/profile/setup/vault) na Jail\n"
        "  destroy [nome]                         Remove a Jail Bastille\n"
        "  --start, -s, start, up                 Inicia a Jail\n"
        "  --stop, -c, stop, down                 Para a Jail\n"
        "  --restart, -r, restart                 Reinicia a Jail\n"
        "  ps, -ps, --list [-l]                   Lista Jails em tabela padronizada\n"
        "  --status, status, info                 Status nativo completo do Bastille\n"
        "  --console, console, shell              Abre shell/console da Jail (padrão: não-root)\n"
        "  exec <cmd...>                          Executa comando dentro da Jail\n"
        "  --pwd, -C [cmd...]                     Abre sincronizado no $PWD compartilhado (opt-in)\n"
        "  ip, --ip                               Exibe o IP resolvido da Jail\n"
        "  ssh [...]                              Conecta via SSH na Jail\n"
        "  [cmd...]                               Sem args abre console; com args executa\n"
        "  -n, --name <nome>                      Seleciona Jail (com >1 e sem -n, lista para escolher)\n"
        "  --root | -u, --user <usuario>          Entra ou cria com usuário específico (padrão: freebsd)\n"
        "\n"
        "Perfis e Compartilhamento (opt-in em containers):\n"
        "  --shell/--no-shell | --setup[=receita]/--no-setup | --profile/--no-profile\n"
        "  --editors[=lista]/--no-editors | --vault/--no-vault | --none | --with <camadas>\n"
        "  --share [dir] (nullfs RW) | --share-ro [dir] (nullfs RO) | --no-share"
    ),
    "lxc": (
        "Uso: lxc [-n <nome>] [--distro <d>] [subcomando] [argumentos...] (alias: linux-container)\n"
        "\n"
        "Orquestrador cross-OS de containers Linux (out-of-the-box):\n"
        "  - Linux:   Incus (debian [padrão], devuan, rocky, alpine, arch ou artix - dinâmico)\n"
        "  - FreeBSD: Linux Jail via Linuxulator (devuan [padrão], alpine ou artix + OpenRC, zero systemd)\n"
        "  - OmniOS:  LX-branded Zone (brand=lx, devuan [padrão], alpine ou artix + OpenRC, zero systemd)\n"
        "\n"
        "Subcomandos:\n"
        "  create [nome] [imagem] [opções]  Cria container Linux\n"
        "  bootstrap [nome] [opções]        Aplica perfil (shell/profile/setup/vault)\n"
        "  destroy [nome]                   Remove container\n"
        "  --start, -s, start, up           Inicia o container\n"
        "  --stop, -c, stop, down           Para o container\n"
        "  --restart, -r, restart           Reinicia o container\n"
        "  ps, -ps, --list [-l]             Lista containers em tabela padronizada\n"
        "  --status, status, info           Status nativo completo\n"
        "  --console, console, shell        Abre shell/console do container (padrão: não-root)\n"
        "  exec <cmd...>                    Executa comando dentro do container\n"
        "  --pwd, -C [cmd...]               Abre sincronizado no $PWD compartilhado (opt-in)\n"
        "  ip, --ip                         Exibe o IP resolvido do container\n"
        "  ssh [...]                        Conecta via SSH no container\n"
        "  [cmd...]                         Sem args abre shell; com args executa\n"
        "  -n, --name <nome>                Seleciona container (com >1 e sem -n, lista para escolher)\n"
        "  --root | -u, --user <usuario>    Entra ou cria com usuário específico (padrão: distro)\n"
        "\n"
        "Perfis e Compartilhamento (opt-in em containers):\n"
        "  --shell/--no-shell | --setup[=receita]/--no-setup | --profile/--no-profile\n"
        "  --editors[=lista]/--no-editors | --vault/--no-vault | --none | --with <camadas>\n"
        f"  --distro <{spec.format_distro_choices(spec.CONTAINER_DISTROS)}> (Linux) | "
        f"<{spec.format_distro_choices(spec.CONTAINER_OPENRC_DISTROS)}> (FreeBSD/OmniOS)\n"
        "  --share [dir] (RW) | --share-ro [dir] (RO) | --no-share"
    ),
    "ixc": (
        "Uso: ixc [-n <nome>] [subcomando] [argumentos...] (alias: illumos-container)\n"
        "\n"
        "Orquestrador nativo de illumos UNIX Zones (exclusivo OmniOS/illumos):\n"
        "\n"
        "Subcomandos:\n"
        "  create [nome] [brand] [opções]  Cria Zone nativa (padrão: sparse/lipkg)\n"
        "  bootstrap [nome] [opções]       Aplica perfil (shell/profile/setup/vault) na Zone\n"
        "  destroy [nome]                  Remove a Zone\n"
        "  --start, -s, start, up          Inicia a Zone\n"
        "  --stop, -c, stop, down          Para a Zone\n"
        "  --restart, -r, restart          Reinicia a Zone\n"
        "  ps, -ps, --list [-l]            Lista Zones em tabela padronizada\n"
        "  --status, status, info          Status nativo completo (zoneadm/zadm)\n"
        "  --console, console, shell       Abre shell/login na Zone (zlogin, padrão: não-root)\n"
        "  exec <cmd...>                   Executa comando dentro da Zone\n"
        "  --pwd, -C [cmd...]              Abre sincronizado no $PWD compartilhado (opt-in)\n"
        "  [cmd...]                        Sem args abre login; com args executa\n"
        "  -n, --name <nome>               Seleciona Zone (com >1 e sem -n, lista para escolher)\n"
        "  --root | -u, --user <usuario>   Entra ou cria com usuário específico (padrão: omnios)\n"
        "\n"
        "Perfis e Compartilhamento (opt-in em containers):\n"
        "  --shell/--no-shell | --setup[=receita]/--no-setup | --profile/--no-profile\n"
        "  --editors[=lista]/--no-editors | --vault/--no-vault | --none | --with <camadas>\n"
        "  --share [dir] (lofs RW) | --share-ro [dir] (lofs RO) | --no-share"
    ),
    "container": (
        "Uso: container [subcomando] [argumentos...] (alias: cntr)\n"
        "\n"
        "Despachante unificado de containers de sistema:\n"
        "  - No Linux:          Incus (lxc)\n"
        "  - No FreeBSD:        BastilleBSD (fbc) e Linuxulator (lxc)\n"
        "  - No OmniOS/illumos: Zones nativas (ixc) e LX-branded Zones (lxc)\n"
        "  - No macOS:          Apple container CLI (quando presente)\n"
        "\n"
        "Execute 'lxc --help', 'fbc --help' ou 'ixc --help' para opções detalhadas."
    ),
})

_VM_EXTRA_OPTS: Mapping[str, str] = _compat.frozen_mapping({
    "lx": f"--distro <{spec.format_distro_choices(spec.VM_DISTROS)}> | --version <ver> | --no-verify",
    "fb": "--fs <ufs|zfs> | --version <ver> | --no-verify",
})


def _render_vm_help(cmd: str, alias: str, label: str) -> str:
    """Format the shared multi-platform VM orchestrator usage block.

    Args:
        cmd: Short command name (`lx`, `fb`, `ob`, `nb`, `ix`, `wn`).
        alias: Long command alias (for example, `linux` or `illumos`).
        label: Human-readable guest OS label shown in the header.

    Returns:
        Formatted help text without a trailing newline.
    """
    extra_opts = _VM_EXTRA_OPTS.get(cmd, "--version <ver> | --no-verify")
    return (
        f"Uso: {cmd} [-n <nome>] [subcomando] [argumentos...] (alias: {alias})\n"
        "\n"
        f"Orquestrador multiplataforma da Máquina Virtual {label} (exclusivo bare-metal):\n"
        "  - FreeBSD: Bhyve (vm-bhyve)     - Linux: KVM/QEMU (virsh)\n"
        "  - Windows: QEMU (WHPX)              - macOS: QEMU (-accel hvf)\n"
        "  - OpenBSD: vmm(4) (vmctl)       - NetBSD: QEMU (-accel nvmm)\n"
        "  - OmniOS/illumos: Bhyve (zadm)\n"
        "\n"
        "Subcomandos:\n"
        "  create [opções]            Baixa imagem oficial, cria VM e aplica perfil selecionado\n"
        "  bootstrap [opções]         Provisiona perfil modular na VM existente\n"
        "  destroy [--force]          Remove a VM e seu armazenamento\n"
        "  --start, -s, start, up     Inicia a VM sob demanda\n"
        "  --stop, -c, stop, down     Desliga a VM\n"
        "  --restart, -r, restart     Reinicia a VM\n"
        "  ps, -ps, --list [-a]       Lista VMs em tabela (-a inclui outros tipos)\n"
        "  --status, status, info     Exibe status detalhado do backend nativo\n"
        "  --console, console         Abre o console serial direto da VM\n"
        "  ip                         Exibe o IP resolvido da VM\n"
        "  snapshot [create|list|restore|delete] [nome]  Gerencia snapshots\n"
        "  push|pull|cp <orig> <dest> Copia arquivos (use ':' no remoto em cp)\n"
        "  forward <porta|l:r>        Abre túnel SSH para porta da VM\n"
        "  clone <novo> | resize      Clona via CoW ou redimensiona RAM/CPU/disco\n"
        "  gui | prune                Abre viewer VNC/SPICE ou limpa cache\n"
        "  ssh [...]                  Conecta via SSH ou executa comando remoto\n"
        "  --pwd, -C [cmd...]         Abre sincronizado no $PWD do host (opt-in; padrão: $HOME)\n"
        "  [cmd...]                   Sem argumentos abre shell; com argumentos executa\n"
        "  -n, --name <nome>          Seleciona instância (com >1 e sem -n, lista para escolher)\n"
        "  --root | -u, --user <usuario>  Conecta como root ou usuário específico\n"
        "\n"
        "Perfis (create/bootstrap):\n"
        "  --shell/--no-shell | --setup[=receita]/--no-setup | --profile/--no-profile\n"
        "  --editors[=lista]/--no-editors | --vault/--no-vault | --none | --with <camadas>\n"
        "  --gui, -g | --cli          Modo gráfico (VNC/SPICE) ou serial headless (padrão: --cli)\n"
        f"  {extra_opts}\n"
        "  --share [dir] | --share-ro [dir] | --no-share (alias: --no-nfs)"
    )


_TOPIC_OS_ICON: Mapping[str, str] = _compat.frozen_mapping({
    "lx": "linux",
    "lxc": "linux",
    "fb": "freebsd",
    "fbc": "freebsd",
    "ob": "openbsd",
    "nb": "netbsd",
    "ix": "illumos",
    "ixc": "illumos",
    "wn": "windows",
    "mx": "macos",
    "ad": "android",
})

_SECTION_PREFIXES: tuple[str, ...] = (
    "Subcomandos:",
    "Perfis (",
    "Perfis e ",
)

_OS_ROW_PREFIXES: tuple[tuple[str, str], ...] = (
    ("  - FreeBSD", "freebsd"),
    ("  - Linux", "linux"),
    ("  - Windows", "windows"),
    ("  - macOS", "macos"),
    ("  - OpenBSD", "openbsd"),
    ("  - NetBSD", "netbsd"),
    ("  - OmniOS/illumos", "illumos"),
    ("  - illumos", "illumos"),
    ("  - No Linux:", "linux"),
    ("  - No FreeBSD:", "freebsd"),
    ("  - No OmniOS/illumos:", "illumos"),
    ("  - No macOS:", "macos"),
)


def _decorate_help(text: str, icon_key: str) -> str:
    """Apply 3-tier terminal styling to rendered help TEXT.

    Args:
        text: Plain help body without trailing newline.
        icon_key: Command or topic key used to select an OS BMP glyph.

    Returns:
        Plain text on pipes/NO_COLOR, colored headers on ANSI TTYs, and
        BMP OS glyph anchors on rich PTYs.
    """
    tier = _ui.ui_tier()
    if tier == "plain":
        return text
    bold_cyan = _ui.ANSI_COLORS["cyan"]
    red = _ui.ANSI_COLORS["red"]
    reset = _ui.ANSI_COLORS["reset"]
    use_icons = tier == "rich"
    os_name = _TOPIC_OS_ICON.get(icon_key, "")
    header_icon = _ui.os_icon(os_name, fallback_os=os_name, raw=True) if (use_icons and os_name) else ("\uf108 " if use_icons else "")
    host_isa = _isa.detect_host_isa()
    topic_compat = _isa.check_compat(icon_key, host_isa) if icon_key in ("lx", "lxc", "fb", "fbc", "ob", "nb", "ix", "ixc", "wn") else _isa.CompatResult("OK", "")
    out_lines: list[str] = []
    for idx, line in enumerate(text.splitlines()):
        if idx == 0 and line.startswith("Uso: "):
            if topic_compat.status != "OK":
                out_lines.append(f"{bold_cyan}{header_icon}{line}{reset} {red}[incompatível: {topic_compat.reason}]{reset}")
            else:
                out_lines.append(f"{bold_cyan}{header_icon}{line}{reset}")
            continue
        if any(line.startswith(pfx) for pfx in _SECTION_PREFIXES):
            out_lines.append(f"{bold_cyan}{line}{reset}")
            continue
        if "--distro <" in line and icon_key in ("lx", "lxc"):
            distro_notes: list[str] = []
            for dname in ("debian", "devuan", "rocky", "almalinux", "fedora", "alpine", "arch", "artix", "gentoo", "void", "chimera"):
                if dname in line:
                    dc = _isa.check_compat(dname, host_isa)
                    if dc.status != "OK":
                        distro_notes.append(f"{red}{dname}: {dc.reason}{reset}")
            if distro_notes:
                line = f"{line} ({'; '.join(distro_notes)})"
            out_lines.append(line)
            continue
        if use_icons:
            replaced = False
            for prefix, row_os in _OS_ROW_PREFIXES:
                if line.startswith(prefix):
                    glyph = _ui.os_icon(row_os, fallback_os=row_os, raw=True)
                    out_lines.append(line.replace("  - ", f"  {glyph}", 1))
                    replaced = True
                    break
            if replaced:
                continue
        out_lines.append(line)
    return "\n".join(out_lines)


def render_help(
    topic: str, cmd: str = "", alias: str = "", label: str = ""
) -> str:
    """Render the help text for TOPIC.

    Args:
        topic: Help topic key (`vm`, `ad`, `mx`, `vms`, `virt`, `fbc`, `lxc`,
            `ixc`, or `container`).
        cmd: Short command name required when TOPIC is `vm`.
        alias: Long alias name required when TOPIC is `vm`.
        label: Guest OS label required when TOPIC is `vm`.

    Returns:
        Formatted help string without a trailing newline.

    Raises:
        ValueError: When TOPIC is unknown or `vm` lacks CMD, ALIAS, or LABEL.
    """
    if topic == "vm":
        if not cmd or not alias or not label:
            raise ValueError("Tópico 'vm' exige cmd, alias e label.")
        return _decorate_help(_render_vm_help(cmd, alias, label), cmd)
    text = _STATIC_HELP.get(topic)
    if text is None:
        raise ValueError(f"Tópico de ajuda desconhecido: '{topic}'.")
    return _decorate_help(text, topic)
