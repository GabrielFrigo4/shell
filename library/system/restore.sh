# ----------------------------------------------------------------
# Library: Universal Multi-OS & Multi-FS Restore Points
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

### --------------------------------
### BACKEND DETECTION & ELEVATION
### --------------------------------
_rp_os() {
	_sys_get_os
}

_rp_virt_env() {
	_sys_get_virt_env
}

_rp_elev() {
	if [ "$(id -u 2> "/dev/null" || printf '1')" -eq 0 ]; then
		"$@"
	elif command -v _as_root > "/dev/null" 2>&1; then
		_as_root "$@"
	elif command -v doas > "/dev/null" 2>&1; then
		doas "$@"
	elif command -v sudo > "/dev/null" 2>&1; then
		sudo "$@"
	elif command -v pfexec > "/dev/null" 2>&1; then
		pfexec "$@"
	else
		"$@"
	fi
}

_rp_root_zfs() {
	command -v zfs > "/dev/null" 2>&1 || return 1
	zfs list -H -o name / 2> "/dev/null" | head -n 1 || true
}

_rp_is_btrfs_root() {
	_rpb_fstype="$(stat -f -c %T / 2> "/dev/null" || true)"
	if [ "${_rpb_fstype}" = "btrfs" ]; then
		unset _rpb_fstype
		return 0
	fi
	unset _rpb_fstype
	df -T / 2> "/dev/null" | awk 'NR == 2 { print $2 }' | grep -qx 'btrfs'
}

_rp_ps_bin() {
	for _rpps_bin in powershell.exe pwsh.exe pwsh powershell; do
		if command -v "${_rpps_bin}" > "/dev/null" 2>&1; then
			printf '%s\n' "${_rpps_bin}"
			unset _rpps_bin
			return 0
		fi
	done
	unset _rpps_bin
	return 1
}

_rp_win_is_admin() {
	if [ -n "${RESTORE_WIN_ADMIN_OVERRIDE:-}" ]; then
		[ "${RESTORE_WIN_ADMIN_OVERRIDE}" = "1" ]
		return $?
	fi
	if [ -n "${RESTORE_BACKEND_OVERRIDE:-}" ]; then
		return 0
	fi
	if command -v net.exe > "/dev/null" 2>&1; then
		net.exe session > "/dev/null" 2>&1
		return $?
	elif command -v net > "/dev/null" 2>&1; then
		net session > "/dev/null" 2>&1
		return $?
	fi
	return 1
}

_rp_detect_backend() {
	_rpd_venv="$(_rp_virt_env)"
	[ "${_rpd_venv}" = "bare-metal" ] || {
		unset _rpd_venv
		return 1
	}
	if [ -n "${RESTORE_BACKEND_OVERRIDE:-}" ]; then
		printf '%s\n' "${RESTORE_BACKEND_OVERRIDE}"
		unset _rpd_venv
		return 0
	fi

	_rpd_os="$(_rp_os)"
	_rpd_root_zfs=""
	_rpd_bectl=0
	_rpd_beadm=0
	_rpd_snapper=0
	_rpd_btrfs=0
	_rpd_tmutil=0
	_rpd_pwsh=0

	case "${_rpd_os}" in
		freebsd)
			_rpd_root_zfs="$(_rp_root_zfs || true)"
			command -v bectl > "/dev/null" 2>&1 && command -v zfs > "/dev/null" 2>&1 && _rpd_bectl=1
			;;
		illumos)
			_rpd_root_zfs="$(_rp_root_zfs || true)"
			command -v beadm > "/dev/null" 2>&1 && command -v zfs > "/dev/null" 2>&1 && _rpd_beadm=1
			;;
		linux)
			_rpd_root_zfs="$(_rp_root_zfs || true)"
			if [ -z "${_rpd_root_zfs}" ]; then
				if command -v snapper > "/dev/null" 2>&1 && [ -r "/etc/snapper/configs/root" -o -f "/etc/snapper/configs/root" ]; then
					_rpd_snapper=1
				elif command -v btrfs > "/dev/null" 2>&1 && _rp_is_btrfs_root; then
					_rpd_btrfs=1
				fi
			fi
			;;
		macos|darwin)
			command -v tmutil > "/dev/null" 2>&1 && _rpd_tmutil=1
			;;
		windows)
			_rp_ps_bin > "/dev/null" 2>&1 && _rpd_pwsh=1
			;;
		*)
			_rpd_root_zfs="$(_rp_root_zfs || true)"
			;;
	esac

	_rpd_res=""
	_rpd_rc=0
	_rpd_res="$(_sys_py restore detect-backend -- \
		"${_rpd_os}" "${_rpd_venv}" "" "${_rpd_root_zfs}" \
		"${_rpd_bectl}" "${_rpd_beadm}" "${_rpd_snapper}" \
		"${_rpd_btrfs}" "${_rpd_tmutil}" "${_rpd_pwsh}")" || _rpd_rc=$?
	[ -n "${_rpd_res}" ] && printf '%s\n' "${_rpd_res}"
	unset _rpd_venv _rpd_os _rpd_root_zfs _rpd_bectl _rpd_beadm _rpd_snapper _rpd_btrfs _rpd_tmutil _rpd_pwsh _rpd_res
	return "${_rpd_rc}"
}

