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
	local _win_home=""
	if [ -n "${USERPROFILE:-}" ]; then
		command -v cygpath > "/dev/null" 2>&1 && _win_home="$(cygpath -u "${USERPROFILE}" 2> "/dev/null" || true)"
	fi
	for _cand in \
		"${SETUP_DIR:-}/common/vm/${_script_name}" \
		"${HOME}/.local/share/setup/common/vm/${_script_name}" \
		"${_win_home:+${_win_home}/.local/share/setup/common/vm/${_script_name}}" \
		"${_ws_root}/Environment/Setup/common/vm/${_script_name}" \
		"${HOME}/Workspace/Environment/Setup/common/vm/${_script_name}" \
		"${_win_home:+${_win_home}/Workspace/Environment/Setup/common/vm/${_script_name}}" \
		"/usr/local/share/setup/common/vm/${_script_name}" \
		"${HOME}/.config/setup/common/vm/${_script_name}" \
		"${HOME}/.setup/common/vm/${_script_name}"; do
		if [ -n "${_cand}" ] && [ -f "${_cand}" ]; then
			printf '%s\n' "${_cand}"
			return 0
		fi
	done
	if [ "${HYP_NO_AUTO_CLONE:-0}" != "1" ] && command -v git > "/dev/null" 2>&1; then
		local _auto_setup="${HOME}/.local/share/setup"
		if [ ! -d "${_auto_setup}/.git" ]; then
			mkdir -p "${HOME}/.local/share" 2> "/dev/null" || true
			git clone --depth 1 "https://github.com/GabrielFrigo4/setup.git" "${_auto_setup}" > "/dev/null" 2>&1 || true
		fi
		if [ -f "${_auto_setup}/common/vm/${_script_name}" ]; then
			printf '%s\n' "${_auto_setup}/common/vm/${_script_name}"
			return 0
		fi
	fi
	return 1
}

_hyp_find_pwsh() {
	local _exe="" _la=""
	for _exe in pwsh.exe pwsh; do
		if command -v "${_exe}" > "/dev/null" 2>&1; then
			printf '%s\n' "${_exe}"
			return 0
		fi
	done
	if [ -n "${LOCALAPPDATA:-}" ] && command -v cygpath > "/dev/null" 2>&1; then
		_la="$(cygpath -u "${LOCALAPPDATA}" 2> "/dev/null" || true)"
	fi
	for _exe in \
		"${_la:+${_la}/Microsoft/WindowsApps/pwsh.exe}" \
		"/c/Program Files/PowerShell/7/pwsh.exe" \
		"powershell.exe" \
		"/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe"; do
		[ -n "${_exe}" ] || continue
		if [ -x "${_exe}" ] || command -v "${_exe}" > "/dev/null" 2>&1; then
			printf '%s\n' "${_exe}"
			return 0
		fi
	done
	return 1
}

_hyp_default_vm_name() {
	case "$1" in
		lx) printf '%s\n' "${LINUX_VM_NAME:-debian}" ;;
		fb) printf '%s\n' "${FREEBSD_VM_NAME:-freebsd}" ;;
		ob) printf '%s\n' "${OPENBSD_VM_NAME:-openbsd}" ;;
		nb) printf '%s\n' "${NETBSD_VM_NAME:-netbsd}" ;;
		ix) printf '%s\n' "${ILLUMOS_VM_NAME:-omnios}" ;;
		wn) printf '%s\n' "${WINDOWS_VM_NAME:-windows}" ;;
		mx) printf '%s\n' "${MACOS_VM_NAME:-macos}" ;;
		ad) printf '%s\n' "${ANDROID_VM_NAME:-android}" ;;
		*)  printf '%s\n' "$1" ;;
	esac
}

_hyp_default_vm_user() {
	case "$1" in
		lx) printf '%s\n' "${LINUX_HOST_USER:-debian}" ;;
		fb) printf '%s\n' "${FREEBSD_HOST_USER:-${FREEBSD_USER:-freebsd}}" ;;
		ob) printf '%s\n' "${OPENBSD_HOST_USER:-${OPENBSD_USER:-openbsd}}" ;;
		nb) printf '%s\n' "${NETBSD_HOST_USER:-${NETBSD_USER:-netbsd}}" ;;
		ix) printf '%s\n' "${ILLUMOS_HOST_USER:-${OMNIOS_USER:-omnios}}" ;;
		wn) printf '%s\n' "${WINDOWS_HOST_USER:-${WINDOWS_USER:-gabrielf}}" ;;
		mx) printf '%s\n' "${MACOS_HOST_USER:-${MACOS_USER:-gabrielf}}" ;;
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
			elif [ "${_host_os}" = "freebsd" ] || [ "${_host_os}" = "illumos" ]; then printf '%s\n' "192.168.8.5"
			elif [ "${_host_os}" = "macos" ] || [ "${_host_os}" = "netbsd" ]; then printf '%s\n' "127.0.0.1"
			fi
			;;
		ix)
			if [ -n "${ILLUMOS_HOST_IP:-${OMNIOS_IP:-}}" ]; then printf '%s\n' "${ILLUMOS_HOST_IP:-${OMNIOS_IP:-}}"
			elif [ "${_host_os}" = "freebsd" ] || [ "${_host_os}" = "illumos" ]; then printf '%s\n' "192.168.8.6"
			elif [ "${_host_os}" = "macos" ] || [ "${_host_os}" = "netbsd" ]; then printf '%s\n' "127.0.0.1"
			fi
			;;
		wn)
			if [ -n "${WINDOWS_HOST_IP:-${WINDOWS_IP:-}}" ]; then printf '%s\n' "${WINDOWS_HOST_IP:-${WINDOWS_IP:-}}"
			elif [ "${_host_os}" = "freebsd" ] || [ "${_host_os}" = "illumos" ]; then printf '%s\n' "192.168.8.7"
			elif [ "${_host_os}" = "macos" ] || [ "${_host_os}" = "netbsd" ]; then printf '%s\n' "127.0.0.1"
			fi
			;;
		mx)
			if [ -n "${MACOS_HOST_IP:-${MACOS_IP:-}}" ]; then printf '%s\n' "${MACOS_HOST_IP:-${MACOS_IP:-}}"
			elif [ "${_host_os}" = "freebsd" ] || [ "${_host_os}" = "illumos" ]; then printf '%s\n' "192.168.8.8"
			elif [ "${_host_os}" = "macos" ] || [ "${_host_os}" = "netbsd" ]; then printf '%s\n' "127.0.0.1"
			fi
			;;
	esac
}

_hyp_vm_state_read() {
	local _st_name="$1"
	local _st_key="$2"
	local _st_file="${XDG_STATE_HOME:-${HOME}/.local/state}/shell/vms/${_st_name}.env"
	[ -f "${_st_file}" ] || return 0
	awk -F= -v k="${_st_key}" '$1 == k { sub(/^[^=]*=/, ""); print; exit }' "${_st_file}"
}

_hyp_resolve_vm_ip() {
	local _guest_id="$1"
	local _vm_name="${2:-}"
	local _saved_ip=""
	if [ -n "${_vm_name}" ]; then
		_saved_ip="$(_hyp_vm_state_read "${_vm_name}" "VM_IP")"
		if [ -n "${_saved_ip}" ]; then
			printf '%s\n' "${_saved_ip}"
			return 0
		fi
	fi
	_hyp_default_vm_ip "${_guest_id}"
}

