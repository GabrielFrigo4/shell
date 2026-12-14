# ----------------------------------------------------------------
# Library: Hypervisor & Container Operations (cp/snap/clone/fwd)
# ----------------------------------------------------------------

### ================================
### COPIA BIDIRECIONAL
### ================================
_hyp_vm_copy_op() {
	local _mode="$1" _user="$2" _ip="$3" _port="${4:-22}" _src="${5:-}" _dst="${6:-}"
	[ -n "${_src}" ] && [ -n "${_dst}" ] || { _ui_err "Uso: ${_mode} <origem> <destino> (em cp use ':' no lado remoto)"; return 1; }
	[ -n "${_ip}" ] || { _ui_err "IP da VM não resolvido para transferência."; return 1; }
	if [ "${_mode}" = "cp" ]; then
		case "${_src}" in
			:*) _mode="pull"; _src="${_src#:}" ;;
			*)
				case "${_dst}" in
					:*) _mode="push"; _dst="${_dst#:}" ;;
					*)  _ui_err "Em 'cp', marque o caminho remoto com ':' (ex: cp ./arq :/tmp/ ou cp :/tmp/arq .)."; return 1 ;;
				esac
				;;
		esac
	fi
	case "${_mode}" in
		push) scp -r -P "${_port}" -o StrictHostKeyChecking=accept-new "${_src}" "${_user}@${_ip}:${_dst}" ;;
		pull) scp -r -P "${_port}" -o StrictHostKeyChecking=accept-new "${_user}@${_ip}:${_src}" "${_dst}" ;;
	esac
}

_hyp_ct_copy_op() {
	local _engine="$1" _ct="$2" _mode="$3" _src="${4:-}" _dst="${5:-}" _root=""
	[ -n "${_src}" ] && [ -n "${_dst}" ] || { _ui_err "Uso: ${_mode} <origem> <destino> (em cp use ':' no lado do container)"; return 1; }
	if [ "${_mode}" = "cp" ]; then
		case "${_src}" in
			:*) _mode="pull"; _src="${_src#:}" ;;
			*)
				case "${_dst}" in
					:*) _mode="push"; _dst="${_dst#:}" ;;
					*)  _ui_err "Em 'cp', marque o caminho do container com ':' (ex: cp ./arq :/tmp/ ou cp :/tmp/arq .)."; return 1 ;;
				esac
				;;
		esac
	fi
	if [ "${_engine}" = "incus" ]; then
		case "${_mode}" in
			push) incus file push -r "${_src}" "${_ct}${_dst}" ;;
			pull) incus file pull -r "${_ct}${_src}" "${_dst}" ;;
		esac
		return $?
	fi
	case "${_engine}" in
		bastille)    _root="/usr/local/bastille/jails/${_ct}/root" ;;
		linuxulator) _root="/compat/linux-jails/${_ct}" ;;
		lxzone|zone) _root="/zones/${_ct}/root" ;;
		*) _ui_err "Cópia não suportada para engine '${_engine}'."; return 1 ;;
	esac
	[ -d "${_root}" ] || { _ui_err "Rootfs do container '${_ct}' não encontrado em ${_root}."; return 1; }
	case "${_mode}" in
		push) _as_root cp -R "${_src}" "${_root}/${_dst#/}" ;;
		pull) _as_root cp -R "${_root}/${_src#/}" "${_dst}" ;;
	esac
}

