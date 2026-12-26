# ----------------------------------------------------------------
# Library: Network, Wi-Fi, Ports Tree & Linux Guest Updaters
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
### UPDATE WI-FI
### --------------------------------
_wifi_xml_escape() {
	_sys_py wifi xml-escape -- "${1:-}"
}

_wifi_conf_escape() {
	_sys_py wifi conf-escape -- "${1:-}"
}

_wifi_normalize_type() {
	_sys_py wifi normalize-type -- "${1:-WPA}"
}

_net_wifi_nmcli_one() {
	_nwn_type="$1"
	_nwn_ssid="$2"
	_nwn_pass="$3"
	_nwn_rc=0
	if nmcli connection show "${_nwn_ssid}" > "/dev/null" 2>&1; then
		_ui_sub "Atualizando rede (${_nwn_type}): '${_nwn_ssid}'"
		case "${_nwn_type}" in
			WPA3)
				nmcli connection modify "${_nwn_ssid}" wifi-sec.key-mgmt sae wifi-sec.psk "${_nwn_pass}" > "/dev/null" 2>&1 || _nwn_rc=1
				;;
			WEP)
				nmcli connection modify "${_nwn_ssid}" wifi-sec.key-mgmt none wifi-sec.wep-key0 "${_nwn_pass}" > "/dev/null" 2>&1 || _nwn_rc=1
				;;
			OPEN)
				if nmcli -g 802-11-wireless-security.key-mgmt connection show "${_nwn_ssid}" 2> "/dev/null" | grep -q .; then
					nmcli connection modify "${_nwn_ssid}" remove wifi-sec > "/dev/null" 2>&1 || _nwn_rc=1
				fi
				;;
			*)
				nmcli connection modify "${_nwn_ssid}" wifi-sec.key-mgmt wpa-psk wifi-sec.psk "${_nwn_pass}" > "/dev/null" 2>&1 || _nwn_rc=1
				;;
		esac
	else
		_ui_sub "Adicionando rede (${_nwn_type}): '${_nwn_ssid}'"
		case "${_nwn_type}" in
			WPA3)
				nmcli connection add type wifi con-name "${_nwn_ssid}" ssid "${_nwn_ssid}" wifi-sec.key-mgmt sae wifi-sec.psk "${_nwn_pass}" > "/dev/null" 2>&1 || _nwn_rc=1
				;;
			WEP)
				nmcli connection add type wifi con-name "${_nwn_ssid}" ssid "${_nwn_ssid}" wifi-sec.key-mgmt none wifi-sec.wep-key0 "${_nwn_pass}" > "/dev/null" 2>&1 || _nwn_rc=1
				;;
			OPEN)
				nmcli connection add type wifi con-name "${_nwn_ssid}" ssid "${_nwn_ssid}" > "/dev/null" 2>&1 || _nwn_rc=1
				;;
			*)
				nmcli connection add type wifi con-name "${_nwn_ssid}" ssid "${_nwn_ssid}" wifi-sec.key-mgmt wpa-psk wifi-sec.psk "${_nwn_pass}" > "/dev/null" 2>&1 || _nwn_rc=1
				;;
		esac
	fi
	unset _nwn_type _nwn_ssid _nwn_pass
	return "${_nwn_rc}"
}

_net_wifi_netsh_one() {
	_nws_type="$1"
	_nws_xml="$2"
	_nws_ssid="$3"
	_nws_rc=0
	_ui_sub "Injetando perfil (${_nws_type}): '${_nws_ssid}'"
	_nws_win_path="${_nws_xml}"
	if command -v cygpath > "/dev/null" 2>&1; then
		_nws_win_path="$(cygpath -w "${_nws_xml}")"
	fi
	if ! command netsh wlan add profile filename="${_nws_win_path}" > "/dev/null" 2>&1; then
		_nws_rc=1
	fi
	command rm -f "${_nws_xml}"
	unset _nws_type _nws_xml _nws_ssid _nws_win_path
	return "${_nws_rc}"
}

update-wifi() {
	_net_wifi_rc=0
	_ui_step "Atualizando configurações de Wi-Fi..."

	if ! env | grep -q "^WIFI_SSID_"; then
		_ui_warn "Nenhuma credencial de Wi-Fi encontrada nas variáveis de ambiente."
		unset _net_wifi_rc
		return 1
	fi

	if command -v nmcli > "/dev/null" 2>&1; then
		_ui_info "Network Manager (nmcli) detectado. Aplicando perfis..."
		_nwf_plan=""
		_nwf_plan_rc=0
		_nwf_plan="$(_sys_py wifi nmcli-plan)" || _nwf_plan_rc=$?
		if [ "${_nwf_plan_rc}" -eq 2 ]; then
			_ui_warn "Nenhuma credencial de Wi-Fi encontrada nas variáveis de ambiente."
			unset _net_wifi_rc _nwf_plan _nwf_plan_rc
			return 1
		elif [ "${_nwf_plan_rc}" -ne 0 ]; then
			unset _net_wifi_rc _nwf_plan
			return "${_nwf_plan_rc}"
		fi
		[ -n "${_nwf_plan}" ] && eval "${_nwf_plan}"
		if [ "${_net_wifi_rc}" -eq 0 ]; then
			_ui_ok "Configurações de Wi-Fi aplicadas no Linux!"
		else
			_ui_err "Falha ao aplicar configurações de Wi-Fi via nmcli."
		fi
		unset _nwf_plan _nwf_plan_rc
		return "${_net_wifi_rc}"

	elif [ "$(command uname -s 2> "/dev/null")" = "FreeBSD" ] || [ -f "/etc/wpa_supplicant.conf" ]; then
		_ui_info "FreeBSD/wpa_supplicant detectado. Sincronizando perfis..."
		(
			umask 077
			_nwf_tmp_base="${TMPDIR:-${TEMP:-${TMP:-/tmp}}}"
			[ -d "${_nwf_tmp_base}" ] || _nwf_tmp_base="/tmp"
			_nwf_tmp="$(command mktemp "${_nwf_tmp_base%/}/ushell-wpa.XXXXXX" 2> "/dev/null" || command mktemp 2> "/dev/null" || true)"
			[ -n "${_nwf_tmp}" ] && [ -f "${_nwf_tmp}" ] || exit 1
			trap '[ -n "${_nwf_tmp:-}" ] && command rm -f -- "${_nwf_tmp}"' EXIT INT TERM
			chmod 0600 "${_nwf_tmp}" 2> "/dev/null" || true

			_nwf_msgs=""
			_nwf_wrc=0
			_nwf_msgs="$(_sys_py wifi write-wpa -- "${_nwf_tmp}")" || _nwf_wrc=$?
			[ "${_nwf_wrc}" -eq 0 ] || exit "${_nwf_wrc}"
			if [ -n "${_nwf_msgs}" ]; then
				printf '%s\n' "${_nwf_msgs}" | while IFS= read -r _nwf_line; do
					[ -n "${_nwf_line}" ] && _ui_sub "${_nwf_line}"
				done
			fi

			_nwf_target="/etc/wpa_supplicant.conf"
			if _as_root cmp -s "${_nwf_tmp}" "${_nwf_target}" 2> "/dev/null"; then
				_ui_info "FreeBSD ${_nwf_target} já está atualizado."
			else
				_ui_sub "Alterações detectadas! Sobrescrevendo ${_nwf_target}..."
				_as_root cp "${_nwf_tmp}" "${_nwf_target}" || exit 1
				_as_root chmod 0600 "${_nwf_target}" 2> "/dev/null" || true
				_ui_sub "Reiniciando stack de rede (netif)..."
				_as_root service netif restart > "/dev/null" 2>&1 || true
			fi

			_nwf_wb_dir="/usr/local/etc/wifibox"
			_nwf_wb_target="${_nwf_wb_dir}/wpa_supplicant/wpa_supplicant.conf"
			if [ -d "${_nwf_wb_dir}" ] || command -v wifibox > "/dev/null" 2>&1 || [ -f "${_nwf_wb_target}" ]; then
				_ui_info "Wifibox detectado. Sincronizando configuração..."
				_as_root mkdir -p "${_nwf_wb_dir}/wpa_supplicant" || exit 1
				if _as_root cmp -s "${_nwf_tmp}" "${_nwf_wb_target}" 2> "/dev/null"; then
					_ui_info "Configuração do Wifibox já está atualizada."
				else
					_ui_sub "Alterações detectadas! Sobrescrevendo ${_nwf_wb_target}..."
					_as_root cp "${_nwf_tmp}" "${_nwf_wb_target}" || exit 1
					_as_root chmod 0600 "${_nwf_wb_target}" 2> "/dev/null" || true
					if _as_root service wifibox status > "/dev/null" 2>&1; then
						_ui_sub "Reiniciando serviço wifibox..."
						_as_root service wifibox restart > "/dev/null" 2>&1 || true
					fi
				fi
			fi
		) || _net_wifi_rc=$?

		if [ "${_net_wifi_rc}" -eq 0 ]; then
			_ui_ok "Configurações de Wi-Fi aplicadas no FreeBSD!"
		else
			_ui_err "Falha ao aplicar configurações de Wi-Fi no wpa_supplicant."
		fi
		return "${_net_wifi_rc}"

	elif command -v netsh > "/dev/null" 2>&1; then
		_ui_info "Windows Network Shell (netsh) detectado. Sincronizando perfis..."
		(
			umask 077
			_nwf_tmp_base="${TMPDIR:-${TEMP:-${TMP:-/tmp}}}"
			[ -d "${_nwf_tmp_base}" ] || _nwf_tmp_base="/tmp"
			_nwf_dir="$(command mktemp -d "${_nwf_tmp_base%/}/ushell-netsh.XXXXXX" 2> "/dev/null" || command mktemp -d 2> "/dev/null" || true)"
			[ -n "${_nwf_dir}" ] && [ -d "${_nwf_dir}" ] || exit 1
			trap '[ -n "${_nwf_dir:-}" ] && command rm -rf -- "${_nwf_dir}"' EXIT INT TERM
			chmod 0700 "${_nwf_dir}" 2> "/dev/null" || true
			_nwf_plan=""
			_nwf_prc=0
			_nwf_plan="$(_sys_py wifi write-netsh -- "${_nwf_dir}")" || _nwf_prc=$?
			[ "${_nwf_prc}" -eq 0 ] || exit "${_nwf_prc}"
			_net_wifi_rc=0
			[ -n "${_nwf_plan}" ] && eval "${_nwf_plan}"
			exit "${_net_wifi_rc}"
		) || _net_wifi_rc=$?

		if [ "${_net_wifi_rc}" -eq 0 ]; then
			_ui_ok "Configurações de Wi-Fi aplicadas no Windows!"
		else
			_ui_err "Falha ao aplicar perfil de Wi-Fi via netsh."
		fi
		return "${_net_wifi_rc}"

	else
		_ui_err "Nenhum gerenciador de Wi-Fi suportado (nmcli/wpa_supplicant/netsh) encontrado."
		unset _net_wifi_rc
		return 1
	fi
}

