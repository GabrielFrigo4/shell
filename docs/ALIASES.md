# 🗺️ Dicionário de Comandos Públicos, Aliases & Variáveis

O **Universal Shell Environment** adota uma convenção estrita de nomenclatura para garantir máxima previsibilidade e manter o autocompletion limpo:

- 🌐 **`kebab-case` (ou termo único) = Comandos Públicos:** Utilitários e atalhos desenhados para invocação interativa pelo usuário.
- 🔒 **`_snake_case` (prefixo `_`) = Helpers Privados:** Funções internas de bootstrapping e infraestrutura que não poluem o autocompletion.
- 🏛️ **`SNAKE_CASE` maiúsculo = Variáveis de Ambiente:** Configurações e caminhos canônicos exportados para a sessão.

### 🖥️ Padrão Universal de Nomenclatura & Simetria de Display Server

Para ferramentas e comandos com ciclo de vida gráfico, o ecossistema segue a simetria canônica em três camadas:

| Camada               | Padrão Sintático   | Papel & Comportamento                                                                  | Exemplos                                                                               |
| :------------------- | :----------------- | :------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------- |
| **Função Universal** | `<função>`         | Autoseleção inteligente (Wayland com fallback para X11 via `_dispatch_display_server`) | `window-manager`, `graphical-launcher`, `emacs-window-manager`                         |
| **Função Wayland**   | `<função>-wayland` | Especialização forçada para Wayland nativo                                             | `window-manager-wayland`, `graphical-launcher-wayland`, `emacs-window-manager-wayland` |
| **Função X11**       | `<função>-x11`     | Especialização forçada para X11 / Xenocara                                             | `window-manager-x11`, `graphical-launcher-x11`, `emacs-window-manager-x11`             |
| **Alias Universal**  | `<comando>`        | Atalho ergonômico para a função universal                                              | `wm`, `win`, `gui`, `ewm`, `ew`                                                        |
| **Alias Wayland**    | `w<comando>`       | Atalho ergonômico com prefixo `w` para Wayland                                         | `wwm`, `way`, `wgui`, `wewm`, `wew`                                                    |
| **Alias X11**        | `x<comando>`       | Atalho ergonômico com prefixo `x` para X11                                             | `xwm`, `xorg`, `x11`, `xgui`, `xewm`, `xew`, `exwm`                                    |

> [!NOTE]
> O uso do sufixo nas funções canônicas (`-wayland` e `-x11`) garante que a tecla `<TAB>` no terminal autocomplete para a raiz comum e liste todas as variantes lado a lado, enquanto os prefixos `w` e `x` nos aliases proporcionam máxima velocidade de digitação sem poluir comandos essenciais do sistema operacional.

---

## 1. ⚙️ Shell, Ambiente & Vault (Universais)

| Comando / Alias                              | Descrição                                                                                                                                | Compatibilidade |
| :------------------------------------------- | :--------------------------------------------------------------------------------------------------------------------------------------- | :-------------- |
| `update-setup` / `upstp` / `setup`           | Atualiza o clone local do Setup (`git pull` sem rodar receitas) ou dispara `setup.sh`                                                    | Universal       |
| `update-shell` / `upsh`                      | Atualiza o repositório ativo do shell (`$SHELL_REPO_DIR` ou `/usr/local/share/shell`), limpa cache e recarrega.                          | Universal       |
| `update-editors` / `uped`                    | Atualiza as configurações residentes ativas dos editores (`~/.emacs.d`, `~/.config/nvim`, etc.).                                         | Universal       |
| `update-emacs-modes` / `upmodes`             | Sincroniza diretamente os submódulos Elisp locais (`~/.emacs.d/usr/local/*`) com o upstream remoto.                                      | Universal       |
| `update-profile` / `uprc` / `sync-profile`   | Atualiza o repositório do profile (`~/.config/profile`), reaplica dotfiles/skills e recarrega `~/.profile`.                              | Universal       |
| `sync-extensions` / `upext`                  | Sincroniza em lote ou exporta extensões declaradas de IDE (VS Code, Antigravity, VSCodium).                                              | Universal       |
| `reinstall-shell` / `resh`                   | Reexecuta o instalador `install.sh` preservando o contexto ativo (`desktop`, `server`, etc.).                                            | Universal       |
| `update-vault` / `upvt`                      | Sincroniza o repositório do cofre (`~/.local/share/vault`) e recarrega chaves SSH sem duplicatas.                                        | Universal       |
| `vault-keys` / `vault-ssh-config`            | Sincroniza chaves SSH de `keys/ssh/*.key` no `ssh-agent` e atualiza `~/.ssh/config.d/vault.conf`.                                        | Universal       |
| `vault-backup`                               | Gera backup seguro do cofre de segredos sob demanda via `_vault_load_runtime`.                                                           | Universal       |
| `bench-shell` / `bsh` / `shell-bench`        | Mede a latência de inicialização dos shells (`zsh`, `bash`, `sh`, `ksh`, `fish`) e módulos isolados.                                     | Universal       |
| `userland [gnu \| bsd \| default \| status]` | Alterna ou inspeciona a precedência GNU vs. BSD no `$PATH` (`gnu`, `bsd`, `default`).                                                    | Universal       |
| `gnu` / `bsd` / `default`                    | Atalhos diretos para alternância rápida de userland na sessão ativa.                                                                     | Universal       |
| `runtime [modo \| status \| exec]`           | Alterna ou inspeciona `SHELL_RUNTIME` (`auto`, `native`, `compat`, `container`, `vm`).                                                   | Universal       |
| `runtime-exec [-m <modo>] <cmd>` / `rt`      | Executa comando na camada escolhida usando a cascata do SO (`linuxulator`, `bastille>jexec>podman`, `incus>podman>docker`, `vz`, `wsl`). | Universal       |
| `linux-compat <bin>` / `compat-run`          | Executa qualquer binário Linuxulator no FreeBSD isolado em E-cores dinâmicos, `nice -n 4` e limites Go.                                  | FreeBSD         |
| `path-front <dir>`                           | Insere um diretório no início do `$PATH` (prioridade máxima).                                                                            | Universal       |
| `path-back <dir>`                            | Insere um diretório no fim do `$PATH` (prioridade mínima).                                                                               | Universal       |
| `path-dedup`                                 | Remove diretórios duplicados do `$PATH` preservando a ordem original.                                                                    | Universal       |

---

## 2. 📝 Editores de Texto & Terminal

> [!NOTE]
> Os editores TUI nativos (`nvim`, `vim`, `hx`, `micro`) são invocados diretamente sem wrappers `open-*` redundantes.

