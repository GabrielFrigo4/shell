# ----------------------------------------------------------------
# Library: Hypervisor & Container Common Transport Helpers
# ----------------------------------------------------------------

### ================================
### HELPERS DE AMBIENTE E GUARDA
### ================================
_hyp_get_os() {
	if command -v _detect_os > "/dev/null" 2>&1; then
		_detect_os
	else
		case "$(uname -s 2> "/dev/null" || echo unknown)" in
			Linux*)                        echo "linux" ;;
			FreeBSD*)                      echo "freebsd" ;;
			OpenBSD*)                      echo "openbsd" ;;
			NetBSD*)                       echo "netbsd" ;;
			Darwin*)                       echo "macos" ;;
			SunOS*)                        echo "illumos" ;;
			MINGW*|MSYS*|CYGWIN*|*_NT*)    echo "windows" ;;
			*)                             echo "unknown" ;;
		esac
	fi
}

_hyp_get_virt_env() {
	if [ -n "${SHELL_VIRT_ENV_OVERRIDE:-}" ]; then
		printf '%s\n' "${SHELL_VIRT_ENV_OVERRIDE}"
	elif command -v _detect_virt_env > "/dev/null" 2>&1; then
		_detect_virt_env
	else
		printf '%s\n' "bare-metal"
	fi
}

_hyp_require_bare_metal() {
	local _cmd_name="${1:-vm}"
	local _virt_env="$(_hyp_get_virt_env)"
	if [ "${_virt_env}" != "bare-metal" ]; then
		_ui_err "Operação '${_cmd_name}' bloqueada: ambiente '${_virt_env}' detectado (gerenciamento de VMs exige host bare-metal)."
		return 1
	fi
	return 0
}

_hyp_require_not_container() {
	local _cmd_name="${1:-container}"
	local _virt_env="$(_hyp_get_virt_env)"
	if [ "${_virt_env}" = "container" ]; then
		_ui_err "Operação '${_cmd_name}' bloqueada dentro de container."
		return 1
	fi
	return 0
}

_hyp_find_setup_vm_tool() {
	local _script_name="$1"
	local _ws_root="${WORKSPACE_DIR:-${HOME}/Workspace}"
	local _cand=""
	for _cand in \
		"${SETUP_DIR:-}/common/vm/${_script_name}" \
		"${HOME}/.local/share/setup/common/vm/${_script_name}" \
		"${_ws_root}/Environment/Setup/common/vm/${_script_name}" \
		"${HOME}/Workspace/Environment/Setup/common/vm/${_script_name}" \
		"/usr/local/share/setup/common/vm/${_script_name}" \
		"${HOME}/.config/setup/common/vm/${_script_name}" \
		"${HOME}/.setup/common/vm/${_script_name}"; do
		if [ -n "${_cand}" ] && [ -f "${_cand}" ]; then
			printf '%s\n' "${_cand}"
			return 0
		fi
	done
	return 1
}

_hyp_find_pwsh() {
	local _exe=""
	for _exe in pwsh.exe powershell.exe pwsh powershell; do
		if command -v "${_exe}" > "/dev/null" 2>&1; then
			printf '%s\n' "${_exe}"
			return 0
		fi
	done
	return 1
}

_hyp_default_vm_name() {
	case "$1" in
		lx) printf '%s\n' "${LINUX_VM_NAME:-debian}" ;;
		fb) printf '%s\n' "${FREEBSD_VM_NAME:-FreeBSD}" ;;
		ob) printf '%s\n' "${OPENBSD_VM_NAME:-OpenBSD}" ;;
		nb) printf '%s\n' "${NETBSD_VM_NAME:-NetBSD}" ;;
		*)  printf '%s\n' "$1" ;;
	esac
}

_hyp_default_vm_user() {
	case "$1" in
		lx) printf '%s\n' "${LINUX_HOST_USER:-${USER:-debian}}" ;;
		fb) printf '%s\n' "${FREEBSD_HOST_USER:-${FREEBSD_USER:-freebsd}}" ;;
		ob) printf '%s\n' "${OPENBSD_HOST_USER:-${OPENBSD_USER:-openbsd}}" ;;
		nb) printf '%s\n' "${NETBSD_HOST_USER:-${NETBSD_USER:-netbsd}}" ;;
		*)  printf '%s\n' "${USER:-root}" ;;
	esac
}