### --------------------------------
### BACKEND OPERATIONS
### --------------------------------
_rp_valid_slot() {
	case "${1:-}" in
		""|-*|*[!a-zA-Z0-9._-]*) return 1 ;;
		*) return 0 ;;
	esac
}

_rp_prune_slot() {
	_rpp_backend="$1"
	_rpp_slot="$2"
	_rpp_keep="${3:-}"
	_rpp_tab="$(printf '\t')"

	case "${_rpp_backend}" in
		zfs-bectl|zfs-beadm)
			if [ "${_rpp_backend}" = "zfs-bectl" ]; then
				_rp_elev bectl list -H 2> "/dev/null"
			else
				_rp_elev beadm list -H 2> "/dev/null"
			fi | _sys_py restore plan-prune -- "${_rpp_backend}" "${_rpp_slot}" "${_rpp_keep}" | \
			while IFS="${_rpp_tab}" read -r _rpp_act _rpp_a1 _rpp_a2; do
				case "${_rpp_act}" in
					KEEP_WARN)
						_ui_warn "BE '${_rpp_a1}' (${_rpp_a2}) está ativo/agendado e foi preservado."
						;;
					DELETE)
						_ui_sub "Removendo BE '${_rpp_a1}'..."
						if [ "${_rpp_backend}" = "zfs-bectl" ]; then
							_rp_elev bectl destroy -o "${_rpp_a1}" > "/dev/null" 2>&1 || true
						else
							_rp_elev beadm destroy -F "${_rpp_a1}" > "/dev/null" 2>&1 || true
						fi
						;;
				esac
			done
			;;
		zfs-snapshot)
			_rpp_root_ds="$(_rp_root_zfs || true)"
			if [ -n "${_rpp_root_ds}" ]; then
				_rp_elev zfs list -H -t snapshot -o name "${_rpp_root_ds}" 2> "/dev/null" | \
				_sys_py restore plan-prune -- "zfs-snapshot" "${_rpp_slot}" "${_rpp_keep}" "${_rpp_root_ds}" | \
				while IFS="${_rpp_tab}" read -r _rpp_act _rpp_a1; do
					[ "${_rpp_act}" = "DELETE" ] && { _rp_elev zfs destroy "${_rpp_a1}" > "/dev/null" 2>&1 || true; }
				done
			fi
			unset _rpp_root_ds
			;;
		btrfs-snapper)
			_rp_elev snapper -c root --csvout list --columns number,description 2> "/dev/null" | \
			_sys_py restore plan-prune -- "btrfs-snapper" "${_rpp_slot}" "${_rpp_keep}" | \
			while IFS="${_rpp_tab}" read -r _rpp_act _rpp_a1; do
				[ "${_rpp_act}" = "DELETE" ] && { _rp_elev snapper -c root delete "${_rpp_a1}" > "/dev/null" 2>&1 || true; }
			done
			;;
		btrfs-subvol)
			_rpp_bdir="${RESTORE_BTRFS_DIR:-/.snapshots}"
			if [ -d "${_rpp_bdir}" ]; then
				ls -1 "${_rpp_bdir}" 2> "/dev/null" | \
				_sys_py restore plan-prune -- "btrfs-subvol" "${_rpp_slot}" "${_rpp_keep}" "" "${_rpp_bdir}" | \
				while IFS="${_rpp_tab}" read -r _rpp_act _rpp_a1; do
					[ "${_rpp_act}" = "DELETE" ] && { _rp_elev btrfs subvolume delete "${_rpp_a1}" > "/dev/null" 2>&1 || true; }
				done
			fi
			unset _rpp_bdir
			;;
		apfs-tmutil)
			[ -z "${_rpp_keep}" ] && _rp_elev tmutil thinlocalsnapshots / 10000000000 1 > "/dev/null" 2>&1 || true
			;;
		ntfs-vss)
			if [ -z "${_rpp_keep}" ] && _rp_win_is_admin && command -v vssadmin > "/dev/null" 2>&1; then
				vssadmin delete shadows /for=C: /oldest /quiet > "/dev/null" 2>&1 || true
			fi
			;;
	esac
	unset _rpp_backend _rpp_slot _rpp_keep _rpp_tab
}

