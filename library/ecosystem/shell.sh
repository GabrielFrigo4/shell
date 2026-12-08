# ----------------------------------------------------------------
# Library: Universal Shell Self-Update, Reinstall & Benchmark
# ----------------------------------------------------------------

### --------------------------------
### UPDATE SHELL
### --------------------------------
update-shell() {
	local _arg _target _sh_mode _branch _status _rc_name
	for _arg in "$@"; do
		case "${_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: update-shell [opções] (alias: upsh)

				Atualiza o repositório Universal Shell via git pull resiliente e recarrega o ambiente.

				Opções:
				  -s, --status    Audita o status do repositório Git local sem puxar
				  -n, --dry-run   Simula a sincronização sem efetuar pull
				  -h, --help      Exibe esta ajuda
				EOF
				return 0
				;;
		esac
	done

	_target=""
	if [ -n "${SHELL_REPO_DIR:-}" ] && [ -e "${SHELL_REPO_DIR}/.git" ]; then
		_target="${SHELL_REPO_DIR}"
	elif [ -e "/usr/local/share/shell/.git" ]; then
		_target="/usr/local/share/shell"
	elif [ -e "${HOME}/.local/share/shell/.git" ]; then
		_target="${HOME}/.local/share/shell"
	elif [ -e "${HOME}/.config/shell/.git" ]; then
		_target="${HOME}/.config/shell"
	elif [ -e "${HOME}/.shell/.git" ]; then
		_target="${HOME}/.shell"
	elif [ -n "${SHELL_REPO_DIR:-}" ] && [ -d "${SHELL_REPO_DIR}" ]; then
		_target="${SHELL_REPO_DIR}"
	fi

	if [ -z "${_target}" ] || [ ! -d "${_target}" ]; then
		_ui_info "Nenhum repositório de shell encontrado em /usr/local/share/shell, ~/.local/share/shell, ~/.config/shell ou ~/.shell."
		return 1
	fi

	_sh_mode="update"
	for _arg in "$@"; do
		case "${_arg}" in
			--status|-s)  _sh_mode="status" ;;
			--dry-run|-n) _sh_mode="dry-run" ;;
		esac
	done

	if [ "${_sh_mode}" = "status" ]; then
		_ui_step "Auditando repositório do Universal Shell em ${_target}..."
		_branch="$(git -C "${_target}" branch --show-current 2> "/dev/null" || true)"
		[ -z "${_branch}" ] && _branch="detached"
		_status="$(git -C "${_target}" status -s 2> "/dev/null" || true)"
		if [ -n "${_status}" ]; then
			_ui_warn "Universal Shell [${_branch}]: alterações pendentes em ${_target}"
		else
			_ui_ok "Universal Shell [${_branch}]: limpo e sincronizado"
		fi
		return 0
	elif [ "${_sh_mode}" = "dry-run" ]; then
		_ui_sub "[DRY-RUN PULL] ${_target}"
		return 0
	fi

	_ui_step "Atualizando repositório do Universal Shell em ${_target}..."
	_ui_sub "Sincronizando com o upstream com autoproteção contra conflitos..."
	_git_pull_resilient "${_target}" --clean-prod || _ui_warn "Falha ao sincronizar ${_target}"

	if [ -d "${OSH:-${HOME}/.oh-my-bash}" ]; then
		_ui_sub "Atualizando Oh-My-Bash..."
		_git_pull_resilient "${OSH:-${HOME}/.oh-my-bash}" 2> "/dev/null" || true
	fi
	if [ -d "${ZSH:-${HOME}/.oh-my-zsh}" ]; then
		_ui_sub "Atualizando Oh-My-Zsh..."
		_git_pull_resilient "${ZSH:-${HOME}/.oh-my-zsh}" 2> "/dev/null" || true
	fi
	command -v _cache_clean > "/dev/null" 2>&1 && _cache_clean || true
	_ui_ok "Universal Shell atualizado com sucesso!"
	_ui_info "Recarregando ambiente do shell..."
	_rc_name=""
	if [ -n "${ZSH_VERSION:-}" ]; then
		_rc_name="zsh"
	elif [ -n "${BASH_VERSION:-}" ]; then
		_rc_name="bash"
	elif [ -n "${KSH_VERSION:-}" ]; then
		_rc_name="ksh"
	else
		_rc_name="$(_detect_shell 2> "/dev/null" || echo "sh")"
	fi
	[ -f "${HOME}/.${_rc_name}rc" ] && . "${HOME}/.${_rc_name}rc" 2> "/dev/null" || true
	unset _target _sh_mode _arg _branch _status _rc_name
}

