### ================================
### BHYVE RUNTIME & LINUX-HOST
### ================================

_bhyve_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$*"
	else
		echo "❌ $*" >&2
	fi
}

_bhyve_ensure_linux() {
	if command -v _is_bare_metal > "/dev/null" 2>&1 && ! _is_bare_metal; then
		_bhyve_err "Gerenciamento de VM Bhyve bloqueado: ambiente '$(_detect_virt_env)' detectado (requer host bare-metal)."
		return 1
	fi
	local _bhyve_vm="${1}" _bhyve_ip="${2}" _bhyve_user="${3}"
	local _probe _wait_count _hyp_resolved_vm=""
	_bhyve_resolved_vm="${_bhyve_vm}"

	if ! pgrep -f "bhyve.*${_bhyve_vm}" > "/dev/null" 2>&1; then
		if command -v _hyp_vm_require_or_prompt > "/dev/null" 2>&1; then
			_hyp_vm_require_or_prompt "freebsd" "lx" "Linux" "${_bhyve_vm}" || return 1
			if [ -n "${_hyp_resolved_vm}" ] && [ "${_hyp_resolved_vm}" != "${_bhyve_vm}" ]; then
				_bhyve_vm="${_hyp_resolved_vm}"
				_bhyve_resolved_vm="${_bhyve_vm}"
				_bhyve_user="$(_hyp_resolve_vm_user lx "${_bhyve_vm}")"
				_bhyve_ip="$(_hyp_resolve_vm_ip lx "${_bhyve_vm}")"
			fi
		fi
		if [ -z "${_bhyve_ip}" ]; then
			_bhyve_err "IP da VM Linux Bhyve não configurado (defina BHYVE_LINUX_IP ou LINUX_HOST_IP)."
			return 1
		fi
		if ! pgrep -f "bhyve.*${_bhyve_vm}" > "/dev/null" 2>&1; then
			if ! command -v vm > "/dev/null" 2>&1; then
				_bhyve_err "Utilitário 'vm' (vm-bhyve) não encontrado para iniciar '${_bhyve_vm}'."
				return 1
			fi
			if command -v _ui_step > "/dev/null" 2>&1; then
				_ui_step "Iniciando máquina virtual ${_bhyve_vm} no Bhyve sob demanda..."
			fi
			if command -v _as_root > "/dev/null" 2>&1; then
				_as_root vm start "${_bhyve_vm}" > "/dev/null" 2>&1 || true
			else
				sudo vm start "${_bhyve_vm}" > "/dev/null" 2>&1 || true
			fi
		fi
	elif [ -z "${_bhyve_ip}" ]; then
		_bhyve_err "IP da VM Linux Bhyve não configurado (defina BHYVE_LINUX_IP ou LINUX_HOST_IP)."
		return 1
	elif command -v nc > "/dev/null" 2>&1 && nc -z -w 1 "${_bhyve_ip}" 22 > "/dev/null" 2>&1; then
		_probe="$(ssh -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=accept-new "${_bhyve_user}@${_bhyve_ip}" true 2>&1 || true)"
		case "${_probe}" in
			*nologin*|*"booting up"*) ;;
			*) return 0 ;;
		esac
	fi

	_wait_count=0
	while [ "${_wait_count}" -lt 30 ]; do
		if command -v nc > "/dev/null" 2>&1 && nc -z -w 1 "${_bhyve_ip}" 22 > "/dev/null" 2>&1; then
			_probe="$(ssh -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=accept-new "${_bhyve_user}@${_bhyve_ip}" true 2>&1 || true)"
			case "${_probe}" in
				*nologin*|*"booting up"*) ;;
				*) return 0 ;;
			esac
		fi
		sleep 1
		_wait_count=$(( _wait_count + 1 ))
	done

	_bhyve_err "Timeout aguardando SSH da VM '${_bhyve_vm}' em ${_bhyve_ip}."
	return 1
}