_hyp_default_vm_ip() {
	local _guest_id="$1"
	local _host_os="$(_hyp_get_os)"
	case "${_guest_id}" in
		lx)
			if [ -n "${LINUX_HOST_IP:-}" ]; then printf '%s\n' "${LINUX_HOST_IP}"
			elif [ "${_host_os}" = "freebsd" ]; then printf '%s\n' "192.168.8.2"
			elif [ "${_host_os}" = "macos" ] || [ "${_host_os}" = "netbsd" ]; then printf '%s\n' "127.0.0.1"
			fi
			;;
		fb)
			if [ -n "${FREEBSD_HOST_IP:-${FREEBSD_IP:-}}" ]; then printf '%s\n' "${FREEBSD_HOST_IP:-${FREEBSD_IP:-}}"
			elif [ "${_host_os}" = "freebsd" ]; then printf '%s\n' "192.168.8.3"
			elif [ "${_host_os}" = "macos" ] || [ "${_host_os}" = "netbsd" ]; then printf '%s\n' "127.0.0.1"
			fi
			;;
		ob)
			if [ -n "${OPENBSD_HOST_IP:-${OPENBSD_IP:-}}" ]; then printf '%s\n' "${OPENBSD_HOST_IP:-${OPENBSD_IP:-}}"
			elif [ "${_host_os}" = "freebsd" ]; then printf '%s\n' "192.168.8.4"
			elif [ "${_host_os}" = "macos" ] || [ "${_host_os}" = "netbsd" ]; then printf '%s\n' "127.0.0.1"
			fi
			;;
		nb)
			if [ -n "${NETBSD_HOST_IP:-${NETBSD_IP:-}}" ]; then printf '%s\n' "${NETBSD_HOST_IP:-${NETBSD_IP:-}}"
			elif [ "${_host_os}" = "freebsd" ]; then printf '%s\n' "192.168.8.5"
			elif [ "${_host_os}" = "macos" ] || [ "${_host_os}" = "netbsd" ]; then printf '%s\n' "127.0.0.1"
			fi
			;;
	esac
}

### ================================
### HELPERS DE TRANSPORTE SSH
### ================================
_hyp_virsh_cmd() {
	local _uri="${LIBVIRT_DEFAULT_URI:-qemu:///system}"
	if virsh -c "${_uri}" list > "/dev/null" 2>&1; then
		virsh -c "${_uri}" "$@"
	elif virsh list > "/dev/null" 2>&1; then
		virsh "$@"
	elif command -v _as_root > "/dev/null" 2>&1; then
		_as_root virsh -c "${_uri}" "$@"
	else
		sudo virsh -c "${_uri}" "$@"
	fi
}

_hyp_resolve_kvm_ip() {
	local _vm_name="$1"
	local _fallback_ip="$2"
	local _detected_ip=""
	_detected_ip="$(_hyp_virsh_cmd domifaddr "${_vm_name}" 2> "/dev/null" | awk '$3 == "ipv4" {print $4}' | cut -d'/' -f1 | head -n 1 || true)"
	if [ -n "${_detected_ip}" ]; then
		echo "${_detected_ip}"
	else
		echo "${_fallback_ip}"
	fi
}

_hyp_bhyve_cd_prefix() {
	[ -n "${HOME:-}" ] || return 0
	local _hyp_home="${HOME%/}"
	case "${PWD}" in
		"${_hyp_home}"|"${_hyp_home}/"*) ;;
		*) return 0 ;;
	esac
	local _escaped_pwd="${PWD}"
	case "${_escaped_pwd}" in
		*"'"*)
			_escaped_pwd="$(printf '%s' "${_escaped_pwd}" | sed "s/'/'\\\\''/g")"
			;;
	esac
	printf "cd -- '%s' 2> \"/dev/null\" || true; " "${_escaped_pwd}"
}

_hyp_ssh_connect() {
	[ -n "${ZSH_VERSION:-}" ] && setopt LOCAL_OPTIONS SH_WORD_SPLIT 2> "/dev/null" || true
	local _user="$1"
	local _host="$2"
	[ "$#" -ge 2 ] && shift 2

	local _ssh_port="${_hyp_ssh_port:-22}"
	local _tty=""
	[ -t 0 ] && [ -t 1 ] && _tty="-t"

	local _host_os_name="$(_hyp_get_os)"
	[ "${_host_os_name}" = "unknown" ] && _host_os_name="$(uname -s 2> "/dev/null" || echo "unix")"

	local _tty_env="export HOST_OS=\"${_host_os_name}\"; "
	local _ssh_opts="-p ${_ssh_port} -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new -o SendEnv=HOST_OS -o SetEnv=HOST_OS=${_host_os_name}"
	local _is_raw=0
	case "${RAW_TTY:-}${LC_RAW_TTY:-}${UNIVERSAL_RAW_TTY:-}" in
		*1*|*true*|*yes*) _is_raw=1 ;;
	esac
	if [ "${_is_raw}" -eq 1 ] || { command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty; }; then
		local _raw_term="xterm"
		[ "${TERM:-}" = "linux" ] && _raw_term="linux"
		_tty_env="${_tty_env}export RAW_TTY=1 LC_RAW_TTY=1 UNIVERSAL_RAW_TTY=1; unset COLORTERM; export TERM=${_raw_term}; "
		_ssh_opts="${_ssh_opts} -o SendEnv=LC_RAW_TTY -o SetEnv=LC_RAW_TTY=1"
	fi

	local _skip_pwd=0
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-|--login) _skip_pwd=1; [ "$#" -ge 1 ] && shift 1 ;;
		esac
	fi

	local _cd_prefix=""
	if [ "${_skip_pwd}" -eq 1 ]; then
		_cd_prefix="cd ~ 2> \"/dev/null\" || true; "
	elif [ "${_hyp_bhyve_sync_pwd:-0}" = "1" ]; then
		_cd_prefix="$(_hyp_bhyve_cd_prefix)"
	fi

	if [ "$#" -gt 0 ]; then
		# shellcheck disable=SC2086
		ssh ${_ssh_opts} ${_tty} "${_user}@${_host}" "${_tty_env}${_cd_prefix}$*"
	else
		# shellcheck disable=SC2086
		ssh ${_ssh_opts} -t "${_user}@${_host}" "${_tty_env}${_cd_prefix}exec \${SHELL:-sh} -l"
	fi
}

