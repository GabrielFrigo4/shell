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
	printf '%s\n' "${_share_dir}" >| "${_meta_dir}/${_engine}-${_target}.share" 2> "/dev/null" || true
}

_hyp_container_maybe_share() {
	[ "${_hyp_prov_share:-0}" -eq 1 ] || return 0
	_hyp_container_attach_share "$1" "$2" "${_hyp_prov_share_dir}" "${_hyp_prov_share_mode}"
}

_hyp_container_pwd_cd() {
	_hyp_py defaults container-pwd-cd -- "$1" "$2" "${PWD}"
}

_hyp_container_exists() {
	local _engine="$1" _target="$2"
	case "${_engine}" in
		bastille)
			[ -d "/usr/local/bastille/jails/${_target}" ] && return 0
			_as_root bastille list all 2> "/dev/null" | _hyp_py listing bastille-exists -- "${_target}"
			;;
		linuxulator)
			[ -f "/compat/linux-jails/${_target}/.lxc-ip" ] || jls -j "${_target}" > "/dev/null" 2>&1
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
			_hyp_py listing linux-jails -- "/compat/linux-jails" "${_hyp_custom_distro:-}"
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

_hyp_container_confirm_destroy() {
	local _engine="$1" _cmd="$2" _label="$3" _default_target="$4"
	shift 4
	_hyp_destroy_target="${_default_target}"
	local _force=0 _has_pos=0
	_hyp_py_eval profile parse-destroy -- "${_default_target}" "$@" || return 1
	if [ "${_has_pos}" -eq 0 ] && [ -z "${_hyp_custom_name:-}" ]; then
		local _hyp_picked_ct="" _hyp_ct_was_picked=0
		_hyp_container_pick_target "${_engine}" "${_cmd}" "${_default_target}" "Qual container remover?" || return 1
		_hyp_destroy_target="${_hyp_picked_ct}"
	fi
	if ! _hyp_container_exists "${_engine}" "${_hyp_destroy_target}" && ! { [ "${_engine}" = "linuxulator" ] && [ -d "/compat/linux-jails/${_hyp_destroy_target}" ]; }; then
		_ui_warn "Container ${_label} ('${_hyp_destroy_target}') não existe neste host (nada a fazer)."
		_ui_info "Execute '${_cmd} create ${_hyp_destroy_target}' para criar este container." >&2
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
	local _chosen_distro="${_hyp_custom_distro:-}"
	_hyp_container_target="${_target}"
	_hyp_container_exists "${_engine}" "${_target}" && return 0
	_ui_warn "Container ${_label} ('${_target}') ainda não existe neste host."
	if ! _hyp_is_interactive; then
		_ui_info "Execute '${_cmd} create ${_target}' para criar e provisionar este container." >&2
		return 1
	fi
	if _ui_confirm "Deseja criar e provisionar '${_target}' (${_cmd}) agora?"; then
		if [ "${_cmd}" = "lxc" ] && [ -z "${_chosen_distro}" ] && [ -z "${_hyp_custom_name:-}" ] && [ -z "${_hyp_pos_1:-}" ]; then
			local _d_ans=""
			if [ "${_engine}" = "incus" ]; then
				_ui_prompt _d_ans "Distro (Linux (lxc)) [1:debian(padrão) 2:rocky 3:alpine]: " "1" || _d_ans="1"
				case "${_d_ans}" in
					2|rocky)  _chosen_distro="rocky"; _target="${ROCKY_CONTAINER_NAME:-rocky}" ;;
					3|alpine) _chosen_distro="alpine"; _target="${ALPINE_CONTAINER_NAME:-alpine}" ;;
					*)        _chosen_distro="debian"; _target="${LINUX_CONTAINER_NAME:-debian}" ;;
				esac
			else
				_ui_prompt _d_ans "Distro (Linux (lxc)) [1:devuan(padrão) 2:alpine]: " "1" || _d_ans="1"
				case "${_d_ans}" in
					2|alpine) _chosen_distro="alpine"; _target="${ALPINE_CONTAINER_NAME:-alpine}" ;;
					*)        _chosen_distro="devuan"; _target="${LINUX_CONTAINER_NAME:-devuan}" ;;
				esac
			fi
		fi
		_hyp_container_target="${_target}"
		if _hyp_container_exists "${_engine}" "${_target}"; then
			_ui_info "Container ${_label} ('${_target}') já existe neste host; reutilizando." >&2
			return 0
		fi
		if [ -n "${_chosen_distro}" ]; then
			"${_cmd}" create "${_target}" --distro "${_chosen_distro}"
		else
			"${_cmd}" create "${_target}"
		fi
		return $?
	fi
	_ui_info "Execute '${_cmd} create ${_target}' quando quiser criar este container." >&2
	return 1
}

_hyp_container_require_existing() {
	local _engine="$1" _cmd="$2" _label="$3" _target="$4"
	_hyp_container_exists "${_engine}" "${_target}" && return 0
	_ui_warn "Container ${_label} ('${_target}') não existe neste host (nada a fazer)."
	_ui_info "Execute '${_cmd} create' para criar este container." >&2
	return 1
}

_hyp_lxc_devuan_suite()       { _hyp_py_val images devuan-suite; }
_hyp_lxc_debian_stable_image(){ _hyp_py_val images debian-stable; }
_hyp_lxc_rocky_stable_image() { _hyp_py_val images rocky-stable; }

