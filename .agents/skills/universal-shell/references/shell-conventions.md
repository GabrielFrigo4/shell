# Convenções Estruturais, Guards e Validação Multi-Shell

Detalhes operacionais realocados de `.agents/rules/shell.md` e `SKILL.md` para manter os arquivos principais dentro do orçamento de 6 KB sem perda de informação.

## 1. Arquitetura de Comentários e Banners (Regra do Não-Vazamento)

- **Zero comentários narrativos:** separe blocos lógicos por linhas em branco em scripts, templates e blocos Markdown.
- **Camada 1 (Header Banner):** linhas 2 a 4 de entrypoints (`install.sh`, etc.), delimitado por 64 hífens (`# ----------------------------------------------------------------`).
- **Camada 2 (Delimitadores internos de 32 colunas):**
    - Seção principal (32 `=`): `### ================================` (contextos terminam com a plataforma sem parênteses: `COMMON`, `LINUX`, `FREEBSD`, `WINDOWS`).
    - Subseção (32 `-`): `### --------------------------------`.
    - Título em **MAIÚSCULAS**, sem parênteses, sem numeração arbitrária e com no máximo 32 caracteres após `### ` (total de 36 colunas).
- **CI/CD:** use esses mesmos blocos em vez de `echo "=== ... ==="`.

## 2. Heredocs, Guarda Interativa e Auto-Correção de `SHELL`

- **Heredocs indentados:** use `cat <<- 'EOF'` com TABs de indentação (aspas simples em `'EOF'` quando não houver interpolação).
- **Guarda interativa (`INTERACTIVE GUARD`):** todo RC gerado (`.bashrc`, `.zshrc`, `.shrc`) inicia com:

```sh
### ================================
### INTERACTIVE GUARD
### ================================
case "$-" in
	*i*) ;;
	*) return ;;
esac
```

- **Auto-correção de `SHELL` em shells aninhados:** use casamento em memória:

```sh
_current_sh="${_DETECTED_SHELL:-$(_detect_shell)}"
case "${SHELL:-}" in
	*"/${_current_sh}") ;;
	*) export SHELL="$(command -v "${_current_sh}" 2> "/dev/null")" ;;
esac
unset _current_sh
```

- **Invocação pelo shell ativo:** dispare sub-rotinas (`install.sh`, `benchmark.sh`) via `command -v "$(_detect_shell)" || command -v zsh || command -v bash || command -v sh`, nunca `sh` cego quando o script exigir `kebab-case`. Em scripts utilitários Linux, mantenha guard de auto-elevação para `zsh`/`bash` se iniciados sob `dash`.

## 3. Lazy Loading de `desktop/` e `--userland=gnu`

- `library/desktop.sh` carrega apenas quando `SHELL_CONTEXT="desktop"` (zero overhead em `server` e `container`), carregando `desktop/{detect,theme,emacs,apps}.sh` e registrando wrappers _lazy_ para `device.sh`, `kiosk.sh` e `session.sh` (`kiosk.sh` carrega `session.sh` via `_kiosk_ensure_session`).
- `--userland=gnu` (`install.sh --userland [default|gnu|bsd]` e função `userland` em `core/userland.sh`) é opt-in: nos modos `default` e `bsd`, diretórios `gnubin` não entram à frente do `PATH` (no illumos, `/usr/gnu/bin` fica ao final via `path-back`), sendo promovidos e cacheados em `${XDG_CACHE_HOME:-${HOME}/.cache}/shell/gnu_aliases_<os>.sh` apenas quando `gnu` é ativado.

## 4. Matriz Completa de Validação Multi-Shell

Ordem obrigatória: `zsh` → `bash` → `sh`/`ksh` → `fish` (FreeBSD inclui `sh -n`; OpenBSD inclui `ksh -n`; demais SOs validam `zsh -n`, `bash -n` e `fish -n` quando disponível):

```sh
find . -name "*.sh" -not -path "*/.git/*" -not -path "*/bash/*" -not -name "bash.sh" -not -path "*/ksh/*" -not -name "ksh.sh" -exec sh -c 'for _f in "$@"; do zsh -n "${_f}" || exit 1; done' sh {} +
find . -name "*.sh" -not -path "*/.git/*" -not -path "*/zsh/*" -not -name "zsh.sh" -not -path "*/ksh/*" -not -name "ksh.sh" -exec sh -c 'for _f in "$@"; do bash -n "${_f}" || exit 1; done' sh {} +
for _sh_file in shell.sh init.sh install.sh benchmark.sh .scripts/emacs-client .githooks/pre-commit .githooks/commit-msg; do
	sh -n "${_sh_file}" || exit 1
done
for _fish_file in target/common/fish/*.fish; do
	[ -f "${_fish_file}" ] && fish -n "${_fish_file}"
done
```