| Comando Canônico / Alias                                     | Descrição                                                                                                       | Editor Alvo                                                                                           |
| :----------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------- | :---------------------------------------------------------------------------------------------------- |
| `editor [alvo]` / `e [alvo]`                                 | Abre o editor padrão configurado (se sem argumentos, abre `.`).                                                 | `$VISUAL` / `$EDITOR` (com cascata Neovim > Helix > Micro > Kakoune > Nano > EE > MG > Vim > MC > VI) |
| `open-helix` / `open-hx` / `oh` / `h [alvo]`                 | Abre o Helix no diretório ou arquivo especificado (padrão: `.`), restaurando o cursor.                          | `hx` (com wrapper defensivo de cursor)                                                                |
| `open-code` / `oc [alvo]`                                    | Abre o VS Code no diretório ou arquivo especificado (padrão: `.`).                                              | `code` / `vscode`                                                                                     |
| `open-codium` / `ocm [alvo]`                                 | Abre o VSCodium no diretório ou arquivo especificado (padrão: `.`).                                             | `codium`                                                                                              |
| `open-antigravity` / `open-ant` / `oa [alvo]`                | Abre o Antigravity IDE (padrão: `.`).                                                                           | `antigravity-ide`                                                                                     |
| `agy [args]`                                                 | Despachante universal do Antigravity CLI governado por `SHELL_RUNTIME`.                                         | `agy-compat` / `agy-bhyve` / `agy-container` / `agy-native`                                           |
| `agy-native [args]`                                          | Executa `agy` diretamente no host sem encapsulamento compat/VM.                                                 | `command agy`                                                                                         |
| `agy-compat` / `agy-cp`                                      | Executa `agy` via `linux-compat` no FreeBSD Linuxulator com tuning Go e E-cores dinâmicos.                      | `target/freebsd/compat.sh`                                                                            |
| `agy-bhyve` / `agy-lx`                                       | Executa `agy` na VM Linux Bhyve via SSH sob demanda com paridade de diretório.                                  | `target/freebsd/bhyve.sh`                                                                             |
| `agy-container` / `agy-ct`                                   | Executa `agy` em container nativo da plataforma (`jail`, `incus`, `podman`, `zone`).                            | `runtime-exec -m container`                                                                           |
| `agy-kvm` / `agy-vz` / `agy-wsl`                             | Despacho explícito do `agy` para KVM/QEMU (Linux), Apple VZ (macOS) ou WSL2 (Windows).                          | `runtime-exec -m kvm \| vz \| wsl`                                                                    |
| `agy-continue` / `agyc`                                      | Retoma a conversa mais recente na CLI do Antigravity (`agy -c`).                                                | `agy -c`                                                                                              |
| `agy-auto` / `agy-danger` / `agya` / `agyd`                  | Executa o agy CLI aprovando ferramentas automaticamente.                                                        | `agy --dangerously-skip-permissions`                                                                  |
| `agy-continue-auto` / `agyca` / `agycd`                      | Retoma a conversa mais recente no agy CLI com auto-aprovação total de ferramentas.                              | `agy -c --dangerously-skip-permissions`                                                               |
| `agy-export` / `agy-exp` / `agye [opções]`                   | Exporta histórico do Antigravity CLI (`--list`, `--full`, `--with-artifacts`, `--bundle`, `--clip`, redação).   | `library/functions/agy-export.sh` + `.scripts/agy-export.py`                                          |
| `open-zed` / `oz [alvo]`                                     | Abre o Zed no diretório ou arquivo especificado (padrão: `.`).                                                  | `zed`                                                                                                 |
| `open-kate` / `ok [alvo]`                                    | Abre o Kate em segundo plano (padrão: `.`).                                                                     | `kate`                                                                                                |
| `open-geany` / `og [alvo]`                                   | Abre o Geany em segundo plano (padrão: `.`).                                                                    | `geany`                                                                                               |
| `emacs-start` / `es`                                         | Inicia o daemon do Emacs no socket canônico `EMACS_SOCKET_NAME`.                                                | `emacs --daemon="${EMACS_SOCKET_NAME}"` / `runemacs`                                                  |
| `emacs [args]`                                               | Espelha o binário via daemon: `emacs-client`, `-nw`/`-t` → `emacs-nw`, `-*` → binário.                          | `emacsclient` / `emacs`                                                                               |
| `emacs-kill` / `ek`                                          | Encerra daemons/instâncias Emacs com segurança (`_emacs_stop_daemon "all"` antes de matar órfãos).              | Emacs Daemon                                                                                          |
| `emacs-restart` / `er`                                       | Reinicia o daemon do Emacs (`emacs-kill && emacs-start`).                                                       | Emacs Daemon                                                                                          |
| `emacs-client` / `ec [args]` / `.scripts/emacs-client`       | Abre cliente Emacs GUI com sondagem de saúde (`timeout 2`) e recuperação segura do socket/daemon sem alvo fixo. | `emacsclient` / `.scripts/emacs-client`                                                               |
| `emacs-nw` / `en` / `enw [args]`                             | Abre o cliente Emacs no terminal (`emacsclient -t` no UNIX, `emacs -nw` no Windows) sem alvo padrão.            | `emacsclient -t` / `emacs -nw`                                                                        |
| `emacs-open` / `open-emacs` / `oe [alvo]`                    | Abre o Emacs GUI em segundo plano no alvo (padrão: `.`).                                                        | `emacsclient` / `emacsclientw`                                                                        |
| `emacs-open-nw` / `open-emacs-nw` / `oen` / `oenw [alvo]`    | Abre o Emacs no terminal (`emacsclient -t` no UNIX, `emacs -nw` no Windows) no alvo (padrão: `.`).              | `emacsclient -t` / `emacs -nw`                                                                        |
| `emacs-eshell` / `open-eshell` / `oes` / `esh [dir]`         | Abre o Aweshell/Eshell no Emacs (GUI ou terminal).                                                              | `emacsclientw` / `runemacs`                                                                           |
| `emacs-window-manager` / `ewm` / `ew`                        | Despacha o Emacs como Window Manager (prioriza Wayland, fallback para X11).                                     | `_dispatch_display_server emacs-window-manager`                                                       |
| `emacs-window-manager-wayland` / `wewm` / `wew`              | Inicia o Emacs como Window Manager puro em Wayland nativo (EAF / aweww).                                        | `emacs-window-manager-wayland`                                                                        |
| `emacs-window-manager-x11` / `xewm` / `xew` / `exwm` / `exw` | Inicia o Emacs como Window Manager Soberano X11 (EXWM via XELB / `xinit`).                                      | `emacs-window-manager-x11`                                                                            |

---

## 3. 🖥️ Aplicações Desktop & Navegadores (Família `o*` / `open-*`)

