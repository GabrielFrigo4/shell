# ----------------------------------------------------------------
# Library: Language & CLI Tool Updaters (Opportunistic)
# ----------------------------------------------------------------

### ================================
### INTERNAL HELPERS
### ================================
_ut_parse_mode() {
	_ut_mode="update"
	for _ut_arg in "$@"; do
		case "${_ut_arg}" in
			--help|-h)    _ut_mode="help"; return 0 ;;
			--status|-s)  _ut_mode="status" ;;
			--dry-run|-n) _ut_mode="dry-run" ;;
			--yes|-y)     ;;
		esac
	done
}

_ut_needs_root() {
	_ut_dir="${1:-}"
	_ut_os="${_DETECTED_OS:-$(_detect_os 2> "/dev/null" || uname -s 2> "/dev/null" | tr '[:upper:]' '[:lower:]')}"
	if [ "${_ut_os}" != "windows" ] && [ "${EUID:-$(id -u 2> "/dev/null" || echo 1000)}" -ne 0 ]; then
		if [ -n "${_ut_dir}" ] && [ ! -w "${_ut_dir}" ]; then
			unset _ut_dir _ut_os
			return 0
		fi
	fi
	unset _ut_dir _ut_os
	return 1
}

_ut_exec() {
	_ut_need_root="${1:-0}"
	[ "$#" -ge 1 ] && shift 1
	if [ "${_ut_need_root}" -eq 1 ]; then
		_as_root "$@"
	else
		command "$@"
	fi
	_ut_rc=$?
	unset _ut_need_root
	return "${_ut_rc}"
}

_ut_dry_run_msg() {
	_ut_need_root="${1:-0}"
	[ "$#" -ge 1 ] && shift 1
	if [ "${_ut_need_root}" -eq 1 ]; then
		_ut_esc="$(_detect_privilege_escalator 2> "/dev/null" || echo "doas/sudo")"
		_ui_sub "[DRY-RUN] ${_ut_esc} $*"
		unset _ut_esc
	else
		_ui_sub "[DRY-RUN] $*"
	fi
	unset _ut_need_root
}

### ================================
### NODE.JS & JAVASCRIPT TOOLS
### ================================
update-npm() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-npm [opções] (alias: upnpm)

		Atualiza pacotes globais do npm (npm update -g), elevando privilégios se necessário.

		Opções:
		  -s, --status    Exibe versão, prefixo global e pacotes desatualizados
		  -n, --dry-run   Simula a atualização sem modificar pacotes
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v npm > "/dev/null" 2>&1 || {
		_ui_err "npm não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	_ut_prefix="$(command npm prefix -g 2> "/dev/null" || true)"
	_ut_root=0
	_ut_needs_root "${_ut_prefix}" && _ut_root=1
	case "${_ut_mode}" in
		status)
			_ut_ver="$(command npm --version 2> "/dev/null" || echo "?")"
			_ui_ok "npm ${_ut_ver} (prefixo: ${_ut_prefix:-desconhecido})"
			command npm outdated -g 2> "/dev/null" || true
			unset _ut_mode _ut_arg _ut_prefix _ut_root _ut_ver
			return 0
			;;
		dry-run)
			_ut_dry_run_msg "${_ut_root}" npm update -g
			unset _ut_mode _ut_arg _ut_prefix _ut_root
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via npm (${_ut_prefix:-global})..."
	_ut_exec "${_ut_root}" npm update -g
	_ut_ret=$?
	unset _ut_mode _ut_arg _ut_prefix _ut_root
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Pacotes globais do npm atualizados!"
	return "${_ut_ret}"
}

