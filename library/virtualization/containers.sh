# ----------------------------------------------------------------
# Library: Native & Cross-OS System Container Orchestrators
# ----------------------------------------------------------------

_hyp_container_attach_share() {
	local _engine="$1" _target="$2" _share_dir="$3" _share_mode="${4:-rw}"
	[ -n "${_share_dir}" ] || return 0
	_share_dir="$(_hyp_validate_share_dir "${_share_dir}" "${_share_mode}")" || return 1
	_ui_sub "Anexando host share '${_share_dir}' (${_share_mode}) em '${_target}' (${_engine})..."
	case "${_engine}" in
		bastille)
			_as_root bastille cmd "${_target}" mkdir -p "${_share_dir}" > "/dev/null" 2>&1 || true
			_as_root bastille mount "${_target}" "${_share_dir}" "${_share_dir}" nullfs "${_share_mode}" 0 0 || return 1
			;;
		incus)
			incus config device remove "${_target}" hostshare > "/dev/null" 2>&1 || true
			if [ "${_share_mode}" = "ro" ]; then
				incus config device add "${_target}" hostshare disk "source=${_share_dir}" "path=${_share_dir}" "readonly=true" || return 1
			else
				incus config device add "${_target}" hostshare disk "source=${_share_dir}" "path=${_share_dir}" || return 1
			fi
			;;
		linuxulator)
			local _jroot="/compat/linux-jails/${_target}"
			_as_root mkdir -p "${_jroot}${_share_dir}" > "/dev/null" 2>&1 || true
			_as_root mount_nullfs -o "${_share_mode}" "${_share_dir}" "${_jroot}${_share_dir}" || return 1
			;;
		zone|lxzone)
			local _opts="rw"
			[ "${_share_mode}" = "ro" ] && _opts="ro"
			_as_root zonecfg -z "${_target}" "add fs; set dir=${_share_dir}; set special=${_share_dir}; set type=lofs; add options ${_opts}; end" > "/dev/null" 2>&1 || true
			;;
	esac
	local _meta_dir="${XDG_STATE_HOME:-${HOME}/.local/state}/shell/containers"
	mkdir -p "${_meta_dir}" 2> "/dev/null" || true
	printf '%s\n%s\n' "${_share_dir}" "${_share_mode}" >| "${_meta_dir}/${_engine}-${_target}.share" 2> "/dev/null" || true
}

_hyp_container_maybe_share() {
	[ "${_hyp_prov_share:-0}" -eq 1 ] || return 0
	_hyp_container_attach_share "$1" "$2" "${_hyp_prov_share_dir}" "${_hyp_prov_share_mode}"
}

_hyp_container_pwd_cd() {
	_hyp_py defaults container-pwd-cd -- "$1" "$2" "${PWD}"
}

_hyp_container_clear_meta() {
	local _engine="$1" _target="$2"
	rm -f "${XDG_STATE_HOME:-${HOME}/.local/state}/shell/containers/${_engine}-${_target}.share" 2> "/dev/null" || true
	_hyp_container_state_delete "${_engine}" "${_target}"
}

_hyp_container_is_server() {
	if [ "${_hyp_prov_setup_run:-}" = "server" ]; then
		printf '1\n'
	else
		printf '0\n'
	fi
}

_hyp_container_passwd_entry() {
	local _engine="$1" _target="$2" _user="$3"
	local _probe='while IFS=: read -r _u _ _uid _gid _ _home _sh; do if [ "${_u}" = "$1" ]; then printf "%s|%s|%s|%s" "${_uid}" "${_gid}" "${_home}" "${_sh}"; exit 0; fi; done < /etc/passwd'
	_hyp_ct_sh_exec "${_engine}" "${_target}" "${_probe}" "${_user}" 2> "/dev/null" || true
}

_hyp_container_setup_user() {
	local _engine="$1" _target="$2" _distro="$3" _user="$4" _is_server="${5:-0}"
	case "${_user}" in
		""|*[[:space:]:/]*)
			_ui_err "Usuário inválido para container: '${_user}'."
			return 1
			;;
	esac
	_hyp_container_state_save "${_engine}" "${_target}" "${_user}" "${_distro}" "${_is_server}" || return 1
	if [ "${_user}" = "root" ]; then
		return 0
	fi
	local _mode_label="nopass"
	[ "${_is_server}" = "1" ] && _mode_label="persist"
	_ui_sub "Configurando usuário '${_user}' em '${_target}' (${_engine}, elevação=${_mode_label})..."
	local _script='
		set -eu
		_eng="$1"; _dist="$2"; _u="$3"; _srv="$4"
		_mw="nopass"
		[ "${_srv}" = "1" ] && _mw="persist"
		_write_doas() {
			_wd_f="$1"
			mkdir -p "$(dirname "${_wd_f}")"
			if [ -f "${_wd_f}" ]; then
				_tmp="${_wd_f}.tmp.$$"
				grep -v -E "^permit[[:space:]]+(nopass|persist)[[:space:]]+${_u}[[:space:]]+as[[:space:]]+root$" "${_wd_f}" > "${_tmp}" || true
				printf "permit %s %s as root\n" "${_mw}" "${_u}" >> "${_tmp}"
				mv "${_tmp}" "${_wd_f}"
			else
				printf "permit %s %s as root\n" "${_mw}" "${_u}" > "${_wd_f}"
			fi
			chmod 0400 "${_wd_f}"
		}
		_write_sudo() {
			_ws_d="$1"
			mkdir -p "${_ws_d}"
			_sf="${_ws_d}/90-container-${_u}"
			if [ "${_srv}" = "1" ]; then
				printf "%s ALL=(ALL:ALL) ALL\n" "${_u}" > "${_sf}"
			else
				printf "%s ALL=(ALL:ALL) NOPASSWD: ALL\n" "${_u}" > "${_sf}"
			fi
			chmod 0440 "${_sf}"
		}
		case "${_eng}" in
			bastille)
				if ! pw usershow "${_u}" > "/dev/null" 2>&1; then
					pw useradd -n "${_u}" -m -G wheel -s /bin/sh
				else
					pw groupmod wheel -m "${_u}" > "/dev/null" 2>&1 || true
				fi
				if ! command -v doas > "/dev/null" 2>&1 || ! command -v sudo > "/dev/null" 2>&1; then
					pkg -N > "/dev/null" 2>&1 || env ASSUME_ALWAYS_YES=yes pkg bootstrap -f > "/dev/null" 2>&1 || true
					command -v doas > "/dev/null" 2>&1 || env ASSUME_ALWAYS_YES=yes pkg install -y doas || true
					command -v sudo > "/dev/null" 2>&1 || env ASSUME_ALWAYS_YES=yes pkg install -y sudo || true
				fi
				command -v doas > "/dev/null" 2>&1 && _write_doas /usr/local/etc/doas.conf || true
				command -v sudo > "/dev/null" 2>&1 && _write_sudo /usr/local/etc/sudoers.d || true
				;;
			zone)
				mkdir -p /export/home
				if ! id "${_u}" > "/dev/null" 2>&1; then
					useradd -m -d "/export/home/${_u}" -s /bin/sh "${_u}"
				fi
				if [ "${_srv}" = "1" ]; then
					usermod -P "" "${_u}" > "/dev/null" 2>&1 || true
				else
					usermod -P "Primary Administrator" "${_u}"
				fi
				;;
			*)
				if [ "${_dist}" = "alpine" ] || { [ ! -f /etc/debian_version ] && [ ! -f /etc/redhat-release ] && command -v apk > "/dev/null" 2>&1; }; then
					if ! id "${_u}" > "/dev/null" 2>&1; then
						adduser -D -s /bin/sh "${_u}"
					fi
					addgroup "${_u}" wheel > "/dev/null" 2>&1 || true
					if ! command -v doas > "/dev/null" 2>&1 || ! command -v sudo > "/dev/null" 2>&1; then
						if [ "${_eng}" = "linuxulator" ]; then
							apk add --no-cache doas 2> "/dev/null" || true
						else
							apk add --no-cache doas sudo || {
								command -v doas > "/dev/null" 2>&1 || apk add --no-cache doas || true
								command -v sudo > "/dev/null" 2>&1 || apk add --no-cache sudo || true
							}
						fi
					fi
					if command -v doas > "/dev/null" 2>&1; then
						_write_doas /etc/doas.conf
						[ -d /etc/doas.d ] && _write_doas /etc/doas.d/90-container.conf || true
					fi
					command -v sudo > "/dev/null" 2>&1 && _write_sudo /etc/sudoers.d || true
				else
					if ! command -v sudo > "/dev/null" 2>&1 || ! command -v doas > "/dev/null" 2>&1; then
						if command -v apt-get > "/dev/null" 2>&1; then
							apt-get update -qq > "/dev/null" 2>&1 || true
							command -v sudo > "/dev/null" 2>&1 || DEBIAN_FRONTEND=noninteractive apt-get install -y sudo || true
							command -v doas > "/dev/null" 2>&1 || DEBIAN_FRONTEND=noninteractive apt-get install -y opendoas || DEBIAN_FRONTEND=noninteractive apt-get install -y doas || true
						elif command -v dnf > "/dev/null" 2>&1; then
							command -v sudo > "/dev/null" 2>&1 || dnf install -y sudo || true
							command -v doas > "/dev/null" 2>&1 || dnf install -y opendoas || true
						elif command -v pacman > "/dev/null" 2>&1; then
							command -v sudo > "/dev/null" 2>&1 || pacman -Sy --noconfirm sudo || true
							command -v doas > "/dev/null" 2>&1 || pacman -Sy --noconfirm opendoas || true
						elif command -v zypper > "/dev/null" 2>&1; then
							command -v sudo > "/dev/null" 2>&1 || zypper --non-interactive install sudo || true
							command -v doas > "/dev/null" 2>&1 || zypper --non-interactive install opendoas || true
						elif command -v xbps-install > "/dev/null" 2>&1; then
							command -v sudo > "/dev/null" 2>&1 || xbps-install -Sy sudo || true
							command -v doas > "/dev/null" 2>&1 || xbps-install -Sy opendoas || true
						fi
					fi
					_sh_bin="/bin/sh"
					[ -x /bin/bash ] && _sh_bin="/bin/bash"
					if ! id "${_u}" > "/dev/null" 2>&1; then
						useradd -m -s "${_sh_bin}" "${_u}"
					fi
					_grp="wheel"
					grep -q "^sudo:" /etc/group 2> "/dev/null" && _grp="sudo"
					usermod -aG "${_grp}" "${_u}" > "/dev/null" 2>&1 || true
					_write_sudo /etc/sudoers.d
					command -v doas > "/dev/null" 2>&1 && _write_doas /etc/doas.conf || true
				fi
				;;
		esac
	'
	_hyp_ct_sh_exec "${_engine}" "${_target}" "${_script}" "${_engine}" "${_distro}" "${_user}" "${_is_server}"
}

_hyp_container_dry_run() {
	local _engine="$1" _target="$2" _distro="$3" _spec="$4" _ip="$5" _share="$6" _prof="$7" _isa_msg=""
	if ! _isa_msg="$(_hyp_py isa check -- "${_distro}")"; then
		_ui_err "Dry-run (${_engine} -> ${_target}, distro=${_distro}): incompatível — ${_isa_msg}"
		return 1
	fi
	_ui_ok "Dry-run container (${_engine} -> ${_target}, distro=${_distro}, spec=${_spec}, ip=${_ip}, share=${_share}, perfil=${_prof})."
	return 0
}

_hyp_container_consume_entry_flags() {
	_hyp_entry_user="${_hyp_custom_user:-}"
	_hyp_entry_name="${_hyp_custom_name:-}"
	_hyp_entry_pwd=0
	_hyp_entry_shift=0
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--root)
				_hyp_entry_user="root"
				_hyp_entry_shift=$(( _hyp_entry_shift + 1 ))
				shift 1
				;;
			-u|--user)
				if [ "$#" -lt 2 ] || [ -z "${2:-}" ]; then
					_ui_err "Flag '$1' exige o nome do usuário."
					return 1
				fi
				_hyp_entry_user="$2"
				_hyp_entry_shift=$(( _hyp_entry_shift + 2 ))
				shift 2
				;;
			--user=*)
				_hyp_entry_user="${1#--user=}"
				if [ -z "${_hyp_entry_user}" ]; then
					_ui_err "Flag '--user=' exige o nome do usuário."
					return 1
				fi
				_hyp_entry_shift=$(( _hyp_entry_shift + 1 ))
				shift 1
				;;
			-n|--name)
				if [ "$#" -lt 2 ] || [ -z "${2:-}" ]; then
					_ui_err "Flag '$1' exige o nome do container."
					return 1
				fi
				_hyp_entry_name="$2"
				_hyp_entry_shift=$(( _hyp_entry_shift + 2 ))
				shift 2
				;;
			--name=*)
				_hyp_entry_name="${1#--name=}"
				if [ -z "${_hyp_entry_name}" ]; then
					_ui_err "Flag '--name=' exige o nome do container."
					return 1
				fi
				_hyp_entry_shift=$(( _hyp_entry_shift + 1 ))
				shift 1
				;;
			--pwd|-C)
				_hyp_entry_pwd=1
				_hyp_entry_shift=$(( _hyp_entry_shift + 1 ))
				shift 1
				;;
			--)
				_hyp_entry_shift=$(( _hyp_entry_shift + 1 ))
				break
				;;
			*)
				break
				;;
		esac
	done
}

_hyp_container_exec_as() {
	local _engine="$1" _cmd_name="$2" _target="$3" _user="$4" _cd_prefix="$5"
	shift 5
	[ -n "${_user}" ] || _user="$(_hyp_resolve_container_user "${_engine}" "${_target}" "${_hyp_custom_distro:-}")"
	local _uid="" _gid="" _home="" _shell=""
	if [ "${_user}" != "root" ]; then
		local _pw=""
		_pw="$(_hyp_container_passwd_entry "${_engine}" "${_target}" "${_user}")"
		if [ -z "${_pw}" ]; then
			_ui_warn "Usuário '${_user}' ausente em '${_target}' (container legado); entrando como root. Execute '${_cmd_name} -n ${_target} bootstrap' para provisionar."
			_user="root"
		else
			_uid="${_pw%%'|'*}"; _pw="${_pw#*'|'}"
			_gid="${_pw%%'|'*}"; _pw="${_pw#*'|'}"
			_home="${_pw%%'|'*}"
			_shell="${_pw#*'|'}"
			if [ -z "${_home}" ]; then
				if [ "${_engine}" = "zone" ]; then _home="/export/home/${_user}"; else _home="/home/${_user}"; fi
			fi
			[ -n "${_shell}" ] || _shell="/bin/sh"
		fi
	fi
	local _login_cmd='s="$(command -v zsh 2> "/dev/null" || command -v bash 2> "/dev/null" || echo /bin/sh)"; exec "${s}" -l'
	if [ "${_user}" = "root" ]; then
		case "${_engine}" in
			bastille)
				if [ "$#" -gt 0 ]; then
					if [ -n "${_cd_prefix}" ]; then
						_as_root jexec "${_target}" /bin/sh -c "${_cd_prefix}$*"
					else
						_as_root bastille cmd "${_target}" "$@"
					fi
				elif [ -n "${_cd_prefix}" ]; then
					_as_root jexec "${_target}" /bin/sh -c "${_cd_prefix}exec \${SHELL:-/bin/sh} -l"
				else
					_as_root bastille console "${_target}"
				fi
				;;
			linuxulator)
				if [ "$#" -gt 0 ]; then
					_as_root jexec "${_target}" /bin/sh -c "export HOME=/root LANG=C.UTF-8 LC_CTYPE=C.UTF-8 LC_ALL=C.UTF-8; ${_cd_prefix}$*"
				else
					_as_root jexec "${_target}" /bin/sh -c "export HOME=/root LANG=C.UTF-8 LC_CTYPE=C.UTF-8 LC_ALL=C.UTF-8; cd /root 2> '/dev/null' || true; ${_cd_prefix}${_login_cmd}"
				fi
				;;
			incus)
				if [ "$#" -gt 0 ]; then
					if [ -n "${_cd_prefix}" ]; then
						incus exec "${_target}" -- /usr/bin/env sh -c "${_cd_prefix}$*"
					else
						incus exec "${_target}" -- "$@"
					fi
				elif [ -n "${_cd_prefix}" ]; then
					incus exec "${_target}" -- /usr/bin/env sh -c "${_cd_prefix}${_login_cmd}"
				else
					_hyp_incus_login_shell "${_target}"
				fi
				;;
			zone|lxzone)
				if [ "$#" -gt 0 ]; then
					_as_root zlogin "${_target}" /bin/sh -c "${_cd_prefix}$*"
				elif [ -n "${_cd_prefix}" ] || [ "${_engine}" = "lxzone" ]; then
					_as_root zlogin "${_target}" /bin/sh -c "${_cd_prefix}${_login_cmd}"
				else
					_as_root zlogin "${_target}"
				fi
				;;
		esac
		return $?
	fi
	case "${_engine}" in
		bastille)
			if [ "$#" -gt 0 ]; then
				if [ -n "${_cd_prefix}" ]; then
					_as_root jexec -l -U "${_user}" "${_target}" /bin/sh -c "${_cd_prefix}$*"
				else
					_as_root jexec -l -U "${_user}" "${_target}" "$@"
				fi
			elif [ -n "${_cd_prefix}" ]; then
				_as_root jexec -l -U "${_user}" "${_target}" /bin/sh -c "${_cd_prefix}${_login_cmd}"
			else
				_as_root jexec -l -U "${_user}" "${_target}"
			fi
			;;
		linuxulator)
			if [ "$#" -gt 0 ]; then
				local _qcmd=""
				_qcmd="$(_hyp_py defaults shell-quote -- "$@")"
				_as_root jexec "${_target}" /bin/sh -c 'export LANG=C.UTF-8 LC_CTYPE=C.UTF-8 LC_ALL=C.UTF-8; exec su - "$1" -c "$2"' _ "${_user}" "${_cd_prefix}${_qcmd}"
			else
				_as_root jexec "${_target}" /bin/sh -c 'export LANG=C.UTF-8 LC_CTYPE=C.UTF-8 LC_ALL=C.UTF-8; exec su - "$1" -c "$2"' _ "${_user}" "${_cd_prefix}${_login_cmd}"
			fi
			;;
		incus)
			if [ "$#" -gt 0 ]; then
				if [ -n "${_cd_prefix}" ]; then
					incus exec --user "${_uid}" --group "${_gid}" --cwd "${_home}" --env "HOME=${_home}" --env "USER=${_user}" --env "LOGNAME=${_user}" "${_target}" -- /usr/bin/env sh -c "${_cd_prefix}$*"
				else
					incus exec --user "${_uid}" --group "${_gid}" --cwd "${_home}" --env "HOME=${_home}" --env "USER=${_user}" --env "LOGNAME=${_user}" "${_target}" -- "$@"
				fi
			else
				incus exec --user "${_uid}" --group "${_gid}" --cwd "${_home}" --env "HOME=${_home}" --env "USER=${_user}" --env "LOGNAME=${_user}" "${_target}" -- /usr/bin/env sh -c "${_cd_prefix}${_login_cmd}"
			fi
			;;
		zone|lxzone)
			if [ "$#" -gt 0 ]; then
				_as_root zlogin -l "${_user}" "${_target}" /bin/sh -c "${_cd_prefix}$*"
			elif [ -n "${_cd_prefix}" ] || [ "${_engine}" = "lxzone" ]; then
				_as_root zlogin -l "${_user}" "${_target}" /bin/sh -c "${_cd_prefix}${_login_cmd}"
			else
				_as_root zlogin -l "${_user}" "${_target}"
			fi
			;;
	esac
}

