# ----------------------------------------------------------------
# Library: Language & CLI Tool Updaters (Opportunistic)
# ----------------------------------------------------------------

### --------------------------------
### SYSTEM BRIDGE GUARD
### --------------------------------
if ! command -v _sys_py > "/dev/null" 2>&1; then
	for _sys_common_cand in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/system/common.sh}" \
		"${_repo:+${_repo}/library/system/common.sh}" \
		"/usr/local/share/shell/library/system/common.sh" \
		"${HOME:+${HOME}/.local/share/shell/library/system/common.sh}" \
		"${HOME:+${HOME}/.config/shell/library/system/common.sh}" \
		"${HOME:+${HOME}/.shell/library/system/common.sh}" \
		"./library/system/common.sh"; do
		if [ -n "${_sys_common_cand}" ] && [ -f "${_sys_common_cand}" ]; then
			_SYS_DIR="$(cd "${_sys_common_cand%/common.sh}" 2> "/dev/null" && pwd || printf '%s' "${_sys_common_cand%/common.sh}")"
			. "${_sys_common_cand}"
			break
		fi
	done
	unset _sys_common_cand
fi

### ================================
### INTERNAL HELPERS
### ================================
_ut_detect_mode() {
	_sys_parse_mode "$@"
}

_ut_needs_root() {
	_sys_needs_root "${1:-}"
}

_ut_exec() {
	_uth_need_root="${1:-0}"
	if [ "$#" -ge 1 ]; then
		shift 1
	fi
	_uth_rc=0
	if [ "${_uth_need_root}" -eq 1 ]; then
		_as_root "$@" || _uth_rc=$?
	else
		command "$@" || _uth_rc=$?
	fi
	unset _uth_need_root
	return "${_uth_rc}"
}

_ut_dry_run_msg() {
	_uth_dr_root="${1:-0}"
	if [ "$#" -ge 1 ]; then
		shift 1
	fi
	_uth_dr_esc=""
	if [ "${_uth_dr_root}" -eq 1 ]; then
		_uth_dr_esc="$(_sys_get_escalator)"
	fi
	_uth_dr_line="$(_sys_py tools dry-run -- "${_uth_dr_root}" "${_uth_dr_esc}" "$@")" || {
		unset _uth_dr_root _uth_dr_esc _uth_dr_line
		return 1
	}
	_ui_sub "${_uth_dr_line}"
	unset _uth_dr_root _uth_dr_esc _uth_dr_line
}

_ut_is_real_pnpm() {
	_uth_pnpm_bin="$(command -v pnpm 2> "/dev/null" || true)"
	if [ -z "${_uth_pnpm_bin}" ]; then
		unset _uth_pnpm_bin
		return 1
	fi
	if _sys_py tools is-real-pnpm -- "${_uth_pnpm_bin}"; then
		unset _uth_pnpm_bin
		return 0
	fi
	unset _uth_pnpm_bin
	return 1
}

_ut_handle_meta() {
	case "${2:-}" in
		info)
			_shell_cmd_info "uptls"
			return 0
			;;
		help)
			_sys_py tools help -- "$1"
			return 0
			;;
	esac
	return 1
}

### ================================
### NODE.JS & JAVASCRIPT TOOLS
### ================================
update-npm() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "npm" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v npm > "/dev/null" 2>&1; then
		_ui_err "npm não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	_utd_prefix="$(command npm prefix -g 2> "/dev/null" || true)"
	_utd_root=0
	if _ut_needs_root "${_utd_prefix}"; then
		_utd_root=1
	fi
	case "${_utd_mode}" in
		status)
			_utd_ver="$(command npm --version 2> "/dev/null" || printf '?')"
			_ui_ok "npm ${_utd_ver} (prefixo: ${_utd_prefix:-desconhecido})"
			command npm outdated -g 2> "/dev/null" || true
			unset _utd_mode _utd_prefix _utd_root _utd_ver
			return 0
			;;
		dry-run)
			_ut_dry_run_msg "${_utd_root}" npm update -g --ignore-scripts --loglevel=error --no-audit --no-fund
			unset _utd_mode _utd_prefix _utd_root
			return 0
			;;
	esac
	_utd_out_rc=0
	_utd_out="$(command npm outdated -g --parseable --loglevel=error 2> "/dev/null")" || _utd_out_rc=$?
	if [ "${_utd_out_rc}" -eq 0 ] && [ -z "${_utd_out}" ]; then
		_ui_ok "Pacotes globais do npm já estão atualizados!"
		unset _utd_mode _utd_prefix _utd_root _utd_out_rc _utd_out
		return 0
	fi
	unset _utd_out_rc _utd_out
	_ui_step "Atualizando pacotes globais via npm (${_utd_prefix:-global})..."
	_utd_rc=0
	_ut_exec "${_utd_root}" npm update -g --ignore-scripts --loglevel=error --no-audit --no-fund || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		_ut_exec "${_utd_root}" npm cache verify > "/dev/null" 2>&1 || true
		_ui_ok "Pacotes globais do npm atualizados!"
	else
		_ui_err "Falha ao atualizar pacotes globais do npm (código ${_utd_rc})."
	fi
	unset _utd_mode _utd_prefix _utd_root
	return "${_utd_rc}"
}