| Comando Canônico / Alias                                  | Descrição                                                                                           | Aplicação Alvo & Cascata de Fallback                                                                                                                                |
| :-------------------------------------------------------- | :-------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `open-smart` / `o [alvo]`                                 | Abre documentos e código no Emacs e diretórios/URLs no manipulador do SO.                           | Universal (`emacsclient` > `emacs -nw` > Explorer / `open` / `xdg-open`)                                                                                            |
| `open-vlc` / `ov [mídia]`                                 | Abre o reprodutor VLC em background (desacoplado) ou via `graphical-launcher` em Raw TTY.           | `vlc`                                                                                                                                                               |
| `open-mpv` / `om [mídia]`                                 | Abre o reprodutor multimídia MPV no terminal ou janela desacoplada.                                 | `mpv`                                                                                                                                                               |
| `open-wireshark` / `open-shark` / `os [captura]`          | Abre o analisador de pacotes de rede Wireshark em background.                                       | `wireshark`                                                                                                                                                         |
| `open-firefox` / `of [url]`                               | Abre o navegador Mozilla Firefox em background.                                                     | `firefox`                                                                                                                                                           |
| `open-browser` / `open-web` / `ow [url]`                  | Abre o navegador universal resolvendo estritamente a cascata de preferência de ponta a ponta.       | `google-chrome` / `google-chrome-stable` > `brave-browser` / `brave` > `chromium` / `chromium-browser` / `chrome` (FreeBSD) > `microsoft-edge` > `firefox` > Safari |
| `open-onlyoffice` / `oo [doc]`                            | Abre a suíte OnlyOffice Desktop Editors em background.                                              | `onlyoffice-desktopeditors` > `desktopeditors`                                                                                                                      |
| `open-libreoffice` / `ol [doc]`                           | Abre a suíte de produtividade LibreOffice em background.                                            | `libreoffice` > `soffice`                                                                                                                                           |
| `open-terminal` / `ot [dir]`                              | Abre uma nova janela de emulador de terminal desacoplada.                                           | UNIX: `konsole > kgx > gnome-terminal > xfce4-terminal > foot > alacritty > kitty > wezterm > xterm`; Windows: `wt.exe`                                             |
| `open-thunderbird` / `open-mail` / `omail` / `oth [args]` | Abre o cliente de e-mail Thunderbird desacoplado (evitando colisão de namespace com terminal `ot`). | `thunderbird`                                                                                                                                                       |
| `open-kate` / `ok [alvo]`                                 | Abre o editor Kate em segundo plano (padrão: `.`).                                                  | `kate`                                                                                                                                                              |
| `open-geany` / `og [alvo]`                                | Abre o Geany em segundo plano (padrão: `.`).                                                        | `geany`                                                                                                                                                             |
| `open-code` / `oc [alvo]`                                 | Abre o Visual Studio Code (padrão: `.`).                                                            | `code` / `vscode`                                                                                                                                                   |
| `open-codium` / `ocm [alvo]`                              | Abre o VSCodium (padrão: `.`).                                                                      | `codium`                                                                                                                                                            |
| `open-antigravity` / `open-ant` / `oa [alvo]`             | Abre o Google Antigravity IDE (padrão: `.`).                                                        | `antigravity-ide`                                                                                                                                                   |
| `open-zed` / `oz [alvo]`                                  | Abre o editor Zed (padrão: `.`).                                                                    | `zed`                                                                                                                                                               |
| `emacs-open` / `open-emacs` / `oe [alvo]`                 | Abre o Emacs GUI desacoplado no alvo (padrão: `.`).                                                 | `emacsclient` / `emacsclientw`                                                                                                                                      |

---

## 4. 📦 Atualização de Pacotes & Sistema Operacional

```mermaid
flowchart TD
    UPALL["🚀 update-all<br/><i>(Orquestrador Global / upall / u)</i>"]
    UPSYS["📦 update-system<br/><i>(Sistema Base / upsys)</i>"]
    UPPM["📦 update-packages<br/><i>(Extras / uppm)</i>"]
    UPTLS["🧰 update-tools<br/><i>(Ferramentas & CLIs / uptls)</i>"]
    UPENV["🏛️ update-environment<br/><i>(Ecossistema / upenv)</i>"]
    CLEANSYS["🧹 clean-system<br/><i>(Limpeza do Sistema / cleansys / clearsys / sysclean)</i>"]

    UPALL --> UPSYS
    UPALL --> UPPM
    UPALL --> UPTLS
    UPALL --> UPENV
    UPALL --> CLEANSYS
    UPPM -.->|se instalado| AUR["📦 update-aur<br/><i>(paru / yay)</i>"]
    UPPM -.->|se instalado| FLAT["📦 update-flatpak<br/><i>(Flatpak)</i>"]
    UPPM -.->|se instalado| SNAP["📦 update-snap<br/><i>(Snap)</i>"]
    UPPM -.->|se macOS| MAS["📦 update-mas<br/><i>(Mac App Store)</i>"]
    UPPM -.->|se Linux| LBR["📦 update-brew<br/><i>(Linuxbrew)</i>"]

    UPSYS --> DNF["update-dnf<br/><i>(Fedora / RHEL)</i>"]
    UPSYS --> TDNF["update-tdnf<br/><i>(Azure Linux / Photon)</i>"]
    UPSYS --> APT["update-apt<br/><i>(Debian / Ubuntu)</i>"]
    UPSYS --> MAN["update-pacman<br/><i>(Arch / MSYS2)</i>"]
    UPSYS --> PKG["update-pkg<br/><i>(FreeBSD)</i>"]
    UPSYS --> ADD["update-pkg-add<br/><i>(OpenBSD)</i>"]
    UPSYS --> IN["update-pkgin<br/><i>(NetBSD / SmartOS)</i>"]
    UPSYS --> IPS["update-ips<br/><i>(illumos IPS)</i>"]
    UPSYS --> BREW["update-brew<br/><i>(macOS)</i>"]
    UPSYS --> ZYP["update-zypper<br/><i>(OpenSUSE)</i>"]
    UPSYS --> XBPS["update-xbps<br/><i>(Void)</i>"]
    UPSYS --> APK["update-apk<br/><i>(Alpine)</i>"]
    UPSYS --> EMG["update-emerge<br/><i>(Gentoo)</i>"]
    UPSYS --> NIX["update-nix<br/><i>(NixOS)</i>"]
    UPSYS --> EOP["update-eopkg<br/><i>(Solus)</i>"]
    UPSYS --> GUIX["update-guix<br/><i>(GNU Guix)</i>"]
    UPSYS --> OPK["update-opkg<br/><i>(OpenWrt)</i>"]
    UPSYS --> SLK["update-slackpkg<br/><i>(Slackware)</i>"]
```