_hyp_resolve_vm_user() {
	local _guest_id="$1"
	local _vm_name="${2:-}"
	local _saved_user=""
	if [ -n "${_vm_name}" ]; then
		_saved_user="$(_hyp_vm_state_read "${_vm_name}" "VM_USER")"
		if [ -n "${_saved_user}" ]; then
			printf '%s\n' "${_saved_user}"
			return 0
		fi
	fi
	if [ "${_guest_id}" = "lx" ] && [ "${_vm_name}" = "${ROCKY_VM_NAME:-rocky}" ]; then
		printf '%s\n' "${ROCKY_HOST_USER:-rocky}"
		return 0
	fi
	_hyp_default_vm_user "${_guest_id}"
}

_hyp_alloc_jail_ip() {
	local _target_name="${1:-}"
	local _used=" " _f="" _ip="" _oct=10 _cand=""
	[ -n "${ZSH_VERSION:-}" ] && eval 'setopt local_options nullglob'
	for _f in /usr/local/bastille/jails/*/jail.conf; do
		[ -f "${_f}" ] || continue
		_ip="$(awk -F= '/ip4\.addr/ { gsub(/[^0-9.]/, "", $2); print $2; exit }' "${_f}" 2> "/dev/null" || true)"
		[ -n "${_ip}" ] && _used="${_used}${_ip} "
	done
	for _f in /compat/linux-jails/*/.lxc-ip; do
		[ -f "${_f}" ] || continue
		_ip="$(cat "${_f}" 2> "/dev/null" || true)"
		case "${_ip}" in
			192.168.10.*) _used="${_used}${_ip} " ;;
		esac
	done
	if command -v jls > "/dev/null" 2>&1; then
		for _ip in $(jls ip4.addr 2> "/dev/null" || true); do
			case "${_ip}" in
				192.168.10.*) _used="${_used}${_ip} " ;;
			esac
		done
	fi
	if [ "${_target_name}" = "${FREEBSD_JAIL_NAME:-freebsd}" ]; then
		case "${_used}" in
			*" 192.168.10.10 "*) ;;
			*) printf '%s\n' "192.168.10.10"; return 0 ;;
		esac
	fi
	while [ "${_oct}" -le 250 ]; do
		_cand="192.168.10.${_oct}"
		case "${_used}" in
			*" ${_cand} "*) ;;
			*) printf '%s\n' "${_cand}"; return 0 ;;
		esac
		_oct=$(( _oct + 1 ))
	done
	printf '%s\n' "192.168.10.10"
}

### ================================
### HELPERS DE TRANSPORTE SSH
### ================================
_HYP_VIRSH_MODE=""
_HYP_VIRSH_URI=""

_hyp_virsh_cmd() {
	local _uri="${LIBVIRT_DEFAULT_URI:-qemu:///system}"
	if [ "${_HYP_VIRSH_URI}" != "${_uri}" ] || [ -z "${_HYP_VIRSH_MODE}" ]; then
		_HYP_VIRSH_URI="${_uri}"
		if [ "$(id -u)" -eq 0 ] || id -Gn 2> "/dev/null" | grep -qw libvirt; then
			_HYP_VIRSH_MODE="direct"
		elif command -v _as_root > "/dev/null" 2>&1; then
			_HYP_VIRSH_MODE="as_root"
		else
			_HYP_VIRSH_MODE="sudo"
		fi
	fi
	case "${_HYP_VIRSH_MODE}" in
		direct) LC_ALL=C virsh -c "${_uri}" "$@" ;;
		as_root) _as_root env LC_ALL=C virsh -c "${_uri}" "$@" ;;
		*) sudo env LC_ALL=C virsh -c "${_uri}" "$@" ;;
	esac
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
	local _ssh_opts="-x -p ${_ssh_port} -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new -o SendEnv=HOST_OS -o SetEnv=HOST_OS=${_host_os_name}"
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

	local _want_pwd="${_hyp_bhyve_sync_pwd:-0}"
	if [ "$#" -gt 0 ]; then
		case "$1" in
			--pwd|-C) _want_pwd=1; [ "$#" -ge 1 ] && shift 1 ;;
			-|--login) _want_pwd=0; [ "$#" -ge 1 ] && shift 1 ;;
		esac
	fi

	local _cd_prefix=""
	if [ "${_want_pwd}" = "1" ]; then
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
	local _vm_user="${4:-${LINUX_HOST_USER:-debian}}"
	local _probe _is_running _wait_count

	[ -z "${_vm_ip}" ] && return 1

	if command -v nc > "/dev/null" 2>&1; then
		if nc -z -w 1 "${_vm_ip}" 22 > "/dev/null" 2>&1; then
			if ssh -x -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=accept-new "${_vm_user}@${_vm_ip}" true > "/dev/null" 2>&1; then
				return 0
			fi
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
	while [ "${_wait_count}" -lt 90 ]; do
		if command -v nc > "/dev/null" 2>&1; then
			if nc -z -w 1 "${_vm_ip}" 22 > "/dev/null" 2>&1; then
				if ssh -x -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=accept-new "${_vm_user}@${_vm_ip}" true > "/dev/null" 2>&1; then
					return 0
				fi
			fi
		fi
		sleep 1
		_wait_count=$(( _wait_count + 1 ))
	done
	_ui_err "Timeout aguardando SSH em ${_vm_user}@${_vm_ip} (${_label})."
	return 1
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
	while [ "${_wait_count}" -lt 90 ]; do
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

_hyp_incus_net_compat() {
	local _br="${1:-incusbr0}"
	[ -d "/sys/class/net/${_br}" ] || return 0
	if command -v firewall-cmd > "/dev/null" 2>&1 && _as_root firewall-cmd --state > "/dev/null" 2>&1; then
		if [ "$(_as_root firewall-cmd --get-zone-of-interface="${_br}" 2> "/dev/null" || true)" != "trusted" ]; then
			_as_root firewall-cmd --zone=trusted --change-interface="${_br}" > "/dev/null" 2>&1 || true
			_as_root firewall-cmd --zone=trusted --change-interface="${_br}" --permanent > "/dev/null" 2>&1 || true
		fi
	fi
	if command -v iptables > "/dev/null" 2>&1 && _as_root iptables -n -L DOCKER-USER > "/dev/null" 2>&1; then
		_as_root iptables -C DOCKER-USER -i "${_br}" -j ACCEPT > "/dev/null" 2>&1 \
			|| _as_root iptables -I DOCKER-USER -i "${_br}" -j ACCEPT > "/dev/null" 2>&1 || true
		_as_root iptables -C DOCKER-USER -o "${_br}" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT > "/dev/null" 2>&1 \
			|| _as_root iptables -I DOCKER-USER -o "${_br}" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT > "/dev/null" 2>&1 || true
	fi
}

