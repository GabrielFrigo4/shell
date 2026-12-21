# 🐚 Universal Shell Environment

> Configurações, aliases e prompts centralizados para todos os seus ambientes de sistema, mantendo a experiência consistente seja no Desktop, Servidor, Contêiner ou WSL. Componente de runtime interativo do **Quarteto de Produtividade**, construído sobre o **Triângulo Dourado de Engenharia: o equilíbrio perfeito entre Estabilidade inabalável, Eficiência extrema (< 20ms) e Conveniência ergonômica**.

---

### 🏛️ O Quarteto de Produtividade

[![Setup](https://img.shields.io/badge/📦_Setup-Sistema_%26_Cookbook-blue)](https://github.com/GabrielFrigo4/setup)
[![Shell](https://img.shields.io/badge/🐚_Shell-Terminal_Runtime-purple)](https://github.com/GabrielFrigo4/shell)
[![Vault](https://img.shields.io/badge/🔐_Vault-Cofre_Privado-red)](https://github.com/GabrielFrigo4/vault)
[![Profile](https://img.shields.io/badge/🎨_Profile-Dotfiles_%26_IA-green)](https://github.com/GabrielFrigo4/profile)

> 📖 **Arquitetura Unificada do Ecossistema:** Conheça a matriz completa de responsabilidades, ciclo de boot e segregação de privilégios em [ENVIRONMENT.md](ENVIRONMENT.md).
> 📜 **Princípios de Engenharia:** Conheça os 22 princípios de engenharia UNIX + Clean Code em [PRINCIPLES.md](PRINCIPLES.md).
> 🗺️ **Roadmap & Status do Projeto:** Acompanhe o planejamento e a matriz de status em [TODO.md](TODO.md).
> 🤝 **Guia de Contribuição & Setup:** Instruções de bancada, ganchos Git e quality gates em [CONTRIBUTING.md](CONTRIBUTING.md).

---

### 🖥️ Sistemas, Contextos & Shells

[![CI](https://github.com/GabrielFrigo4/shell/actions/workflows/ci.yml/badge.svg)](https://github.com/GabrielFrigo4/shell/actions/workflows/ci.yml)
[![Roadmap](https://img.shields.io/badge/🗺️_Roadmap-TODO.md-teal)](TODO.md)
[![Contributing](https://img.shields.io/badge/🤝_Contributing-CONTRIBUTING.md-orange)](CONTRIBUTING.md)

**Plataformas Homologadas:**<br>
![FreeBSD](https://img.shields.io/badge/FreeBSD-Supported-red?logo=freebsd&logoColor=white)
![Linux](https://img.shields.io/badge/Linux-Supported-blue?logo=linux&logoColor=white)
![macOS](https://img.shields.io/badge/macOS-Supported-black?logo=apple&logoColor=white)
![Windows](https://img.shields.io/badge/Windows_%28MSYS2_%2B_Nativo%29-Supported-blue?logo=gitforwindows&logoColor=white)
![OpenBSD](https://img.shields.io/badge/OpenBSD-Supported-yellow?logo=openbsd&logoColor=white)
![NetBSD](https://img.shields.io/badge/NetBSD-Supported-orange?logo=netbsd&logoColor=white)
![illumos](https://img.shields.io/badge/illumos-Supported-orange?logo=openzfs&logoColor=white)

**Shells Interativos Suportados (`zsh` ≫ `bash` ≫ `fish` / `sh` / `ksh` & Nativos Windows):**<br>
![Zsh](https://img.shields.io/badge/zsh-100%25-blue?logo=zsh&logoColor=white)
![Bash](https://img.shields.io/badge/bash-100%25-green?logo=gnubash&logoColor=white)
![Fish](https://img.shields.io/badge/fish-100%25-cyan?logo=fishshell&logoColor=white)
![Sh](https://img.shields.io/badge/sh-FreeBSD_Exclusivo-red?logo=freebsd&logoColor=white)
![Ksh](https://img.shields.io/badge/ksh-OpenBSD_Exclusivo-yellow?logo=openbsd&logoColor=white)
![PowerShell](https://img.shields.io/badge/pwsh-Windows_Nativo-blue?logo=powershell&logoColor=white)
![NuShell](https://img.shields.io/badge/nushell-Multiplataforma-teal)
![Clink](https://img.shields.io/badge/cmd_%28Clink%29-Windows_Nativo-darkgrey?logo=windowsterminal&logoColor=white)

**Shells Não Suportados para Uso Interativo (Roteamento Automático):**<br>
![Dash](https://img.shields.io/badge/dash-Roteado_para_zsh%2Fbash-lightgrey?logo=dash&logoColor=white)
![NetBSD ash](https://img.shields.io/badge/NetBSD_%2Fbin%2Fsh_%28ash%29-Roteado_para_zsh%2Fbash-lightgrey?logo=netbsd&logoColor=white)

```mermaid
flowchart TD
    subgraph OS ["🖥️ Plataformas Homologadas (7 Sistemas)"]
        BSD["😈 FreeBSD"]
        LNX["🐧 Linux"]
        MAC["🍎 macOS"]
        WIN["🪟 Windows (MSYS2 + Nativo)"]
        OBSD["🐡 OpenBSD"]
        NBSD["🚩 NetBSD"]
        ILM["☀️ illumos"]
    end

    subgraph CTX ["🎯 Contextos Canônicos"]
        DSK["💻 Desktop (GUI + WSL)"]
        SRV["🌐 Server (Headless + WSL)"]
        CNT["📦 Container (Kernel Compartilhado)"]
    end

    subgraph SHELLS ["🐚 Shells Interativos Ativos"]
        ZSH["⚡ Zsh (Todos os SOs)"]
        BASH["📜 Bash (Todos os SOs)"]
        FISH["🐟 Fish (Modular target/common/fish/)"]
        SH_BSD["😈 Sh (Exclusivo FreeBSD)"]
        KSH_OBSD["🐡 Ksh (Exclusivo OpenBSD)"]
        WIN_SH["🪟 PowerShell / NuShell / CMD Clink"]
    end

    OS --> CTX
    CTX --> SHELLS
```

#### 🐚 Matriz de Suporte a Shells

| Família       | Shell                        |      Status       | Detalhes & Decisão de Arquitetura                                                                                                                                                                                 |
| :------------ | :--------------------------- | :---------------: | :---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **POSIX**     | **Zsh (`zsh`)**              |      🟢 100%      | Shell primário interativo moderno. Autocompletion com Tab e setas (`menu select`), `_theme_ps1_*` + escape `%` anti-injeção e histórico estendido em todas as plataformas.                                        |
| **POSIX**     | **Bash (`bash`)**            |      🟢 100%      | Suporte universal em Linux, macOS, FreeBSD, OpenBSD, NetBSD, illumos e Windows MSYS2. Readline interativo e guarda `promptvars`.                                                                                  |
| **POSIX**     | **FreeBSD `sh`**             |      🟢 100%      | Shell POSIX fundamental (**exclusivo do FreeBSD `/bin/sh`**). Suporte estritamente 1 linha na `libedit`: `single` (padrão no PTY e TTY em 192B) e `single-mini` (ultra-compacto opt-in e auto-fallback `< 192B`). |
| **POSIX**     | **OpenBSD `ksh`**            |      🟢 100%      | Shell nativo auditado (**exclusivo do OpenBSD `/bin/ksh`** `pdksh`). Delimitadores `\[...\]` compatíveis com multilinha (`multi` padrão no PTY, `single` no TTY), escapes hex `\x1b` e bindings Emacs canônicos.  |
| **Não-POSIX** | **Fish (`fish`)**            |      🟢 100%      | Suporte modular em UNIX (`target/common/fish/`: `config.fish`, `prompt.fish`, `ui.fish`, `aliases.fish`), instalado via `install.sh -s fish` com `PYTHONPYCACHEPREFIX`.                                           |
| **Não-POSIX** | **NuShell (`nu`)**           |      🟢 100%      | Multiplataforma nativo (`target/common/nushell/`): UNIX (`~/.config/nushell`) e Windows (`%APPDATA%\nushell`), `PROMPT_STYLE` 2×2 e `ENV_CONVERSIONS` dual.                                                       |
| **Windows**   | **PowerShell (`pwsh`)**      |      🟢 100%      | Target nativo Windows (`target/windows/powershell/`): foco em Windows e ecossistema mainstream (sem suporte de 1ª classe nos BSDs; não auto-ativado no UNIX).                                                     |
| **Windows**   | **CMD + Clink (`cmd`)**      |      🟢 100%      | Target nativo Windows (`target/windows/cmd/`): `autorun.cmd` + Clink Lua zero-`io.popen`.                                                                                                                         |
| **POSIX**     | **Dash (`dash`)**            | ⛔ Não Interativo | BNF estrita proíbe funções `kebab-case` (`-`) e sintaxe `$'\e'`. `_detect_enabled_shell` ignora `dash` e `install.sh` promove/roteia para `zsh`/`bash`.                                                           |
| **POSIX**     | **NetBSD `/bin/sh` (`ash`)** | ⛔ Não Interativo | Shell mínimo de base sem suporte ao conjunto interativo completo. Guardas de compatibilidade e `install.sh` promovem/roteiam sessões interativas para `zsh`/`bash`.                                               |

> 😈 **Runtime nativo FreeBSD (`flua`):** além dos shells interativos acima, no FreeBSD o módulo `library/virtualization/freebsd.lua` (`_flua/{common,jail,vm}.lua`) utiliza o `/usr/libexec/flua` do _base system_ (`jail(3lua)`, `ucl`, `lfs`, `fbsd`, `freebsd.sys.linker`) para acelerar inspeção de jails, alocação de IP, detecção `/dev/vmm` e probe de módulos de kernel sem depender de ports externos.

> 💡 **O Caso do FreeBSD `sh` & Engenharia Cirúrgica de Prompt:**
> O `sh` do FreeBSD opera sobre a biblioteca `libedit` e possui um buffer estático em C (`#define PROMPTLEN 192` em FreeBSD 14+ e `128` em <= 13 em `bin/sh/parser.c`), sem `malloc` dinâmico para garantir estabilidade no modo monousuário. O parser em C converte `\[` e `\]` para `\x01` (1B) e `\e` para `0x1b` (1B), tornando a ocupação real em C menor do que a contagem bruta de caracteres da string. Como a `libedit` trata `PS1` como linha única em `re_putc()` e duplica linhas acima de `\n` em redesenhos completos, o motor dinâmico em `theme/sh.sh` opera exclusivamente em 1 linha adotando **`single`** como padrão no PTY e TTY em 192B (+56B de folga mesmo com `main*`) e **`single-mini`** como opção minimalista sem cápsulas / fallback automático em `< 192B`. Detalhes completos em [docs/THEMES.md](docs/THEMES.md).

---

## ⚡ Filosofia Out-of-the-Box (Zero-Friction)

Todo componente deste ecossistema (`Shell`, `Setup`, `Profile`, `Vault`, `Template` e a suíte de editores) nasce para funcionar **out-of-the-box**, sem micro-configurações manuais:

- **Provisionamento completo e multi-instância (`-n <nome>`):** `virt` (despachante nativo), `lx`, `fb`, `ob`, `nb`, `ix` (VMs com IP dinâmico em `192.168.8.10..250`) e `cntr`, `fbc`, `lxc`, `ixc` (containers com IP isolado em `bastille0` `192.168.10.10..250`) auto-instalam dependências de host ausentes, baixam imagens oficiais verificadas, abrem por padrão em `$HOME` (`--pwd`/`-C` opt-in), aplicam o perfil escolhido (`--env`, `--server`, `--dev`, `--icpc`, `--contest`, `--distro debian|rocky|alpine` em `lx`), criam usuário padrão não-root em containers e VMs (inclusive em `--virgin`) com paridade `sudo` + `doas` sem senha onde disponíveis (`pfexec` no OmniOS; desabilitada sob `--server` em favor de `persist`/senha), aceitam `shell`/`exec` e override `--root`/`-u`/`--user`, e transferem/destravam `vault.key` automaticamente quando `--vault` é solicitado.
- **Autocompletion universal multi-shell sem comandos fantasma:** pipeline modular 100% automático (`library/_cli_spec.py + spec.py` + `CLI_SPEC` co-localizado em `_archive`/`_hyp` + `argparse` de `agy-export.py` + extratores por shell em `.scripts/completions/extract_{posix,fish,nu,pwsh,cmd}.py` via `make completions`) compilando o catálogo canônico `.scripts/completions-spec.json`, os specs filtrados `completions/specs/{posix,fish,nu,pwsh,cmd}.json` e a matriz de paridade `completions/specs/parity-matrix.json` (zero edição manual, zero Python no boot) para Zsh, Bash, Fish, PowerShell, Nushell, CMD/Clink e Emacs Aweshell (`pcomplete`), com auditoria de drift e bloqueio de comandos fantasma em `make completions-check` (`.scripts/audit-completions.py`).
- **Compatibilidade Linux pronta para daemons:** no FreeBSD (Linuxulator) e no OmniOS (LX-branded Zones), `lxc` provisiona **Devuan + OpenRC** (padrão) ou **Alpine + OpenRC** (`--distro alpine`) com bloqueio preventivo contra `systemd`, garantindo que bancos de dados e serviços (`postgresql`, `mariadb`, `mongodb`, `nginx`) subam redondos de primeira via `rc-service`.
- **Núcleos em Python `3.11+` (stdlib) + FreeBSD `flua`:** o Shell adota Python `3.11+` como piso mínimo de compatibilidade (sem versão fixada, ignorando `/usr/bin/python3` antigo no macOS em favor do Homebrew e com fallback sob demanda via `Setup/common/cli/python-runtime.sh`). A camada `library/_compat.py` (sincronizada em modo _opt-in_ a partir de `Template/.scripts/_compat.py` via `# template:sync`) aplica **aprimoramento progressivo por detecção de capacidades em tempo de execução (estilo `IFUNC`)**: todo o código permanece válido em `3.11+` e ativa automaticamente `compression.zstd` e `tarfile` `"r:zst"`/`"w:zst"` sem `.tar` intermediário, `os.path.isjunction`, `Path.walk`/`copy`/`move`, `os.process_cpu_count`, `tarfile.data_filter`, `frozendict` imutável e _lazy imports_ (`PYTHON_LAZY_IMPORTS=all` e `__lazy_modules__`) quando o interpretador em execução os suporta. `library/virtualization/_hyp/` concentra parsing, perfis, listagem, resolução de imagens e ajuda, e `library/functions/_archive/` unifica `make-archive` e `extract-archive` (12 formatos, perfis `default`/`lean`/`code`, orçamento `-B`/`--fit` e extração em duas passadas contra _zip-slip_ e links maliciosos) atrás de wrappers finos em `archive.sh` e `target/windows/powershell/lib/archive.ps1`, e `library/system/_sys/` centraliza a lógica pura de `network.sh`, `restore.sh`, `firewall.sh`, `tools.sh`, `packages.sh` e `lifecycle.sh` (Wi-Fi sem `eval`, alternância multi-SO de uplink, Ports, restore points, validação PF, atualizadores de ferramentas/pacotes e planos de ciclo de vida) atrás de `library/system/common.sh` e wrappers POSIX finos, e `library/desktop/_desktop/` centraliza a lógica sob demanda de `theme.sh` (propagação atômica), `apps.sh` (`open-smart`), `device.sh` (chaves SSH, `mount`, GVFS/KIO-FUSE, KDE Connect e ADB), `kiosk.sh` e `session.sh` (`palette.py`, `kiosk.py`, `session.py`, `openbox_menu.py`, `sway_autotile.py`, `sway_tabwatch.py`, `wwm_bar.py`, `x11_root.py` e `xgui_tabbar.py`, além de `theme.py`, `apps.py`, `device.py` e `cli.py`) atrás de `library/desktop/common.sh` mantendo o boot desktop em POSIX puro (zero spawn de `python3`), todos sem gerar bytecode (`PYTHONDONTWRITEBYTECODE=1`, UTF-8 forçado em _pipes_ e `PYTHON_LAZY_IMPORTS=all`). No FreeBSD, `library/virtualization/freebsd.lua` acelera inspeção de jails, alocação de IP e checagem `/dev/vmm` via `/usr/libexec/flua` (`jail(3lua)`/`lfs`), com fallback transparente para `_hyp/`/`jls`.

## 🚀 Instalação Rápida

O instalador é **multi-shell automático**: ao ser executado, ele detecta os shells suportados instalados na máquina e configura todos eles em lote:

- **FreeBSD:** configura `zsh`, `bash`, `sh` e `fish` (caso instalados).
- **OpenBSD:** configura `zsh`, `bash`, `ksh` e `fish` (caso instalados).
- **Linux:** configura `zsh`, `bash` e `fish` (caso instalados).
- **macOS:** configura `zsh`, `bash` e `fish` (caso instalados).
- **Windows (MSYS2 + Nativo):** configura `zsh`, `bash` e `fish` no MSYS2, além dos perfis nativos `pwsh`, `nu` e `cmd` (Clink).
- **NetBSD:** configura `zsh`, `bash` e `fish` (caso instalados; sessões em `/bin/sh`/`ash` são promovidas/roteadas para `zsh`/`bash`).
- **illumos:** configura `zsh`, `bash` e `fish` (caso instalados).

> 💡 **Novo shell instalado depois?** Se você instalar um novo shell posteriormente (ex: `sudo pacman -S zsh` ou `pkg install zsh`), basta executar `reinstall-shell` (ou reexecutar o `install.sh`) e ele configurará o novo shell automaticamente!

### 🐍 Pré-requisito: Python `3.11+` (Uso Standalone)

O `Shell` funciona de forma totalmente independente dos demais repositórios do ecossistema. Prompts, aliases e a maioria dos utilitários POSIX não exigem Python; apenas os núcleos `make-archive`/`extract-archive`, `virt`/`vm`/`cntr`, `bhyve`, os módulos de sistema em `library/system/` (`library/system/_sys/`, exceto `poweroff`/`reboot` em POSIX puro) e os fluxos sob demanda de `library/desktop/` (`library/desktop/_desktop/`, com detecção, boot e wrappers de editores em POSIX puro) requerem **`python3 >= 3.11` (apenas stdlib)**. Quando usado junto ao `Setup`, `common/cli/python-runtime.sh` instala o runtime automaticamente. Em instalações _standalone_, instale a versão estável mais recente do repositório do seu sistema (sem fixar número de versão):

- **Debian / Ubuntu / Devuan (`apt`):**

```sh
sudo apt update && sudo apt install -y --no-install-recommends python3
```

- **Fedora / Rocky / RHEL (`dnf`):**

```sh
sudo dnf install -y python3
```

- **Arch Linux / MSYS2 UCRT64 (`pacman`):**

```sh
sudo pacman -S --needed python
```

```sh
pacman -S --needed mingw-w64-ucrt-x86_64-python
```

- **openSUSE (`zypper`), Alpine (`apk`) e Void (`xbps`):**

```sh
sudo zypper install -y python3
```

```sh
sudo apk add --no-cache python3
```

```sh
sudo xbps-install -Sy python3
```

- **FreeBSD (`pkg`) e OpenBSD (`pkg_add`):**

```sh
sudo pkg install -y lang/python3
```

```sh
doas pkg_add -I python%3
```

- **NetBSD (`pkgin` / `pkgsrc`):**

```sh
pkg="$(pkgin search '^python3[0-9]' | awk '{print $1}' | sed -n 's/^python3\([0-9][0-9]*\)-.*/\1/p' | sort -n | tail -n 1)" && [ -n "${pkg}" ] && doas pkgin -y install "python3${pkg}"
```

- **illumos / OmniOS (`pkg` IPS):**

```sh
pkg="$(pkg list -aH 'runtime/python-3*' | awk '{print $1}' | sort -t - -k 2,2n | tail -n 1)" && [ -n "${pkg}" ] && pfexec pkg install --accept "${pkg}"
```

- **macOS (`brew`)** (garanta `$(brew --prefix)/bin` antes de `/usr/bin` no `PATH` para sobrepor o `python3` legado do sistema):

```sh
brew install python
```

- **Windows (`winget`):**

```powershell
$id = (winget search --id Python.Python.3. --source winget | Select-String -Pattern 'Python\.Python\.3\.\d+' -AllMatches).Matches.Value | Sort-Object { [version]($_ -replace '^Python\.Python\.', '') } | Select-Object -Last 1
winget install --id $id --exact --accept-package-agreements --accept-source-agreements
```

### 🗺️ Matriz de Caminhos de Instalação do Shell

| Localização Canônica         | Escopo / Privilégios           |  Status & Recomendação   | Casos de Uso & Contexto                                                                               |
| :--------------------------- | :----------------------------- | :----------------------: | :---------------------------------------------------------------------------------------------------- |
| **`/usr/local/share/shell`** | Global / FHS (`root` / `sudo`) | 🟢 **Padrão de Sistema** | Estações de trabalho e servidores administrados onde `root` e admin compartilham o mesmo runtime.     |
| **`~/.local/share/shell`**   | XDG Data (Rootless)            |    ⭐ **Recomendado**    | Ambientes rootless, Linux, BSDs, macOS e MSYS2 com isolamento completo de usuário.                    |
| **`~/.config/shell`**        | XDG Config (Rootless)          |  🔵 **Alternativa XDG**  | Usuários que preferem manter todas as configurações de ferramentas centralizadas sob `~/.config`.     |
| **`~/.shell`**               | Home Direta (Clássico UNIX)    |  ⚪ **Fallback Legado**  | Servidores antigos, ambientes restritos sem suporte XDG ou preferência por dotdir na raiz da `$HOME`. |

---

### 🐧 Unix & 🪟 MSYS2 (Modo Rootless — Recomendado)

A abordagem recomendada privilegia a independência de usuário e zero acoplamento administrativo (`sudo`):

#### Opção A: XDG Data (Canônico Rootless — Recomendado)

```sh
git clone "https://github.com/GabrielFrigo4/shell" "${HOME}/.local/share/shell"
sh "${HOME}/.local/share/shell/install.sh" --context desktop
```

#### Opção B: XDG Config (Ergonomia unificada sob ~/.config)

```sh
git clone "https://github.com/GabrielFrigo4/shell" "${HOME}/.config/shell"
sh "${HOME}/.config/shell/install.sh" --context desktop
```

#### Opção C: Home Direta (Fallback Clássico UNIX / Ambientes Legados)

```sh
git clone "https://github.com/GabrielFrigo4/shell" "${HOME}/.shell"
sh "${HOME}/.shell/install.sh" --context desktop
```

---

### 🏛️ Linux / 😈 FreeBSD / 🍎 macOS (Modo Global de Sistema — Padrão com Sudo)

Padrão em estações de trabalho e servidores administrados onde o par `root` + usuário administrador compartilha a mesma pilha de terminal:

```sh
sudo git clone "https://github.com/GabrielFrigo4/shell" "/usr/local/share/shell"
sh "/usr/local/share/shell/install.sh" --context desktop
```

### ⚙️ Opções do Instalador

| Opção        | Atalho | Valores                                                        |  Padrão   | Descrição                                                                                                                                             |
| :----------- | :----: | :------------------------------------------------------------- | :-------: | :---------------------------------------------------------------------------------------------------------------------------------------------------- |
| `--context`  |  `-c`  | `desktop`, `server`, `container`                               | `desktop` | Perfil de contexto do ambiente (`desktop-*` carrega apenas quando `desktop`).                                                                         |
| `--shell`    |  `-s`  | `all`, `zsh`, `bash`, `sh`, `ksh`, `fish`, `pwsh`, `nu`, `cmd` |   `all`   | Instala em todos os shells detectados ou em um alvo específico.                                                                                       |
| `--userland` |  `-u`  | `default`, `gnu`, `bsd`                                        | `default` | Governa a precedência GNU vs. BSD no `$PATH`, grava `SHELL_USERLAND` em `~/.profile` e `conf.d/00-shell-userland.fish`.                               |
| `--runtime`  |  `-r`  | `auto`, `native`, `compat`, `container`, `vm`                  |  `auto`   | Define a camada de execução/isolamento multi-SO (com fallback em cascata), gravando `SHELL_RUNTIME` em `~/.profile` e `conf.d/00-shell-runtime.fish`. |
| `--pure`     |        | Flag booleana                                                  |  Ativado  | Modo padrão: templates standalone nativos, zero overhead e boot instantâneo.                                                                          |

> 💡 **Segregação Userland (`--userland=default|bsd|gnu`) & Permissões Canônicas:**
> Em modo `default` ou `bsd`, diretórios GNU (`gnubin` / `/usr/gnu/bin`) nunca precedem as ferramentas nativas do sistema no `$PATH` (evitando sequestro acidental de `ls`, `stat` e utilitários BSD/illumos). Em modo `gnu`, diretórios GNU reais são inseridos antes das ferramentas de sistema (preservando `~/.local/bin` na frente) acompanhados de cache de aliases `g*` validados por `--version` e suporte a `gls` via `_shell_ls`. O `install.sh` também garante `0755` apenas nos entrypoints com `#!` (`shell.sh`, `init.sh`, `install.sh`, `benchmark.sh`, `.githooks/*` e scripts em `.scripts/`) e `0644` em todas as bibliotecas `sourced` e documentações.

---

## ⚡ Comandos Mais Usados

| Comando / Alias                                                                   | Ação                                                                                                                                                | Destino                    |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| :-------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------------------------------------------- | :------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------- |
| `update-all` / `upall` / `u`                                                      | **Orquestrador Global:** Árvore coordenada (`upsys` → `uppm` → `uptls` → `upenv` → `cleansys`).                                                     | Universal                  |
| `update-system` / `upsys`                                                         | Atualiza pacotes do sistema operacional nativo (+ FreeBSD Ports quando presente).                                                                   | Universal                  |
| `update-packages` / `uppm`                                                        | Atualiza gerenciadores extras não-sistema (AUR, Linuxbrew, Flatpak, Snap, MAS, AppImage).                                                           | Universal                  |
| `update-tools` / `uptls`                                                          | Orquestrador oportunista de ferramentas globais (`upnpm`, `upuv`, `uprust`, `upcargo`, `upgo`, `upgem`, `upagy`, etc.).                             | Universal                  |
| `update-environment` / `upenv`                                                    | Sincroniza repositórios residentes do ecossistema (`upsh`, `upvt`, `uped`, `uprc`, `upstp`).                                                        | Universal                  |
| `update-npm` / `upnpm`                                                            | Atualiza pacotes globais do npm (`npm update -g`) com detecção automática de escrita/elevação.                                                      | Universal                  |
| `update-agy` / `upagy`                                                            | Atualiza o binário do Antigravity CLI (`agy update`, com elevação automática quando necessário).                                                    | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `update-shell` / `upsh`                                                           | Atualiza o repositório ativo do shell (`/usr/local/share/shell`, `~/.local/share/shell`, `~/.config/shell` ou `~/.shell`), limpa cache e recarrega. | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `update-editors` / `uped`                                                         | Atualiza as configurações residentes ativas dos editores (`~/.emacs.d`, `~/.config/nvim`, etc.).                                                    | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `update-emacs-modes` / `upmodes`                                                  | Sincroniza diretamente os submódulos Elisp locais (`~/.emacs.d/usr/local/*`) com o upstream remoto.                                                 | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `update-profile` / `uprc` / `sync-profile`                                        | Atualiza o repositório do profile (`~/.local/share/profile` ou `~/.config/profile`), reaplica dotfiles/skills e recarrega `~/.profile`.             | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `reinstall-shell` / `resh`                                                        | Reexecuta o instalador em todos os shells instalados no SO.                                                                                         | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `clean-cache` / `ccache`                                                          | Limpa o cache em memória e tmpfs de todos os detectores do ambiente.                                                                                | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `clean-system` / `cleansys` / `clearsys` / `sysclean` / `syscls` / `clear-system` | Limpa pacotes órfãos (autoremove), dependências obsoletas e caches de pacotes.                                                                      | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `update-vault` / `upvt`                                                           | Sincroniza segredos (`~/.local/share/vault`) e recarrega chaves SSH.                                                                                | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `bench-shell` / `bsh` / `shell-bench`                                             | Mede a latência de inicialização dos shells e módulos isolados.                                                                                     | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `runtime [modo \                                                                  | status \                                                                                                                                            | exec]`/`runtime-exec`/`rt` | Controla e executa cargas de trabalho via `SHELL_RUNTIME` (`auto`, `native`, `compat`, `container`, `vm` com cascata automática por SO). | Universal                                                                                                                                                   |                                                                                                                                                                   |                     |
| `agy` / `agy-compat` / `agy-bhyve` / `agy-container`                              | Despachante multi-backend do Antigravity CLI regulado por `SHELL_RUNTIME` (Linuxulator, Bhyve, Container/Jail, KVM, VZ, WSL ou nativo).             | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `update-wifi` / `upwf`                                                            | Sincroniza credenciais Wi-Fi configuradas com o SO.                                                                                                 | Linux, BSD, Windows        |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `update-network` / `upnet`                                                        | Valida conectividade e sincroniza credenciais de rede.                                                                                              | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `editor [alvo]` / `e`                                                             | Abre o editor padrão configurado na cascata de prioridade.                                                                                          | `$VISUAL` / `$EDITOR`      |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `open-helix` / `oh` / `h`                                                         | Abre o Helix no alvo especificado (padrão: `.`).                                                                                                    | `hx`                       |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `emacs-client` / `ec` / `.scripts/emacs-client`                                   | Abre o Emacs GUI com sondagem de saúde (`timeout 2`) e recuperação segura do socket/daemon.                                                         | `emacsclient` / `.scripts` |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `emacs-open` / `oe`                                                               | Abre o Emacs GUI no alvo especificado (padrão: `.`).                                                                                                | `emacsclient`              |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `emacs-nw` / `en` / `enw`                                                         | Abre o Emacs no terminal (`emacsclient -t`) sem alvo padrão (espelho de `emacs-client` / `ec`).                                                     | `emacsclient -t`           |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `emacs-open-nw` / `oen` / `oenw`                                                  | Abre o Emacs no terminal no alvo especificado (padrão: `.`) (espelho de `emacs-open` / `oe`).                                                       | `emacsclient -t`           |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `open-code` / `oc`                                                                | Abre o VS Code no alvo especificado (padrão: `.`).                                                                                                  | `code` / `vscode`          |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `mount-device` / `mntdev` / `mdev`                                                | Monta celular em `~/Device` via GVfs/KIO-FUSE/GSConnect/ADB.                                                                                        | Desktop                    |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `umount-device` / `umdev` / `udev`                                                | Desmonta e desconecta `~/Device` com segurança.                                                                                                     | Desktop                    |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `ports` / `pts`                                                                   | Inspeciona portas de rede em escuta (`ss` > `netstat` > `sockstat`)                                                                                 | Servidor / Desktop         |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `services` / `svc`                                                                | Inspeciona status dos serviços (`systemctl` > `service` > `rc-status`)                                                                              | Servidor / Desktop         |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `l`, `ll`, `la`, `lt`                                                             | Listagem moderna com ícones e status git (`eza`/`exa`/`ls`) em TTY; saída pura em pipe.                                                             | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `g <termo>`                                                                       | Busca inteligente de texto em arquivos (`rg` > `grep`).                                                                                             | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `c <arquivo>` / `b`                                                               | Visualizador formatado com syntax highlighting (`bat` > `cat`).                                                                                     | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `f <alvo>` / `ff`                                                                 | Localizador ultrarrápido de arquivos (`fd` > `find`).                                                                                               | Universal                  |                                                                                                                                          |                                                                                                                                                             |                                                                                                                                                                   |                     |
| `lx` / `fb` / `ob` / `nb` / `ix [-n <nome>] [create \                             | start \                                                                                                                                             | stop \                     | ssh \                                                                                                                                    | destroy]`                                                                                                                                                   | Orquestradores de VMs multi-OS (Debian/Rocky/Alpine Linux, FreeBSD, OpenBSD, NetBSD, OmniOS) com IP dinâmico em `~/.local/state/shell/vms/` e `--share` opcional. | Bare-Metal Multi-OS |
| `fbc` / `lxc` / `ixc` / `cntr [-n <nome>] [create \                               | start \                                                                                                                                             | stop \                     | destroy]`                                                                                                                                | Containers de sistema (Bastille Jails, Linuxulator Devuan/Alpine+OpenRC, Incus LXC, illumos Zones) com compartilhamento nativo `--share` (`nullfs`/`lofs`). | FreeBSD, Linux, illumos                                                                                                                                           |                     |

> 📖 **Consulte o catálogo completo de atalhos e variáveis em [docs/ALIASES.md](docs/ALIASES.md).**

---

## 🔤 Tipografia & Requisitos de Terminal

Para a renderização visual precisa dos prompts, glifos do Powerline (``, ``, ``) e ícones de status (``, ``, ``, `󰣆`, ``, `󰊢`):

- **Fonte Oficial Homologada:** **`JetBrainsMono Nerd Font`** (versão 3.x+). Suas hastes de peso 400 (15% mais encorpadas) e proporções de célula fornecem alinhamento geométrico perfeito com Box-Drawing e Powerline.
- **Suporte a Cores:** Terminal com suporte a ANSI 256 colors ou TrueColor (24-bit).
- **Emuladores Recomendados:** Alacritty, Kitty, WezTerm, Foot, Windows Terminal.

---

## 📚 Documentação Técnica Completa

Para aprofundar na arquitetura, comportamentos por contexto e motores de detecção:

- 🏛️ **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)**: Ciclo de vida da sessão interativa, cascata de sourcing e orçamento de latência (&lt; 64ms).
- 🎯 **[docs/CONTEXTS.md](docs/CONTEXTS.md)**: Especificação dos perfis `desktop`, `server` e `container` (com auto-detecção WSL).
- 🧠 **[docs/DETECTION.md](docs/DETECTION.md)**: Reconhecimento de SOs, famílias de distros Linux, dark mode (D-Bus/XDG Portal) e integração GTK/Qt/Electron.
- 🖌️ **[docs/THEMES.md](docs/THEMES.md)**: Contratos visuais dos prompts (Zsh, Bash, Sh, Ksh, Fish), paleta ANSI e fallback para TTYs puros.
- 🗺️ **[docs/ALIASES.md](docs/ALIASES.md)**: Dicionário exaustivo de comandos públicos, atalhos e variáveis de ambiente.

---

## 📁 Estrutura do Repositório

```mermaid
flowchart TD
    RC["🐚 Arquivo RC / Entrypoint (~/.zshrc, ~/.bashrc, ~/.shrc, ~/.kshrc, config.fish)"] --> CBASE["⚙️ 1. core/{detect,ui,elevate,perms,path}.sh"]
    CBASE --> LIB["📚 2. library/*.sh (desktop.sh exclusivo de desktop)"]
    LIB --> TENV["⚙️ 3. target/{OS}/environment.sh (--userland)"]
    TENV --> CORE["⚙️ 4. core/{environment,userland,runtime,vault}.sh"]
    CORE --> CTX["🎯 5. context/{CONTEXT}/{common,OS}.sh"]
    CTX --> TGT["🎨 6. target/{OS}/{SHELL}/prompt.sh"]
    TGT --> THM["🖌️ 7. theme/{SHELL}.sh"]
```

- 🐚 **`shell.sh` / `init.sh`**: Interface unificada de componente e entrypoint executável (`0755`) com carregamento condicional de `library/desktop.sh` restrito a `SHELL_CONTEXT=desktop` e sub-módulos _lazy_ (`desktop/{device,kiosk,session}.sh`).
- 🔧 **`.scripts/`**: Artefatos de runtime e completions do Shell (`emacs-client`, `agy-export.py`, `library/_cli_spec.py + spec.py`, `completions-spec.json` [catálogo canônico gerado], `completions/` [extratores modulares por shell], `gen-completions.py` e `audit-completions.py`, gerando `completions/specs/*.json` e `parity-matrix.json`, com `-export-ignore` para os arquivos usados em runtime no `.gitattributes`) ao lado do ferramental compartilhado sincronizado do `Template` (`actions.py`, `ui.sh`, `lib/`, `hooks/` e `tasks/`).
- ⚙️ **[core/](core/README.md)**: Os 10 módulos fundacionais e interativos do shell (`detect.sh`, `ui.sh`, `elevate.sh`, `perms.sh`, `path.sh`, `deploy.sh`, `environment.sh` com `PYTHONPYCACHEPREFIX`, `userland.sh`, `runtime.sh` e `vault.sh`).
- 📚 **[library/](library/README.md)**: Biblioteca padrão (`0644`) organizada em 5 dispatchers de domínio com subpastas especializadas (`desktop/`, `system/`, `functions/`, `ecosystem/`, `virtualization/`, com a camada de compatibilidade `_compat.py`, núcleos `_archive/`, `_hyp/`, `_sys/` e `_desktop/` em Python `3.11+` stdlib e wrappers finos).
- 🎯 **[context/](context/README.md)**: Orquestrador de perfis operacionais (`desktop`, `server`, `container`).
- 🖌️ **[theme/](theme/README.md)**: Motores de renderização de prompts (`zsh.sh`, `bash.sh`, `sh.sh`, `ksh.sh`) e paleta `common/`.
- 🎨 **[target/](target/README.md)**: Configurações por sistema operacional (`linux`, `freebsd`, `openbsd`, `netbsd`, `illumos`, `macos`, `windows`) e runtimes comuns em [target/common/](target/common/README.md) (incluindo `fish/`, `nushell/` e perfis nativos Windows `powershell`, `cmd`).

---

## 🔒 Invariante de Runtime Somente-Leitura (Read-Only Shell Bootstrap)

O carregamento interativo do shell (`shell.sh`, `init.sh`, `core/*`, `library/*`, `context/*`, `theme/*`) **DEVE ser estritamente somente-leitura** em relação a arquivos persistentes do usuário, dotfiles e configuração global de ferramentas:

- **Proibido em Boot/Prompt:** Abrir um shell ou atualizar o prompt **nunca** deve criar, reescrever ou aplicar `sed` em `~/.profile`, `~/.xprofile`, `~/.zshenv`, `~/.config/environment.d/*`, symlinks em `~/.local/bin/*`, chaves `gsettings` ou `git config --global`.
- **Escritores Autorizados:** Apenas o instalador (`install.sh`) e comandos explícitos invocados pelo usuário (`start-session` / `start_session`, `update-*`) têm autorização para mutar dotfiles, symlinks ou configurações persistentes.
- **Única Exceção Efêmera:** Caches voláteis de sessão/detecção sob `${XDG_RUNTIME_DIR}` ou `${XDG_CACHE_HOME}` (que podem ser descartados sem afetar o repositório nem dotfiles).

---

## 🌐 Matriz de Plataformas & Classes de Shells

- **7 SOs Cidadãos de Primeira Classe (Out-of-the-Box):** `Linux`, `FreeBSD`, `Windows`, `macOS`, `OpenBSD`, `NetBSD` e `illumos`.
- **2 Classes de Shells:**
    - **Classe Ouro (Nativos POSIX/BSD):** `zsh`, `bash`, FreeBSD `sh` e OpenBSD `ksh` — todos os módulos `.sh` funcionam integralmente, com uso normal de `local` dentro de funções e zero vazamento de escopo (`dash`, `ksh93` do illumos e NetBSD `sh` estão fora de escopo).
    - **Classe Alternativa (Paridade Funcional):** `fish`, `nushell`, `pwsh` (PowerShell 7+) e `cmd` + Clink, além do `aweshell` sincronizado.

### 📐 Contrato de Interface Homogênea Multi-SO / Multi-Shell

- **Mesma interface em todos os shells e SOs:** todo comando presente em mais de um shell ou sistema operacional preserva exatamente o mesmo nome, subcomandos e flags canônicas (por exemplo, `--distro`, `--setup`, `-n/--name`, `--help`, `--info`).
- **Valores adaptados ao backend do host:** apenas os _valores_ aceitos por uma opção variam conforme a tecnologia nativa do SO (por exemplo, containers no FreeBSD usam `devuan`/`alpine` via Linuxulator/Bastille, enquanto no Linux usam o backend nativo `lxc`/`docker`/`podman`).
- **Geração 100% automática de JSONs por shell (`make completions`):** cada shell possui seu próprio extrator modular em `.scripts/completions/` (`extract_posix.py`, `extract_fish.py`, `extract_nu.py`, `extract_pwsh.py`, `extract_cmd.py`), que lê os arquivos reais do repositório em tempo de build/commit (zero custo no boot) e gera `completions/specs/{posix,fish,nu,pwsh,cmd}.json` filtrados sem comandos fantasma, além de `completions/specs/parity-matrix.json` para inspecionar cobertura e eventuais dessincronizações entre shells.

---

## 🚀 Setup do Projeto & Ganchos Git

Para configurar o ambiente de desenvolvimento local, ativar os quality gates automáticos e validar a integridade do repositório (`make hooks`, `make test`, `make bench`, `make format` / `make prettier`, `make ci`):

```sh
make hooks
make test
make format
make bench
make ci
```

> 🤝 **Instruções Detalhadas:** Consulte o [CONTRIBUTING.md](CONTRIBUTING.md) para convenções de commits, orçamentos de latência, regras de compatibilidade multi-shell e diretrizes de desenvolvimento.
