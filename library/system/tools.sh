# ----------------------------------------------------------------
# Library: Language & CLI Tool Updaters (Opportunistic)
# ----------------------------------------------------------------

### ================================
### INTERNAL HELPERS
### ================================
_ut_detect_mode() {
	local _arg="" _mode="update"
	for _arg in "$@"; do
		case "${_arg}" in
			--help|-h)    printf 'help\n'; return 0 ;;
			--info|-i)    printf 'info\n'; return 0 ;;
			--status|-s)  _mode="status" ;;
			--dry-run|-n) _mode="dry-run" ;;
			--yes|-y)     ;;
		esac
	done
	printf '%s\n' "${_mode}"
}

_ut_needs_root() {
	local _dir="${1:-}"
	local _os="${_DETECTED_OS:-$(_detect_os 2> "/dev/null" || uname -s 2> "/dev/null" | tr '[:upper:]' '[:lower:]')}"
	if [ "${_os}" != "windows" ] && [ "${EUID:-$(id -u 2> "/dev/null" || echo 1000)}" -ne 0 ]; then
		if [ -n "${_dir}" ] && [ ! -w "${_dir}" ]; then
			return 0
		fi
	fi
	return 1
}

_ut_exec() {
	local _need_root="${1:-0}"
	[ "$#" -ge 1 ] && shift 1
	if [ "${_need_root}" -eq 1 ]; then
		_as_root "$@"
	else
		command "$@"
	fi
}

_ut_dry_run_msg() {
	local _need_root="${1:-0}" _esc=""
	[ "$#" -ge 1 ] && shift 1
	if [ "${_need_root}" -eq 1 ]; then
		_esc="$(_detect_privilege_escalator 2> "/dev/null" || echo "doas/sudo")"
		_ui_sub "[DRY-RUN] ${_esc} $*"
	else
		_ui_sub "[DRY-RUN] $*"
	fi
}

_ut_is_real_pnpm() {
	local _bin="" _lnk="" _real=""
	_bin="$(command -v pnpm 2> "/dev/null" || true)"
	[ -n "${_bin}" ] || return 1
	if [ -L "${_bin}" ]; then
		_lnk="$(command readlink "${_bin}" 2> "/dev/null" || true)"
		case "${_lnk}" in
			*corepack*) return 1 ;;
		esac
	fi
	if command -v realpath > "/dev/null" 2>&1; then
		_real="$(command realpath "${_bin}" 2> "/dev/null" || true)"
		case "${_real}" in
			*corepack*) return 1 ;;
		esac
	fi
	return 0
}

### ================================
### NODE.JS & JAVASCRIPT TOOLS
### ================================
update-npm() {
	local _mode="" _prefix="" _root=0 _ver="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-npm [opções] (alias: upnpm)

		Atualiza pacotes globais do npm (npm update -g), elevando privilégios se necessário.

		Opções:
		  -s, --status    Exibe versão, prefixo global e pacotes desatualizados
		  -n, --dry-run   Simula a atualização sem modificar pacotes
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v npm > "/dev/null" 2>&1 || { _ui_err "npm não encontrado no sistema."; return 127; }
	_prefix="$(command npm prefix -g 2> "/dev/null" || true)"
	_ut_needs_root "${_prefix}" && _root=1
	case "${_mode}" in
		status)
			_ver="$(command npm --version 2> "/dev/null" || echo "?")"
			_ui_ok "npm ${_ver} (prefixo: ${_prefix:-desconhecido})"
			command npm outdated -g 2> "/dev/null" || true
			return 0
			;;
		dry-run)
			_ut_dry_run_msg "${_root}" npm update -g --ignore-scripts
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via npm (${_prefix:-global})..."
	_ut_exec "${_root}" npm update -g --ignore-scripts || _ret=$?
	if [ "${_ret}" -eq 0 ]; then
		_ut_exec "${_root}" npm cache verify > "/dev/null" 2>&1 || true
		_ui_ok "Pacotes globais do npm atualizados!"
	fi
	return "${_ret}"
}

update-pnpm() {
	local _mode="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-pnpm [opções] (alias: uppnpm)

		Atualiza pacotes globais via pnpm (pnpm update -g).

		Opções:
		  -s, --status    Exibe versão atual do pnpm
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v pnpm > "/dev/null" 2>&1 || { _ui_err "pnpm não encontrado no sistema."; return 127; }
	if ! _ut_is_real_pnpm; then
		_ui_warn "pnpm é apenas um shim do Corepack (não instalado); pulando."
		return 0
	fi
	case "${_mode}" in
		status)
			_ui_ok "pnpm $(COREPACK_ENABLE_DOWNLOAD_PROMPT=0 command pnpm --version 2> "/dev/null" || echo "?")"
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 pnpm update -g
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via pnpm..."
	COREPACK_ENABLE_DOWNLOAD_PROMPT=0 command pnpm update -g || _ret=$?
	if [ "${_ret}" -eq 0 ]; then
		COREPACK_ENABLE_DOWNLOAD_PROMPT=0 command pnpm store prune > "/dev/null" 2>&1 || true
		_ui_ok "Pacotes globais do pnpm atualizados!"
	fi
	return "${_ret}"
}