_hyp_incus_get_ip() {
	LC_ALL=C incus list "$1" -c 4 --format csv 2> "/dev/null" | _hyp_py listing incus-ip || true
}

_hyp_lxc_ensure_kmods() {
	local _mod=""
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
		local _sdir=""
		_sdir="$(head -n 1 "${_meta}" 2> "/dev/null" || true)"
		if [ -n "${_sdir}" ] && [ -d "${_sdir}" ]; then
			_as_root mkdir -p "${_jroot}${_sdir}" 2> "/dev/null" || true
			mount | grep -q " on ${_jroot}${_sdir} " || _as_root mount_nullfs "${_sdir}" "${_jroot}${_sdir}" 2> "/dev/null" || true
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
	local _engine="$1" _target="$2" _preset="$3"
	local _p_sh="$4" _p_pr="$5" _p_sc="$6" _p_sr="$7" _p_va="$8"
	if [ "${_p_sh}" -eq 0 ] && [ "${_p_pr}" -eq 0 ] && [ "${_p_sc}" -eq 0 ] && [ "${_p_va}" -eq 0 ]; then
		_ui_info "Modo virgin: nenhuma camada selecionada para '${_target}'."
		return 0
	fi
	_ui_step "Aplicando perfil '${_preset}' em '${_target}' (${_engine})..."
	local _payload='
		set -eu
		_eng="$1"; _sh="$2"; _pr="$3"; _sc="$4"; _sr="$5"; _va="$6"
		_pkgs=""
		if [ "${_sh}" -eq 1 ] || [ "${_pr}" -eq 1 ] || [ "${_sc}" -eq 1 ] || [ "${_va}" -eq 1 ]; then _pkgs="git"; fi
		if { [ "${_sh}" -eq 1 ] || [ "${_pr}" -eq 1 ] || [ "${_sc}" -eq 1 ]; } && ! command -v curl > "/dev/null" 2>&1; then _pkgs="${_pkgs:+${_pkgs} }curl"; fi
		if [ "${_va}" -eq 1 ]; then _pkgs="${_pkgs:+${_pkgs} }git-crypt"; fi
		if [ -n "${_pkgs}" ]; then
			if [ "${_eng}" = "bastille" ]; then
				env ASSUME_ALWAYS_YES=yes pkg bootstrap -f || true
				env ASSUME_ALWAYS_YES=yes pkg update || true
				env ASSUME_ALWAYS_YES=yes pkg upgrade -y || true
				env ASSUME_ALWAYS_YES=yes pkg install -y ${_pkgs}
			elif [ "${_eng}" = "zone" ]; then
				pkg update || true
				pkg install ${_pkgs} || true
			elif command -v apt > "/dev/null" 2>&1; then
				apt update
				DEBIAN_FRONTEND=noninteractive apt upgrade -y
				DEBIAN_FRONTEND=noninteractive apt install -y ${_pkgs}
			elif command -v dnf > "/dev/null" 2>&1; then
				dnf upgrade -y || true
				dnf install -y ${_pkgs}
			elif command -v pacman > "/dev/null" 2>&1; then
				pacman -Syu --noconfirm ${_pkgs}
			elif command -v apk > "/dev/null" 2>&1; then
				apk update
				apk upgrade --available || true
				apk add --no-cache ${_pkgs}
			fi
		fi
		_sh_dir="${HOME}/.local/share/shell"
		[ "${_eng}" = "bastille" ] && _sh_dir="/usr/local/share/shell"
		if [ "${_sh}" -eq 1 ]; then
			mkdir -p "${_sh_dir%/*}"
			if [ -d "${_sh_dir}/.git" ]; then git -C "${_sh_dir}" pull --ff-only; else git clone https://github.com/GabrielFrigo4/shell.git "${_sh_dir}"; fi
		fi
		_repos=""
		[ "${_sc}" -eq 1 ] && _repos="setup"
		[ "${_pr}" -eq 1 ] && _repos="${_repos:+${_repos} }profile"
		if [ -n "${_repos}" ]; then
			mkdir -p "${HOME}/.local/share"
			for _r in ${_repos}; do
				_d="${HOME}/.local/share/${_r}"
				if [ -d "${_d}/.git" ]; then git -C "${_d}" pull --ff-only; else git clone "https://github.com/GabrielFrigo4/${_r}.git" "${_d}"; fi
			done
		fi
		if [ "${_sh}" -eq 1 ]; then
			if [ -f "${HOME}/.local/share/setup/setup.sh" ]; then
				SHELL_CONTEXT=container sh "${HOME}/.local/share/setup/setup.sh" shells || true
			else
				_tmp_setup="$(mktemp -d)"
				if git clone --depth 1 "https://github.com/GabrielFrigo4/setup.git" "${_tmp_setup}"; then
					SHELL_CONTEXT=container sh "${_tmp_setup}/setup.sh" shells || true
				fi
				rm -rf "${_tmp_setup}"
			fi
			SHELL_CONTEXT=container sh "${_sh_dir}/install.sh"
		fi
		if [ "${_pr}" -eq 1 ] && [ -f "${HOME}/.local/share/profile/profile.sh" ]; then
			sh "${HOME}/.local/share/profile/profile.sh" sync
		fi
		if [ -n "${_sr}" ] && [ "${_sr}" != "none" ] && [ -f "${HOME}/.local/share/setup/setup.sh" ]; then
			if [ "${_sr}" = "dev" ]; then
				SHELL_CONTEXT=container sh "${HOME}/.local/share/setup/setup.sh" base
				SHELL_CONTEXT=container sh "${HOME}/.local/share/setup/setup.sh" dev-host
			else
				SHELL_CONTEXT=container sh "${HOME}/.local/share/setup/setup.sh" "${_sr}"
			fi
		fi
		if [ -n "${_pkgs}" ]; then
			if [ "${_eng}" = "bastille" ]; then
				pkg clean -ay > "/dev/null" 2>&1 || true
			elif command -v apt > "/dev/null" 2>&1; then
				apt clean > "/dev/null" 2>&1 || true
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
	_hyp_ct_sh_exec "${_engine}" "${_target}" "${_payload}" "${_engine}" "${_p_sh}" "${_p_pr}" "${_p_sc}" "${_p_sr}" "${_p_va}" || return 1
	if [ "${_p_va}" -eq 1 ]; then
		_hyp_prov_container_vault_push "${_engine}" "${_target}" "/root/.local/share/vault" || return 1
	fi
	return 0
}