update-pnpm() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "pnpm" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v pnpm > "/dev/null" 2>&1; then
		_ui_err "pnpm não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	if ! _ut_is_real_pnpm; then
		_ui_warn "pnpm é apenas um shim do Corepack (não instalado); pulando."
		unset _utd_mode
		return 0
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "pnpm $(env COREPACK_ENABLE_DOWNLOAD_PROMPT=0 pnpm --version 2> "/dev/null" || printf '?')"
			unset _utd_mode
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 pnpm update -g
			unset _utd_mode
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via pnpm..."
	_utd_rc=0
	env COREPACK_ENABLE_DOWNLOAD_PROMPT=0 pnpm update -g || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		env COREPACK_ENABLE_DOWNLOAD_PROMPT=0 pnpm store prune > "/dev/null" 2>&1 || true
		_ui_ok "Pacotes globais do pnpm atualizados!"
	else
		_ui_err "Falha ao atualizar pacotes globais do pnpm (código ${_utd_rc})."
	fi
	unset _utd_mode
	return "${_utd_rc}"
}

update-bun() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "bun" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v bun > "/dev/null" 2>&1; then
		_ui_err "bun não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "bun $(command bun --version 2> "/dev/null" || printf '?')"
			unset _utd_mode
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 bun update -g
			unset _utd_mode
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via Bun..."
	_utd_rc=0
	command bun update -g || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		_ui_ok "Pacotes globais do Bun atualizados!"
	else
		_ui_err "Falha ao atualizar pacotes globais do Bun (código ${_utd_rc})."
	fi
	unset _utd_mode
	return "${_utd_rc}"
}

update-deno() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "deno" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v deno > "/dev/null" 2>&1; then
		_ui_err "deno não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "$(command deno --version 2> "/dev/null" | head -n 1 || printf 'deno')"
			unset _utd_mode
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 deno upgrade
			unset _utd_mode
			return 0
			;;
	esac
	_ui_step "Atualizando runtime Deno..."
	_utd_rc=0
	command deno upgrade || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		_ui_ok "Deno atualizado!"
	else
		_ui_err "Falha ao atualizar Deno (código ${_utd_rc})."
	fi
	unset _utd_mode
	return "${_utd_rc}"
}

### ================================
### PYTHON TOOLS
### ================================
update-uv() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "uv" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v uv > "/dev/null" 2>&1; then
		_ui_err "uv não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "$(command uv --version 2> "/dev/null" || printf 'uv')"
			command uv tool list 2> "/dev/null" || true
			unset _utd_mode
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 uv tool upgrade --all
			unset _utd_mode
			return 0
			;;
	esac
	_ui_step "Atualizando ferramentas Python via uv..."
	_utd_rc=0
	command uv tool upgrade --all || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		command uv cache prune > "/dev/null" 2>&1 || true
		_ui_ok "Ferramentas uv atualizadas!"
	else
		_ui_err "Falha ao atualizar ferramentas uv (código ${_utd_rc})."
	fi
	unset _utd_mode
	return "${_utd_rc}"
}

update-pipx() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "pipx" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v pipx > "/dev/null" 2>&1; then
		_ui_err "pipx não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "pipx $(command pipx --version 2> "/dev/null" || printf '?')"
			command pipx list --short 2> "/dev/null" || true
			unset _utd_mode
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 pipx upgrade-all
			unset _utd_mode
			return 0
			;;
	esac
	_ui_step "Atualizando aplicativos via pipx..."
	_utd_rc=0
	command pipx upgrade-all || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		_ui_ok "Aplicativos pipx atualizados!"
	else
		_ui_err "Falha ao atualizar aplicativos pipx (código ${_utd_rc})."
	fi
	unset _utd_mode
	return "${_utd_rc}"
}