_hyp_incus_ensure_up() {
	local _ct="$1"
	if LC_ALL=C incus info "${_ct}" 2> "/dev/null" | grep -qi "^Status:[[:space:]]*Running"; then
		return 0
	fi
	_hyp_incus_net_compat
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
		illumos)
			if command -v zadm > "/dev/null" 2>&1; then
				_as_root zadm list 2> "/dev/null" | awk -v v="${_vm_name}" 'NR>1 && $1==v && $3=="bhyve" { ok=1 } END { exit !ok }' && return 0
			elif command -v zoneadm > "/dev/null" 2>&1; then
				zoneadm list -cp 2> "/dev/null" | awk -F: -v v="${_vm_name}" '$2==v && $6=="bhyve" { ok=1 } END { exit !ok }' && return 0
			fi
			return 1
			;;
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
			if [ "${_host_os}" = "macos" ] && [ "${_guest_id}" = "mx" ]; then
				if command -v lume > "/dev/null" 2>&1; then
					lume get "${_vm_name}" > "/dev/null" 2>&1
				elif command -v tart > "/dev/null" 2>&1; then
					tart get "${_vm_name}" > "/dev/null" 2>&1
				else
					return 1
				fi
			else
				_d="${XDG_DATA_HOME:-${HOME}/.local/share}/vms/${_vm_name}"
				[ -f "${_d}/disk0.qcow2" ] || [ -f "${_d}/disk0.raw" ]
			fi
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

_hyp_is_interactive() {
	_ui_is_interactive
}

_hyp_cpu_flags() {
	if [ -n "${HYP_CPU_FLAGS_OVERRIDE+x}" ]; then
		printf '%s\n' "${HYP_CPU_FLAGS_OVERRIDE}"
		return 0
	fi
	if [ -r "/proc/cpuinfo" ]; then
		awk -F: '/^flags[[:space:]]*:/ { print tolower($2); exit }' "/proc/cpuinfo" 2> "/dev/null" || true
		return 0
	fi
	case "$(uname -s 2> "/dev/null" || true)" in
		Darwin*) sysctl -n machdep.cpu.features machdep.cpu.leaf7_features 2> "/dev/null" | tr '[:upper:]' '[:lower:]' || true ;;
		FreeBSD*|OpenBSD*) { dmesg 2> "/dev/null" || cat "/var/run/dmesg.boot" 2> "/dev/null" || true; } | awk '/^cpu0:/ { s = s " " tolower($0) } /Features/ { split($0, a, /[<>]/); if (a[2] != "") s = s " " tolower(a[2]) } END { print s }' ;;
		SunOS*) isainfo -v 2> "/dev/null" | tr '[:upper:]' '[:lower:]' || true ;;
		NetBSD*) cpuctl identify 0 2> "/dev/null" | awk -F'[<>]' '/features/ { s = s " " tolower($2) } END { print s }' || true ;;
	esac
}

_hyp_cpu_supports_x86_64_v3() {
	local _c_arch="${HYP_CPU_ARCH_OVERRIDE:-$(uname -m 2> "/dev/null" || true)}"
	case "${_c_arch}" in
		x86_64|amd64) ;;
		*) return 0 ;;
	esac
	local _c_flags="" _c_pad="" _c_req=""
	_c_flags="$(_hyp_cpu_flags | tr ',\n\t' '   ')"
	case "${_c_flags}" in
		*[[:graph:]]*) ;;
		*) return 0 ;;
	esac
	_c_pad=" ${_c_flags} "
	for _c_req in avx2 bmi1 bmi2 fma movbe f16c; do
		case "${_c_pad}" in
			*" ${_c_req} "*) ;;
			*) return 1 ;;
		esac
	done
	return 0
}

_hyp_warn_x86_64_v3() {
	_hyp_cpu_supports_x86_64_v3 && return 0
	_ui_warn "CPU x86_64 deste host não anuncia suporte x86-64-v3 (AVX2/BMI1/BMI2/FMA/MOVBE/F16C); a release mais recente de '${1:-guest}' pode falhar aqui (SIGILL/boot). Defina uma imagem compatível (${2:---version}) ou prefira Debian/Alpine."
	return 0
}


_hyp_pick_from_list() {
	local _kind="$1" _cmd="$2" _prompt_label="$3" _list="$4" _default_name="$5"
	local _clean="" _n=0 _opts="" _csv="" _pick="" _match=""
	_hyp_picked_item="${_default_name}"
	_hyp_picked_count=0
	_hyp_was_picked=0
	_clean="$(printf '%s\n' "${_list}" | awk 'NF && !seen[$0]++')"
	[ -n "${_clean}" ] || return 0
	_n="$(printf '%s\n' "${_clean}" | awk 'END { print NR }')"
	_hyp_picked_count="${_n}"
	if [ "${_n}" -eq 1 ]; then
		_hyp_picked_item="${_clean}"
		return 0
	fi
	if ! _hyp_is_interactive; then
		_csv="$(printf '%s\n' "${_clean}" | awk '{ s = (NR == 1 ? $0 : s ", " $0) } END { print s }')"
		_ui_err "Múltiplas instâncias (${_kind} / ${_cmd}) disponíveis: ${_csv}. Especifique com '${_cmd} -n <nome>'."
		return 1
	fi
	_opts="$(printf '%s\n' "${_clean}" | awk '{ s = (NR == 1 ? NR ":" $0 : s " " NR ":" $0) } END { print s }')"
	local _nl="
"
	_ui_prompt _pick "${_kind} (${_cmd}) disponíveis:${_nl}${_prompt_label} [${_opts}]: " "" || _pick=""
	if [ -z "${_pick}" ]; then
		_ui_err "Seleção vazia; operação cancelada. Use '${_cmd} -n <nome>' para escolher diretamente."
		return 1
	fi
	_match="$(printf '%s\n' "${_clean}" | _HYP_P="${_pick}" awk 'BEGIN { p = ENVIRON["_HYP_P"] } $0 == p || (p ~ /^[0-9]+$/ && NR == p + 0) { print $0; exit }')"
	if [ -z "${_match}" ]; then
		_ui_err "Seleção inválida: '${_pick}'."
		return 1
	fi
	_hyp_picked_item="${_match}"
	_hyp_was_picked=1
	return 0
}

_hyp_vm_require_or_prompt() {
	local _host_os="$1"
	local _guest_id="$2"
	local _label="$3"
	local _vm_name="$4"
	_hyp_resolved_vm="${_vm_name}"

	if _hyp_vm_exists "${_host_os}" "${_vm_name}" "${_guest_id}"; then
		return 0
	fi

	_ui_warn "VM ${_label} ('${_vm_name}') ainda não existe neste host."
	if _hyp_is_interactive; then
		if _ui_confirm "Deseja criar e provisionar '${_vm_name}' (${_guest_id}) agora?"; then
			if [ "${_guest_id}" = "lx" ] && [ -z "${_hyp_custom_distro:-}" ] && [ -z "${_hyp_custom_name:-}" ]; then
				local _d_ans=""
				_ui_prompt _d_ans "Distro (Linux (lx)) [1:debian(padrão) 2:rocky]: " "1" || _d_ans="1"
				case "${_d_ans}" in
					2|rocky)
						_hyp_custom_distro="rocky"
						_vm_name="${ROCKY_VM_NAME:-rocky}"
						;;
					*)
						_hyp_custom_distro="debian"
						_vm_name="${LINUX_VM_NAME:-debian}"
						;;
				esac
			fi
			_hyp_resolved_vm="${_vm_name}"
			if _hyp_vm_exists "${_host_os}" "${_vm_name}" "${_guest_id}"; then
				_ui_info "VM ${_label} ('${_vm_name}') já existe neste host; reutilizando." >&2
				return 0
			fi
			if [ -n "${_hyp_custom_distro:-}" ]; then
				_hyp_vm_run_create "${_guest_id}" --name "${_vm_name}" --distro "${_hyp_custom_distro}"
			else
				_hyp_vm_run_create "${_guest_id}" --name "${_vm_name}"
			fi
			return $?
		fi
		_ui_info "Execute '${_guest_id} create' quando quiser criar esta VM." >&2
		return 1
	fi

	_ui_info "Execute '${_guest_id} create' para criar e provisionar esta VM." >&2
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
	_ui_info "Execute '${_guest_id} create' para criar esta VM." >&2
	return 1
}