### ================================
### HELPERS DE BOOT SOB DEMANDA
### ================================
_hyp_bhyve_ensure_up() {
	local _label="$1"
	local _vm_name="$2"
	local _vm_ip="$3"
	local _vm_user="${4:-${LINUX_HOST_USER:-${USER:-debian}}}"
	local _probe _is_running _wait_count

	[ -z "${_vm_ip}" ] && return 1

	if command -v nc > "/dev/null" 2>&1; then
		if nc -z -w 1 "${_vm_ip}" 22 > "/dev/null" 2>&1; then
			_probe="$(ssh -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=accept-new "${_vm_user}@${_vm_ip}" true 2>&1 || true)"
			case "${_probe}" in
				*nologin*|*"booting up"*) ;;
				*) return 0 ;;
			esac
		fi
	fi

	_is_running=0
	if command -v vm > "/dev/null" 2>&1; then
		if command -v _as_root > "/dev/null" 2>&1; then
			_as_root vm list 2> "/dev/null" | awk -v v="${_vm_name}" '$1 == v {print $0}' | grep -qi "Running" && _is_running=1
		else
			vm list 2> "/dev/null" | awk -v v="${_vm_name}" '$1 == v {print $0}' | grep -qi "Running" && _is_running=1
		fi
	fi
	if [ "${_is_running}" -eq 0 ] && pgrep -f "bhyve.*${_vm_name}" > "/dev/null" 2>&1; then
		_is_running=1
	fi

	if [ "${_is_running}" -eq 0 ]; then
		_ui_step "Iniciando VM ${_label} no Bhyve (${_vm_name}) sob demanda..."
		if command -v _as_root > "/dev/null" 2>&1; then
			_as_root vm start "${_vm_name}" > "/dev/null" 2>&1 || true
		else
			sudo vm start "${_vm_name}" > "/dev/null" 2>&1 || true
		fi
	fi

	_wait_count=0
	while [ "${_wait_count}" -lt 30 ]; do
		if command -v nc > "/dev/null" 2>&1; then
			if nc -z -w 1 "${_vm_ip}" 22 > "/dev/null" 2>&1; then
				_probe="$(ssh -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=accept-new "${_vm_user}@${_vm_ip}" true 2>&1 || true)"
				case "${_probe}" in
					*nologin*|*"booting up"*) ;;
					*) return 0 ;;
				esac
			fi
		fi
		sleep 1
		_wait_count=$(( _wait_count + 1 ))
	done
}

_hyp_kvm_ensure_up() {
	local _label="$1"
	local _vm_name="$2"
	local _vm_ip="$3"
	local _target_ip _wait_count

	_target_ip="$(_hyp_resolve_kvm_ip "${_vm_name}" "${_vm_ip}")"
	if [ -n "${_target_ip}" ] && command -v nc > "/dev/null" 2>&1; then
		if nc -z -w 1 "${_target_ip}" 22 > "/dev/null" 2>&1; then
			return 0
		fi
	fi

	if ! _hyp_virsh_cmd domstate "${_vm_name}" 2> "/dev/null" | grep -qi "running"; then
		_ui_step "Iniciando VM ${_label} no KVM (${_vm_name}) sob demanda..."
		_hyp_virsh_cmd start "${_vm_name}" > "/dev/null" 2>&1 || true
	fi

	_wait_count=0
	while [ "${_wait_count}" -lt 20 ]; do
		_target_ip="$(_hyp_resolve_kvm_ip "${_vm_name}" "${_vm_ip}")"
		if [ -n "${_target_ip}" ] && command -v nc > "/dev/null" 2>&1; then
			if nc -z -w 1 "${_target_ip}" 22 > "/dev/null" 2>&1; then
				return 0
			fi
		fi
		sleep 1
		_wait_count=$(( _wait_count + 1 ))
	done
}

