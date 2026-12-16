# ----------------------------------------------------------------
# Library: Cross-Platform Hypervisor Backend Dispatchers
# ----------------------------------------------------------------

### ================================
### PROVISIONAMENTO E BOOTSTRAP
### ================================
_hyp_vm_run_create() {
	local _guest_id="$1"
	[ "$#" -ge 1 ] && shift 1
	local _create_script=""
	_create_script="$(_hyp_find_setup_vm_tool "vm-create.sh" || true)"
	if [ -z "${_create_script}" ]; then
		_ui_err "Provisionador 'common/vm/vm-create.sh' não encontrado no Setup."
		return 1
	fi
	sh "${_create_script}" "${_guest_id}" "$@"
}

_hyp_vm_run_create_resolved() {
	local _guest_id="$1"
	local _vm_name="$2"
	shift 2
	if [ -n "${_hyp_custom_name:-}" ] && [ -n "${_hyp_custom_distro:-}" ]; then
		_hyp_vm_run_create "${_guest_id}" --name "${_vm_name}" --distro "${_hyp_custom_distro}" "$@"
	elif [ -n "${_hyp_custom_name:-}" ]; then
		_hyp_vm_run_create "${_guest_id}" --name "${_vm_name}" "$@"
	elif [ -n "${_hyp_custom_distro:-}" ]; then
		_hyp_vm_run_create "${_guest_id}" --distro "${_hyp_custom_distro}" "$@"
	else
		_hyp_vm_run_create "${_guest_id}" "$@"
	fi
}

_hyp_vm_run_bootstrap() {
	local _guest_id="$1"
	local _vm_user="$2"
	local _vm_ip="$3"
	[ "$#" -ge 3 ] && shift 3
	local _boot_script=""
	_boot_script="$(_hyp_find_setup_vm_tool "bootstrap.sh" || true)"
	if [ -z "${_boot_script}" ]; then
		_ui_err "Bootstrapper 'common/vm/bootstrap.sh' não encontrado no Setup."
		return 1
	fi
	sh "${_boot_script}" "${_guest_id}" "${_vm_user}" "${_vm_ip}" "$@"
}

_hyp_vm_ensure_exists() {
	local _hos="$1" _gid="$2" _lbl="$3"
	local _hyp_resolved_vm="${_vm_name}"
	_hyp_vm_require_or_prompt "${_hos}" "${_gid}" "${_lbl}" "${_vm_name}" || return 1
	if [ -n "${_hyp_resolved_vm}" ] && [ "${_hyp_resolved_vm}" != "${_vm_name}" ]; then
		_vm_name="${_hyp_resolved_vm}"
		_vm_user="$(_hyp_resolve_vm_user "${_gid}" "${_vm_name}")"
		_vm_ip="$(_hyp_resolve_vm_ip "${_gid}" "${_vm_name}")"
	fi
}