_rp_list() {
	_rpl_backend="$1"
	_rpl_rc=0
	_ui_info "Backend detectado: ${_rpl_backend}"
	case "${_rpl_backend}" in
		zfs-bectl) _rp_elev bectl list || _rpl_rc=$? ;;
		zfs-beadm) _rp_elev beadm list || _rpl_rc=$? ;;
		zfs-snapshot)
			_rpl_root_ds="$(_rp_root_zfs || true)"
			_rp_elev zfs list -t snapshot -o name,used,creation "${_rpl_root_ds}" || _rpl_rc=$?
			unset _rpl_root_ds
			;;
		btrfs-snapper) _rp_elev snapper -c root list || _rpl_rc=$? ;;
		btrfs-subvol)
			_rpl_bdir="${RESTORE_BTRFS_DIR:-/.snapshots}"
			_rp_elev btrfs subvolume list "${_rpl_bdir}" 2> "/dev/null" || ls -1 "${_rpl_bdir}" 2> "/dev/null" || true
			unset _rpl_bdir
			;;
		apfs-tmutil) tmutil listlocalsnapshots / || _rpl_rc=$? ;;
		ntfs-vss)
			if ! _rp_win_is_admin; then
				_ui_warn "Listar pontos de restauração [ntfs-vss] requer shell elevado (Administrador)."
				unset _rpl_backend _rpl_rc
				return 1
			fi
			_rpl_ps="$(_rp_ps_bin)"
			"${_rpl_ps}" -NoProfile -Command "Get-ComputerRestorePoint | Format-Table SequenceNumber, CreationTime, Description -AutoSize" || _rpl_rc=$?
			unset _rpl_ps
			;;
	esac
	unset _rpl_backend
	return "${_rpl_rc}"
}