| Comando Canônico / Alias                                                                                               | Descrição                                                                                             | Escopo / Gerenciador                                                                          |
| :--------------------------------------------------------------------------------------------------------------------- | :---------------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------- |
| `update-all` / `upall` / `u`                                                                                           | **Orquestrador Global:** Árvore coordenada (`upsys` → `uppm` → `uptls` → `upenv` → `cleansys`).       | Universal                                                                                     |
| `update-system` / `upsys`                                                                                              | Atualiza os pacotes do sistema base detectando a distribuição nativa (+ Ports no FreeBSD).            | Universal                                                                                     |
| `update-packages` / `uppm`                                                                                             | Atualiza gerenciadores extras não-sistema (AUR, Linuxbrew, Flatpak, Snap, MAS, AppImage).             | Universal                                                                                     |
| `update-tools` / `uptls`                                                                                               | Orquestrador oportunista de ferramentas globais (`npm`, `uv`, `rustup`, `cargo`, `go`, `agy`).        | Universal                                                                                     |
| `update-environment` / `upenv`                                                                                         | Sincroniza os repositórios residentes do Universal Environment (`upstp`/`upsh`/`upvt`/`uped`/`uprc`). | Universal                                                                                     |
| `update-npm` / `upnpm`                                                                                                 | Atualiza pacotes globais do npm (`npm update -g`) com elevação automática se necessário.              | Universal                                                                                     |
| `update-pnpm` / `uppnpm`                                                                                               | Atualiza pacotes globais via pnpm (`pnpm update -g`).                                                 | Universal                                                                                     |
| `update-bun` / `upbun`                                                                                                 | Atualiza pacotes globais via Bun (`bun update -g`).                                                   | Universal                                                                                     |
| `update-deno` / `updeno`                                                                                               | Atualiza o runtime Deno (`deno upgrade`).                                                             | Universal                                                                                     |
| `update-uv` / `upuv`                                                                                                   | Atualiza ferramentas Python globais via uv (`uv tool upgrade --all`).                                 | Universal                                                                                     |
| `update-pipx` / `uppipx`                                                                                               | Atualiza aplicativos Python globais via pipx (`pipx upgrade-all`).                                    | Universal                                                                                     |
| `update-rustup` / `uprust` / `uprustup`                                                                                | Atualiza toolchains Rust via rustup (`rustup update`).                                                | Universal                                                                                     |
| `update-cargo` / `upcargo`                                                                                             | Atualiza binários Cargo globais via `cargo-install-update`.                                           | Universal                                                                                     |
| `update-go` / `upgo`                                                                                                   | Atualiza binários Go globais via `gup`.                                                               | Universal                                                                                     |
| `update-zig` / `upzig`                                                                                                 | Atualiza toolchain Zig via `zvm` ou `zigup`.                                                          | Universal                                                                                     |
| `update-gem` / `upgem`                                                                                                 | Atualiza Ruby gems globais (`gem update`).                                                            | Universal                                                                                     |
| `update-composer` / `upcomposer`                                                                                       | Atualiza pacotes PHP globais via Composer (`composer global update`).                                 | Universal                                                                                     |
| `update-mise` / `upmise`                                                                                               | Atualiza ferramentas gerenciadas pelo `mise` (`mise upgrade`).                                        | Universal                                                                                     |
| `update-agy` / `upagy`                                                                                                 | Atualiza o binário do Antigravity CLI (`agy update`) elevando privilégios se necessário.              | Universal                                                                                     |
| `clean-system` / `cleansys` / `clearsys` / `sysclean` / `syscls` / `clear-system`                                      | Limpeza de pacotes órfãos (autoremove), dependências obsoletas e caches.                              | Universal                                                                                     |
| `restore-point [<slot>\|status\|restore\|clean [--all]\|backend]` / `rp` / `checkpoint` / `be-save` / `zfs-checkpoint` | Interface unificada multi-SO/FS de pontos de restauração nativos com slots livres (1-para-1).         | FreeBSD (`bectl`), illumos (`beadm`), Linux (ZFS/Btrfs), macOS (`tmutil`), Windows (NTFS/VSS) |
| `update-aur` / `upaur` / `upyay` / `upparu`                                                                            | Atualiza pacotes do Arch User Repository (prioriza `paru > yay`).                                     | Arch Linux                                                                                    |
| `update-pacman` / `upman`                                                                                              | Atualiza pacotes via Pacman.                                                                          | Arch Linux / Windows (MSYS2)                                                                  |
| `update-apt` / `upapt`                                                                                                 | Atualiza repositórios e pacotes via APT.                                                              | Debian, Ubuntu, Mint, Pop!\_OS                                                                |
| `update-dnf` / `updnf`                                                                                                 | Atualiza pacotes via DNF.                                                                             | Fedora, RHEL, Rocky, Alma                                                                     |
| `update-tdnf` / `uptdnf`                                                                                               | Atualiza pacotes via Tiny DNF (`tdnf upgrade --refresh -y`).                                          | Azure Linux / Photon OS                                                                       |
| `update-zypper` / `upzyp`                                                                                              | Atualiza pacotes via Zypper.                                                                          | openSUSE, SLES                                                                                |
| `update-xbps` / `upxbps`                                                                                               | Atualiza pacotes via XBPS.                                                                            | Void Linux                                                                                    |
| `update-apk` / `upapk`                                                                                                 | Atualiza pacotes via APK.                                                                             | Alpine Linux                                                                                  |
| `update-emerge` / `upemerge`                                                                                           | Atualiza árvore Portage e pacotes (`emerge -uDN @world`).                                             | Gentoo / Funtoo Linux                                                                         |
| `update-nix` / `upnix`                                                                                                 | Atualiza sistema e pacotes (`nixos-rebuild switch --upgrade`).                                        | NixOS / Nix                                                                                   |
| `update-eopkg` / `upeopkg`                                                                                             | Atualiza pacotes via eopkg.                                                                           | Solus Linux                                                                                   |
| `update-slackpkg` / `upslack`                                                                                          | Atualiza pacotes via slackpkg (`update && upgrade-all`).                                              | Slackware Linux                                                                               |
| `update-guix` / `upguix`                                                                                               | Atualiza canais e pacotes via GNU Guix (`guix pull && package -u`).                                   | GNU Guix System                                                                               |
| `update-opkg` / `upopkg`                                                                                               | Atualiza listas e pacotes via opkg.                                                                   | OpenWrt / Entware                                                                             |
| `update-pkg` / `uppkg`                                                                                                 | Atualiza pacotes via PKG (`pkg update && pkg upgrade`).                                               | FreeBSD, GhostBSD, NomadBSD                                                                   |
| `update-pkg-add` / `upadd` / `uppkgadd`                                                                                | Aplica errata do kernel (`syspatch`) e atualiza pacotes (`pkg_add -u`).                               | OpenBSD                                                                                       |
| `update-pkgin` / `upin` / `uppkgin`                                                                                    | Atualiza repositórios e pacotes via pkgin (`pkgin update && pkgin upgrade`).                          | NetBSD / illumos (SmartOS)                                                                    |
| `update-ips` / `upips`                                                                                                 | Atualiza imagem e catálogo do sistema IPS (`pkg refresh && pkg update`).                              | illumos (OmniOS, OpenIndiana)                                                                 |
| `update-brew` / `upbrew`                                                                                               | Atualiza fórmulas e Casks via Homebrew (`brew update && brew upgrade`).                               | macOS / Linux (Linuxbrew)                                                                     |
| `update-mas` / `upmas`                                                                                                 | Atualiza aplicativos instalados via Mac App Store (`mas upgrade`).                                    | macOS                                                                                         |
| `update-flatpak` / `upflat`                                                                                            | Atualiza todos os Flatpaks instalados.                                                                | Linux                                                                                         |
| `update-snap` / `upsnap`                                                                                               | Atualiza todos os Snaps instalados.                                                                   | Linux                                                                                         |

---

## 5. 🌐 Rede, Firewall PF, Servidor & Wi-Fi