_bhyve_quote_args() {
	_bhyve_quoted_args=""
	local _arg _escaped_arg
	for _arg in "$@"; do
		_escaped_arg="${_arg}"
		case "${_escaped_arg}" in
			*"'"*)
				_escaped_arg="$(printf '%s' "${_escaped_arg}" | sed "s/'/'\\\\''/g")"
				;;
		esac
		_bhyve_quoted_args="${_bhyve_quoted_args:+${_bhyve_quoted_args} }'${_escaped_arg}'"
	done
}

_bhyve_ssh_prepare() {
	_bhyve_vm="${_bhyve_vm_pre:-${BHYVE_LINUX_VM:-${LINUX_VM_NAME:-debian}}}"
	if [ -z "${_bhyve_vm_pre:-}" ] && [ -z "${BHYVE_LINUX_VM:-}" ] && [ -z "${LINUX_VM_NAME:-}" ] && command -v _hyp_vm_pick_target > "/dev/null" 2>&1; then
		local _hyp_picked_vm="" _hyp_vm_was_picked=0
		_hyp_vm_pick_target "freebsd" "lx" "${_bhyve_vm}" "Qual VM Linux usar?" || return 1
		_bhyve_vm="${_hyp_picked_vm}"
	fi
	_bhyve_user="${BHYVE_LINUX_USER:-${LINUX_HOST_USER:-}}"
	if [ -z "${_bhyve_user}" ]; then
		if command -v _hyp_resolve_vm_user > "/dev/null" 2>&1; then
			_bhyve_user="$(_hyp_resolve_vm_user lx "${_bhyve_vm}")"
		else
			_bhyve_user="debian"
		fi
	fi
	_bhyve_ip="${BHYVE_LINUX_IP:-${LINUX_HOST_IP:-}}"
	if [ -z "${_bhyve_ip}" ] && command -v _hyp_resolve_vm_ip > "/dev/null" 2>&1; then
		_bhyve_ip="$(_hyp_resolve_vm_ip lx "${_bhyve_vm}")"
	fi

	local _bhyve_resolved_vm=""
	_bhyve_ensure_linux "${_bhyve_vm}" "${_bhyve_ip}" "${_bhyve_user}" || return 1
	if [ -n "${_bhyve_resolved_vm}" ] && [ "${_bhyve_resolved_vm}" != "${_bhyve_vm}" ]; then
		_bhyve_vm="${_bhyve_resolved_vm}"
		command -v _hyp_resolve_vm_user > "/dev/null" 2>&1 && _bhyve_user="${BHYVE_LINUX_USER:-${LINUX_HOST_USER:-$(_hyp_resolve_vm_user lx "${_bhyve_vm}")}}"
	fi
	if command -v _hyp_resolve_vm_ip > "/dev/null" 2>&1; then
		_bhyve_ip="${BHYVE_LINUX_IP:-${LINUX_HOST_IP:-$(_hyp_resolve_vm_ip lx "${_bhyve_vm}")}}"
	fi

	_bhyve_target_dir=""
	if [ "${_bhyve_skip_pwd:-0}" -eq 1 ]; then
		_bhyve_target_dir=""
	elif [ -n "${BHYVE_LINUX_WORKDIR:-}" ]; then
		_bhyve_base="${BHYVE_LINUX_WORKDIR%/}"
		[ -z "${_bhyve_base}" ] && _bhyve_base="/"
		case "${PWD}" in
			"${_bhyve_base}"|"${_bhyve_base}/"*) _bhyve_target_dir="${PWD}" ;;
			*) _bhyve_target_dir="${BHYVE_LINUX_WORKDIR}" ;;
		esac
		unset _bhyve_base
	elif [ -n "${HOME:-}" ]; then
		_bhyve_home="${HOME%/}"
		case "${PWD}" in
			"${_bhyve_home}"|"${_bhyve_home}/"*) _bhyve_target_dir="${PWD}" ;;
		esac
		unset _bhyve_home
	fi

	_bhyve_tty=""
	[ -t 0 ] && [ -t 1 ] && _bhyve_tty="-t"

	_bhyve_tty_env="export HOST_OS=FreeBSD; "
	_bhyve_ssh_opts="-o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new -o SendEnv=HOST_OS -o SetEnv=HOST_OS=FreeBSD"
	local _is_raw=0
	case "${RAW_TTY:-}${LC_RAW_TTY:-}${UNIVERSAL_RAW_TTY:-}" in
		*1*|*true*|*yes*) _is_raw=1 ;;
	esac
	if [ "${_is_raw}" -eq 1 ] || { command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty; }; then
		_is_raw=1
		_bhyve_tty_env="${_bhyve_tty_env}export RAW_TTY=1 LC_RAW_TTY=1 UNIVERSAL_RAW_TTY=1; unset COLORTERM; "
		_bhyve_ssh_opts="${_bhyve_ssh_opts} -o SendEnv=LC_RAW_TTY -o SetEnv=LC_RAW_TTY=1"
	fi

	_bhyve_tty_term=""
	if [ "${_is_raw}" -eq 1 ]; then
		_bhyve_tty_term=""
	elif [ -n "${INSIDE_EMACS:-}" ]; then
		_bhyve_tty_term="export TERM=xterm-256color COLORTERM=truecolor; "
	else
		case "${TERM:-}" in
			eat*|xterm*|alacritty*|kitty*|foot*|ghostty*|wezterm*|rxvt*|tmux*|screen*|"")
				_bhyve_tty_term="export TERM=xterm-256color COLORTERM=truecolor; "
				;;
			linux|cons25*|wvt25*)
				_bhyve_tty_term="export COLORTERM=\"\${COLORTERM:-truecolor}\"; "
				;;
			*)
				_bhyve_tty_term="export TERM=xterm-256color COLORTERM=truecolor; "
				;;
		esac
	fi

	_bhyve_path_prefix="${_bhyve_tty_env}${_bhyve_tty_term}export PATH=\"\${HOME}/.local/bin:\${HOME}/.gemini/antigravity-cli/bin:\${HOME}/.cargo/bin:\${PATH}\";"
	_bhyve_cd_cmd=""
	if [ "${_bhyve_skip_pwd:-0}" -eq 1 ]; then
		_bhyve_cd_cmd="cd ~ 2> \"/dev/null\" || true; "
	elif [ -n "${_bhyve_target_dir}" ]; then
		_bhyve_quote_args "${_bhyve_target_dir}"
		_bhyve_cd_cmd="cd -- ${_bhyve_quoted_args} 2> \"/dev/null\" || true; "
	fi
}