_rp_create() {
	_rpc_backend="$1"
	_rpc_slot="$2"
	_rpc_new="$(_sys_py restore timestamp-name -- "${_rpc_slot}")" || {
		unset _rpc_backend _rpc_slot _rpc_new
		return 1
	}
	case "${_rpc_backend}" in
		zfs-bectl)
			if _rp_elev bectl list -H 2> "/dev/null" | _sys_py restore be-exists -- "zfs-bectl" "${_rpc_new}"; then
				sleep 1
				_rpc_new="$(_sys_py restore timestamp-name -- "${_rpc_slot}")"
			fi
			_ui_step "Criando ponto de restauração [zfs-bectl] (${_rpc_new})..."
			_rp_elev bectl create "${_rpc_new}" || {
				_ui_err "Falha ao criar BE '${_rpc_new}'; ponto anterior preservado."
				unset _rpc_backend _rpc_slot _rpc_new
				return 1
			}
			;;
		zfs-beadm)
			if _rp_elev beadm list -H 2> "/dev/null" | _sys_py restore be-exists -- "zfs-beadm" "${_rpc_new}"; then
				sleep 1
				_rpc_new="$(_sys_py restore timestamp-name -- "${_rpc_slot}")"
			fi
			_ui_step "Criando ponto de restauração [zfs-beadm] (${_rpc_new})..."
			_rp_elev beadm create "${_rpc_new}" || {
				_ui_err "Falha ao criar BE '${_rpc_new}'; ponto anterior preservado."
				unset _rpc_backend _rpc_slot _rpc_new
				return 1
			}
			;;
		zfs-snapshot)
			_rpc_root_ds="$(_rp_root_zfs || true)"
			_ui_step "Criando ponto de restauração [zfs-snapshot] (${_rpc_root_ds}@${_rpc_new})..."
			_rp_elev zfs snapshot "${_rpc_root_ds}@${_rpc_new}" || {
				_ui_err "Falha ao criar snapshot '${_rpc_root_ds}@${_rpc_new}'; anterior preservado."
				unset _rpc_backend _rpc_slot _rpc_new _rpc_root_ds
				return 1
			}
			unset _rpc_root_ds
			;;
		btrfs-snapper)
			_ui_step "Criando ponto de restauração [btrfs-snapper] (${_rpc_new})..."
			_rp_elev snapper -c root create --description "${_rpc_new}" --userdata "env-slot=${_rpc_slot}" || {
				_ui_err "Falha ao criar snapshot Snapper '${_rpc_new}'."
				unset _rpc_backend _rpc_slot _rpc_new
				return 1
			}
			;;
		btrfs-subvol)
			_rpc_bdir="${RESTORE_BTRFS_DIR:-/.snapshots}"
			_ui_step "Criando ponto de restauração [btrfs-subvol] (${_rpc_bdir}/${_rpc_new})..."
			if ! { _rp_elev mkdir -p "${_rpc_bdir}" && _rp_elev btrfs subvolume snapshot -r / "${_rpc_bdir}/${_rpc_new}"; }; then
				_ui_err "Falha ao criar subvolume '${_rpc_bdir}/${_rpc_new}'."
				unset _rpc_backend _rpc_slot _rpc_new _rpc_bdir
				return 1
			fi
			unset _rpc_bdir
			;;
		apfs-tmutil)
			_ui_step "Criando ponto de restauração [apfs-tmutil]..."
			_rp_elev tmutil localsnapshot || {
				_ui_err "Falha ao criar snapshot local APFS."
				unset _rpc_backend _rpc_slot _rpc_new
				return 1
			}
			;;
		ntfs-vss)
			if ! _rp_win_is_admin; then
				case "${_rpc_slot}" in
					system|agent)
						_ui_info "Ponto de restauração [ntfs-vss] ignorado (requer shell elevado como Administrador)."
						unset _rpc_backend _rpc_slot _rpc_new
						return 0
						;;
					*)
						_ui_warn "Ponto de restauração [ntfs-vss] requer shell elevado (Administrador)."
						unset _rpc_backend _rpc_slot _rpc_new
						return 1
						;;
				esac
			fi
			_rpc_ps="$(_rp_ps_bin)"
			_rpc_ps_cmd="$(_sys_py restore vss-checkpoint -- "${_rpc_new}")" || {
				unset _rpc_backend _rpc_slot _rpc_new _rpc_ps _rpc_ps_cmd
				return 1
			}
			_ui_step "Criando ponto de restauração [ntfs-vss] (${_rpc_new})..."
			"${_rpc_ps}" -NoProfile -Command "${_rpc_ps_cmd}" || {
				_ui_err "Falha ao criar ponto de restauração VSS '${_rpc_new}'."
				unset _rpc_backend _rpc_slot _rpc_new _rpc_ps _rpc_ps_cmd
				return 1
			}
			unset _rpc_ps _rpc_ps_cmd
			;;
	esac
	_rp_prune_slot "${_rpc_backend}" "${_rpc_slot}" "${_rpc_new}"
	_ui_ok "Ponto de restauração ativo [${_rpc_backend}] (1-para-1): ${_rpc_new}"
	unset _rpc_backend _rpc_slot _rpc_new
}