### --------------------------------
### REINSTALL & BENCHMARK SHELL
### --------------------------------
reinstall-shell() {
	if [ -z "${SHELL_REPO_DIR:-}" ] || [ ! -d "${SHELL_REPO_DIR}" ]; then
		_ui_err "SHELL_REPO_DIR is not set or invalid."
		_ui_info "Please re-run the install.sh script from your shell repository."
		return 1
	fi

	_ui_step "Atualizando repositório do Universal Shell em ${SHELL_REPO_DIR}..."
	_git_pull_resilient "${SHELL_REPO_DIR}" || {
		_ui_err "git pull failed."
		return 1
	}

	_cache_clean

	local _args="--context ${SHELL_CONTEXT:-desktop} --userland ${SHELL_USERLAND:-default} --runtime ${SHELL_RUNTIME:-auto}"
	case "${SHELL_FRAMEWORK:-0}" in
		*[!0-9]*|"") ;;
		*)
			if [ "${SHELL_FRAMEWORK:-0}" -eq 1 ]; then
				_args="${_args} --framework"
			fi
			;;
	esac

	local _cur_shell=""
	if [ -n "${ZSH_VERSION:-}" ]; then
		_cur_shell="zsh"
	elif [ -n "${BASH_VERSION:-}" ]; then
		_cur_shell="bash"
	elif [ -n "${KSH_VERSION:-}" ]; then
		_cur_shell="ksh"
	else
		_cur_shell="$(_detect_shell 2> "/dev/null" || echo "sh")"
	fi
	local _cur_bin=""
	case "${_cur_shell}" in
		zsh|bash|ksh|sh) _cur_bin="$(command -v "${_cur_shell}" 2> "/dev/null" || true)" ;;
	esac
	[ -z "${_cur_bin}" ] && _cur_bin="$(_detect_enabled_shell 2> "/dev/null" || command -v sh)"

	_ui_sub "Reinstalando via install.sh com contexto '${SHELL_CONTEXT:-desktop}' (${_cur_shell})..."
	"${_cur_bin}" "${SHELL_REPO_DIR}/install.sh" ${_args} "$@"

	_ui_info "Recarregando ambiente do shell..."
	[ -f "${HOME}/.${_cur_shell}rc" ] && . "${HOME}/.${_cur_shell}rc" 2> "/dev/null" || true

	_ui_ok "Universal Shell totalmente reinstalado e recarregado!"
}

bench-shell() {
	if [ -n "${SHELL_REPO_DIR:-}" ] && [ -f "${SHELL_REPO_DIR}/benchmark.sh" ]; then
		local _cur_bin="$(_detect_enabled_shell)"
		"${_cur_bin}" "${SHELL_REPO_DIR}/benchmark.sh" "$@"
	else
		_ui_err "Script de benchmark não encontrado em ${SHELL_REPO_DIR:-}/benchmark.sh."
		return 1
	fi
}

### --------------------------------
### SHELL COMMAND DISPATCHER
### --------------------------------
shell() {
	local _sub="${1:-status}"
	[ "$#" -ge 1 ] && shift 1 || true
	case "${_sub}" in
		-h|--help|help)
			cat <<- 'EOF'
			Uso: shell [subcomando] [opções]

			Despachante do Universal Shell (sem colidir com /bin/sh):
			  status, info    Exibe resumo do shell, SO, contexto e repositório (padrão)
			  reload          Recarrega o arquivo de configuração (.zshrc/.bashrc/.shrc)
			  update          Atualiza via git pull resiliente (update-shell / upsh)
			  reinstall       Reexecuta install.sh no contexto atual
			  bench           Executa benchmark de latência de inicialização
			EOF
			return 0
			;;
		status|info)
			local _repo="${SHELL_REPO_DIR:-}"
			[ -z "${_repo}" ] && [ -d "/usr/local/share/shell/.git" ] && _repo="/usr/local/share/shell"
			[ -z "${_repo}" ] && [ -d "${HOME}/.local/share/shell/.git" ] && _repo="${HOME}/.local/share/shell"
			local _os="$(_detect_os 2> "/dev/null" || uname -s)"
			local _venv="$(_detect_virt_env 2> "/dev/null" || echo "bare-metal")"
			local _sh_name="$(_detect_shell 2> "/dev/null" || echo "sh")"
			local _branch=""
			[ -n "${_repo}" ] && [ -e "${_repo}/.git" ] && _branch="$(git -C "${_repo}" branch --show-current 2> "/dev/null" || echo "detached")"
			_ui_banner "Universal Shell"
			_ui_info "SO: ${_os} | Virt: ${_venv} | Contexto: ${SHELL_CONTEXT:-desktop} | Shell: ${_sh_name}"
			_ui_info "Repo: ${_repo:-ausente}${_branch:+ [${_branch}]}"
			return 0
			;;
		reload)
			local _rc="sh"
			if [ -n "${ZSH_VERSION:-}" ]; then _rc="zsh"
			elif [ -n "${BASH_VERSION:-}" ]; then _rc="bash"
			elif [ -n "${KSH_VERSION:-}" ]; then _rc="ksh"
			else _rc="$(_detect_shell 2> "/dev/null" || echo "sh")"; fi
			if [ -f "${HOME}/.${_rc}rc" ]; then
				. "${HOME}/.${_rc}rc" 2> "/dev/null" || true
				_ui_ok "Ambiente recarregado (~/.${_rc}rc)."
			else
				_ui_warn "Arquivo ~/.${_rc}rc não encontrado."
			fi
			return 0
			;;
		update)    update-shell "$@" ;;
		reinstall) reinstall-shell "$@" ;;
		bench)     bench-shell "$@" ;;
		*)
			_ui_err "Subcomando inválido: ${_sub} (use status, reload, update, reinstall ou bench)."
			return 1
			;;
	esac
}