_hyp_vm_match_candidate() {
	local _guest_id="$1" _name="$2" _t="" _u="" _low=""
	[ -n "${_name}" ] || return 1
	_t="$(_hyp_guess_vm_type "${_name}")"
	[ "${_t}" = "${_guest_id}" ] || return 1
	if [ "${_guest_id}" = "lx" ] && [ -n "${_hyp_custom_distro:-}" ]; then
		_u="$(_hyp_vm_state_read "${_name}" "VM_USER")"
		_low="$(printf '%s' "${_name}" | tr '[:upper:]' '[:lower:]')"
		case "${_u}" in "${_hyp_custom_distro}") return 0 ;; esac
		case "${_low}" in *"${_hyp_custom_distro}"*) return 0 ;; esac
		return 1
	fi
	return 0
}

_hyp_vm_list_candidates() {
	local _host_os="$1" _guest_id="$2" _raw="" _c="" _d="" _vroot="" _vdir="" _zds="" _ps_exe=""
	[ -n "${ZSH_VERSION:-}" ] && eval 'setopt local_options nullglob'
	case "${_host_os}" in
		linux)
			command -v virsh > "/dev/null" 2>&1 || return 0
			_raw="$(LC_ALL=C _hyp_virsh_cmd list --all 2> "/dev/null" | awk 'NR>2 && $2 != "" { print $2 }')"
			;;
		freebsd)
			if command -v vm > "/dev/null" 2>&1; then
				_raw="$({ _as_root vm list 2> "/dev/null" || vm list 2> "/dev/null" || true; } | awk 'NR>1 && $1 != "" { print $1 }')"
			fi
			if [ -z "${_raw}" ]; then
				_vroot="${VM_ROOT:-}"
				if [ -z "${_vroot}" ] && command -v sysrc > "/dev/null" 2>&1; then
					_vdir="$(sysrc -qn vm_dir 2> "/dev/null" || true)"
					case "${_vdir}" in
						zfs:*)
							_zds="${_vdir#zfs:}"
							_vroot="$(zfs get -H -o value mountpoint "${_zds}" 2> "/dev/null" || true)"
							[ -n "${_vroot}" ] && [ "${_vroot}" != "none" ] && [ "${_vroot}" != "legacy" ] || _vroot="/${_zds}"
							;;
						/*) _vroot="${_vdir}" ;;
					esac
				fi
				_vroot="${_vroot:-/zroot/vm}"
				_raw="$(for _d in "${_vroot}"/*; do
					[ -d "${_d}" ] || continue
					_c="${_d##*/}"
					case "${_c}" in .*) continue ;; esac
					[ -f "${_d}/${_c}.conf" ] && printf '%s\n' "${_c}"
				done)"
			fi
			;;
		openbsd)
			_raw="$({
				if command -v vmctl > "/dev/null" 2>&1; then
					_as_root vmctl status 2> "/dev/null" | awk 'NR>1 && $NF != "" { print $NF }'
				fi
				awk '/^vm[[:space:]]+"[^"]+"/ { split($0, a, "\""); if (a[2] != "") print a[2] }' /etc/vm.conf 2> "/dev/null"
			})"
			;;
		macos|netbsd)
			if [ "${_host_os}" = "macos" ] && [ "${_guest_id}" = "mx" ]; then
				if command -v lume > "/dev/null" 2>&1; then
					_raw="$(lume ls 2> "/dev/null" | awk 'NR>1 && $1 != "" { print $1 }')"
				elif command -v tart > "/dev/null" 2>&1; then
					_raw="$(tart list 2> "/dev/null" | awk 'NR>1 && $2 != "" { print $2 }')"
				fi
			else
				_vroot="${XDG_DATA_HOME:-${HOME}/.local/share}/vms"
				_raw="$(for _d in "${_vroot}"/*; do
					[ -d "${_d}" ] || continue
					{ [ -f "${_d}/disk0.qcow2" ] || [ -f "${_d}/disk0.raw" ]; } && printf '%s\n' "${_d##*/}"
				done)"
			fi
			;;
		illumos)
			if command -v zadm > "/dev/null" 2>&1; then
				_raw="$(_as_root zadm list 2> "/dev/null" | awk 'NR>1 && $3=="bhyve" && $1 != "" { print $1 }')"
			elif command -v zoneadm > "/dev/null" 2>&1; then
				_raw="$(zoneadm list -cp 2> "/dev/null" | awk -F: '$6=="bhyve" && $2 != "" { print $2 }')"
			fi
			;;
		windows)
			_ps_exe="$(_hyp_find_pwsh || true)"
			[ -n "${_ps_exe}" ] || return 0
			_raw="$("${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -Command "Get-VM | ForEach-Object { \$_.Name }" 2> "/dev/null" | tr -d '\r')"
			;;
	esac
	[ -n "${_raw}" ] || return 0
	printf '%s\n' "${_raw}" | awk 'NF && !seen[$0]++' | while IFS= read -r _c; do
		_hyp_vm_match_candidate "${_guest_id}" "${_c}" && printf '%s\n' "${_c}"
	done
}

_hyp_vm_pick_target() {
	local _host_os="$1" _guest_id="$2" _default_name="$3" _prompt_label="${4:-Qual VM usar?}"
	local _cands="" _hyp_picked_item="" _hyp_picked_count=0 _hyp_was_picked=0
	_hyp_picked_vm="${_default_name}"
	_hyp_vm_was_picked=0
	[ -n "${_hyp_custom_name:-}" ] && return 0
	_cands="$(_hyp_vm_list_candidates "${_host_os}" "${_guest_id}")"
	[ -n "${_cands}" ] || return 0
	_hyp_pick_from_list "VMs" "${_guest_id}" "${_prompt_label}" "${_cands}" "${_default_name}" || return 1
	_hyp_picked_vm="${_hyp_picked_item}"
	_hyp_vm_was_picked="${_hyp_was_picked}"
	return 0
}

_hyp_vm_pick_destroy_target() {
	_hyp_vm_pick_target "$1" "$2" "$3" "Qual VM remover?"
}

### ================================
### PROVISIONAMENTO MODULAR
### ================================
_hyp_validate_share_dir() {
	local _sdir="${1:-}"
	local _smode="${2:-rw}"
	[ -n "${_sdir}" ] || _sdir="${HOME:-}"
	_sdir="${_sdir%/}"
	[ -z "${_sdir}" ] && _sdir="/"
	if [ "${_sdir}" = "/" ] && [ "${_smode}" != "ro" ]; then
		_ui_err "Montagem em escrita da raiz '/' do host bloqueada por segurança. Use --share <dir> ou --share-ro <dir>."
		return 1
	fi
	printf '%s\n' "${_sdir}"
}

