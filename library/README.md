# 📚 library/ — Biblioteca Padrão de Funções & Dispatchers

Esta pasta fornece o runtime modular compartilhado (`0644`, carregado via `source`) do **Universal Shell Environment**, organizado no padrão **Dispatcher na raiz + Subpasta coesa** para carregamento direto e _lazy_.

---

## 📁 Dispatchers de Domínio (Raiz de `library/`)

- **`_compat.py`**: Camada compartilhada (`0644`, sem shebang, Python `3.11+` stdlib, sincronizada em modo _opt-in_ de `Template/.scripts/_compat.py` via `# template:sync`) de **aprimoramento progressivo por detecção de capacidades em tempo de execução (estilo `IFUNC`)**, consumida por `_archive/`, `_hyp/` e `_sys/`. Centraliza `MIN_PYTHON`, `configure_utf8_stdio`, `configure_lazy_imports`, `open_zstd` / `HAS_TARFILE_ZSTD`, `safe_tar_filter` (excluindo `3.11.4`), `is_junction`, `process_cpu_count`, `frozen_mapping`, `copy_file`, `move_path`, `walk_dir` e o snapshot `capabilities()`, ativando primitivas nativas de `3.12+` a `3.15+` com fallback transparente em `3.11`.
- **`functions.sh`** ➔ `library/functions/`
    - **`functions/git.sh`**: Sincronização resiliente multi-repositório (`update-git` / `upgit`, `push-git` / `psgit`, `_git_pull_resilient` com resolução de `.git` gitlink em submódulos e proteção `0700`/`0600` no `Vault`) e integração híbrida Git/Game of Trees (`vcs-status`, `vcs-diff`, `got-init`).
    - **`functions/utils.sh`**: Utilitários POSIX de sessão (`clean-cache`, `take-dir`, `cd-git-root`, `hist-search`).
    - **`functions/_archive/`**: Pacote interno Python `3.11+` (stdlib, `0644`, standalone e sem bytecode) que unifica coleta Git/fallback, perfis `default`/`lean`/`code`, orçamento `-S`/`-B`/`--fit` (Pareto), empacotamento determinístico em 12 formatos e extração segura em duas passadas (bloqueio de _zip-slip_, symlinks/hardlinks escapando do destino e nós especiais), compartilhado com `target/windows/powershell/lib/archive.ps1`.
    - **`functions/archive.sh`**: Wrapper POSIX fino (_lazy_) para `make-archive` / `mkar`, `extract-archive` / `extract` / `x` e atalhos `mkzip`..`mktZ`/`mktz`, mantendo `_mkar_format_extension` zero-fork, cartão `-i`/`--info`, `PYTHON_LAZY_IMPORTS=all` e verificação/fallback de `python3 >= 3.11`.
