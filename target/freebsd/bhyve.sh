### ================================
### BHYVE RUNTIME & LINUX-HOST
### ================================

_bhyve_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$*"
	else
		printf '  FAIL %s\n' "$*" >&2
	fi
}

_bhyve_py_dir() {
	if [ -n "${_HYP_DIR:-}" ] && [ -d "${_HYP_DIR}/_hyp" ]; then
		printf '%s\n' "${_HYP_DIR}"
		return 0
	fi
	local _bpy_cand=""
	for _bpy_cand in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/hypervisor}" \
		"./library/hypervisor" \
		"/usr/local/share/shell/library/hypervisor" \
		"${HOME:+${HOME}/.local/share/shell/library/hypervisor}" \
		"${HOME:+${HOME}/.config/shell/library/hypervisor}" \
		"${HOME:+${HOME}/.shell/library/hypervisor}"; do
		if [ -n "${_bpy_cand}" ] && [ -d "${_bpy_cand}/_hyp" ]; then
			cd "${_bpy_cand}" 2> "/dev/null" && pwd || printf '%s\n' "${_bpy_cand}"
			return 0
		fi
	done
	return 1
}

_bhyve_py_ok() {
	[ -n "${1:-}" ] && [ -x "${1:-}" ] && "$1" -B -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" > "/dev/null" 2>&1
}

_bhyve_find_python3() {
	local _bpy_c="" _bpy_b=""
	_bpy_c="$(command -v python3 2> "/dev/null" || true)"
	if _bhyve_py_ok "${_bpy_c}"; then
		printf '%s\n' "${_bpy_c}"
		return 0
	fi
	if [ "$(uname -s 2> "/dev/null" || true)" = "Darwin" ]; then
		command -v brew > "/dev/null" 2>&1 && _bpy_b="$(brew --prefix 2> "/dev/null" || true)"
		for _bpy_c in \
			"${_bpy_b:+${_bpy_b}/bin/python3}" \
			"${_bpy_b:+${_bpy_b}/opt/python/libexec/bin/python3}" \
			"/opt/homebrew/bin/python3" \
			"/opt/homebrew/opt/python/libexec/bin/python3" \
			"/usr/local/bin/python3" \
			"/usr/local/opt/python/libexec/bin/python3"; do
			if _bhyve_py_ok "${_bpy_c}"; then
				printf '%s\n' "${_bpy_c}"
				return 0
			fi
		done
	fi
	return 1
}

_bhyve_ensure_python3() {
	local _bpy_bin="" _bpy_ws="${WORKSPACE_DIR:-${HOME}/Workspace}" _bpy_rt="" _bpy_cand="" _bpy_cur="" _bpy_ver=""
	_bpy_bin="$(_bhyve_find_python3 || true)"
	if [ -n "${_bpy_bin}" ]; then
		_BHYVE_PY="${_bpy_bin}"
		return 0
	fi
	for _bpy_cand in \
		"${SETUP_DIR:+${SETUP_DIR}/common/cli/python-runtime.sh}" \
		"/usr/local/share/setup/common/cli/python-runtime.sh" \
		"${HOME:+${HOME}/.local/share/setup/common/cli/python-runtime.sh}" \
		"${_bpy_ws}/Environment/Setup/common/cli/python-runtime.sh" \
		"${HOME:+${HOME}/Workspace/Environment/Setup/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/.config/setup/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/.setup/common/cli/python-runtime.sh}"; do
		if [ -n "${_bpy_cand}" ] && [ -f "${_bpy_cand}" ]; then
			_bpy_rt="${_bpy_cand}"
			break
		fi
	done
	if [ -n "${_bpy_rt}" ]; then
		sh "${_bpy_rt}" >&2 || return 1
		_bpy_bin="$(_bhyve_find_python3 || true)"
		if [ -n "${_bpy_bin}" ]; then
			_BHYVE_PY="${_bpy_bin}"
			return 0
		fi
	fi
	_bpy_cur="$(command -v python3 2> "/dev/null" || true)"
	if [ -n "${_bpy_cur}" ]; then
		_bpy_ver="$("${_bpy_cur}" -B -c "import sys; print('.'.join(map(str, sys.version_info[:3])))" 2> "/dev/null" || printf 'desconhecida')"
		_bhyve_err "python3 >= 3.11 requerido; encontrado ${_bpy_ver}."
	else
		_bhyve_err "python3 >= 3.11 não encontrado e 'common/cli/python-runtime.sh' indisponível."
	fi
	return 1
}

