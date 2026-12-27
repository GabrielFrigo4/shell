# ----------------------------------------------------------------
# Library: Cross-Platform Guest VM Orchestrators
# ----------------------------------------------------------------

_hyp_extract_name_flag() {
	_hyp_custom_name=""
	_hyp_custom_user=""
	_hyp_name_shift=0
	_hyp_py_eval profile extract-name-flag -- "$@"
}

_hyp_extract_leading_flags() {
	_hyp_custom_name=""
	_hyp_custom_distro=""
	_hyp_custom_user=""
	_hyp_lead_shift=0
	_hyp_py_eval profile extract-leading-flags -- "$@"
}

_hyp_print_vm_help() {
	_hyp_py help -- vm "${1:-}" "${2:-}" "${3:-}"
}

_hyp_vm_entry() {
	local _gid="$1" _alias="$2" _help_label="$3" _dispatch_label="$4"
	shift 4
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help) _hyp_print_vm_help "${_gid}" "${_alias}" "${_help_label}"; return 0 ;;
			-i|--info)      _shell_cmd_info "${_gid}"; return 0 ;;
		esac
	fi
	_hyp_require_bare_metal "${_gid}" || return 1
	local _hyp_custom_name="" _hyp_custom_user="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _vm_name="${_hyp_custom_name:-$(_hyp_default_vm_name "${_gid}")}"
	local _vm_user="$(_hyp_resolve_vm_user "${_gid}" "${_vm_name}")"
	local _vm_ip="$(_hyp_resolve_vm_ip "${_gid}" "${_vm_name}")"
	_hyp_vm_dispatch "${_gid}" "${_dispatch_label}" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@"
}

### ================================
### LINUX VM
### ================================
linux() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help) _hyp_print_vm_help "lx" "linux" "Linux (Debian | Devuan | Rocky Linux | Alpine Linux | Arch Linux | Artix Linux)"; return 0 ;;
			-i|--info)      _shell_cmd_info "lx"; return 0 ;;
		esac
	fi
	_hyp_require_bare_metal "lx" || return 1
	local _hyp_custom_name="" _hyp_custom_distro="" _hyp_custom_user="" _hyp_lead_shift=0
	_hyp_extract_leading_flags "$@" || return 1
	[ "${_hyp_lead_shift}" -gt 0 ] && shift "${_hyp_lead_shift}"
	local _host_os="$(_hyp_get_os)" _vm_name="" _lx_user="" _lx_ip=""
	_hyp_py_eval defaults resolve-lx-target -- "${_hyp_custom_name}" "${_hyp_custom_distro}" "${_host_os}" || return 1
	local _action="${1:-}"
	if [ -z "${_hyp_custom_name}" ] && [ -z "${_hyp_custom_distro}" ] && [ "${_host_os}" = "freebsd" ] && command -v linux-host > "/dev/null" 2>&1; then
		case "${_action}" in
			create|init|bootstrap|destroy|rm|delete|snapshot|snap|ip|gui|vnc|clone|resize|push|pull|cp|forward|ports|prune|clean|--gui|-g|--cli|--start|-s|start|up|--stop|--close|-c|-k|stop|down|poweroff|--restart|-r|restart|reboot|--status|--list|-l|status|list|info|ps|-ps|--ps|--console|console)
				_hyp_vm_dispatch "lx" "Linux" "${_vm_name}" "${_lx_user}" "${_lx_ip}" "$@"
				;;
			ssh)
				[ "$#" -ge 1 ] && shift 1
				if [ -n "${_hyp_custom_user}" ]; then
					linux-host --user "${_hyp_custom_user}" "$@"
				else
					linux-host "$@"
				fi
				;;
			*)
				if [ -n "${_hyp_custom_user}" ]; then
					linux-host --user "${_hyp_custom_user}" "$@"
				else
					linux-host "$@"
				fi
				;;
		esac
	else
		_hyp_vm_dispatch "lx" "Linux" "${_vm_name}" "${_lx_user}" "${_lx_ip}" "$@"
	fi
}
unalias lx > "/dev/null" 2>&1 || true
lx() { linux "$@"; }

### ================================
### FREEBSD OPENBSD NETBSD ILLUMOS
### ================================
freebsd()    { _hyp_vm_entry "fb" "freebsd" "FreeBSD" "FreeBSD" "$@"; }
openbsd()    { _hyp_vm_entry "ob" "openbsd" "OpenBSD" "OpenBSD" "$@"; }
netbsd()     { _hyp_vm_entry "nb" "netbsd" "NetBSD" "NetBSD" "$@"; }
illumos()    { _hyp_vm_entry "ix" "illumos" "illumos UNIX (OmniOS)" "illumos" "$@"; }
windows-vm() { _hyp_vm_entry "wn" "windows-vm" "Windows" "Windows" "$@"; }