### ================================
### BACKEND FREEBSD BHYVE
### ================================
_hyp_bhyve_dispatch() {
	local _guest_id="$1"
	local _label="$2"
	local _vm_name="$3"
	local _vm_user="$4"
	local _vm_ip="$5"
	local _action="${6:-}"
	local _hyp_bhyve_sync_pwd=0
	local _tool=""
	[ "$#" -ge 6 ] && shift 6

	case "${_action}" in
		create|init)
			_hyp_vm_run_create_resolved "${_guest_id}" "${_vm_name}" "$@"
			;;
		bootstrap)
			_hyp_vm_ensure_exists "freebsd" "${_guest_id}" "${_label}" || return 1
			_vm_ip="$(_hyp_resolve_vm_ip "${_guest_id}" "${_vm_name}")"
			[ -n "${_vm_ip}" ] || { _ui_err "${_label}: IP não configurado."; return 1; }
			_hyp_bhyve_ensure_up "${_label}" "${_vm_name}" "${_vm_ip}" "${_vm_user}"
			_hyp_vm_run_bootstrap "${_guest_id}" "${_vm_user}" "${_vm_ip}" "$@"
			;;
		destroy|rm|delete)
			case "${1:-}" in
				""|-*) ;;
				*) _vm_name="$1"; shift 1; _vm_ip="$(_hyp_resolve_vm_ip "${_guest_id}" "${_vm_name}")" ;;
			esac
			if [ ! -d "${VM_ROOT:-/zroot/vm}/${_vm_name}" ]; then
				_hyp_vm_require_existing "freebsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			fi
			_tool="$(_hyp_find_setup_vm_tool "backend-bhyve.sh" || true)"
			if [ -n "${_tool}" ]; then
				if [ -n "${_vm_ip}" ]; then
					sh "${_tool}" destroy "${_vm_name}" --ip "${_vm_ip}" "$@"
				else
					sh "${_tool}" destroy "${_vm_name}" "$@"
				fi
			else
				_as_root vm destroy -f "${_vm_name}" 2> "/dev/null" || _as_root vm destroy "${_vm_name}"
			fi
			;;
		snapshot|snap)
			_hyp_vm_require_existing "freebsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_tool="$(_hyp_find_setup_vm_tool "backend-bhyve.sh" || true)"
			if [ -n "${_tool}" ]; then
				sh "${_tool}" snapshot "${_vm_name}" "$@"
			else
				_ui_err "Gerenciador de snapshot Bhyve não encontrado no Setup."
				return 1
			fi
			;;
		ip)
			_hyp_vm_require_existing "freebsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			printf '%s\n' "${_vm_ip:-desconhecido}"
			;;
		--start|-s|start|up)
			_hyp_vm_ensure_exists "freebsd" "${_guest_id}" "${_label}" || return 1
			_vm_ip="$(_hyp_resolve_vm_ip "${_guest_id}" "${_vm_name}")"
			_ui_step "Iniciando VM ${_label} no Bhyve (${_vm_name})..."
			if command -v _as_root > "/dev/null" 2>&1; then
				_as_root vm start "${_vm_name}" > "/dev/null" 2>&1 || true
			else
				sudo vm start "${_vm_name}" > "/dev/null" 2>&1 || true
			fi
			_hyp_bhyve_ensure_up "${_label}" "${_vm_name}" "${_vm_ip}" "${_vm_user}" || return 1
			if [ "$#" -gt 0 ]; then
				_hyp_ssh_connect "${_vm_user}" "${_vm_ip}" "$@"
			else
				_ui_ok "VM ${_label} (${_vm_name}) iniciada e pronta para conexões!"
			fi
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_vm_require_existing "freebsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_ui_step "Desligando VM ${_label} no Bhyve (${_vm_name})..."
			if [ "${_guest_id}" = "ix" ] && [ -n "${_vm_ip}" ]; then
				ssh -x -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=accept-new "${_vm_user}@${_vm_ip}" "pfexec poweroff" > "/dev/null" 2>&1 || true
			fi
			_as_root vm stop "${_vm_name}" > "/dev/null" 2>&1 || true
			local _stop_wait=0
			while [ "${_stop_wait}" -lt 35 ]; do
				if ! _as_root vm list 2> "/dev/null" | awk -v v="${_vm_name}" '$1 == v { print $0 }' | grep -qiE "Running|Locked" && ! pgrep -f "bhyve.*${_vm_name}" > "/dev/null" 2>&1; then
					break
				fi
				sleep 1
				_stop_wait=$(( _stop_wait + 1 ))
			done
			if _as_root vm list 2> "/dev/null" | awk -v v="${_vm_name}" '$1 == v { print $0 }' | grep -qiE "Running|Locked" || pgrep -f "bhyve.*${_vm_name}" > "/dev/null" 2>&1; then
				_as_root vm poweroff -f "${_vm_name}" > "/dev/null" 2>&1 || true
				[ -e "/dev/vmm/${_vm_name}" ] && _as_root bhyvectl --destroy --vm="${_vm_name}" > "/dev/null" 2>&1 || true
				_as_root rm -f "${VM_ROOT:-/zroot/vm}/${_vm_name}/run.lock" 2> "/dev/null" || true
			fi
			;;
		--restart|-r|restart|reboot)
			_hyp_vm_require_existing "freebsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_ui_step "Reiniciando VM ${_label} no Bhyve (${_vm_name})..."
			_as_root vm restart "${_vm_name}"
			;;
		--list|-l|list|ps|-ps|--ps)
			local _flt="${_guest_id}"
			[ "${1:-}" = "-a" ] || [ "${1:-}" = "--all" ] && _flt="all"
			_hyp_list_vms_table "freebsd" "${_flt}"
			;;
		--status|status|info)
			if [ "${_hyp_target_scoped:-0}" -eq 1 ]; then _as_root vm info "${_vm_name}"; else _as_root vm list; fi
			;;
		--console|console)
			_hyp_vm_require_existing "freebsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_as_root vm console "${_vm_name}"
			;;
		ssh)
			_hyp_vm_ensure_exists "freebsd" "${_guest_id}" "${_label}" || return 1
			_vm_ip="$(_hyp_resolve_vm_ip "${_guest_id}" "${_vm_name}")"
			[ -n "${_vm_ip}" ] || { _ui_err "${_label}: host IP não configurado (defina via Vault ou variável de ambiente)."; return 1; }
			_hyp_bhyve_ensure_up "${_label}" "${_vm_name}" "${_vm_ip}" "${_vm_user}" || return 1
			_hyp_ssh_connect "${_vm_user}" "${_vm_ip}" "$@"
			;;
		"")
			_hyp_vm_ensure_exists "freebsd" "${_guest_id}" "${_label}" || return 1
			_vm_ip="$(_hyp_resolve_vm_ip "${_guest_id}" "${_vm_name}")"
			[ -n "${_vm_ip}" ] || { _ui_err "${_label}: host IP não configurado (defina via Vault ou variável de ambiente)."; return 1; }
			_hyp_bhyve_ensure_up "${_label}" "${_vm_name}" "${_vm_ip}" "${_vm_user}" || return 1
			_hyp_ssh_connect "${_vm_user}" "${_vm_ip}"
			;;
		*)
			_hyp_vm_ensure_exists "freebsd" "${_guest_id}" "${_label}" || return 1
			_vm_ip="$(_hyp_resolve_vm_ip "${_guest_id}" "${_vm_name}")"
			[ -n "${_vm_ip}" ] || { _ui_err "${_label}: host IP não configurado (defina via Vault ou variável de ambiente)."; return 1; }
			_hyp_bhyve_ensure_up "${_label}" "${_vm_name}" "${_vm_ip}" "${_vm_user}" || return 1
			_hyp_ssh_connect "${_vm_user}" "${_vm_ip}" "${_action}" "$@"
			;;
	esac
}