update-bun() {
	local _mode="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-bun [opções] (alias: upbun)

		Atualiza pacotes globais via Bun (bun update -g).

		Opções:
		  -s, --status    Exibe versão atual do Bun
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v bun > "/dev/null" 2>&1 || { _ui_err "bun não encontrado no sistema."; return 127; }
	case "${_mode}" in
		status)
			_ui_ok "bun $(command bun --version 2> "/dev/null" || echo "?")"
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 bun update -g
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via Bun..."
	command bun update -g || _ret=$?
	[ "${_ret}" -eq 0 ] && _ui_ok "Pacotes globais do Bun atualizados!"
	return "${_ret}"
}

update-deno() {
	local _mode="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-deno [opções] (alias: updeno)

		Atualiza o runtime Deno (deno upgrade).

		Opções:
		  -s, --status    Exibe versão atual do Deno
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v deno > "/dev/null" 2>&1 || { _ui_err "deno não encontrado no sistema."; return 127; }
	case "${_mode}" in
		status)
			_ui_ok "$(command deno --version 2> "/dev/null" | head -n 1 || echo "deno")"
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 deno upgrade
			return 0
			;;
	esac
	_ui_step "Atualizando runtime Deno..."
	command deno upgrade || _ret=$?
	[ "${_ret}" -eq 0 ] && _ui_ok "Deno atualizado!"
	return "${_ret}"
}

### ================================
### PYTHON TOOLS
### ================================
update-uv() {
	local _mode="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-uv [opções] (alias: upuv)

		Atualiza ferramentas Python instaladas via uv (uv tool upgrade --all).

		Opções:
		  -s, --status    Exibe versão do uv e ferramentas instaladas
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v uv > "/dev/null" 2>&1 || { _ui_err "uv não encontrado no sistema."; return 127; }
	case "${_mode}" in
		status)
			_ui_ok "$(command uv --version 2> "/dev/null" || echo "uv")"
			command uv tool list 2> "/dev/null" || true
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 uv tool upgrade --all
			return 0
			;;
	esac
	_ui_step "Atualizando ferramentas Python via uv..."
	command uv tool upgrade --all || _ret=$?
	if [ "${_ret}" -eq 0 ]; then
		command uv cache prune > "/dev/null" 2>&1 || true
		_ui_ok "Ferramentas uv atualizadas!"
	fi
	return "${_ret}"
}

update-pipx() {
	local _mode="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-pipx [opções] (alias: uppipx)

		Atualiza aplicativos Python instalados via pipx (pipx upgrade-all).

		Opções:
		  -s, --status    Exibe versão do pipx e lista de pacotes
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v pipx > "/dev/null" 2>&1 || { _ui_err "pipx não encontrado no sistema."; return 127; }
	case "${_mode}" in
		status)
			_ui_ok "pipx $(command pipx --version 2> "/dev/null" || echo "?")"
			command pipx list --short 2> "/dev/null" || true
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 pipx upgrade-all
			return 0
			;;
	esac
	_ui_step "Atualizando aplicativos via pipx..."
	command pipx upgrade-all || _ret=$?
	[ "${_ret}" -eq 0 ] && _ui_ok "Aplicativos pipx atualizados!"
	return "${_ret}"
}

### ================================
### SYSTEMS LANGUAGES
### ================================
update-rustup() {
	local _mode="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-rustup [opções] (aliases: uprust, uprustup)

		Atualiza toolchains Rust via rustup (rustup update).

		Opções:
		  -s, --status    Exibe versão e toolchains instalados
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v rustup > "/dev/null" 2>&1 || { _ui_err "rustup não encontrado no sistema."; return 127; }
	case "${_mode}" in
		status)
			_ui_ok "$(command rustup --version 2> "/dev/null" | head -n 1 || echo "rustup")"
			command rustup toolchain list 2> "/dev/null" || true
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 rustup update
			return 0
			;;
	esac
	_ui_step "Atualizando toolchains Rust via rustup..."
	command rustup update || _ret=$?
	[ "${_ret}" -eq 0 ] && _ui_ok "Toolchains Rust atualizados!"
	return "${_ret}"
}