_bhyve_py_raw() {
	if [ -z "${_HYP_DIR:-}" ] || [ ! -d "${_HYP_DIR}/_hyp" ]; then
		_HYP_DIR="$(_bhyve_py_dir || true)"
		if [ -z "${_HYP_DIR}" ]; then
			_bhyve_err "Módulo interno '_hyp' não encontrado em library/hypervisor."
			return 1
		fi
	fi
	env PYTHONPATH="${_HYP_DIR}" PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all \
		${ALPINE_CONTAINER_NAME+"ALPINE_CONTAINER_NAME=${ALPINE_CONTAINER_NAME}"} ${ALPINE_CONTAINER_USER+"ALPINE_CONTAINER_USER=${ALPINE_CONTAINER_USER}"} ${ALPINE_HOST_USER+"ALPINE_HOST_USER=${ALPINE_HOST_USER}"} ${ALPINE_VM_NAME+"ALPINE_VM_NAME=${ALPINE_VM_NAME}"} ${ANDROID_VM_NAME+"ANDROID_VM_NAME=${ANDROID_VM_NAME}"} ${BHYVE_LINUX_WORKDIR+"BHYVE_LINUX_WORKDIR=${BHYVE_LINUX_WORKDIR}"} \
		${DEBIAN_CONTAINER_IMAGE+"DEBIAN_CONTAINER_IMAGE=${DEBIAN_CONTAINER_IMAGE}"} ${DEBIAN_CONTAINER_USER+"DEBIAN_CONTAINER_USER=${DEBIAN_CONTAINER_USER}"} ${DEVUAN_CONTAINER_USER+"DEVUAN_CONTAINER_USER=${DEVUAN_CONTAINER_USER}"} ${DEVUAN_SUITE+"DEVUAN_SUITE=${DEVUAN_SUITE}"} \
		${FREEBSD_CONTAINER_USER+"FREEBSD_CONTAINER_USER=${FREEBSD_CONTAINER_USER}"} ${FREEBSD_HOST_IP+"FREEBSD_HOST_IP=${FREEBSD_HOST_IP}"} ${FREEBSD_HOST_USER+"FREEBSD_HOST_USER=${FREEBSD_HOST_USER}"} ${FREEBSD_IP+"FREEBSD_IP=${FREEBSD_IP}"} \
		${FREEBSD_JAIL_NAME+"FREEBSD_JAIL_NAME=${FREEBSD_JAIL_NAME}"} ${FREEBSD_JAIL_USER+"FREEBSD_JAIL_USER=${FREEBSD_JAIL_USER}"} ${FREEBSD_USER+"FREEBSD_USER=${FREEBSD_USER}"} ${FREEBSD_VM_NAME+"FREEBSD_VM_NAME=${FREEBSD_VM_NAME}"} \
		${HOME+"HOME=${HOME}"} ${HYP_CPU_ARCH_OVERRIDE+"HYP_CPU_ARCH_OVERRIDE=${HYP_CPU_ARCH_OVERRIDE}"} ${HYP_CPU_FLAGS_OVERRIDE+"HYP_CPU_FLAGS_OVERRIDE=${HYP_CPU_FLAGS_OVERRIDE}"} ${ILLUMOS_CONTAINER_USER+"ILLUMOS_CONTAINER_USER=${ILLUMOS_CONTAINER_USER}"} \
		${ILLUMOS_HOST_IP+"ILLUMOS_HOST_IP=${ILLUMOS_HOST_IP}"} ${ILLUMOS_HOST_USER+"ILLUMOS_HOST_USER=${ILLUMOS_HOST_USER}"} ${ILLUMOS_VM_NAME+"ILLUMOS_VM_NAME=${ILLUMOS_VM_NAME}"} ${ILLUMOS_ZONE_USER+"ILLUMOS_ZONE_USER=${ILLUMOS_ZONE_USER}"} \
		${INSIDE_EMACS+"INSIDE_EMACS=${INSIDE_EMACS}"} ${LC_RAW_TTY+"LC_RAW_TTY=${LC_RAW_TTY}"} ${LINUX_CONTAINER_NAME+"LINUX_CONTAINER_NAME=${LINUX_CONTAINER_NAME}"} ${LINUX_CONTAINER_USER+"LINUX_CONTAINER_USER=${LINUX_CONTAINER_USER}"} \
		${LINUX_HOST_IP+"LINUX_HOST_IP=${LINUX_HOST_IP}"} ${LINUX_HOST_USER+"LINUX_HOST_USER=${LINUX_HOST_USER}"} ${LINUX_VM_NAME+"LINUX_VM_NAME=${LINUX_VM_NAME}"} ${LOCALAPPDATA+"LOCALAPPDATA=${LOCALAPPDATA}"} \
		${MACOS_HOST_IP+"MACOS_HOST_IP=${MACOS_HOST_IP}"} ${MACOS_HOST_USER+"MACOS_HOST_USER=${MACOS_HOST_USER}"} ${MACOS_IP+"MACOS_IP=${MACOS_IP}"} ${MACOS_USER+"MACOS_USER=${MACOS_USER}"} \
		${MACOS_VM_NAME+"MACOS_VM_NAME=${MACOS_VM_NAME}"} ${NETBSD_HOST_IP+"NETBSD_HOST_IP=${NETBSD_HOST_IP}"} ${NETBSD_HOST_USER+"NETBSD_HOST_USER=${NETBSD_HOST_USER}"} ${NETBSD_IP+"NETBSD_IP=${NETBSD_IP}"} \
		${NETBSD_USER+"NETBSD_USER=${NETBSD_USER}"} ${NETBSD_VM_NAME+"NETBSD_VM_NAME=${NETBSD_VM_NAME}"} ${OMNIOS_CONTAINER_USER+"OMNIOS_CONTAINER_USER=${OMNIOS_CONTAINER_USER}"} ${OMNIOS_IP+"OMNIOS_IP=${OMNIOS_IP}"} \
		${OMNIOS_USER+"OMNIOS_USER=${OMNIOS_USER}"} ${OPENBSD_HOST_IP+"OPENBSD_HOST_IP=${OPENBSD_HOST_IP}"} ${OPENBSD_HOST_USER+"OPENBSD_HOST_USER=${OPENBSD_HOST_USER}"} ${OPENBSD_IP+"OPENBSD_IP=${OPENBSD_IP}"} \
		${OPENBSD_USER+"OPENBSD_USER=${OPENBSD_USER}"} ${OPENBSD_VM_NAME+"OPENBSD_VM_NAME=${OPENBSD_VM_NAME}"} ${PATH+"PATH=${PATH}"} ${RAW_TTY+"RAW_TTY=${RAW_TTY}"} \
		${ROCKY_CONTAINER_IMAGE+"ROCKY_CONTAINER_IMAGE=${ROCKY_CONTAINER_IMAGE}"} ${ROCKY_CONTAINER_NAME+"ROCKY_CONTAINER_NAME=${ROCKY_CONTAINER_NAME}"} ${ROCKY_CONTAINER_USER+"ROCKY_CONTAINER_USER=${ROCKY_CONTAINER_USER}"} ${ROCKY_HOST_USER+"ROCKY_HOST_USER=${ROCKY_HOST_USER}"} \
		${ROCKY_VM_NAME+"ROCKY_VM_NAME=${ROCKY_VM_NAME}"} ${SETUP_DIR+"SETUP_DIR=${SETUP_DIR}"} ${TERM+"TERM=${TERM}"} ${UNIVERSAL_RAW_TTY+"UNIVERSAL_RAW_TTY=${UNIVERSAL_RAW_TTY}"} \
		${USER+"USER=${USER}"} ${USERPROFILE+"USERPROFILE=${USERPROFILE}"} ${VAULT_DIR+"VAULT_DIR=${VAULT_DIR}"} ${VAULT_KEY_PATH+"VAULT_KEY_PATH=${VAULT_KEY_PATH}"} \
		${VM_ROOT+"VM_ROOT=${VM_ROOT}"} ${WINDOWS_HOST_IP+"WINDOWS_HOST_IP=${WINDOWS_HOST_IP}"} ${WINDOWS_HOST_USER+"WINDOWS_HOST_USER=${WINDOWS_HOST_USER}"} ${WINDOWS_IP+"WINDOWS_IP=${WINDOWS_IP}"} \
		${WINDOWS_USER+"WINDOWS_USER=${WINDOWS_USER}"} ${WINDOWS_VM_NAME+"WINDOWS_VM_NAME=${WINDOWS_VM_NAME}"} ${WORKSPACE_DIR+"WORKSPACE_DIR=${WORKSPACE_DIR}"} ${XDG_CACHE_HOME+"XDG_CACHE_HOME=${XDG_CACHE_HOME}"} \
		${XDG_STATE_HOME+"XDG_STATE_HOME=${XDG_STATE_HOME}"} \
		"${_BHYVE_PY:-python3}" -B -m _hyp.cli "$@"
}