- **`system.sh`** ➔ `library/system/`
    - **`system/_sys/`**: Pacote interno Python `3.11+` (stdlib, `0644`, standalone e sem bytecode, apoiado por `_compat.py`) com a lógica pura de `wifi.py` (coleta `WIFI_*` sem `eval`, `0600` e escape XML/`wpa_supplicant`), `network.py` (resolução multi-SO de interfaces/serviços, parsing de rotas/DNS, PowerShell escapado e FreeBSD Ports), `restore.py` (detecção multi-SO/FS, validação VSS e planejamento de poda), `firewall.py` (macros `pf.conf`, validação estrita de portas/âncoras/IP/CIDR/hostname) e `cli.py`.
    - **`system/common.sh`**: Ponte POSIX compartilhada (UTF-8 forçado, `PYTHON_LAZY_IMPORTS=all`, encaminhamento explícito de variáveis de ambiente, fallback para `Setup/common/cli/python-runtime.sh` e helpers `_sys_get_os`/`_sys_get_virt_env`), com suporte a _sourcing_ isolado sem carregar `system.sh`.
    - **`system/packages.sh`**: Abstração multi-SO de gerenciadores de pacotes (`update-system`, `update-agy`/`upagy`, `update-pacman`/`apt`/`dnf`/`tdnf`/`zypper`/`xbps`/`apk`/`pkg`/`pkg-add`/`pkgin`/`ips`/`brew`/`mas`/`aur`/`flatpak`/`snap`/`emerge`/`nix`/`eopkg`/`slackpkg`/`guix`/`opkg`), com separação de escopo `--system` (`_as_root`) e `--user` no Flatpak.
    - **`system/tools.sh`**: Orquestrador oportunista de ferramentas globais de linguagem e CLIs (`update-tools`/`uptls`, `update-npm`/`upnpm`, `update-pnpm`/`uppnpm`, `update-bun`/`upbun`, `update-deno`/`updeno`, `update-uv`/`upuv`, `update-pipx`/`uppipx`, `update-rustup`/`uprust`, `update-cargo`/`upcargo`, `update-go`/`upgo`, `update-zig`/`upzig`, `update-gem`/`upgem`, `update-composer`/`upcomposer`, `update-mise`/`upmise`).
    - **`system/network.sh`**: Wrapper POSIX fino (_lazy_, delegando lógica pura a `_sys/wifi.py` e `_sys/network.py`) para credenciais Wi-Fi (`update-wifi`, `update-network`), alternador multiplataforma de uplink (`net-switch` / `net-use` / `nsw`, `use-*` / `sw-*`), árvore FreeBSD Ports (`update-ports`) e VM Bhyve Linux (`update-linux` / `uplx` / `updeb`).
    - **`system/restore.sh`**: Wrapper POSIX fino (_lazy_, delegando a `_sys/restore.py`) para pontos de restauração nativos multi-SO/FS 1-para-1 (`restore-point` / `rp`, `zfs-checkpoint`, `be-save`, `checkpoint`) em `zfs-bectl`, `zfs-beadm`, `zfs-snapshot`, `btrfs-snapper`, `btrfs-subvol`, `apfs-tmutil` e `ntfs-vss`.
    - **`system/firewall.sh`**: Wrapper POSIX fino (_lazy_, delegando a `_sys/firewall.py`) para gestão interativa do firewall PF no FreeBSD/OpenBSD, âncoras efêmeras `dev/*`, inspeção `pflog0` e tabela `<bruteforce>` (`pf-status`, `pf-open`, `pf-close`, `pf-log`, `pf-unban`).
    - **`system/lifecycle.sh`**: Orquestração em árvore (`update-all` / `upall`, `update-packages` / `uppm`, `update-environment` / `upenv`, `clean-system`, `poweroff`, `reboot`).
- **`ecosystem.sh`** ➔ `library/ecosystem/`
    - **`ecosystem/setup.sh`**: Atualização e despacho do Universal Setup (`update-setup` / `upstp`, `setup-run` / `setup`).
    - **`ecosystem/shell.sh`**: Auto-atualização, reinstalação e benchmark do Shell (`update-shell`, `reinstall-shell`, `bench-shell`).
    - **`ecosystem/profile.sh`**: Sincronização do Profile e extensões de IDE (`update-profile`, `sync-extensions`).
    - **`ecosystem/editors.sh`**: Atualizadores da Suíte de Editores (`update-editors`, `update-emacs-modes`, gerenciamento automático de junction `.vim` no Windows).
