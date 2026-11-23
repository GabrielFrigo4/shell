# UI Framework (`_ui_*`), Portabilidade POSIX & Templates

Guia de referência para emissão semântica de interface, portabilidade FreeBSD `sh`, escapes ANSI e scaffolding de comandos no **Universal Shell**.

---

## 1. Framework Semântico de Emissão (`_ui_*`)

Proibido usar `echo` ad-hoc com emojis em orquestradores, instaladores ou bibliotecas. Utilize sempre os helpers de `core/ui.sh` (com fallback limpo quando `stdout`/`stderr` não for TTY ou `TERM=dumb`):

| Função           | Prefixo TTY (Cores ANSI)               | Fallback Plano        | Propósito                                         |
| :--------------- | :------------------------------------- | :-------------------- | :------------------------------------------------ |
| **`_ui_step`**   | `\e[1;36m==>\e[0m ` (Ciano)            | `==> `                | Início de etapa principal de execução             |
| **`_ui_sub`**    | `\e[1;34m  ↳\e[0m ` (Azul)             | ` ->`                 | Subtarefa ou item sob processamento               |
| **`_ui_ok`**     | `\e[1;32m  ✅\e[0m ` (Verde)           | ` OK`                 | Operação concluída com sucesso                    |
| **`_ui_warn`**   | `\e[1;33m  ⚠️ \e[0m ` (Amarelo)        | ` WARN`               | Alerta ou falha não bloqueante                    |
| **`_ui_err`**    | `\e[1;31m  ❌\e[0m ` (Vermelho, `>&2`) | ` FAIL` (`>&2`)       | Erro fatal ou falha operacional                   |
| **`_ui_info`**   | `\e[1;35m  ℹ️ \e[0m ` (Magenta)        | ` INFO`               | Notas contextuais e recargas de estado            |
| **`_ui_banner`** | Régua de 64 `=` em Ciano               | Régua plana de 64 `=` | Abertura/fechamento de seções amplas de relatório |

- **Paridade Multi-Shell:** Fish (`target/common/fish/ui.fish`), PowerShell (`target/windows/powershell/profile.ps1`), NuShell (`target/windows/nushell/config.nu`) e CMD/Clink (`target/windows/cmd/profile.lua`) mantêm a mesma API `_ui_*`.
- Nunca prefixe o argumento de `_ui_sub` com ` ↳` manual para evitar seta dupla.

---

## 2. Portabilidade POSIX, Escapes ANSI & Emissão

1. **Política Canônica de Escapes ANSI:**
    - Padrão primário (`zsh`, `bash`, FreeBSD `sh`): `$'\e...'`.
    - Fallback POSIX portátil para OpenBSD `ksh` (`pdksh`) e `Makefile`: `_esc=$'\e'; [ "${#_esc}" -ne 1 ] && _esc="$(printf '\x1b')"`.
    - Banimento absoluto de notação octal (`\033`, `\001`) em escapes de controle; use `$'\e'` ou hexadecimal (`\x1b`, `\x01`). Octal é exclusivo de permissões (`chmod 0755`, `0644`, `0700`, `0600`).
2. **Taxonomia de Emissão:**
    - `echo`: linhas simples e escrita atômica (`echo "${val}" >| "${file}"`).
    - `echo -n $'\e...'`: sequências ANSI interativas condicionadas a `[ -t 1 ]` (use `printf '\x1b...'` em `ksh`/`Makefile`).
    - `printf`: colunas tabulares alinhadas (`benchmark.sh`) e escapes hex portáteis.
3. **Heredocs Indentados (`cat <<- 'EOF'`):** Use sempre `<<-` com TABs de indentação para preservar alinhamento visual sem vazar para a coluna zero.
4. **Delimitadores de Largura Zero em `PS1`:**
    - Bash / FreeBSD `sh`: `\[...\]`
    - Zsh: `%{...%}`
    - OpenBSD `ksh`: `\x01` (`printf '\x01'`)

---

## 3. Programação Defensiva & Guards

- **Zona A (Boot-Time):** Use `command -v` no topo apenas para exportar variáveis, aliases bidirecionais (`doas`/`sudo`, `paru`/`yay`) e cascatas (`eza > exa > ls`).
- **Zona B (Runtime — Lazy Evaluation):** Defina funções incondicionalmente e valide o binário (`_has_bin` quando wrapper homônimo, ou `command -v`) na invocação:

```sh
open-editor() {
	command -v editor > "/dev/null" 2>&1 || { _ui_err "editor not found."; return 127; }
	if [ "$#" -eq 0 ]; then
		command editor .
	else
		command editor "$@"
	fi
}
```

- **Proteção de Terminal (`[ -t 1 ]`) & Shift Seguro (`[ "$#" -ge N ] && shift N`):** Sequências de cursor e flags `shift` sob `set -e` exigem validação prévia.
- **Guarda Interativa (`INTERACTIVE GUARD`):** Todo RC inicia com `case "$-" in *i*) ;; *) return ;; esac`.
- **Invocação pelo Shell Ativo:** Dispare sub-scripts via `command -v "$(_detect_shell)" || command -v zsh || command -v bash || command -v sh`, nunca `sh` cego quando o script exigir `kebab-case`.
- **Auto-Correção de `$SHELL`:** Use casamento em memória (`case "${SHELL:-}" in *"/${_current_sh}") ;; *) ... esac`).

---

## 4. Procedimento para Novo Comando / Editor

1. Defina função canônica `open-<nome>()` delegando `.` quando `$# -eq 0` e alias curto `o<letra>`.
2. Se o utilitário alterar o cursor TUI, invoque `_restore_tty_cursor` após capturar `$?`:

```sh
<bin>() {
	_has_bin "<bin>" || { _ui_err "<bin> not found."; return 127; }
	command <bin> "$@"
	local _status=$?
	_restore_tty_cursor
	return ${_status}
}
```

3. Atualize `README.md` e `docs/ALIASES.md` (plus `library/README.md` se novo módulo) em sincronia e rode `make format && make ci`.