_ut_is_real_pnpm() {
	_ut_pnpm_bin="$(command -v pnpm 2> "/dev/null" || true)"
	[ -n "${_ut_pnpm_bin}" ] || { unset _ut_pnpm_bin; return 1; }
	if [ -L "${_ut_pnpm_bin}" ]; then
		_ut_pnpm_lnk="$(command readlink "${_ut_pnpm_bin}" 2> "/dev/null" || true)"
		case "${_ut_pnpm_lnk}" in
			*corepack*) unset _ut_pnpm_bin _ut_pnpm_lnk; return 1 ;;
		esac
	fi
	if command -v realpath > "/dev/null" 2>&1; then
		_ut_pnpm_real="$(command realpath "${_ut_pnpm_bin}" 2> "/dev/null" || true)"
		case "${_ut_pnpm_real}" in
			*corepack*) unset _ut_pnpm_bin _ut_pnpm_lnk _ut_pnpm_real; return 1 ;;
		esac
	fi
	unset _ut_pnpm_bin _ut_pnpm_lnk _ut_pnpm_real
	return 0
}

update-pnpm() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-pnpm [opções] (alias: uppnpm)

		Atualiza pacotes globais via pnpm (pnpm update -g).

		Opções:
		  -s, --status    Exibe versão atual do pnpm
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v pnpm > "/dev/null" 2>&1 || {
		_ui_err "pnpm não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	if ! _ut_is_real_pnpm; then
		_ui_warn "pnpm é apenas um shim do Corepack (não instalado); pulando."
		unset _ut_mode _ut_arg
		return 0
	fi
	case "${_ut_mode}" in
		status)
			_ui_ok "pnpm $(COREPACK_ENABLE_DOWNLOAD_PROMPT=0 command pnpm --version 2> "/dev/null" || echo "?")"
			unset _ut_mode _ut_arg
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 pnpm update -g
			unset _ut_mode _ut_arg
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via pnpm..."
	COREPACK_ENABLE_DOWNLOAD_PROMPT=0 command pnpm update -g
	_ut_ret=$?
	unset _ut_mode _ut_arg
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Pacotes globais do pnpm atualizados!"
	return "${_ut_ret}"
}

update-bun() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-bun [opções] (alias: upbun)

		Atualiza pacotes globais via Bun (bun update -g).

		Opções:
		  -s, --status    Exibe versão atual do Bun
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v bun > "/dev/null" 2>&1 || {
		_ui_err "bun não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	case "${_ut_mode}" in
		status)
			_ui_ok "bun $(command bun --version 2> "/dev/null" || echo "?")"
			unset _ut_mode _ut_arg
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 bun update -g
			unset _ut_mode _ut_arg
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via Bun..."
	command bun update -g
	_ut_ret=$?
	unset _ut_mode _ut_arg
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Pacotes globais do Bun atualizados!"
	return "${_ut_ret}"
}

update-deno() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-deno [opções] (alias: updeno)

		Atualiza o runtime Deno (deno upgrade).

		Opções:
		  -s, --status    Exibe versão atual do Deno
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v deno > "/dev/null" 2>&1 || {
		_ui_err "deno não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	case "${_ut_mode}" in
		status)
			_ui_ok "$(command deno --version 2> "/dev/null" | head -n 1 || echo "deno")"
			unset _ut_mode _ut_arg
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 deno upgrade
			unset _ut_mode _ut_arg
			return 0
			;;
	esac
	_ui_step "Atualizando runtime Deno..."
	command deno upgrade
	_ut_ret=$?
	unset _ut_mode _ut_arg
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Deno atualizado!"
	return "${_ut_ret}"
}

### ================================
### PYTHON TOOLS
### ================================
update-uv() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-uv [opções] (alias: upuv)

		Atualiza ferramentas Python instaladas via uv (uv tool upgrade --all).

		Opções:
		  -s, --status    Exibe versão do uv e ferramentas instaladas
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v uv > "/dev/null" 2>&1 || {
		_ui_err "uv não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	case "${_ut_mode}" in
		status)
			_ui_ok "$(command uv --version 2> "/dev/null" || echo "uv")"
			command uv tool list 2> "/dev/null" || true
			unset _ut_mode _ut_arg
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 uv tool upgrade --all
			unset _ut_mode _ut_arg
			return 0
			;;
	esac
	_ui_step "Atualizando ferramentas Python via uv..."
	command uv tool upgrade --all
	_ut_ret=$?
	unset _ut_mode _ut_arg
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Ferramentas uv atualizadas!"
	return "${_ut_ret}"
}