_bhyve_ensure_hyp() {
	command -v _hyp_py > "/dev/null" 2>&1 && return 0
	command -v _shell_load_hypervisor > "/dev/null" 2>&1 && _shell_load_hypervisor 2> "/dev/null" || true
}

_bhyve_py() {
	_bhyve_ensure_hyp
	if command -v _hyp_py > "/dev/null" 2>&1; then
		_hyp_py "$@"
		return $?
	fi
	_bhyve_ensure_python3 || return 1
	_bhyve_py_raw "$@"
}

_bhyve_py_eval() {
	_bhyve_ensure_hyp
	if command -v _hyp_py_eval > "/dev/null" 2>&1; then
		_hyp_py_eval "$@"
		return $?
	fi
	_bhyve_ensure_python3 || return 1
	local _bpy_out="" _bpy_rc=0
	_bpy_out="$(_bhyve_py_raw "$@" 2>&1)" || _bpy_rc=$?
	if [ "${_bpy_rc}" -ne 0 ]; then
		[ -n "${_bpy_out}" ] && _bhyve_err "${_bpy_out}"
		return "${_bpy_rc}"
	fi
	eval "${_bpy_out}"
}

_bhyve_ssh_ready() {
	local _user="$1" _ip="$2" _probe=""
	command -v nc > "/dev/null" 2>&1 && nc -z -w 1 "${_ip}" 22 > "/dev/null" 2>&1 || return 1
	_probe="$(ssh -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=accept-new "${_user}@${_ip}" true 2>&1 || true)"
	case "${_probe}" in
		*nologin*|*"booting up"*) return 1 ;;
		*) return 0 ;;
	esac
}