update-cargo() {
	local _mode="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-cargo [opções] (alias: upcargo)

		Atualiza binários instalados via Cargo usando cargo-install-update.

		Opções:
		  -s, --status    Exibe versão do cargo e status do cargo-install-update
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v cargo > "/dev/null" 2>&1 || { _ui_err "cargo não encontrado no sistema."; return 127; }
	if ! command -v cargo-install-update > "/dev/null" 2>&1; then
		_ui_warn "cargo-install-update (cargo-update) não instalado; pulando atualização de binários Cargo."
		return 0
	fi
	case "${_mode}" in
		status)
			_ui_ok "$(command cargo --version 2> "/dev/null" || echo "cargo")"
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 cargo install-update -a
			return 0
			;;
	esac
	_ui_step "Atualizando binários Cargo via cargo-install-update..."
	command cargo install-update -a || _ret=$?
	[ "${_ret}" -eq 0 ] && _ui_ok "Binários Cargo atualizados!"
	return "${_ret}"
}

update-go() {
	local _mode="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-go [opções] (alias: upgo)

		Atualiza binários Go globais via gup (gup update).

		Opções:
		  -s, --status    Exibe versão do Go e disponibilidade do gup
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v go > "/dev/null" 2>&1 || { _ui_err "go não encontrado no sistema."; return 127; }
	if ! command -v gup > "/dev/null" 2>&1; then
		_ui_warn "gup não instalado; pulando atualização de binários Go."
		return 0
	fi
	case "${_mode}" in
		status)
			_ui_ok "$(command go version 2> "/dev/null" || echo "go")"
			command gup list 2> "/dev/null" || true
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 gup update
			return 0
			;;
	esac
	_ui_step "Atualizando binários Go via gup..."
	command gup update || _ret=$?
	[ "${_ret}" -eq 0 ] && _ui_ok "Binários Go atualizados!"
	return "${_ret}"
}

update-zig() {
	local _mode="" _zig_mgr="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-zig [opções] (alias: upzig)

		Atualiza o toolchain Zig via zvm ou zigup.

		Opções:
		  -s, --status    Exibe versão atual do Zig e gerenciador detectado
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	if command -v zvm > "/dev/null" 2>&1; then
		_zig_mgr="zvm"
	elif command -v zigup > "/dev/null" 2>&1; then
		_zig_mgr="zigup"
	else
		_ui_err "Nenhum gerenciador Zig (zvm ou zigup) encontrado no sistema."
		return 127
	fi
	case "${_mode}" in
		status)
			if command -v zig > "/dev/null" 2>&1; then
				_ui_ok "zig $(command zig version 2> "/dev/null" || echo "?") (via ${_zig_mgr})"
			else
				_ui_ok "${_zig_mgr} disponível"
			fi
			return 0
			;;
		dry-run)
			if [ "${_zig_mgr}" = "zvm" ]; then
				_ut_dry_run_msg 0 zvm upgrade
			else
				_ut_dry_run_msg 0 zigup master
			fi
			return 0
			;;
	esac
	_ui_step "Atualizando Zig via ${_zig_mgr}..."
	if [ "${_zig_mgr}" = "zvm" ]; then
		command zvm upgrade || _ret=$?
	else
		command zigup master || _ret=$?
	fi
	[ "${_ret}" -eq 0 ] && _ui_ok "Zig atualizado!"
	return "${_ret}"
}

### ================================
### RUBY, PHP & POLYGLOT MANAGERS
### ================================
update-gem() {
	local _mode="" _gemdir="" _root=0 _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-gem [opções] (alias: upgem)

		Atualiza gems Ruby instaladas (gem update), elevando privilégios se necessário.

		Opções:
		  -s, --status    Exibe versão do gem e gemdir
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v gem > "/dev/null" 2>&1 || { _ui_err "gem não encontrado no sistema."; return 127; }
	_gemdir="$(command gem env gemdir 2> "/dev/null" || true)"
	_ut_needs_root "${_gemdir}" && _root=1
	case "${_mode}" in
		status)
			_ui_ok "gem $(command gem --version 2> "/dev/null" || echo "?") (${_gemdir:-desconhecido})"
			return 0
			;;
		dry-run)
			_ut_dry_run_msg "${_root}" gem update
			return 0
			;;
	esac
	local _hdrdir=""
	_hdrdir="$(command ruby -rrbconfig -e 'print RbConfig::CONFIG["rubyhdrdir"]' 2> "/dev/null" || true)"
	if [ -n "${_hdrdir}" ] && [ ! -f "${_hdrdir}/ruby.h" ]; then
		_ui_info "Ruby gems ignoradas: headers ausentes (instale ruby-devel/ruby-dev para compilar extensões nativas)."
		return 0
	fi
	_ui_step "Atualizando Ruby gems..."
	_ut_exec "${_root}" gem update || _ret=$?
	if [ "${_ret}" -eq 0 ]; then
		_ut_exec "${_root}" gem cleanup > "/dev/null" 2>&1 || true
		_ui_ok "Ruby gems atualizadas!"
	fi
	return "${_ret}"
}