unalias fb ob nb ix wn > "/dev/null" 2>&1 || true
fb() { freebsd "$@"; }
ob() { openbsd "$@"; }
nb() { netbsd "$@"; }
ix() { illumos "$@"; }
wn() { windows-vm "$@"; }

### ================================
### ANDROID RUNTIME / VM
### ================================
android() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help) _hyp_py help -- ad; return 0 ;;
			-i|--info)      _shell_cmd_info "ad"; return 0 ;;
		esac
	fi
	_hyp_require_bare_metal "ad" || return 1
	local _hyp_custom_name="" _hyp_custom_user="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _vm_name="${_hyp_custom_name:-$(_hyp_default_vm_name ad 2> "/dev/null" || echo "${ANDROID_VM_NAME:-android}")}"
	local _tool="$(_hyp_find_setup_vm_tool "backend-android.sh" || true)"
	if [ -z "${_tool}" ]; then
		_ui_err "Backend Android 'common/vm/backend-android.sh' não encontrado no Setup."
		return 1
	fi
	local _act="${1:-status}" _ad_extra=""
	[ "$#" -ge 1 ] && shift 1 || true
	_hyp_py_eval ops normalize-android-action -- "${_act}" || return 1
	[ -n "${_ad_extra}" ] && set -- "${_ad_extra}" "$@"
	local _has_ad_name=0 _ad_arg=""
	[ -n "${_hyp_custom_name:-}" ] && _has_ad_name=1
	for _ad_arg in "$@"; do
		case "${_ad_arg}" in -n|--name|--name=*) _has_ad_name=1 ;; esac
	done
	if [ "${_act}" != "create" ] && [ "${_has_ad_name}" -eq 0 ]; then
		local _ad_dir="${XDG_STATE_HOME:-${HOME}/.local/state}/setup" _ad_cands=""
		_ad_cands="$(_hyp_py listing android-env-dirs -- "${_ad_dir}")"
		if [ -n "${_ad_cands}" ]; then
			local _ad_prompt="Qual instância Android usar?"
			[ "${_act}" = "destroy" ] && _ad_prompt="Qual instância Android remover?"
			local _hyp_picked_item="" _hyp_picked_count=0 _hyp_was_picked=0
			_hyp_pick_from_list "Instâncias Android" "ad" "${_ad_prompt}" "${_ad_cands}" "${_vm_name}" || return 1
			_vm_name="${_hyp_picked_item}"
		fi
	fi
	sh "${_tool}" "${_act}" "${_vm_name}" "$@"
}
unalias ad > "/dev/null" 2>&1 || true
ad() { android "$@"; }

### ================================
### MACOS VM
### ================================
macos-vm() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help) _hyp_py help -- mx; return 0 ;;
			-i|--info)      _shell_cmd_info "mx"; return 0 ;;
		esac
	fi
	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" != "macos" ]; then
		_ui_err "mx (macOS VM) é exclusivo do macOS (Virtualization.framework / IPSW automático; SO atual: '${_host_os}')."
		return 1
	fi
	_hyp_vm_entry "mx" "macos-vm" "macOS" "macOS" "$@"
}
unalias mx > "/dev/null" 2>&1 || true
mx() { macos-vm "$@"; }

### ================================
### VISAO GERAL DE VMS E CONTAINERS
### ================================
unalias vms > "/dev/null" 2>&1 || true
vms() {
	case "${1:-}" in
		-h|--help|help) _hyp_py help -- vms; return 0 ;;
		-i|--info)      _shell_cmd_info "vms"; return 0 ;;
	esac
	_hyp_require_not_container "vms" || return 1
	_hyp_list_all_table
}

### ================================
### DESPACHANTE UNIFICADO DE VM
### ================================
unalias virt > "/dev/null" 2>&1 || true
virt() {
	case "${1:-}" in
		-h|--help|help) _hyp_py help -- virt; return 0 ;;
		-i|--info)      _shell_cmd_info "virt"; return 0 ;;
	esac
	local _host_os="$(_hyp_get_os)"
	case "${_host_os}" in
		freebsd) freebsd "$@" ;;
		linux)   linux "$@" ;;
		openbsd) openbsd "$@" ;;
		netbsd)  netbsd "$@" ;;
		illumos) illumos "$@" ;;
		macos)   macos-vm "$@" ;;
		windows) windows-vm "$@" ;;
		*) _ui_err "Despachante virt indisponível para '${_host_os}'."; return 1 ;;
	esac
}
