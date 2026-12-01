---
name: universal-shell
description: >-
    Comprehensive guide and operational runbook for extending, refactoring, and auditing the Universal Shell repository.
    Covers interactive target matrix across operating systems, defensive guards, Clean Code standards, and FreeBSD sh parity.
---

# Universal Shell — Development & Architecture Runbook

Guia operacional para estender, refatorar e auditar o repositório **Universal Shell Environment** (`/usr/local/share/shell` ou `~/.local/share/shell`), aderente aos 22 Princípios de Engenharia UNIX + Clean Code.

---

## 1. Mapeamento de Camadas

| Camada         | Diretório  | Papel & Responsabilidade                                                                                                               | Exemplos                                                         |
| :------------- | :--------- | :------------------------------------------------------------------------------------------------------------------------------------- | :--------------------------------------------------------------- |
| **Núcleo**     | `core/`    | 10 módulos: fundação (`detect`, `ui`, `elevate`, `perms`, `path`), runtime (`environment`, `userland`, `runtime`, `vault`) e `deploy`. | `_detect_os`, `_ui_ok`, `userland`, `runtime`, `rt`, `agy`       |
| **Biblioteca** | `library/` | 5 dispatchers de domínio (`desktop`, `system`, `functions`, `ecosystem`, `hypervisor`) e subpastas.                                    | `update-git`, `update-all`, `pf-status`, `fb`, `lx`, `gui`, `wm` |
| **Contextos**  | `context/` | Perfis (`desktop`, `server`, `container` — WSL integrado) divididos em `common.sh` e `<os>.sh`.                                        | `ports`/`pts`, `svc`, temas GUI                                  |
| **Targets**    | `target/`  | Especializações por SO (`linux`, `freebsd`, `windows`, `openbsd`, `netbsd`, `illumos`, `macos`) e `common/`.                           | `PROMPT_OS_*`, `bhyve.sh`, `fish/`, `pwsh`/`nu`/`cmd`            |
| **Temas**      | `theme/`   | Renderização visual de prompts (`zsh.sh`, `bash.sh`, `sh.sh`, `ksh.sh`) e estilos `pty/` + `tty/`.                                     | Prompt 1–3 linhas Nerd Fonts, fallback TTY, Git/Got              |

---

## 2. Matriz Canônica de Alvos Interativos por SO (`target/<os>/<shell>`)

| Sistema Operacional | Alvos Interativos (`target/`) | Observação Arquitetural                                                  |
| :------------------ | :---------------------------: | :----------------------------------------------------------------------- |
| **FreeBSD**         |      `zsh`, `bash`, `sh`      | Único SO com `sh` interativo (`libedit`, buffer C estático 128B/192B).   |
| **OpenBSD**         |     `zsh`, `bash`, `ksh`      | Único SO com `ksh` interativo (`pdksh`, `\x01`, `SHELL_INIT=1`).         |
| **Linux**           |         `zsh`, `bash`         | `sh` (`dash`/Bash `--posix`) rejeita `kebab-case` e não é interativo.    |
| **macOS**           |         `zsh`, `bash`         | Zsh padrão; `sh` é Bash 3.2 POSIX que rejeita hífens.                    |
| **illumos**         |         `zsh`, `bash`         | `sh` (`ksh93`) rejeita hífens; `/usr/gnu/bin` controlado por `userland`. |
| **NetBSD**          |         `zsh`, `bash`         | `sh` (`ash`) rejeita hífens; sessões promovidas para `zsh`/`bash`.       |
| **Windows (MSYS2)** |         `zsh`, `bash`         | Emulação POSIX sobre NT (`fork()` 20–60ms); zero subshells no boot.      |

Além da matriz POSIX, o repositório inclui runtime multiplataforma **Fish** (`target/common/fish/`, com `SHELL_USERLAND` e `SHELL_RUNTIME` isolados em `conf.d/00-shell-*.fish`) e targets nativos Windows (`pwsh`, `nu`, `cmd`). Precedência canônica: `zsh` > `bash` > `sh`/`ksh` > `fish`.

---

## 3. Invariantes Arquiteturais