_rp_restore() {
	_rpr_backend="$1"
	_rpr_target="${2:-}"
	_rpr_rc=0
	if [ -z "${_rpr_target}" ]; then
		_ui_err "Informe o identificador do ponto de restauração (use 'rp status' para listar)."
		unset _rpr_backend _rpr_target _rpr_rc
		return 1
	fi
	case "${_rpr_backend}" in
		zfs-bectl)
			_ui_step "Ativando Boot Environment [zfs-bectl]: ${_rpr_target}..."
			if _rp_elev bectl activate "${_rpr_target}"; then
				_ui_ok "BE '${_rpr_target}' ativado para o próximo reboot."
			else
				_rpr_rc=$?
			fi
			;;
		zfs-beadm)
			_ui_step "Ativando Boot Environment [zfs-beadm]: ${_rpr_target}..."
			if _rp_elev beadm activate "${_rpr_target}"; then
				_ui_ok "BE '${_rpr_target}' ativado para o próximo reboot."
			else
				_rpr_rc=$?
			fi
			;;
		zfs-snapshot)
			_rpr_root_ds="$(_rp_root_zfs || true)"
			_rpr_target="$(_sys_py restore snapshot-target -- "${_rpr_root_ds}" "${_rpr_target}")"
			_ui_step "Revertendo snapshot [zfs-snapshot]: ${_rpr_target}..."
			if _rp_elev zfs rollback -r "${_rpr_target}"; then
				_ui_ok "Rollback concluído para '${_rpr_target}'."
			else
				_rpr_rc=$?
			fi
			unset _rpr_root_ds
			;;
		btrfs-snapper)
			_ui_step "Revertendo snapshot [btrfs-snapper]: #${_rpr_target}..."
			if _rp_elev snapper -c root rollback "${_rpr_target}"; then
				_ui_ok "Snapshot #${_rpr_target} marcado para restauração (reinicie para aplicar)."
			else
				_rpr_rc=$?
			fi
			;;
		btrfs-subvol)
			_rpr_bdir="${RESTORE_BTRFS_DIR:-/.snapshots}"
			_ui_step "Clonando snapshot editável [btrfs-subvol]: ${_rpr_bdir}/${_rpr_target}..."
			if _rp_elev btrfs subvolume snapshot "${_rpr_bdir}/${_rpr_target}" "${_rpr_bdir}/${_rpr_target}-restored"; then
				_ui_ok "Subvolume restaurável criado em '${_rpr_bdir}/${_rpr_target}-restored'."
			else
				_rpr_rc=$?
			fi
			unset _rpr_bdir
			;;
		apfs-tmutil)
			_ui_warn "macOS SIP exige restauração de raiz APFS via macOS Recovery (Time Machine) para '${_rpr_target}'."
			;;
		ntfs-vss)
			if ! _rp_win_is_admin; then
				_ui_err "Restaurar ponto [ntfs-vss] requer shell elevado (Administrador)."
				unset _rpr_backend _rpr_target _rpr_rc
				return 1
			fi
			_rpr_ps_cmd="$(_sys_py restore vss-restore -- "${_rpr_target}" 2>&1)" || {
				_ui_err "${_rpr_ps_cmd}"
				unset _rpr_backend _rpr_target _rpr_rc _rpr_ps_cmd
				return 1
			}
			_rpr_ps="$(_rp_ps_bin)"
			_ui_step "Iniciando restauração [ntfs-vss] para ponto #${_rpr_target}..."
			"${_rpr_ps}" -NoProfile -Command "${_rpr_ps_cmd}" || _rpr_rc=$?
			unset _rpr_ps _rpr_ps_cmd
			;;
	esac
	unset _rpr_backend _rpr_target
	return "${_rpr_rc}"
}