_hyp_container_finish_create() {
	local _engine="$1" _target="$2" _virgin_msg="$3" _ok_msg="$4"
	if [ "${_hyp_prov_shell}" -eq 0 ] && [ "${_hyp_prov_profile}" -eq 0 ] && [ "${_hyp_prov_setup_clone}" -eq 0 ] && [ "${_hyp_prov_vault}" -eq 0 ]; then
		_ui_info "${_virgin_msg}"
	else
		_hyp_container_apply "${_engine}" "${_target}" "${_hyp_prov_preset}" "${_hyp_prov_shell}" "${_hyp_prov_profile}" "${_hyp_prov_setup_clone}" "${_hyp_prov_setup_run:-none}" "${_hyp_prov_vault}" || return 1
	fi
	_ui_ok "${_ok_msg}"
}

_hyp_container_run_bootstrap() {
	local _engine="$1" _cmd="$2" _label="$3" _default_target="$4" _ensure_fn="$5"
	shift 5
	local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
	local _hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir=""
	_hyp_prov_parse_args "$@" || return 1
	local _target="${_hyp_pos_1:-${_default_target}}"
	if [ -z "${_hyp_pos_1}" ] && [ -z "${_hyp_custom_name:-}" ]; then
		_hyp_container_pick_target "${_engine}" "${_cmd}" "${_target}" || return 1
		_target="${_hyp_picked_ct}"
	fi
	_hyp_container_require_or_prompt "${_engine}" "${_cmd}" "${_label}" "${_target}" || return 1
	_target="${_hyp_container_target}"
	[ -n "${_ensure_fn}" ] && "${_ensure_fn}" "${_target}"
	_hyp_container_maybe_share "${_engine}" "${_target}" || return 1
	_hyp_container_apply "${_engine}" "${_target}" "${_hyp_prov_preset}" "${_hyp_prov_shell}" "${_hyp_prov_profile}" "${_hyp_prov_setup_clone}" "${_hyp_prov_setup_run:-none}" "${_hyp_prov_vault}"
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

	local _hyp_custom_name="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _jail_name="${_hyp_custom_name:-${FREEBSD_JAIL_NAME:-freebsd}}"
	local _hyp_container_target="" _hyp_picked_ct="" _hyp_ct_was_picked=0 _hyp_ct_scoped=0
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1
	case "${_action}" in
		create|init|bootstrap|destroy|rm|delete|--list|-l|list|ps|-ps|--ps) ;;
		*)
			_hyp_container_pick_target "bastille" "fbc" "${_jail_name}" || return 1
			_jail_name="${_hyp_picked_ct}"
			;;
	esac
	if [ -n "${_hyp_custom_name:-}" ] || [ "${_hyp_ct_was_picked}" -eq 1 ]; then _hyp_ct_scoped=1; fi

	case "${_action}" in
		create|init)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir=""
			_hyp_prov_parse_args "$@" || return 1
			local _target_jail="${_hyp_pos_1:-${_jail_name}}"
			local _rel="${_hyp_pos_2:-$(freebsd-version -u 2> "/dev/null" | cut -d- -f1,2 || uname -r 2> "/dev/null" | cut -d- -f1,2 || true)}"
			[ -n "${_rel}" ] || { _ui_err "Não foi possível detectar o release do FreeBSD neste host."; return 1; }
			local _jip="${_hyp_pos_3:-$(_hyp_alloc_jail_ip "${_target_jail}")}"
			_hyp_prov_prompt "${_target_jail} (fbc)"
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
			_hyp_container_finish_create "bastille" "${_target_jail}" \
				"Modo virgin: Jail '${_target_jail}' criada sem alterações adicionais." \
				"Jail '${_target_jail}' pronta!"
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
			rm -f "${XDG_STATE_HOME:-${HOME}/.local/state}/shell/containers/bastille-${_target_jail}.share" 2> "/dev/null" || true
			if [ -n "${FREEBSD_JAIL_IP:-}" ] && [ -f "${HOME}/.ssh/known_hosts" ] && command -v ssh-keygen > "/dev/null" 2>&1; then
				ssh-keygen -R "${FREEBSD_JAIL_IP}" > "/dev/null" 2>&1 || true
			fi
			_ui_ok "Container FreeBSD Jail '${_target_jail}' removido sem vestígios!"
			;;
		--start|-s|start|up)
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			if command -v jls > "/dev/null" 2>&1 && jls -j "${_jail_name}" > "/dev/null" 2>&1; then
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
			[ -n "${_fb_ip}" ] || _fb_ip="$(jls -j "${_jail_name}" ip4.addr 2> "/dev/null" | head -n 1 || true)"
			[ -n "${_fb_ip}" ] || _fb_ip="${FREEBSD_JAIL_IP:-}"
			[ -n "${_fb_ip}" ] || { _ui_err "IP da Jail '${_jail_name}' não resolvido."; return 1; }
			printf '%s\n' "${_fb_ip}"
			;;
		--console|console|"")
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			_hyp_bastille_ensure_up "${_jail_name}"
			_as_root bastille console "${_jail_name}"
			;;
		--pwd|-C)
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			_hyp_bastille_ensure_up "${_jail_name}"
			local _cd="$(_hyp_container_pwd_cd "bastille" "${_jail_name}")"
			if [ "$#" -gt 0 ]; then
				_as_root jexec "${_jail_name}" /bin/sh -c "${_cd}$*"
			else
				_as_root jexec "${_jail_name}" /bin/sh -c "${_cd}exec \${SHELL:-/bin/sh} -l"
			fi
			;;
		ssh)
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			local _fb_ip=""
			_fb_ip="$(_hyp_py defaults read-jail-ip -- "${_jail_name}" || true)"
			[ -n "${_fb_ip}" ] || _fb_ip="${FREEBSD_JAIL_IP:-${FREEBSD_HOST_IP:-}}"
			[ -n "${_fb_ip}" ] || { _ui_err "IP da Jail '${_jail_name}' não resolvido."; return 1; }
			_hyp_ssh_connect "${FREEBSD_HOST_USER:-freebsd}" "${_fb_ip}" "$@"
			;;
		*)
			_hyp_container_require_or_prompt "bastille" "fbc" "FreeBSD Jail" "${_jail_name}" || return 1
			_jail_name="${_hyp_container_target}"
			_hyp_bastille_ensure_up "${_jail_name}"
			_as_root bastille cmd "${_jail_name}" "${_action}" "$@"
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
	local _hyp_custom_name="" _hyp_custom_distro="" _hyp_lead_shift=0
	_hyp_extract_leading_flags "$@" || return 1
	[ "${_hyp_lead_shift}" -gt 0 ] && shift "${_hyp_lead_shift}"
	if [ -n "${_hyp_custom_distro}" ]; then
		case "${_hyp_custom_distro}" in
			devuan|alpine) ;;
			*) _ui_err "Distro inválida: '${_hyp_custom_distro}' (use devuan ou alpine)."; return 1 ;;
		esac
	fi
	local _ct_name="${_hyp_custom_name:-}"
	if [ -z "${_ct_name}" ]; then
		if [ "${_hyp_custom_distro}" = "alpine" ]; then
			_ct_name="${ALPINE_CONTAINER_NAME:-alpine}"
		else
			_ct_name="${LINUX_CONTAINER_NAME:-devuan}"
		fi
	fi
	local _hyp_container_target="" _hyp_picked_ct="" _hyp_ct_was_picked=0 _hyp_ct_scoped=0
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1
	case "${_action}" in
		create|init|bootstrap|destroy|rm|delete|--list|-l|list|ps|-ps|--ps) ;;
		*)
			_hyp_container_pick_target "linuxulator" "lxc" "${_ct_name}" || return 1
			_ct_name="${_hyp_picked_ct}"
			;;
	esac
	if [ -n "${_hyp_custom_name:-}" ] || [ "${_hyp_ct_was_picked}" -eq 1 ]; then _hyp_ct_scoped=1; fi
	local _jroot="/compat/linux-jails/${_ct_name}"

	case "${_action}" in
		create|init)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir=""
			_hyp_prov_parse_args "$@" || return 1
			local _lxc_distro="${_hyp_prov_distro:-${_hyp_custom_distro:-devuan}}"
			if [ "${_lxc_distro}" = "alpine" ] && [ -z "${_hyp_custom_name}" ] && [ -z "${_hyp_pos_1}" ]; then
				_ct_name="${ALPINE_CONTAINER_NAME:-alpine}"
			fi
			local _target="${_hyp_pos_1:-${_ct_name}}"
			_jroot="/compat/linux-jails/${_target}"
			if [ "${_lxc_distro}" = "alpine" ]; then
				_hyp_prov_prompt "${_target} (lxc/alpine-openrc)"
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
				_hyp_lxc_linuxulator_mount_fs "${_target}" "${_jroot}"
				_as_root chroot "${_jroot}" /sbin/apk add --no-cache openrc ca-certificates || true
				grep -q '^rc_sys=' "${_jroot}/etc/rc.conf" 2> "/dev/null" || printf 'rc_sys="lxc"\nrc_provide="loopback net localmount"\nrc_logger="NO"\n' | _as_root tee -a "${_jroot}/etc/rc.conf" > "/dev/null"
				_hyp_lxc_openrc_harden_runlevels "${_jroot}"
				_hyp_lxc_jail_start "${_target}" "${_jroot}" || return 1
				_hyp_lxc_openrc_boot "linuxulator" "${_target}"
				_hyp_container_maybe_share "linuxulator" "${_target}" || return 1
				_hyp_container_finish_create "linuxulator" "${_target}" \
					"Modo virgin: Linux Jail '${_target}' (Alpine + OpenRC) criada sem alterações adicionais." \
					"Linux Jail '${_target}' (Alpine + OpenRC) pronta!"
				return $?
			fi
			local _suite="${_hyp_pos_2:-}"
			if [ -z "${_suite}" ]; then
				_suite="$(_hyp_lxc_devuan_suite)" || return 1
			fi
			_hyp_prov_prompt "${_target} (lxc/devuan-openrc)"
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
			local _db_script="" _devuan_mirror=""
			_db_script="$(_hyp_py defaults find-debootstrap-script -- "${_suite}" || true)"
			_devuan_mirror="$(_hyp_py images devuan-mirror -- "${_suite}" || true)"
			[ -n "${_devuan_mirror}" ] || _devuan_mirror="http://deb.devuan.org/merged"
			_as_root debootstrap --no-check-gpg --variant=minbase --include=openrc,ca-certificates,gnupg,devuan-keyring --exclude=systemd,systemd-sysv,sysvinit-core,sysv-rc,bootlogd "${_suite}" "${_jroot}" "${_devuan_mirror}" ${_db_script:+"${_db_script}"} || return 1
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
			printf 'LANG=C.UTF-8\nLC_ALL=C.UTF-8\n' | _as_root tee "${_jroot}/etc/default/locale" > "/dev/null"
			_hyp_lxc_linuxulator_mount_fs "${_target}" "${_jroot}"
			_hyp_lxc_jail_start "${_target}" "${_jroot}" || return 1
			_hyp_lxc_openrc_boot "linuxulator" "${_target}"
			_hyp_container_maybe_share "linuxulator" "${_target}" || return 1
			_hyp_container_finish_create "linuxulator" "${_target}" \
				"Modo virgin: Linux Jail '${_target}' (Devuan + OpenRC) criada sem alterações adicionais." \
				"Linux Jail '${_target}' (Devuan ${_suite} + OpenRC) pronta!"
			;;
		bootstrap)
			_hyp_container_run_bootstrap "linuxulator" "lxc" "Linux Jail (OpenRC)" "${_ct_name}" "" "$@"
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
			rm -f "${XDG_STATE_HOME:-${HOME}/.local/state}/shell/containers/linuxulator-${_target}.share" 2> "/dev/null" || true
			_ui_ok "Container Linux Jail '${_target}' removido sem vestígios!"
			;;
		--start|-s|start|up)
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail (OpenRC)" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			_jroot="/compat/linux-jails/${_ct_name}"
			if jls -j "${_ct_name}" > "/dev/null" 2>&1; then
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
			_hyp_container_require_existing "linuxulator" "lxc" "Linux Jail (OpenRC)" "${_ct_name}" || return 1
			_ui_step "Parando Linux Jail '${_ct_name}' (OpenRC shutdown)..."
			_hyp_lxc_openrc_stop "linuxulator" "${_ct_name}"
			_as_root jail -r "${_ct_name}" 2> "/dev/null" || true
			_hyp_lxc_linuxulator_umount_fs "${_ct_name}" "${_jroot}"
			_ui_ok "Linux Jail '${_ct_name}' parada!"
			;;
		--restart|-r|restart|reboot)
			_hyp_container_require_existing "linuxulator" "lxc" "Linux Jail (OpenRC)" "${_ct_name}" || return 1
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
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail (OpenRC)" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			_hyp_ct_copy_op "linuxulator" "${_ct_name}" "${_action}" "$@"
			;;
		ip|--ip)
			_hyp_container_require_existing "linuxulator" "lxc" "Linux Jail (OpenRC)" "${_ct_name}" || return 1
			_jroot="/compat/linux-jails/${_ct_name}"
			local _lxc_ip=""
			[ -f "${_jroot}/.lxc-ip" ] && _lxc_ip="$(cat "${_jroot}/.lxc-ip" 2> "/dev/null" || true)"
			[ -n "${_lxc_ip}" ] || _lxc_ip="$(jls -j "${_ct_name}" ip4.addr 2> "/dev/null" | head -n 1 || true)"
			[ "${_lxc_ip}" = "host" ] && _lxc_ip="127.0.0.1"
			[ -n "${_lxc_ip}" ] || _lxc_ip="127.0.0.1"
			printf '%s\n' "${_lxc_ip}"
			;;
		--console|console|"")
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail (OpenRC)" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			if ! jls -j "${_ct_name}" > "/dev/null" 2>&1; then
				_hyp_lxc_freebsd_linuxulator -n "${_ct_name}" --start || return 1
			fi
			_as_root jexec "${_ct_name}" /bin/sh -c "export HOME=/root LANG=C.UTF-8 LC_ALL=C.UTF-8; cd /root 2> '/dev/null' || true; s=\"\$(command -v zsh 2> '/dev/null' || command -v bash 2> '/dev/null' || echo /bin/sh)\"; exec \"\${s}\" -l"
			;;
		--pwd|-C)
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail (OpenRC)" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			if ! jls -j "${_ct_name}" > "/dev/null" 2>&1; then
				_hyp_lxc_freebsd_linuxulator -n "${_ct_name}" --start || return 1
			fi
			local _cd="$(_hyp_container_pwd_cd "linuxulator" "${_ct_name}")"
			if [ "$#" -gt 0 ]; then
				_as_root jexec "${_ct_name}" /bin/sh -c "${_cd}$*"
			else
				_as_root jexec "${_ct_name}" /bin/sh -c "${_cd}s=\"\$(command -v zsh 2> '/dev/null' || command -v bash 2> '/dev/null' || echo /bin/sh)\"; exec \"\${s}\" -l"
			fi
			;;
		*)
			_hyp_container_require_or_prompt "linuxulator" "lxc" "Linux Jail (OpenRC)" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			if ! jls -j "${_ct_name}" > "/dev/null" 2>&1; then
				_hyp_lxc_freebsd_linuxulator -n "${_ct_name}" --start || return 1
			fi
			_as_root jexec "${_ct_name}" /bin/sh -c "${_action} $*"
			;;
	esac
}