| Comando Canônico / Alias                              | Descrição                                                                                                                                  | Backend / Escopo                                                            |
| :---------------------------------------------------- | :----------------------------------------------------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------- |
| `update-wifi` / `upwf`                                | Sincroniza credenciais de Wi-Fi (`WIFI_SSID_*`, `WIFI_PASS_*`, `WIFI_TYPE_*`) com o SO.                                                    | Linux (`nmcli`), FreeBSD (`wpa_supplicant`/`wifibox`), Windows (`netsh`)    |
| `update-network` / `upnet`                            | Orquestrador de rede (executa `update-wifi` e valida conectividade).                                                                       | Universal                                                                   |
| `net-switch` / `net-use` (`nsw`, `use-*`, `sw-*`)     | Alterna a interface de saída ativa (universais: `eth`, `wifi`, `usb`, `auto`, `status`; explícitos: `wlan`, `wifibox`, `<interface> [N]`). | Universal (7 SOs: FreeBSD, Linux, OpenBSD, NetBSD, illumos, macOS, Windows) |
| `net-heal` / `nheal` / `wifi-heal`                    | Diagnostica e aplica auto-cura em 2 estágios na conectividade Wi-Fi / DHCP / Wifibox.                                                      | Universal (especializado no FreeBSD via `net-auto-switch heal`)             |
| `pf-status`                                           | Exibe estado do PF (`pfctl -si`), regras (`pfctl -sr`), âncoras efêmeras `dev/*` e tabela `<bruteforce>`.                                  | FreeBSD / OpenBSD (`pfctl`)                                                 |
| `pf-open <porta\|inicio:fim> [tcp\|udp\|both] [nome]` | Abre temporariamente porta ou faixa em memória via anchor `dev/<nome>` restrita à tabela `<lan_nets>`.                                     | FreeBSD / OpenBSD (`pfctl`)                                                 |
| `pf-close <nome\|--all>`                              | Remove regras temporárias abertas em memória sob anchor `dev/*`.                                                                           | FreeBSD / OpenBSD (`pfctl`)                                                 |
| `pf-log [filtros_tcpdump...]`                         | Monitora em tempo real pacotes bloqueados ou logados na interface `pflog0`.                                                                | FreeBSD / OpenBSD (`tcpdump`)                                               |
| `pf-unban [ip\|--all]`                                | Lista ou desbloqueia endereços IP da tabela anti-bruteforce `<bruteforce>` do PF.                                                          | FreeBSD / OpenBSD (`pfctl`)                                                 |
| `ports` / `pts`                                       | Inspeciona portas de rede em escuta (`ss` > `netstat` > `sockstat`).                                                                       | Contexto Server                                                             |
| `conns`                                               | Lista conexões de rede ativas (`ss` > `netstat` > `sockstat`).                                                                             | Contexto Server                                                             |
| `logs`                                                | Acompanha fluxos de log do sistema (`journalctl` / `/var/adm/messages` / `/var/log/messages` / `syslog`).                                  | Contexto Server                                                             |
| `services` / `svc`                                    | Inspeciona serviços ativos (`systemctl` > `svcs` > `rcctl` > `service` > `rc-status`).                                                     | Contexto Server                                                             |
| `who-remote` / `myip`                                 | Exibe o endereço IP de origem da sessão SSH ativa.                                                                                         | Contexto Server (SSH)                                                       |

---

## 6. ⚡ Controle de Energia

| Comando    | Descrição                                           | Ação Nativa                                                                              |
| :--------- | :-------------------------------------------------- | :--------------------------------------------------------------------------------------- |
| `poweroff` | Desliga o computador com segurança via `_as_root`.  | Linux (`shutdown -h now`), FreeBSD (`shutdown -p now`), Windows (`shutdown.exe /s /t 0`) |
| `reboot`   | Reinicia o computador com segurança via `_as_root`. | Linux/FreeBSD (`shutdown -r now`), Windows (`shutdown.exe /r /t 0`)                      |

---

## 7. 📱 Gestão de Dispositivos Móveis _(Contexto Desktop)_

| Comando / Alias                                | Descrição                                                             | Tecnologias Suportadas                                                                               |
| :--------------------------------------------- | :-------------------------------------------------------------------- | :--------------------------------------------------------------------------------------------------- |
| `mount-device` / `mntdev` / `mdev`             | Mapeia celular em `~/Device` em 4 estágios inteligentes.              | GNOME/XFCE MTP (`GVfs`), GSConnect, KDE Dolphin (`KIO-MTP`), KDE Connect (`KIO-FUSE`), ADB (`adbfs`) |
| `umount-device` / `umntdev` / `umdev` / `udev` | Desmonta `~/Device`, fecha túneis e remove o diretório com segurança. | `fusermount3`, `fusermount`, `umount`, KDE Connect CLI                                               |

---

## 8. ⚡ Utilitários Modernos, Ferramentas Rust & Navegação

### 🦀 Tabela de Ferramentas Modernas em Rust & Aliases de 1 Caractere

| Alias / Atalho       | Ferramenta Canônica | Papel & Fallback Resiliente                                                       | Origem / Ecossistema |
| :------------------- | :------------------ | :-------------------------------------------------------------------------------- | :------------------- |
| `r <termo>`          | `ripgrep` (`rg`)    | Busca textual com smart-case (`rg --smart-case` > `grep -Ei`).                    | Rust                 |
| `g <termo>`          | `ripgrep` (`rg`)    | Busca rápida de texto em arquivos (`rg --smart-case` > `grep -Ei`).               | Rust                 |
| `l`                  | `eza`               | Listagem enxuta com ícones e agrupamento de diretórios (`eza` > `exa` > `ls`).    | Rust                 |
| `ll`                 | `eza`               | Listagem detalhada com metadados, permissões e Git (`eza -la --git` > `ls -laF`). | Rust                 |
| `la`                 | `eza`               | Listagem completa incluindo arquivos ocultos (`eza -a` > `ls -a`).                | Rust                 |
| `lt`                 | `eza`               | Exibição em árvore estruturada (`eza --tree` > `tree`).                           | Rust                 |
| `lr`                 | `eza`               | Listagem recursiva compacta (`eza -R` > `ls -R`).                                 | Rust                 |
| `lar`                | `eza`               | Listagem recursiva completa com ocultos (`eza -aR` > `ls -aR`).                   | Rust                 |
| `llr`                | `eza`               | Listagem recursiva detalhada com Git (`eza -laR --git` > `ls -laR`).              | Rust                 |
| `c <arquivo>`        | `bat`               | Visualização com destaque sintático sem paginação (`bat --paging=never` > `cat`). | Rust                 |
| `b <arquivo>`        | `bat`               | Paginação com destaque sintático de código (`bat` > `less`).                      | Rust                 |
| `f <nome>` / `ff`    | `fd`                | Busca ultrarrápida de arquivos (`fd` / `fd --hidden --no-ignore` > `find`).       | Rust                 |
| `d [dir]`            | `dust`              | Análise interativa e visual de consumo de disco (`dust` > `du -h`).               | Rust                 |
| `p` / `pst`          | `procs`             | Inspeção de processos com suporte a árvore (`procs` / `procs --tree` > `ps`).     | Rust                 |
| `t`                  | `bottom` (`btm`)    | Monitor do sistema em TUI Rust (`btm` > `btop` > `htop` > `top`).                 | Rust                 |
| `z [termo]` / `zi`   | `zoxide`            | Navegação inteligente rápida por frequência e recência (`zoxide` > `cd`).         | Rust                 |
| `delta`              | `git-delta`         | Pager sintático e comparador de diffs Git com syntax highlighting.                | Rust                 |
| `sd <busca> <troca>` | `sd`                | Substituição intuitiva e veloz baseada em regex (alternativa moderna ao `sed`).   | Rust                 |