- **`hypervisor.sh`** ➔ `library/hypervisor/`
    - **`hypervisor/_hyp/`**: Pacote interno Python `3.11+` (stdlib, `0644`, standalone e sem bytecode) com a lógica pura (`defaults.py`, `cpu.py`, `profile.py`, `ops.py`, `images.py`, `listing.py`, `help_text.py` e `cli.py`), reutilizado também por `target/freebsd/bhyve.sh`.
    - **`hypervisor/freebsd.lua`**: Helper nativo em FreeBSD `flua` (`0644`, invocado via `/usr/libexec/flua`, Lua 5.4 `style.lua(9)`) usando `jail(3lua)`, `lfs`, `posix.sys.stat` e `ucl` para inspeção de jails, alocação de IP em `192.168.10.10..250`, checagem `/dev/vmm` e listagem de diretórios `vm-bhyve`/Linuxulator com fallback transparente para `_hyp/`/`jls`.
    - **`hypervisor/common.sh`**: Ponte Python/Shell (UTF-8 forçado, `PYTHON_LAZY_IMPORTS=all`, encaminhamento explícito de variáveis de ambiente para compatibilidade com FreeBSD `/bin/sh` e fallback sob demanda para `Setup/common/cli/python-runtime.sh`), ponte `flua`, seleção interativa em `stderr` e helpers de transporte SSH/TTY.
    - **`hypervisor/ops.sh`**: Wrappers finos de cópia (`cp`/`push`/`pull`), snapshots, `forward`, `resize`, atualização de `.env` e `prune`.
    - **`hypervisor/backends.sh`**: Dispatchers por engine de VM (KVM/`virsh`, Bhyve/`vm`, OpenBSD `vmctl`, QEMU/`lume`/`tart`, illumos `zadm`/`zoneadm` e Hyper-V).
    - **`hypervisor/managers.sh`**: Orquestradores multiplataforma por SO (`linux`/`lx`, `freebsd`/`fb`, `openbsd`/`ob`, `netbsd`/`nb`, `illumos`/`ix`, `windows`/`wn`, `macos`/`mx`, `android`/`ad`, `vms` e `virt`), com `--distro debian|rocky|alpine` em `lx` e override de login via `--root` e `-u`/`--user`.
    - **`hypervisor/containers.sh`**: Orquestradores de containers (`fbc`, `lxc`, `ixc`, `cntr`) sobre BastilleBSD, FreeBSD Linuxulator, Incus e Solaris/illumos Zones (OpenRC, `--distro devuan|alpine` também em LX Zones e resolução dinâmica de imagens). Criam usuário padrão não-root (inclusive em `--virgin`) com paridade `sudo` + `doas` sem senha onde disponíveis (`pfexec` em `zone`, desabilitada em `--server` em favor de `persist`/senha), subcomandos `shell`/`exec`, `--pwd`/`-C` opt-in, fallback seguro para `root` em containers legados e override `--root`/`-u`/`--user`.

---

## 💻 Dispatcher Desktop (`SHELL_CONTEXT=desktop` Exclusivo)

O dispatcher **`desktop.sh`** só é carregado pelo bootstrap (`shell.sh`, `install.sh` e RCs) quando `SHELL_CONTEXT=desktop`, mantendo contextos `server` e `container` com overhead zero:

- **Carregamento Direto (`library/desktop/`):**
    - **`desktop/detect.sh`**: Sondagem gráfica desacoplada de Desktop Environments (11 DEs), esquema Dark/Light (XDG Portal / D-Bus / GSettings / KDE), temas GTK/Qt, cursores e pipelines Wayland/X11.
    - **`desktop/theme.sh`**: Aplicação somente-leitura de tema em sessão (`_desktop_apply_theme_context`), além do propagador `_propagate_session_theme_env` reservado a `install.sh` e comandos explícitos de sessão (`session.sh`).
    - **`desktop/emacs.sh`**: Gerenciamento completo de socket/daemon Emacs (`EMACS_SOCKET_NAME`, `_emacs_*`, `emacs-*` e aliases `ek..esh`).
    - **`desktop/apps.sh`**: Restauração defensiva de cursor (`_restore_tty_cursor`), wrappers de editores TUI/GUI (`nvim`, `hx`, `micro`, `open-kate`..`open-zed`), aplicativos desktop e abridor inteligente (`open-smart` / `open` / `o`).
- **Carregamento _Lazy_ (`library/desktop/`):**
    - **`desktop/device.sh`**: Gestão de servidores pessoais/corporativos (`personal-server`, `venture-server`), chaves SSH do Vault e montagem MTP/ADB em `~/Device` (`mount-device`, `umount-device`).
    - **`desktop/kiosk.sh`**: Lançadores efêmeros multi-TTY (`graphical-launcher` / `gui`, `wgui`, `xgui`) e sessões Emacs OS (`ewm`, `wewm`, `xewm`).
    - **`desktop/session.sh`**: Orquestração completa de sessões gráficas (`window-manager` / `wm`, `wwm`, `xwm`), barra `wwm-bar`, pipeline tipográfico `_resolve_desktop_font` e cursores `_setup_cursor_env`.

Os scripts desta pasta mantêm compatibilidade com `zsh`, `bash`, FreeBSD `sh` e OpenBSD `ksh` (sem bashisms); `functions/archive.sh`, `hypervisor/` e `system/{network,restore,firewall}.sh` delegam a lógica pura aos pacotes internos `_archive/`, `_hyp/` e `_sys/` (apoiados por `_compat.py`) em Python `3.11+` (stdlib), preservando wrappers finos.