### ================================
### BACKEND LINUX KVM
### ================================
_hyp_kvm_dispatch() {
	local _guest_id="$1"
	local _label="$2"
	local _vm_name="$3"
	local _vm_user="$4"
	local _vm_ip="$5"
	local _action="${6:-}"
	local _target_ip="" _tool=""
	local _hyp_bhyve_sync_pwd=0
	[ "$#" -ge 6 ] && shift 6

	case "${_action}" in
		create|init)
			_hyp_vm_run_create_resolved "${_guest_id}" "${_vm_name}" "$@"
			return $?
			;;
		bootstrap)
			_hyp_vm_ensure_exists "linux" "${_guest_id}" "${_label}" || return 1
			_hyp_kvm_ensure_up "${_label}" "${_vm_name}" "${_vm_ip}"
			_target_ip="$(_hyp_resolve_kvm_ip "${_vm_name}" "${_vm_ip}")"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido via domifaddr/env."; return 1; }
			_hyp_vm_run_bootstrap "${_guest_id}" "${_vm_user}" "${_target_ip}" "$@"
			return $?
			;;
	esac

	if ! command -v virsh > "/dev/null" 2>&1; then
		_ui_err "virsh (libvirt) não encontrado. Instale o stack QEMU/KVM ou execute setup virtualization."
		return 1
	fi

	case "${_action}" in
		destroy|rm|delete)
			case "${1:-}" in
				""|-*) ;;
				*) _vm_name="$1"; shift 1 ;;
			esac
			_hyp_vm_require_existing "linux" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_tool="$(_hyp_find_setup_vm_tool "backend-kvm.sh" || true)"
			if [ -n "${_tool}" ]; then
				sh "${_tool}" destroy "${_vm_name}" "$@"
			else
				_hyp_virsh_cmd destroy "${_vm_name}" 2> "/dev/null" || true
				_hyp_virsh_cmd undefine "${_vm_name}" --nvram --remove-all-storage 2> "/dev/null" || _hyp_virsh_cmd undefine "${_vm_name}"
			fi
			;;
		snapshot|snap)
			_hyp_vm_require_existing "linux" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			local _snap_name="${1:-snap-$(date +%Y%m%d-%H%M%S)}"
			_hyp_virsh_cmd snapshot-create-as "${_vm_name}" "${_snap_name}"
			;;
		ip)
			_hyp_vm_require_existing "linux" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_target_ip="$(_hyp_resolve_kvm_ip "${_vm_name}" "${_vm_ip}")"
			printf '%s\n' "${_target_ip:-desconhecido}"
			;;
		--start|-s|start|up)
			_hyp_vm_ensure_exists "linux" "${_guest_id}" "${_label}" || return 1
			_ui_step "Iniciando VM ${_label} no KVM (${_vm_name})..."
			_hyp_virsh_cmd start "${_vm_name}"
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_vm_require_existing "linux" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_ui_step "Desligando VM ${_label} no KVM (${_vm_name})..."
			_hyp_virsh_cmd shutdown "${_vm_name}" 2> "/dev/null" || _hyp_virsh_cmd destroy "${_vm_name}" 2> "/dev/null" || true
			;;
		--restart|-r|restart|reboot)
			_hyp_vm_require_existing "linux" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_ui_step "Reiniciando VM ${_label} no KVM (${_vm_name})..."
			_hyp_virsh_cmd reboot "${_vm_name}"
			;;
		--list|-l|list|ps|-ps|--ps)
			local _flt="${_guest_id}"
			[ "${1:-}" = "-a" ] || [ "${1:-}" = "--all" ] && _flt="all"
			_hyp_list_vms_table "linux" "${_flt}"
			;;
		--status|status|info)
			_hyp_virsh_cmd dominfo "${_vm_name}" 2> "/dev/null" || _hyp_virsh_cmd list --all
			_hyp_virsh_cmd domifaddr "${_vm_name}" 2> "/dev/null" || true
			;;
		--console|console)
			_hyp_vm_require_existing "linux" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_hyp_virsh_cmd console "${_vm_name}"
			;;
		ssh)
			_hyp_vm_ensure_exists "linux" "${_guest_id}" "${_label}" || return 1
			_hyp_kvm_ensure_up "${_label}" "${_vm_name}" "${_vm_ip}"
			_target_ip="$(_hyp_resolve_kvm_ip "${_vm_name}" "${_vm_ip}")"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido via domifaddr/env."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}" "$@"
			;;
		"")
			_hyp_vm_ensure_exists "linux" "${_guest_id}" "${_label}" || return 1
			_hyp_kvm_ensure_up "${_label}" "${_vm_name}" "${_vm_ip}"
			_target_ip="$(_hyp_resolve_kvm_ip "${_vm_name}" "${_vm_ip}")"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido via domifaddr/env."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}"
			;;
		*)
			_hyp_vm_ensure_exists "linux" "${_guest_id}" "${_label}" || return 1
			_hyp_kvm_ensure_up "${_label}" "${_vm_name}" "${_vm_ip}"
			_target_ip="$(_hyp_resolve_kvm_ip "${_vm_name}" "${_vm_ip}")"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido via domifaddr/env."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}" "${_action}" "$@"
			;;
	esac
}