_hyp_lxc_illumos_lxzone() {
	local _hyp_custom_name="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _ct_name="${_hyp_custom_name:-${LINUX_CONTAINER_NAME:-devuan}}"
	local _hyp_container_target="" _hyp_picked_ct="" _hyp_ct_was_picked=0 _hyp_ct_scoped=0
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
			local _hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir=""
			_hyp_prov_parse_args "$@" || return 1
			local _target="${_hyp_pos_1:-${_ct_name}}"
			local _img="${_hyp_pos_2:-devuan}"
			_hyp_prov_prompt "${_target} (lxc/devuan-openrc)"
			_ui_step "Provisionando LX-branded Zone '${_target}' (Devuan + OpenRC out-of-the-box) no OmniOS..."
			if ! command -v zadm > "/dev/null" 2>&1; then
				_ui_sub "zadm ausente: instalando automaticamente via pkg..."
				_as_root pkg install zadm || { _ui_err "Falha ao instalar zadm no OmniOS."; return 1; }
			fi
			_as_root zadm create -b lx -i "${_img}" "${_target}" || return 1
			_hyp_container_maybe_share "lxzone" "${_target}" || return 1
			_as_root zadm start "${_target}" || return 1
			_as_root zlogin "${_target}" /bin/sh -c 'mkdir -p /etc/apt/preferences.d; printf "Package: systemd systemd-sysv\nPin: release *\nPin-Priority: -1\n" > /etc/apt/preferences.d/no-systemd; grep -q "rc_sys=" /etc/rc.conf 2> "/dev/null" || printf "rc_sys=\"lxc\"\nrc_provide=\"loopback net\"\n" >> /etc/rc.conf; if ! command -v rc-service > "/dev/null" 2>&1 && command -v apt > "/dev/null" 2>&1; then apt update && apt install -y openrc; fi' > "/dev/null" 2>&1 || true
			_hyp_lxc_openrc_boot "lxzone" "${_target}"
			_hyp_container_finish_create "lxzone" "${_target}" \
				"Modo virgin: LX Zone '${_target}' criada sem alterações adicionais." \
				"LX-branded Zone '${_target}' pronta!"
			;;
		bootstrap)
			_hyp_container_run_bootstrap "lxzone" "lxc" "LX Zone (OpenRC)" "${_ct_name}" "" "$@"
			;;
		destroy|rm|delete)
			local _hyp_destroy_target="" _rc=0
			_hyp_container_confirm_destroy "lxzone" "lxc" "LX Zone" "${_ct_name}" "$@" || { _rc=$?; [ "${_rc}" -eq 2 ] && return 0; return "${_rc}"; }
			local _target="${_hyp_destroy_target}"
			_ui_step "Removendo container LX Zone '${_target}'..."
			if command -v zadm > "/dev/null" 2>&1; then _as_root zadm delete -f "${_target}"; else _as_root zoneadm -z "${_target}" halt 2> "/dev/null" || true; _as_root zoneadm -z "${_target}" uninstall -F; _as_root zonecfg -z "${_target}" delete -F; fi
			rm -f "${XDG_STATE_HOME:-${HOME}/.local/state}/shell/containers/lxzone-${_target}.share" 2> "/dev/null" || true
			_ui_ok "Container LX Zone '${_target}' removido sem vestígios!"
			;;
		--start|-s|start|up)
			_hyp_container_require_or_prompt "lxzone" "lxc" "LX Zone (OpenRC)" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			if [ "$(zoneadm -z "${_ct_name}" list -p 2> "/dev/null" | _hyp_py listing zone-state || true)" = "running" ]; then
				_ui_info "LX Zone '${_ct_name}' já está em execução."
			else
				_as_root zoneadm -z "${_ct_name}" boot && _hyp_lxc_openrc_boot "lxzone" "${_ct_name}"
			fi
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_hyp_container_require_existing "lxzone" "lxc" "LX Zone (OpenRC)" "${_ct_name}" || return 1
			_hyp_lxc_openrc_stop "lxzone" "${_ct_name}"
			_as_root zoneadm -z "${_ct_name}" shutdown || _as_root zoneadm -z "${_ct_name}" halt
			;;
		--restart|-r|restart|reboot)
			_hyp_container_require_existing "lxzone" "lxc" "LX Zone (OpenRC)" "${_ct_name}" || return 1
			_as_root zoneadm -z "${_ct_name}" reboot
			;;
		--list|-l|list|ps|-ps|--ps) _hyp_list_containers_table "illumos" "lxc" ;;
		--status|status|info) zoneadm -z "${_ct_name}" list -v 2> "/dev/null" || zoneadm list -cv ;;
		push|pull|cp)
			_hyp_container_require_or_prompt "lxzone" "lxc" "LX Zone (OpenRC)" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			_hyp_ct_copy_op "lxzone" "${_ct_name}" "${_action}" "$@"
			;;
		--console|console|"")
			_hyp_container_require_or_prompt "lxzone" "lxc" "LX Zone (OpenRC)" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			local _cd="$(_hyp_container_pwd_cd "lxzone" "${_ct_name}")"
			_as_root zlogin "${_ct_name}" /bin/sh -c "${_cd}s=\"\$(command -v zsh 2> '/dev/null' || command -v bash 2> '/dev/null' || echo /bin/sh)\"; exec \"\${s}\" -l"
			;;
		*)
			_hyp_container_require_or_prompt "lxzone" "lxc" "LX Zone (OpenRC)" "${_ct_name}" || return 1
			_ct_name="${_hyp_container_target}"
			local _cd="$(_hyp_container_pwd_cd "lxzone" "${_ct_name}")"
			_as_root zlogin "${_ct_name}" /bin/sh -c "${_cd}${_action} $*"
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
			_ui_err "lxc está disponível no Linux (Incus), FreeBSD (Linuxulator) e OmniOS/illumos (LX Zone) (SO atual: '${_host_os}')."
			return 1
			;;
	esac

	if ! command -v incus > "/dev/null" 2>&1; then
		_ui_step "Incus ausente: tentando instalar automaticamente (out-of-the-box)..."
		if command -v apt > "/dev/null" 2>&1; then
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

	local _hyp_custom_name="" _hyp_custom_distro="" _hyp_lead_shift=0
	_hyp_extract_leading_flags "$@" || return 1
	[ "${_hyp_lead_shift}" -gt 0 ] && shift "${_hyp_lead_shift}"
	if [ -n "${_hyp_custom_distro}" ]; then
		case "${_hyp_custom_distro}" in
			debian|rocky|alpine) ;;
			*) _ui_err "Distro inválida: '${_hyp_custom_distro}' (use debian, rocky ou alpine)."; return 1 ;;
		esac
	fi
	local _container_name="${_hyp_custom_name:-}"
	if [ -z "${_container_name}" ]; then
		case "${_hyp_custom_distro}" in
			alpine) _container_name="${ALPINE_CONTAINER_NAME:-alpine}" ;;
			rocky)  _container_name="${ROCKY_CONTAINER_NAME:-rocky}" ;;
			*)      _container_name="${LINUX_CONTAINER_NAME:-debian}" ;;
		esac
	fi
	local _hyp_container_target="" _hyp_picked_ct="" _hyp_ct_was_picked=0 _hyp_ct_scoped=0
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1
	case "${_action}" in
		create|init|bootstrap|destroy|rm|delete|--list|-l|list|ps|-ps|--ps) ;;
		*)
			_hyp_container_pick_target "incus" "lxc" "${_container_name}" || return 1
			_container_name="${_hyp_picked_ct}"
			;;
	esac
	if [ -n "${_hyp_custom_name:-}" ] || [ "${_hyp_ct_was_picked}" -eq 1 ]; then _hyp_ct_scoped=1; fi

	case "${_action}" in
		create|init)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir=""
			_hyp_prov_parse_args "$@" || return 1
			local _incus_distro="${_hyp_prov_distro:-${_hyp_custom_distro:-debian}}"
			case "${_incus_distro}" in
				debian|rocky|alpine) ;;
				*) _ui_err "Distro inválida: '${_incus_distro}' (use debian, rocky ou alpine)."; return 1 ;;
			esac
			if [ -z "${_hyp_custom_name}" ] && [ -z "${_hyp_pos_1}" ]; then
				case "${_incus_distro}" in
					alpine) _container_name="${ALPINE_CONTAINER_NAME:-alpine}" ;;
					rocky)  _container_name="${ROCKY_CONTAINER_NAME:-rocky}" ;;
					*)      _container_name="${LINUX_CONTAINER_NAME:-debian}" ;;
				esac
			fi
			local _target_ct="${_hyp_pos_1:-${_container_name}}"
			local _image="${_hyp_pos_2:-}"
			if [ -z "${_image}" ]; then
				case "${_incus_distro}" in
					alpine) _image="images:alpine/edge" ;;
					rocky)  _image="$(_hyp_lxc_rocky_stable_image)" || return 1 ;;
					*)      _image="$(_hyp_lxc_debian_stable_image)" || return 1 ;;
				esac
			fi
			if [ "${_incus_distro}" = "rocky" ] && [ -z "${ROCKY_CONTAINER_IMAGE:-}" ] && [ -z "${_hyp_pos_2:-}" ]; then
				_hyp_warn_x86_64_v3 "Rocky Linux" "ROCKY_CONTAINER_IMAGE"
			fi
			_hyp_prov_prompt "${_target_ct} (lxc)"
			_ui_step "Provisionando container Incus '${_target_ct}' (${_image})..."
			_hyp_incus_net_compat
			incus launch "${_image}" "${_target_ct}" || return 1
			_hyp_container_maybe_share "incus" "${_target_ct}" || return 1
			_hyp_container_finish_create "incus" "${_target_ct}" \
				"Modo virgin: container '${_target_ct}' criado sem alterações adicionais." \
				"Container '${_target_ct}' pronto!"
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
			rm -f "${XDG_STATE_HOME:-${HOME}/.local/state}/shell/containers/incus-${_target_ct}.share" 2> "/dev/null" || true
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
		--console|console)
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			_hyp_incus_ensure_up "${_container_name}"
			local _cd="$(_hyp_container_pwd_cd "incus" "${_container_name}")"
			if [ "$#" -gt 0 ]; then
				incus exec "${_container_name}" -- /usr/bin/env sh -c "${_cd}$*"
			elif [ -n "${_cd}" ]; then
				incus exec "${_container_name}" -- /usr/bin/env sh -c "${_cd}s=\"\$(command -v zsh 2> '/dev/null' || command -v bash 2> '/dev/null' || echo sh)\"; exec \"\${s}\" -l"
			else
				_hyp_incus_login_shell "${_container_name}"
			fi
			;;
		ssh)
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			_hyp_incus_ensure_up "${_container_name}"
			local _ct_ip="${LINUX_CONTAINER_IP:-${LINUX_HOST_IP:-}}"
			[ -n "${_ct_ip}" ] || _ct_ip="$(_hyp_incus_get_ip "${_container_name}")"
			[ -n "${_ct_ip}" ] || { _ui_err "IP do container '${_container_name}' não resolvido."; return 1; }
			_hyp_ssh_connect "${LINUX_HOST_USER:-debian}" "${_ct_ip}" "$@"
			;;
		"")
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			_hyp_incus_ensure_up "${_container_name}"
			local _cd="$(_hyp_container_pwd_cd "incus" "${_container_name}")"
			if [ -n "${_cd}" ]; then
				incus exec "${_container_name}" -- /usr/bin/env sh -c "${_cd}s=\"\$(command -v zsh 2> '/dev/null' || command -v bash 2> '/dev/null' || echo sh)\"; exec \"\${s}\" -l"
			else
				_hyp_incus_login_shell "${_container_name}"
			fi
			;;
		*)
			_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "${_container_name}" || return 1
			_container_name="${_hyp_container_target}"
			_hyp_incus_ensure_up "${_container_name}"
			local _cd="$(_hyp_container_pwd_cd "incus" "${_container_name}")"
			if [ -n "${_cd}" ]; then
				incus exec "${_container_name}" -- /usr/bin/env sh -c "${_cd}${_action} $*"
			else
				incus exec "${_container_name}" -- "${_action}" "$@"
			fi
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
		_ui_err "ixc (illumos Zones) é exclusivo de OmniOS/illumos (SO atual: '${_host_os}')."
		return 1
	fi
	_hyp_require_not_container "ixc" || return 1

	local _hyp_custom_name="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _zone_name="${_hyp_custom_name:-${ILLUMOS_ZONE_NAME:-omnios}}"
	local _hyp_container_target="" _hyp_picked_ct="" _hyp_ct_was_picked=0 _hyp_ct_scoped=0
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
			local _hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0 _hyp_prov_distro="" _hyp_prov_share=0 _hyp_prov_share_mode="rw" _hyp_prov_share_dir=""
			_hyp_prov_parse_args "$@" || return 1
			local _target="${_hyp_pos_1:-${_zone_name}}"
			local _brand="${_hyp_pos_2:-sparse}"
			_hyp_prov_prompt "${_target} (ixc)"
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
			_hyp_container_finish_create "zone" "${_target}" \
				"Modo virgin: Zone '${_target}' criada sem alterações adicionais." \
				"Zone '${_target}' pronta!"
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
			rm -f "${XDG_STATE_HOME:-${HOME}/.local/state}/shell/containers/zone-${_target}.share" 2> "/dev/null" || true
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
		--console|console|"")
			_hyp_container_require_or_prompt "zone" "ixc" "illumos Zone" "${_zone_name}" || return 1
			_zone_name="${_hyp_container_target}"
			local _cd="$(_hyp_container_pwd_cd "zone" "${_zone_name}")"
			if [ -n "${_cd}" ]; then
				_as_root zlogin "${_zone_name}" /bin/sh -c "${_cd}exec \${SHELL:-/bin/sh} -l"
			else
				_as_root zlogin "${_zone_name}"
			fi
			;;
		*)
			_hyp_container_require_or_prompt "zone" "ixc" "illumos Zone" "${_zone_name}" || return 1
			_zone_name="${_hyp_container_target}"
			local _cd="$(_hyp_container_pwd_cd "zone" "${_zone_name}")"
			_as_root zlogin "${_zone_name}" /bin/sh -c "${_cd}${_action} $*"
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
		esac
	fi

	case "${_host_os}" in
		linux)   linux-container "$@" ;;
		freebsd) freebsd-container "$@" ;;
		illumos) illumos-container "$@" ;;
		*)
			_ui_err "Containers de sistema (fbc/lxc/ixc) estão disponíveis no FreeBSD, Linux e OmniOS/illumos."
			return 1
			;;
	esac
}
cntr() { container "$@"; }