_hyp_bastille_ensure_up() {
	local _jail="$1"
	if command -v jls > "/dev/null" 2>&1; then
		jls -j "${_jail}" > "/dev/null" 2>&1 && return 0
	fi
	_ui_step "Iniciando Jail FreeBSD (${_jail}) sob demanda..."
	_as_root bastille start "${_jail}" > "/dev/null" 2>&1 || true
}

_hyp_incus_ensure_up() {
	local _ct="$1"
	if incus info "${_ct}" 2> "/dev/null" | grep -qi "^Status:[[:space:]]*Running"; then
		return 0
	fi
	_ui_step "Iniciando container Linux Incus (${_ct}) sob demanda..."
	incus start "${_ct}" > "/dev/null" 2>&1 || true
}

_hyp_incus_login_shell() {
	local _ct="$1"
	incus exec "${_ct}" -- /usr/bin/env sh -c 's="$(command -v zsh 2> "/dev/null" || command -v bash 2> "/dev/null" || command -v sh 2> "/dev/null" || echo sh)"; exec "${s}" -l'
}

### ================================
### DETECCAO E CRIACAO INTERATIVA
### ================================
_hyp_vm_exists() {
	local _host_os="$1"
	local _vm_name="$2"
	local _guest_id="${3:-}"
	local _d="" _ps_exe="" _ps_script="" _win_script=""

	case "${_host_os}" in
		freebsd)
			[ -f "/zroot/vm/${_vm_name}/${_vm_name}.conf" ] && return 0
			if command -v vm > "/dev/null" 2>&1; then
				if (_as_root vm list 2> "/dev/null" || vm list 2> "/dev/null") | awk -v v="${_vm_name}" 'NR>1 && $1==v { ok=1 } END { exit !ok }'; then
					return 0
				fi
			fi
			return 1
			;;
		linux)
			command -v virsh > "/dev/null" 2>&1 && _hyp_virsh_cmd dominfo "${_vm_name}" > "/dev/null" 2>&1
			;;
		macos|netbsd)
			_d="${XDG_DATA_HOME:-${HOME}/.local/share}/vms/${_vm_name}"
			[ -f "${_d}/disk0.qcow2" ] || [ -f "${_d}/disk0.raw" ]
			;;
		openbsd)
			if command -v vmctl > "/dev/null" 2>&1 && _as_root vmctl status "${_vm_name}" > "/dev/null" 2>&1; then
				return 0
			fi
			grep -q "^vm \"${_vm_name}\"" /etc/vm.conf 2> "/dev/null"
			;;
		windows)
			_ps_exe="$(_hyp_find_pwsh || true)"
			_ps_script="$(_hyp_find_setup_vm_tool "backend-hyperv.ps1" || true)"
			[ -n "${_ps_exe}" ] && [ -n "${_ps_script}" ] || return 1
			_win_script="${_ps_script}"
			command -v cygpath > "/dev/null" 2>&1 && _win_script="$(cygpath -w "${_ps_script}" 2> "/dev/null" || echo "${_ps_script}")"
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" status "${_vm_name}" > "/dev/null" 2>&1
			;;
		*)
			return 1
			;;
	esac
}

_hyp_vm_require_or_prompt() {
	local _host_os="$1"
	local _guest_id="$2"
	local _label="$3"
	local _vm_name="$4"
	local _ans=""

	if _hyp_vm_exists "${_host_os}" "${_vm_name}" "${_guest_id}"; then
		return 0
	fi

	_ui_warn "VM ${_label} ('${_vm_name}') ainda não existe neste host."
	if { [ -t 0 ] && [ -t 1 ]; } || [ "${HYP_FORCE_INTERACTIVE:-0}" = "1" ]; then
		printf "Deseja criar e provisionar '%s' (%s) agora? [s/N]: " "${_vm_name}" "${_guest_id}"
		read -r _ans || _ans="n"
		case "${_ans}" in
			s|S|y|Y)
				_hyp_vm_run_create "${_guest_id}" --name "${_vm_name}"
				return $?
				;;
		esac
		_ui_info "Execute '${_guest_id} create' quando quiser criar esta VM."
		return 1
	fi

	_ui_info "Execute '${_guest_id} create' para criar e provisionar esta VM."
	return 1
}

_hyp_vm_require_existing() {
	local _host_os="$1"
	local _guest_id="$2"
	local _label="$3"
	local _vm_name="$4"

	if _hyp_vm_exists "${_host_os}" "${_vm_name}" "${_guest_id}"; then
		return 0
	fi

	_ui_warn "VM ${_label} ('${_vm_name}') não existe neste host (nada a fazer)."
	_ui_info "Execute '${_guest_id} create' para criar esta VM."
	return 1
}
