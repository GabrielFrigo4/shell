# ----------------------------------------------------------------
# Library: Universal Multi-OS & Multi-FS Restore Points
# ----------------------------------------------------------------

### --------------------------------
### BACKEND DETECTION & ELEVATION
### --------------------------------
_rp_os() {
	if command -v _detect_os > "/dev/null" 2>&1; then
		_detect_os
		return 0
	fi
	case "$(uname -s 2> "/dev/null" || echo unknown)" in
		FreeBSD*) echo "freebsd" ;;
		SunOS*) echo "illumos" ;;
		Linux*) echo "linux" ;;
		Darwin*) echo "darwin" ;;
		CYGWIN*|MINGW*|MSYS*) echo "windows" ;;
		*) echo "other" ;;
	esac
}

_rp_virt_env() {
	if [ -n "${SHELL_VIRT_ENV_OVERRIDE:-}" ]; then
		echo "${SHELL_VIRT_ENV_OVERRIDE}"
	elif command -v _detect_virt_env > "/dev/null" 2>&1; then
		_detect_virt_env
	else
		echo "bare-metal"
	fi
}

_rp_elev() {
	if [ "$(id -u 2> "/dev/null" || echo 1)" -eq 0 ]; then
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
	local _fstype=""
	_fstype="$(stat -f -c %T / 2> "/dev/null" || true)"
	[ "${_fstype}" = "btrfs" ] && return 0
	df -T / 2> "/dev/null" | awk 'NR == 2 { print $2 }' | grep -qx 'btrfs'
}