_hyp_container_exists() {
	local _engine="$1" _target="$2"
	case "${_engine}" in
		bastille)
			[ -d "/usr/local/bastille/jails/${_target}" ] && return 0
			_as_root bastille list all 2> "/dev/null" | _hyp_py listing bastille-exists -- "${_target}"
			;;
		linuxulator)
			[ -f "/compat/linux-jails/${_target}/.lxc-ip" ] || _hyp_jail_running "${_target}"
			;;
		zone|lxzone)
			zoneadm -z "${_target}" list > "/dev/null" 2>&1
			;;
		incus)
			incus info "${_target}" > "/dev/null" 2>&1
			;;
		*) return 1 ;;
	esac
}

_hyp_container_list_candidates() {
	local _engine="$1"
	case "${_engine}" in
		linuxulator)
			_hyp_list_linux_jails "/compat/linux-jails" "${_hyp_custom_distro:-}"
			;;
		incus)
			LC_ALL=C incus list -c n -f csv 2> "/dev/null" | _hyp_py listing incus-names -- "${_hyp_custom_distro:-}"
			;;
		lxzone)
			zoneadm list -cp 2> "/dev/null" | _hyp_py listing zoneadm-ct-names -- lxzone "${_hyp_custom_distro:-}"
			;;
		zone)
			zoneadm list -cp 2> "/dev/null" | _hyp_py listing zoneadm-ct-names -- zone
			;;
		bastille)
			{ _as_root bastille list all 2> "/dev/null" || bastille list all 2> "/dev/null" || true; } | _hyp_py listing bastille-names
			;;
	esac
}

_hyp_container_pick_target() {
	local _engine="$1" _cmd="$2" _default_target="$3" _prompt_label="${4:-Qual container usar?}"
	local _cands="" _hyp_picked_item="" _hyp_picked_count=0 _hyp_was_picked=0
	_hyp_picked_ct="${_default_target}"
	_hyp_ct_was_picked=0
	[ -n "${_hyp_custom_name:-}" ] && return 0
	_cands="$(_hyp_container_list_candidates "${_engine}")"
	[ -n "${_cands}" ] || return 0
	_hyp_pick_from_list "Containers" "${_cmd}" "${_prompt_label}" "${_cands}" "${_default_target}" || return 1
	_hyp_picked_ct="${_hyp_picked_item}"
	_hyp_ct_was_picked="${_hyp_was_picked}"
	return 0
}

_hyp_container_desc() {
	local _cmd="$1" _label="$2"
	if [ "${_cmd}" = "lxc" ] && [ -n "${_hyp_custom_distro:-}" ]; then
		printf '%s (%s)' "${_label}" "$(_hyp_distro_title "${_hyp_custom_distro}")"
	else
		printf '%s' "${_label}"
	fi
}

_hyp_container_confirm_destroy() {
	local _engine="$1" _cmd="$2" _label="$3" _default_target="$4"
	shift 4
	_hyp_destroy_target="${_default_target}"
	local _force=0 _has_pos=0 _explicit=0
	_hyp_py_eval profile parse-destroy -- "${_default_target}" "$@" || return 1
	if [ "${_has_pos}" -ne 0 ] || [ -n "${_hyp_custom_name:-}" ]; then
		_explicit=1
	else
		local _hyp_picked_ct="" _hyp_ct_was_picked=0
		_hyp_container_pick_target "${_engine}" "${_cmd}" "${_default_target}" "Qual container remover?" || return 1
		_hyp_destroy_target="${_hyp_picked_ct}"
	fi
	if ! _hyp_container_exists "${_engine}" "${_hyp_destroy_target}" && ! { [ "${_engine}" = "linuxulator" ] && [ -d "/compat/linux-jails/${_hyp_destroy_target}" ]; }; then
		local _desc=""
		_desc="$(_hyp_container_desc "${_cmd}" "${_label}")"
		if [ "${_explicit}" -eq 1 ]; then
			_ui_warn "Container ${_desc} ('${_hyp_destroy_target}') não existe neste host (nada a fazer)."
			_ui_info "Execute '${_cmd} create ${_hyp_destroy_target}' para criar este container." >&2
		else
			_ui_warn "Nenhum container ${_desc} encontrado neste host (nada a fazer)."
			_ui_info "Execute '${_cmd} create' para criar um container ${_desc}." >&2
		fi
		return 2
	fi
	if [ "${_force}" -eq 0 ] && _hyp_is_interactive; then
		if ! _ui_confirm "Remover container ${_label} '${_hyp_destroy_target}'?"; then
			_ui_info "Cancelado." >&2
			return 2
		fi
	fi
	return 0
}

_hyp_container_require_or_prompt() {
	local _engine="$1" _cmd="$2" _label="$3" _target="$4"
	local _explicit="${5:-${_hyp_ct_explicit:-0}}" _chosen_distro="${_hyp_custom_distro:-}"
	[ -n "${_hyp_custom_name:-}" ] && _explicit=1
	local _desc=""
	_desc="$(_hyp_container_desc "${_cmd}" "${_label}")"
	_hyp_container_target="${_target}"
	_hyp_container_exists "${_engine}" "${_target}" && return 0
	local _confirm_msg=""
	if [ "${_explicit}" -eq 1 ]; then
		_ui_warn "Container ${_desc} ('${_target}') ainda não existe neste host."
		_confirm_msg="Deseja criar e provisionar '${_target}' agora?"
	else
		_ui_warn "Nenhum container ${_desc} encontrado neste host."
		_confirm_msg="Deseja criar e provisionar um container ${_desc} agora?"
	fi
	if ! _hyp_is_interactive; then
		if [ "${_explicit}" -eq 1 ]; then
			_ui_info "Execute '${_cmd} create ${_target}' para criar e provisionar este container." >&2
		else
			_ui_info "Execute '${_cmd} create' para criar e provisionar um container ${_desc}." >&2
		fi
		return 1
	fi
	if _ui_confirm "${_confirm_msg}"; then
		if [ "${_cmd}" = "lxc" ] && [ -z "${_chosen_distro}" ] && [ "${_explicit}" -eq 0 ] && [ -z "${_hyp_pos_1:-}" ]; then
			local _d_ans=""
			if [ "${_engine}" = "incus" ]; then
				_hyp_distro_menu_render "full" 2 >&2
				_ui_prompt _d_ans "Distro [1-11, padrão=1]: " "1" || _d_ans="1"
				case "${_d_ans}" in
					2|devuan)         _chosen_distro="devuan";    _target="${DEVUAN_CONTAINER_NAME:-devuan}" ;;
					3|rocky)          _chosen_distro="rocky";     _target="${ROCKY_CONTAINER_NAME:-rocky}" ;;
					4|alma|almalinux) _chosen_distro="almalinux"; _target="${ALMALINUX_CONTAINER_NAME:-almalinux}" ;;
					5|fedora)         _chosen_distro="fedora";    _target="${FEDORA_CONTAINER_NAME:-fedora}" ;;
					6|arch)           _chosen_distro="arch";      _target="${ARCH_CONTAINER_NAME:-arch}" ;;
					7|artix)          _chosen_distro="artix";     _target="${ARTIX_CONTAINER_NAME:-artix}" ;;
					8|alpine)         _chosen_distro="alpine";    _target="${ALPINE_CONTAINER_NAME:-alpine}" ;;
					9|chimera)        _chosen_distro="chimera";   _target="${CHIMERA_CONTAINER_NAME:-chimera}" ;;
					10|gentoo)        _chosen_distro="gentoo";    _target="${GENTOO_CONTAINER_NAME:-gentoo}" ;;
					11|void)          _chosen_distro="void";      _target="${VOID_CONTAINER_NAME:-void}" ;;
					*)                _chosen_distro="debian";    _target="${LINUX_CONTAINER_NAME:-debian}" ;;
				esac
			else
				_hyp_distro_menu_render "nosystemd" 2 >&2
				_ui_prompt _d_ans "Distro [1-6, padrão=1]: " "1" || _d_ans="1"
				case "${_d_ans}" in
					2|artix)   _chosen_distro="artix";   _target="${ARTIX_CONTAINER_NAME:-artix}" ;;
					3|alpine)  _chosen_distro="alpine";  _target="${ALPINE_CONTAINER_NAME:-alpine}" ;;
					4|chimera) _chosen_distro="chimera"; _target="${CHIMERA_CONTAINER_NAME:-chimera}" ;;
					5|gentoo)  _chosen_distro="gentoo";  _target="${GENTOO_CONTAINER_NAME:-gentoo}" ;;
					6|void)    _chosen_distro="void";    _target="${VOID_CONTAINER_NAME:-void}" ;;
					*)         _chosen_distro="devuan";  _target="${LINUX_CONTAINER_NAME:-devuan}" ;;
				esac
			fi
		fi
		_hyp_container_target="${_target}"
		if _hyp_container_exists "${_engine}" "${_target}"; then
			_ui_info "Container ${_label} '${_target}' já existe neste host; reutilizando." >&2
			return 0
		fi
		if [ -n "${_chosen_distro}" ]; then
			"${_cmd}" create "${_target}" --distro "${_chosen_distro}"
		else
			"${_cmd}" create "${_target}"
		fi
		return $?
	fi
	if [ "${_explicit}" -eq 1 ]; then
		_ui_info "Execute '${_cmd} create ${_target}' quando quiser criar este container." >&2
	else
		_ui_info "Execute '${_cmd} create' quando quiser criar um container ${_desc}." >&2
	fi
	return 1
}

_hyp_container_require_existing() {
	local _engine="$1" _cmd="$2" _label="$3" _target="$4"
	local _explicit="${5:-${_hyp_ct_explicit:-0}}"
	[ -n "${_hyp_custom_name:-}" ] && _explicit=1
	_hyp_container_exists "${_engine}" "${_target}" && return 0
	local _desc=""
	_desc="$(_hyp_container_desc "${_cmd}" "${_label}")"
	if [ "${_explicit}" -eq 1 ]; then
		_ui_warn "Container ${_desc} ('${_target}') não existe neste host (nada a fazer)."
		_ui_info "Execute '${_cmd} create ${_target}' para criar este container." >&2
	else
		_ui_warn "Nenhum container ${_desc} encontrado neste host (nada a fazer)."
		_ui_info "Execute '${_cmd} create' para criar um container ${_desc}." >&2
	fi
	return 1
}

_hyp_lxc_devuan_suite()       { _hyp_py_val images devuan-suite; }
_hyp_lxc_devuan_image() {
	if [ -n "${DEVUAN_CONTAINER_IMAGE:-}" ]; then
		printf '%s\n' "${DEVUAN_CONTAINER_IMAGE}"
		return 0
	fi
	local _suite=""
	_suite="$(_hyp_lxc_devuan_suite)" || return 1
	printf 'images:devuan/%s\n' "${_suite}"
}
_hyp_lxc_debian_stable_image(){ _hyp_py_val images debian-stable; }
_hyp_lxc_rocky_stable_image() { _hyp_py_val images rocky-stable; }
_hyp_lxc_almalinux_stable_image() {
	if [ -n "${ALMALINUX_CONTAINER_IMAGE:-}" ]; then
		printf '%s\n' "${ALMALINUX_CONTAINER_IMAGE}"
		return 0
	fi
	local _maj=""
	_maj="$(curl -fsSL "https://repo.almalinux.org/almalinux/" 2> "/dev/null" | grep -oE 'href="[0-9]+/"' | grep -oE '[0-9]+' | sort -n | tail -n 1 || true)"
	[ -n "${_maj}" ] || { _ui_err "Falha ao resolver dinamicamente AlmaLinux (defina ALMALINUX_CONTAINER_IMAGE)."; return 1; }
	printf 'images:almalinux/%s\n' "${_maj}"
}
_hyp_lxc_fedora_stable_image() {
	if [ -n "${FEDORA_CONTAINER_IMAGE:-}" ]; then
		printf '%s\n' "${FEDORA_CONTAINER_IMAGE}"
		return 0
	fi
	local _maj=""
	_maj="$(curl -fsSL "https://dl.fedoraproject.org/pub/fedora/linux/releases/" 2> "/dev/null" | grep -oE 'href="[0-9]+/"' | grep -oE '[0-9]+' | sort -n | tail -n 1 || true)"
	[ -n "${_maj}" ] || { _ui_err "Falha ao resolver dinamicamente Fedora (defina FEDORA_CONTAINER_IMAGE)."; return 1; }
	printf 'images:fedora/%s\n' "${_maj}"
}
_hyp_lxc_arch_image()         { _hyp_py_val images arch-image; }
_hyp_lxc_artix_image()        { _hyp_py_val images artix-image; }

_hyp_incus_get_ip() {
	LC_ALL=C incus list "$1" -c 4 --format csv 2> "/dev/null" | _hyp_py listing incus-ip || true
}

_hyp_lxc_ensure_kmods() {
	local _mod="" _missing="" _rc=0
	_missing="$(_hyp_flua_exec kmod-probe linux64 linux linprocfs linsysfs fdescfs tmpfs 2> "/dev/null")" || _rc=$?
	if [ "${_rc}" -eq 0 ]; then
		return 0
	elif [ "${_rc}" -eq 1 ]; then
		for _mod in ${_missing}; do
			_as_root kldload "${_mod}" > "/dev/null" 2>&1 || true
		done
		return 0
	fi
	for _mod in linux64 linux linprocfs linsysfs fdescfs tmpfs; do
		kldstat -q -m "${_mod}" 2> "/dev/null" || _as_root kldload "${_mod}" > "/dev/null" 2>&1 || true
	done
}