> [!NOTE]
> **Detecção Inteligente de Pipe / Redirecionamento (`stdout` TTY vs. Pipe):** Todos os atalhos de listagem, busca, leitura e inspeção (`l`, `la`, `ll`, `lt`, `lr`, `lar`, `llr`, `c`, `b`, `g`, `r`, `f`, `ff`, `d`, `p`, `pst`) inspecionam em tempo de execução se `stdout` é um terminal interativo (`[ -t 1 ]` em POSIX/Zsh, `isatty stdout` em Fish, `is-terminal --stdout` em Nushell, `-not [Console]::IsOutputRedirected` em PowerShell):
>
> - **Em Terminal (TTY):** Mantêm a experiência visual rica (ícones Nerd Fonts, cores ANSI, metadados Git e paginação).
> - **Em Pipe / Arquivo (`l | grep ...`, `ll > out.txt`, `b file | head`):** Desativam automaticamente ícones, escapes ANSI e paginação (`eza --icons=never --color=never`, `ls` sem `-G`/`--color=auto`, `tree -n`, `bat --plain --color=never --paging=never`, `rg`/`fd` com `--color=never`, `dust`/`procs` com `NO_COLOR=1`), entregando texto puro e limpo para composição UNIX.

### 🪟 Sessão Gráfica, Lançadores e Navegação

| Comando / Alias                                              | Descrição                                                                                                                                                                                                                                                                                        | Ferramenta Alvo & Fallback                                  |
| :----------------------------------------------------------- | :----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | :---------------------------------------------------------- |
| `window-manager [env]` / `wm` / `win` / `win-man` / `window` | Despachante universal de sessão gráfica/WM (prioriza Wayland, fallback para X11).                                                                                                                                                                                                                | `_dispatch_display_server window-manager`                   |
| `window-manager-wayland [env]` / `wwm` / `way` / `wayland`   | Inicia sessão/compositor Wayland nativo (Sway/Labwc/River/Hyprland/Niri/Wayfire/DWL/Hikari/Weston/Cage + `wwm-bar` com abas ao vivo e paleta light/dark adaptativa, sem fallback após logout).                                                                                                   | `start-session way`                                         |
| `window-manager-x11 [env]` / `xwm` / `xorg` / `x11`          | Inicia ambiente gráfico X11 (Openbox/CWM/FVWM3/FVWM/Fluxbox/IceWM/JWM/PekWM/DWM/TWM/Matchbox + `wwm-bar` dentro do Xorg, `picom` VSync, isolamento D-Bus, sem fallback após logout).                                                                                                             | `start-session xorg`                                        |
| `graphical-launcher [-g/-k/-x/-m/-c] [app]` / `gui`          | Lançador universal efêmero quiosque (Wayland/X11 com flags de DE, logs redirecionados e fallback exclusivo em `127`).                                                                                                                                                                            | `_dispatch_display_server graphical-launcher`               |
| `graphical-launcher-wayland [-g/-k/-x/-m/-c] [app]` / `wgui` | Lançador Wayland efêmero quiosque (sway/labwc/river/hyprland/niri/wayfire/dwl/hikari/weston/cage com abas/paleta light/dark adaptativa).                                                                                                                                                         | Sessão Wayland efêmera com auto-exit                        |
| `graphical-launcher-x11 [-g/-k/-x/-m/-c] [app]` / `xgui`     | Lançador Xorg efêmero quiosque via `xinit` (padrão: `xterm` maximizado, Openbox/CWM/FVWM3/Fluxbox/IceWM/JWM/PekWM + `xgui-tabbar` 28px + `picom` VSync).                                                                                                                                         | Sessão X11 efêmera (`xinit`) com auto-exit                  |
| `take <dir>` / `mkcd`                                        | Cria o diretório (incluindo intermediários) e entra nele.                                                                                                                                                                                                                                        | `take-dir` (`mkdir -p && cd`)                               |
| `cdb`                                                        | Retorna para o diretório raiz do repositório Git atual.                                                                                                                                                                                                                                          | `cd-git-root` (`git rev-parse --show-toplevel`)             |
| `hist [termo]` / `hg`                                        | Busca interativa no histórico por palavra-chave.                                                                                                                                                                                                                                                 | `hist-search` (com suporte unificado a `zsh`, `bash`, `sh`) |
| `extract <arquivo>` / `x`                                    | Descompacta com validação em duas passadas contra _zip-slip_, links fora do destino e nós especiais (12 formatos `.tar*`/`.zip`, 10 streams, `.7z`, `.rar`, `.deb`/`.ar`).                                                                                                                       | `extract-archive` (`_archive/` Python `3.11+` + CLIs)       |
| `make-archive [opts] [dir]` / `mkar`                         | Empacota o _working tree_ limpo (menu interativo com `0` = `.zip` padrão; respeita `.gitignore` em repos Git e filtro cirúrgico fora de Git; suporta `-f`, `-o`, `-p default\|lean\|code`, `-P`/`--ip`, `-S`, `-B`, `--fit`, `-x`, `-I`/`--include`, `--only`, `-a`, `-n`, `-q`, `-i`/`--info`). | `make-archive` (`_archive/` Python `3.11+` + fallbacks CLI) |
| `mkzip [opts] [dir]`                                         | Gera `<dir>.zip` limpo no diretório atual sem `.git` nem lixo de build.                                                                                                                                                                                                                          | `make-archive -f zip`                                       |
| `mktar` / `mktgz` / `mktxz` / `mktbz2` / `mktzst`            | Gera arquivos limpos `.tar`, `.tar.gz`, `.tar.xz`, `.tar.bz2` e `.tar.zst` com cascata de fallback entre compressores dedicados, `bsdtar`/`tar`, `7z` e `python3`.                                                                                                                               | `make-archive -f <tar\|tgz\|txz\|tbz2\|tzst>`               |
| `mktlz4` / `mktbr` / `mktlz` / `mktlzma` / `mktlzo` / `mktZ` | Gera arquivos limpos `.tar.lz4`, `.tar.br`, `.tar.lz`, `.tar.lzma`, `.tar.lzo` e `.tar.Z` (`mktz` também disponível em shells _case-sensitive_).                                                                                                                                                 | `make-archive -f <tlz4\|tbr\|tlz\|tlzma\|tlzo\|tZ>`         |
| `~`, `/`, `..`, `...`, `....`, `-- -`                        | Atalhos rápidos de navegação no sistema de arquivos.                                                                                                                                                                                                                                             | `cd ~`, `cd /`, `cd ..`, `cd ../..`, `cd ../../..`, `cd -`  |

---

## 9. 🌳 Controle de Versão: Git & Game of Trees (Got/tog)