### --------------------------------
### UPDATE NETWORK
### --------------------------------
update-network() {
	_ui_step "Atualizando subsistema de rede..."
	update-wifi || return $?
	_ui_ok "Atualização de rede concluída com sucesso!"
}

### --------------------------------
### UPDATE LINUX HOST BHYVE
### --------------------------------
_net_detect_freebsd_linux_zvol() {
	command -v zfs > "/dev/null" 2>&1 || return 1
	_nzv_vm="${FREEBSD_LINUX_VM:-debian}"
	_nzv_dir=""
	_nzv_root=""
	_nzv_cand=""
	if command -v sysrc > "/dev/null" 2>&1; then
		_nzv_dir="$(sysrc -qn vm_dir 2> "/dev/null" || true)"
	fi
	case "${_nzv_dir}" in
		zfs:*) _nzv_root="${_nzv_dir#zfs:}" ;;
		/*)    _nzv_root="$(zfs list -H -o name "${_nzv_dir}" 2> "/dev/null" | head -n 1 || true)" ;;
	esac
	if [ -n "${_nzv_root}" ]; then
		_nzv_cand="$(zfs list -H -o name -t volume "${_nzv_root}/${_nzv_vm}/disk0" 2> "/dev/null" | head -n 1 || true)"
		[ -z "${_nzv_cand}" ] && _nzv_cand="$(zfs list -H -o name -t volume -r "${_nzv_root}/${_nzv_vm}" 2> "/dev/null" | head -n 1 || true)"
		[ -z "${_nzv_cand}" ] && _nzv_cand="$(zfs list -H -o name -t filesystem "${_nzv_root}/${_nzv_vm}" 2> "/dev/null" | head -n 1 || true)"
	fi
	if [ -z "${_nzv_cand}" ]; then
		_nzv_vols="$(zfs list -H -o name -t volume 2> "/dev/null" || true)"
		_nzv_fss="$(zfs list -H -o name -t filesystem 2> "/dev/null" || true)"
		_nzv_cand="$(_sys_py net select-zvol -- "${_nzv_vm}" "${_nzv_vols}" "${_nzv_fss}" || true)"
		unset _nzv_vols _nzv_fss
	fi
	if [ -z "${_nzv_cand}" ]; then
		unset _nzv_vm _nzv_dir _nzv_root _nzv_cand
		return 1
	fi
	printf '%s\n' "${_nzv_cand}"
	unset _nzv_vm _nzv_dir _nzv_root _nzv_cand
}

update-linux() {
	for _nlx_arg in "$@"; do
		case "${_nlx_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: update-linux [opções] (alias: uplx, updeb)

				Atualização de pacotes e distribuição da máquina virtual Linux-host (Bhyve Debian).

				Opções:
				  -h, --help    Exibe esta ajuda
				EOF
				unset _nlx_arg
				return 0
				;;
		esac
	done
	unset _nlx_arg

	if [ "$(_sys_get_os)" != "freebsd" ] && ! command -v vm > "/dev/null" 2>&1; then
		_ui_warn "update-linux é exclusivo para estações FreeBSD com virtualização Bhyve."
		return 0
	fi

	_nlx_ip="${LINUX_HOST_IP:-}"
	_nlx_user="${LINUX_HOST_USER:-${USER:-linux}}"
	_nlx_zvol="${FREEBSD_LINUX_ZVOL:-}"
	[ -z "${_nlx_zvol}" ] && _nlx_zvol="$(_net_detect_freebsd_linux_zvol 2> "/dev/null" || true)"

	if [ -z "${_nlx_ip}" ]; then
		_ui_err "LINUX_HOST_IP não configurado. Defina LINUX_HOST_IP antes de executar update-linux."
		unset _nlx_ip _nlx_user _nlx_zvol
		return 1
	fi

	_ui_step "Preparando atualização da máquina virtual Linux-host (Bhyve)..."
	if command -v _ensure_debian_running > "/dev/null" 2>&1; then
		_ensure_debian_running
	elif ! nc -z -w 1 "${_nlx_ip}" 22 > "/dev/null" 2>&1; then
		if ! pgrep -f "bhyve.*debian" > "/dev/null" 2>&1; then
			_ui_step "Iniciando máquina virtual Linux no Bhyve..."
			if command -v _as_root > "/dev/null" 2>&1; then
				_as_root vm start debian > "/dev/null" 2>&1 || true
			else
				sudo vm start debian > "/dev/null" 2>&1 || true
			fi
		fi
		_nlx_wait=0
		while [ "${_nlx_wait}" -lt 30 ]; do
			if nc -z -w 1 "${_nlx_ip}" 22 > "/dev/null" 2>&1; then
				_nlx_probe="$(ssh -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=accept-new "${_nlx_user}@${_nlx_ip}" true 2>&1 || true)"
				case "${_nlx_probe}" in
					*nologin*|*"booting up"*) ;;
					*) break ;;
				esac
			fi
			sleep 1
			_nlx_wait=$(( _nlx_wait + 1 ))
		done
		unset _nlx_wait _nlx_probe
	fi

	if command -v zfs > "/dev/null" 2>&1; then
		if [ -n "${_nlx_zvol}" ] && zfs list -H -o name "${_nlx_zvol}" > "/dev/null" 2>&1; then
			_ui_sub "Criando snapshot de proteção ZFS (pre-update) em ${_nlx_zvol}..."
			_as_root zfs destroy "${_nlx_zvol}@pre-update-old" 2> "/dev/null" || true
			_as_root zfs rename "${_nlx_zvol}@pre-update" "${_nlx_zvol}@pre-update-old" 2> "/dev/null" || true
			if ! _as_root zfs snapshot "${_nlx_zvol}@pre-update" 2> "/dev/null"; then
				_ui_warn "Não foi possível criar snapshot ZFS em ${_nlx_zvol}; prosseguindo sem snapshot."
			fi
		elif [ -n "${_nlx_zvol}" ]; then
			_ui_warn "Dataset/zvol ZFS '${_nlx_zvol}' não encontrado; snapshot ZFS ignorado."
		else
			_ui_info "Nenhum dataset/zvol ZFS detectado para a VM Linux-host; snapshot ZFS ignorado."
		fi
	fi

	_ui_step "Disparando atualização completa no linux-host via Universal Shell..."
	if ssh -q "${_nlx_user}@${_nlx_ip}" "command -v zsh > '/dev/null' 2>&1 && [ -f \"\${HOME}/.zshrc\" ]"; then
		_nlx_ret=0
		ssh -t "${_nlx_user}@${_nlx_ip}" "zsh -ic 'update-all'" || _nlx_ret=$?
		if [ "${_nlx_ret}" -eq 0 ]; then
			_ui_ok "Máquina virtual Linux-host atualizada com sucesso via Universal Shell!"
		else
			_ui_err "Atualização remota no linux-host falhou (código ${_nlx_ret})."
		fi
		unset _nlx_ip _nlx_user _nlx_zvol
		return "${_nlx_ret}"
	fi
	_ui_warn "Universal Shell (~/.zshrc) não encontrado no linux-host. Instale o Universal Shell no guest para suportar 'update-all'."
	unset _nlx_ip _nlx_user _nlx_zvol
	return 1
}

### --------------------------------
### UPDATE FREEBSD PORTS TREE
### --------------------------------
update-ports() {
	_npt_req=""
	for _npt_arg in "$@"; do
		case "${_npt_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: update-ports [branch] (alias: upp, upport)

				Sincronização rasa e rápida da árvore do FreeBSD Ports (/usr/ports) via Git.
				Atualiza simultaneamente a branch main e a branch trimestral corrente,
				expurgando automaticamente branches trimestrais legadas sem histórico redundante.

				Argumentos:
				  [branch]      Branch alvo para checkout final (main ou quarterly).

				Opções:
				  -h, --help    Exibe esta ajuda
				EOF
				unset _npt_req _npt_arg
				return 0
				;;
			*)
				_npt_req="${_npt_arg}"
				;;
		esac
	done
	unset _npt_arg

	if [ "$(_sys_get_os)" != "freebsd" ]; then
		_ui_warn "update-ports é exclusivo para estações FreeBSD."
		unset _npt_req
		return 0
	fi

	_npt_quarter="$(_sys_py net ports-quarter)" || {
		unset _npt_req _npt_quarter
		return 1
	}
	_npt_branch="$(_sys_py net ports-branch -- "${_npt_req}" "${_npt_quarter}" 2>&1)" || {
		_ui_err "${_npt_branch}"
		unset _npt_req _npt_quarter _npt_branch
		return 1
	}

	_npt_dir="${PORTSDIR:-}"
	if [ -z "${_npt_dir}" ]; then
		if [ -e "/usr/local/ports/.git" ] && [ ! -e "/usr/ports/.git" ]; then
			_npt_dir="/usr/local/ports"
		else
			_npt_dir="/usr/ports"
		fi
	fi

	[ "${_ZFS_CP_DONE_SYSTEM:-0}" -eq 0 ] && command -v zfs-checkpoint > "/dev/null" 2>&1 && zfs-checkpoint system || true
	if [ ! -e "${_npt_dir}/.git" ]; then
		_ui_step "Clonagem rasa inicial da árvore de Ports..."
		_as_root git clone --branch main --single-branch --depth 1 https://git.FreeBSD.org/ports.git "${_npt_dir}" || {
			unset _npt_req _npt_quarter _npt_branch _npt_dir
			return 1
		}
	fi

	_ui_step "Configurando referências de busca rasa (main e ${_npt_quarter})..."
	_as_root git -C "${_npt_dir}" config --unset-all remote.origin.fetch 2> "/dev/null" || true
	_as_root git -C "${_npt_dir}" config --add remote.origin.fetch "+refs/heads/main:refs/remotes/origin/main"
	_as_root git -C "${_npt_dir}" config --add remote.origin.fetch "+refs/heads/${_npt_quarter}:refs/remotes/origin/${_npt_quarter}"

	_ui_step "Buscando atualizações rasas do FreeBSD Ports..."
	_as_root git -C "${_npt_dir}" fetch --depth 1 --prune origin || {
		unset _npt_req _npt_quarter _npt_branch _npt_dir
		return 1
	}

	_ui_step "Sincronizando branch main..."
	_as_root git -C "${_npt_dir}" checkout -B main origin/main > "/dev/null" 2>&1
	_as_root git -C "${_npt_dir}" reset --hard origin/main > "/dev/null" 2>&1
	_as_root git -C "${_npt_dir}" clean -fd > "/dev/null" 2>&1 || true

	_ui_step "Sincronizando branch trimestral corrente (${_npt_quarter})..."
	_as_root git -C "${_npt_dir}" checkout -B "${_npt_quarter}" "origin/${_npt_quarter}" > "/dev/null" 2>&1
	_as_root git -C "${_npt_dir}" reset --hard "origin/${_npt_quarter}" > "/dev/null" 2>&1
	_as_root git -C "${_npt_dir}" clean -fd > "/dev/null" 2>&1 || true

	git -C "${_npt_dir}" for-each-ref --format='%(refname:short)' refs/heads/ 2> "/dev/null" | \
	_sys_py net ports-obsolete -- "${_npt_quarter}" "${_npt_branch}" | \
	while IFS= read -r _npt_old; do
		[ -n "${_npt_old}" ] || continue
		_ui_info "Expurgando branch trimestral obsoleta: ${_npt_old}..."
		_as_root git -C "${_npt_dir}" branch -D "${_npt_old}" > "/dev/null" 2>&1 || true
	done

	if [ "${_npt_branch}" = "main" ] || [ "${_npt_branch}" = "${_npt_quarter}" ]; then
		_as_root git -C "${_npt_dir}" checkout "${_npt_branch}" > "/dev/null" 2>&1
	else
		_as_root git -C "${_npt_dir}" checkout "${_npt_branch}" > "/dev/null" 2>&1 || true
	fi
	_ui_ok "FreeBSD Ports atualizado com sucesso em branch ${_npt_branch}!"
	unset _npt_req _npt_quarter _npt_branch _npt_dir
}

alias upp="update-ports"
alias upport="update-ports"

### --------------------------------
### SHARED STATUS HELPERS
### --------------------------------
_net_route4_summary() {
	command route -n get 1.1.1.1 2> "/dev/null" | _sys_py net route4 -- "${1:-0}" || true
}

_net_route6_summary() {
	command netstat -rn -6 2> "/dev/null" | _sys_py net route6 || true
}

_net_resolv_dns() {
	_sys_py net resolv-conf -- "${1:-/etc/resolv.conf}" || true
}

### --------------------------------
### INTERFACE SWITCHING FREEBSD
### --------------------------------
_net_freebsd_wired_ifaces() {
	command ifconfig -l 2> "/dev/null" | _sys_py net freebsd-list -- wired
}

_net_freebsd_usb_ifaces() {
	command ifconfig -l 2> "/dev/null" | _sys_py net freebsd-list -- usb
}

_net_resolve_iface_freebsd() {
	_nfbr_raw="$1"
	_nfbr_idx="${2:-}"
	_nfbr_all="$(command ifconfig -l 2> "/dev/null" || true)"
	_nfbr_active=""
	_nfbr_wired_list="$(printf '%s\n' "${_nfbr_all}" | _sys_py net freebsd-list -- wired || true)"
	if [ -n "${_nfbr_wired_list}" ]; then
		_nfbr_active="$(printf '%s\n' "${_nfbr_wired_list}" | while IFS= read -r _nfbr_if; do
			[ -n "${_nfbr_if}" ] || continue
			if command ifconfig "${_nfbr_if}" 2> "/dev/null" | grep -q "status: active"; then
				printf '%s\n' "${_nfbr_if}"
			fi
		done)"
	fi
	_nfbr_wlan0=0
	_nfbr_wb0=0
	_nfbr_wben=0
	command ifconfig wlan0 > "/dev/null" 2>&1 && _nfbr_wlan0=1
	command ifconfig wifibox0 > "/dev/null" 2>&1 && _nfbr_wb0=1
	if [ -x "/usr/local/etc/rc.d/wifibox" ] && [ "$(command sysrc -qn wifibox_enable 2> "/dev/null" || true)" = "YES" ]; then
		_nfbr_wben=1
	fi
	_sys_py net resolve-freebsd -- "${_nfbr_raw}" "${_nfbr_idx}" "${_nfbr_all}" "${_nfbr_active}" "${_nfbr_wlan0}" "${_nfbr_wb0}" "${_nfbr_wben}"
	_nfbr_rc=$?
	unset _nfbr_raw _nfbr_idx _nfbr_all _nfbr_active _nfbr_wired_list _nfbr_wlan0 _nfbr_wb0 _nfbr_wben
	return "${_nfbr_rc}"
}

_net_strip_iface_freebsd() {
	_nfst_if="$1"
	_nfst_keep="${2:-0}"
	command ifconfig "${_nfst_if}" > "/dev/null" 2>&1 || {
		unset _nfst_if _nfst_keep
		return 0
	}
	_as_root service dhclient stop "${_nfst_if}" > "/dev/null" 2>&1 || true
	case "${_nfst_if}" in
		wlan*) _as_root service wpa_supplicant onestop "${_nfst_if}" > "/dev/null" 2>&1 || true ;;
	esac
	_as_root resolvconf -f -d "${_nfst_if}" > "/dev/null" 2>&1 || true
	_as_root resolvconf -f -d "${_nfst_if}:slaac" > "/dev/null" 2>&1 || true
	command ifconfig "${_nfst_if}" 2> "/dev/null" | _sys_py net freebsd-ipv4 | while IFS= read -r _nfst_ip; do
		[ -n "${_nfst_ip}" ] || continue
		_as_root ifconfig "${_nfst_if}" inet "${_nfst_ip}" delete > "/dev/null" 2>&1 || true
	done
	_as_root ifconfig "${_nfst_if}" inet6 -accept_rtadv ifdisabled > "/dev/null" 2>&1 || true
	if [ "${_nfst_keep}" -eq 1 ]; then
		_as_root ifconfig "${_nfst_if}" up > "/dev/null" 2>&1 || true
	else
		_as_root ifconfig "${_nfst_if}" down > "/dev/null" 2>&1 || true
	fi
	unset _nfst_if _nfst_keep
}

_net_show_status_freebsd() {
	_ui_step "Estado atual das interfaces e rotas (FreeBSD)..."
	_nfbs_r4="$(_net_route4_summary 0)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_nfbs_r4:-ausente}"
	_nfbs_r6="$(_net_route6_summary)"
	_ui_info "Rota default (IPv6): ${_nfbs_r6:-ausente}"
	command ifconfig -l 2> "/dev/null" | _sys_py net freebsd-list -- managed | while IFS= read -r _nfbs_if; do
		[ -n "${_nfbs_if}" ] || continue
		_nfbs_raw="$(command ifconfig "${_nfbs_if}" 2> "/dev/null" || true)"
		_nfbs_state="$(printf '%s\n' "${_nfbs_raw}" | _sys_py net freebsd-status || true)"
		_nfbs_ips="$(printf '%s\n' "${_nfbs_raw}" | _sys_py net freebsd-ipv4 | tr '\n' ' ' || true)"
		_ui_sub "${_nfbs_if}: [${_nfbs_state:-sem-status}] IPv4=${_nfbs_ips:-nenhum}"
	done
	_nfbs_ri="$(command resolvconf -i 2> "/dev/null" || true)"
	_nfbs_dns="$(_net_resolv_dns)"
	_ui_info "DNS ativo (/etc/resolv.conf): ${_nfbs_dns:-nenhum} (resolvconf: ${_nfbs_ri:-vazio})"
	if [ -f "/var/run/net-switch.pin" ]; then
		_nfbs_pin="$(sed -n '1p' "/var/run/net-switch.pin" 2> "/dev/null" || true)"
		_ui_info "Modo: manual (fixado em ${_nfbs_pin:-desconhecida}; use-auto para cascata automática)"
		unset _nfbs_pin
	else
		_ui_info "Modo: automático (eth > wlan > wifibox > usb)"
	fi
	if command -v wifibox > "/dev/null" 2>&1 && [ -x "/usr/local/etc/rc.d/wifibox" ]; then
		if _as_root service wifibox status > "/dev/null" 2>&1; then
			_ui_info "Wifibox: em execução"
		else
			_ui_info "Wifibox: parado"
		fi
	fi
	if [ -S "/var/run/wpa_supplicant/wlan0" ] && command -v wpa_cli > "/dev/null" 2>&1 && command -v timeout > "/dev/null" 2>&1; then
		_nfbs_wpa="$(_as_root timeout 2 wpa_cli -i wlan0 status 2> "/dev/null" || true)"
		if [ -n "${_nfbs_wpa}" ]; then
			_net_wpa_state=""
			_net_wpa_ssid=""
			_nfbs_eval="$(printf '%s\n' "${_nfbs_wpa}" | _sys_py net wpa-status || true)"
			[ -n "${_nfbs_eval}" ] && eval "${_nfbs_eval}"
			[ -n "${_net_wpa_state}" ] && _ui_info "Wi-Fi (${_net_wpa_state}): ${_net_wpa_ssid:-sem-ssid}"
			unset _net_wpa_state _net_wpa_ssid _nfbs_eval
		fi
		unset _nfbs_wpa
	fi
	unset _nfbs_r4 _nfbs_r6 _nfbs_ri _nfbs_dns
}

_net_switch_freebsd() {
	_nfb_raw="$1"
	_nfb_idx="$2"
	_nfb_force="$3"

	if [ "${_nfb_raw}" = "auto" ]; then
		_as_root rm -f "/var/run/net-switch.pin" > "/dev/null" 2>&1 || true
	fi

	_nfb_target="$(_net_resolve_iface_freebsd "${_nfb_raw}" "${_nfb_idx}")"

	if [ "${_nfb_target}" = "wifibox0" ] && ! command ifconfig wifibox0 > "/dev/null" 2>&1; then
		if [ -x "/usr/local/etc/rc.d/wifibox" ]; then
			_ui_sub "Iniciando serviço Wifibox para criar '${_nfb_target}'..."
			_as_root service wifibox onestart > "/dev/null" 2>&1 || true
			_nfb_wait=0
			while [ "${_nfb_wait}" -lt 5 ]; do
				command ifconfig wifibox0 > "/dev/null" 2>&1 && break
				sleep 1
				_nfb_wait=$(( _nfb_wait + 1 ))
			done
		fi
	fi

	if ! command ifconfig "${_nfb_target}" > "/dev/null" 2>&1; then
		_ui_err "Interface '${_nfb_target}' não encontrada (conectividade atual preservada)."
		unset _nfb_raw _nfb_idx _nfb_force _nfb_target _nfb_wait
		return 1
	fi

	if [ "${_nfb_force}" -eq 0 ] && _sys_py net freebsd-is-wired -- "${_nfb_target}"; then
		if command ifconfig "${_nfb_target}" 2> "/dev/null" | grep -q "status: no carrier"; then
			_ui_err "Interface '${_nfb_target}' sem cabo conectado (status: no carrier). Use --force para forçar."
			unset _nfb_raw _nfb_idx _nfb_force _nfb_target _nfb_wait
			return 1
		fi
	fi

	_ui_step "Alternando saída de internet para '${_nfb_target}'..."
	_as_root service rtsold onestop > "/dev/null" 2>&1 || _as_root pkill -x rtsold > "/dev/null" 2>&1 || true

	_nfb_tab="$(printf '\t')"
	command ifconfig -l 2> "/dev/null" | _sys_py net freebsd-isolation -- "${_nfb_target}" | \
	while IFS="${_nfb_tab}" read -r _nfb_other _nfb_keep; do
		[ -n "${_nfb_other}" ] || continue
		_ui_sub "Isolando interface concorrente '${_nfb_other}'..."
		_net_strip_iface_freebsd "${_nfb_other}" "${_nfb_keep}"
	done

	_as_root route -4 delete default > "/dev/null" 2>&1 || true
	_as_root route -6 delete default > "/dev/null" 2>&1 || true
	_as_root resolvconf -f -d "${_nfb_target}" > "/dev/null" 2>&1 || true
	_as_root resolvconf -f -d "${_nfb_target}:slaac" > "/dev/null" 2>&1 || true

	case "${_nfb_target}" in
		wifibox*)
			_as_root service wifibox status > "/dev/null" 2>&1 || _as_root service wifibox onestart > "/dev/null" 2>&1 || true
			if [ "${WIFIBOX_IPV6:-0}" = "1" ]; then
				_as_root ifconfig "${_nfb_target}" inet6 -ifdisabled accept_rtadv up > "/dev/null" 2>&1 || true
			else
				_as_root ifconfig "${_nfb_target}" inet6 -accept_rtadv ifdisabled up > "/dev/null" 2>&1 || true
			fi
			_as_root service dhclient forcerestart "${_nfb_target}" > "/dev/null" 2>&1 || true
			;;
		wlan*)
			_as_root ifconfig "${_nfb_target}" inet6 -ifdisabled accept_rtadv up > "/dev/null" 2>&1 || true
			if ! pgrep -f "wpa_supplicant.*${_nfb_target}" > "/dev/null" 2>&1; then
				_as_root service wpa_supplicant onestart "${_nfb_target}" > "/dev/null" 2>&1 || true
			elif command wpa_cli -i "${_nfb_target}" status 2> "/dev/null" | grep -q "wpa_state=INTERFACE_DISABLED"; then
				_as_root wpa_cli -i "${_nfb_target}" reconnect > "/dev/null" 2>&1 || true
			fi
			_nfb_wait=0
			while [ "${_nfb_wait}" -lt 10 ]; do
				command ifconfig "${_nfb_target}" 2> "/dev/null" | grep -q "status: associated" && break
				sleep 1
				_nfb_wait=$(( _nfb_wait + 1 ))
			done
			_as_root service dhclient forcerestart "${_nfb_target}" > "/dev/null" 2>&1 || true
			;;
		*)
			_as_root ifconfig "${_nfb_target}" inet6 -ifdisabled accept_rtadv up > "/dev/null" 2>&1 || true
			_as_root service dhclient forcerestart "${_nfb_target}" > "/dev/null" 2>&1 || true
			;;
	esac

	_nfb_wait=0
	while [ "${_nfb_wait}" -lt 10 ]; do
		if command ifconfig "${_nfb_target}" 2> "/dev/null" | grep -q "inet " &&
			command route -n get 1.1.1.1 2> "/dev/null" | grep -q "interface: ${_nfb_target}$"; then
			break
		fi
		sleep 1
		_nfb_wait=$(( _nfb_wait + 1 ))
	done

	case "${_nfb_target}" in
		wifibox*)
			[ "${WIFIBOX_IPV6:-0}" = "1" ] && _as_root /usr/sbin/rtsold -i -F -m -p "/var/run/rtsold.pid" "${_nfb_target}" > "/dev/null" 2>&1 || true
			;;
		*)
			_as_root /usr/sbin/rtsold -i -F -m -p "/var/run/rtsold.pid" "${_nfb_target}" > "/dev/null" 2>&1 || true
			;;
	esac

	case "$(_sys_py net freebsd-should-pin -- "${_nfb_raw}" "${_nfb_target}" || true)" in
		remove) _as_root rm -f "/var/run/net-switch.pin" > "/dev/null" 2>&1 || true ;;
		write)  printf '%s\n' "${_nfb_target}" | _as_root tee "/var/run/net-switch.pin" > "/dev/null" 2>&1 || true ;;
	esac

	_nfb_r4="$(_net_route4_summary 0)"
	_nfb_dns="$(_net_resolv_dns)"
	_ui_info "Rota ativa: ${_nfb_r4:-pendente}"
	_ui_info "DNS ativo: ${_nfb_dns:-pendente}"

	if command ifconfig "${_nfb_target}" 2> "/dev/null" | grep -q "inet " &&
		command route -n get 1.1.1.1 2> "/dev/null" | grep -q "interface: ${_nfb_target}$"; then
		_ui_ok "Interface '${_nfb_target}' ativada com sucesso!"
		unset _nfb_raw _nfb_idx _nfb_force _nfb_target _nfb_wait _nfb_tab _nfb_r4 _nfb_dns
		return 0
	fi
	_ui_warn "Interface '${_nfb_target}' ainda não recebeu rota/IPv4 completo via DHCP."
	unset _nfb_raw _nfb_idx _nfb_force _nfb_target _nfb_wait _nfb_tab _nfb_r4 _nfb_dns
	return 1
}

### --------------------------------
### INTERFACE SWITCHING LINUX
### --------------------------------
_net_linux_is_usb_dev() {
	_sys_py net linux-is-usb -- "$1" "${NET_SYS_CLASS_NET:-/sys/class/net}"
}

_net_linux_list_category() {
	_sys_py net linux-list -- "$1" "${NET_SYS_CLASS_NET:-/sys/class/net}"
}

_net_resolve_iface_linux() {
	_sys_py net resolve-linux -- "$1" "${2:-}" "${NET_SYS_CLASS_NET:-/sys/class/net}"
}

_net_show_status_linux() {
	_ui_step "Estado atual das interfaces e rotas (Linux)..."
	_nlns_r4="$(command ip -4 route get 1.1.1.1 2> "/dev/null" | awk 'NR==1{print; exit}' || true)"
	[ -z "${_nlns_r4}" ] && _nlns_r4="$(command ip -4 route show default 2> "/dev/null" | awk 'NR==1{print; exit}' || true)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_nlns_r4:-ausente}"
	_nlns_r6="$(command ip -6 route show default 2> "/dev/null" | awk 'NR==1{print; exit}' || true)"
	_ui_info "Rota default (IPv6): ${_nlns_r6:-ausente}"
	command ip -brief addr show 2> "/dev/null" | while IFS= read -r _nlns_line; do
		case "${_nlns_line}" in
			lo[[:space:]]*|docker*|br-*|veth*|virbr*) continue ;;
		esac
		_ui_sub "${_nlns_line}"
	done
	_nlns_dns="$(_net_resolv_dns)"
	_ui_info "DNS ativo (/etc/resolv.conf): ${_nlns_dns:-nenhum}"
	if command -v nmcli > "/dev/null" 2>&1; then
		command nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device 2> "/dev/null" | while IFS= read -r _nlns_line; do
			case "${_nlns_line}" in
				lo:*|*:loopback:*) continue ;;
			esac
			_ui_info "NetworkManager: ${_nlns_line}"
		done
	fi
	unset _nlns_r4 _nlns_r6 _nlns_dns
}

_net_nmcli_cmd() {
	command nmcli "$@" > "/dev/null" 2>&1 && return 0
	_as_root nmcli "$@" > "/dev/null" 2>&1
}

_net_switch_linux() {
	_nln_raw="$1"
	_nln_idx="$2"
	_nln_force="$3"
	_nln_sys="${NET_SYS_CLASS_NET:-/sys/class/net}"
	_nln_target=""

	if [ "${_nln_raw}" = "auto" ]; then
		if command -v nmcli > "/dev/null" 2>&1; then
			_ui_step "Restaurando métricas automáticas via NetworkManager..."
			command nmcli -t -f UUID,TYPE connection show 2> "/dev/null" | while IFS=':' read -r _nln_uuid _nln_type; do
				[ -z "${_nln_uuid}" ] && continue
				case "${_nln_type}" in
					loopback|bridge|tun) continue ;;
				esac
				_net_nmcli_cmd connection modify uuid "${_nln_uuid}" ipv4.route-metric -1 ipv6.route-metric -1 || true
			done
			command nmcli -t -f UUID,DEVICE connection show --active 2> "/dev/null" | while IFS=':' read -r _nln_uuid _nln_dev; do
				[ -z "${_nln_uuid}" ] && continue
				[ "${_nln_dev}" = "lo" ] && continue
				_net_nmcli_cmd device reapply "${_nln_dev}" || _net_nmcli_cmd connection up uuid "${_nln_uuid}" || true
			done
			_net_show_status_linux
			_ui_ok "Métricas automáticas restauradas no Linux!"
			unset _nln_raw _nln_idx _nln_force _nln_sys _nln_target
			return 0
		fi
		_ui_step "Restaurando cascata automática sem NetworkManager (eth > wifi > usb)..."
		_nln_target="$(_sys_py net linux-auto -- "${_nln_sys}" || true)"
		if [ -z "${_nln_target}" ]; then
			_ui_err "Nenhuma interface de rede disponível para seleção automática no Linux."
			unset _nln_raw _nln_idx _nln_force _nln_sys _nln_target
			return 1
		fi
		_nln_raw="${_nln_target}"
		_nln_idx=""
	fi

	_nln_target="$(_net_resolve_iface_linux "${_nln_raw}" "${_nln_idx}")"
	if [ ! -d "${_nln_sys}/${_nln_target}" ]; then
		_ui_err "Interface '${_nln_target}' não encontrada no Linux."
		unset _nln_raw _nln_idx _nln_force _nln_sys _nln_target
		return 1
	fi

	if [ "${_nln_force}" -eq 0 ] && ! _net_linux_is_usb_dev "${_nln_target}"; then
		case "${_nln_target}" in
			en*|eth*|em*)
				if [ -r "${_nln_sys}/${_nln_target}/carrier" ]; then
					_nln_carrier="$(cat "${_nln_sys}/${_nln_target}/carrier" 2> "/dev/null" || printf '1')"
					if [ "${_nln_carrier}" = "0" ]; then
						_ui_err "Interface '${_nln_target}' sem link físico (carrier=0). Use --force para forçar."
						unset _nln_raw _nln_idx _nln_force _nln_sys _nln_target _nln_carrier
						return 1
					fi
					unset _nln_carrier
				fi
				;;
		esac
	fi

	_ui_step "Alternando saída de internet no Linux para '${_nln_target}'..."

	if command -v nmcli > "/dev/null" 2>&1; then
		_nln_con="$(command nmcli -t -f UUID,DEVICE connection show --active 2> "/dev/null" | _sys_py net nmcli-active-uuid -- "${_nln_target}" || true)"
		if [ -z "${_nln_con}" ]; then
			_net_nmcli_cmd device connect "${_nln_target}" || true
			_nln_con="$(command nmcli -t -f UUID,DEVICE connection show --active 2> "/dev/null" | _sys_py net nmcli-active-uuid -- "${_nln_target}" || true)"
		fi
		if [ -z "${_nln_con}" ]; then
			_ui_warn "Nenhuma conexão NetworkManager ativa em '${_nln_target}'."
			unset _nln_raw _nln_idx _nln_force _nln_sys _nln_target _nln_con
			return 1
		fi
		command nmcli -t -f UUID,DEVICE connection show --active 2> "/dev/null" | while IFS=':' read -r _nln_uuid _nln_dev; do
			[ -z "${_nln_uuid}" ] && continue
			[ "${_nln_dev}" = "lo" ] && continue
			if [ "${_nln_dev}" = "${_nln_target}" ]; then
				_net_nmcli_cmd connection modify uuid "${_nln_uuid}" ipv4.route-metric 50 ipv6.route-metric 50 || true
			else
				_ui_sub "Rebaixando métrica da interface '${_nln_dev}'..."
				_net_nmcli_cmd connection modify uuid "${_nln_uuid}" ipv4.route-metric 700 ipv6.route-metric 700 || true
			fi
			_net_nmcli_cmd device reapply "${_nln_dev}" || _net_nmcli_cmd connection up uuid "${_nln_uuid}" || true
		done
		_net_show_status_linux
		_ui_ok "Interface '${_nln_target}' priorizada via NetworkManager!"
		unset _nln_raw _nln_idx _nln_force _nln_sys _nln_target _nln_con
		return 0
	fi

	_as_root ip link set "${_nln_target}" up > "/dev/null" 2>&1 || true
	_as_root ip -4 route del default > "/dev/null" 2>&1 || true
	_as_root ip -6 route del default > "/dev/null" 2>&1 || true
	if command -v dhcpcd > "/dev/null" 2>&1; then
		_as_root dhcpcd -n "${_nln_target}" > "/dev/null" 2>&1 || true
	elif command -v dhclient > "/dev/null" 2>&1; then
		_as_root dhclient -r > "/dev/null" 2>&1 || true
		_as_root dhclient "${_nln_target}" > "/dev/null" 2>&1 || true
	fi
	_net_show_status_linux
	_ui_ok "Interface '${_nln_target}' ativada!"
	unset _nln_raw _nln_idx _nln_force _nln_sys _nln_target
}

### --------------------------------
### INTERFACE SWITCHING OPENBSD
### --------------------------------
_net_openbsd_wifi_ifaces() {
	if command ifconfig -g wlan > "/dev/null" 2>&1; then
		command ifconfig -g wlan 2> "/dev/null" || true
		return 0
	fi
	command ifconfig 2> "/dev/null" | _sys_py net ifconfig-headers | while IFS= read -r _nobw_if; do
		[ -n "${_nobw_if}" ] || continue
		if command ifconfig "${_nobw_if}" 2> "/dev/null" | grep -q "ieee80211"; then
			printf '%s\n' "${_nobw_if}"
		fi
	done
}

_net_openbsd_list_category() {
	_nobl_cat="$1"
	if [ "${_nobl_cat}" = "wifi" ]; then
		_net_openbsd_wifi_ifaces
	else
		command ifconfig 2> "/dev/null" | _sys_py net ifconfig-headers | _sys_py net openbsd-list -- "${_nobl_cat}"
	fi
	unset _nobl_cat
}

_net_resolve_iface_openbsd() {
	_nobr_raw="$1"
	_nobr_idx="${2:-}"
	_nobr_all="$(command ifconfig 2> "/dev/null" | _sys_py net ifconfig-headers || true)"
	_nobr_wifi=""
	case "${_nobr_raw}" in
		wifi|wlan) _nobr_wifi="$(_net_openbsd_wifi_ifaces || true)" ;;
	esac
	_sys_py net resolve-openbsd -- "${_nobr_raw}" "${_nobr_idx}" "${_nobr_all}" "${_nobr_wifi}"
	_nobr_rc=$?
	unset _nobr_raw _nobr_idx _nobr_all _nobr_wifi
	return "${_nobr_rc}"
}

_net_show_status_openbsd() {
	_ui_step "Estado atual das interfaces e rotas (OpenBSD)..."
	_nobs_r4="$(_net_route4_summary 1)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_nobs_r4:-ausente}"
	command ifconfig 2> "/dev/null" | _sys_py net ifconfig-headers | _sys_py net openbsd-list -- switchable | while IFS= read -r _nobs_if; do
		[ -n "${_nobs_if}" ] || continue
		_ui_sub "${_nobs_if}: $(command ifconfig "${_nobs_if}" 2> "/dev/null" | awk '/(inet |priority:|status:)/{gsub(/^[[:space:]]+/, ""); printf "%s ", $0}' || true)"
	done
	_nobs_dns="$(_net_resolv_dns)"
	_ui_info "DNS ativo (/etc/resolv.conf): ${_nobs_dns:-nenhum}"
	unset _nobs_r4 _nobs_dns
}

_net_switch_openbsd() {
	_nob_raw="$1"
	_nob_idx="$2"
	if [ "${_nob_raw}" = "auto" ]; then
		_ui_step "Restaurando prioridades automáticas no OpenBSD..."
		_net_openbsd_list_category "eth" | while IFS= read -r _nob_if; do
			[ -n "${_nob_if}" ] && { _as_root ifconfig "${_nob_if}" priority 0 > "/dev/null" 2>&1 || true; }
		done
		_net_openbsd_list_category "wifi" | while IFS= read -r _nob_if; do
			[ -n "${_nob_if}" ] && { _as_root ifconfig "${_nob_if}" priority 4 > "/dev/null" 2>&1 || true; }
		done
		_net_openbsd_list_category "usb" | while IFS= read -r _nob_if; do
			[ -n "${_nob_if}" ] && { _as_root ifconfig "${_nob_if}" priority 8 > "/dev/null" 2>&1 || true; }
		done
		_net_show_status_openbsd
		_ui_ok "Prioridades padrão restauradas no OpenBSD!"
		unset _nob_raw _nob_idx
		return 0
	fi
	_nob_target="$(_net_resolve_iface_openbsd "${_nob_raw}" "${_nob_idx}")"
	if ! command ifconfig "${_nob_target}" > "/dev/null" 2>&1; then
		_ui_err "Interface '${_nob_target}' não encontrada no OpenBSD."
		unset _nob_raw _nob_idx _nob_target
		return 1
	fi
	_ui_step "Alternando saída de internet no OpenBSD para '${_nob_target}'..."
	command ifconfig 2> "/dev/null" | _sys_py net ifconfig-headers | _sys_py net openbsd-list -- switchable | while IFS= read -r _nob_if; do
		[ -n "${_nob_if}" ] || continue
		[ "${_nob_if}" = "${_nob_target}" ] && continue
		_as_root ifconfig "${_nob_if}" priority 15 > "/dev/null" 2>&1 || true
	done
	_as_root ifconfig "${_nob_target}" up priority 0 > "/dev/null" 2>&1 || true
	command -v dhcpleasectl > "/dev/null" 2>&1 && _as_root dhcpleasectl "${_nob_target}" > "/dev/null" 2>&1 || true
	_net_show_status_openbsd
	_ui_ok "Interface '${_nob_target}' priorizada no OpenBSD!"
	unset _nob_raw _nob_idx _nob_target
}

### --------------------------------
### INTERFACE SWITCHING NETBSD
### --------------------------------
_net_netbsd_list_category() {
	command ifconfig -l 2> "/dev/null" | _sys_py net netbsd-list -- "$1"
}

_net_resolve_iface_netbsd() {
	command ifconfig -l 2> "/dev/null" | _sys_py net resolve-netbsd -- "$1" "${2:-}"
}

_net_show_status_netbsd() {
	_ui_step "Estado atual das interfaces e rotas (NetBSD)..."
	_nnbs_r4="$(_net_route4_summary 0)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_nnbs_r4:-ausente}"
	command ifconfig -l 2> "/dev/null" | _sys_py net netbsd-list -- non_lo | while IFS= read -r _nnbs_if; do
		[ -n "${_nnbs_if}" ] || continue
		_ui_sub "${_nnbs_if}: $(command ifconfig "${_nnbs_if}" 2> "/dev/null" | _sys_py net freebsd-ipv4 | tr '\n' ' ' || true)"
	done
	_nnbs_dns="$(_net_resolv_dns)"
	_ui_info "DNS ativo (/etc/resolv.conf): ${_nnbs_dns:-nenhum}"
	unset _nnbs_r4 _nnbs_dns
}

_net_switch_netbsd() {
	_nnb_raw="$1"
	_nnb_idx="$2"
	if [ "${_nnb_raw}" = "auto" ]; then
		_ui_step "Renovando prioridade automática via dhcpcd (NetBSD)..."
		_as_root dhcpcd -n > "/dev/null" 2>&1 || true
		_net_show_status_netbsd
		_ui_ok "Cascata dhcpcd restaurada no NetBSD!"
		unset _nnb_raw _nnb_idx
		return 0
	fi
	_nnb_target="$(_net_resolve_iface_netbsd "${_nnb_raw}" "${_nnb_idx}")"
	if ! command ifconfig "${_nnb_target}" > "/dev/null" 2>&1; then
		_ui_err "Interface '${_nnb_target}' não encontrada no NetBSD."
		unset _nnb_raw _nnb_idx _nnb_target
		return 1
	fi
	_ui_step "Alternando saída de internet no NetBSD para '${_nnb_target}'..."
	command ifconfig -l 2> "/dev/null" | _sys_py net netbsd-list -- non_lo | while IFS= read -r _nnb_if; do
		[ -n "${_nnb_if}" ] || continue
		[ "${_nnb_if}" = "${_nnb_target}" ] && continue
		_as_root dhcpcd -k "${_nnb_if}" > "/dev/null" 2>&1 || true
	done
	_as_root route delete default > "/dev/null" 2>&1 || true
	_as_root ifconfig "${_nnb_target}" up > "/dev/null" 2>&1 || true
	_as_root dhcpcd -n "${_nnb_target}" > "/dev/null" 2>&1 || true
	_net_show_status_netbsd
	_ui_ok "Interface '${_nnb_target}' ativada no NetBSD!"
	unset _nnb_raw _nnb_idx _nnb_target
}

### --------------------------------
### INTERFACE SWITCHING ILLUMOS
### --------------------------------
_net_show_status_illumos() {
	_ui_step "Estado atual das interfaces e rotas (illumos)..."
	_nixs_r4="$(_net_route4_summary 0)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_nixs_r4:-ausente}"
	if command -v ipadm > "/dev/null" 2>&1; then
		command ipadm show-addr -p -o ADDROBJ,STATE,ADDR 2> "/dev/null" | while IFS= read -r _nixs_line; do
			case "${_nixs_line}" in
				lo0/*) continue ;;
			esac
			_ui_sub "${_nixs_line}"
		done
	fi
	_nixs_dns="$(_net_resolv_dns)"
	_ui_info "DNS ativo (/etc/resolv.conf): ${_nixs_dns:-nenhum}"
	unset _nixs_r4 _nixs_dns
}

_net_resolve_iface_illumos() {
	_nixr_raw="$1"
	_nixr_idx="${2:-}"
	_nixr_wifi=""
	_nixr_phys=""
	if command -v dladm > "/dev/null" 2>&1; then
		_nixr_wifi="$(command dladm show-wifi -p -o link 2> "/dev/null" || true)"
		_nixr_phys="$(command dladm show-phys -p -o link,device 2> "/dev/null" || true)"
	fi
	_sys_py net resolve-illumos -- "${_nixr_raw}" "${_nixr_idx}" "${_nixr_wifi}" "${_nixr_phys}"
	_nixr_rc=$?
	unset _nixr_raw _nixr_idx _nixr_wifi _nixr_phys
	return "${_nixr_rc}"
}

_net_switch_illumos() {
	_nix_raw="$1"
	_nix_idx="$2"
	if [ "${_nix_raw}" = "auto" ]; then
		_ui_step "Reabilitando seleção automática de rede (illumos)..."
		command -v nwamadm > "/dev/null" 2>&1 && _as_root nwamadm enable -p ncp Automatic > "/dev/null" 2>&1 || true
		_net_show_status_illumos
		_ui_ok "Perfil automático restaurado no illumos!"
		unset _nix_raw _nix_idx
		return 0
	fi
	_nix_target="$(_net_resolve_iface_illumos "${_nix_raw}" "${_nix_idx}")"
	_ui_step "Alternando saída de internet no illumos para '${_nix_target}'..."
	_as_root route delete default > "/dev/null" 2>&1 || true
	if command -v ipadm > "/dev/null" 2>&1; then
		_as_root ipadm refresh-addr "${_nix_target}/v4" > "/dev/null" 2>&1 || _as_root ifconfig "${_nix_target}" dhcp start > "/dev/null" 2>&1 || true
	else
		_as_root ifconfig "${_nix_target}" dhcp start > "/dev/null" 2>&1 || true
	fi
	_net_show_status_illumos
	_ui_ok "Interface '${_nix_target}' atualizada no illumos!"
	unset _nix_raw _nix_idx _nix_target
}

### --------------------------------
### INTERFACE SWITCHING MACOS
### --------------------------------
_net_macos_list_services() {
	command networksetup -listallnetworkservices 2> "/dev/null" | _sys_py net macos-services
}

_net_show_status_macos() {
	_ui_step "Estado atual das interfaces e rotas (macOS)..."
	_nmcs_r4="$(_net_route4_summary 0)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_nmcs_r4:-ausente}"
	_net_macos_list_services | while IFS= read -r _nmcs_svc; do
		[ -n "${_nmcs_svc}" ] && _ui_sub "Serviço: ${_nmcs_svc}"
	done
	unset _nmcs_r4
}

_net_switch_macos() {
	_nmc_raw="$1"
	_nmc_idx="${2:-0}"
	_nmc_list="$(command networksetup -listallnetworkservices 2> "/dev/null" || true)"
	_net_target_svc=""
	_nmc_plan=""
	_nmc_rc=0
	_nmc_plan="$(printf '%s\n' "${_nmc_list}" | _sys_py net macos-order -- "${_nmc_raw}" "${_nmc_idx}" 2>&1)" || _nmc_rc=$?
	if [ "${_nmc_rc}" -ne 0 ]; then
		_ui_err "${_nmc_plan}"
		unset _nmc_raw _nmc_idx _nmc_list _net_target_svc _nmc_plan
		return "${_nmc_rc}"
	fi
	eval "${_nmc_plan}"
	if [ "${_nmc_raw}" = "auto" ]; then
		_ui_step "Reordenando cascata automática no macOS (Ethernet > Wi-Fi > USB)..."
	else
		_ui_step "Priorizando serviço de rede '${_net_target_svc}' no macOS..."
	fi
	if [ "$#" -eq 0 ]; then
		_ui_err "Nenhum serviço de rede disponível no macOS."
		unset _nmc_raw _nmc_idx _nmc_list _net_target_svc _nmc_plan _nmc_rc
		return 1
	fi
	_as_root networksetup -ordernetworkservices "$@" > "/dev/null" 2>&1 || {
		unset _nmc_raw _nmc_idx _nmc_list _net_target_svc _nmc_plan _nmc_rc
		return 1
	}
	_as_root dscacheutil -flushcache > "/dev/null" 2>&1 || true
	_as_root killall -HUP mDNSResponder > "/dev/null" 2>&1 || true
	_net_show_status_macos
	_ui_ok "Ordem de rede atualizada no macOS!"
	unset _nmc_raw _nmc_idx _nmc_list _net_target_svc _nmc_plan _nmc_rc
}

### --------------------------------
### INTERFACE SWITCHING WINDOWS
### --------------------------------
_net_find_pwsh() {
	for _nwi_exe in pwsh.exe pwsh; do
		if command -v "${_nwi_exe}" > "/dev/null" 2>&1; then
			printf '%s\n' "${_nwi_exe}"
			unset _nwi_exe
			return 0
		fi
	done
	unset _nwi_exe
	return 1
}

_net_switch_windows() {
	_nwi_raw="$1"
	_nwi_idx="${2:-0}"
	_nwi_ps="$(_net_find_pwsh || true)"
	if [ -z "${_nwi_ps}" ]; then
		_ui_err "PowerShell (pwsh) não encontrado para gerenciar interfaces no Windows."
		unset _nwi_raw _nwi_idx _nwi_ps
		return 1
	fi
	_nwi_cmd="$(_sys_py net windows-ps -- "${_nwi_raw}" "${_nwi_idx}" 2>&1)" || {
		_ui_err "${_nwi_cmd}"
		unset _nwi_raw _nwi_idx _nwi_ps _nwi_cmd
		return 1
	}
	_nwi_rc=0
	"${_nwi_ps}" -NoProfile -ExecutionPolicy Bypass -Command "${_nwi_cmd}" || _nwi_rc=$?
	unset _nwi_raw _nwi_idx _nwi_ps _nwi_cmd
	return "${_nwi_rc}"
}

### --------------------------------
### INTERFACE SWITCHING DISPATCHER
### --------------------------------
net-switch() {
	_net_help=0
	_net_force=0
	_net_raw_iface=""
	_net_iface_index=""

	if ! _sys_py_eval net parse-args -- "$@"; then
		unset _net_help _net_force _net_raw_iface _net_iface_index
		return 1
	fi

	if [ "${_net_help}" -eq 1 ]; then
		cat <<- 'EOF'
		Uso: net-switch [opções] <alvo|auto|status> [índice]
		Aliases: net-use, nsw, netsw, nuse, use-{auto,eth,wifi,usb,re,ue,wlan,wifibox}, sw-{auto,eth,wifi,usb,re,ue,wlan,wifibox}

		Alterna a interface de saída de internet ativa no SO atual (FreeBSD, Linux, OpenBSD, NetBSD, illumos, macOS, Windows).
		Separa alvos universais por categoria (eth, wifi, usb) de alvos explícitos de driver/interface.

		Alvos Universais (auto-detecção por categoria):
		  status            Exibe rotas default IPv4/IPv6, interfaces e DNS ativo
		  auto              Restaura prioridade automática nativa (Ethernet > Wi-Fi > USB)
		  eth [N]           Prioriza rede cabeada (detecta re/em/igb/en*/Ethernet)
		  wifi [N]          Prioriza Wi-Fi disponível (no FreeBSD: wlan0 > wifibox0)
		  usb [N]           Prioriza tethering USB / celular (ue/urndis/usb/RNDIS)

		Alvos Específicos (interface ou driver explícito):
		  wlan [N]          Força interface Wi-Fi nativa (ex.: FreeBSD wlan0, sem fallback para Wifibox)
		  wifibox [N]       Força backend Wifibox (exclusivo FreeBSD: wifibox0)
		  re [N] | ue [N]   Prefixo explícito de interface (ex.: re0, ue0)
		  <interface> [N]   Nome ou prefixo exato da interface/serviço (ex.: em0, igb0, vtnet0)

		Opções:
		  -f, --force       Ignora validação de 'no carrier' em interfaces cabeadas
		  -h, --help        Exibe esta ajuda
		EOF
		unset _net_help _net_force _net_raw_iface _net_iface_index
		return 0
	fi

	_net_os="$(_sys_get_os)"
	_net_rc=0
	if [ -z "${_net_raw_iface}" ] || [ "${_net_raw_iface}" = "status" ]; then
		case "${_net_os}" in
			freebsd) _net_show_status_freebsd || _net_rc=$? ;;
			linux)   _net_show_status_linux || _net_rc=$? ;;
			openbsd) _net_show_status_openbsd || _net_rc=$? ;;
			netbsd)  _net_show_status_netbsd || _net_rc=$? ;;
			illumos) _net_show_status_illumos || _net_rc=$? ;;
			macos)   _net_show_status_macos || _net_rc=$? ;;
			windows) _net_switch_windows "status" || _net_rc=$? ;;
			*)
				_ui_warn "net-switch status não suportado em '${_net_os}'."
				_net_rc=1
				;;
		esac
		unset _net_help _net_force _net_raw_iface _net_iface_index _net_os
		return "${_net_rc}"
	fi

	if [ "${_net_raw_iface}" = "wifibox" ] && [ "${_net_os}" != "freebsd" ]; then
		_ui_err "'wifibox' é exclusivo do FreeBSD; use 'wifi' neste sistema."
		unset _net_help _net_force _net_raw_iface _net_iface_index _net_os _net_rc
		return 1
	fi

	case "${_net_os}" in
		freebsd) _net_switch_freebsd "${_net_raw_iface}" "${_net_iface_index}" "${_net_force}" || _net_rc=$? ;;
		linux)   _net_switch_linux "${_net_raw_iface}" "${_net_iface_index}" "${_net_force}" || _net_rc=$? ;;
		openbsd) _net_switch_openbsd "${_net_raw_iface}" "${_net_iface_index}" || _net_rc=$? ;;
		netbsd)  _net_switch_netbsd "${_net_raw_iface}" "${_net_iface_index}" || _net_rc=$? ;;
		illumos) _net_switch_illumos "${_net_raw_iface}" "${_net_iface_index}" || _net_rc=$? ;;
		macos)   _net_switch_macos "${_net_raw_iface}" "${_net_iface_index}" || _net_rc=$? ;;
		windows) _net_switch_windows "${_net_raw_iface}" "${_net_iface_index}" || _net_rc=$? ;;
		*)
			_ui_warn "net-switch não suportado em '${_net_os}'."
			_net_rc=1
			;;
	esac
	unset _net_help _net_force _net_raw_iface _net_iface_index _net_os
	return "${_net_rc}"
}