_hyp_prov_reset() {
	_hyp_prov_preset="env"
	_hyp_prov_explicit=0
	_hyp_prov_shell=1
	_hyp_prov_profile=1
	_hyp_prov_setup_clone=1
	_hyp_prov_setup_run=""
	_hyp_prov_vault=0
	_hyp_prov_distro=""
	_hyp_prov_share=0
	_hyp_prov_share_mode="rw"
	_hyp_prov_share_dir=""
}

_hyp_prov_valid_setup() {
	case "${1:-}" in
		base|shells|server|dev-host|desktop|dev|icpc|contest) return 0 ;;
		*)
			_ui_err "Perfil de setup inválido: '${1:-}' (use base, shells, server, dev-host, desktop, dev, icpc ou contest)."
			return 1
			;;
	esac
}

_hyp_prov_apply_preset() {
	case "${1:-}" in
		virgin|bare|none)
			_hyp_prov_preset="virgin"
			_hyp_prov_shell=0
			_hyp_prov_profile=0
			_hyp_prov_setup_clone=0
			_hyp_prov_setup_run=""
			;;
		shell)
			_hyp_prov_preset="shell"
			_hyp_prov_shell=1
			_hyp_prov_profile=0
			_hyp_prov_setup_clone=0
			_hyp_prov_setup_run=""
			;;
		env)
			_hyp_prov_preset="env"
			_hyp_prov_shell=1
			_hyp_prov_profile=1
			_hyp_prov_setup_clone=1
			_hyp_prov_setup_run=""
			;;
		server)
			_hyp_prov_preset="server"
			_hyp_prov_shell=1
			_hyp_prov_profile=1
			_hyp_prov_setup_clone=1
			_hyp_prov_setup_run="server"
			;;
		dev)
			_hyp_prov_preset="dev"
			_hyp_prov_shell=1
			_hyp_prov_profile=1
			_hyp_prov_setup_clone=1
			_hyp_prov_setup_run="dev"
			;;
		icpc|sbc)
			_hyp_prov_preset="icpc"
			_hyp_prov_shell=1
			_hyp_prov_profile=0
			_hyp_prov_setup_clone=1
			_hyp_prov_setup_run="icpc"
			;;
		contest)
			_hyp_prov_preset="contest"
			_hyp_prov_shell=1
			_hyp_prov_profile=0
			_hyp_prov_setup_clone=1
			_hyp_prov_setup_run="contest"
			;;
		*)
			_ui_err "Perfil de provisionamento inválido: '${1:-}' (use virgin, shell, env, server, dev, icpc ou contest)."
			return 1
			;;
	esac
	return 0
}

_hyp_prov_apply_setup() {
	_hyp_prov_valid_setup "${1:-}" || return 1
	_hyp_prov_preset="setup:${1}"
	_hyp_prov_shell=1
	_hyp_prov_profile=1
	_hyp_prov_setup_clone=1
	_hyp_prov_setup_run="$1"
	return 0
}

_hyp_prov_apply_with() {
	_hyp_prov_preset="custom"
	_hyp_prov_shell=0
	_hyp_prov_profile=0
	_hyp_prov_setup_clone=0
	_hyp_prov_setup_run=""
	_hyp_prov_vault=0
	local _rest="${1:-}," _tok="" _sp=""
	while [ -n "${_rest}" ]; do
		_tok="${_rest%%,*}"
		_rest="${_rest#*,}"
		case "${_tok}" in
			"") ;;
			none|virgin)
				_hyp_prov_shell=0
				_hyp_prov_profile=0
				_hyp_prov_setup_clone=0
				_hyp_prov_setup_run=""
				_hyp_prov_vault=0
				;;
			shell)     _hyp_prov_shell=1 ;;
			profile)   _hyp_prov_profile=1 ;;
			setup)     _hyp_prov_setup_clone=1 ;;
			setup:*)
				_sp="${_tok#setup:}"
				_hyp_prov_valid_setup "${_sp}" || return 1
				_hyp_prov_setup_clone=1
				_hyp_prov_setup_run="${_sp}"
				;;
			vault)     _hyp_prov_vault=1 ;;
			nfs|share) ;;
			all)
				_hyp_prov_shell=1
				_hyp_prov_profile=1
				_hyp_prov_setup_clone=1
				_hyp_prov_setup_run="dev"
				_hyp_prov_vault=1
				;;
			*)
				_ui_err "Camada inválida em --with: '${_tok}'"
				return 1
				;;
		esac
	done
	return 0
}

_hyp_prov_parse_args() {
	_hyp_prov_reset
	_hyp_pos_1=""
	_hyp_pos_2=""
	_hyp_pos_3=""
	local _pos_n=0
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--virgin|--bare|--no-bootstrap) _hyp_prov_apply_preset "virgin" || return 1; _hyp_prov_explicit=1; shift ;;
			--shell)                        _hyp_prov_apply_preset "shell" || return 1; _hyp_prov_explicit=1; shift ;;
			--env)                          _hyp_prov_apply_preset "env" || return 1; _hyp_prov_explicit=1; shift ;;
			--server)                       _hyp_prov_apply_preset "server" || return 1; _hyp_prov_explicit=1; shift ;;
			--dev)                          _hyp_prov_apply_preset "dev" || return 1; _hyp_prov_explicit=1; shift ;;
			--icpc|--sbc)                   _hyp_prov_apply_preset "icpc" || return 1; _hyp_prov_explicit=1; shift ;;
			--contest)                      _hyp_prov_apply_preset "contest" || return 1; _hyp_prov_explicit=1; shift ;;
			--preset|--mode)
				[ "$#" -ge 2 ] || { _ui_err "Faltou valor para $1"; return 1; }
				_hyp_prov_apply_preset "$2" || return 1
				_hyp_prov_explicit=1
				shift 2
				;;
			--preset=*|--mode=*)            _hyp_prov_apply_preset "${1#*=}" || return 1; _hyp_prov_explicit=1; shift ;;
			--distro)
				[ "$#" -ge 2 ] || { _ui_err "Faltou valor para --distro"; return 1; }
				_hyp_prov_distro="$2"; shift 2 ;;
			--distro=*)                     _hyp_prov_distro="${1#*=}"; shift ;;
			--setup)
				if [ "$#" -ge 2 ] && [ "${2#-}" = "$2" ]; then
					_hyp_prov_apply_setup "$2" || return 1
					shift 2
				else
					_hyp_prov_apply_setup "server" || return 1
					shift
				fi
				_hyp_prov_explicit=1
				;;
			--setup=*)                      _hyp_prov_apply_setup "${1#*=}" || return 1; _hyp_prov_explicit=1; shift ;;
			--with)
				[ "$#" -ge 2 ] || { _ui_err "Faltou lista de camadas para --with"; return 1; }
				_hyp_prov_apply_with "$2" || return 1
				_hyp_prov_explicit=1
				shift 2
				;;
			--with=*)                       _hyp_prov_apply_with "${1#*=}" || return 1; _hyp_prov_explicit=1; shift ;;
			--vault)                        _hyp_prov_vault=1; shift ;;
			--nfs|--share)
				_hyp_prov_share=1
				_hyp_prov_share_mode="rw"
				if [ "$#" -ge 2 ] && [ "${2#-}" = "$2" ]; then
					_hyp_prov_share_dir="$(_hyp_validate_share_dir "$2" "rw")" || return 1
					shift 2
				else
					_hyp_prov_share_dir="$(_hyp_validate_share_dir "${HOME:-}" "rw")" || return 1
					shift
				fi
				;;
			--share-ro)
				_hyp_prov_share=1
				_hyp_prov_share_mode="ro"
				if [ "$#" -ge 2 ] && [ "${2#-}" = "$2" ]; then
					_hyp_prov_share_dir="$(_hyp_validate_share_dir "$2" "ro")" || return 1
					shift 2
				else
					_hyp_prov_share_dir="$(_hyp_validate_share_dir "${HOME:-}" "ro")" || return 1
					shift
				fi
				;;
			--no-nfs|--no-share)            _hyp_prov_share=0; _hyp_prov_share_dir=""; shift ;;
			-*)
				_ui_err "Opção desconhecida: $1"
				return 1
				;;
			*)
				_pos_n=$((_pos_n + 1))
				case "${_pos_n}" in
					1) _hyp_pos_1="$1" ;;
					2) _hyp_pos_2="$1" ;;
					3) _hyp_pos_3="$1" ;;
				esac
				shift
				;;
		esac
	done
	return 0
}

