# ----------------------------------------------------------------
# Library: Native System Container Orchestrators
# ----------------------------------------------------------------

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
		if [ "${_sh}" -eq 1 ] || [ "${_pr}" -eq 1 ] || [ "${_sc}" -eq 1 ]; then _pkgs="${_pkgs:+${_pkgs} }curl"; fi
		if [ "${_sh}" -eq 1 ]; then _pkgs="${_pkgs:+${_pkgs} }zsh"; fi
		if [ "${_va}" -eq 1 ]; then _pkgs="${_pkgs:+${_pkgs} }git-crypt"; fi
		if [ -n "${_pkgs}" ]; then
			if [ "${_eng}" = "bastille" ]; then
				env ASSUME_ALWAYS_YES=yes pkg bootstrap -f || true
				env ASSUME_ALWAYS_YES=yes pkg install -y ${_pkgs}
			elif command -v apt-get > "/dev/null" 2>&1; then
				apt-get update && apt-get install -y ${_pkgs}
			elif command -v dnf > "/dev/null" 2>&1; then
				dnf install -y ${_pkgs}
			elif command -v pacman > "/dev/null" 2>&1; then
				pacman -Sy --noconfirm ${_pkgs}
			fi
		fi
		if [ "${_sh}" -eq 1 ]; then
			_z="$(command -v zsh 2> "/dev/null" || true)"
			if [ -n "${_z}" ]; then
				grep -qx "${_z}" /etc/shells 2> "/dev/null" || echo "${_z}" >> /etc/shells
				if [ "${_eng}" = "bastille" ]; then
					pw usermod root -s "${_z}" > "/dev/null" 2>&1 || true
				else
					chsh -s "${_z}" "$(id -un)" > "/dev/null" 2>&1 || usermod -s "${_z}" "$(id -un)" > "/dev/null" 2>&1 || true
				fi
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
			elif command -v apt-get > "/dev/null" 2>&1; then
				apt-get clean > "/dev/null" 2>&1 || true
				rm -f /var/cache/apt/archives/*.deb /var/cache/apt/archives/partial/* > "/dev/null" 2>&1 || true
				rm -rf /var/lib/apt/lists/* > "/dev/null" 2>&1 || true
			elif command -v dnf > "/dev/null" 2>&1; then
				dnf clean all > "/dev/null" 2>&1 || true
			elif command -v pacman > "/dev/null" 2>&1; then
				pacman -Scc --noconfirm > "/dev/null" 2>&1 || true
			fi
		fi
	'
	if [ "${_engine}" = "bastille" ]; then
		_as_root bastille cmd "${_target}" /bin/sh -c "${_payload}" _ "${_engine}" "${_p_sh}" "${_p_pr}" "${_p_sc}" "${_p_sr}" "${_p_va}" || return 1
	else
		incus exec "${_target}" -- /usr/bin/env sh -c "${_payload}" _ "${_engine}" "${_p_sh}" "${_p_pr}" "${_p_sc}" "${_p_sr}" "${_p_va}" || return 1
	fi
	if [ "${_p_va}" -eq 1 ]; then
		_hyp_prov_container_vault_push "${_engine}" "${_target}" "/root/.local/share/vault" || return 1
	fi
	return 0
}

### ================================
### FREEBSD CONTAINER BASTILLE
### ================================
freebsd-container() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				cat <<- 'EOF'
				Uso: fbc [subcomando] [argumentos...] (alias: freebsd-container)

				Orquestrador nativo de FreeBSD Jails via BastilleBSD (exclusivo FreeBSD):

				Subcomandos:
				  create [nome] [release] [ip] [opções]  Cria Jail FreeBSD configurada
				  bootstrap [nome] [opções]              Aplica perfil (shell/profile/setup/vault) na Jail
				  destroy [nome]                         Remove a Jail Bastille
				  --start, -s, start, up                 Inicia a Jail
				  --stop, -c, stop, down                 Para a Jail
				  --restart, -r, restart                 Reinicia a Jail
				  ps, -ps, --list [-l]                   Lista Jails em tabela padronizada
				  --status, status, info                 Status nativo completo do Bastille
				  --console, console                     Abre console da Jail
				  ssh [...]                              Conecta via SSH na Jail
				  [cmd...]                               Sem args abre console; com args executa

				Perfis (create/bootstrap):
				  --virgin | --shell | --env (padrão) | --server | --dev
				  --setup [perfil] | --with <camadas> | --vault | --no-bootstrap
				EOF
				return 0
				;;
		esac
	fi

	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" != "freebsd" ]; then
		_ui_err "fbc (BastilleBSD) é exclusivo do FreeBSD (SO atual: '${_host_os}')."
		return 1
	fi
	_hyp_require_not_container "fbc" || return 1

	if ! command -v bastille > "/dev/null" 2>&1; then
		_ui_err "BastilleBSD não encontrado. Instale com 'pkg install bastille' ou via Setup."
		return 1
	fi

	local _jail_name="${FREEBSD_JAIL_NAME:-freebsd}"
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1

	case "${_action}" in
		create|init)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0
			_hyp_prov_parse_args "$@" || return 1
			local _target_jail="${_hyp_pos_1:-${_jail_name}}"
			local _rel="${_hyp_pos_2:-$(freebsd-version -u 2> "/dev/null" | cut -d- -f1,2 || echo "15.1-RELEASE")}"
			local _jip="${_hyp_pos_3:-192.168.10.10}"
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
			if [ "${_hyp_prov_shell}" -eq 0 ] && [ "${_hyp_prov_profile}" -eq 0 ] && [ "${_hyp_prov_setup_clone}" -eq 0 ] && [ "${_hyp_prov_vault}" -eq 0 ]; then
				_ui_info "Modo virgin: Jail '${_target_jail}' criada sem alterações adicionais."
			else
				_hyp_container_apply "bastille" "${_target_jail}" "${_hyp_prov_preset}" "${_hyp_prov_shell}" "${_hyp_prov_profile}" "${_hyp_prov_setup_clone}" "${_hyp_prov_setup_run:-none}" "${_hyp_prov_vault}" || return 1
			fi
			_ui_ok "Jail '${_target_jail}' pronta!"
			;;
		bootstrap)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0
			_hyp_prov_parse_args "$@" || return 1
			local _target_jail="${_hyp_pos_1:-${_jail_name}}"
			_hyp_bastille_ensure_up "${_target_jail}"
			_hyp_container_apply "bastille" "${_target_jail}" "${_hyp_prov_preset}" "${_hyp_prov_shell}" "${_hyp_prov_profile}" "${_hyp_prov_setup_clone}" "${_hyp_prov_setup_run:-none}" "${_hyp_prov_vault}"
			;;
		destroy|rm|delete)
			local _target_jail="${1:-${_jail_name}}"
			_ui_step "Removendo Jail FreeBSD '${_target_jail}'..."
			_as_root bastille stop "${_target_jail}" > "/dev/null" 2>&1 || true
			_as_root bastille destroy -ayf "${_target_jail}" 2> "/dev/null" || _as_root bastille destroy -y "${_target_jail}"
			if [ -n "${FREEBSD_JAIL_IP:-}" ] && [ -f "${HOME}/.ssh/known_hosts" ] && command -v ssh-keygen > "/dev/null" 2>&1; then
				ssh-keygen -R "${FREEBSD_JAIL_IP}" > "/dev/null" 2>&1 || true
			fi
			;;
		--start|-s|start|up)
			_ui_step "Iniciando Jail FreeBSD (${_jail_name})..."
			_as_root bastille start "${_jail_name}"
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_ui_step "Parando Jail FreeBSD (${_jail_name})..."
			_as_root bastille stop "${_jail_name}"
			;;
		--restart|-r|restart|reboot)
			_ui_step "Reiniciando Jail FreeBSD (${_jail_name})..."
			_as_root bastille restart "${_jail_name}"
			;;
		--list|-l|list|ps|-ps|--ps)
			_hyp_list_containers_table "freebsd" "fbc"
			;;
		--status|status|info)
			_as_root bastille list
			;;
		--console|console)
			_hyp_bastille_ensure_up "${_jail_name}"
			_as_root bastille console "${_jail_name}"
			;;
		ssh)
			local _fb_ip="${FREEBSD_JAIL_IP:-${FREEBSD_HOST_IP:-}}"
			[ -n "${_fb_ip}" ] || { _ui_err "FREEBSD_JAIL_IP/FREEBSD_HOST_IP não configurado."; return 1; }
			_hyp_ssh_connect "${FREEBSD_HOST_USER:-freebsd}" "${_fb_ip}" "$@"
			;;
		"")
			_hyp_bastille_ensure_up "${_jail_name}"
			_as_root bastille console "${_jail_name}"
			;;
		*)
			_hyp_bastille_ensure_up "${_jail_name}"
			_as_root bastille cmd "${_jail_name}" "${_action}" "$@"
			;;
	esac
}
unalias fbc > "/dev/null" 2>&1 || true
fbc() { freebsd-container "$@"; }

### ================================
### LINUX CONTAINER INCUS
### ================================
linux-container() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				cat <<- 'EOF'
				Uso: lxc [subcomando] [argumentos...] (alias: linux-container)

				Orquestrador nativo de containers de sistema Linux via Incus (exclusivo Linux):

				Subcomandos:
				  create [nome] [imagem] [opções]  Cria container Incus (padrão: images:debian/13)
				  bootstrap [nome] [opções]        Aplica perfil (shell/profile/setup/vault)
				  destroy [nome]                   Remove container Incus
				  --start, -s, start, up           Inicia o container Incus
				  --stop, -c, stop, down           Para o container Incus
				  --restart, -r, restart           Reinicia o container Incus
				  ps, -ps, --list [-l]             Lista containers em tabela padronizada
				  --status, status, info           Status nativo completo do Incus
				  --console, console               Abre console interativo do container
				  ssh [...]                        Conecta via SSH no container
				  [cmd...]                         Sem args abre shell; com args executa

				Perfis (create/bootstrap):
				  --virgin | --shell | --env (padrão) | --server | --dev
				  --setup [perfil] | --with <camadas> | --vault | --no-bootstrap
				EOF
				return 0
				;;
		esac
	fi

	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" != "linux" ]; then
		_ui_err "lxc (Incus) é exclusivo do Linux (SO atual: '${_host_os}')."
		return 1
	fi
	_hyp_require_not_container "lxc" || return 1

	if ! command -v incus > "/dev/null" 2>&1; then
		_ui_err "Incus não encontrado. Instale o Incus ou execute Setup linux/container/incus.sh."
		return 1
	fi

	local _container_name="${LINUX_CONTAINER_NAME:-debian}"
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1

	case "${_action}" in
		create|init)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0
			_hyp_prov_parse_args "$@" || return 1
			local _target_ct="${_hyp_pos_1:-${_container_name}}"
			local _image="${_hyp_pos_2:-images:debian/13}"
			_hyp_prov_prompt "${_target_ct} (lxc)"
			_ui_step "Provisionando container Incus '${_target_ct}' (${_image})..."
			incus launch "${_image}" "${_target_ct}" || return 1
			if [ "${_hyp_prov_shell}" -eq 0 ] && [ "${_hyp_prov_profile}" -eq 0 ] && [ "${_hyp_prov_setup_clone}" -eq 0 ] && [ "${_hyp_prov_vault}" -eq 0 ]; then
				_ui_info "Modo virgin: container '${_target_ct}' criado sem alterações adicionais."
			else
				_hyp_container_apply "incus" "${_target_ct}" "${_hyp_prov_preset}" "${_hyp_prov_shell}" "${_hyp_prov_profile}" "${_hyp_prov_setup_clone}" "${_hyp_prov_setup_run:-none}" "${_hyp_prov_vault}" || return 1
			fi
			_ui_ok "Container '${_target_ct}' pronto!"
			;;
		bootstrap)
			local _hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
			local _hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0
			_hyp_prov_parse_args "$@" || return 1
			local _target_ct="${_hyp_pos_1:-${_container_name}}"
			_hyp_incus_ensure_up "${_target_ct}"
			_hyp_container_apply "incus" "${_target_ct}" "${_hyp_prov_preset}" "${_hyp_prov_shell}" "${_hyp_prov_profile}" "${_hyp_prov_setup_clone}" "${_hyp_prov_setup_run:-none}" "${_hyp_prov_vault}"
			;;
		destroy|rm|delete)
			local _target_ct="${1:-${_container_name}}"
			local _ct_ip=""
			_ct_ip="$(incus list "${_target_ct}" -c 4 --format csv 2> "/dev/null" | awk '{print $1; exit}' || true)"
			_ui_step "Removendo container Incus '${_target_ct}'..."
			incus delete --force "${_target_ct}"
			if [ -n "${_ct_ip}" ] && [ -f "${HOME}/.ssh/known_hosts" ] && command -v ssh-keygen > "/dev/null" 2>&1; then
				ssh-keygen -R "${_ct_ip}" > "/dev/null" 2>&1 || true
			fi
			;;
		--start|-s|start|up)
			_ui_step "Iniciando container Linux Incus (${_container_name})..."
			incus start "${_container_name}"
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_ui_step "Parando container Linux Incus (${_container_name})..."
			incus stop "${_container_name}"
			;;
		--restart|-r|restart|reboot)
			_ui_step "Reiniciando container Linux Incus (${_container_name})..."
			incus restart "${_container_name}"
			;;
		--list|-l|list|ps|-ps|--ps)
			_hyp_list_containers_table "linux" "lxc"
			;;
		--status|status|info)
			incus list
			;;
		--console|console)
			_hyp_incus_ensure_up "${_container_name}"
			if [ "$#" -gt 0 ]; then
				incus exec "${_container_name}" -- "$@"
			else
				_hyp_incus_login_shell "${_container_name}"
			fi
			;;
		ssh)
			local _ct_ip="${LINUX_CONTAINER_IP:-${LINUX_HOST_IP:-}}"
			[ -n "${_ct_ip}" ] || _ct_ip="$(incus list "${_container_name}" -c 4 --format csv 2> "/dev/null" | awk '{print $1; exit}' || true)"
			[ -n "${_ct_ip}" ] || { _ui_err "IP do container '${_container_name}' não resolvido."; return 1; }
			_hyp_ssh_connect "${LINUX_HOST_USER:-debian}" "${_ct_ip}" "$@"
			;;
		"")
			_hyp_incus_ensure_up "${_container_name}"
			_hyp_incus_login_shell "${_container_name}"
			;;
		*)
			_hyp_incus_ensure_up "${_container_name}"
			incus exec "${_container_name}" -- "${_action}" "$@"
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
			-h|--help|help)
				cat <<- 'EOF'
				Uso: ilc [subcomando] [argumentos...] (alias: illumos-container)

				Orquestrador nativo de Solaris/illumos Zones (exclusivo illumos):

				Subcomandos:
				  --start, -s, start, up           Inicia a Zone
				  --stop, -c, stop, down           Desliga a Zone
				  --restart, -r, restart           Reinicia a Zone
				  ps, -ps, --list [-l]             Lista Zones
				  --status, status, info           Status detalhado via zoneadm
				  --console, console               Abre console da Zone (zlogin -C)
				  destroy [nome]                   Para e desinstala a Zone
				  [cmd...]                         Executa comando dentro da Zone via zlogin
				EOF
				return 0
				;;
		esac
	fi

	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" != "illumos" ]; then
		_ui_err "ilc (Zones) é exclusivo do illumos (SO atual: '${_host_os}')."
		return 1
	fi
	_hyp_require_not_container "ilc" || return 1

	command -v zoneadm > "/dev/null" 2>&1 || { _ui_err "zoneadm não encontrado neste host illumos."; return 1; }

	local _zone_name="${ILLUMOS_ZONE_NAME:-omnios}"
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1

	case "${_action}" in
		--start|-s|start|up)         _as_root zoneadm -z "${_zone_name}" boot ;;
		--stop|--close|-c|-k|stop|down|poweroff) _as_root zoneadm -z "${_zone_name}" shutdown ;;
		--restart|-r|restart|reboot) _as_root zoneadm -z "${_zone_name}" reboot ;;
		--list|-l|list|ps|-ps|--ps|--status|status|info) _as_root zoneadm list -civ ;;
		--console|console)           _as_root zlogin -C "${_zone_name}" ;;
		destroy|rm|delete)
			local _tz="${1:-${_zone_name}}"
			_as_root zoneadm -z "${_tz}" halt > "/dev/null" 2>&1 || true
			_as_root zoneadm -z "${_tz}" uninstall -F || return 1
			_as_root zonecfg -z "${_tz}" delete -F > "/dev/null" 2>&1 || true
			;;
		"") _as_root zlogin "${_zone_name}" ;;
		*)  _as_root zlogin "${_zone_name}" "${_action}" "$@" ;;
	esac
}
unalias ilc > "/dev/null" 2>&1 || true
ilc() { illumos-container "$@"; }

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
			-h|--help|help)
				cat <<- 'EOF'
				Uso: container [subcomando] [argumentos...] (alias: cntr)

				Despachante unificado de containers de sistema:
				  • No Linux:   Incus (lxc)
				  • No FreeBSD: BastilleBSD (fbc)
				  • No illumos: Zones (ilc)
				  • No macOS:   Apple container CLI (quando presente)

				Execute 'lxc --help', 'fbc --help' ou 'ilc --help' para opções detalhadas.
				EOF
				return 0
				;;
		esac
	fi

	case "${_host_os}" in
		linux)   linux-container "$@" ;;
		freebsd) freebsd-container "$@" ;;
		illumos) illumos-container "$@" ;;
		*)
			_ui_err "Containers de sistema (fbc/lxc/ilc) estão disponíveis no FreeBSD (Bastille), Linux (Incus) e illumos (Zones)."
			return 1
			;;
	esac
}
cntr() { container "$@"; }