### ================================
### SNAPSHOTS COMPLETOS
### ================================
_hyp_vm_snapshot_op() {
	local _hos="$1" _vm="$2" _sub="${3:-create}" _snap="${4:-}"
	case "${_sub}" in
		list|ls|l) ;;
		restore|rollback|delete|rm) [ -n "${_snap}" ] || { _ui_err "Informe o nome do snapshot."; return 1; } ;;
		create) [ -n "${_snap}" ] || _snap="snap-$(date +%Y%m%d-%H%M%S)" ;;
		*) _snap="${_sub}"; _sub="create" ;;
	esac
	case "${_hos}" in
		freebsd)
			local _zroot="$(sysrc -qn vm_dir 2> "/dev/null" | sed 's|^zfs:||; s|^/||' || true)"
			[ -n "${_zroot}" ] || _zroot="zroot/vm"
			local _ds="${_zroot}/${_vm}"
			case "${_sub}" in
				list|ls|l) zfs list -t snapshot -r "${_ds}" ;;
				create)    _as_root zfs snapshot "${_ds}@${_snap}" && _ui_ok "Snapshot '${_ds}@${_snap}' criado!" ;;
				restore|rollback) _as_root vm stop "${_vm}" > "/dev/null" 2>&1 || true; _as_root zfs rollback -r "${_ds}@${_snap}" && _ui_ok "Rollback para '${_snap}' concluído!" ;;
				delete|rm) _as_root zfs destroy "${_ds}@${_snap}" && _ui_ok "Snapshot '${_snap}' removido!" ;;
			esac
			;;
		linux)
			case "${_sub}" in
				list|ls|l) _hyp_virsh_cmd snapshot-list "${_vm}" ;;
				create)    _hyp_virsh_cmd snapshot-create-as "${_vm}" "${_snap}" ;;
				restore|rollback) _hyp_virsh_cmd snapshot-revert "${_vm}" "${_snap}" ;;
				delete|rm) _hyp_virsh_cmd snapshot-delete "${_vm}" "${_snap}" ;;
			esac
			;;
		macos|netbsd)
			local _q="${XDG_DATA_HOME:-${HOME}/.local/share}/vms/${_vm}/disk0.qcow2"
			case "${_sub}" in
				list|ls|l) qemu-img snapshot -l "${_q}" ;;
				create)    qemu-img snapshot -c "${_snap}" "${_q}" ;;
				restore|rollback) qemu-img snapshot -a "${_snap}" "${_q}" ;;
				delete|rm) qemu-img snapshot -d "${_snap}" "${_q}" ;;
			esac
			;;
		illumos)
			local _pool="$(zpool list -H -o name 2> "/dev/null" | head -n 1 || echo "rpool")"
			local _ds="${_pool}/zones/${_vm}/root"
			case "${_sub}" in
				list|ls|l) zfs list -t snapshot -r "${_ds}" ;;
				create)    _as_root zfs snapshot "${_ds}@${_snap}" ;;
				restore|rollback) _as_root zfs rollback -r "${_ds}@${_snap}" ;;
				delete|rm) _as_root zfs destroy "${_ds}@${_snap}" ;;
			esac
			;;
		*) _ui_err "Snapshots indisponíveis em '${_hos}'."; return 1 ;;
	esac
}

### ================================
### TUNEL CLONE RESIZE GUI PRUNE
### ================================
_hyp_vm_forward_op() {
	local _user="$1" _ip="$2" _port="${3:-22}" _spec="${4:-}" _lp="" _rp=""
	[ -n "${_spec}" ] || { _ui_err "Uso: forward <porta|local:remota>"; return 1; }
	case "${_spec}" in
		*:*) _lp="${_spec%%:*}"; _rp="${_spec#*:}" ;;
		*)   _lp="${_spec}"; _rp="${_spec}" ;;
	esac
	_ui_step "Túnel SSH ativo 127.0.0.1:${_lp} -> ${_ip}:${_rp} (Ctrl+C para encerrar)..."
	ssh -N -L "127.0.0.1:${_lp}:127.0.0.1:${_rp}" -p "${_port}" -o ExitOnForwardFailure=yes "${_user}@${_ip}"
}

_hyp_vm_clone_op() {
	local _hos="$1" _gid="$2" _vm="$3" _new="${4:-}"
	[ -n "${_new}" ] || { _ui_err "Uso: clone <novo_nome>"; return 1; }
	case "${_hos}" in
		freebsd)
			local _zroot="$(sysrc -qn vm_dir 2> "/dev/null" | sed 's|^zfs:||; s|^/||' || true)"
			[ -n "${_zroot}" ] || _zroot="zroot/vm"
			local _snap="clone-$(date +%Y%m%d-%H%M%S)"
			_as_root zfs snapshot "${_zroot}/${_vm}@${_snap}" || return 1
			_as_root zfs clone "${_zroot}/${_vm}@${_snap}" "${_zroot}/${_new}" || return 1
			[ -f "/${_zroot}/${_new}/${_vm}.conf" ] && _as_root mv "/${_zroot}/${_new}/${_vm}.conf" "/${_zroot}/${_new}/${_new}.conf"
			_ui_ok "VM '${_vm}' clonada instantaneamente via ZFS CoW -> '${_new}'!"
			;;
		linux)
			_as_root virt-clone --connect "${LIBVIRT_DEFAULT_URI:-qemu:///system}" --original "${_vm}" --name "${_new}" --auto-clone
			;;
		macos|netbsd)
			local _base="${XDG_DATA_HOME:-${HOME}/.local/share}/vms"
			[ ! -d "${_base}/${_new}" ] || { _ui_err "Destino '${_new}' já existe."; return 1; }
			cp -R "${_base}/${_vm}" "${_base}/${_new}" && rm -f "${_base}/${_new}/qemu.pid"
			_ui_ok "VM '${_vm}' clonada -> '${_new}'!"
			;;
		*) _ui_err "Clone não suportado em '${_hos}'."; return 1 ;;
	esac
}

