# ----------------------------------------------------------------
# Library: Universal Setup Synchronization & Dispatcher
# ----------------------------------------------------------------

### --------------------------------
### UPDATE & DISPATCH SETUP
### --------------------------------
_setup_find_repo() {
	local _cand
	for _cand in \
		"${SETUP_DIR:-}" \
		"/usr/local/share/setup" \
		"${XDG_DATA_HOME:-${HOME}/.local/share}/setup" \
		"${HOME}/.local/share/setup" \
		"${XDG_CONFIG_HOME:-${HOME}/.config}/setup" \
		"${HOME}/.config/setup" \
		"${HOME}/.setup"; do
		[ -n "${_cand}" ] || continue
		if [ -e "${_cand}/.git" ] || [ -f "${_cand}/setup.sh" ]; then
			printf '%s\n' "${_cand}"
			return 0
		fi
	done
	return 1
}

_setup_clone_repo() {
	local _dest="${1:-${XDG_DATA_HOME:-${HOME}/.local/share}/setup}"
	mkdir -p "$(dirname "${_dest}")" 2> "/dev/null" || true
	if command -v gh > "/dev/null" 2>&1 && gh repo clone "GabrielFrigo4/setup" "${_dest}" 2> "/dev/null"; then
		chmod 0755 "${_dest}/setup.sh" "${_dest}/bootstrap.sh" "${_dest}/.githooks/"* 2> "/dev/null" || true
		return 0
	fi
	if git clone "https://github.com/GabrielFrigo4/setup.git" "${_dest}"; then
		chmod 0755 "${_dest}/setup.sh" "${_dest}/bootstrap.sh" "${_dest}/.githooks/"* 2> "/dev/null" || true
		return 0
	fi
	return 1
}

update-setup() {
	local _arg _target _stp_mode _branch _status
	for _arg in "$@"; do
		case "${_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: update-setup [opções] (aliases: upstp, upsetup)

				Atualiza o clone local do Universal Setup via git pull resiliente sem executar receitas.

				Opções:
				  -s, --status    Audita o status do repositório Git do Setup
				  -d, --doctor    Executa diagnóstico do Setup (setup.sh doctor)
				  -n, --dry-run   Simula a atualização sem alterar arquivos
				  --install       Clona o Setup em /usr/local/share/setup (ou ~/.local/share/setup) caso ausente
				  -h, --help      Exibe esta ajuda
				EOF
				return 0
				;;
		esac
	done

	_stp_mode="update"
	for _arg in "$@"; do
		case "${_arg}" in
			--status|-s)  _stp_mode="status" ;;
			--doctor|-d)  _stp_mode="doctor" ;;
			--dry-run|-n) _stp_mode="dry-run" ;;
			--install)    _stp_mode="install" ;;
		esac
	done

	_target="$(_setup_find_repo || true)"
	if [ -z "${_target}" ]; then
		if [ "${_stp_mode}" = "install" ]; then
			_target="${XDG_DATA_HOME:-${HOME}/.local/share}/setup"
			_ui_step "Clonando Universal Setup em ${_target}..."
			_setup_clone_repo "${_target}" || { _ui_err "Falha ao clonar Universal Setup."; return 1; }
			_ui_ok "Universal Setup clonado em ${_target}!"
			return 0
		fi
		_ui_info "Nenhum repositório do Setup encontrado em /usr/local/share/setup, ~/.local/share/setup, ~/.config/setup ou ~/.setup."
		return 1
	fi

	if [ "${_stp_mode}" = "status" ]; then
		_ui_step "Auditando Universal Setup em ${_target}..."
		_branch="$(git -C "${_target}" branch --show-current 2> "/dev/null" || true)"
		[ -z "${_branch}" ] && _branch="detached"
		_status="$(git -C "${_target}" status -s 2> "/dev/null" || true)"
		if [ -n "${_status}" ]; then
			_ui_warn "Universal Setup [${_branch}]: alterações pendentes em ${_target}"
		else
			_ui_ok "Universal Setup [${_branch}]: limpo e sincronizado"
		fi
		return 0
	elif [ "${_stp_mode}" = "dry-run" ]; then
		_ui_sub "[DRY-RUN PULL] ${_target}"
		return 0
	elif [ "${_stp_mode}" = "doctor" ]; then
		sh "${_target}/setup.sh" doctor
		return $?
	fi

	_ui_step "Atualizando Universal Setup em ${_target}..."
	_ui_sub "Sincronizando repositório com autoproteção (sem executar receitas)..."
	if [ -e "${_target}/.git" ]; then
		_git_pull_resilient "${_target}" --clean-prod || _ui_warn "Falha ao sincronizar ${_target}"
	fi
	chmod 0755 "${_target}/setup.sh" "${_target}/bootstrap.sh" "${_target}/.githooks/"* 2> "/dev/null" || true
	_ui_ok "Universal Setup atualizado com sucesso!"
}

setup-run() {
	local _target _exec_sh
	_target="$(_setup_find_repo || true)"
	if [ -z "${_target}" ]; then
		_target="${XDG_DATA_HOME:-${HOME}/.local/share}/setup"
		_ui_step "Setup não localizado; clonando em ${_target}..."
		_setup_clone_repo "${_target}" || { _ui_err "Falha ao clonar Universal Setup."; return 1; }
	fi
	_exec_sh="$(command -v sh 2> "/dev/null" || echo "sh")"
	if [ "${1:-}" = "dev" ]; then
		SETUP_DIR="${_target}" "${_exec_sh}" "${_target}/setup.sh" base || return 1
		SETUP_DIR="${_target}" "${_exec_sh}" "${_target}/setup.sh" dev-host
		return $?
	fi
	SETUP_DIR="${_target}" "${_exec_sh}" "${_target}/setup.sh" "$@"
}

alias upstp="update-setup"
alias upsetup="update-setup"
alias setup="setup-run"
alias stp="setup-run"