### ================================
### BACKEND MACOS E NETBSD QEMU
### ================================
_hyp_qemu_dispatch() {
	local _guest_id="$1"
	local _label="$2"
	local _vm_name="$3"
	local _vm_user="$4"
	local _vm_ip="$5"
	local _action="${6:-}"
	local _tool="" _hyp_ssh_port="22" _target_ip="${_vm_ip:-127.0.0.1}"
	[ "$#" -ge 6 ] && shift 6

	if [ "${_action}" = "create" ] || [ "${_action}" = "init" ]; then
		_hyp_vm_run_create_resolved "${_guest_id}" "${_vm_name}" "$@"
		return $?
	fi

	_tool="$(_hyp_find_setup_vm_tool "backend-qemu.sh" || true)"
	if [ -z "${_tool}" ]; then
		_ui_err "Backend QEMU 'common/vm/backend-qemu.sh' não encontrado no Setup."
		return 1
	fi

	local _q_os="$(_hyp_get_os)"
	case "${_action}" in
		--start|-s|start|up)
			_hyp_vm_ensure_exists "${_q_os}" "${_guest_id}" "${_label}" || return 1
			sh "${_tool}" start "${_vm_name}" "${_guest_id}"
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_vm_require_existing "${_q_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			sh "${_tool}" stop "${_vm_name}"
			;;
		--restart|-r|restart|reboot)
			_hyp_vm_require_existing "${_q_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			sh "${_tool}" restart "${_vm_name}" "${_guest_id}"
			;;
		--list|-l|list|ps|-ps|--ps)
			local _flt="${_guest_id}"
			[ "${1:-}" = "-a" ] || [ "${1:-}" = "--all" ] && _flt="all"
			_hyp_list_vms_table "${_q_os}" "${_flt}"
			;;
		--status|status|info)         sh "${_tool}" status "${_vm_name}" ;;
		--console|console)
			_hyp_vm_require_existing "${_q_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			sh "${_tool}" console "${_vm_name}"
			;;
		destroy|rm|delete)
			case "${1:-}" in
				""|-*) ;;
				*) _vm_name="$1"; shift 1 ;;
			esac
			if [ ! -d "${XDG_DATA_HOME:-${HOME}/.local/share}/vms/${_vm_name}" ]; then
				_hyp_vm_require_existing "${_q_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			fi
			sh "${_tool}" destroy "${_vm_name}" "$@"
			;;
		snapshot|snap)
			_hyp_vm_require_existing "${_q_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			sh "${_tool}" snapshot "${_vm_name}" "$@"
			;;
		ip)                          _hyp_vm_require_existing "${_q_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1; sh "${_tool}" ip "${_vm_name}" "${_guest_id}" ;;
		bootstrap)
			_hyp_vm_ensure_exists "${_q_os}" "${_guest_id}" "${_label}" || return 1
			sh "${_tool}" ensure "${_vm_name}" "${_guest_id}" || return 1
			_hyp_ssh_port="$(sh "${_tool}" port "${_vm_name}" "${_guest_id}" 2> "/dev/null" || echo 22)"
			_hyp_vm_run_bootstrap "${_guest_id}" "${_vm_user}" "${_target_ip}" --port "${_hyp_ssh_port}" "$@"
			;;
		ssh)
			_hyp_vm_ensure_exists "${_q_os}" "${_guest_id}" "${_label}" || return 1
			sh "${_tool}" ensure "${_vm_name}" "${_guest_id}" || return 1
			_hyp_ssh_port="$(sh "${_tool}" port "${_vm_name}" "${_guest_id}" 2> "/dev/null" || echo 22)"
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}" "$@"
			;;
		"")
			_hyp_vm_ensure_exists "${_q_os}" "${_guest_id}" "${_label}" || return 1
			sh "${_tool}" ensure "${_vm_name}" "${_guest_id}" || return 1
			_hyp_ssh_port="$(sh "${_tool}" port "${_vm_name}" "${_guest_id}" 2> "/dev/null" || echo 22)"
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}"
			;;
		*)
			_hyp_vm_ensure_exists "${_q_os}" "${_guest_id}" "${_label}" || return 1
			sh "${_tool}" ensure "${_vm_name}" "${_guest_id}" || return 1
			_hyp_ssh_port="$(sh "${_tool}" port "${_vm_name}" "${_guest_id}" 2> "/dev/null" || echo 22)"
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}" "${_action}" "$@"
			;;
	esac
}