_hyp_prov_prompt() {
	if [ "${_hyp_prov_explicit}" -eq 1 ] || [ "${_hyp_prov_vault}" -eq 1 ]; then
		return 0
	fi
	_hyp_is_interactive || return 0
	local _pchoice=""
	_ui_prompt _pchoice "Perfil (${1:-container}) [1:virgin 2:shell 3:env(padrão) 4:server 5:dev 6:icpc 7:contest]: " "3" || _pchoice="3"
	case "${_pchoice}" in
		""|3|env)           _hyp_prov_apply_preset "env" ;;
		1|virgin|bare|none) _hyp_prov_apply_preset "virgin" ;;
		2|shell)            _hyp_prov_apply_preset "shell" ;;
		4|server)           _hyp_prov_apply_preset "server" ;;
		5|dev)              _hyp_prov_apply_preset "dev" ;;
		6|icpc|sbc)         _hyp_prov_apply_preset "icpc" ;;
		7|contest)          _hyp_prov_apply_preset "contest" ;;
		*)
			_ui_warn "Opção '${_pchoice}' inválida; usando padrão 'env'."
			_hyp_prov_apply_preset "env"
			;;
	esac
	if [ "${_hyp_prov_preset}" != "virgin" ]; then
		if _ui_confirm "Incluir Vault privado?"; then
			_hyp_prov_vault=1
		fi
	fi
	return 0
}

_hyp_prov_find_vault_dir() {
	local _ws_root="${WORKSPACE_DIR:-${HOME}/Workspace}"
	local _cand=""
	for _cand in \
		"${VAULT_DIR:-}" \
		"${HOME}/.local/share/vault" \
		"${_ws_root}/Environment/Vault" \
		"${HOME}/Workspace/Environment/Vault"; do
		if [ -n "${_cand}" ] && [ -d "${_cand}/.git" ]; then
			printf '%s\n' "${_cand}"
			return 0
		fi
	done
	return 1
}

_hyp_prov_container_vault_push() {
	local _engine="$1"
	local _target="$2"
	local _dst="$3"
	local _src="" _tmp_bare="" _tmp_b=""
	_src="$(_hyp_prov_find_vault_dir || true)"
	if [ -z "${_src}" ]; then
		_tmp_bare="$(mktemp -d "${TMPDIR:-/tmp}/vault-bare-XXXXXX")"
		chmod 0700 "${_tmp_bare}"
		if { command -v gh > "/dev/null" 2>&1 && gh repo clone "GabrielFrigo4/vault" "${_tmp_bare}" -- --bare > "/dev/null" 2>&1; } || \
			git clone --bare "git@github.com:GabrielFrigo4/vault.git" "${_tmp_bare}" > "/dev/null" 2>&1; then
			_src="${_tmp_bare}"
		else
			rm -rf "${_tmp_bare}"
			_tmp_bare=""
		fi
	fi
	if [ -z "${_src}" ]; then
		_ui_warn "Vault não encontrado localmente e clone remoto indisponível; execute 'vlt' dentro do container quando tiver acesso."
		return 0
	fi
	_tmp_b="$(mktemp "${TMPDIR:-/tmp}/vault-XXXXXX.bundle")"
	chmod 0600 "${_tmp_b}"
	if ! git -C "${_src}" bundle create "${_tmp_b}" HEAD > "/dev/null" 2>&1; then
		if ! git -C "${_src}" bundle create "${_tmp_b}" --all > "/dev/null" 2>&1; then
			rm -f "${_tmp_b}"
			[ -n "${_tmp_bare}" ] && rm -rf "${_tmp_bare}"
			_ui_warn "Não foi possível empacotar o Vault; execute 'vlt' dentro do container quando tiver acesso."
			return 0
		fi
	fi
	[ -n "${_tmp_bare}" ] && rm -rf "${_tmp_bare}"
	_ui_sub "Transferindo clone isolado do Vault para '${_target}' (${_dst})..."
	local _cmd='set -eu; umask 077; _d="$1"; mkdir -p "${_d%/*}" /tmp; chmod 0700 "${_d%/*}" 2>"/dev/null" || true; cat > /tmp/.vault.bundle; chmod 0600 /tmp/.vault.bundle; rm -rf "${_d}"; git clone /tmp/.vault.bundle "${_d}" >"/dev/null" 2>&1; chmod 0700 "${_d}"; git -C "${_d}" remote set-url origin git@github.com:GabrielFrigo4/vault.git; rm -f /tmp/.vault.bundle'
	case "${_engine}" in
		bastille)    _as_root bastille cmd "${_target}" /bin/sh -c "${_cmd}" _ "${_dst}" < "${_tmp_b}" ;;
		linuxulator) _as_root jexec "${_target}" /bin/sh -c "${_cmd}" _ "${_dst}" < "${_tmp_b}" ;;
		zone|lxzone) _as_root zlogin "${_target}" /bin/sh -c "${_cmd}" _ "${_dst}" < "${_tmp_b}" ;;
		*)           incus exec "${_target}" -- /usr/bin/env sh -c "${_cmd}" _ "${_dst}" < "${_tmp_b}" ;;
	esac
	rm -f "${_tmp_b}"
	local _vkey=""
	for _vkey in "${VAULT_KEY_PATH:-}" "${HOME}/.config/vault/vault.key" "${HOME}/.local/share/vault.key" "${HOME}/.ssh/vault.key" "${HOME}/vault.key"; do
		if [ -n "${_vkey}" ] && [ -r "${_vkey}" ]; then
			_ui_sub "Transferindo vault.key (0700/0600) e destravando Vault em '${_target}'..."
			local _kcmd='set -eu; umask 077; _d="$1"; mkdir -p /root/.config/vault; chmod 0700 /root/.config/vault; cat > /root/.config/vault/vault.key; chmod 0600 /root/.config/vault/vault.key; if [ -d "${_d}/.git" ] && command -v git-crypt > "/dev/null" 2>&1; then (cd "${_d}" && git-crypt unlock /root/.config/vault/vault.key) > "/dev/null" 2>&1 || true; fi'
			case "${_engine}" in
				bastille)    _as_root bastille cmd "${_target}" /bin/sh -c "${_kcmd}" _ "${_dst}" < "${_vkey}" ;;
				linuxulator) _as_root jexec "${_target}" /bin/sh -c "${_kcmd}" _ "${_dst}" < "${_vkey}" ;;
				zone|lxzone) _as_root zlogin "${_target}" /bin/sh -c "${_kcmd}" _ "${_dst}" < "${_vkey}" ;;
				*)           incus exec "${_target}" -- /usr/bin/env sh -c "${_kcmd}" _ "${_dst}" < "${_vkey}" ;;
			esac
			_ui_ok "Vault clonado e destravado em '${_dst}'!"
			return 0
		fi
	done
	_ui_info "Vault clonado em '${_dst}' (protegido). Copie vault.key ou use 'vlt' para destravar segredos."
	return 0
}