_rp_stage() {
	_rps_backend="$1"
	_rps_target="${2:-}"
	if [ -z "${_rps_target}" ] || ! _rp_valid_slot "${_rps_target}"; then
		_ui_err "Uso: rp stage <nome> (ex.: rp stage <versão>-RELEASE)"
		unset _rps_backend _rps_target
		return 1
	fi
	_rps_rc=0
	case "${_rps_backend}" in
		zfs-bectl)
			if ! _rp_elev bectl list -H 2> "/dev/null" | _sys_py restore be-exists -- "zfs-bectl" "${_rps_target}"; then
				_ui_step "Criando Boot Environment [zfs-bectl]: ${_rps_target}..."
				_rp_elev bectl create "${_rps_target}" || {
					unset _rps_backend _rps_target _rps_rc
					return 1
				}
			fi
			if _rp_elev bectl activate -t "${_rps_target}"; then
				_ui_ok "BE '${_rps_target}' preparado e ativado temporariamente (-t) para o próximo boot!"
			else
				_rps_rc=$?
			fi
			;;
		zfs-beadm)
			if ! _rp_elev beadm list -H 2> "/dev/null" | _sys_py restore be-exists -- "zfs-beadm" "${_rps_target}"; then
				_ui_step "Criando Boot Environment [zfs-beadm]: ${_rps_target}..."
				_rp_elev beadm create "${_rps_target}" || {
					unset _rps_backend _rps_target _rps_rc
					return 1
				}
			fi
			if _rp_elev beadm activate "${_rps_target}"; then
				_ui_ok "BE '${_rps_target}' ativado para o próximo boot!"
			else
				_rps_rc=$?
			fi
			;;
		*)
			_ui_err "Subcomando 'stage' requer Boot Environments (zfs-bectl ou zfs-beadm)."
			_rps_rc=1
			;;
	esac
	unset _rps_backend _rps_target
	return "${_rps_rc}"
}

_rp_promote() {
	_rpm_backend="$1"
	_rpm_target="${2:-}"
	_rpm_rc=0
	case "${_rpm_backend}" in
		zfs-bectl|zfs-beadm)
			if [ -z "${_rpm_target}" ]; then
				if [ "${_rpm_backend}" = "zfs-bectl" ]; then
					_rpm_target="$(_rp_elev bectl list -H 2> "/dev/null" | _sys_py restore active-be -- "zfs-bectl" || true)"
				else
					_rpm_target="$(_rp_elev beadm list -H 2> "/dev/null" | _sys_py restore active-be -- "zfs-beadm" || true)"
				fi
			fi
			if [ -z "${_rpm_target}" ]; then
				_ui_err "Nenhum BE ativo (N) encontrado para promover."
				unset _rpm_backend _rpm_target _rpm_rc
				return 1
			fi
			if [ "${_rpm_backend}" = "zfs-bectl" ]; then
				_rp_elev bectl activate "${_rpm_target}" || _rpm_rc=$?
			else
				_rp_elev beadm activate "${_rpm_target}" || _rpm_rc=$?
			fi
			[ "${_rpm_rc}" -eq 0 ] && _ui_ok "BE '${_rpm_target}' promovido a permanente (NR)!"
			;;
		*)
			_ui_err "Subcomando 'promote' requer Boot Environments (zfs-bectl ou zfs-beadm)."
			_rpm_rc=1
			;;
	esac
	unset _rpm_backend _rpm_target
	return "${_rpm_rc}"
}