update-pipx() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-pipx [opções] (alias: uppipx)

		Atualiza aplicativos Python instalados via pipx (pipx upgrade-all).

		Opções:
		  -s, --status    Exibe versão do pipx e lista de pacotes
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v pipx > "/dev/null" 2>&1 || {
		_ui_err "pipx não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	case "${_ut_mode}" in
		status)
			_ui_ok "pipx $(command pipx --version 2> "/dev/null" || echo "?")"
			command pipx list --short 2> "/dev/null" || true
			unset _ut_mode _ut_arg
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 pipx upgrade-all
			unset _ut_mode _ut_arg
			return 0
			;;
	esac
	_ui_step "Atualizando aplicativos via pipx..."
	command pipx upgrade-all
	_ut_ret=$?
	unset _ut_mode _ut_arg
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Aplicativos pipx atualizados!"
	return "${_ut_ret}"
}

### ================================
### SYSTEMS LANGUAGES
### ================================
update-rustup() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-rustup [opções] (aliases: uprust, uprustup)

		Atualiza toolchains Rust via rustup (rustup update).

		Opções:
		  -s, --status    Exibe versão e toolchains instalados
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v rustup > "/dev/null" 2>&1 || {
		_ui_err "rustup não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	case "${_ut_mode}" in
		status)
			_ui_ok "$(command rustup --version 2> "/dev/null" | head -n 1 || echo "rustup")"
			command rustup toolchain list 2> "/dev/null" || true
			unset _ut_mode _ut_arg
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 rustup update
			unset _ut_mode _ut_arg
			return 0
			;;
	esac
	_ui_step "Atualizando toolchains Rust via rustup..."
	command rustup update
	_ut_ret=$?
	unset _ut_mode _ut_arg
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Toolchains Rust atualizados!"
	return "${_ut_ret}"
}

update-cargo() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-cargo [opções] (alias: upcargo)

		Atualiza binários instalados via Cargo usando cargo-install-update.

		Opções:
		  -s, --status    Exibe versão do cargo e status do cargo-install-update
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v cargo > "/dev/null" 2>&1 || {
		_ui_err "cargo não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	if ! command -v cargo-install-update > "/dev/null" 2>&1; then
		_ui_warn "cargo-install-update (cargo-update) não instalado; pulando atualização de binários Cargo."
		unset _ut_mode _ut_arg
		return 0
	fi
	case "${_ut_mode}" in
		status)
			_ui_ok "$(command cargo --version 2> "/dev/null" || echo "cargo")"
			unset _ut_mode _ut_arg
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 cargo install-update -a
			unset _ut_mode _ut_arg
			return 0
			;;
	esac
	_ui_step "Atualizando binários Cargo via cargo-install-update..."
	command cargo install-update -a
	_ut_ret=$?
	unset _ut_mode _ut_arg
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Binários Cargo atualizados!"
	return "${_ut_ret}"
}

update-go() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-go [opções] (alias: upgo)

		Atualiza binários Go globais via gup (gup update).

		Opções:
		  -s, --status    Exibe versão do Go e disponibilidade do gup
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v go > "/dev/null" 2>&1 || {
		_ui_err "go não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	if ! command -v gup > "/dev/null" 2>&1; then
		_ui_warn "gup não instalado; pulando atualização de binários Go."
		unset _ut_mode _ut_arg
		return 0
	fi
	case "${_ut_mode}" in
		status)
			_ui_ok "$(command go version 2> "/dev/null" || echo "go")"
			command gup list 2> "/dev/null" || true
			unset _ut_mode _ut_arg
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 gup update
			unset _ut_mode _ut_arg
			return 0
			;;
	esac
	_ui_step "Atualizando binários Go via gup..."
	command gup update
	_ut_ret=$?
	unset _ut_mode _ut_arg
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Binários Go atualizados!"
	return "${_ut_ret}"
}