### ================================
### BACKEND OPENBSD VMM
### ================================
_hyp_vmm_dispatch() {
	local _guest_id="$1"
	local _label="$2"
	local _vm_name="$3"
	local _vm_user="$4"
	local _vm_ip="$5"
	local _action="${6:-}"
	local _tool="" _target_ip="${_vm_ip}"
	[ "$#" -ge 6 ] && shift 6

	case "${_action}" in
		create|init)
			_hyp_vm_run_create_resolved "${_guest_id}" "${_vm_name}" "$@"
			return $?
			;;
		destroy|rm|delete)
			case "${1:-}" in
				""|-*) ;;
				*) _vm_name="$1"; shift 1 ;;
			esac
			_hyp_vm_require_existing "openbsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_tool="$(_hyp_find_setup_vm_tool "backend-vmm.sh" || true)"
			if [ -n "${_tool}" ]; then
				sh "${_tool}" destroy "${_vm_name}" "$@"
			else
				_as_root vmctl stop -f "${_vm_name}" 2> "/dev/null" || true
			fi
			return $?
			;;
	esac

	if ! command -v vmctl > "/dev/null" 2>&1; then
		_ui_err "vmctl (OpenBSD vmm) não encontrado."
		return 1
	fi

	case "${_action}" in
		--start|-s|start|up)
			_hyp_vm_ensure_exists "openbsd" "${_guest_id}" "${_label}" || return 1
			_as_root vmctl start "${_vm_name}"
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_vm_require_existing "openbsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_as_root vmctl stop "${_vm_name}"
			;;
		--restart|-r|restart|reboot)
			_hyp_vm_require_existing "openbsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_as_root vmctl stop "${_vm_name}" 2> "/dev/null" || true; _as_root vmctl start "${_vm_name}"
			;;
		--list|-l|list|ps|-ps|--ps)
			local _flt="${_guest_id}"
			[ "${1:-}" = "-a" ] || [ "${1:-}" = "--all" ] && _flt="all"
			_hyp_list_vms_table "openbsd" "${_flt}"
			;;
		--status|status|info) if [ "${_hyp_target_scoped:-0}" -eq 1 ]; then _as_root vmctl status "${_vm_name}"; else _as_root vmctl status; fi ;;
		--console|console)
			_hyp_vm_require_existing "openbsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_as_root vmctl console "${_vm_name}"
			;;
		ip)
			_hyp_vm_require_existing "openbsd" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_tool="$(_hyp_find_setup_vm_tool "backend-vmm.sh" || true)"
			if [ -n "${_tool}" ]; then
				sh "${_tool}" ip "${_vm_name}"
			else
				printf '%s\n' "${_target_ip:-desconhecido}"
			fi
			;;
		bootstrap)
			_hyp_vm_ensure_exists "openbsd" "${_guest_id}" "${_label}" || return 1
			_target_ip="${_vm_ip}"
			[ -z "${_target_ip}" ] && _tool="$(_hyp_find_setup_vm_tool "backend-vmm.sh" || true)" && [ -n "${_tool}" ] && _target_ip="$(sh "${_tool}" ip "${_vm_name}" 2> "/dev/null" || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido."; return 1; }
			_hyp_vm_run_bootstrap "${_guest_id}" "${_vm_user}" "${_target_ip}" "$@"
			;;
		ssh)
			_hyp_vm_ensure_exists "openbsd" "${_guest_id}" "${_label}" || return 1
			_target_ip="${_vm_ip}"
			[ -z "${_target_ip}" ] && _tool="$(_hyp_find_setup_vm_tool "backend-vmm.sh" || true)" && [ -n "${_tool}" ] && _target_ip="$(sh "${_tool}" ip "${_vm_name}" 2> "/dev/null" || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}" "$@"
			;;
		"")
			_hyp_vm_ensure_exists "openbsd" "${_guest_id}" "${_label}" || return 1
			_target_ip="${_vm_ip}"
			[ -z "${_target_ip}" ] && _tool="$(_hyp_find_setup_vm_tool "backend-vmm.sh" || true)" && [ -n "${_tool}" ] && _target_ip="$(sh "${_tool}" ip "${_vm_name}" 2> "/dev/null" || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}"
			;;
		*)
			_hyp_vm_ensure_exists "openbsd" "${_guest_id}" "${_label}" || return 1
			_target_ip="${_vm_ip}"
			[ -z "${_target_ip}" ] && _tool="$(_hyp_find_setup_vm_tool "backend-vmm.sh" || true)" && [ -n "${_tool}" ] && _target_ip="$(sh "${_tool}" ip "${_vm_name}" 2> "/dev/null" || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}" "${_action}" "$@"
			;;
	esac
}

### ================================
### BACKEND WINDOWS HYPER-V
### ================================
_hyp_hyperv_dispatch() {
	local _guest_id="$1"
	local _label="$2"
	local _vm_name="$3"
	local _vm_user="$4"
	local _vm_ip="$5"
	local _action="${6:-}"
	[ "$#" -ge 6 ] && shift 6

	if [ "${_action}" = "create" ] || [ "${_action}" = "init" ]; then
		_hyp_vm_run_create_resolved "${_guest_id}" "${_vm_name}" "$@"
		return $?
	fi

	local _ps_exe="" _ps_script="" _win_script="" _target_ip="${_vm_ip}"
	_ps_exe="$(_hyp_find_pwsh || true)"
	_ps_script="$(_hyp_find_setup_vm_tool "backend-hyperv.ps1" || true)"
	if [ -z "${_ps_exe}" ] || [ -z "${_ps_script}" ]; then
		_ui_err "PowerShell ou 'common/vm/backend-hyperv.ps1' não encontrado."
		return 1
	fi
	_win_script="${_ps_script}"
	command -v cygpath > "/dev/null" 2>&1 && _win_script="$(cygpath -w "${_ps_script}" 2> "/dev/null" || echo "${_ps_script}")"

	case "${_action}" in
		--start|-s|start|up)
			_hyp_vm_ensure_exists "windows" "${_guest_id}" "${_label}" || return 1
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" start "${_vm_name}"
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_vm_require_existing "windows" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" stop "${_vm_name}"
			;;
		--restart|-r|restart|reboot)
			_hyp_vm_require_existing "windows" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" restart "${_vm_name}"
			;;
		--list|-l|list|ps|-ps|--ps)
			local _flt="${_guest_id}"
			[ "${1:-}" = "-a" ] || [ "${1:-}" = "--all" ] && _flt="all"
			_hyp_list_vms_table "windows" "${_flt}"
			;;
		--status|status|info) "${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" status "${_vm_name}" ;;
		--console|console)
			_hyp_vm_require_existing "windows" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" console "${_vm_name}"
			;;
		destroy|rm|delete)
			case "${1:-}" in
				""|-*) ;;
				*) _vm_name="$1"; shift 1 ;;
			esac
			_hyp_vm_require_existing "windows" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" destroy "${_vm_name}" "$@"
			;;
		snapshot|snap)
			_hyp_vm_require_existing "windows" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" snapshot "${_vm_name}" "$@"
			;;
		ip)                          _hyp_vm_require_existing "windows" "${_guest_id}" "${_label}" "${_vm_name}" || return 1; "${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" ip "${_vm_name}" ;;
		bootstrap)
			_hyp_vm_ensure_exists "windows" "${_guest_id}" "${_label}" || return 1
			_target_ip="${_vm_ip}"
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" ensure "${_vm_name}" > "/dev/null" 2>&1 || true
			[ -z "${_target_ip}" ] && _target_ip="$("${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" ip "${_vm_name}" 2> "/dev/null" | tr -d '\r' | head -n 1 || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido no Hyper-V."; return 1; }
			_hyp_vm_run_bootstrap "${_guest_id}" "${_vm_user}" "${_target_ip}" "$@"
			;;
		ssh)
			_hyp_vm_ensure_exists "windows" "${_guest_id}" "${_label}" || return 1
			_target_ip="${_vm_ip}"
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" ensure "${_vm_name}" > "/dev/null" 2>&1 || true
			[ -z "${_target_ip}" ] && _target_ip="$("${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" ip "${_vm_name}" 2> "/dev/null" | tr -d '\r' | head -n 1 || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido no Hyper-V."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}" "$@"
			;;
		"")
			_hyp_vm_ensure_exists "windows" "${_guest_id}" "${_label}" || return 1
			_target_ip="${_vm_ip}"
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" ensure "${_vm_name}" > "/dev/null" 2>&1 || true
			[ -z "${_target_ip}" ] && _target_ip="$("${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" ip "${_vm_name}" 2> "/dev/null" | tr -d '\r' | head -n 1 || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido no Hyper-V."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}"
			;;
		*)
			_hyp_vm_ensure_exists "windows" "${_guest_id}" "${_label}" || return 1
			_target_ip="${_vm_ip}"
			"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" ensure "${_vm_name}" > "/dev/null" 2>&1 || true
			[ -z "${_target_ip}" ] && _target_ip="$("${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -File "${_win_script}" ip "${_vm_name}" 2> "/dev/null" | tr -d '\r' | head -n 1 || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido no Hyper-V."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}" "${_action}" "$@"
			;;
	esac
}

