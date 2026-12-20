---
description: Regras de engenharia, Triângulo Dourado, runtime somente-leitura, portabilidade e nomenclatura do Universal Shell.
globs: "**/*"
always_on: true
---

# Universal Shell — Regras de Engenharia

Estas diretrizes aplicam-se a qualquer modificação no repositório `Shell` (`/usr/local/share/shell` ou `~/.local/share/shell`). Detalhes estendidos de banners, heredocs, guards e matriz de validação vivem na skill `universal-shell` (`references/`).

## 1. Triângulo Dourado e Runtime Somente-Leitura

1. **Estabilidade:** imunidade a regressões e shells aninhados (`zsh → bash → ksh → sh`). Não persista tipo ou estado de shell em disco compartilhado (`cache.env`). Resiliência em raw TTY e rigor `noclobber`.
2. **Eficiência:** boot sub-20ms; evite subprocessos no caminho crítico (`id -un`, `which`, `expr`).
3. **Conveniência:** autocompletion por menu, busca reversa, dark mode e `update-all`; nenhuma otimização deve degradar a ergonomia interativa.
4. **Runtime somente-leitura:** a inicialização interativa (`shell.sh`, `init.sh`, `core/*`, `library/*`, `context/*`, `theme/*`) é somente-leitura para dotfiles, symlinks, `gsettings` e `git config --global`. Mutações persistentes pertencem apenas ao `install.sh` e a comandos explícitos do usuário (caches efêmeros em `${XDG_RUNTIME_DIR}`/`${XDG_CACHE_HOME}` são a única exceção).

## 2. Portabilidade: Script Portável vs. Alvo Interativo

- **Baseline interativo (Classe Ouro):** FreeBSD `sh` é o piso de `core/`, `library/` e `install.sh` (exceto entrypoints POSIX estritos). Em `target/`, `sh` existe apenas no FreeBSD e `ksh` apenas no OpenBSD; os demais SOs usam `zsh` e `bash`, além de Fish (`target/common/fish/`) e targets Windows (`pwsh`, `nu`, `cmd`). `dash` e NetBSD `sh` não são alvos interativos.
- **Ordem canônica de enumeração:** `zsh` → `bash` → `sh`/`ksh` → `fish`.
- **Escapes ANSI:** `$'\e'` é o padrão em `zsh`, `bash` e FreeBSD `sh`; em OpenBSD `ksh` e `Makefile`, use `printf '\x1b'` (em `sh` universal com `dash`, `awk 'BEGIN { printf "%c", 27 }'`). Não use notação octal em escapes; octal fica restrito a `chmod` em 4 dígitos.
- **Programação defensiva:** valide executáveis com `command -v <bin> > "/dev/null" 2>&1` antes de criar aliases; proteja emissão ANSI com `[ -t 1 ]`; isole recursos específicos de Zsh, Bash e Fish em seus diretórios.
- **Migração híbrida:** lógica complexa vive em `library/functions/_archive/`, `library/virtualization/_hyp/` e `library/system/_sys/` (Python `3.11+` stdlib, apoiados por `library/_compat.py`) e `freebsd.lua` (FreeBSD `flua`), mantendo wrappers POSIX enxutos.

## 3. Nomenclatura e Regra 4a

- **`kebab-case` (público):** comandos interativos (`mount-device`, `update-all`, `open-helix`, `path-front`).
- **`_snake_case` (privado):** helpers e variáveis internas descritivas (`_user_color`, `_prompt_symbol`, `_module`); evite abreviações crípticas (`_c`, `_u`, `_b`, `_f`), aceitando acrônimos canônicos (`_os`, `_ip`, `_pid`, `_ppid`).
- **`SCREAMING_SNAKE_CASE` (global):** constantes e variáveis de ambiente (`PATH`, `SHELL_REPO_DIR`, `SHELL_CONTEXT`).
- **Regra 4a:** `0755` (`100755`) apenas para entrypoints com `#!` (`shell.sh`, `init.sh`, `install.sh`, `benchmark.sh`, `.githooks/*`, `.scripts/emacs-client`); `0644` (`100644`) para libs sourced (`core/`, `library/`, `context/`, `target/`, `theme/`), configs e docs. Aspas em `> "/dev/null" 2>&1` e `"${VAR}"`.

## 4. Decisões Intencionais e Validação

- **Login shell base + auto-`exec` PTY:** manter `/bin/sh` (FreeBSD) e `/bin/ksh` (OpenBSD) no `/etc/passwd` com promoção automática para `zsh`/`bash` em `target/{freebsd/sh,openbsd/ksh}/terminal.sh` é intencional para boot e SSH.
- **Paridade visual do FreeBSD `/bin/sh` (`theme/sh.sh`):** manter temas `single`/`single-mini` em PTY usando `LC_ALL=C` para contagem de bytes sem forks; não degradar para ASCII fora do raw TTY.
- **Checklist:** `git diff --check`, `git ls-files --stage` (Regra 4a), `./.githooks/pre-commit` e validação sintática multi-shell (`zsh -n`, `bash -n`, `sh -n`/`ksh -n`, `fish -n`, conforme `references/shell-conventions.md`).