_hyp_vm_resize_op() {
	local _hos="$1" _vm="$2"; shift 2
	local _ram="" _cpus="" _disk=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--ram)  [ "$#" -ge 2 ] || return 1; _ram="$2"; shift 2 ;;
			--cpus) [ "$#" -ge 2 ] || return 1; _cpus="$2"; shift 2 ;;
			--disk) [ "$#" -ge 2 ] || return 1; _disk="$2"; shift 2 ;;
			*) _ui_err "Uso: resize [--ram 4G] [--cpus 4] [--disk +10G]"; return 1 ;;
		esac
	done
	case "${_hos}" in
		freebsd)
			local _cfg="${VM_ROOT:-/zroot/vm}/${_vm}/${_vm}.conf"
			[ -f "${_cfg}" ] || { _ui_err "Config '${_cfg}' não encontrada."; return 1; }
			[ -n "${_ram}" ] && _as_root sed -i '' -e "s/^memory=.*/memory=${_ram}/" "${_cfg}"
			[ -n "${_cpus}" ] && _as_root sed -i '' -e "s/^cpu=.*/cpu=${_cpus}/" "${_cfg}"
			[ -n "${_disk}" ] && _as_root truncate -s "${_disk}" "${VM_ROOT:-/zroot/vm}/${_vm}/disk0.img"
			_ui_ok "Recursos da VM '${_vm}' atualizados (reinicie se estava ligada)."
			;;
		linux)
			[ -n "${_cpus}" ] && _hyp_virsh_cmd setvcpus "${_vm}" "${_cpus}" --config --maximum 2> "/dev/null" || true
			[ -n "${_cpus}" ] && _hyp_virsh_cmd setvcpus "${_vm}" "${_cpus}" --config || true
			[ -n "${_ram}" ] && _hyp_virsh_cmd setmaxmem "${_vm}" "${_ram}" --config 2> "/dev/null" || true
			[ -n "${_ram}" ] && _hyp_virsh_cmd setmem "${_vm}" "${_ram}" --config || true
			[ -n "${_disk}" ] && _as_root qemu-img resize "/var/lib/libvirt/images/${_vm}.qcow2" "${_disk}"
			;;
		macos|netbsd)
			local _vdir="${XDG_DATA_HOME:-${HOME}/.local/share}/vms/${_vm}"
			[ -n "${_ram}" ] && sed -i.bak "s/^VM_RAM=.*/VM_RAM=\"${_ram}\"/" "${_vdir}/vm.env" 2> "/dev/null" || true
			[ -n "${_cpus}" ] && sed -i.bak "s/^VM_CPUS=.*/VM_CPUS=\"${_cpus}\"/" "${_vdir}/vm.env" 2> "/dev/null" || true
			[ -n "${_disk}" ] && qemu-img resize "${_vdir}/disk0.qcow2" "${_disk}"
			;;
		*) _ui_err "Resize não suportado em '${_hos}'."; return 1 ;;
	esac
}

_hyp_vm_gui_open() {
	local _hos="$1" _gid="$2" _vm="$3"
	if [ "${_hos}" = "openbsd" ]; then
		_ui_err "OpenBSD vmm(4)/vmd(8) não suporta framebuffer gráfico (--gui); use modo --cli (serial)."
		return 1
	fi
	case "${_hos}" in
		freebsd)
			local _vnc="$(_as_root vm info "${_vm}" 2> "/dev/null" | awk '/vnc:/ {print $2; exit}' || true)"
			[ -n "${_vnc}" ] || _vnc="127.0.0.1:5900"
			if command -v vncviewer > "/dev/null" 2>&1; then vncviewer "${_vnc}" &
			elif command -v remote-viewer > "/dev/null" 2>&1; then remote-viewer "vnc://${_vnc}" &
			else _ui_info "Conecte um cliente VNC em: ${_vnc}"; fi
			;;
		linux)
			if command -v virt-viewer > "/dev/null" 2>&1; then virt-viewer --connect "${LIBVIRT_DEFAULT_URI:-qemu:///system}" "${_vm}" &
			else _ui_info "Instale 'virt-viewer' ou conecte via SPICE/VNC em '${_vm}'."; fi
			;;
		windows) command -v vmconnect.exe > "/dev/null" 2>&1 && vmconnect.exe localhost "${_vm}" || _ui_info "Abra o Gerenciador do Hyper-V para '${_vm}'." ;;
		macos)   [ "${_gid}" = "mx" ] && { _tool="$(_hyp_find_setup_vm_tool "backend-macos-vz.sh" || true)"; [ -n "${_tool}" ] && VM_GUI=1 sh "${_tool}" console "${_vm}"; } || _ui_info "Use 'create --gui' no QEMU." ;;
		*)       _ui_info "Inicie a VM com '--gui' para habilitar o framebuffer." ;;
	esac
}

_hyp_prune_all() {
	local _cdir="${XDG_CACHE_HOME:-${HOME}/.cache}/vm-images"
	local _sdir="${XDG_STATE_HOME:-${HOME}/.local/state}/setup/vms"
	_ui_step "Limpando cache de imagens e estados órfãos..."
	[ -d "${_cdir}" ] && rm -rf "${_cdir:?}"/* && rmdir "${_cdir}" 2> "/dev/null" || true
	if [ -d "${_sdir}" ]; then
		find "${_sdir}" -type f -name '*.env' -exec rm -f {} + 2> "/dev/null" || true
	fi
	_ui_ok "Cache de imagens e estados temporários limpos!"
}