### ================================
### SYSTEMS LANGUAGES
### ================================
update-rustup() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "rustup" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v rustup > "/dev/null" 2>&1; then
		_ui_err "rustup não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "$(command rustup --version 2> "/dev/null" | head -n 1 || printf 'rustup')"
			command rustup toolchain list 2> "/dev/null" || true
			unset _utd_mode
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 rustup update
			unset _utd_mode
			return 0
			;;
	esac
	_ui_step "Atualizando toolchains Rust via rustup..."
	_utd_rc=0
	command rustup update || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		_ui_ok "Toolchains Rust atualizados!"
	else
		_ui_err "Falha ao atualizar toolchains Rust (código ${_utd_rc})."
	fi
	unset _utd_mode
	return "${_utd_rc}"
}

update-cargo() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "cargo" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v cargo > "/dev/null" 2>&1; then
		_ui_err "cargo não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	if ! command -v cargo-install-update > "/dev/null" 2>&1; then
		_ui_warn "cargo-install-update (cargo-update) não instalado; pulando atualização de binários Cargo."
		unset _utd_mode
		return 0
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "$(command cargo --version 2> "/dev/null" || printf 'cargo')"
			unset _utd_mode
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 cargo install-update -a
			unset _utd_mode
			return 0
			;;
	esac
	_ui_step "Atualizando binários Cargo via cargo-install-update..."
	_utd_rc=0
	command cargo install-update -a || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		_ui_ok "Binários Cargo atualizados!"
	else
		_ui_err "Falha ao atualizar binários Cargo (código ${_utd_rc})."
	fi
	unset _utd_mode
	return "${_utd_rc}"
}

update-go() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "go" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v go > "/dev/null" 2>&1; then
		_ui_err "go não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	if ! command -v gup > "/dev/null" 2>&1; then
		_ui_warn "gup não instalado; pulando atualização de binários Go."
		unset _utd_mode
		return 0
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "$(command go version 2> "/dev/null" || printf 'go')"
			command gup list 2> "/dev/null" || true
			unset _utd_mode
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 gup update
			unset _utd_mode
			return 0
			;;
	esac
	_ui_step "Atualizando binários Go via gup..."
	_utd_rc=0
	command gup update || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		_ui_ok "Binários Go atualizados!"
	else
		_ui_err "Falha ao atualizar binários Go (código ${_utd_rc})."
	fi
	unset _utd_mode
	return "${_utd_rc}"
}

update-zig() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "zig" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	_utd_has_zvm=0
	_utd_has_zigup=0
	if command -v zvm > "/dev/null" 2>&1; then
		_utd_has_zvm=1
	fi
	if command -v zigup > "/dev/null" 2>&1; then
		_utd_has_zigup=1
	fi
	if [ "${_utd_has_zvm}" -eq 0 ] && [ "${_utd_has_zigup}" -eq 0 ]; then
		_ui_err "Nenhum gerenciador Zig (zvm ou zigup) encontrado no sistema."
		unset _utd_mode _utd_has_zvm _utd_has_zigup
		return 127
	fi
	_utd_zig_mgr="$(_sys_py tools select-zig -- "${_utd_has_zvm}" "${_utd_has_zigup}")" || {
		unset _utd_mode _utd_has_zvm _utd_has_zigup _utd_zig_mgr
		return 127
	}
	unset _utd_has_zvm _utd_has_zigup
	case "${_utd_mode}" in
		status)
			if command -v zig > "/dev/null" 2>&1; then
				_ui_ok "zig $(command zig version 2> "/dev/null" || printf '?') (via ${_utd_zig_mgr})"
			else
				_ui_ok "${_utd_zig_mgr} disponível"
			fi
			unset _utd_mode _utd_zig_mgr
			return 0
			;;
		dry-run)
			if [ "${_utd_zig_mgr}" = "zvm" ]; then
				_ut_dry_run_msg 0 zvm upgrade
			else
				_ut_dry_run_msg 0 zigup master
			fi
			unset _utd_mode _utd_zig_mgr
			return 0
			;;
	esac
	_ui_step "Atualizando Zig via ${_utd_zig_mgr}..."
	_utd_rc=0
	if [ "${_utd_zig_mgr}" = "zvm" ]; then
		command zvm upgrade || _utd_rc=$?
	else
		command zigup master || _utd_rc=$?
	fi
	if [ "${_utd_rc}" -eq 0 ]; then
		_ui_ok "Zig atualizado!"
	else
		_ui_err "Falha ao atualizar Zig (código ${_utd_rc})."
	fi
	unset _utd_mode _utd_zig_mgr
	return "${_utd_rc}"
}