### ================================
### BACKEND ILLUMOS OMNIOS BHYVE
### ================================
_hyp_illumos_bhyve_dispatch() {
	local _guest_id="$1"
	local _label="$2"
	local _vm_name="$3"
	local _vm_user="$4"
	local _vm_ip="$5"
	local _action="${6:-}"
	local _hyp_bhyve_sync_pwd=0
	local _tool=""
	[ "$#" -ge 6 ] && shift 6

	case "${_action}" in
		create|init)
			_hyp_vm_run_create_resolved "${_guest_id}" "${_vm_name}" "$@"
			;;
		bootstrap)
			_hyp_vm_ensure_exists "illumos" "${_guest_id}" "${_label}" || return 1
			[ -n "${_vm_ip}" ] || { _ui_err "${_label}: IP não configurado."; return 1; }
			_hyp_vm_run_bootstrap "${_guest_id}" "${_vm_user}" "${_vm_ip}" "$@"
			;;
		destroy|rm|delete)
			case "${1:-}" in
				""|-*) ;;
				*) _vm_name="$1"; shift 1 ;;
			esac
			_hyp_vm_require_existing "illumos" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_tool="$(_hyp_find_setup_vm_tool "backend-illumos-bhyve.sh" || true)"
			if [ -n "${_tool}" ]; then
				sh "${_tool}" destroy "${_vm_name}" "$@"
			elif command -v zadm > "/dev/null" 2>&1; then
				_as_root zadm poweroff "${_vm_name}" 2> "/dev/null" || true
				_as_root zadm delete -f "${_vm_name}"
			else
				_as_root zoneadm -z "${_vm_name}" halt 2> "/dev/null" || true
				_as_root zoneadm -z "${_vm_name}" uninstall -F 2> "/dev/null" || true
				_as_root zonecfg -z "${_vm_name}" delete -F
			fi
			;;
		snapshot|snap)
			_hyp_vm_require_existing "illumos" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_tool="$(_hyp_find_setup_vm_tool "backend-illumos-bhyve.sh" || true)"
			[ -n "${_tool}" ] && sh "${_tool}" snapshot "${_vm_name}" "$@" || { _ui_err "Backend OmniOS bhyve não encontrado no Setup."; return 1; }
			;;
		ip)
			_hyp_vm_require_existing "illumos" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			printf '%s\n' "${_vm_ip:-desconhecido}"
			;;
		--start|-s|start|up)
			_hyp_vm_ensure_exists "illumos" "${_guest_id}" "${_label}" || return 1
			_ui_step "Iniciando VM ${_label} no OmniOS bhyve (${_vm_name})..."
			if command -v zadm > "/dev/null" 2>&1; then _as_root zadm start "${_vm_name}"; else _as_root zoneadm -z "${_vm_name}" boot; fi
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_vm_require_existing "illumos" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_ui_step "Desligando VM ${_label} no OmniOS bhyve (${_vm_name})..."
			if command -v zadm > "/dev/null" 2>&1; then _as_root zadm stop "${_vm_name}" || _as_root zadm poweroff "${_vm_name}"; else _as_root zoneadm -z "${_vm_name}" shutdown || _as_root zoneadm -z "${_vm_name}" halt; fi
			;;
		--restart|-r|restart|reboot)
			_hyp_vm_require_existing "illumos" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_ui_step "Reiniciando VM ${_label} no OmniOS bhyve (${_vm_name})..."
			if command -v zadm > "/dev/null" 2>&1; then _as_root zadm reboot "${_vm_name}"; else _as_root zoneadm -z "${_vm_name}" reboot; fi
			;;
		--list|-l|list|ps|-ps|--ps)
			local _flt="${_guest_id}"
			[ "${1:-}" = "-a" ] || [ "${1:-}" = "--all" ] && _flt="all"
			_hyp_list_vms_table "illumos" "${_flt}"
			;;
		--status|status|info)
			if [ "${_hyp_target_scoped:-0}" -eq 1 ]; then
				if command -v zadm > "/dev/null" 2>&1; then _as_root zadm show "${_vm_name}"; else zoneadm -z "${_vm_name}" list -v; fi
			elif command -v zadm > "/dev/null" 2>&1; then
				_as_root zadm list
			else
				zoneadm list -cv
			fi
			;;
		--console|console)
			_hyp_vm_require_existing "illumos" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			if command -v zadm > "/dev/null" 2>&1; then _as_root zadm console "${_vm_name}"; else _as_root zlogin -C "${_vm_name}"; fi
			;;
		ssh)
			_hyp_vm_ensure_exists "illumos" "${_guest_id}" "${_label}" || return 1
			[ -n "${_vm_ip}" ] || { _ui_err "${_label}: host IP não configurado."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_vm_ip}" "$@"
			;;
		"")
			_hyp_vm_ensure_exists "illumos" "${_guest_id}" "${_label}" || return 1
			[ -n "${_vm_ip}" ] || { _ui_err "${_label}: host IP não configurado."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_vm_ip}"
			;;
		*)
			_hyp_vm_ensure_exists "illumos" "${_guest_id}" "${_label}" || return 1
			[ -n "${_vm_ip}" ] || { _ui_err "${_label}: host IP não configurado."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_vm_ip}" "${_action}" "$@"
			;;
	esac
}