alias net-use="net-switch"
alias nsw="net-switch"
alias netsw="net-switch"
alias nuse="net-switch"
alias use-ue="net-switch ue"
alias sw-ue="net-switch ue"
alias use-usb="net-switch usb"
alias sw-usb="net-switch usb"
alias use-re="net-switch re"
alias sw-re="net-switch re"
alias use-eth="net-switch eth"
alias sw-eth="net-switch eth"
alias use-wlan="net-switch wlan"
alias sw-wlan="net-switch wlan"
alias use-wifibox="net-switch wifibox"
alias sw-wifibox="net-switch wifibox"
alias use-wifi="net-switch wifi"
alias sw-wifi="net-switch wifi"
alias use-auto="net-switch auto"
alias sw-auto="net-switch auto"

### --------------------------------
### NETWORK SELF-HEALING
### --------------------------------
net-heal() {
	for _nhl_arg in "$@"; do
		case "${_nhl_arg}" in
			-h|--help|help)
				cat <<- 'EOF'
				Uso: net-heal (aliases: nheal, wifi-heal)

				Executa diagnóstico e auto-cura da conectividade Wi-Fi / DHCP / Wifibox.
				EOF
				unset _nhl_arg
				return 0
				;;
			-i|--info)
				_shell_cmd_info "net-heal"
				unset _nhl_arg
				return 0
				;;
		esac
	done
	unset _nhl_arg

	_nhl_os="$(_sys_get_os)"
	_ui_step "Executando auto-cura de rede (${_nhl_os})..."
	case "${_nhl_os}" in
		freebsd)
			if [ -x "/usr/local/sbin/net-auto-switch" ]; then
				_as_root /usr/local/sbin/net-auto-switch heal
			else
				if [ -S "/var/run/wpa_supplicant/wlan0" ] && command -v wpa_cli > "/dev/null" 2>&1; then
					_as_root wpa_cli -i wlan0 reassociate > "/dev/null" 2>&1 || true
					sleep 2
				fi
				if [ -x "/usr/local/etc/rc.d/wifibox" ] && _as_root service wifibox status > "/dev/null" 2>&1; then
					_as_root service wifibox restart > "/dev/null" 2>&1 || true
				fi
				_net_switch_freebsd "auto" "" "0" || true
			fi
			_net_show_status_freebsd
			;;
		linux)
			if command -v nmcli > "/dev/null" 2>&1; then
				_net_nmcli_cmd networking off || true
				sleep 1
				_net_nmcli_cmd networking on || true
			else
				_net_switch_linux "auto" "" "0" || true
			fi
			_net_show_status_linux
			;;
		*)
			net-switch auto
			;;
	esac
	unset _nhl_os
}

alias nheal="net-heal"
alias wifi-heal="net-heal"