| Comando Canônico / Alias | Descrição                                                                          | Ferramenta Alvo / Comportamento              |
| :----------------------- | :--------------------------------------------------------------------------------- | :------------------------------------------- |
| `vcs-status` / `gs`      | Status inteligente e contextual: roda `got status` em Got ou `git status --short`. | Got (`.got/`) > Git (`.git/`)                |
| `vcs-diff` / `gd`        | Diff inteligente e contextual: roda `got diff` em Got ou `git diff`.               | Got (`.got/`) > Git (`.git/`)                |
| `vcs-commit` / `gcm`     | Grava commit com mensagem informada (`got commit` ou `git commit -m`).             | Got (`.got/`) > Git (`.git/`)                |
| `vcs-pull` / `gl`        | Puxa alterações remotas (`got fetch && got update` ou `git pull`).                 | Got (`.got/`) > Git (`.git/`)                |
| `vcs-push` / `gp`        | Envia commits locais para o repositório remoto (`got send` ou `git push`).         | Got (`.got/`) > Git (`.git/`)                |
| `vcs-switch` / `gsw`     | Alterna entre branches locais (`got update -b` ou `git switch`).                   | Got (`.got/`) > Git (`.git/`)                |
| `vcs-branch` / `gbr`     | Lista ou cria branches locais (`got branch` ou `git branch`).                      | Got (`.got/`) > Git (`.git/`)                |
| `vcs-add` / `vcs-revert` | Adiciona ou reverte arquivos na árvore de trabalho (`got` ou `git`).               | Got (`.got/`) > Git (`.git/`)                |
| `vcs-log` / `glog`       | Visualiza histórico conciso (últimos 20 commits).                                  | `got log -l 20` > `git log --oneline ...`    |
| `gst`                    | Status completo do repositório Git.                                                | `git status`                                 |
| `gco <branch/ref>`       | Alterna para branch ou checkout de arquivos.                                       | `git checkout`                               |
| `gcb <nova-branch>`      | Cria e alterna imediatamente para uma nova branch.                                 | `git checkout -b`                            |
| `gswc <nova-branch>`     | Cria e alterna para nova branch via `switch`.                                      | `git switch -c`                              |
| `gaa`                    | Estagia todas as alterações no índice Git.                                         | `git add --all`                              |
| `got-init <url> <dir>`   | Helper de bootstrapping: clona repositório bare (`.git`) e extrai a work tree.     | Game of Trees (`got clone` + `got checkout`) |
| `tg` / `tog`             | Inicia o navegador interativo TUI do Game of Trees.                                | `tog`                                        |
| `tgl`                    | Abre o navegador de histórico e grafo de commits.                                  | `tog log`                                    |
| `tgd`                    | Abre o navegador interativo de diferenças (diff).                                  | `tog diff`                                   |
| `tgb <arquivo>`          | Abre a visualização interativa de anotações de autoria (_blame_).                  | `tog blame`                                  |
| `tgt`                    | Abre o navegador interativo da árvore de arquivos do repositório.                  | `tog tree`                                   |

---

## 10. 📦 Virtualização, Hipervisores & Containers

> [!IMPORTANT]
> **Invariante Anti-Nesting & Multi-Instância:** Os comandos de VM (`virt`, `lx`, `fb`, `ob`, `nb`, `ix`) operam exclusivamente em hosts **bare-metal** e aceitam `-n <nome>` / `--name <nome>` para múltiplas instâncias simultâneas (cada uma com IP único em `~/.local/state/shell/vms/<nome>.env`) (sendo bloqueados dentro de VMs, WSL e Containers). Já `fbc` (FreeBSD), `ixc` (illumos/OmniOS) e `lxc` (Linux Devuan/Alpine+OpenRC via Linuxulator no FreeBSD, LX-zone no OmniOS ou Incus no Linux) são dedicados a containers de sistema.

| Comando Canônico / Alias                            | Descrição                                                                                                                     | Ferramenta Alvo / Comportamento                                                           |
| :-------------------------------------------------- | :---------------------------------------------------------------------------------------------------------------------------- | :---------------------------------------------------------------------------------------- |
| `linux` / `lx`                                      | Orquestra a VM Linux (Debian, Rocky Linux ou Alpine Linux) em qualquer SO bare-metal (`create`, `bootstrap`, `destroy`, SSH). | Bhyve (FreeBSD), KVM, Hyper-V, QEMU (`hvf`/`nvmm`), `vmm` (OpenBSD)                       |
| `freebsd` / `fb`                                    | Orquestra a VM FreeBSD em qualquer SO bare-metal (`create`, `bootstrap`, `destroy`, SSH).                                     | Bhyve, KVM (`virsh`), Hyper-V, QEMU (`hvf`/`nvmm`), `vmm` (OpenBSD)                       |
| `openbsd` / `ob`                                    | Orquestra a VM OpenBSD em qualquer SO bare-metal (`create`, `bootstrap`, `destroy`, SSH).                                     | Bhyve, KVM (`virsh`), Hyper-V, QEMU (`hvf`/`nvmm`), `vmm` (OpenBSD)                       |
| `netbsd` / `nb`                                     | Orquestra a VM NetBSD em qualquer SO bare-metal (`create`, `bootstrap`, `destroy`, SSH).                                      | Bhyve, KVM (`virsh`), Hyper-V, QEMU (`hvf`/`nvmm`), `vmm` (OpenBSD)                       |
| `<vm> create [opts]` / `<vm> bootstrap` / `destroy` | Baixa imagem oficial, cria a VM sem intervenção manual e instala o Environment (`Shell`/`Profile`).                           | `Setup/common/vm/vm-create.sh` & `bootstrap.sh`                                           |
| `<vm> start` / `stop` / `restart` / `status` / `ip` | Ciclo de vida completo da VM e criação de snapshots (`<vm> snapshot [nome]`).                                                 | Backend nativo do host bare-metal                                                         |
| `<vm> console` / `<vm> ssh [cmd...]`                | Abre o console serial direto ou executa shell/comando via SSH com auto-start sob demanda.                                     | Serial / OpenSSH (`lx` com sync de `$PWD` no FreeBSD)                                     |
| `lx -` / `lx --login`                               | Ignora o `$PWD` do host e abre shell de login ou comando direto no `$HOME` da VM (estilo `su -`).                             | `linux-host -` / `linux-host --login` (FreeBSD)                                           |
| `freebsd-container` / `fbc`                         | Orquestrador nativo de FreeBSD Jails (`create`, `bootstrap`, `destroy`, `start`, `console`, cmd).                             | BastilleBSD (exclusivo FreeBSD; bloqueado dentro de container)                            |
| `illumos-container` / `ixc`                         | Orquestrador nativo de zonas illumos/OmniOS (`create`, `bootstrap`, `destroy`, `start`, `console`).                           | `zoneadm` / `zlogin` (nativo OmniOS; bloqueado dentro de zona)                            |
| `linux-container` / `lxc`                           | Orquestrador universal de containers Linux (`create`, `bootstrap`, `destroy`, `start`, `console`).                            | Devuan ou Alpine + OpenRC via Linuxulator (FreeBSD) ou LX-zone (OmniOS), e Incus (Linux)  |
| `virt`                                              | Despachante unificado de VM nativa do SO do host (`--pwd`/`-C` opt-in; padrão `$HOME`).                                       | `fb` (FreeBSD), `lx` (Linux/macOS/Windows), `ob` (OpenBSD), `nb` (NetBSD), `ix` (illumos) |
| `container` / `cntr`                                | Despachante unificado de containers de sistema conforme o SO do host (`--pwd`/`-C` opt-in).                                   | `fbc` (FreeBSD), `ixc` (illumos/OmniOS), `lxc` (Linux), Apple `container` (macOS)         |

---

## 11. 🌐 Variáveis de Ambiente & Configurações Globais