update-zig() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-zig [opções] (alias: upzig)

		Atualiza o toolchain Zig via zvm ou zigup.

		Opções:
		  -s, --status    Exibe versão atual do Zig e gerenciador detectado
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	_ut_zig_mgr=""
	if command -v zvm > "/dev/null" 2>&1; then
		_ut_zig_mgr="zvm"
	elif command -v zigup > "/dev/null" 2>&1; then
		_ut_zig_mgr="zigup"
	else
		_ui_err "Nenhum gerenciador Zig (zvm ou zigup) encontrado no sistema."
		unset _ut_mode _ut_arg _ut_zig_mgr
		return 127
	fi
	case "${_ut_mode}" in
		status)
			if command -v zig > "/dev/null" 2>&1; then
				_ui_ok "zig $(command zig version 2> "/dev/null" || echo "?") (via ${_ut_zig_mgr})"
			else
				_ui_ok "${_ut_zig_mgr} disponível"
			fi
			unset _ut_mode _ut_arg _ut_zig_mgr
			return 0
			;;
		dry-run)
			if [ "${_ut_zig_mgr}" = "zvm" ]; then
				_ut_dry_run_msg 0 zvm upgrade
			else
				_ut_dry_run_msg 0 zigup master
			fi
			unset _ut_mode _ut_arg _ut_zig_mgr
			return 0
			;;
	esac
	_ui_step "Atualizando Zig via ${_ut_zig_mgr}..."
	if [ "${_ut_zig_mgr}" = "zvm" ]; then
		command zvm upgrade
	else
		command zigup master
	fi
	_ut_ret=$?
	unset _ut_mode _ut_arg _ut_zig_mgr
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Zig atualizado!"
	return "${_ut_ret}"
}

### ================================
### RUBY, PHP & POLYGLOT MANAGERS
### ================================
update-gem() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-gem [opções] (alias: upgem)

		Atualiza gems Ruby instaladas (gem update), elevando privilégios se necessário.

		Opções:
		  -s, --status    Exibe versão do gem e gemdir
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v gem > "/dev/null" 2>&1 || {
		_ui_err "gem não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	_ut_gemdir="$(command gem env gemdir 2> "/dev/null" || true)"
	_ut_root=0
	_ut_needs_root "${_ut_gemdir}" && _ut_root=1
	case "${_ut_mode}" in
		status)
			_ui_ok "gem $(command gem --version 2> "/dev/null" || echo "?") (${_ut_gemdir:-desconhecido})"
			unset _ut_mode _ut_arg _ut_gemdir _ut_root
			return 0
			;;
		dry-run)
			_ut_dry_run_msg "${_ut_root}" gem update
			unset _ut_mode _ut_arg _ut_gemdir _ut_root
			return 0
			;;
	esac
	_ui_step "Atualizando Ruby gems..."
	_ut_exec "${_ut_root}" gem update
	_ut_ret=$?
	unset _ut_mode _ut_arg _ut_gemdir _ut_root
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Ruby gems atualizadas!"
	return "${_ut_ret}"
}

update-composer() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-composer [opções] (alias: upcomposer)

		Atualiza pacotes globais do PHP via Composer (composer global update).

		Opções:
		  -s, --status    Exibe versão do Composer
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v composer > "/dev/null" 2>&1 || {
		_ui_err "composer não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	case "${_ut_mode}" in
		status)
			_ui_ok "$(command composer --version 2> "/dev/null" | head -n 1 || echo "composer")"
			unset _ut_mode _ut_arg
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 composer global update
			unset _ut_mode _ut_arg
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via Composer..."
	command composer global update
	_ut_ret=$?
	unset _ut_mode _ut_arg
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Pacotes globais do Composer atualizados!"
	return "${_ut_ret}"
}