### ================================
### BACKEND MACOS VIRTUALIZATION
### ================================
_hyp_macos_vz_dispatch() {
	local _guest_id="$1"
	local _label="$2"
	local _vm_name="$3"
	local _vm_user="$4"
	local _vm_ip="$5"
	local _action="${6:-}"
	local _tool="" _target_ip=""
	[ "$#" -ge 6 ] && shift 6

	if [ "${_action}" = "create" ] || [ "${_action}" = "init" ]; then
		_hyp_vm_run_create_resolved "${_guest_id}" "${_vm_name}" "$@"
		return $?
	fi

	_tool="$(_hyp_find_setup_vm_tool "backend-macos-vz.sh" || true)"
	[ -n "${_tool}" ] || { _ui_err "Backend macOS 'common/vm/backend-macos-vz.sh' não encontrado no Setup."; return 1; }

	case "${_action}" in
		--start|-s|start|up)
			_hyp_vm_ensure_exists "macos" "${_guest_id}" "${_label}" || return 1
			sh "${_tool}" start "${_vm_name}"
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_vm_require_existing "macos" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			sh "${_tool}" stop "${_vm_name}"
			;;
		--restart|-r|restart|reboot)
			_hyp_vm_require_existing "macos" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			sh "${_tool}" restart "${_vm_name}"
			;;
		--list|-l|list|ps|-ps|--ps)
			local _flt="${_guest_id}"
			[ "${1:-}" = "-a" ] || [ "${1:-}" = "--all" ] && _flt="all"
			_hyp_list_vms_table "macos" "${_flt}"
			;;
		--status|status|info) sh "${_tool}" status "${_vm_name}" ;;
		--console|console)
			_hyp_vm_require_existing "macos" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			sh "${_tool}" console "${_vm_name}"
			;;
		destroy|rm|delete)
			case "${1:-}" in
				""|-*) ;;
				*) _vm_name="$1"; shift 1 ;;
			esac
			sh "${_tool}" destroy "${_vm_name}" "$@"
			;;
		ip) _hyp_vm_require_existing "macos" "${_guest_id}" "${_label}" "${_vm_name}" || return 1; sh "${_tool}" ip "${_vm_name}" ;;
		bootstrap)
			_hyp_vm_ensure_exists "macos" "${_guest_id}" "${_label}" || return 1
			sh "${_tool}" ensure "${_vm_name}" || return 1
			_target_ip="$(sh "${_tool}" ip "${_vm_name}" 2> "/dev/null" || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido."; return 1; }
			_hyp_vm_run_bootstrap "${_guest_id}" "${_vm_user}" "${_target_ip}" "$@"
			;;
		ssh)
			_hyp_vm_ensure_exists "macos" "${_guest_id}" "${_label}" || return 1
			sh "${_tool}" ensure "${_vm_name}" || return 1
			_target_ip="$(sh "${_tool}" ip "${_vm_name}" 2> "/dev/null" || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}" "$@"
			;;
		"")
			_hyp_vm_ensure_exists "macos" "${_guest_id}" "${_label}" || return 1
			sh "${_tool}" ensure "${_vm_name}" || return 1
			_target_ip="$(sh "${_tool}" ip "${_vm_name}" 2> "/dev/null" || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}"
			;;
		*)
			_hyp_vm_ensure_exists "macos" "${_guest_id}" "${_label}" || return 1
			sh "${_tool}" ensure "${_vm_name}" || return 1
			_target_ip="$(sh "${_tool}" ip "${_vm_name}" 2> "/dev/null" || true)"
			[ -n "${_target_ip}" ] || { _ui_err "${_label}: IP não resolvido."; return 1; }
			_hyp_ssh_connect "${_vm_user}" "${_target_ip}" "${_action}" "$@"
			;;
	esac
}