### ================================
### LISTAGEM EM TABELA
### ================================
_hyp_print_table_header() {
	printf '%-16s %-5s %-8s %-10s %-16s %s\n' "NAME" "TYPE" "ENGINE" "STATE" "IP" "INFO"
	printf '%-16s %-5s %-8s %-10s %-16s %s\n' "----------------" "-----" "--------" "----------" "----------------" "--------------------"
}

_hyp_guess_vm_type() {
	local _raw="${1:-}"
	local _st_type="$(_hyp_vm_state_read "${_raw}" "VM_GUEST_ID")"
	if [ -n "${_st_type}" ]; then printf '%s\n' "${_st_type}"; return 0; fi
	if [ "${_raw}" = "$(_hyp_default_vm_name lx)" ]; then printf '%s\n' "lx"; return 0; fi
	if [ "${_raw}" = "$(_hyp_default_vm_name fb)" ]; then printf '%s\n' "fb"; return 0; fi
	if [ "${_raw}" = "$(_hyp_default_vm_name ob)" ]; then printf '%s\n' "ob"; return 0; fi
	if [ "${_raw}" = "$(_hyp_default_vm_name nb)" ]; then printf '%s\n' "nb"; return 0; fi
	if [ "${_raw}" = "$(_hyp_default_vm_name ix)" ]; then printf '%s\n' "ix"; return 0; fi
	if [ "${_raw}" = "$(_hyp_default_vm_name wn)" ]; then printf '%s\n' "wn"; return 0; fi
	if [ "${_raw}" = "$(_hyp_default_vm_name mx)" ]; then printf '%s\n' "mx"; return 0; fi
	local _low="$(printf '%s' "${_raw}" | tr '[:upper:]' '[:lower:]')"
	case "${_low}" in
		*debian*|*ubuntu*|*linux*|*arch*|*fedora*|*rocky*|lx|lx[-_]*) printf '%s\n' "lx" ;;
		*freebsd*|fb|fb[-_]*)                                 printf '%s\n' "fb" ;;
		*openbsd*|ob|ob[-_]*)                                 printf '%s\n' "ob" ;;
		*netbsd*|nb|nb[-_]*)                                  printf '%s\n' "nb" ;;
		*omnios*|*illumos*|ix|ix[-_]*)                        printf '%s\n' "ix" ;;
		*windows*|wn|wn[-_]*)                                 printf '%s\n' "wn" ;;
		*macos*|*darwin*|mx|mx[-_]*)                          printf '%s\n' "mx" ;;
		*)                                                    printf '%s\n' "vm" ;;
	esac
}

_hyp_list_vms_rows() {
	local _host_os="$1"
	local _filter="${2:-all}"
	local _name="" _state="" _cpu="" _mem="" _type="" _ip="" _info="" _d="" _line=""
	[ -n "${ZSH_VERSION:-}" ] && eval 'setopt local_options nullglob'
	case "${_host_os}" in
		illumos)
			if command -v zoneadm > "/dev/null" 2>&1; then
				zoneadm list -cp 2> "/dev/null" | awk -F: '$6=="bhyve" { print $2 "|" $3 }' | while IFS='|' read -r _name _state; do
					_type="$(_hyp_guess_vm_type "${_name}")"
					[ "${_filter}" != "all" ] && [ "${_type}" != "${_filter}" ] && continue
					_ip="-"
					_ip="$(_hyp_resolve_vm_ip "${_type}" "${_name}" || echo "-")"
					printf '%-16s %-5s %-8s %-10s %-16s %s\n' "${_name}" "${_type}" "bhyve" "${_state}" "${_ip:-"-"}" "zone-bhyve"
				done
			fi
			;;
		freebsd)
			command -v vm > "/dev/null" 2>&1 || return 0
			{ _as_root vm list 2> "/dev/null" || vm list 2> "/dev/null" || true; } | awk 'NR>1 && $1 != "" { print $1 "|" $4 "|" $5 "|" $NF }' | while IFS='|' read -r _name _cpu _mem _state; do
				_type="$(_hyp_guess_vm_type "${_name}")"
				[ "${_filter}" != "all" ] && [ "${_type}" != "${_filter}" ] && continue
				_ip="-"
				_ip="$(_hyp_resolve_vm_ip "${_type}" "${_name}" || echo "-")"
				printf '%-16s %-5s %-8s %-10s %-16s %s\n' "${_name}" "${_type}" "bhyve" "${_state}" "${_ip:-"-"}" "${_cpu}vCPU/${_mem}"
			done
			;;
		linux)
			command -v virsh > "/dev/null" 2>&1 || return 0
			_hyp_virsh_cmd list --all 2> "/dev/null" | awk 'NR>2 && $2 != "" { st=$3; for(i=4;i<=NF;i++) st=st" "$i; print $2 "|" st }' | while IFS='|' read -r _name _state; do
				_type="$(_hyp_guess_vm_type "${_name}")"
				[ "${_filter}" != "all" ] && [ "${_type}" != "${_filter}" ] && continue
				_ip="$(_hyp_resolve_kvm_ip "${_name}" "-" 2> "/dev/null" || echo "-")"
				printf '%-16s %-5s %-8s %-10s %-16s %s\n' "${_name}" "${_type}" "kvm" "${_state}" "${_ip:-"-"}" "libvirt"
			done
			;;
		openbsd)
			command -v vmctl > "/dev/null" 2>&1 || return 0
			_as_root vmctl status 2> "/dev/null" | awk 'NR>1 && $NF != "" { print $NF "|" $(NF-1) "|" $3 "|" $4 }' | while IFS='|' read -r _name _state _cpu _mem; do
				_type="$(_hyp_guess_vm_type "${_name}")"
				[ "${_filter}" != "all" ] && [ "${_type}" != "${_filter}" ] && continue
				_ip="-"
				_ip="$(_hyp_resolve_vm_ip "${_type}" "${_name}" || echo "-")"
				printf '%-16s %-5s %-8s %-10s %-16s %s\n' "${_name}" "${_type}" "vmm" "${_state}" "${_ip:-"-"}" "${_cpu}vCPU/${_mem}"
			done
			;;
		macos|netbsd)
			local _vms_root="${XDG_DATA_HOME:-${HOME}/.local/share}/vms"
			[ -d "${_vms_root}" ] || return 0
			for _d in "${_vms_root}"/*; do
				[ -d "${_d}" ] || continue
				[ -f "${_d}/disk0.qcow2" ] || [ -f "${_d}/disk0.raw" ] || continue
				_name="${_d##*/}"
				_type="$(_hyp_guess_vm_type "${_name}")"
				[ "${_filter}" != "all" ] && [ "${_type}" != "${_filter}" ] && continue
				_state="stopped"
				if [ -f "${_d}/qemu.pid" ] && kill -0 "$(cat "${_d}/qemu.pid" 2> "/dev/null" || echo 0)" 2> "/dev/null"; then
					_state="running"
				fi
				printf '%-16s %-5s %-8s %-10s %-16s %s\n' "${_name}" "${_type}" "qemu" "${_state}" "127.0.0.1" "userland"
			done
			;;
		windows)
			local _ps_exe="" _ps_script="" _win_script=""
			_ps_exe="$(_hyp_find_pwsh || true)"
			_ps_script="$(_hyp_find_setup_vm_tool "backend-hyperv.ps1" || true)"
			[ -n "${_ps_exe}" ] && [ -n "${_ps_script}" ] || return 0
			_win_script="${_ps_script}"
			command -v cygpath > "/dev/null" 2>&1 && _win_script="$(cygpath -w "${_ps_script}" 2> "/dev/null" || echo "${_ps_script}")"
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -Command "Get-VM | ForEach-Object { \$_.Name + '|' + \$_.State }" 2> "/dev/null" | tr -d '\r' | while IFS='|' read -r _name _state; do
				[ -n "${_name}" ] || continue
				_type="$(_hyp_guess_vm_type "${_name}")"
				[ "${_filter}" != "all" ] && [ "${_type}" != "${_filter}" ] && continue
				printf '%-16s %-5s %-8s %-10s %-16s %s\n' "${_name}" "${_type}" "hyperv" "${_state}" "-" "vm"
			done
			;;
	esac
}