| Variável                                                                                 | Descrição / Propósito                                                                                      | Origem / Padrão                                                                                    |
| :--------------------------------------------------------------------------------------- | :--------------------------------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------- |
| `SHELL_REPO_DIR`                                                                         | Caminho raiz do repositório clonado do Universal Shell.                                                    | `~/.local/share/shell`, `/usr/local/share/shell`, `~/.config/shell` ou `~/.shell`                  |
| `SHELL_CONTEXT`                                                                          | Contexto ativo carregado na sessão interativa.                                                             | `desktop` (padrão), `server`, `container` (com auto-detecção WSL)                                  |
| `SHELL_USERLAND`                                                                         | Modo de precedência entre ferramentas BSD nativas e GNU (`default`, `bsd`, `gnu`).                         | `default` (padrão; `bsd` preserva nativos, `gnu` ativa prefixos e aliases `g*`)                    |
| `SHELL_RUNTIME`                                                                          | Eixo universal de runtime/isolamento (estritamente `auto`, `native`, `compat`, `container`, `vm`).         | `auto` (`compat`/`linuxulator` no FreeBSD; `native` nos demais SOs)                                |
| `COMPAT_CPUS` / `COMPAT_CORES` / `COMPAT_GOGC` / `COMPAT_GOMEMLIMIT` / `COMPAT_LOG_FILE` | Overrides opcionais de afinidade de CPUs, tuning Go e log para `linux-compat` / `agy-compat`.              | Resolvidos dinamicamente (`COMPAT_CORES=4`, `GOMAXPROCS=2`, `asyncpreemptoff=1`, `2GiB`, `nice 0`) |
| `SHELL`                                                                                  | Caminho do executável do shell ativo.                                                                      | Auto-detectado dinamicamente (`zsh`, `bash`, `sh`, `ksh`, `fish`)                                  |
| `PYTHONPYCACHEPREFIX`                                                                    | Diretório centralizado e isolado de bytecode Python (`0700`).                                              | `${XDG_CACHE_HOME:-${HOME}/.cache}/pycache`                                                        |
| `JAVA_HOME`                                                                              | Caminho base do runtime OpenJDK detectado em zero-fork (adiciona `bin/` ao `PATH`).                        | `/usr/local/openjdk*`, `/usr/lib/jvm/java-*-openjdk*`, `/opt/homebrew/opt/openjdk*/...`            |
| `EDITOR` / `VISUAL`                                                                      | Editor de texto padrão do sistema.                                                                         | Preserva o do usuário ou define via cascata (`nvim > hx > micro > ...`)                            |
| `FILEMANAGER`                                                                            | Gerenciador de arquivos preferido para abrir pastas no desktop.                                            | Lido pelo `mount-device` (fallback para `dolphin`, `nautilus`, etc.)                               |
| `COLORTERM`                                                                              | Sinaliza suporte universal a 24-bit TrueColor RGB no terminal.                                             | Exportado globalmente como `truecolor`                                                             |
| `MICRO_TRUECOLOR`                                                                        | Ativa suporte a TrueColor no editor Micro.                                                                 | Exportado globalmente como `1`                                                                     |
| `GTK_THEME`                                                                              | Tema visual aplicado a ferramentas GTK3/GTK4 em sessões independentes.                                     | Resolvido dinamicamente em Light/Dark para WMs/kiosks sem fixar Full DEs                           |
| `QT_QPA_PLATFORMTHEME`                                                                   | Módulo de plataforma e diálogo de arquivos para aplicativos Qt.                                            | Auto-detectado (`xdgdesktopportal`, `gtk3`, `qt6ct`, `qt5ct`)                                      |
| `QT_STYLE_OVERRIDE`                                                                      | Motor de renderização de estilo QStyle para Qt em sessões independentes.                                   | Auto-detectado (`Breeze` em KDE/LXQt; `chameleon` no Deepin)                                       |
| `ELECTRON_OZONE_PLATFORM_HINT`                                                           | Ativa renderização nativa em Wayland para apps Electron.                                                   | Exportado globalmente como `auto`                                                                  |
| `_JAVA_AWT_WM_NONREPARENTING`                                                            | Corrige janelas cinzas em apps Java/Swing em WMs tiling e Wayland.                                         | Exportado globalmente como `1`                                                                     |
| `EMACS_SOCKET_NAME`                                                                      | Caminho do socket de autenticação do daemon Emacs (Contexto Desktop).                                      | `${HOME}/.emacs.d/var/server/auth/server`                                                          |
| `HISTSIZE` / `HISTFILE`                                                                  | Limite e arquivo de histórico persistente no POSIX `sh`.                                                   | `50000` comandos em `${HOME}/.sh_history`                                                          |
| `WIFI_SSID_*` / `WIFI_PASS_*` / `WIFI_TYPE_*` / `WIFI_PRIORITY_*` / `WIFI_COUNTRY`       | Credenciais, segurança (`WPA`, `WPA3`, `WEP`, `OPEN`), prioridade numérica e país (`BR`) no `update-wifi`. | Injetadas pelo `Vault` ou variáveis de ambiente (prioridade padrão `100, 90...`)                   |
| `PERSONAL_SERVER_*` / `VENTURE_SERVER_*`                                                 | IPs (`*_IP`), usuários (`*_USER`) e chaves SSH (`*_KEY`) de servidores remotos.                            | Injetados pelo `Vault` ou variáveis de ambiente (ex.: `<IP>`, `<USER>`)                            |
| `FREEBSD_HOST_IP` / `FREEBSD_VM_NAME`                                                    | Override opcional de IP e nome da VM FreeBSD (`fb`).                                                       | Descoberto dinamicamente em `~/.local/state/shell/vms/` (override via ambiente se necessário)      |
| `LINUX_HOST_IP` / `LINUX_VM_NAME`                                                        | Override opcional de IP e nome da VM Linux (`lx`).                                                         | Descoberto dinamicamente em `~/.local/state/shell/vms/` (override via ambiente se necessário)      |
| `BHYVE_LINUX_IP` / `BHYVE_LINUX_USER` / `BHYVE_LINUX_VM` / `BHYVE_LINUX_WORKDIR`         | Override opcional de endereço, usuário, VM Bhyve e workdir no `target/freebsd/bhyve.sh`.                   | Auto-resolvido via `~/.local/state/shell/vms/` (padrão `192.168.8.2`) e `$HOME` como workdir       |
| `OPENBSD_HOST_IP` / `OPENBSD_VM_NAME`                                                    | Override opcional de IP e nome da VM OpenBSD (`ob`).                                                       | Descoberto dinamicamente em `~/.local/state/shell/vms/` (override via ambiente se necessário)      |
| `NETBSD_HOST_IP` / `NETBSD_VM_NAME`                                                      | Override opcional de IP e nome da VM NetBSD (`nb`).                                                        | Descoberto dinamicamente em `~/.local/state/shell/vms/` (override via ambiente se necessário)      |
| `ILLUMOS_HOST_IP` / `ILLUMOS_VM_NAME`                                                    | Override opcional de IP e nome da VM illumos/OmniOS (`ix`).                                                | Descoberto dinamicamente em `~/.local/state/shell/vms/` (override via ambiente se necessário)      |