update-composer() {
	local _mode="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-composer [opções] (alias: upcomposer)

		Atualiza pacotes globais do PHP via Composer (composer global update).

		Opções:
		  -s, --status    Exibe versão do Composer
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v composer > "/dev/null" 2>&1 || { _ui_err "composer não encontrado no sistema."; return 127; }
	case "${_mode}" in
		status)
			_ui_ok "$(command composer --version 2> "/dev/null" | head -n 1 || echo "composer")"
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 composer global update
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via Composer..."
	command composer global update || _ret=$?
	if [ "${_ret}" -eq 0 ]; then
		command composer clear-cache > "/dev/null" 2>&1 || true
		_ui_ok "Pacotes globais do Composer atualizados!"
	fi
	return "${_ret}"
}

update-mise() {
	local _mode="" _ret=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
		cat <<- 'EOF'
		Uso: update-mise [opções] (alias: upmise)

		Atualiza runtimes e ferramentas gerenciadas pelo mise (mise upgrade).

		Opções:
		  -s, --status    Exibe versão do mise e ferramentas configuradas
		  -n, --dry-run   Simula a atualização sem executar
		  -y, --yes       Confirma automaticamente
		  -h, --help      Exibe esta ajuda
		EOF
		return 0
	fi
	command -v mise > "/dev/null" 2>&1 || { _ui_err "mise não encontrado no sistema."; return 127; }
	case "${_mode}" in
		status)
			_ui_ok "$(command mise --version 2> "/dev/null" || echo "mise")"
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 mise upgrade
			return 0
			;;
	esac
	_ui_step "Atualizando ferramentas via mise..."
	command mise upgrade || _ret=$?
	if [ "${_ret}" -eq 0 ]; then
		command mise prune --yes > "/dev/null" 2>&1 || true
		_ui_ok "Ferramentas mise atualizadas!"
	fi
	return "${_ret}"
}

### ================================
### OPPORTUNISTIC TOOL ORCHESTRATOR
### ================================
update-tools() {
	local _mode="" _count=0 _fails=0
	_mode="$(_ut_detect_mode "$@")"
	[ "${_mode}" = "info" ] && { _shell_cmd_info "uptls"; return 0; }
	if [ "${_mode}" = "help" ]; then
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
		return 0
	fi

	_ui_step "Atualizando ferramentas globais de linguagem e CLIs..."

	if command -v npm > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-npm "$@" || _fails=$((_fails + 1))
	fi
	if _ut_is_real_pnpm; then
		_count=$((_count + 1))
		update-pnpm "$@" || _fails=$((_fails + 1))
	fi
	if command -v bun > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-bun "$@" || _fails=$((_fails + 1))
	fi
	if command -v deno > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-deno "$@" || _fails=$((_fails + 1))
	fi
	if command -v uv > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-uv "$@" || _fails=$((_fails + 1))
	fi
	if command -v pipx > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-pipx "$@" || _fails=$((_fails + 1))
	fi
	if command -v rustup > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-rustup "$@" || _fails=$((_fails + 1))
	fi
	if command -v cargo > "/dev/null" 2>&1 && command -v cargo-install-update > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-cargo "$@" || _fails=$((_fails + 1))
	fi
	if command -v go > "/dev/null" 2>&1 && command -v gup > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-go "$@" || _fails=$((_fails + 1))
	fi
	if command -v zvm > "/dev/null" 2>&1 || command -v zigup > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-zig "$@" || _fails=$((_fails + 1))
	fi
	if command -v gem > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-gem "$@" || _fails=$((_fails + 1))
	fi
	if command -v composer > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-composer "$@" || _fails=$((_fails + 1))
	fi
	if command -v mise > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-mise "$@" || _fails=$((_fails + 1))
	fi
	if { command -v _agy_has_local_bin > "/dev/null" 2>&1 && _agy_has_local_bin; } || [ -x "/usr/local/bin/agy" ] || [ -x "${HOME}/.gemini/antigravity-cli/bin/agy" ] || [ -x "${HOME}/.local/bin/agy" ]; then
		_count=$((_count + 1))
		update-agy "$@" || _fails=$((_fails + 1))
	fi
	if [ "${_DETECTED_OS:-$(_detect_os 2> "/dev/null" || true)}" = "windows" ] && command -v update-wsl > "/dev/null" 2>&1 && command -v wsl.exe > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		update-wsl "$@" || _fails=$((_fails + 1))
	fi

	if [ "${_count}" -eq 0 ]; then
		_ui_info "Nenhuma ferramenta global de linguagem ou CLI elegível detectada."
	elif [ "${_fails}" -gt 0 ]; then
		_ui_warn "update-tools concluído com ${_fails} falha(s) em ${_count} ferramenta(s)."
		return 1
	else
		_ui_ok "Ferramentas globais (${_count}) processadas com sucesso!"
	fi
	return 0
}
