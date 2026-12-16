# UI Framework (`_ui_*`), Escapes ANSI e Templates

Guia de referência para emissão semântica de interface, escapes ANSI, guards defensivos e scaffolding de comandos no `Universal Shell`.

## 1. Framework Semântico (`_ui_*`)

Não use `echo` ad-hoc com emojis em orquestradores, instaladores ou bibliotecas. Utilize os helpers de `core/ui.sh` (com fallback plano fora de TTY ou em `TERM=dumb`):

| Função       | Prefixo TTY (ANSI)                     | Fallback Plano        | Propósito                            |
| :----------- | :------------------------------------- | :-------------------- | :----------------------------------- |
| `_ui_step`   | `\e[1;36m==>\e[0m ` (Ciano)            | `==> `                | Início de etapa principal            |
| `_ui_sub`    | `\e[1;34m  ↳\e[0m ` (Azul)             | ` ->`                 | Subtarefa ou item em processamento   |
| `_ui_ok`     | `\e[1;32m  ✅\e[0m ` (Verde)           | ` OK`                 | Operação concluída                   |
| `_ui_warn`   | `\e[1;33m  ⚠️ \e[0m ` (Amarelo)        | ` WARN`               | Alerta não bloqueante                |
| `_ui_err`    | `\e[1;31m  ❌\e[0m ` (Vermelho, `>&2`) | ` FAIL` (`>&2`)       | Erro fatal ou falha operacional      |
| `_ui_info`   | `\e[1;35m  ℹ️ \e[0m ` (Magenta)        | ` INFO`               | Notas contextuais e recargas         |
| `_ui_banner` | Régua de 64 `=` em Ciano               | Régua plana de 64 `=` | Abertura/fechamento de seções amplas |

- Fish (`target/common/fish/ui.fish`), PowerShell (`target/windows/powershell/profile.ps1`), NuShell (`target/common/nushell/config.nu`) e CMD/Clink (`target/windows/cmd/profile.lua`) mantêm a mesma API `_ui_*`.
- Não prefixe o argumento de `_ui_sub` com `↳` manual para evitar seta dupla.

## 2. Escapes ANSI e Taxonomia de Emissão

1. **Escapes ANSI:**
    - Padrão primário (`zsh`, `bash`, FreeBSD `sh`): `$'\e...'`.
    - Fallback para OpenBSD `ksh` (`pdksh`) e `Makefile`: `_esc=$'\e'; [ "${#_esc}" -ne 1 ] && _esc="$(printf '\x1b')"`.
    - Scripts `sh` universais (`dash`): `awk 'BEGIN { printf "%c", 27 }'`.
    - Não use notação octal (`\033`, `\001`) em escapes de controle; reserve octal para permissões (`chmod 0755`, `0644`, `0700`, `0600`).
2. **Emissão:**
    - `echo`: linhas simples e escrita atômica (`echo "${val}" >| "${file}"`).
    - `echo -n $'\e...'`: sequências ANSI interativas sob `[ -t 1 ]` (use `printf '\x1b...'` em `ksh`/`Makefile`).
    - `printf`: colunas tabulares alinhadas (`benchmark.sh`) e escapes hex portáteis.
3. **Delimitadores de largura zero em `PS1`:** Bash e FreeBSD `sh` usam `\[...\]`; Zsh usa `%{...%}`; OpenBSD `ksh` usa `\x01` (`\[...\]` via `dopprompt` / `printf '\x01'`).

## 3. Guards Defensivos (Zona A e Zona B)

- **Zona A (boot-time):** use `command -v` no topo apenas para exportar variáveis, aliases bidirecionais (`doas`/`sudo`, `paru`/`yay`) e cascatas (`eza > exa > ls`).
- **Zona B (runtime, lazy evaluation):** defina funções incondicionalmente e valide o binário (`_has_bin` em wrappers homônimos ou `command -v`) na invocação:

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

- Proteja sequências de cursor com `[ -t 1 ]` e `shift N` sob `set -e` com `[ "$#" -ge N ] && shift N`.

## 4. Scaffolding de Novo Comando / Editor

1. Defina `open-<nome>()` delegando `.` quando `$# -eq 0` e alias curto `o<letra>`.
2. Se o utilitário alterar o cursor TUI, chame `_restore_tty_cursor` após capturar `$?`:

```sh
<bin>() {
	_has_bin "<bin>" || { _ui_err "<bin> not found."; return 127; }
	command <bin> "$@"
	local _status=$?
	_restore_tty_cursor
	return ${_status}
}
```

3. Atualize `README.md` e `docs/ALIASES.md` (e `library/README.md` se novo módulo) e execute `make format && make ci`.