_bhyve_resolve_target() {
	local _pre="${1:-}"
	_bhyve_explicit=0
	if [ -n "${_pre}" ] || [ -n "${BHYVE_LINUX_VM:-}" ] || [ -n "${LINUX_VM_NAME:-}" ]; then
		_bhyve_explicit=1
	fi
	_bhyve_ensure_hyp
	_bhyve_vm="${_pre:-${BHYVE_LINUX_VM:-${LINUX_VM_NAME:-debian}}}"
	if [ -z "${_pre}" ] && [ -z "${BHYVE_LINUX_VM:-}" ] && [ -z "${LINUX_VM_NAME:-}" ] && command -v _hyp_vm_pick_target > "/dev/null" 2>&1; then
		local _hyp_picked_vm="" _hyp_vm_was_picked=0
		_hyp_vm_pick_target "freebsd" "lx" "${_bhyve_vm}" "Qual VM Linux usar?" || return 1
		_bhyve_vm="${_hyp_picked_vm}"
	fi
	if [ -n "${_bhyve_user_override:-}" ]; then
		_bhyve_user="${_bhyve_user_override}"
	else
		_bhyve_user="${BHYVE_LINUX_USER:-${LINUX_HOST_USER:-}}"
		if [ -z "${_bhyve_user}" ]; then
			if command -v _hyp_resolve_vm_user > "/dev/null" 2>&1; then
				_bhyve_user="$(_hyp_resolve_vm_user lx "${_bhyve_vm}")"
			else
				_bhyve_user="debian"
			fi
		fi
	fi
	_bhyve_ip="${BHYVE_LINUX_IP:-${LINUX_HOST_IP:-}}"
	if [ -z "${_bhyve_ip}" ] && command -v _hyp_resolve_vm_ip > "/dev/null" 2>&1; then
		_bhyve_ip="$(_hyp_resolve_vm_ip lx "${_bhyve_vm}")"
	fi
}

_bhyve_is_running() {
	local _vm="$1"
	_bhyve_ensure_hyp
	if command -v _hyp_bhyve_is_active > "/dev/null" 2>&1; then
		_hyp_bhyve_is_active "${_vm}"
		return $?
	fi
	[ -e "/dev/vmm/${_vm}" ] || pgrep -f "bhyve.*${_vm}" > "/dev/null" 2>&1
}

_bhyve_ensure_linux() {
	if command -v _is_bare_metal > "/dev/null" 2>&1 && ! _is_bare_metal; then
		_bhyve_err "Gerenciamento de VM Bhyve bloqueado: ambiente '$(_detect_virt_env)' detectado (requer host bare-metal)."
		return 1
	fi
	local _bhyve_vm="${1}" _bhyve_ip="${2}" _bhyve_user="${3}"
	local _wait_count=0 _hyp_resolved_vm=""
	_bhyve_resolved_vm="${_bhyve_vm}"

	if ! _bhyve_is_running "${_bhyve_vm}"; then
		if command -v _hyp_vm_require_or_prompt > "/dev/null" 2>&1; then
			_hyp_vm_require_or_prompt "freebsd" "lx" "Linux" "${_bhyve_vm}" "${_bhyve_explicit:-0}" || return 1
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
		if ! _bhyve_is_running "${_bhyve_vm}"; then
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
	elif _bhyve_ssh_ready "${_bhyve_user}" "${_bhyve_ip}"; then
		return 0
	fi

	while [ "${_wait_count}" -lt 30 ]; do
		_bhyve_ssh_ready "${_bhyve_user}" "${_bhyve_ip}" && return 0
		sleep 1
		_wait_count=$(( _wait_count + 1 ))
	done

	_bhyve_err "Timeout aguardando SSH da VM '${_bhyve_vm}' em ${_bhyve_ip}."
	return 1
}