### ================================
### RUBY / PHP & POLYGLOT MANAGERS
### ================================
update-gem() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "gem" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v gem > "/dev/null" 2>&1; then
		_ui_err "gem não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	_utd_gemdir="$(command gem env gemdir 2> "/dev/null" || true)"
	_utd_root=0
	if _ut_needs_root "${_utd_gemdir}"; then
		_utd_root=1
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "gem $(command gem --version 2> "/dev/null" || printf '?') (${_utd_gemdir:-desconhecido})"
			unset _utd_mode _utd_gemdir _utd_root
			return 0
			;;
		dry-run)
			_ut_dry_run_msg "${_utd_root}" gem update --no-document
			unset _utd_mode _utd_gemdir _utd_root
			return 0
			;;
	esac
	_utd_hdrdir="$(command ruby -rrbconfig -e 'print RbConfig::CONFIG["rubyhdrdir"]' 2> "/dev/null" || true)"
	if [ -n "${_utd_hdrdir}" ] && [ ! -f "${_utd_hdrdir}/ruby.h" ]; then
		_ui_info "Ruby gems ignoradas: headers ausentes (instale ruby-devel/ruby-dev para compilar extensões nativas)."
		unset _utd_mode _utd_gemdir _utd_root _utd_hdrdir
		return 0
	fi
	_ui_step "Atualizando Ruby gems..."
	_utd_rc=0
	_utd_tmp_base="${TMPDIR:-${TEMP:-${TMP:-/tmp}}}"
	[ -d "${_utd_tmp_base}" ] || _utd_tmp_base="/tmp"
	_utd_log="$(mktemp "${_utd_tmp_base%/}/ushell-gem.XXXXXX" 2> "/dev/null" || mktemp 2> "/dev/null" || true)"
	_utd_failed=""
	if [ -n "${_utd_log}" ] && [ -f "${_utd_log}" ]; then
		_ut_exec "${_utd_root}" env RUBYOPT="${RUBYOPT:+${RUBYOPT} }-W0" gem update --no-document >| "${_utd_log}" 2>&1 || _utd_rc=$?
		cat "${_utd_log}"
		if [ "${_utd_rc}" -eq 0 ]; then
			if ! _utd_failed="$(_sys_py tools gem-check < "${_utd_log}")"; then
				_utd_rc=1
			fi
		fi
		rm -f -- "${_utd_log}" 2> "/dev/null" || true
	else
		_ut_exec "${_utd_root}" env RUBYOPT="${RUBYOPT:+${RUBYOPT} }-W0" gem update --no-document || _utd_rc=$?
	fi
	if [ "${_utd_rc}" -eq 0 ]; then
		_ut_exec "${_utd_root}" gem cleanup > "/dev/null" 2>&1 || true
		_ui_ok "Ruby gems atualizadas!"
	elif [ -n "${_utd_failed}" ]; then
		_ui_err "Falha ao atualizar Ruby gems (${_utd_failed}). Verifique headers nativos (libyaml/ruby-devel) ou execute Setup/common/languages/ruby.sh."
	else
		_ui_err "Falha ao atualizar Ruby gems (código ${_utd_rc}). Verifique headers nativos (libyaml/ruby-devel)."
	fi
	unset _utd_mode _utd_gemdir _utd_root _utd_hdrdir _utd_log _utd_failed
	return "${_utd_rc}"
}

update-composer() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "composer" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v composer > "/dev/null" 2>&1; then
		_ui_err "composer não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "$(command composer --version 2> "/dev/null" | head -n 1 || printf 'composer')"
			unset _utd_mode
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 composer global update
			unset _utd_mode
			return 0
			;;
	esac
	_ui_step "Atualizando pacotes globais via Composer..."
	_utd_rc=0
	command composer global update || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		command composer clear-cache > "/dev/null" 2>&1 || true
		_ui_ok "Pacotes globais do Composer atualizados!"
	else
		_ui_err "Falha ao atualizar pacotes globais do Composer (código ${_utd_rc})."
	fi
	unset _utd_mode
	return "${_utd_rc}"
}