_rp_rename() {
	_rpn_backend="$1"
	_rpn_old="${2:-}"
	_rpn_new="${3:-}"
	if [ -z "${_rpn_old}" ] || [ -z "${_rpn_new}" ] || ! _rp_valid_slot "${_rpn_old}" || ! _rp_valid_slot "${_rpn_new}"; then
		_ui_err "Uso: rp rename <antigo> <novo>"
		unset _rpn_backend _rpn_old _rpn_new
		return 1
	fi
	_rpn_rc=0
	case "${_rpn_backend}" in
		zfs-bectl)
			if _rp_elev bectl rename "${_rpn_old}" "${_rpn_new}"; then
				_ui_ok "BE renomeado: '${_rpn_old}' -> '${_rpn_new}'!"
			else
				_rpn_rc=$?
			fi
			;;
		zfs-beadm)
			if _rp_elev beadm rename "${_rpn_old}" "${_rpn_new}"; then
				_ui_ok "BE renomeado: '${_rpn_old}' -> '${_rpn_new}'!"
			else
				_rpn_rc=$?
			fi
			;;
		*)
			_ui_err "Subcomando 'rename' requer Boot Environments (zfs-bectl ou zfs-beadm)."
			_rpn_rc=1
			;;
	esac
	unset _rpn_backend _rpn_old _rpn_new
	return "${_rpn_rc}"
}