_bhyve_quote_args() {
	_bhyve_quoted_args=""
	[ "$#" -gt 0 ] || return 0
	_bhyve_quoted_args="$(_bhyve_py defaults shell-quote -- "$@")"
}

_bhyve_ssh_prepare() {
	_bhyve_resolve_target "${_bhyve_vm_pre:-}" || return 1

	local _bhyve_resolved_vm=""
	_bhyve_ensure_linux "${_bhyve_vm}" "${_bhyve_ip}" "${_bhyve_user}" || return 1
	if [ -n "${_bhyve_resolved_vm}" ] && [ "${_bhyve_resolved_vm}" != "${_bhyve_vm}" ]; then
		_bhyve_vm="${_bhyve_resolved_vm}"
		if [ -n "${_bhyve_user_override:-}" ]; then
			_bhyve_user="${_bhyve_user_override}"
		else
			command -v _hyp_resolve_vm_user > "/dev/null" 2>&1 && _bhyve_user="${BHYVE_LINUX_USER:-${LINUX_HOST_USER:-$(_hyp_resolve_vm_user lx "${_bhyve_vm}")}}"
		fi
	fi
	if command -v _hyp_resolve_vm_ip > "/dev/null" 2>&1; then
		_bhyve_ip="${BHYVE_LINUX_IP:-${LINUX_HOST_IP:-$(_hyp_resolve_vm_ip lx "${_bhyve_vm}")}}"
	fi

	local _is_tty=0 _is_raw=0
	[ -t 0 ] && [ -t 1 ] && _is_tty=1
	command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty && _is_raw=1
	_bhyve_py_eval defaults bhyve-ssh-env -- "${PWD}" "${_bhyve_skip_pwd:-0}" "${_is_tty}" "${_is_raw}" || return 1
}

_bhyve_cleanup_vars() {
	unset -v _bhyve_ip _bhyve_user _bhyve_user_override _bhyve_vm _bhyve_explicit _bhyve_target_dir _bhyve_tty \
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
	_bhyve_user_override=""
	local _bhyve_vm_pre="" _bhyve_do_start=0
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--start|-s|start|up)
				_bhyve_do_start=1
				shift 1
				;;
			-|--login)
				_bhyve_skip_pwd=1
				shift 1
				;;
			--root)
				_bhyve_user_override="root"
				shift 1
				;;
			-u|--user)
				if [ "$#" -lt 2 ] || [ -z "${2:-}" ]; then
					_bhyve_err "Flag '$1' exige o nome do usuário."
					_bhyve_cleanup_vars
					return 1
				fi
				_bhyve_user_override="$2"
				shift 2
				;;
			--user=*)
				_bhyve_user_override="${1#--user=}"
				if [ -z "${_bhyve_user_override}" ]; then
					_bhyve_err "Flag '--user=' exige o nome do usuário."
					_bhyve_cleanup_vars
					return 1
				fi
				shift 1
				;;
			--)
				shift 1
				break
				;;
			*)
				break
				;;
		esac
	done
	if [ "${_bhyve_do_start}" -eq 1 ]; then
		_bhyve_resolve_target "" || { _bhyve_cleanup_vars; return 1; }
		local _start_vm="${_bhyve_vm}" _bhyve_resolved_vm=""
		_bhyve_ensure_linux "${_bhyve_vm}" "${_bhyve_ip}" "${_bhyve_user}" || { _bhyve_cleanup_vars; return 1; }
		[ -n "${_bhyve_resolved_vm}" ] && _start_vm="${_bhyve_resolved_vm}"
		_bhyve_vm_pre="${_start_vm}"
		if [ "$#" -eq 0 ]; then
			if command -v _ui_ok > "/dev/null" 2>&1; then
				_ui_ok "VM ${_start_vm} iniciada e pronta para conexões!"
			fi
			_bhyve_cleanup_vars
			return 0
		fi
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