### ================================
### ROTEADOR UNIFICADO DE VMS
### ================================
_hyp_vm_dispatch() {
	local _guest_id="$1"
	local _label="$2"
	local _vm_name="$3"
	local _vm_user="$4"
	local _vm_ip="$5"
	[ "$#" -ge 5 ] && shift 5

	_hyp_require_bare_metal "${_guest_id}" || return 1

	local _host_os="$(_hyp_get_os)"
	case "${1:-}" in
		--gui|-g)
			if [ "${_host_os}" = "openbsd" ]; then
				_ui_err "OpenBSD vmm(4)/vmd(8) não suporta framebuffer gráfico (--gui); use modo --cli (serial)."
				return 1
			fi
			export VM_GUI=1
			shift 1
			;;
		--cli)
			export VM_GUI=0
			shift 1
			;;
	esac
	local _hyp_picked_vm="" _hyp_vm_was_picked=0 _hyp_target_scoped=0
	case "${1:-}" in
		create|init|--list|-l|list|ps|-ps|--ps|prune|clean) ;;
		destroy|rm|delete)
			case "${2:-}" in
				""|-*)
					_hyp_vm_pick_target "${_host_os}" "${_guest_id}" "${_vm_name}" "Qual VM remover?" || return 1
					_vm_name="${_hyp_picked_vm}"
					;;
			esac
			;;
		*)
			_hyp_vm_pick_target "${_host_os}" "${_guest_id}" "${_vm_name}" "Qual VM usar?" || return 1
			_vm_name="${_hyp_picked_vm}"
			;;
	esac
	if [ -n "${_hyp_picked_vm}" ]; then
		_vm_user="$(_hyp_resolve_vm_user "${_guest_id}" "${_vm_name}")"
		if [ "${_guest_id}" = "lx" ] && [ "${_hyp_custom_distro:-}" = "rocky" ] && [ "${_vm_user}" = "debian" ]; then
			_vm_user="${ROCKY_HOST_USER:-rocky}"
		fi
		_vm_ip="$(_hyp_resolve_vm_ip "${_guest_id}" "${_vm_name}")"
	fi
	if [ -n "${_hyp_custom_name:-}" ] || [ "${_hyp_vm_was_picked}" -eq 1 ]; then
		_hyp_target_scoped=1
	fi
	case "${1:-}" in
		prune|clean)
			_hyp_prune_all
			return $?
			;;
		gui|vnc)
			_hyp_vm_require_existing "${_host_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_hyp_vm_gui_open "${_host_os}" "${_guest_id}" "${_vm_name}"
			return $?
			;;
		clone)
			shift 1
			_hyp_vm_require_existing "${_host_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_hyp_vm_clone_op "${_host_os}" "${_guest_id}" "${_vm_name}" "$@"
			return $?
			;;
		resize)
			shift 1
			_hyp_vm_require_existing "${_host_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_hyp_vm_resize_op "${_host_os}" "${_vm_name}" "$@"
			return $?
			;;
		snapshot|snap)
			shift 1
			_hyp_vm_require_existing "${_host_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			_hyp_vm_snapshot_op "${_host_os}" "${_vm_name}" "$@"
			return $?
			;;
		push|pull|cp|forward|ports)
			local _op="$1"; shift 1
			_hyp_vm_require_existing "${_host_os}" "${_guest_id}" "${_label}" "${_vm_name}" || return 1
			local _tip="${_vm_ip}" _tport="22"
			if [ "${_host_os}" = "linux" ]; then
				_tip="$(_hyp_resolve_kvm_ip "${_vm_name}" "${_vm_ip}")"
			elif [ "${_host_os}" = "macos" ] && [ "${_guest_id}" = "mx" ]; then
				local _mtool="$(_hyp_find_setup_vm_tool "backend-macos-vz.sh" || true)"
				[ -n "${_mtool}" ] && _tip="$(sh "${_mtool}" ip "${_vm_name}" 2> "/dev/null" || true)"
			elif [ "${_host_os}" = "macos" ] || [ "${_host_os}" = "netbsd" ]; then
				local _qtool="$(_hyp_find_setup_vm_tool "backend-qemu.sh" || true)"
				_tip="127.0.0.1"
				[ -n "${_qtool}" ] && _tport="$(sh "${_qtool}" port "${_vm_name}" "${_guest_id}" 2> "/dev/null" || echo 22)"
			fi
			if [ "${_op}" = "forward" ] || [ "${_op}" = "ports" ]; then
				_hyp_vm_forward_op "${_vm_user}" "${_tip}" "${_tport}" "$@"
			else
				_hyp_vm_copy_op "${_op}" "${_vm_user}" "${_tip}" "${_tport}" "$@"
			fi
			return $?
			;;
	esac
	case "${_host_os}" in
		freebsd)       _hyp_bhyve_dispatch "${_guest_id}" "${_label}" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@" ;;
		illumos)       _hyp_illumos_bhyve_dispatch "${_guest_id}" "${_label}" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@" ;;
		linux)         _hyp_kvm_dispatch "${_guest_id}" "${_label}" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@" ;;
		macos)
			if [ "${_guest_id}" = "mx" ]; then
				_hyp_macos_vz_dispatch "${_guest_id}" "${_label}" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@"
			else
				_hyp_qemu_dispatch "${_guest_id}" "${_label}" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@"
			fi
			;;
		netbsd)        _hyp_qemu_dispatch "${_guest_id}" "${_label}" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@" ;;
		openbsd)       _hyp_vmm_dispatch "${_guest_id}" "${_label}" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@" ;;
		windows)       _hyp_hyperv_dispatch "${_guest_id}" "${_label}" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@" ;;
		*)
			_ui_err "Gerenciamento de VM '${_guest_id}' não suportado no sistema '${_host_os}'."
			return 1
			;;
	esac
}