_bhyve_cleanup_vars() {
	unset -v _bhyve_ip _bhyve_user _bhyve_vm _bhyve_target_dir _bhyve_tty \
		_bhyve_tty_env _bhyve_ssh_opts _bhyve_tty_term _bhyve_path_prefix \
		_bhyve_cd_cmd _bhyve_quoted_args _bhyve_skip_pwd
}

linux-host() {
	[ -n "${ZSH_VERSION:-}" ] && setopt LOCAL_OPTIONS SH_WORD_SPLIT 2> "/dev/null" || true
	if command -v _is_bare_metal > "/dev/null" 2>&1 && ! _is_bare_metal; then
		_bhyve_err "Comando 'linux-host' bloqueado: ambiente '$(_detect_virt_env)' detectado (requer host bare-metal)."
		return 1
	fi
	_bhyve_skip_pwd=0
	local _bhyve_vm_pre=""
	if [ "$#" -gt 0 ]; then
		case "$1" in
			--start|-s|start|up)
				[ "$#" -ge 1 ] && shift 1
				local _start_vm="${BHYVE_LINUX_VM:-${LINUX_VM_NAME:-debian}}"
				if [ -z "${BHYVE_LINUX_VM:-}" ] && [ -z "${LINUX_VM_NAME:-}" ] && command -v _hyp_vm_pick_target > "/dev/null" 2>&1; then
					local _hyp_picked_vm="" _hyp_vm_was_picked=0
					_hyp_vm_pick_target "freebsd" "lx" "${_start_vm}" "Qual VM Linux usar?" || { _bhyve_cleanup_vars; return 1; }
					_start_vm="${_hyp_picked_vm}"
				fi
				local _start_user="${BHYVE_LINUX_USER:-${LINUX_HOST_USER:-}}"
				if [ -z "${_start_user}" ]; then
					if command -v _hyp_resolve_vm_user > "/dev/null" 2>&1; then
						_start_user="$(_hyp_resolve_vm_user lx "${_start_vm}")"
					else
						_start_user="debian"
					fi
				fi
				local _start_ip="${BHYVE_LINUX_IP:-${LINUX_HOST_IP:-}}"
				if [ -z "${_start_ip}" ] && command -v _hyp_resolve_vm_ip > "/dev/null" 2>&1; then
					_start_ip="$(_hyp_resolve_vm_ip lx "${_start_vm}")"
				fi
				local _bhyve_resolved_vm=""
				_bhyve_ensure_linux "${_start_vm}" "${_start_ip}" "${_start_user}" || { _bhyve_cleanup_vars; return 1; }
				[ -n "${_bhyve_resolved_vm}" ] && _start_vm="${_bhyve_resolved_vm}"
				_bhyve_vm_pre="${_start_vm}"
				if [ "$#" -eq 0 ]; then
					if command -v _ui_ok > "/dev/null" 2>&1; then
						_ui_ok "VM ${_start_vm} iniciada e pronta para conexões!"
					fi
					_bhyve_cleanup_vars
					return 0
				fi
				;;
		esac
	fi
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-|--login)
				_bhyve_skip_pwd=1
				[ "$#" -ge 1 ] && shift 1
				;;
		esac
	fi

	if ! _bhyve_ssh_prepare; then
		_bhyve_cleanup_vars
		return 1
	fi

	local _exit_code=0
	if [ "$#" -gt 0 ]; then
		ssh ${_bhyve_ssh_opts} ${_bhyve_tty} "${_bhyve_user}@${_bhyve_ip}" "${_bhyve_path_prefix} ${_bhyve_cd_cmd}$*"
		_exit_code=$?
	else
		ssh ${_bhyve_ssh_opts} -t "${_bhyve_user}@${_bhyve_ip}" "${_bhyve_tty_env}${_bhyve_cd_cmd}exec \${SHELL:-/bin/zsh} -l"
		_exit_code=$?
	fi

	_bhyve_cleanup_vars
	return "${_exit_code}"
}

agy-bhyve() {
	[ -n "${ZSH_VERSION:-}" ] && setopt LOCAL_OPTIONS SH_WORD_SPLIT 2> "/dev/null" || true
	if command -v _is_bare_metal > "/dev/null" 2>&1 && ! _is_bare_metal; then
		_bhyve_err "Comando 'agy-bhyve' bloqueado: ambiente '$(_detect_virt_env)' detectado (requer host bare-metal)."
		return 1
	fi
	if ! _bhyve_ssh_prepare; then
		_bhyve_cleanup_vars
		return 1
	fi

	local _remote_exec="exec agy"
	if [ "$#" -gt 0 ]; then
		_bhyve_quote_args "$@"
		_remote_exec="exec agy ${_bhyve_quoted_args}"
	fi

	ssh ${_bhyve_ssh_opts} ${_bhyve_tty} "${_bhyve_user}@${_bhyve_ip}" "${_bhyve_path_prefix} ${_bhyve_cd_cmd}${_remote_exec}"
	local _exit_code=$?

	_bhyve_cleanup_vars
	return "${_exit_code}"
}

### --------------------------------
### ALIASES
### --------------------------------
alias agy-lx="agy-bhyve"
alias debian="linux"
alias deb="linux"
