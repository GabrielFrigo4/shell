# ----------------------------------------------------------------
# Library: Atomic 1-to-1 ZFS Boot Environment Checkpoints
# ----------------------------------------------------------------

### --------------------------------
### ZFS / BECTL RESTORE POINTS
### --------------------------------
_zfs_be_supported() {
	local _os="" _venv="" _root_ds=""
	if command -v _detect_os > "/dev/null" 2>&1; then
		_os="$(_detect_os)"
	else
		case "$(uname -s 2> "/dev/null" || echo unknown)" in FreeBSD*) _os="freebsd" ;; *) _os="other" ;; esac
	fi
	[ "${_os}" = "freebsd" ] || return 1
	if [ -n "${SHELL_VIRT_ENV_OVERRIDE:-}" ]; then
		_venv="${SHELL_VIRT_ENV_OVERRIDE}"
	elif command -v _detect_virt_env > "/dev/null" 2>&1; then
		_venv="$(_detect_virt_env)"
	else
		_venv="bare-metal"
	fi
	[ "${_venv}" = "bare-metal" ] || return 1
	command -v bectl > "/dev/null" 2>&1 || return 1
	command -v zfs > "/dev/null" 2>&1 || return 1
	_root_ds="$(zfs list -H -o name / 2> "/dev/null" || true)"
	case "${_root_ds}" in
		*/ROOT/*) return 0 ;;
	esac
	return 1
}

_zfs_be_elev() {
	if [ "$(id -u)" -eq 0 ]; then
		"$@"
	elif command -v _as_root > "/dev/null" 2>&1; then
		_as_root "$@"
	elif command -v doas > "/dev/null" 2>&1; then
		doas "$@"
	elif command -v sudo > "/dev/null" 2>&1; then
		sudo "$@"
	else
		"$@"
	fi
}

_zfs_be_prune_slot() {
	local _slot="$1" _keep="${2:-}" _name="" _active="" _rest="" _tab=""
	_tab="$(printf '\t')"
	_zfs_be_elev bectl list -H 2> "/dev/null" | while IFS="${_tab}" read -r _name _active _rest; do
		case "${_name}" in
			"env-auto-${_slot}-"*)
				[ -n "${_keep}" ] && [ "${_name}" = "${_keep}" ] && continue
				case "${_active}" in
					*N*|*R*)
						_ui_warn "BE anterior '${_name}' (${_active}) está ativo/bootado e foi preservado."
						;;
					*)
						_zfs_be_elev bectl destroy -o "${_name}" > "/dev/null" 2>&1 || true
						;;
				esac
				;;
		esac
	done
}

zfs-checkpoint() {
	local _cmd="${1:-agent}"
	case "${_cmd}" in
		-h|--help|help)
			cat <<- 'EOF'
			Uso: zfs-checkpoint [system|agent|status|clean] (aliases: be-save, checkpoint)

			Cria ponto de restauração ZFS (bectl) com rotação estrita 1-para-1:
			  system         Slot para atualizações de sistema/pacotes/ports
			  agent          Slot para alterações de Setup ou agente IA (padrão)
			  status, list   Lista Boot Environments atuais
			  clean [slot]   Remove BEs automáticos inativos do slot (preserva N/R)
			EOF
			return 0
			;;
		status|list)
			_zfs_be_supported || { _ui_info "ZFS/bectl indisponível neste ambiente."; return 0; }
			_zfs_be_elev bectl list
			return $?
			;;
		clean)
			_zfs_be_supported || return 0
			[ "$#" -ge 1 ] && shift 1
			if [ -n "${1:-}" ]; then
				case "$1" in
					system|agent) _zfs_be_prune_slot "$1" "" ;;
					*) _ui_err "Slot inválido '$1' (use system ou agent)."; return 1 ;;
				esac
			else
				_zfs_be_prune_slot "system" ""
				_zfs_be_prune_slot "agent" ""
			fi
			_ui_ok "Limpeza de BEs automáticos concluída!"
			return 0
			;;
		checkpoint|save)
			[ "$#" -ge 1 ] && shift 1
			_cmd="${1:-agent}"
			;;
	esac

	case "${_cmd}" in
		system|agent) ;;
		*) _ui_err "Slot inválido '${_cmd}' (use system ou agent)."; return 1 ;;
	esac

	_zfs_be_supported || return 0

	local _new="env-auto-${_cmd}-$(date +%Y%m%d-%H%M%S)"
	if _zfs_be_elev bectl list -H 2> "/dev/null" | awk -v n="${_new}" '$1 == n { f=1 } END { exit !f }'; then
		sleep 1
		_new="env-auto-${_cmd}-$(date +%Y%m%d-%H%M%S)"
	fi

	_ui_step "Criando ponto de restauração ZFS (${_new})..."
	if ! _zfs_be_elev bectl create "${_new}"; then
		_ui_err "Falha ao criar BE '${_new}'; ponto anterior preservado."
		return 1
	fi
	_zfs_be_prune_slot "${_cmd}" "${_new}"
	_ui_ok "Ponto de restauração ativo (1-para-1): ${_new}"
	return 0
}

unalias be-save checkpoint > "/dev/null" 2>&1 || true
alias be-save="zfs-checkpoint"
alias checkpoint="zfs-checkpoint"