_hyp_lxc_linuxulator_mount_fs() {
	local _target="$1" _jroot="$2"
	_hyp_lxc_ensure_kmods
	_as_root mkdir -p "${_jroot}/dev" "${_jroot}/proc" "${_jroot}/sys" "${_jroot}/dev/fd" "${_jroot}/dev/shm" "${_jroot}/run" 2> "/dev/null" || true
	if ! mount | grep -q " on ${_jroot}/dev "; then
		_as_root mount -t devfs devfs "${_jroot}/dev" 2> "/dev/null" || true
	fi
	_as_root devfs -m "${_jroot}/dev" rule -s 4 applyset 2> "/dev/null" || true
	mount | grep -q " on ${_jroot}/proc " || _as_root mount -t linprocfs linprocfs "${_jroot}/proc" 2> "/dev/null" || true
	mount | grep -q " on ${_jroot}/sys " || _as_root mount -t linsysfs linsysfs "${_jroot}/sys" 2> "/dev/null" || true
	mount | grep -q " on ${_jroot}/dev/fd " || _as_root mount -t fdescfs -o linrdlnk fdescfs "${_jroot}/dev/fd" 2> "/dev/null" || true
	mount | grep -q " on ${_jroot}/dev/shm " || _as_root mount -t tmpfs -o mode=1777,size=512m tmpfs "${_jroot}/dev/shm" 2> "/dev/null" || true
	mount | grep -q " on ${_jroot}/run " || _as_root mount -t tmpfs -o mode=0755,size=64m tmpfs "${_jroot}/run" 2> "/dev/null" || true
	local _meta="${XDG_STATE_HOME:-${HOME}/.local/state}/shell/containers/linuxulator-${_target}.share"
	if [ -r "${_meta}" ]; then
		local _sdir="" _smode="rw"
		_sdir="$(sed -n '1p' "${_meta}" 2> "/dev/null" || true)"
		_smode="$(sed -n '2p' "${_meta}" 2> "/dev/null" || true)"
		[ "${_smode}" = "ro" ] || _smode="rw"
		if [ -n "${_sdir}" ] && [ -d "${_sdir}" ]; then
			_as_root mkdir -p "${_jroot}${_sdir}" 2> "/dev/null" || true
			mount | grep -q " on ${_jroot}${_sdir} " || _as_root mount_nullfs -o "${_smode}" "${_sdir}" "${_jroot}${_sdir}" 2> "/dev/null" || true
		fi
	fi
}

_hyp_lxc_linuxulator_umount_fs() {
	local _target="$1" _jroot="$2" _try=0 _mp="" _mps=""
	local _meta="${XDG_STATE_HOME:-${HOME}/.local/state}/shell/containers/linuxulator-${_target}.share"
	if [ -r "${_meta}" ]; then
		local _sdir=""
		_sdir="$(head -n 1 "${_meta}" 2> "/dev/null" || true)"
		[ -n "${_sdir}" ] && _as_root umount -f "${_jroot}${_sdir}" 2> "/dev/null" || true
	fi
	while [ "${_try}" -lt 4 ]; do
		_mps="$(mount 2> "/dev/null" | _hyp_py listing openrc-mounts -- "${_jroot}" || true)"
		[ -n "${_mps}" ] || break
		printf '%s\n' "${_mps}" | while IFS= read -r _mp; do
			[ -n "${_mp}" ] && _as_root umount -f "${_mp}" 2> "/dev/null" || true
		done
		_try=$(( _try + 1 ))
		sleep 0.3
	done
}

_hyp_lxc_openrc_harden_runlevels() {
	local _jroot="$1" _rl="" _svc=""
	for _rl in sysinit boot default; do
		for _svc in hwclock swclock udev eudev udev-trigger udev-settle kmod-static-nodes modules sysctl mount-ro localmount mountall mountkernfs mountdevsubfs checkroot checkfs root swap dmesg devfs mdev cgroups hostname networking fsck mtab procfs sysfs; do
			_as_root rm -f "${_jroot}/etc/runlevels/${_rl}/${_svc}" 2> "/dev/null" || true
		done
	done
}

_hyp_lxc_openrc_boot() {
	local _engine="$1" _target="$2"
	local _cmd='mkdir -p /run/openrc && touch /run/openrc/softlevel && if command -v openrc > "/dev/null" 2>&1; then openrc sysinit > "/dev/null" 2>&1 || true; openrc boot > "/dev/null" 2>&1 || true; openrc default > "/dev/null" 2>&1 || true; fi'
	case "${_engine}" in
		linuxulator|lxzone) _hyp_ct_sh_exec "${_engine}" "${_target}" "${_cmd}" 2> "/dev/null" || true ;;
	esac
}

_hyp_lxc_openrc_stop() {
	local _engine="$1" _target="$2"
	local _cmd='if command -v openrc > "/dev/null" 2>&1; then openrc shutdown > "/dev/null" 2>&1 || true; fi'
	case "${_engine}" in
		linuxulator|lxzone) _hyp_ct_sh_exec "${_engine}" "${_target}" "${_cmd}" 2> "/dev/null" || true ;;
	esac
}

