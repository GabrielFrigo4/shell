---
name: universal-shell
description: >-
    ATIVE ao estender, refatorar ou auditar o Universal Shell: módulos em core/,
    library/ (incluindo _archive/, _hyp/, _sys/ em Python e flua), context/, target/ nos 7 SOs,
    temas de prompt PTY/TTY, Fish/Windows parity, performance sub-20ms e gates de CI.
---

# Universal Shell — Runbook de Desenvolvimento e Arquitetura

Guia operacional para evoluir e auditar o repositório `Shell` (`/usr/local/share/shell` ou `~/.local/share/shell`).

## 1. Mapeamento de Camadas

| Camada         | Diretório  | Papel e Responsabilidade                                                                                                                                 | Exemplos                                              |
| :------------- | :--------- | :------------------------------------------------------------------------------------------------------------------------------------------------------- | :---------------------------------------------------- |
| **Núcleo**     | `core/`    | 10 módulos: `detect`, `ui`, `elevate`, `perms`, `path`, `environment`, `userland`, `runtime`, `vault`, `deploy`                                          | `_detect_os`, `_ui_ok`, `userland`, `rt`, `agy`       |
| **Biblioteca** | `library/` | 5 domínios (`desktop`, `system/` com `_sys/` Python, `functions/` com `_archive/` Python, `ecosystem`, `hypervisor/` com `_hyp/` Python e `freebsd.lua`) | `update-all`, `pf-status`, `fb`, `lx`, `ix`, `gui`    |
| **Contextos**  | `context/` | Perfis (`desktop`, `server`, `container`, WSL integrado) em `common.sh` e `<os>.sh`                                                                      | `ports`/`pts`, `svc`, temas GUI                       |
| **Targets**    | `target/`  | Especializações por SO (`linux`, `freebsd`, `windows`, `openbsd`, `netbsd`, `illumos`, `macos`) e `common/`                                              | `PROMPT_OS_*`, `bhyve.sh`, `fish/`, `pwsh`/`nu`/`cmd` |
| **Temas**      | `theme/`   | Prompts (`zsh.sh`, `bash.sh`, `sh.sh`, `ksh.sh`) e estilos `pty/` + `tty/`                                                                               | Prompt 1–3 linhas Nerd Fonts, fallback TTY, Git/Got   |

## 2. Matriz de Alvos Interativos (`target/<os>/<shell>`)

| Sistema Operacional |  Alvos Interativos   | Observação Arquitetural                                               |
| :------------------ | :------------------: | :-------------------------------------------------------------------- |
| **FreeBSD**         | `zsh`, `bash`, `sh`  | Único SO com `sh` interativo (`libedit`, buffer C estático 128B/192B) |
| **OpenBSD**         | `zsh`, `bash`, `ksh` | Único SO com `ksh` interativo (`pdksh`, `\x01`, `SHELL_INIT=1`)       |
| **Linux**           |    `zsh`, `bash`     | `sh` (`dash`/Bash `--posix`) rejeita `kebab-case`                     |
| **macOS**           |    `zsh`, `bash`     | Zsh padrão; `sh` é Bash POSIX que rejeita hífens                      |
| **illumos**         |    `zsh`, `bash`     | `sh` (`ksh93`) rejeita hífens; `/usr/gnu/bin` gerido por `userland`   |
| **NetBSD**          |    `zsh`, `bash`     | `sh` (`ash`) rejeita hífens; sessões promovidas para `zsh`/`bash`     |
| **Windows (MSYS2)** |    `zsh`, `bash`     | Emulação POSIX sobre NT (`fork()` 20–60ms); zero subshells no boot    |

## 3. Invariantes Operacionais

1. **Performance (`< 20ms`):** zero `find`/`sed`/`awk`/`grep`/`ps` no boot interativo; use globbing nativo e `${VAR:-$(fallback)}`. No Zsh, completion _lazy_ em `<Tab>` (`_lazy_compinit`), root via `${EUID:-$(id -u)}` e zero `zstyle` em loop.
2. **Detecção em memória:** `_detect_shell` lê `/proc/$$/comm` e `$ZSH_VERSION`/`$BASH_VERSION`/`$KSH_VERSION` sem gravar `_DETECTED_SHELL` em `cache.env`. Recargas (`upsh`, `upvt`, `uprc`, `resh`) usam o shell ativo.
3. **Display e quiosques:** simetria `<função>`, `<função>-wayland`, `<função>-x11` via `_dispatch_display_server`; aliases `wm`/`gui`/`ewm`, `w*`, `x*` sem colisão (`wg`). Wayland encapsula ConsoleKit2 (FreeBSD), preserva `/run/user/$UID/bus` (systemd) ou usa `dbus-run-session`; X11 funde `~/.Xresources`, mapeia `vtN` e executa `_freebsd_vt_bounce`.
4. **Windows e zero-dirty:** no PowerShell, evite aliases circulares e use `Set-Alias -Force -Option AllScope`; no NuShell sincronize `Path`/`PATH` (`ENV_CONVERSIONS`). Produção atualiza via `git pull --ff-only` / `upsh`, mantendo `git status` limpo.

## 4. Referências Especializadas

- [references/ui-framework.md](references/ui-framework.md): API `_ui_*`, escapes ANSI, emissão, guards Zone A/B e scaffolding de comandos/editores.
- [references/shell-conventions.md](references/shell-conventions.md): banners 64/32, heredocs, guard interativo, auto-correção de `SHELL`, lazy loading de `desktop/`, `--userland=gnu` e matriz completa de validação sintática.

## 5. Quality Gates

```sh
make format
make ci
git diff --check
git ls-files --stage
./.githooks/pre-commit
```