1. **Baseline & Nomenclatura:** FreeBSD `sh` (`#!/usr/bin/env sh`) é o piso de `core/`, `library/` e `install.sh`. Use `kebab-case` para funções públicas, `_snake_case` para helpers/locais e `SNAKE_CASE` para globais; proíba variáveis crípticas (`_c`, `_u`, `_b`, `_f`).
2. **Performance (< 20ms) & Lazy Loading:**
    - Zero `find`/`sed`/`awk`/`grep`/`ps` no boot interativo; use globbing nativo e `${VAR:-$(fallback)}`.
    - `library/desktop.sh` carrega apenas em `SHELL_CONTEXT="desktop"`, com carregamento _lazy_ de `device.sh`, `kiosk.sh` e `session.sh`.
    - `--userland=gnu` é estritamente opt-in (`core/userland.sh`, cache `gnu_aliases_<os>.sh`); `default` e `bsd` mantêm `gnubin` fora da frente do `$PATH`.
    - **Regra `4a`:** `0755` apenas para entrypoints com `#!` (`shell.sh`, `init.sh`, `install.sh`, `benchmark.sh`, `.githooks/*`, `.scripts/emacs-client`); `0644` para libs `sourced`, configs e docs.
3. **Detecção & Recarga de Shell:** `_detect_shell` lê `/proc/$$/comm` e `$ZSH_VERSION`/`$BASH_VERSION`/`$KSH_VERSION`, sendo estritamente em memória (jamais grave `_DETECTED_SHELL` em `cache.env`). Recargas de RC (`upsh`, `upvt`, `uprc`, `resh`) devem resolver o shell ativo, nunca `_detect_enabled_shell`.
4. **Zsh & Prompts:** Completion _lazy_ em `<Tab>` (`_lazy_compinit`), checagem de root via `${EUID:-$(id -u)}` e zero `zstyle` em loop.
5. **Display Server Dispatcher & Quiosques Multi-TTY:** Simetria `<função>`, `<função>-wayland`, `<função>-x11` via `_dispatch_display_server`; aliases `wm`/`gui`/`ewm`, `w*`, `x*` sem colisão (`wg`). Wayland encapsula ConsoleKit2 (FreeBSD), preserva `/run/user/$UID/bus` (systemd) ou usa `dbus-run-session`; X11 funde `~/.Xresources`, mapeia `vtN` (`/dev/tty*`, `/dev/ttyv*`, `/dev/ttyC*`) e executa `_freebsd_vt_bounce`.
6. **Paridade Windows & Zero-Dirty:** No PowerShell, evite aliases homônimos circulares e use `Set-Alias -Force -Option AllScope`; no NuShell sincronize `Path`/`PATH` (`ENV_CONVERSIONS`); em `upsh`/`resh` sincronize perfis físicos sem `Environment/` hardcoded. Produção (`/usr/local/share/shell` / `~/.local/share/shell`) atualiza apenas via `git pull` / `upsh`, mantendo `git status` limpo.

---

## 4. Referências Especializadas

- **[references/ui-framework.md](references/ui-framework.md):** Framework semântico `_ui_*`, portabilidade POSIX, escapes ANSI (`$'\e'` / `\x1b`), Zone A/B `command -v`, `[ -t 1 ]`, `cat <<- 'EOF'` e scaffolding de novos comandos/editores.

---

## 5. Quality Gates & Validação

```sh
make format
make ci
git diff --check
git ls-files --stage
./.githooks/pre-commit
find . -name "*.sh" -not -path "*/.git/*" -not -path "*/Open Source/*" -not -path "*/OSS/*" -not -path "*/bash/*" -not -name "bash.sh" -not -path "*/ksh/*" -not -name "ksh.sh" -exec sh -c 'for _f in "$@"; do zsh -n "${_f}" || exit 1; done' sh {} +
find . -name "*.sh" -not -path "*/.git/*" -not -path "*/Open Source/*" -not -path "*/OSS/*" -not -path "*/zsh/*" -not -name "zsh.sh" -not -path "*/ksh/*" -not -name "ksh.sh" -exec sh -c 'for _f in "$@"; do bash -n "${_f}" || exit 1; done' sh {} +
for _sh_file in shell.sh init.sh install.sh benchmark.sh .scripts/emacs-client .githooks/pre-commit .githooks/commit-msg; do
	sh -n "${_sh_file}" || exit 1
done
for _fish_file in target/common/fish/*.fish; do
	[ -f "${_fish_file}" ] && fish -n "${_fish_file}"
done
```