_hyp_list_containers_rows() {
	local _host_os="$1"
	local _filter="${2:-all}"
	local _name="" _state="" _ip="" _rel="" _path="" _jid=""
	[ -n "${ZSH_VERSION:-}" ] && eval 'setopt local_options nullglob'
	case "${_host_os}" in
		freebsd)
			if { [ "${_filter}" = "all" ] || [ "${_filter}" = "fbc" ]; } && command -v bastille > "/dev/null" 2>&1; then
				{ _as_root bastille list all 2> "/dev/null" || bastille list all 2> "/dev/null" || true; } | awk 'NR>1 && $1 != "" { print $4 "|" $5 "|" $(NF-1) "|" $NF }' | while IFS='|' read -r _state _ip _rel _path; do
					_path="${_path%/root}"
					_name="${_path##*/}"
					printf '%-16s %-5s %-8s %-10s %-16s %s\n' "${_name}" "fbc" "bastille" "${_state}" "${_ip:-"-"}" "${_rel}"
				done
			fi
			if [ "${_filter}" = "all" ] || [ "${_filter}" = "lxc" ]; then
				for _d in /compat/linux-jails/*; do
					[ -d "${_d}" ] || continue
					_name="${_d##*/}"
					_state="stopped"
					command -v jls > "/dev/null" 2>&1 && jls -j "${_name}" > "/dev/null" 2>&1 && _state="running"
					_ip="-"
					[ -f "${_d}/.lxc-ip" ] && _ip="$(cat "${_d}/.lxc-ip" 2> "/dev/null" || echo "-")"
					local _ldistro="devuan-openrc"; grep -q "^ID=alpine" "/compat/linux-jails/${_name}/etc/os-release" 2> "/dev/null" && _ldistro="alpine-openrc"
					printf '%-16s %-5s %-8s %-10s %-16s %s\n' "${_name}" "lxc" "linuxul" "${_state}" "${_ip}" "${_ldistro}"
				done
			fi
			;;
		illumos)
			command -v zoneadm > "/dev/null" 2>&1 || return 0
			zoneadm list -cp 2> "/dev/null" | awk -F: '$2 != "global" && $6 != "bhyve" { print $2 "|" $3 "|" $6 }' | while IFS='|' read -r _name _state _rel; do
				_jid="ixc"
				[ "${_rel}" = "lx" ] && _jid="lxc"
				[ "${_filter}" != "all" ] && [ "${_filter}" != "${_jid}" ] && continue
				printf '%-16s %-5s %-8s %-10s %-16s %s\n' "${_name}" "${_jid}" "zone" "${_state}" "-" "${_rel}"
			done
			;;
		linux)
			[ "${_filter}" != "all" ] && [ "${_filter}" != "lxc" ] && return 0
			command -v incus > "/dev/null" 2>&1 || return 0
			LC_ALL=C incus list -c ns4 --format csv 2> "/dev/null" | while IFS=',' read -r _name _state _ip; do
				[ -n "${_name}" ] || continue
				_ip="${_ip%% *}"
				printf '%-16s %-5s %-8s %-10s %-16s %s\n' "${_name}" "lxc" "incus" "${_state}" "${_ip:-"-"}" "container"
			done
			;;
	esac
}

_hyp_list_vms_table() {
	local _host_os="$1"
	local _filter="${2:-all}"
	local _rows=""
	_rows="$(_hyp_list_vms_rows "${_host_os}" "${_filter}")"
	if [ -z "${_rows}" ]; then
		_ui_info "Nenhuma VM encontrada (filtro: ${_filter})."
		return 0
	fi
	_hyp_print_table_header
	printf '%s\n' "${_rows}"
}

_hyp_list_containers_table() {
	local _host_os="$1"
	local _filter="${2:-all}"
	local _rows=""
	_rows="$(_hyp_list_containers_rows "${_host_os}" "${_filter}")"
	if [ -z "${_rows}" ]; then
		_ui_info "Nenhum container encontrado (filtro: ${_filter})."
		return 0
	fi
	_hyp_print_table_header
	printf '%s\n' "${_rows}"
}

_hyp_list_all_table() {
	local _host_os="$(_hyp_get_os)"
	local _virt_env="$(_hyp_get_virt_env)"
	local _rows="" _vm_rows="" _ct_rows=""
	[ "${_virt_env}" = "bare-metal" ] && _vm_rows="$(_hyp_list_vms_rows "${_host_os}" "all")"
	[ "${_virt_env}" != "container" ] && _ct_rows="$(_hyp_list_containers_rows "${_host_os}" "all")"
	if [ -n "${_vm_rows}" ] && [ -n "${_ct_rows}" ]; then
		_rows="$(printf '%s\n%s' "${_vm_rows}" "${_ct_rows}")"
	else
		_rows="${_vm_rows}${_ct_rows}"
	fi
	if [ -z "${_rows}" ]; then
		_ui_info "Nenhuma VM ou container encontrado neste host (${_host_os})."
		return 0
	fi
	_hyp_print_table_header
	printf '%s\n' "${_rows}"
}