update-mise() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-mise [opções] (alias: upmise)

		Atualiza runtimes e ferramentas gerenciadas pelo mise (mise upgrade).

		Opções:
		  -s, --status    Exibe versão do mise e ferramentas configuradas
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	command -v mise > "/dev/null" 2>&1 || {
		_ui_err "mise não encontrado no sistema."
		unset _ut_mode _ut_arg
		return 127
	}
	case "${_ut_mode}" in
		status)
			_ui_ok "$(command mise --version 2> "/dev/null" || echo "mise")"
			unset _ut_mode _ut_arg
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 mise upgrade
			unset _ut_mode _ut_arg
			return 0
			;;
	esac
	_ui_step "Atualizando ferramentas via mise..."
	command mise upgrade
	_ut_ret=$?
	unset _ut_mode _ut_arg
	[ "${_ut_ret}" -eq 0 ] && _ui_ok "Ferramentas mise atualizadas!"
	return "${_ut_ret}"
}

### ================================
### OPPORTUNISTIC TOOL ORCHESTRATOR
### ================================
update-tools() {
	_ut_parse_mode "$@"
	if [ "${_ut_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-tools [opções] (alias: uptls)

		Orquestrador oportunista de ferramentas globais de linguagem e CLIs instalados.
		Executa apenas os gerenciadores presentes na máquina:
		  - Node/JS:  npm (upnpm), pnpm (uppnpm), bun (upbun), deno (updeno)
		  - Python:   uv (upuv), pipx (uppipx)
		  - Sistemas: rustup (uprust), cargo-install-update (upcargo), gup/go (upgo), zvm/zigup (upzig)
		  - Outros:   gem (upgem), composer (upcomposer), mise (upmise), agy (upagy), wsl (upwsl)

		Opções:
		  -s, --status    Audita ferramentas instaladas sem atualizar
		  -n, --dry-run   Simula as atualizações de todas as ferramentas detectadas
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		unset _ut_mode _ut_arg
		return 0
	fi
	unset _ut_mode _ut_arg

	_ui_step "Atualizando ferramentas globais de linguagem e CLIs..."
	_ut_count=0
	_ut_fails=0

	if command -v npm > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-npm "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if _ut_is_real_pnpm; then
		_ut_count=$((_ut_count + 1))
		update-pnpm "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v bun > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-bun "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v deno > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-deno "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v uv > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-uv "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v pipx > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-pipx "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v rustup > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-rustup "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v cargo > "/dev/null" 2>&1 && command -v cargo-install-update > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-cargo "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v go > "/dev/null" 2>&1 && command -v gup > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-go "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v zvm > "/dev/null" 2>&1 || command -v zigup > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-zig "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v gem > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-gem "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v composer > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-composer "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if command -v mise > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-mise "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if { command -v _agy_has_local_bin > "/dev/null" 2>&1 && _agy_has_local_bin; } || [ -x "/usr/local/bin/agy" ] || [ -x "${HOME}/.gemini/antigravity-cli/bin/agy" ] || [ -x "${HOME}/.local/bin/agy" ]; then
		_ut_count=$((_ut_count + 1))
		update-agy "$@" || _ut_fails=$((_ut_fails + 1))
	fi
	if [ "${_DETECTED_OS:-$(_detect_os 2> "/dev/null" || true)}" = "windows" ] && command -v update-wsl > "/dev/null" 2>&1 && command -v wsl.exe > "/dev/null" 2>&1; then
		_ut_count=$((_ut_count + 1))
		update-wsl "$@" || _ut_fails=$((_ut_fails + 1))
	fi

	if [ "${_ut_count}" -eq 0 ]; then
		_ui_info "Nenhuma ferramenta global de linguagem ou CLI elegível detectada."
	elif [ "${_ut_fails}" -gt 0 ]; then
		_ui_warn "update-tools concluído com ${_ut_fails} falha(s) em ${_ut_count} ferramenta(s)."
		unset _ut_count _ut_fails
		return 1
	else
		_ui_ok "Ferramentas globais (${_ut_count}) processadas com sucesso!"
	fi
	unset _ut_count _ut_fails
	return 0
}