_hyp_container_apply() {
	local _engine="$1" _target="$2" _p_ed="$3"
	local _p_sh="$4" _p_pr="$5" _p_sc="$6" _p_sr="$7" _p_va="$8"
	local _ct_user="${9:-root}"
	if [ "${_p_sh}" -eq 0 ] && [ "${_p_pr}" -eq 0 ] && [ "${_p_sc}" -eq 0 ] && [ "${_p_va}" -eq 0 ] && { [ -z "${_hyp_prov_agents:-}" ] || [ "${_hyp_prov_agents}" = "none" ]; }; then
		_ui_info "Modo virgin: nenhuma camada selecionada para '${_target}'."
		return 0
	fi
	_ui_step "Aplicando perfil '${_p_ed}' em '${_target}' (${_engine}, usuário=${_ct_user})..."
	local _payload='
		set -eu
		_eng="$1"; _sh="$2"; _pr="$3"; _sc="$4"; _sr="$5"; _va="$6"; _cu="${7:-root}"; _ed="${8:-none}"
		_ct_home="/root"
		if [ "${_cu}" != "root" ]; then
			_ct_home="$(while IFS=: read -r _u _ _ _ _ _hd _; do [ "${_u}" = "${_cu}" ] && { printf "%s" "${_hd}"; break; }; done < /etc/passwd 2> "/dev/null" || true)"
			if [ -z "${_ct_home}" ]; then
				if [ "${_eng}" = "zone" ]; then _ct_home="/export/home/${_cu}"; else _ct_home="/home/${_cu}"; fi
			fi
			mkdir -p "${_ct_home}"
		fi
		_pkgs=""
		if [ "${_sh}" -eq 1 ] || [ "${_pr}" -eq 1 ] || [ "${_sc}" -eq 1 ] || [ "${_va}" -eq 1 ]; then _pkgs="git"; fi
		if { [ "${_sh}" -eq 1 ] || [ "${_pr}" -eq 1 ] || [ "${_sc}" -eq 1 ]; } && ! command -v curl > "/dev/null" 2>&1; then _pkgs="${_pkgs:+${_pkgs} }curl"; fi
		if [ "${_va}" -eq 1 ]; then _pkgs="${_pkgs:+${_pkgs} }git-crypt"; fi
		if [ -n "${_pkgs}" ]; then
			if [ "${_eng}" = "bastille" ]; then
				pkg -N > "/dev/null" 2>&1 || env ASSUME_ALWAYS_YES=yes pkg bootstrap -f || true
				env ASSUME_ALWAYS_YES=yes pkg update || true
				env ASSUME_ALWAYS_YES=yes pkg install -y ${_pkgs}
			elif [ "${_eng}" = "zone" ]; then
				pkg update || true
				pkg install ${_pkgs} || true
			elif command -v apt-get > "/dev/null" 2>&1; then
				apt-get update -qq
				DEBIAN_FRONTEND=noninteractive apt-get install -y ${_pkgs}
			elif command -v dnf > "/dev/null" 2>&1; then
				dnf upgrade -y || true
				dnf install -y ${_pkgs}
			elif command -v pacman > "/dev/null" 2>&1; then
				pacman -Syu --noconfirm ${_pkgs}
			elif command -v apk > "/dev/null" 2>&1; then
				apk update
				apk upgrade --available || true
				if [ "${_eng}" = "linuxulator" ]; then
					apk add --no-cache ${_pkgs} || command -v git > "/dev/null" 2>&1
				else
					apk add --no-cache ${_pkgs}
				fi
			fi
		fi
		_sh_dir="${_ct_home}/.local/share/shell"
		[ "${_eng}" = "bastille" ] && [ "${_cu}" = "root" ] && _sh_dir="/usr/local/share/shell"
		if [ "${_sh}" -eq 1 ]; then
			mkdir -p "${_sh_dir%/*}"
			if [ -d "${_sh_dir}/.git" ]; then git -C "${_sh_dir}" pull --ff-only; else git clone https://github.com/GabrielFrigo4/shell.git "${_sh_dir}"; fi
		fi
		_repos=""
		[ "${_sc}" -eq 1 ] && _repos="setup"
		[ "${_pr}" -eq 1 ] && _repos="${_repos:+${_repos} }profile"
		if [ -n "${_repos}" ]; then
			mkdir -p "${_ct_home}/.local/share"
			for _r in ${_repos}; do
				_d="${_ct_home}/.local/share/${_r}"
				if [ -d "${_d}/.git" ]; then git -C "${_d}" pull --ff-only; else git clone "https://github.com/GabrielFrigo4/${_r}.git" "${_d}"; fi
			done
		fi
		if [ "${_cu}" != "root" ]; then
			mkdir -p "${_ct_home}/.local/share"
			chown -R "${_cu}" "${_ct_home}/.local" 2> "/dev/null" || true
		fi
		_stp_dir=""; [ -f "/usr/local/share/setup/setup.sh" ] && _stp_dir="/usr/local/share/setup" || { [ -f "${_ct_home}/.local/share/setup/setup.sh" ] && _stp_dir="${_ct_home}/.local/share/setup"; }
		if [ "${_sh}" -eq 1 ]; then
			if [ -n "${_stp_dir}" ]; then
				if [ "${_cu}" != "root" ]; then
					HOME="${_ct_home}" SUDO_USER="${_cu}" SHELL_CONTEXT=container sh "${_stp_dir}/setup.sh" shells || true
				else
					HOME="${_ct_home}" SHELL_CONTEXT=container sh "${_stp_dir}/setup.sh" shells || true
				fi
			else
				_tmp_setup="$(mktemp -d)"
				if git clone --depth 1 "https://github.com/GabrielFrigo4/setup.git" "${_tmp_setup}"; then
					if [ "${_cu}" != "root" ]; then
						HOME="${_ct_home}" SUDO_USER="${_cu}" SHELL_CONTEXT=container sh "${_tmp_setup}/setup.sh" shells || true
					else
						HOME="${_ct_home}" SHELL_CONTEXT=container sh "${_tmp_setup}/setup.sh" shells || true
					fi
				fi
				rm -rf "${_tmp_setup}"
			fi
			if [ "${_cu}" != "root" ]; then
				HOME="${_ct_home}" USER="${_cu}" LOGNAME="${_cu}" su "${_cu}" -c "export HOME=\"${_ct_home}\" USER=\"${_cu}\" LOGNAME=\"${_cu}\" SHELL_CONTEXT=container; sh \"${_sh_dir}/install.sh\""
			else
				HOME="${_ct_home}" SHELL_CONTEXT=container sh "${_sh_dir}/install.sh"
			fi
		fi
		if [ -n "${_sr}" ] && [ "${_sr}" != "none" ] && [ -n "${_stp_dir}" ]; then
			if [ "${_cu}" != "root" ]; then
				HOME="${_ct_home}" SUDO_USER="${_cu}" SHELL_CONTEXT=container sh "${_stp_dir}/setup.sh" "${_sr}"
			else
				HOME="${_ct_home}" SHELL_CONTEXT=container sh "${_stp_dir}/setup.sh" "${_sr}"
			fi
		fi
		if [ "${_pr}" -eq 1 ] && [ -f "${_ct_home}/.local/share/profile/profile.sh" ]; then
			if [ "${_cu}" != "root" ]; then
				HOME="${_ct_home}" USER="${_cu}" LOGNAME="${_cu}" su "${_cu}" -c "export HOME=\"${_ct_home}\" USER=\"${_cu}\" LOGNAME=\"${_cu}\"; sh \"${_ct_home}/.local/share/profile/profile.sh\" sync --headless"
			else
				HOME="${_ct_home}" sh "${_ct_home}/.local/share/profile/profile.sh" sync --headless
			fi
		fi
		if [ "${_cu}" != "root" ]; then
			chown -R "${_cu}" "${_ct_home}/.local" "${_ct_home}/.config" "${_ct_home}/.cache" 2> "/dev/null" || true
			if [ "${_sh}" -eq 1 ]; then
				_zsh_bin="$(command -v zsh 2> "/dev/null" || true)"
				if [ -n "${_zsh_bin}" ]; then
					if command -v pw > "/dev/null" 2>&1; then
						pw usermod "${_cu}" -s "${_zsh_bin}" > "/dev/null" 2>&1 || true
					elif command -v usermod > "/dev/null" 2>&1; then
						usermod -s "${_zsh_bin}" "${_cu}" > "/dev/null" 2>&1 || true
					fi
				fi
			fi
		fi
		if [ -n "${_pkgs}" ]; then
			if [ "${_eng}" = "bastille" ]; then
				pkg clean -ay > "/dev/null" 2>&1 || true
			elif command -v apt-get > "/dev/null" 2>&1; then
				apt-get clean > "/dev/null" 2>&1 || true
				rm -f /var/cache/apt/archives/*.deb /var/cache/apt/archives/partial/* > "/dev/null" 2>&1 || true
			elif command -v dnf > "/dev/null" 2>&1; then
				dnf clean packages > "/dev/null" 2>&1 || true
			elif command -v pacman > "/dev/null" 2>&1; then
				pacman -Scc --noconfirm > "/dev/null" 2>&1 || true
			elif command -v apk > "/dev/null" 2>&1; then
				rm -rf /var/cache/apk/* > "/dev/null" 2>&1 || true
			fi
		fi
	'
	_hyp_ct_sh_exec "${_engine}" "${_target}" "${_payload}" "${_engine}" "${_p_sh}" "${_p_pr}" "${_p_sc}" "${_p_sr}" "${_p_va}" "${_ct_user}" "${_p_ed:-none}" || return 1
	if [ "${_p_va}" -eq 1 ]; then
		local _vhome="/root"
		if [ "${_ct_user}" != "root" ]; then
			local _pw=""
			_pw="$(_hyp_container_passwd_entry "${_engine}" "${_target}" "${_ct_user}")"
			if [ -n "${_pw}" ]; then
				_pw="${_pw#*'|'*'|'}"
				_vhome="${_pw%%'|'*}"
			elif [ "${_engine}" = "zone" ]; then
				_vhome="/export/home/${_ct_user}"
			else
				_vhome="/home/${_ct_user}"
			fi
		fi
		_hyp_prov_container_vault_push "${_engine}" "${_target}" "${_vhome}/.local/share/vault" "${_ct_user}" "${_vhome}" || return 1
	fi
	if [ -n "${_p_ed:-}" ] && [ "${_p_ed}" != "none" ]; then
		local _ed_payload='
		set -eu
		_cu="$1"; _ed="$2"
		_ct_home="/root"
		if [ "${_cu}" != "root" ]; then
			_ct_home="$(while IFS=: read -r _u _ _ _ _ _hd _; do [ "${_u}" = "${_cu}" ] && { printf "%s" "${_hd}"; break; }; done < /etc/passwd 2> "/dev/null" || true)"
			[ -n "${_ct_home}" ] || _ct_home="/home/${_cu}"
		fi
		_stp_dir=""; [ -f "/usr/local/share/setup/setup.sh" ] && _stp_dir="/usr/local/share/setup" || { [ -f "${_ct_home}/.local/share/setup/setup.sh" ] && _stp_dir="${_ct_home}/.local/share/setup"; }
		[ -n "${_stp_dir}" ] && [ -f "${_stp_dir}/common/editors/install.sh" ] && HOME="${_ct_home}" sh "${_stp_dir}/common/editors/install.sh" "${_ed}" || true
		for _ei in "emacs:${_ct_home}/.emacs.d:emacs" "helix:${_ct_home}/.config/helix:helix" "neovim:${_ct_home}/.config/nvim:neovim" "vim:${_ct_home}/.vim:vim"; do
			_ek="${_ei%%:*}"; _er="${_ei#*:}"; _edst="${_er%%:*}"; _erep="${_er##*:}"
			case ",${_ed}," in *,all,*|*,"${_ek}",*) [ -d "${_edst}/.git" ] || { mkdir -p "$(dirname "${_edst}")"; git clone --depth 1 "https://github.com/GabrielFrigo4/${_erep}.git" "${_edst}" || true; } ;; esac
		done
		[ -f "${_ct_home}/.vim/vimrc" ] && [ ! -e "${_ct_home}/.vimrc" ] && ln -sf "${_ct_home}/.vim/vimrc" "${_ct_home}/.vimrc" || true
		if [ "${_cu}" != "root" ]; then chown -R "${_cu}" "${_ct_home}/.emacs.d" "${_ct_home}/.vim" "${_ct_home}/.vimrc" "${_ct_home}/.config" 2> "/dev/null" || true; fi
		'
		_hyp_ct_sh_exec "${_engine}" "${_target}" "${_ed_payload}" "${_ct_user}" "${_p_ed}" || return 1
	fi
	if [ -n "${_hyp_prov_agents:-}" ] && [ "${_hyp_prov_agents}" != "none" ]; then
		local _ag_tok="${HOME}/.gemini/antigravity-cli/antigravity-oauth-token"
		local _ag_cfg="${HOME}/.gemini/config/config.json"
		local _ag_home="/root"
		if [ "${_ct_user}" != "root" ]; then
			local _apw=""
			_apw="$(_hyp_container_passwd_entry "${_engine}" "${_target}" "${_ct_user}")"
			if [ -n "${_apw}" ]; then _apw="${_apw#*'|'*'|'}"; _ag_home="${_apw%%'|'*}"
			elif [ "${_engine}" = "zone" ]; then _ag_home="/export/home/${_ct_user}"
			else _ag_home="/home/${_ct_user}"; fi
		fi
		if [ -f "${_ag_tok}" ]; then
			local _tok_payload='set -eu; umask 077; _d="$1/.gemini/antigravity-cli"; mkdir -p "${_d}"; chmod 0700 "$1/.gemini" "${_d}"; cat > "${_d}/antigravity-oauth-token"; chmod 0600 "${_d}/antigravity-oauth-token"; [ "$2" != "root" ] && chown -R "$2" "$1/.gemini" 2> "/dev/null" || true'
			_hyp_ct_sh_exec "${_engine}" "${_target}" "${_tok_payload}" "${_ag_home}" "${_ct_user}" < "${_ag_tok}" || return 1
		fi
		if [ -f "${_ag_cfg}" ]; then
			local _cfg_payload='set -eu; umask 077; _d="$1/.gemini/config"; mkdir -p "${_d}"; chmod 0700 "$1/.gemini" "${_d}"; [ -f "${_d}/config.json" ] || { cat > "${_d}/config.json"; chmod 0600 "${_d}/config.json"; }; [ "$2" != "root" ] && chown -R "$2" "$1/.gemini" 2> "/dev/null" || true'
			_hyp_ct_sh_exec "${_engine}" "${_target}" "${_cfg_payload}" "${_ag_home}" "${_ct_user}" < "${_ag_cfg}" || return 1
		fi
		local _ag_payload='set -eu; _cu="$1"; _ag="$2"; _h="$3"; _stp=""; [ -f "/usr/local/share/setup/setup.sh" ] && _stp="/usr/local/share/setup" || { [ -f "${_h}/.local/share/setup/setup.sh" ] && _stp="${_h}/.local/share/setup"; }; if [ -n "${_stp}" ] && [ -f "${_stp}/common/ai/agents.sh" ]; then _os="$(uname -s 2> "/dev/null" || true)"; if [ "${_os}" = "Linux" ] && [ "${_cu}" != "root" ] && command -v su > "/dev/null" 2>&1; then _uid="$(id -u "${_cu}" 2> "/dev/null" || true)"; _xrd=""; case "${_uid}" in ""|*[!0-9]*) ;; *) _xrd=" XDG_RUNTIME_DIR=\"/run/user/${_uid}\"" ;; esac; HOME="${_h}" USER="${_cu}" LOGNAME="${_cu}" su "${_cu}" -c "export HOME=\"${_h}\" USER=\"${_cu}\" LOGNAME=\"${_cu}\"${_xrd}; sh \"${_stp}/common/ai/agents.sh\" \"${_ag}\"" || true; else HOME="${_h}" ANTIGRAVITY_REMOTE_USER="${_cu}" ANTIGRAVITY_REMOTE_HOME="${_h}" SUDO_USER="${_cu}" USER="${_cu}" sh "${_stp}/common/ai/agents.sh" "${_ag}" || true; fi; fi'
		_hyp_ct_sh_exec "${_engine}" "${_target}" "${_ag_payload}" "${_ct_user}" "${_hyp_prov_agents}" "${_ag_home}" || return 1
	fi
	return 0
}

_hyp_container_finish_create() {
	local _engine="$1" _target="$2" _virgin_msg="$3" _ok_msg="$4"
	local _distro="${5:-$(_hyp_resolve_container_distro "${_engine}" "${_target}" "${_hyp_custom_distro:-}")}"
	local _ct_user="${6:-${_hyp_prov_user:-${_hyp_custom_user:-$(_hyp_default_container_user "${_distro}")}}}"
	local _is_server="$(_hyp_container_is_server)"
	_hyp_container_setup_user "${_engine}" "${_target}" "${_distro}" "${_ct_user}" "${_is_server}" || return 1
	if [ "${_hyp_prov_shell}" -eq 0 ] && [ "${_hyp_prov_profile}" -eq 0 ] && [ "${_hyp_prov_setup_clone}" -eq 0 ] && [ -z "${_hyp_prov_editors:-}" ] && [ -z "${_hyp_prov_agents:-}" ] && [ "${_hyp_prov_vault}" -eq 0 ]; then
		_ui_info "${_virgin_msg}"
	else
		_hyp_container_apply "${_engine}" "${_target}" "${_hyp_prov_editors:-none}" "${_hyp_prov_shell}" "${_hyp_prov_profile}" "${_hyp_prov_setup_clone}" "${_hyp_prov_setup_run:-none}" "${_hyp_prov_vault}" "${_ct_user}" || return 1
	fi
	_ui_ok "${_ok_msg}"
}

_hyp_container_run_bootstrap() {
	local _engine="$1" _cmd="$2" _label="$3" _default_target="$4" _ensure_fn="$5"
	shift 5
	local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
	local _hyp_prov_editors="" _hyp_prov_agents="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir="" _hyp_prov_user=""
	_hyp_prov_parse_args "$@" || return 1
	local _target="${_hyp_pos_1:-${_default_target}}" _hyp_ct_explicit=0
	if [ -n "${_hyp_pos_1}" ] || [ -n "${_hyp_custom_name:-}" ]; then
		_hyp_ct_explicit=1
	else
		_hyp_container_pick_target "${_engine}" "${_cmd}" "${_target}" || return 1
		_target="${_hyp_picked_ct}"
	fi
	_hyp_container_require_or_prompt "${_engine}" "${_cmd}" "${_label}" "${_target}" "${_hyp_ct_explicit}" || return 1
	_target="${_hyp_container_target}"
	[ -n "${_ensure_fn}" ] && "${_ensure_fn}" "${_target}"
	_hyp_container_maybe_share "${_engine}" "${_target}" || return 1
	local _distro="$(_hyp_resolve_container_distro "${_engine}" "${_target}" "${_hyp_prov_distro:-${_hyp_custom_distro:-}}")"
	local _ct_user="${_hyp_prov_user:-${_hyp_custom_user:-$(_hyp_resolve_container_user "${_engine}" "${_target}" "${_distro}")}}"
	local _is_server="$(_hyp_container_is_server)"
	_hyp_container_setup_user "${_engine}" "${_target}" "${_distro}" "${_ct_user}" "${_is_server}" || return 1
	_hyp_container_apply "${_engine}" "${_target}" "${_hyp_prov_editors:-none}" "${_hyp_prov_shell}" "${_hyp_prov_profile}" "${_hyp_prov_setup_clone}" "${_hyp_prov_setup_run:-none}" "${_hyp_prov_vault}" "${_ct_user}"
}

### ================================
### FREEBSD CONTAINER BASTILLE
### ================================
freebsd-container() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help) _hyp_py help -- fbc; return 0 ;;
			-i|--info)      _shell_cmd_info "fbc"; return 0 ;;
		esac
	fi

	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" != "freebsd" ]; then
		_ui_err "fbc (BastilleBSD) é exclusivo do FreeBSD (SO atual: '${_host_os}')."
		return 1
	fi
	_hyp_require_not_container "fbc" || return 1

	if ! command -v bastille > "/dev/null" 2>&1; then
		_ui_step "BastilleBSD ausente: instalando automaticamente via pkg (out-of-the-box)..."
		_as_root env ASSUME_ALWAYS_YES=yes pkg install -y bastille || {
			_ui_err "Falha ao instalar BastilleBSD automaticamente."
			return 1
		}
	fi

	local _hyp_custom_name="" _hyp_custom_user="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _jail_name="${_hyp_custom_name:-${FREEBSD_JAIL_NAME:-freebsd}}"
	local _hyp_container_target="" _hyp_picked_ct="" _hyp_ct_was_picked=0 _hyp_ct_scoped=0 _hyp_ct_explicit=0
	[ -n "${_hyp_custom_name:-}" ] && _hyp_ct_explicit=1
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1
	case "${_action}" in
		create|init|bootstrap|destroy|rm|delete|--list|-l|list|ps|-ps|--ps|--dry-run) ;;
		*)
			_hyp_container_pick_target "bastille" "fbc" "${_jail_name}" || return 1
			_jail_name="${_hyp_picked_ct}"
			;;
	esac
	if [ -n "${_hyp_custom_name:-}" ] || [ "${_hyp_ct_was_picked}" -eq 1 ]; then _hyp_ct_scoped=1; fi

	case "${_action}" in
		create|init|--dry-run)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_editors="" _hyp_prov_agents="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir="" _hyp_prov_user="" _hyp_prov_dry_run=0
			[ "${_action}" = "--dry-run" ] && set -- --dry-run "$@"
			_hyp_prov_parse_args "$@" || return 1
			local _target_jail="${_hyp_pos_1:-${_jail_name}}"
			local _rel="${_hyp_pos_2:-$(freebsd-version -u 2> "/dev/null" | cut -d- -f1,2 || uname -r 2> "/dev/null" | cut -d- -f1,2 || true)}"
			[ -n "${_rel}" ] || { _ui_err "Não foi possível detectar o release do FreeBSD neste host."; return 1; }
			local _jip="${_hyp_pos_3:-$(_hyp_alloc_jail_ip "${_target_jail}")}"
			if [ "${_hyp_prov_dry_run}" -eq 1 ]; then
				_hyp_container_dry_run "bastille" "${_target_jail}" "freebsd" "${_rel}" "${_jip}" "${_hyp_prov_share_dir:-none}" "${_hyp_prov_setup_run:-default}"
				return $?
			fi
			_hyp_prov_prompt "${_target_jail}"
			_ui_step "Provisionando Jail FreeBSD '${_target_jail}' (${_rel}, ${_jip})..."
			if [ -f "/usr/local/etc/bastille/bastille.conf" ] && [ "$(sysrc -qn zfs_enable 2> "/dev/null" || true)" = "YES" ]; then
				if [ "$(sysrc -f /usr/local/etc/bastille/bastille.conf -qn bastille_zfs_enable 2> "/dev/null" || true)" != "YES" ]; then
					local _zpool="$(zpool list -H -o name 2> "/dev/null" | head -n 1 || true)"
					[ -n "${_zpool}" ] && _as_root sysrc -f /usr/local/etc/bastille/bastille.conf bastille_zfs_enable="YES" bastille_zfs_zpool="${_zpool}" > "/dev/null" 2>&1 || true
				fi
			fi
			if [ ! -f "/usr/local/bastille/releases/${_rel}/COPYRIGHT" ]; then
				_as_root bastille bootstrap "${_rel}" < "/dev/null" || return 1
			fi
			_as_root bastille create "${_target_jail}" "${_rel}" "${_jip}" || return 1
			_as_root bastille start "${_target_jail}" || return 1
			_hyp_container_maybe_share "bastille" "${_target_jail}" || return 1
			local _ct_user="${_hyp_prov_user:-${_hyp_custom_user:-$(_hyp_default_container_user "freebsd")}}"
			_hyp_container_finish_create "bastille" "${_target_jail}" \
				"Modo virgin: Jail '${_target_jail}' criada sem alterações adicionais." \
				"Jail '${_target_jail}' pronta!" "freebsd" "${_ct_user}"
			;;
		bootstrap)
			_hyp_container_run_bootstrap "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" "_hyp_bastille_ensure_up" "$@"
			;;
		destroy|rm|delete)
			local _hyp_destroy_target="" _rc=0
			_hyp_container_confirm_destroy "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" "$@" || { _rc=$?; [ "${_rc}" -eq 2 ] && return 0; return "${_rc}"; }
			local _target_jail="${_hyp_destroy_target}"
			_ui_step "Removendo container FreeBSD Jail '${_target_jail}'..."
			_as_root bastille stop "${_target_jail}" > "/dev/null" 2>&1 || true
			_as_root bastille destroy -ayf "${_target_jail}" 2> "/dev/null" || _as_root bastille destroy -y "${_target_jail}"
			_hyp_container_clear_meta "bastille" "${_target_jail}"
			if [ -n "${FREEBSD_JAIL_IP:-}" ] && [ -f "${HOME}/.ssh/known_hosts" ] && command -v ssh-keygen > "/dev/null" 2>&1; then
				ssh-keygen -R "${FREEBSD_JAIL_IP}" > "/dev/null" 2>&1 || true
			fi
			_ui_ok "Container FreeBSD Jail '${_target_jail}' removido sem vestígios!"
			;;
		--start|-s|start|up)
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			if _hyp_jail_running "${_jail_name}"; then
				_ui_info "Jail FreeBSD '${_jail_name}' já está em execução."
			else
				_ui_step "Iniciando Jail FreeBSD (${_jail_name})..."
				_as_root bastille start "${_jail_name}"
			fi
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_container_require_existing "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_ui_step "Parando Jail FreeBSD (${_jail_name})..."
			_as_root bastille stop "${_jail_name}"
			;;
		--restart|-r|restart|reboot)
			_hyp_container_require_existing "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_ui_step "Reiniciando Jail FreeBSD (${_jail_name})..."
			_as_root bastille restart "${_jail_name}"
			;;
		--list|-l|list|ps|-ps|--ps) _hyp_list_containers_table "freebsd" "fbc" ;;
		--status|status|info) if [ "${_hyp_ct_scoped}" -eq 1 ]; then _as_root bastille list "${_jail_name}"; else _as_root bastille list all; fi ;;
		push|pull|cp)
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			_hyp_ct_copy_op "bastille" "${_jail_name}" "${_action}" "$@"
			;;
		ip|--ip)
			_hyp_container_require_existing "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			local _fb_ip=""
			_fb_ip="$(_hyp_py defaults read-jail-ip -- "${_jail_name}" || true)"
			[ -n "${_fb_ip}" ] || _fb_ip="$(_hyp_jail_ip "${_jail_name}" || true)"
			[ -n "${_fb_ip}" ] || _fb_ip="${FREEBSD_JAIL_IP:-}"
			[ -n "${_fb_ip}" ] || { _ui_err "IP da Jail '${_jail_name}' não resolvido."; return 1; }
			printf '%s\n' "${_fb_ip}"
			;;
		--console|console|shell|"")
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0 _cd=""
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _jail_name="${_hyp_entry_name}"
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			_hyp_bastille_ensure_up "${_jail_name}"
			[ "${_hyp_entry_pwd}" -eq 1 ] && _cd="$(_hyp_container_pwd_cd "bastille" "${_jail_name}")"
			_hyp_container_exec_as "bastille" "fbc" "${_jail_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		exec)
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0 _cd=""
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _jail_name="${_hyp_entry_name}"
			if [ "$#" -eq 0 ]; then
				_ui_err "Subcomando 'exec' exige um comando."
				return 1
			fi
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			_hyp_bastille_ensure_up "${_jail_name}"
			[ "${_hyp_entry_pwd}" -eq 1 ] && _cd="$(_hyp_container_pwd_cd "bastille" "${_jail_name}")"
			_hyp_container_exec_as "bastille" "fbc" "${_jail_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		--pwd|-C)
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _jail_name="${_hyp_entry_name}"
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			_hyp_bastille_ensure_up "${_jail_name}"
			local _cd="$(_hyp_container_pwd_cd "bastille" "${_jail_name}")"
			_hyp_container_exec_as "bastille" "fbc" "${_jail_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		ssh)
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			local _fb_ip="" _entry_user=""
			_fb_ip="$(_hyp_py defaults read-jail-ip -- "${_jail_name}" || true)"
			[ -n "${_fb_ip}" ] || _fb_ip="${FREEBSD_JAIL_IP:-${FREEBSD_HOST_IP:-}}"
			[ -n "${_fb_ip}" ] || { _ui_err "IP da Jail '${_jail_name}' não resolvido."; return 1; }
			_entry_user="${_hyp_custom_user:-$(_hyp_resolve_container_user "bastille" "${_jail_name}" "freebsd")}"
			_hyp_ssh_connect "${_entry_user}" "${_fb_ip}" "$@"
			;;
		*)
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			_hyp_bastille_ensure_up "${_jail_name}"
			_hyp_container_exec_as "bastille" "fbc" "${_jail_name}" "${_hyp_custom_user}" "" "${_action}" "$@"
			;;
	esac
}
unalias fbc > "/dev/null" 2>&1 || true
fbc() { freebsd-container "$@"; }

### ================================
### LINUX CONTAINER CROSS-OS
### ================================
_hyp_lxc_jail_start() {
	local _target="$1" _jroot="$2" _jip="host"
	[ -f "${_jroot}/.lxc-ip" ] && _jip="$(cat "${_jroot}/.lxc-ip" 2> "/dev/null" || echo "host")"
	case "${_jip}" in
		192.168.10.*)
			if ifconfig bastille0 > "/dev/null" 2>&1; then
				_as_root jail -c "name=${_target}" "path=${_jroot}" "host.hostname=${_target}" "interface=bastille0" "ip4.addr=${_jip}" "ip6.addr=fd00:10::${_jip##*.}" "allow.raw_sockets" "persist" || return 1
				return 0
			fi
			;;
	esac
	_as_root jail -c "name=${_target}" "path=${_jroot}" "host.hostname=${_target}" "ip4=inherit" "ip6=inherit" "allow.raw_sockets" "persist" || return 1
}

_hyp_lxc_freebsd_linuxulator() {
	local _hyp_custom_name="" _hyp_custom_distro="" _hyp_custom_user="" _hyp_lead_shift=0
	_hyp_extract_leading_flags "$@" || return 1
	[ "${_hyp_lead_shift}" -gt 0 ] && shift "${_hyp_lead_shift}"
	if [ -n "${_hyp_custom_distro}" ]; then
		case "${_hyp_custom_distro}" in
			devuan|alpine|artix|gentoo|void|chimera) ;;
			*) _ui_err "Distro inválida: '${_hyp_custom_distro}' (use devuan, alpine, artix, gentoo, void ou chimera)."; return 1 ;;
		esac
	fi
	local _ct_name="${_hyp_custom_name:-}"
	if [ -z "${_ct_name}" ]; then
		case "${_hyp_custom_distro}" in
			alpine)  _ct_name="${ALPINE_CONTAINER_NAME:-alpine}" ;;
			artix)   _ct_name="${ARTIX_CONTAINER_NAME:-artix}" ;;
			chimera) _ct_name="${CHIMERA_CONTAINER_NAME:-chimera}" ;;
			gentoo)  _ct_name="${GENTOO_CONTAINER_NAME:-gentoo}" ;;
			void)    _ct_name="${VOID_CONTAINER_NAME:-void}" ;;
			*)       _ct_name="${LINUX_CONTAINER_NAME:-devuan}" ;;
		esac
	fi
	local _hyp_container_target="" _hyp_picked_ct="" _hyp_ct_was_picked=0 _hyp_ct_scoped=0 _hyp_ct_explicit=0
	[ -n "${_hyp_custom_name:-}" ] && _hyp_ct_explicit=1
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1
	case "${_action}" in
		create|init|bootstrap|destroy|rm|delete|--list|-l|list|ps|-ps|--ps|--dry-run) ;;
		*)
			_hyp_container_pick_target "linuxulator" "lxc" "${_ct_name}" || return 1
			_ct_name="${_hyp_picked_ct}"
			;;
	esac
	if [ -n "${_hyp_custom_name:-}" ] || [ "${_hyp_ct_was_picked}" -eq 1 ]; then _hyp_ct_scoped=1; fi
	local _jroot="/compat/linux-jails/${_ct_name}"

	case "${_action}" in
		create|init|--dry-run)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_editors="" _hyp_prov_agents="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir="" _hyp_prov_user="" _hyp_prov_dry_run=0
			[ "${_action}" = "--dry-run" ] && set -- --dry-run "$@"
			_hyp_prov_parse_args "$@" || return 1
			local _lxc_distro="${_hyp_prov_distro:-${_hyp_custom_distro:-devuan}}"
			if [ "${_hyp_prov_dry_run}" -eq 1 ]; then
				local _dr_name="${_hyp_pos_1:-${_ct_name}}"
				local _dr_ip="${_hyp_pos_3:-host}"
				if ifconfig bastille0 > "/dev/null" 2>&1; then _dr_ip="${_hyp_pos_3:-$(_hyp_alloc_jail_ip "${_dr_name}")}"; fi
				_hyp_container_dry_run "linuxulator" "${_dr_name}" "${_lxc_distro}" "${_hyp_pos_2:-auto}" "${_dr_ip}" "${_hyp_prov_share_dir:-none}" "${_hyp_prov_setup_run:-default}"
				return $?
			fi
			case "${_lxc_distro}" in
				devuan|alpine|artix|gentoo|void|chimera) ;;
				*) _ui_err "Distro inválida: '${_lxc_distro}' (use devuan, alpine, artix, gentoo, void ou chimera)."; return 1 ;;
			esac
			local _ct_user="${_hyp_prov_user:-${_hyp_custom_user:-$(_hyp_default_container_user "${_lxc_distro}")}}"
			if [ "${_lxc_distro}" = "alpine" ] && [ -z "${_hyp_custom_name}" ] && [ -z "${_hyp_pos_1}" ]; then
				_ct_name="${ALPINE_CONTAINER_NAME:-alpine}"
			elif [ "${_lxc_distro}" = "artix" ] && [ -z "${_hyp_custom_name}" ] && [ -z "${_hyp_pos_1}" ]; then
				_ct_name="${ARTIX_CONTAINER_NAME:-artix}"
			fi
			local _target="${_hyp_pos_1:-${_ct_name}}"
			_jroot="/compat/linux-jails/${_target}"
			if [ "${_lxc_distro}" = "alpine" ]; then
				_hyp_prov_prompt "${_target}"
				_ui_step "Provisionando Linux Jail (Linuxulator) '${_target}' (Alpine + OpenRC out-of-the-box)..."
				_hyp_lxc_ensure_kmods
				_as_root sysrc linux_enable="YES" > "/dev/null" 2>&1 || true
				_as_root service linux start > "/dev/null" 2>&1 || true
				if [ -d "${_jroot}" ] && [ ! -f "${_jroot}/.lxc-ip" ]; then
					_hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"
					_as_root rm -rf "${_jroot}"
				fi
				_as_root mkdir -p "${_jroot}"
				local _alp_base="" _alp_tgz=""
				_hyp_py_eval images alpine-minirootfs -- "$(uname -m)" || return 1
				local _alp_tmp="$(mktemp -d)"
				curl -fsSL "${_alp_base}/${_alp_tgz}" -o "${_alp_tmp}/${_alp_tgz}" || { rm -rf "${_alp_tmp}"; return 1; }
				curl -fsSL "${_alp_base}/${_alp_tgz}.sha256" -o "${_alp_tmp}/${_alp_tgz}.sha256" || { rm -rf "${_alp_tmp}"; return 1; }
				local _alp_exp="$(awk '{print $1}' "${_alp_tmp}/${_alp_tgz}.sha256")"
				local _alp_got="$(sha256 -q "${_alp_tmp}/${_alp_tgz}" 2> "/dev/null" || sha256sum "${_alp_tmp}/${_alp_tgz}" | awk '{print $1}')"
				if [ "${_alp_exp}" != "${_alp_got}" ]; then rm -rf "${_alp_tmp}"; _ui_err "Checksum SHA256 inválido para ${_alp_tgz}."; return 1; fi
				_as_root tar -xzf "${_alp_tmp}/${_alp_tgz}" -C "${_jroot}" || { rm -rf "${_alp_tmp}"; return 1; }
				rm -rf "${_alp_tmp}"
				_as_root cp /etc/resolv.conf "${_jroot}/etc/resolv.conf" 2> "/dev/null" || true
				if [ ! -s "${_jroot}/etc/resolv.conf" ] || grep -qE 'nameserver[[:space:]]+(127\.|::1)' "${_jroot}/etc/resolv.conf" 2> "/dev/null"; then
					printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' | _as_root tee "${_jroot}/etc/resolv.conf" > "/dev/null"
				fi
				local _lxc_ip="host"
				if ifconfig bastille0 > "/dev/null" 2>&1; then _lxc_ip="${_hyp_pos_3:-$(_hyp_alloc_jail_ip "${_target}")}"; fi
				printf '%s\n' "${_lxc_ip}" | _as_root tee "${_jroot}/.lxc-ip" > "/dev/null"
				local _lxc_ok=0
				trap 'if [ "${_lxc_ok:-0}" -eq 0 ]; then _as_root jail -r "${_target}" 2> "/dev/null" || true; _hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"; fi; trap - INT TERM' INT TERM
				_hyp_lxc_linuxulator_mount_fs "${_target}" "${_jroot}"
				_as_root chroot "${_jroot}" /sbin/apk add --no-cache openrc ca-certificates || true
				grep -q '^rc_sys=' "${_jroot}/etc/rc.conf" 2> "/dev/null" || printf 'rc_sys="lxc"\nrc_provide="loopback net localmount"\nrc_logger="NO"\n' | _as_root tee -a "${_jroot}/etc/rc.conf" > "/dev/null"
				_hyp_lxc_openrc_harden_runlevels "${_jroot}"
				if ! _hyp_lxc_jail_start "${_target}" "${_jroot}"; then _hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"; trap - INT TERM; return 1; fi
				_hyp_lxc_openrc_boot "linuxulator" "${_target}"
				if ! _hyp_container_maybe_share "linuxulator" "${_target}"; then _as_root jail -r "${_target}" 2> "/dev/null" || true; _hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"; trap - INT TERM; return 1; fi
				_lxc_ok=1
				trap - INT TERM
				_hyp_container_finish_create "linuxulator" "${_target}" \
					"Modo virgin: Linux Jail '${_target}' (Alpine + OpenRC) criada sem alterações adicionais." \
					"Linux Jail '${_target}' (Alpine + OpenRC) pronta!" "alpine" "${_ct_user}"
				return $?
			elif [ "${_lxc_distro}" = "artix" ]; then
				_hyp_prov_prompt "${_target}"
				_ui_step "Provisionando Linux Jail (Linuxulator) '${_target}' (Artix Linux + OpenRC out-of-the-box)..."
				_hyp_lxc_ensure_kmods
				_as_root sysrc linux_enable="YES" > "/dev/null" 2>&1 || true
				_as_root service linux start > "/dev/null" 2>&1 || true
				if [ -d "${_jroot}" ] && [ ! -f "${_jroot}/.lxc-ip" ]; then
					_ui_sub "Limpando tentativa anterior incompleta em '${_jroot}'..."
					_hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"
					_as_root rm -rf "${_jroot}"
				fi
				_as_root mkdir -p "${_jroot}"
				local _atx_tmp=""
				_atx_tmp="$(mktemp -d)" || return 1
				if [ -n "${ARTIX_ROOTFS_URL:-}" ]; then
					curl -fsSL "${ARTIX_ROOTFS_URL}" -o "${_atx_tmp}/artix-rootfs.tar" || { rm -rf "${_atx_tmp}"; return 1; }
					_as_root tar -xf "${_atx_tmp}/artix-rootfs.tar" -C "${_jroot}" || { rm -rf "${_atx_tmp}"; return 1; }
				else
					local _atx_layers=""
					_atx_layers="$(python3 - "${_atx_tmp}" << 'PYEOF'
import json, sys, urllib.request
from pathlib import Path

out_dir = Path(sys.argv[1])
repo = "artixlinux/artixlinux"
tag = "base"

def get_json(url, headers=None):
    req = urllib.request.Request(url, headers=headers or {})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read().decode("utf-8"))

tok_data = get_json(f"https://auth.docker.io/token?service=registry.docker.io&scope=repository:{repo}:pull")
token = tok_data["token"]
headers = {
    "Authorization": f"Bearer {token}",
    "Accept": "application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json",
}
manifest = get_json(f"https://registry-1.docker.io/v2/{repo}/manifests/{tag}", headers)
if "manifests" in manifest:
    selected = next(
        (m for m in manifest["manifests"] if m.get("platform", {}).get("architecture") == "amd64" and m.get("platform", {}).get("os") == "linux"),
        None,
    )
    if not selected:
        raise SystemExit("Manifest amd64/linux não encontrado para artixlinux/artixlinux:base")
    manifest = get_json(f"https://registry-1.docker.io/v2/{repo}/manifests/{selected['digest']}", headers)

layers = manifest.get("layers", [])
if not layers:
    raise SystemExit("Nenhuma camada OCI encontrada para artixlinux/artixlinux:base")

for idx, layer in enumerate(layers):
    digest = layer["digest"]
    dest = out_dir / f"layer-{idx:03d}.tar"
    req = urllib.request.Request(
        f"https://registry-1.docker.io/v2/{repo}/blobs/{digest}",
        headers={"Authorization": f"Bearer {token}"},
    )
    with urllib.request.urlopen(req, timeout=300) as resp, dest.open("wb") as fh:
        while chunk := resp.read(1024 * 1024):
            fh.write(chunk)
    print(dest)
PYEOF
)" || { rm -rf "${_atx_tmp}"; _ui_err "Falha ao baixar camadas OCI oficiais do Artix Linux (OpenRC)."; return 1; }
					local _layer=""
					for _layer in ${_atx_layers}; do
						_as_root tar --no-same-owner -xf "${_layer}" -C "${_jroot}" || { rm -rf "${_atx_tmp}"; return 1; }
					done
				fi
				rm -rf "${_atx_tmp}"
				if ! grep -q '^ID=artix' "${_jroot}/etc/os-release" 2> "/dev/null" && ! grep -q '^ID="artix"' "${_jroot}/etc/os-release" 2> "/dev/null"; then
					_ui_err "Bootstrap do Artix Linux falhou: /etc/os-release não identifica ID=artix em '${_jroot}'."
					return 1
				fi
				_as_root cp /etc/resolv.conf "${_jroot}/etc/resolv.conf" 2> "/dev/null" || true
				if [ ! -s "${_jroot}/etc/resolv.conf" ] || grep -qE 'nameserver[[:space:]]+(127\.|::1)' "${_jroot}/etc/resolv.conf" 2> "/dev/null"; then
					printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' | _as_root tee "${_jroot}/etc/resolv.conf" > "/dev/null"
				fi
				_as_root mkdir -p "${_jroot}/etc/pacman.d"
				if [ ! -s "${_jroot}/etc/pacman.d/mirrorlist" ]; then
					printf 'Server = https://mirrors.kernel.org/artixlinux/$repo/os/$arch\nServer = https://mirror1.artixlinux.org/repos/$repo/os/$arch\n' | _as_root tee "${_jroot}/etc/pacman.d/mirrorlist" > "/dev/null"
				fi
				if [ -f "${_jroot}/etc/pacman.conf" ]; then
					_as_root sed -i 's/^[[:space:]]*CheckSpace/#CheckSpace/' "${_jroot}/etc/pacman.conf" 2> "/dev/null" || true
					_as_root sed -i 's/^[[:space:]]*SandboxUser/#SandboxUser/' "${_jroot}/etc/pacman.conf" 2> "/dev/null" || true
				fi
				local _lxc_ip="host"
				if ifconfig bastille0 > "/dev/null" 2>&1; then _lxc_ip="${_hyp_pos_3:-$(_hyp_alloc_jail_ip "${_target}")}"; fi
				printf '%s\n' "${_lxc_ip}" | _as_root tee "${_jroot}/.lxc-ip" > "/dev/null"
				grep -q '^rc_sys=' "${_jroot}/etc/rc.conf" 2> "/dev/null" || printf 'rc_sys="lxc"\nrc_provide="loopback net localmount"\nrc_logger="NO"\n' | _as_root tee -a "${_jroot}/etc/rc.conf" > "/dev/null"
				_hyp_lxc_openrc_harden_runlevels "${_jroot}"
				grep -q "${_target}" "${_jroot}/etc/hosts" 2> "/dev/null" || printf '127.0.0.1\tlocalhost %s\n' "${_target}" | _as_root tee -a "${_jroot}/etc/hosts" > "/dev/null"
				local _lxc_ok=0
				trap 'if [ "${_lxc_ok:-0}" -eq 0 ]; then _as_root jail -r "${_target}" 2> "/dev/null" || true; _hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"; fi; trap - INT TERM' INT TERM
				_hyp_lxc_linuxulator_mount_fs "${_target}" "${_jroot}"
				if ! _hyp_lxc_jail_start "${_target}" "${_jroot}"; then _hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"; trap - INT TERM; return 1; fi
				_hyp_lxc_openrc_boot "linuxulator" "${_target}"
				if ! _hyp_container_maybe_share "linuxulator" "${_target}"; then _as_root jail -r "${_target}" 2> "/dev/null" || true; _hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"; trap - INT TERM; return 1; fi
				_lxc_ok=1
				trap - INT TERM
				_hyp_container_finish_create "linuxulator" "${_target}" \
					"Modo virgin: Linux Jail '${_target}' (Artix Linux + OpenRC) criada sem alterações adicionais." \
					"Linux Jail '${_target}' (Artix Linux + OpenRC) pronta!" "artix" "${_ct_user}"
				return $?
			elif [ "${_lxc_distro}" = "gentoo" ]; then
				local _gt_tmp _gt_arch _gt_base _gt_rel
				_gt_arch="$(uname -m)"
				case "${_gt_arch}" in
					arm64|aarch64) _gt_arch="arm64" ;;
					riscv64|riscv64gc) _gt_arch="riscv" ;;
					*) _gt_arch="amd64" ;;
				esac
				_gt_base="https://distfiles.gentoo.org/releases/${_gt_arch}/autobuilds"
				_gt_rel="$(curl -fsSL "${_gt_base}/latest-stage3-${_gt_arch}-openrc.txt" | awk '!/^#/ && /\.tar\.xz/{print $1; exit}')"
				[ -n "${_gt_rel}" ] || { _ui_err "Não foi possível resolver stage3 OpenRC oficial do Gentoo."; return 1; }
				_gt_tmp="$(mktemp -d)" || return 1
				curl -fsSL "${_gt_base}/${_gt_rel}" -o "${_gt_tmp}/stage3.tar.xz" || { rm -rf "${_gt_tmp}"; return 1; }
				_as_root tar -xpf "${_gt_tmp}/stage3.tar.xz" --xattrs-include='*.*' --numeric-owner -C "${_jroot}" || { rm -rf "${_gt_tmp}"; return 1; }
				rm -rf "${_gt_tmp}"
				_hyp_container_finish_create "linuxulator" "${_target}" \
					"Linux Jail '${_target}' (Gentoo OpenRC) pronta!" "gentoo" "${_ct_user}"
			elif [ "${_lxc_distro}" = "void" ]; then
				local _vd_tmp _vd_arch _vd_base _vd_tar
				_vd_arch="$(uname -m)"
				[ "${_vd_arch}" = "arm64" ] || [ "${_vd_arch}" = "aarch64" ] && _vd_arch="aarch64" || _vd_arch="x86_64"
				_vd_base="https://repo-default.voidlinux.org/live/current"
				_vd_tar="$(curl -fsSL "${_vd_base}/" | grep -oE "void-${_vd_arch}-musl-ROOTFS-[0-9]+\.tar\.xz" | sort -V | tail -n 1)"
				[ -n "${_vd_tar}" ] || { _ui_err "Não foi possível resolver ROOTFS musl oficial do Void Linux."; return 1; }
				_vd_tmp="$(mktemp -d)" || return 1
				curl -fsSL "${_vd_base}/${_vd_tar}" -o "${_vd_tmp}/void.tar.xz" || { rm -rf "${_vd_tmp}"; return 1; }
				_as_root tar -xpf "${_vd_tmp}/void.tar.xz" -C "${_jroot}" || { rm -rf "${_vd_tmp}"; return 1; }
				rm -rf "${_vd_tmp}"
				_hyp_container_finish_create "linuxulator" "${_target}" \
					"Linux Jail '${_target}' (Void Linux musl + runit) pronta!" "void" "${_ct_user}"
			elif [ "${_lxc_distro}" = "chimera" ]; then
				local _ch_tmp _ch_arch _ch_base _ch_tar
				_ch_arch="$(uname -m)"
				case "${_ch_arch}" in
					arm64|aarch64) _ch_arch="aarch64" ;;
					riscv64|riscv64gc) _ch_arch="riscv64" ;;
					*) _ch_arch="x86_64" ;;
				esac
				_ch_base="https://repo.chimera-linux.org/live/latest"
				_ch_tar="$(curl -fsSL "${_ch_base}/" | grep -oE "chimera-linux-${_ch_arch}-ROOTFS-[0-9]+-bootstrap\.tar\.gz" | sort -V | tail -n 1)"
				[ -n "${_ch_tar}" ] || { _ui_err "Não foi possível resolver ROOTFS oficial do Chimera Linux."; return 1; }
				_ch_tmp="$(mktemp -d)" || return 1
				curl -fsSL "${_ch_base}/${_ch_tar}" -o "${_ch_tmp}/chimera.tar.gz" || { rm -rf "${_ch_tmp}"; return 1; }
				_as_root tar -xzpf "${_ch_tmp}/chimera.tar.gz" -C "${_jroot}" || { rm -rf "${_ch_tmp}"; return 1; }
				rm -rf "${_ch_tmp}"
				_hyp_container_finish_create "linuxulator" "${_target}" \
					"Linux Jail '${_target}' (Chimera Linux musl + dinit) pronta!" "chimera" "${_ct_user}"
			elif [ "${_lxc_distro}" = "devuan" ]; then
				local _suite="${_hyp_pos_2:-}"
				if [ -z "${_suite}" ]; then
					_suite="$(_hyp_lxc_devuan_suite)" || return 1
				fi
				_hyp_prov_prompt "${_target}"
				_ui_step "Provisionando Linux Jail (Linuxulator) '${_target}' (Devuan ${_suite} + OpenRC out-of-the-box)..."
				if ! command -v debootstrap > "/dev/null" 2>&1; then
					_ui_sub "debootstrap ausente: instalando automaticamente via pkg..."
					_as_root env ASSUME_ALWAYS_YES=yes pkg install -y debootstrap || return 1
				fi
				_hyp_lxc_ensure_kmods
				_as_root sysrc linux_enable="YES" > "/dev/null" 2>&1 || true
				_as_root service linux start > "/dev/null" 2>&1 || true
				if [ -d "${_jroot}" ] && [ ! -f "${_jroot}/.lxc-ip" ]; then
					_ui_sub "Limpando tentativa anterior incompleta em '${_jroot}'..."
					_hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"
					_as_root rm -rf "${_jroot}"
				fi
				_as_root mkdir -p "${_jroot}"
				local _db_script="" _devuan_mirror="" _devuan_keyring=""
				_db_script="$(_hyp_py defaults find-debootstrap-script -- "${_suite}" || true)"
				_devuan_mirror="$(_hyp_py images devuan-mirror -- "${_suite}" || true)"
				[ -n "${_devuan_mirror}" ] || _devuan_mirror="https://deb.devuan.org/merged"
				for _kr_cand in "${DEVUAN_KEYRING:-}" "/usr/local/share/keyrings/devuan-archive-keyring.gpg" "/usr/share/keyrings/devuan-archive-keyring.gpg"; do
					if [ -n "${_kr_cand}" ] && [ -r "${_kr_cand}" ]; then _devuan_keyring="${_kr_cand}"; break; fi
				done
				if [ -z "${_devuan_keyring}" ]; then
					_ui_err "Keyring oficial do Devuan ausente (defina DEVUAN_KEYRING ou instale devuan-archive-keyring.gpg); abortando bootstrap fail-closed."
					return 1
				fi
				_as_root debootstrap --keyring="${_devuan_keyring}" --variant=minbase --include=openrc,ca-certificates,gnupg,devuan-keyring --exclude=systemd,systemd-sysv,sysvinit-core,sysv-rc,bootlogd "${_suite}" "${_jroot}" "${_devuan_mirror}" ${_db_script:+"${_db_script}"} || return 1
				_as_root mkdir -p "${_jroot}/etc/apt/preferences.d"
				_as_root cp /etc/resolv.conf "${_jroot}/etc/resolv.conf" 2> "/dev/null" || true
				if [ ! -s "${_jroot}/etc/resolv.conf" ] || grep -qE 'nameserver[[:space:]]+(127\.|::1)' "${_jroot}/etc/resolv.conf" 2> "/dev/null"; then
					printf 'nameserver 1.1.1.1\nnameserver 9.9.9.9\n' | _as_root tee "${_jroot}/etc/resolv.conf" > "/dev/null"
				fi
				local _lxc_ip="host"
				if ifconfig bastille0 > "/dev/null" 2>&1; then
					_lxc_ip="${_hyp_pos_3:-$(_hyp_alloc_jail_ip "${_target}")}"
				fi
				printf '%s\n' "${_lxc_ip}" | _as_root tee "${_jroot}/.lxc-ip" > "/dev/null"
				printf 'deb %s %s main contrib non-free non-free-firmware\ndeb %s %s-updates main contrib non-free non-free-firmware\ndeb %s %s-security main contrib non-free non-free-firmware\n' "${_devuan_mirror}" "${_suite}" "${_devuan_mirror}" "${_suite}" "${_devuan_mirror}" "${_suite}" | _as_root tee "${_jroot}/etc/apt/sources.list" > "/dev/null"
				printf 'Package: systemd systemd-sysv systemd-timesyncd systemd-resolved libpam-systemd\nPin: release *\nPin-Priority: -1\n' | _as_root tee "${_jroot}/etc/apt/preferences.d/no-systemd" > "/dev/null"
				grep -q '^rc_sys=' "${_jroot}/etc/rc.conf" 2> "/dev/null" || printf 'rc_sys="lxc"\nrc_provide="loopback net localmount"\nrc_logger="NO"\n' | _as_root tee -a "${_jroot}/etc/rc.conf" > "/dev/null"
				_hyp_lxc_openrc_harden_runlevels "${_jroot}"
				_as_root mkdir -p "${_jroot}/etc/default"
				printf 'LANG=C.UTF-8\nLC_CTYPE=C.UTF-8\nLC_ALL=C.UTF-8\n' | _as_root tee "${_jroot}/etc/default/locale" > "/dev/null"
				grep -q "${_target}" "${_jroot}/etc/hosts" 2> "/dev/null" || printf '127.0.0.1\tlocalhost %s\n' "${_target}" | _as_root tee -a "${_jroot}/etc/hosts" > "/dev/null"
				local _lxc_ok=0
				trap 'if [ "${_lxc_ok:-0}" -eq 0 ]; then _as_root jail -r "${_target}" 2> "/dev/null" || true; _hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"; fi; trap - INT TERM' INT TERM
				_hyp_lxc_linuxulator_mount_fs "${_target}" "${_jroot}"
				if ! _hyp_lxc_jail_start "${_target}" "${_jroot}"; then _hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"; trap - INT TERM; return 1; fi
				_hyp_lxc_openrc_boot "linuxulator" "${_target}"
				if ! _hyp_container_maybe_share "linuxulator" "${_target}"; then _as_root jail -r "${_target}" 2> "/dev/null" || true; _hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"; trap - INT TERM; return 1; fi
				_lxc_ok=1
				trap - INT TERM
				_hyp_container_finish_create "linuxulator" "${_target}" \
					"Modo virgin: Linux Jail '${_target}' (Devuan + OpenRC) criada sem alterações adicionais." \
					"Linux Jail '${_target}' (Devuan ${_suite} + OpenRC) pronta!" "devuan" "${_ct_user}"
			else
				_ui_err "Bootstrap Linuxulator não implementado para distro '${_lxc_distro}' (use devuan, alpine, artix, gentoo, void ou chimera)."
				return 1
			fi
			;;
		bootstrap)
			_hyp_container_run_bootstrap "linuxulator" "lxc" "Linux Jail" "${_ct_name}" "" "$@"
			;;
		destroy|rm|delete)
			local _hyp_destroy_target="" _rc=0
			_hyp_container_confirm_destroy "linuxulator" "lxc" "Linux Jail" "${_ct_name}" "$@" || { _rc=$?; [ "${_rc}" -eq 2 ] && return 0; return "${_rc}"; }
			local _target="${_hyp_destroy_target}"
			_jroot="/compat/linux-jails/${_target}"
			_ui_step "Removendo container Linux Jail '${_target}'..."
			_hyp_lxc_openrc_stop "linuxulator" "${_target}"
			_as_root jail -r "${_target}" 2> "/dev/null" || true
			_hyp_lxc_linuxulator_umount_fs "${_target}" "${_jroot}"
			if mount 2> "/dev/null" | grep -q " on ${_jroot}/"; then
				_ui_err "Ainda há pontos de montagem ativos sob '${_jroot}'; abortando rm -rf por segurança."
				return 1
			fi
			_as_root rm -rf "${_jroot}"
			_hyp_container_clear_meta "linuxulator" "${_target}"
			_ui_ok "Container Linux Jail '${_target}' removido sem vestígios!"
			;;
		--start|-s|start|up)
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			_jroot="/compat/linux-jails/${_ct_name}"
			if _hyp_jail_running "${_ct_name}"; then
				_ui_info "Linux Jail '${_ct_name}' já está em execução."
			else
				_ui_step "Iniciando Linux Jail '${_ct_name}' (OpenRC)..."
				_hyp_lxc_linuxulator_mount_fs "${_ct_name}" "${_jroot}"
				_hyp_lxc_jail_start "${_ct_name}" "${_jroot}" || return 1
				_hyp_lxc_openrc_boot "linuxulator" "${_ct_name}"
				_ui_ok "Linux Jail '${_ct_name}' iniciada (OpenRC ativo)!"
			fi
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_container_require_existing "linuxulator" "lxc" "Linux Jail" "${_ct_name}" || return 1
			_ui_step "Parando Linux Jail '${_ct_name}' (OpenRC shutdown)..."
			_hyp_lxc_openrc_stop "linuxulator" "${_ct_name}"
			_as_root jail -r "${_ct_name}" 2> "/dev/null" || true
			_hyp_lxc_linuxulator_umount_fs "${_ct_name}" "${_jroot}"
			_ui_ok "Linux Jail '${_ct_name}' parada!"
			;;
		--restart|-r|restart|reboot)
			_hyp_container_require_existing "linuxulator" "lxc" "Linux Jail" "${_ct_name}" || return 1
			_ui_step "Reiniciando Linux Jail '${_ct_name}'..."
			_hyp_lxc_openrc_stop "linuxulator" "${_ct_name}"
			_as_root jail -r "${_ct_name}" 2> "/dev/null" || true
			_hyp_lxc_linuxulator_umount_fs "${_ct_name}" "${_jroot}"
			_hyp_lxc_linuxulator_mount_fs "${_ct_name}" "${_jroot}"
			_hyp_lxc_jail_start "${_ct_name}" "${_jroot}" || return 1
			_hyp_lxc_openrc_boot "linuxulator" "${_ct_name}"
			_ui_ok "Linux Jail '${_ct_name}' reiniciada!"
			;;
		--list|-l|list|ps|-ps|--ps) _hyp_list_containers_table "freebsd" "lxc" ;;
		--status|status|info) jls -j "${_ct_name}" 2> "/dev/null" || _ui_info "Linux Jail '${_ct_name}' (OpenRC) parada." ;;
		push|pull|cp)
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			_hyp_ct_copy_op "linuxulator" "${_ct_name}" "${_action}" "$@"
			;;
		ip|--ip)
			_hyp_container_require_existing "linuxulator" "lxc" "Linux Jail" "${_ct_name}" || return 1
			_jroot="/compat/linux-jails/${_ct_name}"
			local _lxc_ip=""
			[ -f "${_jroot}/.lxc-ip" ] && _lxc_ip="$(cat "${_jroot}/.lxc-ip" 2> "/dev/null" || true)"
			[ -n "${_lxc_ip}" ] || _lxc_ip="$(_hyp_jail_ip "${_ct_name}" || true)"
			[ "${_lxc_ip}" = "host" ] && _lxc_ip="127.0.0.1"
			[ -n "${_lxc_ip}" ] || _lxc_ip="127.0.0.1"
			printf '%s\n' "${_lxc_ip}"
			;;
		--console|console|shell|"")
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0 _cd=""
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && { _ct_name="${_hyp_entry_name}"; _jroot="/compat/linux-jails/${_ct_name}"; }
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			if ! _hyp_jail_running "${_ct_name}"; then
				_hyp_lxc_freebsd_linuxulator -n "${_ct_name}" --start || return 1
			fi
			[ "${_hyp_entry_pwd}" -eq 1 ] && _cd="$(_hyp_container_pwd_cd "linuxulator" "${_ct_name}")"
			_hyp_container_exec_as "linuxulator" "lxc" "${_ct_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		exec)
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0 _cd=""
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && { _ct_name="${_hyp_entry_name}"; _jroot="/compat/linux-jails/${_ct_name}"; }
			if [ "$#" -eq 0 ]; then
				_ui_err "Subcomando 'exec' exige um comando."
				return 1
			fi
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			if ! _hyp_jail_running "${_ct_name}"; then
				_hyp_lxc_freebsd_linuxulator -n "${_ct_name}" --start || return 1
			fi
			[ "${_hyp_entry_pwd}" -eq 1 ] && _cd="$(_hyp_container_pwd_cd "linuxulator" "${_ct_name}")"
			_hyp_container_exec_as "linuxulator" "lxc" "${_ct_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		--pwd|-C)
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && { _ct_name="${_hyp_entry_name}"; _jroot="/compat/linux-jails/${_ct_name}"; }
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			if ! _hyp_jail_running "${_ct_name}"; then
				_hyp_lxc_freebsd_linuxulator -n "${_ct_name}" --start || return 1
			fi
			local _cd="$(_hyp_container_pwd_cd "linuxulator" "${_ct_name}")"
			_hyp_container_exec_as "linuxulator" "lxc" "${_ct_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		*)
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			if ! _hyp_jail_running "${_ct_name}"; then
				_hyp_lxc_freebsd_linuxulator -n "${_ct_name}" --start || return 1
			fi
			_hyp_container_exec_as "linuxulator" "lxc" "${_ct_name}" "${_hyp_custom_user}" "" "${_action}" "$@"
			;;
	esac
}

_hyp_lxc_illumos_lxzone() {
	local _hyp_custom_name="" _hyp_custom_distro="" _hyp_custom_user="" _hyp_lead_shift=0
	_hyp_extract_leading_flags "$@" || return 1
	[ "${_hyp_lead_shift}" -gt 0 ] && shift "${_hyp_lead_shift}"
	if [ -n "${_hyp_custom_distro}" ]; then
		case "${_hyp_custom_distro}" in
			devuan|alpine|artix|gentoo|void|chimera) ;;
			*) _ui_err "Distro inválida: '${_hyp_custom_distro}' (use devuan, alpine, artix, gentoo, void ou chimera)."; return 1 ;;
		esac
	fi
	local _ct_name="${_hyp_custom_name:-}"
	if [ -z "${_ct_name}" ]; then
		case "${_hyp_custom_distro}" in
			alpine)  _ct_name="${ALPINE_CONTAINER_NAME:-alpine}" ;;
			artix)   _ct_name="${ARTIX_CONTAINER_NAME:-artix}" ;;
			chimera) _ct_name="${CHIMERA_CONTAINER_NAME:-chimera}" ;;
			gentoo)  _ct_name="${GENTOO_CONTAINER_NAME:-gentoo}" ;;
			void)    _ct_name="${VOID_CONTAINER_NAME:-void}" ;;
			*)       _ct_name="${LINUX_CONTAINER_NAME:-devuan}" ;;
		esac
	fi
	local _hyp_container_target="" _hyp_picked_ct="" _hyp_ct_was_picked=0 _hyp_ct_scoped=0 _hyp_ct_explicit=0
	[ -n "${_hyp_custom_name:-}" ] && _hyp_ct_explicit=1
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1
	case "${_action}" in
		create|init|bootstrap|destroy|rm|delete|--list|-l|list|ps|-ps|--ps) ;;
		*)
			_hyp_container_pick_target "lxzone" "lxc" "${_ct_name}" || return 1
			_ct_name="${_hyp_picked_ct}"
			;;
	esac
	if [ -n "${_hyp_custom_name:-}" ] || [ "${_hyp_ct_was_picked}" -eq 1 ]; then _hyp_ct_scoped=1; fi

	case "${_action}" in
		create|init)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_editors="" _hyp_prov_agents="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir="" _hyp_prov_user=""
			_hyp_prov_parse_args "$@" || return 1
			local _lx_distro="${_hyp_prov_distro:-${_hyp_custom_distro:-devuan}}"
			case "${_lx_distro}" in
				devuan|alpine|artix|gentoo|void|chimera) ;;
				*) _ui_err "Distro inválida: '${_lx_distro}' (use devuan, alpine, artix, gentoo, void ou chimera)."; return 1 ;;
			esac
			if [ "${_lx_distro}" = "alpine" ] && [ -z "${_hyp_custom_name}" ] && [ -z "${_hyp_pos_1}" ]; then
				_ct_name="${ALPINE_CONTAINER_NAME:-alpine}"
			elif [ "${_lx_distro}" = "artix" ] && [ -z "${_hyp_custom_name}" ] && [ -z "${_hyp_pos_1}" ]; then
				_ct_name="${ARTIX_CONTAINER_NAME:-artix}"
			fi
			local _target="${_hyp_pos_1:-${_ct_name}}"
			local _img="${_hyp_pos_2:-${_lx_distro}}"
			local _ct_user="${_hyp_prov_user:-${_hyp_custom_user:-$(_hyp_default_container_user "${_lx_distro}")}}"
			_hyp_prov_prompt "${_target}"
			_ui_step "Provisionando LX-branded Zone '${_target}' (${_lx_distro} + OpenRC out-of-the-box) no illumos..."
			if ! command -v zadm > "/dev/null" 2>&1; then
				_ui_sub "zadm ausente: instalando automaticamente via pkg..."
				_as_root pkg install zadm || { _ui_err "Falha ao instalar zadm no illumos."; return 1; }
			fi
			_as_root zadm create -b lx -i "${_img}" "${_target}" || return 1
			_hyp_container_maybe_share "lxzone" "${_target}" || return 1
			_as_root zadm start "${_target}" || return 1
			_as_root zlogin "${_target}" /bin/sh -c 'if command -v apt-get > "/dev/null" 2>&1; then mkdir -p /etc/apt/preferences.d; printf "Package: systemd systemd-sysv\nPin: release *\nPin-Priority: -1\n" > /etc/apt/preferences.d/no-systemd; fi; grep -q "rc_sys=" /etc/rc.conf 2> "/dev/null" || printf "rc_sys=\"lxc\"\nrc_provide=\"loopback net\"\n" >> /etc/rc.conf; if ! command -v rc-service > "/dev/null" 2>&1; then if command -v apk > "/dev/null" 2>&1; then apk add --no-cache openrc ca-certificates; elif command -v apt-get > "/dev/null" 2>&1; then apt update && apt install -y openrc; fi; fi' > "/dev/null" 2>&1 || true
			_hyp_lxc_openrc_boot "lxzone" "${_target}"
			_hyp_container_finish_create "lxzone" "${_target}" \
				"Modo virgin: LX Zone '${_target}' criada sem alterações adicionais." \
				"LX-branded Zone '${_target}' pronta!" "${_lx_distro}" "${_ct_user}"
			;;
		bootstrap)
			_hyp_container_run_bootstrap "lxzone" "lxc" "LX Zone" "${_ct_name}" "" "$@"
			;;
		destroy|rm|delete)
			local _hyp_destroy_target="" _rc=0
			_hyp_container_confirm_destroy "lxzone" "lxc" "LX Zone" "${_ct_name}" "$@" || { _rc=$?; [ "${_rc}" -eq 2 ] && return 0; return "${_rc}"; }
			local _target="${_hyp_destroy_target}"
			_ui_step "Removendo container LX Zone '${_target}'..."
			if command -v zadm > "/dev/null" 2>&1; then _as_root zadm delete -f "${_target}"; else _as_root zoneadm -z "${_target}" halt 2> "/dev/null" || true; _as_root zoneadm -z "${_target}" uninstall -F; _as_root zonecfg -z "${_target}" delete -F; fi
			_hyp_container_clear_meta "lxzone" "${_target}"
			_ui_ok "Container LX Zone '${_target}' removido sem vestígios!"
			;;
		--start|-s|start|up)
			_hyp_container_require_or_prompt "lxzone" "lxc" "LX Zone" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			if [ "$(zoneadm -z "${_ct_name}" list -p 2> "/dev/null" | _hyp_py listing zone-state || true)" = "running" ]; then
				_ui_info "LX Zone '${_ct_name}' já está em execução."
			else
				_as_root zoneadm -z "${_ct_name}" boot && _hyp_lxc_openrc_boot "lxzone" "${_ct_name}"
			fi
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_container_require_existing "lxzone" "lxc" "LX Zone" "${_ct_name}" || return 1
			_hyp_lxc_openrc_stop "lxzone" "${_ct_name}"
			_as_root zoneadm -z "${_ct_name}" shutdown || _as_root zoneadm -z "${_ct_name}" halt
			;;
		--restart|-r|restart|reboot)
			_hyp_container_require_existing "lxzone" "lxc" "LX Zone" "${_ct_name}" || return 1
			_as_root zoneadm -z "${_ct_name}" reboot
			;;
		--list|-l|list|ps|-ps|--ps) _hyp_list_containers_table "illumos" "lxc" ;;
		--status|status|info) zoneadm -z "${_ct_name}" list -v 2> "/dev/null" || zoneadm list -cv ;;
		push|pull|cp)
			_hyp_container_require_or_prompt "lxzone" "lxc" "LX Zone" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			_hyp_ct_copy_op "lxzone" "${_ct_name}" "${_action}" "$@"
			;;
		--console|console|shell|"")
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0 _cd=""
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _ct_name="${_hyp_entry_name}"
			_hyp_container_require_or_prompt "lxzone" "lxc" "LX Zone" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			[ "${_hyp_entry_pwd}" -eq 1 ] && _cd="$(_hyp_container_pwd_cd "lxzone" "${_ct_name}")"
			_hyp_container_exec_as "lxzone" "lxc" "${_ct_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		exec)
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0 _cd=""
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _ct_name="${_hyp_entry_name}"
			if [ "$#" -eq 0 ]; then
				_ui_err "Subcomando 'exec' exige um comando."
				return 1
			fi
			_hyp_container_require_or_prompt "lxzone" "lxc" "LX Zone" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			[ "${_hyp_entry_pwd}" -eq 1 ] && _cd="$(_hyp_container_pwd_cd "lxzone" "${_ct_name}")"
			_hyp_container_exec_as "lxzone" "lxc" "${_ct_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		--pwd|-C)
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _ct_name="${_hyp_entry_name}"
			_hyp_container_require_or_prompt "lxzone" "lxc" "LX Zone" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			local _cd="$(_hyp_container_pwd_cd "lxzone" "${_ct_name}")"
			_hyp_container_exec_as "lxzone" "lxc" "${_ct_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		*)
			_hyp_container_require_or_prompt "lxzone" "lxc" "LX Zone" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			_hyp_container_exec_as "lxzone" "lxc" "${_ct_name}" "${_hyp_custom_user}" "" "${_action}" "$@"
			;;
	esac
}

linux-container() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help) _hyp_py help -- lxc; return 0 ;;
			-i|--info)      _shell_cmd_info "lxc"; return 0 ;;
		esac
	fi

	local _host_os="$(_hyp_get_os)"
	_hyp_require_not_container "lxc" || return 1

	case "${_host_os}" in
		freebsd) _hyp_lxc_freebsd_linuxulator "$@"; return $? ;;
		illumos) _hyp_lxc_illumos_lxzone "$@"; return $? ;;
		linux)   ;;
		*)
			_ui_err "lxc está disponível no Linux (Incus), FreeBSD (Linuxulator) e illumos (LX Zone) (SO atual: '${_host_os}')."
			return 1
			;;
	esac

	if ! command -v incus > "/dev/null" 2>&1; then
		_ui_step "Incus ausente: tentando instalar automaticamente (out-of-the-box)..."
		if command -v apt-get > "/dev/null" 2>&1; then
			_as_root apt update && _as_root apt install -y incus || true
		elif command -v dnf > "/dev/null" 2>&1; then
			_as_root dnf install -y incus || true
		elif command -v pacman > "/dev/null" 2>&1; then
			_as_root pacman -Sy --noconfirm incus || true
		fi
		if ! command -v incus > "/dev/null" 2>&1; then
			_ui_err "Incus não encontrado. Instale o Incus ou execute Setup linux/container/incus.sh."
			return 1
		fi
	fi

	local _hyp_custom_name="" _hyp_custom_distro="" _hyp_custom_user="" _hyp_lead_shift=0
	_hyp_extract_leading_flags "$@" || return 1
	[ "${_hyp_lead_shift}" -gt 0 ] && shift "${_hyp_lead_shift}"
	if [ -n "${_hyp_custom_distro}" ]; then
		case "${_hyp_custom_distro}" in
			debian|devuan|rocky|almalinux|fedora|alpine|arch|artix|gentoo|void|chimera) ;;
			*) _ui_err "Distro inválida: '${_hyp_custom_distro}' (use debian, devuan, rocky, almalinux, fedora, alpine, arch, artix, gentoo, void ou chimera)."; return 1 ;;
		esac
	fi
	local _container_name="${_hyp_custom_name:-}"
	if [ -z "${_container_name}" ]; then
		case "${_hyp_custom_distro}" in
			devuan)    _container_name="${DEVUAN_CONTAINER_NAME:-devuan}" ;;
			rocky)     _container_name="${ROCKY_CONTAINER_NAME:-rocky}" ;;
			almalinux) _container_name="${ALMALINUX_CONTAINER_NAME:-almalinux}" ;;
			fedora)    _container_name="${FEDORA_CONTAINER_NAME:-fedora}" ;;
			arch)      _container_name="${ARCH_CONTAINER_NAME:-arch}" ;;
			artix)     _container_name="${ARTIX_CONTAINER_NAME:-artix}" ;;
			alpine)    _container_name="${ALPINE_CONTAINER_NAME:-alpine}" ;;
			chimera)   _container_name="${CHIMERA_CONTAINER_NAME:-chimera}" ;;
			gentoo)    _container_name="${GENTOO_CONTAINER_NAME:-gentoo}" ;;
			void)      _container_name="${VOID_CONTAINER_NAME:-void}" ;;
			*)         _container_name="${LINUX_CONTAINER_NAME:-debian}" ;;
		esac
	fi
	local _hyp_container_target="" _hyp_picked_ct="" _hyp_ct_was_picked=0 _hyp_ct_scoped=0 _hyp_ct_explicit=0
	[ -n "${_hyp_custom_name:-}" ] && _hyp_ct_explicit=1
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1
	case "${_action}" in
		create|init|bootstrap|destroy|rm|delete|--list|-l|list|ps|-ps|--ps|--dry-run) ;;
		*)
			_hyp_container_pick_target "incus" "lxc" "${_container_name}" || return 1
			_container_name="${_hyp_picked_ct}"
			;;
	esac
	if [ -n "${_hyp_custom_name:-}" ] || [ "${_hyp_ct_was_picked}" -eq 1 ]; then _hyp_ct_scoped=1; fi

	case "${_action}" in
		create|init|--dry-run)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_editors="" _hyp_prov_agents="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir="" _hyp_prov_user="" _hyp_prov_dry_run=0
			[ "${_action}" = "--dry-run" ] && set -- --dry-run "$@"
			_hyp_prov_parse_args "$@" || return 1
			local _incus_distro="${_hyp_prov_distro:-${_hyp_custom_distro:-debian}}"
			if [ "${_hyp_prov_dry_run}" -eq 1 ]; then
				_hyp_container_dry_run "incus" "${_hyp_pos_1:-${_container_name}}" "${_incus_distro}" "${_hyp_pos_2:-auto}" "dhcp" "${_hyp_prov_share_dir:-none}" "${_hyp_prov_setup_run:-default}"
				return $?
			fi
			case "${_incus_distro}" in
				debian|devuan|rocky|almalinux|fedora|alpine|arch|artix|gentoo|void|chimera) ;;
				*) _ui_err "Distro inválida: '${_incus_distro}' (use debian, devuan, rocky, almalinux, fedora, alpine, arch, artix, gentoo, void ou chimera)."; return 1 ;;
			esac
			if [ -z "${_hyp_custom_name}" ] && [ -z "${_hyp_pos_1}" ]; then
				case "${_incus_distro}" in
					devuan)    _container_name="${DEVUAN_CONTAINER_NAME:-devuan}" ;;
					rocky)     _container_name="${ROCKY_CONTAINER_NAME:-rocky}" ;;
					almalinux) _container_name="${ALMALINUX_CONTAINER_NAME:-almalinux}" ;;
					fedora)    _container_name="${FEDORA_CONTAINER_NAME:-fedora}" ;;
					arch)      _container_name="${ARCH_CONTAINER_NAME:-arch}" ;;
					artix)     _container_name="${ARTIX_CONTAINER_NAME:-artix}" ;;
					alpine)    _container_name="${ALPINE_CONTAINER_NAME:-alpine}" ;;
					chimera)   _container_name="${CHIMERA_CONTAINER_NAME:-chimera}" ;;
					gentoo)    _container_name="${GENTOO_CONTAINER_NAME:-gentoo}" ;;
					void)      _container_name="${VOID_CONTAINER_NAME:-void}" ;;
					*)         _container_name="${LINUX_CONTAINER_NAME:-debian}" ;;
				esac
			fi
			local _target_ct="${_hyp_pos_1:-${_container_name}}"
			local _image="${_hyp_pos_2:-}"
			if [ -z "${_image}" ]; then
				case "${_incus_distro}" in
					devuan) _image="$(_hyp_lxc_devuan_image)" || return 1 ;;
					alpine) _image="images:alpine/edge" ;;
					rocky)  _image="$(_hyp_lxc_rocky_stable_image)" || return 1 ;;
					arch)   _image="$(_hyp_lxc_arch_image)" || return 1 ;;
					artix)  _image="$(_hyp_lxc_artix_image)" || return 1 ;;
					almalinux) _image="$(_hyp_lxc_almalinux_stable_image)" || return 1 ;;
					fedora)    _image="$(_hyp_lxc_fedora_stable_image)" || return 1 ;;
					gentoo)    _image="images:gentoo/openrc" ;;
					void)      _image="images:voidlinux/current" ;;
					chimera)   _image="images:chimera/current" ;;
					*)      _image="$(_hyp_lxc_debian_stable_image)" || return 1 ;;
				esac
			fi
			if [ "${_incus_distro}" = "rocky" ] && [ -z "${ROCKY_CONTAINER_IMAGE:-}" ] && [ -z "${_hyp_pos_2:-}" ]; then
				_hyp_warn_x86_64_v3 "Rocky Linux" "ROCKY_CONTAINER_IMAGE"
			fi
			_hyp_prov_prompt "${_target_ct}"
			_ui_step "Provisionando container Incus '${_target_ct}' (${_image})..."
			_hyp_incus_net_compat
			incus launch "${_image}" "${_target_ct}" || return 1
			local _iw=0
			while [ "${_iw}" -lt 20 ]; do
				[ -n "$(_hyp_incus_get_ip "${_target_ct}" 2> "/dev/null" || true)" ] && break
				sleep 1; _iw=$((_iw + 1))
			done
			_hyp_container_maybe_share "incus" "${_target_ct}" || return 1
			local _ct_user="${_hyp_prov_user:-${_hyp_custom_user:-$(_hyp_default_container_user "${_incus_distro}")}}"
			_hyp_container_finish_create "incus" "${_target_ct}" \
				"Modo virgin: container '${_target_ct}' criado sem alterações adicionais." \
				"Container '${_target_ct}' pronto!" "${_incus_distro}" "${_ct_user}"
			;;
		bootstrap)
			_hyp_container_run_bootstrap "incus" "lxc" "Linux Incus" "${_container_name}" "_hyp_incus_ensure_up" "$@"
			;;
		destroy|rm|delete)
			local _hyp_destroy_target="" _rc=0
			_hyp_container_confirm_destroy "incus" "lxc" "Linux Incus" "${_container_name}" "$@" || { _rc=$?; [ "${_rc}" -eq 2 ] && return 0; return "${_rc}"; }
			local _target_ct="${_hyp_destroy_target}"
			local _ct_ip="$(_hyp_incus_get_ip "${_target_ct}")"
			_ui_step "Removendo container Linux Incus '${_target_ct}'..."
			incus delete --force "${_target_ct}"
			_hyp_container_clear_meta "incus" "${_target_ct}"
			if [ -n "${_ct_ip}" ] && [ -f "${HOME}/.ssh/known_hosts" ] && command -v ssh-keygen > "/dev/null" 2>&1; then
				ssh-keygen -R "${_ct_ip}" > "/dev/null" 2>&1 || true
			fi
			_ui_ok "Container Linux Incus '${_target_ct}' removido sem vestígios!"
			;;
		--start|-s|start|up)
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			if LC_ALL=C incus info "${_container_name}" 2> "/dev/null" | grep -qi "^Status:[[:space:]]*Running"; then
				_ui_info "Container Linux Incus '${_container_name}' já está em execução."
			else
				_hyp_incus_net_compat
				_ui_step "Iniciando container Linux Incus (${_container_name})..."
				incus start "${_container_name}"
			fi
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_container_require_existing "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_ui_step "Parando container Linux Incus (${_container_name})..."
			incus stop "${_container_name}"
			;;
		--restart|-r|restart|reboot)
			_hyp_container_require_existing "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_hyp_incus_net_compat
			_ui_step "Reiniciando container Linux Incus (${_container_name})..."
			incus restart "${_container_name}"
			;;
		--list|-l|list|ps|-ps|--ps) _hyp_list_containers_table "linux" "lxc" ;;
		--status|status|info) if [ "${_hyp_ct_scoped}" -eq 1 ]; then incus info "${_container_name}"; else incus list; fi ;;
		push|pull|cp)
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			_hyp_ct_copy_op "incus" "${_container_name}" "${_action}" "$@"
			;;
		ip|--ip)
			_hyp_container_require_existing "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			local _ct_ip="$(_hyp_incus_get_ip "${_container_name}")"
			[ -n "${_ct_ip}" ] || { _ui_err "IP do container '${_container_name}' não resolvido."; return 1; }
			printf '%s\n' "${_ct_ip}"
			;;
		--console|console|shell|"")
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0 _cd=""
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _container_name="${_hyp_entry_name}"
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			_hyp_incus_ensure_up "${_container_name}"
			[ "${_hyp_entry_pwd}" -eq 1 ] && _cd="$(_hyp_container_pwd_cd "incus" "${_container_name}")"
			_hyp_container_exec_as "incus" "lxc" "${_container_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		exec)
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0 _cd=""
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _container_name="${_hyp_entry_name}"
			if [ "$#" -eq 0 ]; then
				_ui_err "Subcomando 'exec' exige um comando."
				return 1
			fi
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			_hyp_incus_ensure_up "${_container_name}"
			[ "${_hyp_entry_pwd}" -eq 1 ] && _cd="$(_hyp_container_pwd_cd "incus" "${_container_name}")"
			_hyp_container_exec_as "incus" "lxc" "${_container_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		--pwd|-C)
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _container_name="${_hyp_entry_name}"
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			_hyp_incus_ensure_up "${_container_name}"
			local _cd="$(_hyp_container_pwd_cd "incus" "${_container_name}")"
			_hyp_container_exec_as "incus" "lxc" "${_container_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		ssh)
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			_hyp_incus_ensure_up "${_container_name}"
			local _ct_ip="${LINUX_CONTAINER_IP:-${LINUX_HOST_IP:-}}" _entry_user=""
			[ -n "${_ct_ip}" ] || _ct_ip="$(_hyp_incus_get_ip "${_container_name}")"
			[ -n "${_ct_ip}" ] || { _ui_err "IP do container '${_container_name}' não resolvido."; return 1; }
			_entry_user="${_hyp_custom_user:-$(_hyp_resolve_container_user "incus" "${_container_name}" "${_hyp_custom_distro:-}")}"
			_hyp_ssh_connect "${_entry_user}" "${_ct_ip}" "$@"
			;;
		*)
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			_hyp_incus_ensure_up "${_container_name}"
			_hyp_container_exec_as "incus" "lxc" "${_container_name}" "${_hyp_custom_user}" "" "${_action}" "$@"
			;;
	esac
}
unalias lxc > "/dev/null" 2>&1 || true
lxc() { linux-container "$@"; }

### ================================
### ILLUMOS CONTAINER ZONES
### ================================
illumos-container() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help) _hyp_py help -- ixc; return 0 ;;
			-i|--info)      _shell_cmd_info "ixc"; return 0 ;;
		esac
	fi

	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" != "illumos" ]; then
		_ui_err "ixc (illumos Zones) é exclusivo de illumos (SO atual: '${_host_os}')."
		return 1
	fi
	_hyp_require_not_container "ixc" || return 1

	local _hyp_custom_name="" _hyp_custom_user="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _zone_name="${_hyp_custom_name:-${ILLUMOS_ZONE_NAME:-omnios}}"
	local _hyp_container_target="" _hyp_picked_ct="" _hyp_ct_was_picked=0 _hyp_ct_scoped=0 _hyp_ct_explicit=0
	[ -n "${_hyp_custom_name:-}" ] && _hyp_ct_explicit=1
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1
	case "${_action}" in
		create|init|bootstrap|destroy|rm|delete|--list|-l|list|ps|-ps|--ps) ;;
		*)
			_hyp_container_pick_target "zone" "ixc" "${_zone_name}" || return 1
			_zone_name="${_hyp_picked_ct}"
			;;
	esac
	if [ -n "${_hyp_custom_name:-}" ] || [ "${_hyp_ct_was_picked}" -eq 1 ]; then _hyp_ct_scoped=1; fi

	case "${_action}" in
		create|init)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_editors="" _hyp_prov_agents="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir="" _hyp_prov_user=""
			_hyp_prov_parse_args "$@" || return 1
			local _target="${_hyp_pos_1:-${_zone_name}}"
			local _brand="${_hyp_pos_2:-sparse}"
			_hyp_prov_prompt "${_target}"
			_ui_step "Provisionando illumos Zone '${_target}' (brand=${_brand})..."
			if ! command -v zadm > "/dev/null" 2>&1 && command -v pkg > "/dev/null" 2>&1; then
				_ui_sub "zadm ausente: instalando automaticamente via pkg..."
				_as_root pkg install zadm > "/dev/null" 2>&1 || true
			fi
			if command -v zadm > "/dev/null" 2>&1; then
				_as_root zadm create -b "${_brand}" "${_target}" || return 1
				_hyp_container_maybe_share "zone" "${_target}" || return 1
				_as_root zadm start "${_target}" || return 1
			elif command -v zoneadm > "/dev/null" 2>&1; then
				_as_root zonecfg -z "${_target}" "create -b; set brand=${_brand}; set zonepath=/zones/${_target}; set autoboot=false; set ip-type=exclusive; verify; commit" || return 1
				_hyp_container_maybe_share "zone" "${_target}" || return 1
				_as_root zoneadm -z "${_target}" install || return 1
				_as_root zoneadm -z "${_target}" boot || return 1
			else
				_ui_err "Nem zadm nem zoneadm encontrados neste host illumos."
				return 1
			fi
			local _ct_user="${_hyp_prov_user:-${_hyp_custom_user:-$(_hyp_default_container_user "omnios")}}"
			_hyp_container_finish_create "zone" "${_target}" \
				"Modo virgin: Zone '${_target}' criada sem alterações adicionais." \
				"Zone '${_target}' pronta!" "omnios" "${_ct_user}"
			;;
		bootstrap)
			_hyp_container_run_bootstrap "zone" "ixc" "illumos Zone" "${_zone_name}" "" "$@"
			;;
		destroy|rm|delete)
			local _hyp_destroy_target="" _rc=0
			_hyp_container_confirm_destroy "zone" "ixc" "illumos Zone" "${_zone_name}" "$@" || { _rc=$?; [ "${_rc}" -eq 2 ] && return 0; return "${_rc}"; }
			local _target="${_hyp_destroy_target}"
			_ui_step "Removendo container illumos Zone '${_target}'..."
			if command -v zadm > "/dev/null" 2>&1; then _as_root zadm delete -f "${_target}"; else _as_root zoneadm -z "${_target}" halt 2> "/dev/null" || true; _as_root zoneadm -z "${_target}" uninstall -F; _as_root zonecfg -z "${_target}" delete -F; fi
			_hyp_container_clear_meta "zone" "${_target}"
			_ui_ok "Container illumos Zone '${_target}' removido sem vestígios!"
			;;
		--start|-s|start|up)
			_hyp_container_require_or_prompt "zone" "ixc" "illumos Zone" "${_zone_name}" || return 1
			_zone_name="${_hyp_container_target}"
			if [ "$(zoneadm -z "${_zone_name}" list -p 2> "/dev/null" | _hyp_py listing zone-state || true)" = "running" ]; then
				_ui_info "Zone '${_zone_name}' já está em execução."
			else
				_ui_step "Iniciando Zone (${_zone_name})..."
				_as_root zoneadm -z "${_zone_name}" boot
			fi
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_container_require_existing "zone" "ixc" "illumos Zone" "${_zone_name}" || return 1
			_ui_step "Parando Zone (${_zone_name})..."
			_as_root zoneadm -z "${_zone_name}" shutdown || _as_root zoneadm -z "${_zone_name}" halt
			;;
		--restart|-r|restart|reboot)
			_hyp_container_require_existing "zone" "ixc" "illumos Zone" "${_zone_name}" || return 1
			_ui_step "Reiniciando Zone (${_zone_name})..."
			_as_root zoneadm -z "${_zone_name}" reboot
			;;
		--list|-l|list|ps|-ps|--ps) _hyp_list_containers_table "illumos" "ixc" ;;
		--status|status|info) if [ "${_hyp_ct_scoped}" -eq 1 ]; then zoneadm -z "${_zone_name}" list -v; else zoneadm list -cv; fi ;;
		push|pull|cp)
			_hyp_container_require_or_prompt "zone" "ixc" "illumos Zone" "${_zone_name}" || return 1
			_zone_name="${_hyp_container_target}"
			_hyp_ct_copy_op "zone" "${_zone_name}" "${_action}" "$@"
			;;
		--console|console|shell|"")
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0 _cd=""
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _zone_name="${_hyp_entry_name}"
			_hyp_container_require_or_prompt "zone" "ixc" "illumos Zone" "${_zone_name}" || return 1
			_zone_name="${_hyp_container_target}"
			[ "${_hyp_entry_pwd}" -eq 1 ] && _cd="$(_hyp_container_pwd_cd "zone" "${_zone_name}")"
			_hyp_container_exec_as "zone" "ixc" "${_zone_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		exec)
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0 _cd=""
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _zone_name="${_hyp_entry_name}"
			if [ "$#" -eq 0 ]; then
				_ui_err "Subcomando 'exec' exige um comando."
				return 1
			fi
			_hyp_container_require_or_prompt "zone" "ixc" "illumos Zone" "${_zone_name}" || return 1
			_zone_name="${_hyp_container_target}"
			[ "${_hyp_entry_pwd}" -eq 1 ] && _cd="$(_hyp_container_pwd_cd "zone" "${_zone_name}")"
			_hyp_container_exec_as "zone" "ixc" "${_zone_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		--pwd|-C)
			local _hyp_entry_user="" _hyp_entry_name="" _hyp_entry_pwd=0 _hyp_entry_shift=0
			_hyp_container_consume_entry_flags "$@" || return 1
			[ "${_hyp_entry_shift}" -gt 0 ] && shift "${_hyp_entry_shift}"
			[ -n "${_hyp_entry_name}" ] && _zone_name="${_hyp_entry_name}"
			_hyp_container_require_or_prompt "zone" "ixc" "illumos Zone" "${_zone_name}" || return 1
			_zone_name="${_hyp_container_target}"
			local _cd="$(_hyp_container_pwd_cd "zone" "${_zone_name}")"
			_hyp_container_exec_as "zone" "ixc" "${_zone_name}" "${_hyp_entry_user}" "${_cd}" "$@"
			;;
		*)
			_hyp_container_require_or_prompt "zone" "ixc" "illumos Zone" "${_zone_name}" || return 1
			_zone_name="${_hyp_container_target}"
			_hyp_container_exec_as "zone" "ixc" "${_zone_name}" "${_hyp_custom_user}" "" "${_action}" "$@"
			;;
	esac
}
unalias ixc > "/dev/null" 2>&1 || true
ixc() { illumos-container "$@"; }

### ================================
### UNIVERSAL CONTAINER DISPATCHER
### ================================
unalias container cntr > "/dev/null" 2>&1 || true
container() {
	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" = "macos" ]; then
		if [ -x "/usr/local/bin/container" ] || [ -x "/opt/homebrew/bin/container" ] || [ -x "/usr/bin/container" ]; then
			command container "$@"
			return $?
		fi
	fi

	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help) _hyp_py help -- container; return 0 ;;
			-i|--info)      _shell_cmd_info "container"; return 0 ;;
		esac
	fi

	case "${_host_os}" in
		linux)   linux-container "$@" ;;
		freebsd) freebsd-container "$@" ;;
		illumos) illumos-container "$@" ;;
		*)
			_ui_err "Containers de sistema (fbc/lxc/ixc) estão disponíveis no FreeBSD, Linux e illumos."
			return 1
			;;
	esac
}
cntr() { container "$@"; }