update-mise() {
	_utd_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "mise" "${_utd_mode}"; then
		unset _utd_mode
		return 0
	fi
	if ! command -v mise > "/dev/null" 2>&1; then
		_ui_err "mise não encontrado no sistema."
		unset _utd_mode
		return 127
	fi
	case "${_utd_mode}" in
		status)
			_ui_ok "$(command mise --version 2> "/dev/null" || printf 'mise')"
			unset _utd_mode
			return 0
			;;
		dry-run)
			_ut_dry_run_msg 0 mise upgrade
			unset _utd_mode
			return 0
			;;
	esac
	_ui_step "Atualizando ferramentas via mise..."
	_utd_rc=0
	command mise upgrade || _utd_rc=$?
	if [ "${_utd_rc}" -eq 0 ]; then
		command mise prune --yes > "/dev/null" 2>&1 || true
		_ui_ok "Ferramentas mise atualizadas!"
	else
		_ui_err "Falha ao atualizar ferramentas mise (código ${_utd_rc})."
	fi
	unset _utd_mode
	return "${_utd_rc}"
}

### ================================
### OPPORTUNISTIC TOOL ORCHESTRATOR
### ================================
_uto_run() {
	_uto_count=$((_uto_count + 1))
	"$@" || _uto_fails=$((_uto_fails + 1))
}

update-tools() {
	_uto_mode="$(_ut_detect_mode "$@")"
	if _ut_handle_meta "tools" "${_uto_mode}"; then
		unset _uto_mode
		return 0
	fi
	unset _uto_mode
	_uto_count=0
	_uto_fails=0

	_ui_step "Atualizando ferramentas globais de linguagem e CLIs..."

	if command -v npm > "/dev/null" 2>&1; then _uto_run update-npm "$@"; fi
	if _ut_is_real_pnpm; then _uto_run update-pnpm "$@"; fi
	if command -v bun > "/dev/null" 2>&1; then _uto_run update-bun "$@"; fi
	if command -v deno > "/dev/null" 2>&1; then _uto_run update-deno "$@"; fi
	if command -v uv > "/dev/null" 2>&1; then _uto_run update-uv "$@"; fi
	if command -v pipx > "/dev/null" 2>&1; then _uto_run update-pipx "$@"; fi
	if command -v rustup > "/dev/null" 2>&1; then _uto_run update-rustup "$@"; fi
	if command -v cargo > "/dev/null" 2>&1 && command -v cargo-install-update > "/dev/null" 2>&1; then _uto_run update-cargo "$@"; fi
	if command -v go > "/dev/null" 2>&1 && command -v gup > "/dev/null" 2>&1; then _uto_run update-go "$@"; fi
	if command -v zvm > "/dev/null" 2>&1 || command -v zigup > "/dev/null" 2>&1; then _uto_run update-zig "$@"; fi
	if command -v gem > "/dev/null" 2>&1; then _uto_run update-gem "$@"; fi
	if command -v composer > "/dev/null" 2>&1; then _uto_run update-composer "$@"; fi
	if command -v mise > "/dev/null" 2>&1; then _uto_run update-mise "$@"; fi
	if command -v update-agy > "/dev/null" 2>&1; then
		if { command -v _agy_has_local_bin > "/dev/null" 2>&1 && _agy_has_local_bin; } \
			|| [ -x "/usr/local/bin/agy" ] \
			|| [ -x "${HOME:-}/.gemini/antigravity-cli/bin/agy" ] \
			|| [ -x "${HOME:-}/.local/bin/agy" ]; then
			_uto_run update-agy "$@"
		fi
	fi
	if [ "$(_sys_get_os)" = "windows" ] && command -v update-wsl > "/dev/null" 2>&1 && command -v wsl.exe > "/dev/null" 2>&1; then
		_uto_run update-wsl "$@"
	fi

	if [ "${_uto_count}" -eq 0 ]; then
		_ui_info "Nenhuma ferramenta global de linguagem ou CLI elegível detectada."
	elif [ "${_uto_fails}" -gt 0 ]; then
		_ui_warn "update-tools concluído com ${_uto_fails} falha(s) em ${_uto_count} ferramenta(s)."
		unset _uto_count _uto_fails
		return 1
	else
		_ui_ok "Ferramentas globais (${_uto_count}) processadas com sucesso!"
	fi
	unset _uto_count _uto_fails
	return 0
}