_rp_ps_bin() {
	local _bin=""
	for _bin in powershell.exe pwsh.exe pwsh powershell; do
		if command -v "${_bin}" > "/dev/null" 2>&1; then
			echo "${_bin}"
			return 0
		fi
	done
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
	local _os="" _venv="" _root_ds=""
	_venv="$(_rp_virt_env)"
	[ "${_venv}" = "bare-metal" ] || return 1

	if [ -n "${RESTORE_BACKEND_OVERRIDE:-}" ]; then
		echo "${RESTORE_BACKEND_OVERRIDE}"
		return 0
	fi

	_os="$(_rp_os)"
	case "${_os}" in
		freebsd)
			if command -v bectl > "/dev/null" 2>&1 && command -v zfs > "/dev/null" 2>&1; then
				_root_ds="$(_rp_root_zfs)"
				case "${_root_ds}" in */ROOT/*) echo "zfs-bectl"; return 0 ;; esac
			fi
			if [ -n "$(_rp_root_zfs)" ]; then
				echo "zfs-snapshot"; return 0
			fi
			;;
		illumos)
			if command -v beadm > "/dev/null" 2>&1 && command -v zfs > "/dev/null" 2>&1; then
				_root_ds="$(_rp_root_zfs)"
				case "${_root_ds}" in */ROOT/*) echo "zfs-beadm"; return 0 ;; esac
			fi
			if [ -n "$(_rp_root_zfs)" ]; then
				echo "zfs-snapshot"; return 0
			fi
			;;
		linux)
			if [ -n "$(_rp_root_zfs)" ]; then
				echo "zfs-snapshot"; return 0
			fi
			if command -v snapper > "/dev/null" 2>&1 && _rp_elev snapper -c root get-config > "/dev/null" 2>&1; then
				echo "btrfs-snapper"; return 0
			fi
			if command -v btrfs > "/dev/null" 2>&1 && _rp_is_btrfs_root; then
				echo "btrfs-subvol"; return 0
			fi
			;;
		darwin)
			if command -v tmutil > "/dev/null" 2>&1; then
				echo "apfs-tmutil"; return 0
			fi
			;;
		windows)
			if _rp_ps_bin > "/dev/null" 2>&1; then
				echo "ntfs-vss"; return 0
			fi
			;;
		*)
			if [ -n "$(_rp_root_zfs)" ]; then
				echo "zfs-snapshot"; return 0
			fi
			;;
	esac
	return 1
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
	local _backend="$1" _slot="$2" _keep="${3:-}" _name="" _active="" _rest="" _tab="" _root_ds="" _bdir="" _id="" _desc=""
	_tab="$(printf '\t')"
	case "${_backend}" in
		zfs-bectl)
			_rp_elev bectl list -H 2> "/dev/null" | while IFS="${_tab}" read -r _name _active _rest; do
				case "${_slot}" in
					ALL) ;;
					"*") case "${_name}" in env-auto-*) ;; *) continue ;; esac ;;
					*) case "${_name}" in "env-auto-${_slot}-"*) ;; *) continue ;; esac ;;
				esac
				[ -n "${_keep}" ] && [ "${_name}" = "${_keep}" ] && continue
				case "${_active}" in
					*N*|*R*) _ui_warn "BE '${_name}' (${_active}) está ativo/agendado e foi preservado." ;;
					*) _ui_sub "Removendo BE '${_name}'..."; _rp_elev bectl destroy -o "${_name}" > "/dev/null" 2>&1 || true ;;
				esac
			done
			;;
		zfs-beadm)
			_rp_elev beadm list -H 2> "/dev/null" | while IFS=';' read -r _name _rest _active _rest; do
				case "${_slot}" in
					ALL) ;;
					"*") case "${_name}" in env-auto-*) ;; *) continue ;; esac ;;
					*) case "${_name}" in "env-auto-${_slot}-"*) ;; *) continue ;; esac ;;
				esac
				[ -n "${_keep}" ] && [ "${_name}" = "${_keep}" ] && continue
				case "${_active}" in
					*N*|*R*) _ui_warn "BE '${_name}' (${_active}) está ativo/agendado e foi preservado." ;;
					*) _ui_sub "Removendo BE '${_name}'..."; _rp_elev beadm destroy -F "${_name}" > "/dev/null" 2>&1 || true ;;
				esac
			done
			;;
		zfs-snapshot)
			_root_ds="$(_rp_root_zfs)"
			[ -n "${_root_ds}" ] || return 0
			_rp_elev zfs list -H -t snapshot -o name "${_root_ds}" 2> "/dev/null" | while IFS= read -r _name; do
				case "${_slot}" in
					ALL) ;;
					"*") case "${_name}" in "${_root_ds}@env-auto-"*) ;; *) continue ;; esac ;;
					*) case "${_name}" in "${_root_ds}@env-auto-${_slot}-"*) ;; *) continue ;; esac ;;
				esac
				[ -n "${_keep}" ] && [ "${_name}" = "${_root_ds}@${_keep}" ] && continue
				_rp_elev zfs destroy "${_name}" > "/dev/null" 2>&1 || true
			done
			;;
		btrfs-snapper)
			_rp_elev snapper -c root --csvout list --columns number,description 2> "/dev/null" | while IFS=',' read -r _id _desc; do
				case "${_slot}" in
					ALL) [ "${_id}" = "0" ] && continue ;;
					"*") case "${_desc}" in env-auto-*) ;; *) continue ;; esac ;;
					*) case "${_desc}" in "env-auto-${_slot}-"*) ;; *) continue ;; esac ;;
				esac
				[ -n "${_keep}" ] && [ "${_desc}" = "${_keep}" ] && continue
				_rp_elev snapper -c root delete "${_id}" > "/dev/null" 2>&1 || true
			done
			;;
		btrfs-subvol)
			_bdir="${RESTORE_BTRFS_DIR:-/.snapshots}"
			[ -d "${_bdir}" ] || return 0
			case "${_slot}" in
				ALL|"*" ) _pat="${_bdir}/env-auto-*" ;;
				*) _pat="${_bdir}/env-auto-${_slot}-*" ;;
			esac
			for _name in ${_pat}; do
				[ -e "${_name}" ] || continue
				[ -n "${_keep}" ] && [ "${_name}" = "${_bdir}/${_keep}" ] && continue
				_rp_elev btrfs subvolume delete "${_name}" > "/dev/null" 2>&1 || true
			done
			;;
		apfs-tmutil)
			[ -z "${_keep}" ] && _rp_elev tmutil thinlocalsnapshots / 10000000000 1 > "/dev/null" 2>&1 || true
			;;
		ntfs-vss)
			if [ -z "${_keep}" ] && _rp_win_is_admin && command -v vssadmin > "/dev/null" 2>&1; then
				vssadmin delete shadows /for=C: /oldest /quiet > "/dev/null" 2>&1 || true
			fi
			;;
	esac
}

_rp_list() {
	local _backend="$1" _root_ds="" _bdir="" _ps=""
	_ui_info "Backend detectado: ${_backend}"
	case "${_backend}" in
		zfs-bectl) _rp_elev bectl list ;;
		zfs-beadm) _rp_elev beadm list ;;
		zfs-snapshot)
			_root_ds="$(_rp_root_zfs)"
			_rp_elev zfs list -t snapshot -o name,used,creation "${_root_ds}"
			;;
		btrfs-snapper) _rp_elev snapper -c root list ;;
		btrfs-subvol)
			_bdir="${RESTORE_BTRFS_DIR:-/.snapshots}"
			_rp_elev btrfs subvolume list "${_bdir}" 2> "/dev/null" || ls -1 "${_bdir}" 2> "/dev/null" || true
			;;
		apfs-tmutil) tmutil listlocalsnapshots / ;;
		ntfs-vss)
			if ! _rp_win_is_admin; then
				_ui_warn "Listar pontos de restauração [ntfs-vss] requer shell elevado (Administrador)."
				return 1
			fi
			_ps="$(_rp_ps_bin)"
			"${_ps}" -NoProfile -Command "Get-ComputerRestorePoint | Format-Table SequenceNumber, CreationTime, Description -AutoSize"
			;;
	esac
}

_rp_create() {
	local _backend="$1" _slot="$2" _new="" _root_ds="" _bdir="" _ps=""
	_new="env-auto-${_slot}-$(date +%Y%m%d-%H%M%S)"
	case "${_backend}" in
		zfs-bectl)
			if _rp_elev bectl list -H 2> "/dev/null" | awk -v n="${_new}" '$1 == n { f=1 } END { exit !f }'; then
				sleep 1
				_new="env-auto-${_slot}-$(date +%Y%m%d-%H%M%S)"
			fi
			_ui_step "Criando ponto de restauração [zfs-bectl] (${_new})..."
			_rp_elev bectl create "${_new}" || { _ui_err "Falha ao criar BE '${_new}'; ponto anterior preservado."; return 1; }
			;;
		zfs-beadm)
			if _rp_elev beadm list -H 2> "/dev/null" | awk -F';' -v n="${_new}" '$1 == n { f=1 } END { exit !f }'; then
				sleep 1
				_new="env-auto-${_slot}-$(date +%Y%m%d-%H%M%S)"
			fi
			_ui_step "Criando ponto de restauração [zfs-beadm] (${_new})..."
			_rp_elev beadm create "${_new}" || { _ui_err "Falha ao criar BE '${_new}'; ponto anterior preservado."; return 1; }
			;;
		zfs-snapshot)
			_root_ds="$(_rp_root_zfs)"
			_ui_step "Criando ponto de restauração [zfs-snapshot] (${_root_ds}@${_new})..."
			_rp_elev zfs snapshot "${_root_ds}@${_new}" || { _ui_err "Falha ao criar snapshot '${_root_ds}@${_new}'; anterior preservado."; return 1; }
			;;
		btrfs-snapper)
			_ui_step "Criando ponto de restauração [btrfs-snapper] (${_new})..."
			_rp_elev snapper -c root create --description "${_new}" --userdata "env-slot=${_slot}" || { _ui_err "Falha ao criar snapshot Snapper '${_new}'."; return 1; }
			;;
		btrfs-subvol)
			_bdir="${RESTORE_BTRFS_DIR:-/.snapshots}"
			_ui_step "Criando ponto de restauração [btrfs-subvol] (${_bdir}/${_new})..."
			_rp_elev mkdir -p "${_bdir}" && _rp_elev btrfs subvolume snapshot -r / "${_bdir}/${_new}" || { _ui_err "Falha ao criar subvolume '${_bdir}/${_new}'."; return 1; }
			;;
		apfs-tmutil)
			_ui_step "Criando ponto de restauração [apfs-tmutil]..."
			_rp_elev tmutil localsnapshot || { _ui_err "Falha ao criar snapshot local APFS."; return 1; }
			;;
		ntfs-vss)
			if ! _rp_win_is_admin; then
				case "${_slot}" in
					system|agent)
						_ui_info "Ponto de restauração [ntfs-vss] ignorado (requer shell elevado como Administrador)."
						return 0
						;;
					*)
						_ui_warn "Ponto de restauração [ntfs-vss] requer shell elevado (Administrador)."
						return 1
						;;
				esac
			fi
			_ps="$(_rp_ps_bin)"
			_ui_step "Criando ponto de restauração [ntfs-vss] (${_new})..."
			"${_ps}" -NoProfile -Command "Checkpoint-Computer -Description '${_new}' -RestorePointType 'MODIFY_SETTINGS'" || { _ui_err "Falha ao criar ponto de restauração VSS '${_new}'."; return 1; }
			;;
	esac
	_rp_prune_slot "${_backend}" "${_slot}" "${_new}"
	_ui_ok "Ponto de restauração ativo [${_backend}] (1-para-1): ${_new}"
}

_rp_restore() {
	local _backend="$1" _target="${2:-}" _root_ds="" _bdir="" _ps=""
	if [ -z "${_target}" ]; then
		_ui_err "Informe o identificador do ponto de restauração (use 'rp status' para listar)."
		return 1
	fi
	case "${_backend}" in
		zfs-bectl)
			_ui_step "Ativando Boot Environment [zfs-bectl]: ${_target}..."
			_rp_elev bectl activate "${_target}" && _ui_ok "BE '${_target}' ativado para o próximo reboot."
			;;
		zfs-beadm)
			_ui_step "Ativando Boot Environment [zfs-beadm]: ${_target}..."
			_rp_elev beadm activate "${_target}" && _ui_ok "BE '${_target}' ativado para o próximo reboot."
			;;
		zfs-snapshot)
			_root_ds="$(_rp_root_zfs)"
			case "${_target}" in *@*) ;; *) _target="${_root_ds}@${_target}" ;; esac
			_ui_step "Revertendo snapshot [zfs-snapshot]: ${_target}..."
			_rp_elev zfs rollback -r "${_target}" && _ui_ok "Rollback concluído para '${_target}'."
			;;
		btrfs-snapper)
			_ui_step "Revertendo snapshot [btrfs-snapper]: #${_target}..."
			_rp_elev snapper -c root rollback "${_target}" && _ui_ok "Snapshot #${_target} marcado para restauração (reinicie para aplicar)."
			;;
		btrfs-subvol)
			_bdir="${RESTORE_BTRFS_DIR:-/.snapshots}"
			_ui_step "Clonando snapshot editável [btrfs-subvol]: ${_bdir}/${_target}..."
			_rp_elev btrfs subvolume snapshot "${_bdir}/${_target}" "${_bdir}/${_target}-restored" && _ui_ok "Subvolume restaurável criado em '${_bdir}/${_target}-restored'."
			;;
		apfs-tmutil)
			_ui_warn "macOS SIP exige restauração de raiz APFS via macOS Recovery (Time Machine) para '${_target}'."
			return 0
			;;
		ntfs-vss)
			if ! _rp_win_is_admin; then
				_ui_err "Restaurar ponto [ntfs-vss] requer shell elevado (Administrador)."
				return 1
			fi
			_ps="$(_rp_ps_bin)"
			_ui_step "Iniciando restauração [ntfs-vss] para ponto #${_target}..."
			"${_ps}" -NoProfile -Command "Restore-Computer -RestorePoint ${_target}"
			;;
	esac
}

_rp_stage() {
	local _backend="$1" _target="${2:-}"
	if [ -z "${_target}" ] || ! _rp_valid_slot "${_target}"; then
		_ui_err "Uso: rp stage <nome> (ex.: rp stage 15.3-RELEASE)"
		return 1
	fi
	case "${_backend}" in
		zfs-bectl)
			if ! _rp_elev bectl list -H 2> "/dev/null" | awk -F '	' -v n="${_target}" '$1 == n { f=1 } END { exit !f }'; then
				_ui_step "Criando Boot Environment [zfs-bectl]: ${_target}..."
				_rp_elev bectl create "${_target}" || return 1
			fi
			_rp_elev bectl activate -t "${_target}" && _ui_ok "BE '${_target}' preparado e ativado temporariamente (-t) para o próximo boot!"
			;;
		zfs-beadm)
			if ! _rp_elev beadm list -H 2> "/dev/null" | awk -F ';' -v n="${_target}" '$1 == n { f=1 } END { exit !f }'; then
				_ui_step "Criando Boot Environment [zfs-beadm]: ${_target}..."
				_rp_elev beadm create "${_target}" || return 1
			fi
			_rp_elev beadm activate "${_target}" && _ui_ok "BE '${_target}' ativado para o próximo boot!"
			;;
		*)
			_ui_err "Subcomando 'stage' requer Boot Environments (zfs-bectl ou zfs-beadm)."
			return 1
			;;
	esac
}

_rp_promote() {
	local _backend="$1" _target="${2:-}"
	case "${_backend}" in
		zfs-bectl)
			[ -n "${_target}" ] || _target="$(_rp_elev bectl list -H 2> "/dev/null" | awk -F '	' '$2 ~ /N/ {print $1; exit}')"
			[ -n "${_target}" ] || { _ui_err "Nenhum BE ativo (N) encontrado para promover."; return 1; }
			_rp_elev bectl activate "${_target}" && _ui_ok "BE '${_target}' promovido a permanente (NR)!"
			;;
		zfs-beadm)
			[ -n "${_target}" ] || _target="$(_rp_elev beadm list -H 2> "/dev/null" | awk -F ';' '$3 ~ /N/ {print $1; exit}')"
			[ -n "${_target}" ] || { _ui_err "Nenhum BE ativo (N) encontrado para promover."; return 1; }
			_rp_elev beadm activate "${_target}" && _ui_ok "BE '${_target}' promovido a permanente (NR)!"
			;;
		*)
			_ui_err "Subcomando 'promote' requer Boot Environments (zfs-bectl ou zfs-beadm)."
			return 1
			;;
	esac
}

_rp_rename() {
	local _backend="$1" _old="${2:-}" _new="${3:-}"
	if [ -z "${_old}" ] || [ -z "${_new}" ] || ! _rp_valid_slot "${_old}" || ! _rp_valid_slot "${_new}"; then
		_ui_err "Uso: rp rename <antigo> <novo>"
		return 1
	fi
	case "${_backend}" in
		zfs-bectl) _rp_elev bectl rename "${_old}" "${_new}" && _ui_ok "BE renomeado: '${_old}' -> '${_new}'!" ;;
		zfs-beadm) _rp_elev beadm rename "${_old}" "${_new}" && _ui_ok "BE renomeado: '${_old}' -> '${_new}'!" ;;
		*) _ui_err "Subcomando 'rename' requer Boot Environments (zfs-bectl ou zfs-beadm)."; return 1 ;;
	esac
}

### --------------------------------
### PUBLIC DISPATCHER & ALIASES
### --------------------------------
restore-point() {
	local _cmd="${1:-list}" _backend=""
	case "${_cmd}" in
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
			  rename <old> <new>   Renomeia um Boot Environment existente (ex.: default -> 15.2-RELEASE)
			  restore, activate    Restaura ou ativa um ponto específico (<alvo>)
			  clean [slot|--all]   Remove todos os BEs/pontos inativos exceto N e R (ou só o slot dado)
			  backend              Imprime o backend nativo detectado (ou 'none')
			EOF
			return 0
			;;
		-i|--info)
			_shell_cmd_info "rp"
			return 0
			;;
		backend)
			_backend="$(_rp_detect_backend || true)"
			echo "${_backend:-none}"
			return 0
			;;
		status|list)
			_backend="$(_rp_detect_backend || true)"
			if [ -z "${_backend}" ]; then
				_ui_info "Nenhum backend nativo de ponto de restauração disponível neste ambiente."
				return 0
			fi
			_rp_list "${_backend}"
			return $?
			;;
		restore|activate)
			[ "$#" -ge 1 ] && shift 1
			_backend="$(_rp_detect_backend || true)"
			if [ -z "${_backend}" ]; then
				_ui_err "Nenhum backend nativo de ponto de restauração disponível neste ambiente."
				return 1
			fi
			_rp_restore "${_backend}" "${1:-}"
			return $?
			;;
		stage|next)
			[ "$#" -ge 1 ] && shift 1
			_backend="$(_rp_detect_backend || true)"
			[ -n "${_backend}" ] || { _ui_err "Nenhum backend nativo disponível neste ambiente."; return 1; }
			_rp_stage "${_backend}" "${1:-}"
			return $?
			;;
		promote|confirm)
			[ "$#" -ge 1 ] && shift 1
			_backend="$(_rp_detect_backend || true)"
			[ -n "${_backend}" ] || { _ui_err "Nenhum backend nativo disponível neste ambiente."; return 1; }
			_rp_promote "${_backend}" "${1:-}"
			return $?
			;;
		rename)
			[ "$#" -ge 1 ] && shift 1
			_backend="$(_rp_detect_backend || true)"
			[ -n "${_backend}" ] || { _ui_err "Nenhum backend nativo disponível neste ambiente."; return 1; }
			_rp_rename "${_backend}" "${1:-}" "${2:-}"
			return $?
			;;
		clean)
			_backend="$(_rp_detect_backend || true)"
			[ -n "${_backend}" ] || return 0
			[ "$#" -ge 1 ] && shift 1
			if [ -n "${1:-}" ]; then
				case "$1" in
					--all|-a) _rp_prune_slot "${_backend}" "ALL" "" ;;
					*)
						_rp_valid_slot "$1" || { _ui_err "Slot inválido '$1' (use [a-zA-Z0-9._-]+ ou --all)."; return 1; }
						_rp_prune_slot "${_backend}" "$1" ""
						;;
				esac
			else
				_rp_prune_slot "${_backend}" "ALL" ""
			fi
			_ui_ok "Limpeza total concluída [${_backend}] (apenas N/R preservados)!"
			return 0
			;;
		checkpoint|save)
			[ "$#" -ge 1 ] && shift 1
			_cmd="${1:-manual}"
			;;
	esac

	_rp_valid_slot "${_cmd}" || { _ui_err "Slot inválido '${_cmd}' (use apenas letras, números, '.', '_' ou '-')."; return 1; }

	_backend="$(_rp_detect_backend || true)"
	[ -n "${_backend}" ] || return 0
	_rp_create "${_backend}" "${_cmd}"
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