### --------------------------------
### PUBLIC DISPATCHER & ALIASES
### --------------------------------
restore-point() {
	_rp_cmd="${1:-list}"
	_rp_backend=""
	_rp_rc=0
	case "${_rp_cmd}" in
		-h|--help|help)
			cat <<- 'EOF'
			Uso: restore-point [comando|slot]
			Aliases: rp, checkpoint, be-save, zfs-checkpoint

			Interface unificada de pontos de restauração nativos por SO/FS (1-para-1):
			  FreeBSD (ZFS/bectl) | illumos (ZFS/beadm) | Linux (ZFS, Btrfs Snapper/subvol)
			  macOS (APFS/tmutil) | Windows (NTFS/VSS via Checkpoint-Computer)

			Comandos:
			  status, list         Lista pontos/BEs existentes (padrão do 'rp' sem argumentos)
			  manual / save [nome] Cria checkpoint no slot manual (padrão do 'checkpoint') ou <nome>
			  system / agent       Cria checkpoint nos slots automáticos 'system' ou 'agent'
			  stage, next <nome>   Cria BE <nome> e ativa temporariamente (-t) só para o próximo boot
			  promote, confirm [n] Promove o BE atual (N) ou <nome> para permanente/padrão (NR)
			  rename <old> <new>   Renomeia um Boot Environment existente (ex.: default -> <versão>-RELEASE)
			  restore, activate    Restaura ou ativa um ponto específico (<alvo>)
			  clean [slot|--all]   Remove todos os BEs/pontos inativos exceto N e R (ou só o slot dado)
			  backend              Imprime o backend nativo detectado (ou 'none')
			EOF
			unset _rp_cmd _rp_backend _rp_rc
			return 0
			;;
		-i|--info)
			_shell_cmd_info "rp"
			unset _rp_cmd _rp_backend _rp_rc
			return 0
			;;
		backend)
			_rp_backend="$(_rp_detect_backend || true)"
			printf '%s\n' "${_rp_backend:-none}"
			unset _rp_cmd _rp_backend _rp_rc
			return 0
			;;
		status|list)
			_rp_backend="$(_rp_detect_backend || true)"
			if [ -z "${_rp_backend}" ]; then
				_ui_info "Nenhum backend nativo de ponto de restauração disponível neste ambiente."
				unset _rp_cmd _rp_backend _rp_rc
				return 0
			fi
			_rp_list "${_rp_backend}" || _rp_rc=$?
			unset _rp_cmd _rp_backend
			return "${_rp_rc}"
			;;
		restore|activate)
			[ "$#" -ge 1 ] && shift 1
			_rp_backend="$(_rp_detect_backend || true)"
			if [ -z "${_rp_backend}" ]; then
				_ui_err "Nenhum backend nativo de ponto de restauração disponível neste ambiente."
				unset _rp_cmd _rp_backend _rp_rc
				return 1
			fi
			_rp_restore "${_rp_backend}" "${1:-}" || _rp_rc=$?
			unset _rp_cmd _rp_backend
			return "${_rp_rc}"
			;;
		stage|next)
			[ "$#" -ge 1 ] && shift 1
			_rp_backend="$(_rp_detect_backend || true)"
			if [ -z "${_rp_backend}" ]; then
				_ui_err "Nenhum backend nativo disponível neste ambiente."
				unset _rp_cmd _rp_backend _rp_rc
				return 1
			fi
			_rp_stage "${_rp_backend}" "${1:-}" || _rp_rc=$?
			unset _rp_cmd _rp_backend
			return "${_rp_rc}"
			;;
		promote|confirm)
			[ "$#" -ge 1 ] && shift 1
			_rp_backend="$(_rp_detect_backend || true)"
			if [ -z "${_rp_backend}" ]; then
				_ui_err "Nenhum backend nativo disponível neste ambiente."
				unset _rp_cmd _rp_backend _rp_rc
				return 1
			fi
			_rp_promote "${_rp_backend}" "${1:-}" || _rp_rc=$?
			unset _rp_cmd _rp_backend
			return "${_rp_rc}"
			;;
		rename)
			[ "$#" -ge 1 ] && shift 1
			_rp_backend="$(_rp_detect_backend || true)"
			if [ -z "${_rp_backend}" ]; then
				_ui_err "Nenhum backend nativo disponível neste ambiente."
				unset _rp_cmd _rp_backend _rp_rc
				return 1
			fi
			_rp_rename "${_rp_backend}" "${1:-}" "${2:-}" || _rp_rc=$?
			unset _rp_cmd _rp_backend
			return "${_rp_rc}"
			;;
		clean)
			_rp_backend="$(_rp_detect_backend || true)"
			if [ -z "${_rp_backend}" ]; then
				unset _rp_cmd _rp_backend _rp_rc
				return 0
			fi
			[ "$#" -ge 1 ] && shift 1
			if [ -n "${1:-}" ]; then
				case "$1" in
					--all|-a) _rp_prune_slot "${_rp_backend}" "ALL" "" ;;
					*)
						if ! _rp_valid_slot "$1"; then
							_ui_err "Slot inválido '$1' (use [a-zA-Z0-9._-]+ ou --all)."
							unset _rp_cmd _rp_backend _rp_rc
							return 1
						fi
						_rp_prune_slot "${_rp_backend}" "$1" ""
						;;
				esac
			else
				_rp_prune_slot "${_rp_backend}" "ALL" ""
			fi
			_ui_ok "Limpeza total concluída [${_rp_backend}] (apenas N/R preservados)!"
			unset _rp_cmd _rp_backend _rp_rc
			return 0
			;;
		checkpoint|save)
			[ "$#" -ge 1 ] && shift 1
			_rp_cmd="${1:-manual}"
			;;
	esac

	if ! _rp_valid_slot "${_rp_cmd}"; then
		_ui_err "Slot inválido '${_rp_cmd}' (use apenas letras, números, '.', '_' ou '-')."
		unset _rp_cmd _rp_backend _rp_rc
		return 1
	fi

	_rp_backend="$(_rp_detect_backend || true)"
	if [ -z "${_rp_backend}" ]; then
		unset _rp_cmd _rp_backend _rp_rc
		return 0
	fi
	_rp_create "${_rp_backend}" "${_rp_cmd}" || _rp_rc=$?
	unset _rp_cmd _rp_backend
	return "${_rp_rc}"
}

zfs-checkpoint() {
	if [ "$#" -eq 0 ]; then
		restore-point manual
	else
		restore-point "$@"
	fi
}

unalias rp be-save checkpoint > "/dev/null" 2>&1 || true
alias rp="restore-point"
alias be-save="zfs-checkpoint"
alias checkpoint="zfs-checkpoint"
