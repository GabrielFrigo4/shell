# ----------------------------------------------------------------
# Library: Network, Wi-Fi, Ports Tree & Linux Guest Updaters
# ----------------------------------------------------------------

### --------------------------------
### UPDATE WI-FI
### --------------------------------
_wifi_xml_escape() {
	printf '%s' "${1:-}" | tr -d '\r\n' | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g' -e "s/'/\&apos;/g"
}

_wifi_conf_escape() {
	printf '%s' "${1:-}" | tr -d '\r\n' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

_wifi_normalize_type() {
	case "$(printf '%s' "${1:-WPA}" | tr '[:lower:]' '[:upper:]')" in
		""|"WPA"|"WPA2"|"WPA-PSK"|"WPA2-PSK"|"WPA2PSK") printf '%s' "WPA" ;;
		"WPA3"|"SAE"|"WPA3-SAE"|"WPA3SAE") printf '%s' "WPA3" ;;
		"WEP") printf '%s' "WEP" ;;
		"OPEN"|"NOPASS"|"NONE") printf '%s' "OPEN" ;;
		*) printf '%s' "WPA" ;;
	esac
}

update-wifi() {
	local _rc=0
	_ui_step "Atualizando configurações de Wi-Fi..."

	if ! env | grep -q "^WIFI_SSID_"; then
		_ui_warn "Nenhuma credencial de Wi-Fi encontrada nas variáveis de ambiente."
		return 1
	fi

	if command -v nmcli > "/dev/null" 2>&1; then
		_ui_info "Network Manager (nmcli) detectado. Aplicando perfis..."

		env | grep "^WIFI_SSID_" | sort | {
			_pipe_rc=0
			while IFS='=' read -r _name _ssid; do
				_suffix="${_name#WIFI_SSID_}"
				_password_var="WIFI_PASS_${_suffix}"
				_type_var="WIFI_TYPE_${_suffix}"
				eval "_password=\"\${${_password_var}:-}\""
				eval "_type_raw=\"\${${_type_var}:-}\""
				_type="$(_wifi_normalize_type "${_type_raw}")"

				if [ -n "${_ssid}" ] && { [ "${_type}" = "OPEN" ] || [ -n "${_password}" ]; }; then
					if nmcli connection show "${_ssid}" > "/dev/null" 2>&1; then
						_ui_sub "Atualizando rede (${_type}): '${_ssid}'"
						case "${_type}" in
							WPA3)
								nmcli connection modify "${_ssid}" wifi-sec.key-mgmt sae wifi-sec.psk "${_password}" > "/dev/null" 2>&1 || _pipe_rc=1
								;;
							WEP)
								nmcli connection modify "${_ssid}" wifi-sec.key-mgmt none wifi-sec.wep-key0 "${_password}" > "/dev/null" 2>&1 || _pipe_rc=1
								;;
							OPEN)
								if nmcli -g 802-11-wireless-security.key-mgmt connection show "${_ssid}" 2> "/dev/null" | grep -q .; then
									nmcli connection modify "${_ssid}" remove wifi-sec > "/dev/null" 2>&1 || _pipe_rc=1
								fi
								;;
							*)
								nmcli connection modify "${_ssid}" wifi-sec.key-mgmt wpa-psk wifi-sec.psk "${_password}" > "/dev/null" 2>&1 || _pipe_rc=1
								;;
						esac
					else
						_ui_sub "Adicionando rede (${_type}): '${_ssid}'"
						case "${_type}" in
							WPA3)
								nmcli connection add type wifi con-name "${_ssid}" ssid "${_ssid}" wifi-sec.key-mgmt sae wifi-sec.psk "${_password}" > "/dev/null" 2>&1 || _pipe_rc=1
								;;
							WEP)
								nmcli connection add type wifi con-name "${_ssid}" ssid "${_ssid}" wifi-sec.key-mgmt none wifi-sec.wep-key0 "${_password}" > "/dev/null" 2>&1 || _pipe_rc=1
								;;
							OPEN)
								nmcli connection add type wifi con-name "${_ssid}" ssid "${_ssid}" > "/dev/null" 2>&1 || _pipe_rc=1
								;;
							*)
								nmcli connection add type wifi con-name "${_ssid}" ssid "${_ssid}" wifi-sec.key-mgmt wpa-psk wifi-sec.psk "${_password}" > "/dev/null" 2>&1 || _pipe_rc=1
								;;
						esac
					fi
				fi
			done
			exit "${_pipe_rc}"
		} || _rc=$?

		if [ "${_rc}" -eq 0 ]; then
			_ui_ok "Configurações de Wi-Fi aplicadas no Linux!"
		else
			_ui_err "Falha ao aplicar configurações de Wi-Fi via nmcli."
		fi
		return "${_rc}"

	elif [ "$(command uname -s 2> "/dev/null")" = "FreeBSD" ] || [ -f "/etc/wpa_supplicant.conf" ]; then
		_ui_info "FreeBSD/wpa_supplicant detectado. Sincronizando perfis..."

		(
			umask 077
			_temporary_config="$(command mktemp)" || exit 1
			trap 'command rm -f "${_temporary_config}"' EXIT INT TERM
			chmod 0600 "${_temporary_config}" 2> "/dev/null" || true

			cat <<- EOF >| "${_temporary_config}"
				ctrl_interface=/var/run/wpa_supplicant
				ctrl_interface_group=wheel
				update_config=1
				country=${WIFI_COUNTRY:-BR}
				ap_scan=1

			EOF

			env | grep "^WIFI_SSID_" | sort | {
				_pipe_rc=0
				_auto_prio=100
				while IFS='=' read -r _name _ssid; do
					_suffix="${_name#WIFI_SSID_}"
					_password_var="WIFI_PASS_${_suffix}"
					_type_var="WIFI_TYPE_${_suffix}"
					_prio_var="WIFI_PRIORITY_${_suffix}"
					eval "_password=\"\${${_password_var}:-}\""
					eval "_type_raw=\"\${${_type_var}:-}\""
					eval "_priority=\"\${${_prio_var}:-}\""
					case "${_priority}" in
						""|*[!0-9]*)
							_priority="${_auto_prio}"
							;;
					esac
					[ "${_auto_prio}" -gt 10 ] && _auto_prio=$(( _auto_prio - 10 )) || _auto_prio=1
					_type="$(_wifi_normalize_type "${_type_raw}")"

					if [ -n "${_ssid}" ] && { [ "${_type}" = "OPEN" ] || [ -n "${_password}" ]; }; then
						_ui_sub "Mapeando rede (${_type}, prioridade=${_priority}): '${_ssid}'"
						_ssid_esc="$(_wifi_conf_escape "${_ssid}")"
						_pass_esc="$(_wifi_conf_escape "${_password}")"
						case "${_type}" in
							WPA3)
								printf 'network={\n    ssid="%s"\n    key_mgmt=SAE\n    ieee80211w=2\n    psk="%s"\n    priority=%s\n}\n\n' "${_ssid_esc}" "${_pass_esc}" "${_priority}" >> "${_temporary_config}" || _pipe_rc=1
								;;
							WEP)
								printf 'network={\n    ssid="%s"\n    key_mgmt=NONE\n    wep_key0="%s"\n    wep_tx_keyidx=0\n    priority=%s\n}\n\n' "${_ssid_esc}" "${_pass_esc}" "${_priority}" >> "${_temporary_config}" || _pipe_rc=1
								;;
							OPEN)
								printf 'network={\n    ssid="%s"\n    key_mgmt=NONE\n    priority=%s\n}\n\n' "${_ssid_esc}" "${_priority}" >> "${_temporary_config}" || _pipe_rc=1
								;;
							*)
								printf 'network={\n    ssid="%s"\n    psk="%s"\n    priority=%s\n}\n\n' "${_ssid_esc}" "${_pass_esc}" "${_priority}" >> "${_temporary_config}" || _pipe_rc=1
								;;
						esac
					fi
				done
				exit "${_pipe_rc}"
			} || exit $?

			_wifi_dir="/etc"
			_wifi_target="${_wifi_dir}/wpa_supplicant.conf"

			if _as_root cmp -s "${_temporary_config}" "${_wifi_target}" 2> "/dev/null"; then
				_ui_info "FreeBSD ${_wifi_target} já está atualizado."
			else
				_ui_sub "Alterações detectadas! Sobrescrevendo ${_wifi_target}..."
				_as_root cp "${_temporary_config}" "${_wifi_target}" || exit 1
				_as_root chmod 0600 "${_wifi_target}" 2> "/dev/null" || true

				_ui_sub "Reiniciando stack de rede (netif)..."
				_as_root service netif restart > "/dev/null" 2>&1 || true
			fi

			_wifibox_dir="/usr/local/etc/wifibox"
			_wifibox_target="${_wifibox_dir}/wpa_supplicant/wpa_supplicant.conf"

			if [ -d "${_wifibox_dir}" ] || command -v wifibox > "/dev/null" 2>&1 || [ -f "${_wifibox_target}" ]; then
				_ui_info "Wifibox detectado. Sincronizando configuração..."
				_as_root mkdir -p "${_wifibox_dir}/wpa_supplicant" || exit 1

				if _as_root cmp -s "${_temporary_config}" "${_wifibox_target}" 2> "/dev/null"; then
					_ui_info "Configuração do Wifibox já está atualizada."
				else
					_ui_sub "Alterações detectadas! Sobrescrevendo ${_wifibox_target}..."
					_as_root cp "${_temporary_config}" "${_wifibox_target}" || exit 1
					_as_root chmod 0600 "${_wifibox_target}" 2> "/dev/null" || true

					if _as_root service wifibox status > "/dev/null" 2>&1; then
						_ui_sub "Reiniciando serviço wifibox..."
						_as_root service wifibox restart > "/dev/null" 2>&1 || true
					fi
				fi
			fi
		) || _rc=$?

		if [ "${_rc}" -eq 0 ]; then
			_ui_ok "Configurações de Wi-Fi aplicadas no FreeBSD!"
		else
			_ui_err "Falha ao aplicar configurações de Wi-Fi no wpa_supplicant."
		fi
		return "${_rc}"

	elif command -v netsh > "/dev/null" 2>&1; then
		_ui_info "Windows Network Shell (netsh) detectado. Sincronizando perfis..."

		env | grep "^WIFI_SSID_" | sort | {
			_pipe_rc=0
			_xml_file=""
			trap '[ -n "${_xml_file:-}" ] && command rm -f "${_xml_file}"' EXIT INT TERM
			umask 077

			while IFS='=' read -r _name _ssid; do
				_suffix="${_name#WIFI_SSID_}"
				_password_var="WIFI_PASS_${_suffix}"
				_type_var="WIFI_TYPE_${_suffix}"
				eval "_password=\"\${${_password_var}:-}\""
				eval "_type_raw=\"\${${_type_var}:-}\""
				_type="$(_wifi_normalize_type "${_type_raw}")"

				if [ -n "${_ssid}" ] && { [ "${_type}" = "OPEN" ] || [ -n "${_password}" ]; }; then
					_ui_sub "Injetando perfil (${_type}): '${_ssid}'"
					_ssid_xml="$(_wifi_xml_escape "${_ssid}")"
					_pass_xml="$(_wifi_xml_escape "${_password}")"
					_xml_file="$(command mktemp)" || { _pipe_rc=1; break; }
					chmod 0600 "${_xml_file}" 2> "/dev/null" || true

					case "${_type}" in
						WPA3)
							_auth_xml="WPA3SAE"
							_enc_xml="AES"
							_key_type_xml="passPhrase"
							;;
						WEP)
							_auth_xml="open"
							_enc_xml="WEP"
							_key_type_xml="networkKey"
							;;
						OPEN)
							_auth_xml="open"
							_enc_xml="none"
							_key_type_xml=""
							;;
						*)
							_auth_xml="WPA2PSK"
							_enc_xml="AES"
							_key_type_xml="passPhrase"
							;;
					esac

					cat <<- EOF >| "${_xml_file}"
						<?xml version="1.0"?>
						<WLANProfile xmlns="http://www.microsoft.com/networking/WLAN/profile/v1">
						    <name>${_ssid_xml}</name>
						    <SSIDConfig>
						        <SSID>
						            <name>${_ssid_xml}</name>
						        </SSID>
						    </SSIDConfig>
						    <connectionType>ESS</connectionType>
						    <connectionMode>auto</connectionMode>
						    <MSM>
						        <security>
						            <authEncryption>
						                <authentication>${_auth_xml}</authentication>
						                <encryption>${_enc_xml}</encryption>
						                <useOneX>false</useOneX>
						            </authEncryption>
					EOF

					if [ -n "${_key_type_xml}" ]; then
						cat <<- EOF >> "${_xml_file}"
							            <sharedKey>
							                <keyType>${_key_type_xml}</keyType>
							                <protected>false</protected>
							                <keyMaterial>${_pass_xml}</keyMaterial>
							            </sharedKey>
						EOF
					fi

					cat <<- 'EOF' >> "${_xml_file}"
						        </security>
						    </MSM>
						</WLANProfile>
					EOF

					_windows_path="${_xml_file}"
					command -v cygpath > "/dev/null" 2>&1 && _windows_path="$(cygpath -w "${_xml_file}")"

					if ! command netsh wlan add profile filename="${_windows_path}" > "/dev/null" 2>&1; then
						_pipe_rc=1
					fi
					command rm -f "${_xml_file}"
					_xml_file=""
				fi
			done
			exit "${_pipe_rc}"
		} || _rc=$?

		if [ "${_rc}" -eq 0 ]; then
			_ui_ok "Configurações de Wi-Fi aplicadas no Windows!"
		else
			_ui_err "Falha ao aplicar perfil de Wi-Fi via netsh."
		fi
		return "${_rc}"

	else
		_ui_err "Nenhum gerenciador de Wi-Fi suportado (nmcli/wpa_supplicant/netsh) encontrado."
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
	local _vm_name _vm_dir _vm_root _candidate
	command -v zfs > "/dev/null" 2>&1 || return 1

	_vm_name="${FREEBSD_LINUX_VM:-debian}"
	_vm_dir=""
	_vm_root=""
	_candidate=""
	if command -v sysrc > "/dev/null" 2>&1; then
		_vm_dir="$(sysrc -qn vm_dir 2> "/dev/null" || true)"
	fi

	case "${_vm_dir}" in
		zfs:*)
			_vm_root="${_vm_dir#zfs:}"
			;;
		/*)
			_vm_root="$(zfs list -H -o name "${_vm_dir}" 2> "/dev/null" | head -n 1 || true)"
			;;
	esac

	if [ -n "${_vm_root}" ]; then
		_candidate="$(zfs list -H -o name -t volume "${_vm_root}/${_vm_name}/disk0" 2> "/dev/null" | head -n 1 || true)"
		if [ -z "${_candidate}" ]; then
			_candidate="$(zfs list -H -o name -t volume -r "${_vm_root}/${_vm_name}" 2> "/dev/null" | head -n 1 || true)"
		fi
		if [ -z "${_candidate}" ]; then
			_candidate="$(zfs list -H -o name -t filesystem "${_vm_root}/${_vm_name}" 2> "/dev/null" | head -n 1 || true)"
		fi
	fi

	if [ -z "${_candidate}" ]; then
		_candidate="$(zfs list -H -o name -t volume 2> "/dev/null" | awk -v vm="/${_vm_name}/" 'index($0, vm) { print; exit }' || true)"
	fi
	if [ -z "${_candidate}" ]; then
		_candidate="$(zfs list -H -o name -t filesystem 2> "/dev/null" | awk -v sfx="/vm/${_vm_name}" 'length($0) >= length(sfx) && substr($0, length($0) - length(sfx) + 1) == sfx { print; exit }' || true)"
	fi

	[ -n "${_candidate}" ] || return 1
	printf '%s\n' "${_candidate}"
}

update-linux() {
	local _arg _lx_ip _lx_user _lx_zvol _wait_count _probe _ret
	for _arg in "$@"; do
		case "${_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: update-linux [opções] (alias: uplx, updeb)

				Atualização de pacotes e distribuição da máquina virtual Linux-host (Bhyve Debian).

				Opções:
				  -h, --help    Exibe esta ajuda
				EOF
				return 0
				;;
		esac
	done

	if [ "$(_detect_os)" != "freebsd" ] && ! command -v vm > "/dev/null" 2>&1; then
		_ui_warn "update-linux é exclusivo para estações FreeBSD com virtualização Bhyve."
		return 0
	fi

	_lx_ip="${LINUX_HOST_IP:-}"
	_lx_user="${LINUX_HOST_USER:-${USER:-linux}}"
	_lx_zvol="${FREEBSD_LINUX_ZVOL:-}"
	if [ -z "${_lx_zvol}" ]; then
		_lx_zvol="$(_net_detect_freebsd_linux_zvol 2> "/dev/null" || true)"
	fi

	if [ -z "${_lx_ip}" ]; then
		_ui_err "LINUX_HOST_IP não configurado. Defina LINUX_HOST_IP antes de executar update-linux."
		return 1
	fi

	_ui_step "Preparando atualização da máquina virtual Linux-host (Bhyve)..."
	if command -v _ensure_debian_running > "/dev/null" 2>&1; then
		_ensure_debian_running
	elif ! nc -z -w 1 "${_lx_ip}" 22 > "/dev/null" 2>&1; then
		if ! pgrep -f "bhyve.*debian" > "/dev/null" 2>&1; then
			_ui_step "Iniciando máquina virtual Linux no Bhyve..."
			if command -v _as_root > "/dev/null" 2>&1; then
				_as_root vm start debian > "/dev/null" 2>&1 || true
			else
				sudo vm start debian > "/dev/null" 2>&1 || true
			fi
		fi
		_wait_count=0
		while [ "${_wait_count}" -lt 30 ]; do
			if nc -z -w 1 "${_lx_ip}" 22 > "/dev/null" 2>&1; then
				_probe="$(ssh -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=accept-new "${_lx_user}@${_lx_ip}" true 2>&1 || true)"
				case "${_probe}" in
					*nologin*|*"booting up"*) ;;
					*) break ;;
				esac
			fi
			sleep 1
			_wait_count=$(( _wait_count + 1 ))
		done
	fi

	if command -v zfs > "/dev/null" 2>&1; then
		if [ -n "${_lx_zvol}" ] && zfs list -H -o name "${_lx_zvol}" > "/dev/null" 2>&1; then
			_ui_sub "Criando snapshot de proteção ZFS (pre-update) em ${_lx_zvol}..."
			_as_root zfs destroy "${_lx_zvol}@pre-update-old" 2> "/dev/null" || true
			_as_root zfs rename "${_lx_zvol}@pre-update" "${_lx_zvol}@pre-update-old" 2> "/dev/null" || true
			if ! _as_root zfs snapshot "${_lx_zvol}@pre-update" 2> "/dev/null"; then
				_ui_warn "Não foi possível criar snapshot ZFS em ${_lx_zvol}; prosseguindo sem snapshot."
			fi
		elif [ -n "${_lx_zvol}" ]; then
			_ui_warn "Dataset/zvol ZFS '${_lx_zvol}' não encontrado; snapshot ZFS ignorado."
		else
			_ui_info "Nenhum dataset/zvol ZFS detectado para a VM Linux-host; snapshot ZFS ignorado."
		fi
	fi

	_ui_step "Disparando atualização completa no linux-host via Universal Shell..."
	if ssh -q "${_lx_user}@${_lx_ip}" "command -v zsh > '/dev/null' 2>&1 && [ -f \"\${HOME}/.zshrc\" ]"; then
		_ret=0
		ssh -t "${_lx_user}@${_lx_ip}" "zsh -ic 'update-all'" || _ret=$?
		if [ "${_ret}" -eq 0 ]; then
			_ui_ok "Máquina virtual Linux-host atualizada com sucesso via Universal Shell!"
		else
			_ui_err "Atualização remota no linux-host falhou (código ${_ret})."
		fi
		return "${_ret}"
	else
		_ui_warn "Universal Shell (~/.zshrc) não encontrado no linux-host. Instale o Universal Shell no guest para suportar 'update-all'."
		return 1
	fi
}

### --------------------------------
### UPDATE FREEBSD PORTS TREE
### --------------------------------
update-ports() {
	_ports_branch=""
	for _arg in "$@"; do
		case "${_arg}" in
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
				return 0
				;;
			*)
				_ports_branch="${_arg}"
				;;
		esac
	done

	if [ "$(_detect_os)" != "freebsd" ]; then
		_ui_warn "update-ports é exclusivo para estações FreeBSD."
		return 0
	fi

	_ports_dir="${PORTSDIR:-}"
	if [ -z "${_ports_dir}" ]; then
		if [ -d "/usr/local/ports/.git" ] && [ ! -d "/usr/ports/.git" ]; then
			_ports_dir="/usr/local/ports"
		else
			_ports_dir="/usr/ports"
		fi
	fi
	_ports_quarter="$(date +%Y)Q$(date +%m | awk '{print int(($1-1)/3)+1}')"

	[ "${_ZFS_CP_DONE_SYSTEM:-0}" -eq 0 ] && command -v zfs-checkpoint > "/dev/null" 2>&1 && zfs-checkpoint system || true
	if [ ! -d "${_ports_dir}/.git" ]; then
		_ui_step "Clonagem rasa inicial da árvore de Ports..."
		_as_root git clone --branch main --single-branch --depth 1 https://git.FreeBSD.org/ports.git "${_ports_dir}" || return 1
	fi

	_ui_step "Configurando referências de busca rasa (main e ${_ports_quarter})..."
	_as_root git -C "${_ports_dir}" config --unset-all remote.origin.fetch 2> "/dev/null" || true
	_as_root git -C "${_ports_dir}" config --add remote.origin.fetch "+refs/heads/main:refs/remotes/origin/main"
	_as_root git -C "${_ports_dir}" config --add remote.origin.fetch "+refs/heads/${_ports_quarter}:refs/remotes/origin/${_ports_quarter}"

	_ui_step "Buscando atualizações rasas do FreeBSD Ports..."
	_as_root git -C "${_ports_dir}" fetch --depth 1 --prune origin || return 1

	_ui_step "Sincronizando branch main..."
	_as_root git -C "${_ports_dir}" checkout -B main origin/main > "/dev/null" 2>&1
	_as_root git -C "${_ports_dir}" reset --hard origin/main > "/dev/null" 2>&1
	_as_root git -C "${_ports_dir}" clean -fd > "/dev/null" 2>&1 || true

	_ui_step "Sincronizando branch trimestral corrente (${_ports_quarter})..."
	_as_root git -C "${_ports_dir}" checkout -B "${_ports_quarter}" "origin/${_ports_quarter}" > "/dev/null" 2>&1
	_as_root git -C "${_ports_dir}" reset --hard "origin/${_ports_quarter}" > "/dev/null" 2>&1
	_as_root git -C "${_ports_dir}" clean -fd > "/dev/null" 2>&1 || true

	for _existing_branch in $(git -C "${_ports_dir}" for-each-ref --format='%(refname:short)' refs/heads/ 2> "/dev/null"); do
		case "${_existing_branch}" in
			[1-2][0-9][0-9][0-9]Q[1-4])
				if [ "${_existing_branch}" != "${_ports_quarter}" ] && [ "${_existing_branch}" != "${_ports_branch}" ]; then
					_ui_info "Expurgando branch trimestral obsoleta: ${_existing_branch}..."
					_as_root git -C "${_ports_dir}" branch -D "${_existing_branch}" > "/dev/null" 2>&1 || true
				fi
				;;
		esac
	done

	if [ "${_ports_branch}" = "main" ]; then
		_as_root git -C "${_ports_dir}" checkout main > "/dev/null" 2>&1
		_ui_ok "FreeBSD Ports atualizado com sucesso em branch main!"
	elif [ -n "${_ports_branch}" ] && [ "${_ports_branch}" != "${_ports_quarter}" ]; then
		_as_root git -C "${_ports_dir}" checkout "${_ports_branch}" > "/dev/null" 2>&1 || true
		_ui_ok "FreeBSD Ports atualizado com sucesso em branch ${_ports_branch}!"
	else
		_as_root git -C "${_ports_dir}" checkout "${_ports_quarter}" > "/dev/null" 2>&1
		_ui_ok "FreeBSD Ports atualizado com sucesso em branch ${_ports_quarter}!"
	fi
	unset _arg _ports_branch _ports_dir _ports_quarter _existing_branch
}

alias upp="update-ports"
alias upport="update-ports"

### --------------------------------
### INTERFACE SWITCHING FREEBSD
### --------------------------------
_net_nth_line() {
	local _idx="${1:-0}"
	awk -v idx="${_idx:-0}" 'NR == (idx + 1) { print; exit }'
}

_net_freebsd_wired_ifaces() {
	local _iface=""
	for _iface in $(command ifconfig -l 2> "/dev/null"); do
		case "${_iface}" in
			re[0-9]*|em[0-9]*|igb[0-9]*|ix[0-9]*|vtnet[0-9]*|bge[0-9]*)
				printf '%s\n' "${_iface}"
				;;
		esac
	done
}

_net_freebsd_usb_ifaces() {
	local _iface=""
	for _iface in $(command ifconfig -l 2> "/dev/null"); do
		case "${_iface}" in
			ue[0-9]*) printf '%s\n' "${_iface}" ;;
		esac
	done
}

_net_resolve_iface_freebsd() {
	local _raw_name="$1"
	local _iface_index="${2:-}"
	local _iface=""
	local _pick=""
	case "${_raw_name}" in
		auto)
			for _iface in $(_net_freebsd_wired_ifaces); do
				if command ifconfig "${_iface}" 2> "/dev/null" | grep -q "status: active"; then
					printf '%s\n' "${_iface}"
					return 0
				fi
			done
			if command ifconfig wlan0 > "/dev/null" 2>&1; then
				printf '%s\n' "wlan0"
				return 0
			fi
			if command ifconfig wifibox0 > "/dev/null" 2>&1 || { [ -x "/usr/local/etc/rc.d/wifibox" ] && [ "$(command sysrc -qn wifibox_enable 2> "/dev/null" || true)" = "YES" ]; }; then
				printf '%s\n' "wifibox0"
				return 0
			fi
			_pick="$(_net_freebsd_usb_ifaces | _net_nth_line 0 || true)"
			if [ -n "${_pick}" ]; then
				printf '%s\n' "${_pick}"
				return 0
			fi
			_pick="$(_net_freebsd_wired_ifaces | _net_nth_line 0 || true)"
			printf '%s\n' "${_pick:-re0}"
			return 0
			;;
		wifi)
			if command ifconfig wlan0 > "/dev/null" 2>&1; then
				printf '%s\n' "wlan0"
				return 0
			fi
			if command ifconfig wifibox0 > "/dev/null" 2>&1; then
				printf '%s\n' "wifibox0"
				return 0
			fi
			if [ -x "/usr/local/etc/rc.d/wifibox" ] && [ "$(command sysrc -qn wifibox_enable 2> "/dev/null" || true)" = "YES" ]; then
				printf '%s\n' "wifibox0"
				return 0
			fi
			printf '%s\n' "wlan0"
			return 0
			;;
		eth)
			if [ -n "${_iface_index}" ]; then
				_pick="$(_net_freebsd_wired_ifaces | _net_nth_line "${_iface_index}" || true)"
				printf '%s\n' "${_pick:-re${_iface_index}}"
				return 0
			fi
			for _iface in $(_net_freebsd_wired_ifaces); do
				if command ifconfig "${_iface}" 2> "/dev/null" | grep -q "status: active"; then
					printf '%s\n' "${_iface}"
					return 0
				fi
			done
			_pick="$(_net_freebsd_wired_ifaces | _net_nth_line 0 || true)"
			printf '%s\n' "${_pick:-re0}"
			return 0
			;;
		usb)
			_pick="$(_net_freebsd_usb_ifaces | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-ue${_iface_index:-0}}"
			return 0
			;;
		ue|re|wlan|wifibox|em|igb|ix|vtnet|bge)
			printf '%s%s\n' "${_raw_name}" "${_iface_index:-0}"
			return 0
			;;
		*)
			if [ -n "${_iface_index}" ]; then
				printf '%s%s\n' "${_raw_name%%[0-9]*}" "${_iface_index}"
			else
				printf '%s\n' "${_raw_name}"
			fi
			return 0
			;;
	esac
}

_net_strip_iface_freebsd() {
	local _iface="$1"
	local _keep_up="${2:-0}"
	local _ipv4_addr=""
	command ifconfig "${_iface}" > "/dev/null" 2>&1 || return 0
	_as_root service dhclient stop "${_iface}" > "/dev/null" 2>&1 || true
	case "${_iface}" in
		wlan*) _as_root service wpa_supplicant onestop "${_iface}" > "/dev/null" 2>&1 || true ;;
	esac
	_as_root resolvconf -f -d "${_iface}" > "/dev/null" 2>&1 || true
	_as_root resolvconf -f -d "${_iface}:slaac" > "/dev/null" 2>&1 || true
	for _ipv4_addr in $(command ifconfig "${_iface}" 2> "/dev/null" | awk '/^[[:space:]]*inet /{print $2}'); do
		_as_root ifconfig "${_iface}" inet "${_ipv4_addr}" delete > "/dev/null" 2>&1 || true
	done
	_as_root ifconfig "${_iface}" inet6 -accept_rtadv ifdisabled > "/dev/null" 2>&1 || true
	if [ "${_keep_up}" -eq 1 ]; then
		_as_root ifconfig "${_iface}" up > "/dev/null" 2>&1 || true
	else
		_as_root ifconfig "${_iface}" down > "/dev/null" 2>&1 || true
	fi
}

_net_show_status_freebsd() {
	local _iface=""
	local _route_summary=""
	local _resolv_ifaces=""
	local _resolv_dns=""
	_ui_step "Estado atual das interfaces e rotas (FreeBSD)..."
	_route_summary="$(command route -n get 1.1.1.1 2> "/dev/null" | awk '/(gateway|interface):/{gsub(/:/, "", $1); printf "%s=%s ", $1, $2}' || true)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_route_summary:-ausente}"
	_route_summary="$(command netstat -rn -6 2> "/dev/null" | awk '$1=="default"{printf "%s (%s) ", $2, $4}' || true)"
	_ui_info "Rota default (IPv6): ${_route_summary:-ausente}"
	for _iface in $(command ifconfig -l 2> "/dev/null"); do
		case "${_iface}" in
			re[0-9]*|ue[0-9]*|wifibox[0-9]*|wlan[0-9]*|em[0-9]*|igb[0-9]*|ix[0-9]*|vtnet[0-9]*|bge[0-9]*)
				local _state=""
				local _ipv4_list=""
				_state="$(command ifconfig "${_iface}" 2> "/dev/null" | awk '/status:/{sub(/^.*status:[[:space:]]*/, ""); print; exit}' || true)"
				_ipv4_list="$(command ifconfig "${_iface}" 2> "/dev/null" | awk '/^[[:space:]]*inet /{printf "%s ", $2}' || true)"
				_ui_sub "${_iface}: [${_state:-sem-status}] IPv4=${_ipv4_list:-nenhum}"
				;;
		esac
	done
	_resolv_ifaces="$(command resolvconf -i 2> "/dev/null" || true)"
	_resolv_dns="$(awk '/^nameserver/{printf "%s ", $2}' "/etc/resolv.conf" 2> "/dev/null" || true)"
	_ui_info "DNS ativo (/etc/resolv.conf): ${_resolv_dns:-nenhum} (resolvconf: ${_resolv_ifaces:-vazio})"
	if [ -f "/var/run/net-switch.pin" ]; then
		local _pinned_iface=""
		_pinned_iface="$(sed -n '1p' "/var/run/net-switch.pin" 2> "/dev/null" || true)"
		_ui_info "Modo: manual (fixado em ${_pinned_iface:-desconhecida}; use-auto para cascata automática)"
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
	if [ -S "/var/run/wpa_supplicant/wlan0" ] && command -v wpa_cli > "/dev/null" 2>&1; then
		local _wpa_out=""
		if command -v timeout > "/dev/null" 2>&1; then
			_wpa_out="$(_as_root timeout 2 wpa_cli -i wlan0 status 2> "/dev/null" || true)"
		fi
		if [ -n "${_wpa_out}" ]; then
			local _wpa_ssid="" _wpa_state=""
			_wpa_ssid="$(printf '%s\n' "${_wpa_out}" | awk -F= '$1=="ssid"{print $2; exit}')"
			_wpa_state="$(printf '%s\n' "${_wpa_out}" | awk -F= '$1=="wpa_state"{print $2; exit}')"
			[ -n "${_wpa_state}" ] && _ui_info "Wi-Fi (${_wpa_state}): ${_wpa_ssid:-sem-ssid}"
		fi
	fi
}

_net_switch_freebsd() {
	local _raw_iface="$1"
	local _iface_index="$2"
	local _force="$3"
	local _target_iface=""
	local _other_iface=""
	local _keep_up=0
	local _wait_count=0
	local _route_summary=""
	local _resolv_dns=""

	if [ "${_raw_iface}" = "auto" ]; then
		_as_root rm -f "/var/run/net-switch.pin" > "/dev/null" 2>&1 || true
	fi

	_target_iface="$(_net_resolve_iface_freebsd "${_raw_iface}" "${_iface_index}")"

	if [ "${_target_iface}" = "wifibox0" ] && ! command ifconfig wifibox0 > "/dev/null" 2>&1; then
		if [ -x "/usr/local/etc/rc.d/wifibox" ]; then
			_ui_sub "Iniciando serviço Wifibox para criar '${_target_iface}'..."
			_as_root service wifibox onestart > "/dev/null" 2>&1 || true
			_wait_count=0
			while [ "${_wait_count}" -lt 5 ]; do
				command ifconfig wifibox0 > "/dev/null" 2>&1 && break
				sleep 1
				_wait_count=$(( _wait_count + 1 ))
			done
		fi
	fi

	if ! command ifconfig "${_target_iface}" > "/dev/null" 2>&1; then
		_ui_err "Interface '${_target_iface}' não encontrada (conectividade atual preservada)."
		return 1
	fi

	if [ "${_force}" -eq 0 ]; then
		case "${_target_iface}" in
			re[0-9]*|em[0-9]*|igb[0-9]*|ix[0-9]*|vtnet[0-9]*|bge[0-9]*)
				if command ifconfig "${_target_iface}" 2> "/dev/null" | grep -q "status: no carrier"; then
					_ui_err "Interface '${_target_iface}' sem cabo conectado (status: no carrier). Use --force para forçar."
					return 1
				fi
				;;
		esac
	fi

	_ui_step "Alternando saída de internet para '${_target_iface}'..."

	_as_root service rtsold onestop > "/dev/null" 2>&1 || _as_root pkill -x rtsold > "/dev/null" 2>&1 || true

	for _other_iface in $(command ifconfig -l 2> "/dev/null"); do
		[ "${_other_iface}" = "${_target_iface}" ] && continue
		case "${_other_iface}" in
			re[0-9]*|em[0-9]*|igb[0-9]*|ix[0-9]*|vtnet[0-9]*|bge[0-9]*|ue[0-9]*)
				_keep_up=1
				;;
			wifibox[0-9]*|wlan[0-9]*)
				_keep_up=0
				;;
			*)
				continue
				;;
		esac
		_ui_sub "Isolando interface concorrente '${_other_iface}'..."
		_net_strip_iface_freebsd "${_other_iface}" "${_keep_up}"
	done

	_as_root route -4 delete default > "/dev/null" 2>&1 || true
	_as_root route -6 delete default > "/dev/null" 2>&1 || true
	_as_root resolvconf -f -d "${_target_iface}" > "/dev/null" 2>&1 || true
	_as_root resolvconf -f -d "${_target_iface}:slaac" > "/dev/null" 2>&1 || true

	case "${_target_iface}" in
		wifibox*)
			_as_root service wifibox status > "/dev/null" 2>&1 || _as_root service wifibox onestart > "/dev/null" 2>&1 || true
			if [ "${WIFIBOX_IPV6:-0}" = "1" ]; then
				_as_root ifconfig "${_target_iface}" inet6 -ifdisabled accept_rtadv up > "/dev/null" 2>&1 || true
			else
				_as_root ifconfig "${_target_iface}" inet6 -accept_rtadv ifdisabled up > "/dev/null" 2>&1 || true
			fi
			_as_root service dhclient forcerestart "${_target_iface}" > "/dev/null" 2>&1 || true
			;;
		wlan*)
			_as_root ifconfig "${_target_iface}" inet6 -ifdisabled accept_rtadv up > "/dev/null" 2>&1 || true
			if ! pgrep -f "wpa_supplicant.*${_target_iface}" > "/dev/null" 2>&1; then
				_as_root service wpa_supplicant onestart "${_target_iface}" > "/dev/null" 2>&1 || true
			elif command wpa_cli -i "${_target_iface}" status 2> "/dev/null" | grep -q "wpa_state=INTERFACE_DISABLED"; then
				_as_root wpa_cli -i "${_target_iface}" reconnect > "/dev/null" 2>&1 || true
			fi
			_wait_count=0
			while [ "${_wait_count}" -lt 10 ]; do
				command ifconfig "${_target_iface}" 2> "/dev/null" | grep -q "status: associated" && break
				sleep 1
				_wait_count=$(( _wait_count + 1 ))
			done
			_as_root service dhclient forcerestart "${_target_iface}" > "/dev/null" 2>&1 || true
			;;
		*)
			_as_root ifconfig "${_target_iface}" inet6 -ifdisabled accept_rtadv up > "/dev/null" 2>&1 || true
			_as_root service dhclient forcerestart "${_target_iface}" > "/dev/null" 2>&1 || true
			;;
	esac

	_wait_count=0
	while [ "${_wait_count}" -lt 10 ]; do
		if command ifconfig "${_target_iface}" 2> "/dev/null" | grep -q "inet " &&
			command route -n get 1.1.1.1 2> "/dev/null" | grep -q "interface: ${_target_iface}$"; then
			break
		fi
		sleep 1
		_wait_count=$(( _wait_count + 1 ))
	done

	case "${_target_iface}" in
		wifibox*)
			[ "${WIFIBOX_IPV6:-0}" = "1" ] && _as_root /usr/sbin/rtsold -i -F -m -p "/var/run/rtsold.pid" "${_target_iface}" > "/dev/null" 2>&1 || true
			;;
		*)
			_as_root /usr/sbin/rtsold -i -F -m -p "/var/run/rtsold.pid" "${_target_iface}" > "/dev/null" 2>&1 || true
			;;
	esac

	if [ "${_raw_iface}" != "auto" ]; then
		case "${_target_iface}" in
			re[0-9]*|em[0-9]*|igb[0-9]*|ix[0-9]*|vtnet[0-9]*|bge[0-9]*)
				_as_root rm -f "/var/run/net-switch.pin" > "/dev/null" 2>&1 || true
				;;
			*)
				printf '%s\n' "${_target_iface}" | _as_root tee "/var/run/net-switch.pin" > "/dev/null" 2>&1 || true
				;;
		esac
	fi

	_route_summary="$(command route -n get 1.1.1.1 2> "/dev/null" | awk '/(gateway|interface):/{gsub(/:/, "", $1); printf "%s=%s ", $1, $2}' || true)"
	_resolv_dns="$(awk '/^nameserver/{printf "%s ", $2}' "/etc/resolv.conf" 2> "/dev/null" || true)"
	_ui_info "Rota ativa: ${_route_summary:-pendente}"
	_ui_info "DNS ativo: ${_resolv_dns:-pendente}"

	if command ifconfig "${_target_iface}" 2> "/dev/null" | grep -q "inet " &&
		command route -n get 1.1.1.1 2> "/dev/null" | grep -q "interface: ${_target_iface}$"; then
		_ui_ok "Interface '${_target_iface}' ativada com sucesso!"
		return 0
	fi
	_ui_warn "Interface '${_target_iface}' ainda não recebeu rota/IPv4 completo via DHCP."
	return 1
}

### --------------------------------
### INTERFACE SWITCHING LINUX
### --------------------------------
_net_linux_is_usb_dev() {
	local _dev="$1"
	local _sys_dev=""
	case "${_dev}" in
		usb*|rndis*|enx*|enp*u*) return 0 ;;
	esac
	if [ -e "/sys/class/net/${_dev}/device" ]; then
		_sys_dev="$(CDPATH="" cd -P "/sys/class/net/${_dev}/device" 2> "/dev/null" && pwd -P || true)"
		case "${_sys_dev}" in
			*usb*) return 0 ;;
		esac
	fi
	return 1
}

_net_linux_list_category() {
	local _cat="$1"
	local _dev_path=""
	local _dev=""
	for _dev_path in /sys/class/net/*; do
		[ -e "${_dev_path}" ] || continue
		_dev="${_dev_path##*/}"
		[ "${_dev}" = "lo" ] && continue
		case "${_cat}" in
			usb)
				_net_linux_is_usb_dev "${_dev}" && printf '%s\n' "${_dev}"
				;;
			eth)
				case "${_dev}" in
					en*|eth*|em*)
						_net_linux_is_usb_dev "${_dev}" || printf '%s\n' "${_dev}"
						;;
				esac
				;;
			wifi)
				case "${_dev}" in
					wl*) printf '%s\n' "${_dev}" ;;
				esac
				;;
		esac
	done
}

_net_resolve_iface_linux() {
	local _raw_name="$1"
	local _iface_index="${2:-}"
	local _pick=""
	case "${_raw_name}" in
		usb)
			_pick="$(_net_linux_list_category "usb" | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-usb${_iface_index:-0}}"
			return 0
			;;
		eth)
			_pick="$(_net_linux_list_category "eth" | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-eth${_iface_index:-0}}"
			return 0
			;;
		wifi)
			_pick="$(_net_linux_list_category "wifi" | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-wlan${_iface_index:-0}}"
			return 0
			;;
		wlan)
			if [ -d "/sys/class/net/wlan${_iface_index:-0}" ]; then
				printf '%s\n' "wlan${_iface_index:-0}"
				return 0
			fi
			_pick="$(_net_linux_list_category "wifi" | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-wlan${_iface_index:-0}}"
			return 0
			;;
		re|ue)
			printf '%s%s\n' "${_raw_name}" "${_iface_index:-0}"
			return 0
			;;
		*)
			if [ -n "${_iface_index}" ]; then
				printf '%s%s\n' "${_raw_name%%[0-9]*}" "${_iface_index}"
			else
				printf '%s\n' "${_raw_name}"
			fi
			return 0
			;;
	esac
}

_net_show_status_linux() {
	local _route4=""
	local _route6=""
	local _dns=""
	local _line=""
	_ui_step "Estado atual das interfaces e rotas (Linux)..."
	_route4="$(command ip -4 route get 1.1.1.1 2> "/dev/null" | awk 'NR==1{print; exit}' || true)"
	[ -z "${_route4}" ] && _route4="$(command ip -4 route show default 2> "/dev/null" | awk 'NR==1{print; exit}' || true)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_route4:-ausente}"
	_route6="$(command ip -6 route show default 2> "/dev/null" | awk 'NR==1{print; exit}' || true)"
	_ui_info "Rota default (IPv6): ${_route6:-ausente}"
	command ip -brief addr show 2> "/dev/null" | while IFS= read -r _line; do
		case "${_line}" in
			lo[[:space:]]*|docker*|br-*|veth*|virbr*) continue ;;
		esac
		_ui_sub "${_line}"
	done
	_dns="$(awk '/^nameserver/{printf "%s ", $2}' "/etc/resolv.conf" 2> "/dev/null" || true)"
	_ui_info "DNS ativo (/etc/resolv.conf): ${_dns:-nenhum}"
	if command -v nmcli > "/dev/null" 2>&1; then
		command nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device 2> "/dev/null" | while IFS= read -r _line; do
			case "${_line}" in
				lo:*|*:loopback:*) continue ;;
			esac
			_ui_info "NetworkManager: ${_line}"
		done
	fi
}

_net_nmcli_cmd() {
	command nmcli "$@" > "/dev/null" 2>&1 && return 0
	_as_root nmcli "$@" > "/dev/null" 2>&1
}

_net_switch_linux() {
	local _raw_iface="$1"
	local _iface_index="$2"
	local _force="$3"
	local _target_iface=""
	local _target_con=""
	local _line=""
	local _uuid=""
	local _dev=""
	local _carrier=""

	local _type=""

	if [ "${_raw_iface}" = "auto" ]; then
		if command -v nmcli > "/dev/null" 2>&1; then
			_ui_step "Restaurando métricas automáticas via NetworkManager..."
			command nmcli -t -f UUID,TYPE connection show 2> "/dev/null" | while IFS=':' read -r _uuid _type; do
				[ -z "${_uuid}" ] && continue
				case "${_type}" in
					loopback|bridge|tun) continue ;;
				esac
				_net_nmcli_cmd connection modify uuid "${_uuid}" ipv4.route-metric -1 ipv6.route-metric -1 || true
			done
			command nmcli -t -f UUID,DEVICE connection show --active 2> "/dev/null" | while IFS=':' read -r _uuid _dev; do
				[ -z "${_uuid}" ] && continue
				[ "${_dev}" = "lo" ] && continue
				_net_nmcli_cmd device reapply "${_dev}" || _net_nmcli_cmd connection up uuid "${_uuid}" || true
			done
			_net_show_status_linux
			_ui_ok "Métricas automáticas restauradas no Linux!"
			return 0
		fi
		_ui_step "Restaurando cascata automática sem NetworkManager (eth > wifi > usb)..."
		for _dev in $(_net_linux_list_category "eth"); do
			if [ "$(cat "/sys/class/net/${_dev}/carrier" 2> "/dev/null" || echo 0)" = "1" ]; then
				_target_iface="${_dev}"
				break
			fi
		done
		[ -z "${_target_iface}" ] && _target_iface="$(_net_linux_list_category "wifi" | _net_nth_line 0 || true)"
		[ -z "${_target_iface}" ] && _target_iface="$(_net_linux_list_category "usb" | _net_nth_line 0 || true)"
		[ -z "${_target_iface}" ] && _target_iface="$(_net_linux_list_category "eth" | _net_nth_line 0 || true)"
		if [ -z "${_target_iface}" ]; then
			_ui_err "Nenhuma interface de rede disponível para seleção automática no Linux."
			return 1
		fi
		_raw_iface="${_target_iface}"
		_iface_index=""
	fi

	_target_iface="$(_net_resolve_iface_linux "${_raw_iface}" "${_iface_index}")"
	if [ ! -d "/sys/class/net/${_target_iface}" ]; then
		_ui_err "Interface '${_target_iface}' não encontrada no Linux."
		return 1
	fi

	if [ "${_force}" -eq 0 ] && ! _net_linux_is_usb_dev "${_target_iface}"; then
		case "${_target_iface}" in
			en*|eth*|em*)
				if [ -r "/sys/class/net/${_target_iface}/carrier" ]; then
					_carrier="$(cat "/sys/class/net/${_target_iface}/carrier" 2> "/dev/null" || echo 1)"
					if [ "${_carrier}" = "0" ]; then
						_ui_err "Interface '${_target_iface}' sem link físico (carrier=0). Use --force para forçar."
						return 1
					fi
				fi
				;;
		esac
	fi

	_ui_step "Alternando saída de internet no Linux para '${_target_iface}'..."

	if command -v nmcli > "/dev/null" 2>&1; then
		_target_con="$(command nmcli -t -f UUID,DEVICE connection show --active 2> "/dev/null" | awk -F: -v d="${_target_iface}" '$2==d{print $1; exit}' || true)"
		if [ -z "${_target_con}" ]; then
			_net_nmcli_cmd device connect "${_target_iface}" || true
			_target_con="$(command nmcli -t -f UUID,DEVICE connection show --active 2> "/dev/null" | awk -F: -v d="${_target_iface}" '$2==d{print $1; exit}' || true)"
		fi
		[ -z "${_target_con}" ] && { _ui_warn "Nenhuma conexão NetworkManager ativa em '${_target_iface}'."; return 1; }
		command nmcli -t -f UUID,DEVICE connection show --active 2> "/dev/null" | while IFS=':' read -r _uuid _dev; do
			[ -z "${_uuid}" ] && continue
			[ "${_dev}" = "lo" ] && continue
			if [ "${_dev}" = "${_target_iface}" ]; then
				_net_nmcli_cmd connection modify uuid "${_uuid}" ipv4.route-metric 50 ipv6.route-metric 50 || true
			else
				_ui_sub "Rebaixando métrica da interface '${_dev}'..."
				_net_nmcli_cmd connection modify uuid "${_uuid}" ipv4.route-metric 700 ipv6.route-metric 700 || true
			fi
			_net_nmcli_cmd device reapply "${_dev}" || _net_nmcli_cmd connection up uuid "${_uuid}" || true
		done
		_net_show_status_linux
		_ui_ok "Interface '${_target_iface}' priorizada via NetworkManager!"
		return 0
	fi

	_as_root ip link set "${_target_iface}" up > "/dev/null" 2>&1 || true
	_as_root ip -4 route del default > "/dev/null" 2>&1 || true
	_as_root ip -6 route del default > "/dev/null" 2>&1 || true
	if command -v dhcpcd > "/dev/null" 2>&1; then
		_as_root dhcpcd -n "${_target_iface}" > "/dev/null" 2>&1 || true
	elif command -v dhclient > "/dev/null" 2>&1; then
		_as_root dhclient -r > "/dev/null" 2>&1 || true
		_as_root dhclient "${_target_iface}" > "/dev/null" 2>&1 || true
	fi
	_net_show_status_linux
	_ui_ok "Interface '${_target_iface}' ativada!"
}

### --------------------------------
### INTERFACE SWITCHING OPENBSD
### --------------------------------
_net_openbsd_list_category() {
	local _cat="$1"
	local _iface=""
	case "${_cat}" in
		wifi)
			if command ifconfig -g wlan > "/dev/null" 2>&1; then
				for _iface in $(command ifconfig -g wlan 2> "/dev/null"); do
					[ -n "${_iface}" ] && printf '%s\n' "${_iface}"
				done
				return 0
			fi
			for _iface in $(command ifconfig 2> "/dev/null" | awk -F: '/^[a-z]+[0-9]+:/{print $1}'); do
				if command ifconfig "${_iface}" 2> "/dev/null" | grep -q "ieee80211"; then
					printf '%s\n' "${_iface}"
				fi
			done
			;;
		eth)
			for _iface in $(command ifconfig 2> "/dev/null" | awk -F: '/^[a-z]+[0-9]+:/{print $1}'); do
				case "${_iface}" in
					re[0-9]*|em[0-9]*|igb[0-9]*|ix[0-9]*|vio[0-9]*|bge[0-9]*|alc[0-9]*|ale[0-9]*|age[0-9]*|msk[0-9]*|nfe[0-9]*|rl[0-9]*|xl[0-9]*|fxp[0-9]*)
						printf '%s\n' "${_iface}"
						;;
				esac
			done
			;;
		usb)
			for _iface in $(command ifconfig 2> "/dev/null" | awk -F: '/^[a-z]+[0-9]+:/{print $1}'); do
				case "${_iface}" in
					urndis[0-9]*|cdce[0-9]*|ure[0-9]*|axe[0-9]*|axen[0-9]*|smsc[0-9]*|mue[0-9]*)
						printf '%s\n' "${_iface}"
						;;
				esac
			done
			;;
	esac
}

_net_resolve_iface_openbsd() {
	local _raw_name="$1"
	local _iface_index="${2:-}"
	local _pick=""
	case "${_raw_name}" in
		usb)
			_pick="$(_net_openbsd_list_category "usb" | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-urndis${_iface_index:-0}}"
			;;
		eth)
			_pick="$(_net_openbsd_list_category "eth" | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-em${_iface_index:-0}}"
			;;
		wifi|wlan)
			_pick="$(_net_openbsd_list_category "wifi" | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-iwx${_iface_index:-0}}"
			;;
		re|ue)
			printf '%s%s\n' "${_raw_name}" "${_iface_index:-0}"
			;;
		*)
			if [ -n "${_iface_index}" ]; then
				printf '%s%s\n' "${_raw_name%%[0-9]*}" "${_iface_index}"
			else
				printf '%s\n' "${_raw_name}"
			fi
			;;
	esac
}

_net_show_status_openbsd() {
	local _iface=""
	local _route_summary=""
	local _dns=""
	_ui_step "Estado atual das interfaces e rotas (OpenBSD)..."
	_route_summary="$(command route -n get 1.1.1.1 2> "/dev/null" | awk '/(gateway|interface|priority):/{gsub(/:/, "", $1); printf "%s=%s ", $1, $2}' || true)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_route_summary:-ausente}"
	for _iface in $(command ifconfig 2> "/dev/null" | awk -F: '/^[a-z]+[0-9]+:/{print $1}'); do
		case "${_iface}" in
			lo*|enc*|pflog*) continue ;;
		esac
		_ui_sub "${_iface}: $(command ifconfig "${_iface}" 2> "/dev/null" | awk '/(inet |priority:|status:)/{gsub(/^[[:space:]]+/, ""); printf "%s ", $0}' || true)"
	done
	_dns="$(awk '/^nameserver/{printf "%s ", $2}' "/etc/resolv.conf" 2> "/dev/null" || true)"
	_ui_info "DNS ativo (/etc/resolv.conf): ${_dns:-nenhum}"
}

_net_switch_openbsd() {
	local _raw_iface="$1"
	local _iface_index="$2"
	local _target_iface=""
	local _iface=""
	if [ "${_raw_iface}" = "auto" ]; then
		_ui_step "Restaurando prioridades automáticas no OpenBSD..."
		for _iface in $(_net_openbsd_list_category "eth"); do
			_as_root ifconfig "${_iface}" priority 0 > "/dev/null" 2>&1 || true
		done
		for _iface in $(_net_openbsd_list_category "wifi"); do
			_as_root ifconfig "${_iface}" priority 4 > "/dev/null" 2>&1 || true
		done
		for _iface in $(_net_openbsd_list_category "usb"); do
			_as_root ifconfig "${_iface}" priority 8 > "/dev/null" 2>&1 || true
		done
		_net_show_status_openbsd
		_ui_ok "Prioridades padrão restauradas no OpenBSD!"
		return 0
	fi
	_target_iface="$(_net_resolve_iface_openbsd "${_raw_iface}" "${_iface_index}")"
	if ! command ifconfig "${_target_iface}" > "/dev/null" 2>&1; then
		_ui_err "Interface '${_target_iface}' não encontrada no OpenBSD."
		return 1
	fi
	_ui_step "Alternando saída de internet no OpenBSD para '${_target_iface}'..."
	for _iface in $(command ifconfig 2> "/dev/null" | awk -F: '/^[a-z]+[0-9]+:/{print $1}'); do
		[ "${_iface}" = "${_target_iface}" ] && continue
		case "${_iface}" in
			lo*|enc*|pflog*) continue ;;
		esac
		_as_root ifconfig "${_iface}" priority 15 > "/dev/null" 2>&1 || true
	done
	_as_root ifconfig "${_target_iface}" up priority 0 > "/dev/null" 2>&1 || true
	command -v dhcpleasectl > "/dev/null" 2>&1 && _as_root dhcpleasectl "${_target_iface}" > "/dev/null" 2>&1 || true
	_net_show_status_openbsd
	_ui_ok "Interface '${_target_iface}' priorizada no OpenBSD!"
}

### --------------------------------
### INTERFACE SWITCHING NETBSD
### --------------------------------
_net_netbsd_list_category() {
	local _cat="$1"
	local _iface=""
	for _iface in $(command ifconfig -l 2> "/dev/null"); do
		case "${_cat}" in
			usb)
				case "${_iface}" in
					urndis[0-9]*|cdce[0-9]*|axe[0-9]*|axen[0-9]*|ure[0-9]*|mue[0-9]*) printf '%s\n' "${_iface}" ;;
				esac
				;;
			eth)
				case "${_iface}" in
					re[0-9]*|wm[0-9]*|vioif[0-9]*|bge[0-9]*|em[0-9]*|ixg[0-9]*|ixl[0-9]*|alc[0-9]*|msk[0-9]*|nfe[0-9]*|rtk[0-9]*|fxp[0-9]*) printf '%s\n' "${_iface}" ;;
				esac
				;;
			wifi)
				case "${_iface}" in
					iwn[0-9]*|iwm[0-9]*|iwlwifi[0-9]*|athn[0-9]*|urtwn[0-9]*|rtw[0-9]*|rsu[0-9]*|run[0-9]*|bwfm[0-9]*|wpi[0-9]*) printf '%s\n' "${_iface}" ;;
				esac
				;;
		esac
	done
}

_net_resolve_iface_netbsd() {
	local _raw_name="$1"
	local _iface_index="${2:-}"
	local _pick=""
	case "${_raw_name}" in
		usb)
			_pick="$(_net_netbsd_list_category "usb" | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-urndis${_iface_index:-0}}"
			;;
		eth)
			_pick="$(_net_netbsd_list_category "eth" | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-wm${_iface_index:-0}}"
			;;
		wifi|wlan)
			_pick="$(_net_netbsd_list_category "wifi" | _net_nth_line "${_iface_index:-0}" || true)"
			printf '%s\n' "${_pick:-iwm${_iface_index:-0}}"
			;;
		re|ue)
			printf '%s%s\n' "${_raw_name}" "${_iface_index:-0}"
			;;
		*)
			if [ -n "${_iface_index}" ]; then
				printf '%s%s\n' "${_raw_name%%[0-9]*}" "${_iface_index}"
			else
				printf '%s\n' "${_raw_name}"
			fi
			;;
	esac
}

_net_show_status_netbsd() {
	local _iface=""
	local _route_summary=""
	local _dns=""
	_ui_step "Estado atual das interfaces e rotas (NetBSD)..."
	_route_summary="$(command route -n get 1.1.1.1 2> "/dev/null" | awk '/(gateway|interface):/{gsub(/:/, "", $1); printf "%s=%s ", $1, $2}' || true)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_route_summary:-ausente}"
	for _iface in $(command ifconfig -l 2> "/dev/null"); do
		case "${_iface}" in
			lo*) continue ;;
		esac
		_ui_sub "${_iface}: $(command ifconfig "${_iface}" 2> "/dev/null" | awk '/inet /{print $2}' | tr '\n' ' ' || true)"
	done
	_dns="$(awk '/^nameserver/{printf "%s ", $2}' "/etc/resolv.conf" 2> "/dev/null" || true)"
	_ui_info "DNS ativo (/etc/resolv.conf): ${_dns:-nenhum}"
}

_net_switch_netbsd() {
	local _raw_iface="$1"
	local _iface_index="$2"
	local _target_iface=""
	local _iface=""
	if [ "${_raw_iface}" = "auto" ]; then
		_ui_step "Renovando prioridade automática via dhcpcd (NetBSD)..."
		_as_root dhcpcd -n > "/dev/null" 2>&1 || true
		_net_show_status_netbsd
		_ui_ok "Cascata dhcpcd restaurada no NetBSD!"
		return 0
	fi
	_target_iface="$(_net_resolve_iface_netbsd "${_raw_iface}" "${_iface_index}")"
	if ! command ifconfig "${_target_iface}" > "/dev/null" 2>&1; then
		_ui_err "Interface '${_target_iface}' não encontrada no NetBSD."
		return 1
	fi
	_ui_step "Alternando saída de internet no NetBSD para '${_target_iface}'..."
	for _iface in $(command ifconfig -l 2> "/dev/null"); do
		[ "${_iface}" = "${_target_iface}" ] && continue
		[ "${_iface#lo}" != "${_iface}" ] && continue
		_as_root dhcpcd -k "${_iface}" > "/dev/null" 2>&1 || true
	done
	_as_root route delete default > "/dev/null" 2>&1 || true
	_as_root ifconfig "${_target_iface}" up > "/dev/null" 2>&1 || true
	_as_root dhcpcd -n "${_target_iface}" > "/dev/null" 2>&1 || true
	_net_show_status_netbsd
	_ui_ok "Interface '${_target_iface}' ativada no NetBSD!"
}

### --------------------------------
### INTERFACE SWITCHING ILLUMOS
### --------------------------------
_net_show_status_illumos() {
	local _route_summary=""
	local _dns=""
	_ui_step "Estado atual das interfaces e rotas (illumos)..."
	_route_summary="$(command route -n get 1.1.1.1 2> "/dev/null" | awk '/(gateway|interface):/{gsub(/:/, "", $1); printf "%s=%s ", $1, $2}' || true)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_route_summary:-ausente}"
	if command -v ipadm > "/dev/null" 2>&1; then
		command ipadm show-addr -p -o ADDROBJ,STATE,ADDR 2> "/dev/null" | while IFS= read -r _line; do
			case "${_line}" in
				lo0/*) continue ;;
			esac
			_ui_sub "${_line}"
		done
	fi
	_dns="$(awk '/^nameserver/{printf "%s ", $2}' "/etc/resolv.conf" 2> "/dev/null" || true)"
	_ui_info "DNS ativo (/etc/resolv.conf): ${_dns:-nenhum}"
}

_net_illumos_list_category() {
	local _cat="$1"
	local _link=""
	local _media=""
	local _wifi_links=""
	command -v dladm > "/dev/null" 2>&1 || return 0
	_wifi_links="$(command dladm show-wifi -p -o link 2> "/dev/null" || true)"
	case "${_cat}" in
		wifi)
			printf '%s\n' "${_wifi_links}" | awk 'NF'
			;;
		usb)
			command dladm show-phys -p -o link,device 2> "/dev/null" | while IFS=':' read -r _link _media; do
				[ -z "${_link}" ] && continue
				case "${_link}:${_media}" in
					*usb*|*cdc*|*rndis*|*usbecm*) printf '%s\n' "${_link}" ;;
				esac
			done
			;;
		eth)
			command dladm show-phys -p -o link 2> "/dev/null" | while IFS= read -r _link; do
				[ -z "${_link}" ] && continue
				if printf '%s\n' "${_wifi_links}" | grep -Fxq "${_link}"; then
					continue
				fi
				printf '%s\n' "${_link}"
			done
			;;
	esac
}

_net_switch_illumos() {
	local _raw_iface="$1"
	local _iface_index="$2"
	local _target_iface=""
	if [ "${_raw_iface}" = "auto" ]; then
		_ui_step "Reabilitando seleção automática de rede (illumos)..."
		command -v nwamadm > "/dev/null" 2>&1 && _as_root nwamadm enable -p ncp Automatic > "/dev/null" 2>&1 || true
		_net_show_status_illumos
		_ui_ok "Perfil automático restaurado no illumos!"
		return 0
	fi
	case "${_raw_iface}" in
		wifi|wlan)
			_target_iface="$(_net_illumos_list_category "wifi" | _net_nth_line "${_iface_index:-0}" || true)"
			[ -z "${_target_iface}" ] && _target_iface="wlan${_iface_index:-0}"
			;;
		usb)
			_target_iface="$(_net_illumos_list_category "usb" | _net_nth_line "${_iface_index:-0}" || true)"
			[ -z "${_target_iface}" ] && _target_iface="usbecm${_iface_index:-0}"
			;;
		eth)
			_target_iface="$(_net_illumos_list_category "eth" | _net_nth_line "${_iface_index:-0}" || true)"
			[ -z "${_target_iface}" ] && _target_iface="net${_iface_index:-0}"
			;;
		re|ue)
			_target_iface="${_raw_iface}${_iface_index:-0}"
			;;
		*)
			if [ -n "${_iface_index}" ]; then
				_target_iface="${_raw_iface%%[0-9]*}${_iface_index}"
			else
				_target_iface="${_raw_iface}"
			fi
			;;
	esac
	_ui_step "Alternando saída de internet no illumos para '${_target_iface}'..."
	_as_root route delete default > "/dev/null" 2>&1 || true
	if command -v ipadm > "/dev/null" 2>&1; then
		_as_root ipadm refresh-addr "${_target_iface}/v4" > "/dev/null" 2>&1 || _as_root ifconfig "${_target_iface}" dhcp start > "/dev/null" 2>&1 || true
	else
		_as_root ifconfig "${_target_iface}" dhcp start > "/dev/null" 2>&1 || true
	fi
	_net_show_status_illumos
	_ui_ok "Interface '${_target_iface}' atualizada no illumos!"
}

### --------------------------------
### INTERFACE SWITCHING MACOS
### --------------------------------
_net_macos_list_services() {
	command networksetup -listallnetworkservices 2> "/dev/null" | tail -n +2 | sed 's/^\*//'
}

_net_resolve_service_macos() {
	local _raw_name="$1"
	local _iface_index="${2:-0}"
	local _svc=""
	local _pattern=""
	case "${_raw_name}" in
		usb)       _pattern="iPhone USB|Android|USB|RNDIS|CDC|Tether" ;;
		eth)       _pattern="Ethernet|LAN|Thunderbolt|AX88|USB 10" ;;
		wifi|wlan) _pattern="Wi-Fi|AirPort" ;;
		*)         _pattern="${_raw_name}" ;;
	esac
	_net_macos_list_services | while IFS= read -r _svc; do
		[ -n "${_svc}" ] || continue
		if printf '%s\n' "${_svc}" | grep -Eiq "${_pattern}"; then
			printf '%s\n' "${_svc}"
		fi
	done | _net_nth_line "${_iface_index:-0}"
}

_net_show_status_macos() {
	local _route_summary=""
	local _svc=""
	_ui_step "Estado atual das interfaces e rotas (macOS)..."
	_route_summary="$(command route -n get 1.1.1.1 2> "/dev/null" | awk '/(gateway|interface):/{gsub(/:/, "", $1); printf "%s=%s ", $1, $2}' || true)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_route_summary:-ausente}"
	_net_macos_list_services | while IFS= read -r _svc; do
		[ -n "${_svc}" ] && _ui_sub "Serviço: ${_svc}"
	done
}

_net_switch_macos() {
	local _raw_iface="$1"
	local _iface_index="${2:-0}"
	local _target_svc=""
	local _svc=""
	local _nl=""
	local _ordered=""
	if [ "${_raw_iface}" = "auto" ]; then
		local _eth_svc="" _wifi_svc="" _usb_svc=""
		_eth_svc="$(_net_resolve_service_macos eth 0 || true)"
		_wifi_svc="$(_net_resolve_service_macos wifi 0 || true)"
		_usb_svc="$(_net_resolve_service_macos usb 0 || true)"
		_nl="$(printf '\n')"
		[ -n "${_eth_svc}" ] && _ordered="${_eth_svc}"
		[ -n "${_wifi_svc}" ] && [ "${_wifi_svc}" != "${_eth_svc}" ] && _ordered="${_ordered:+${_ordered}${_nl}}${_wifi_svc}"
		[ -n "${_usb_svc}" ] && [ "${_usb_svc}" != "${_eth_svc}" ] && [ "${_usb_svc}" != "${_wifi_svc}" ] && _ordered="${_ordered:+${_ordered}${_nl}}${_usb_svc}"
		_ui_step "Reordenando cascata automática no macOS (Ethernet > Wi-Fi > USB)..."
	else
		_target_svc="$(_net_resolve_service_macos "${_raw_iface}" "${_iface_index}" || true)"
		if [ -z "${_target_svc}" ]; then
			_ui_err "Serviço de rede correspondente a '${_raw_iface}' não encontrado no macOS."
			return 1
		fi
		_ordered="${_target_svc}"
		_ui_step "Priorizando serviço de rede '${_target_svc}' no macOS..."
	fi

	set --
	_nl="$(printf '\n')"
	if [ -n "${_ordered}" ]; then
		while IFS= read -r _svc; do
			[ -n "${_svc}" ] && set -- "$@" "${_svc}"
		done <<- EOF
		${_ordered}
		EOF
	fi
	while IFS= read -r _svc; do
		[ -n "${_svc}" ] || continue
		case "${_nl}${_ordered}${_nl}" in
			*"${_nl}${_svc}${_nl}"*) continue ;;
		esac
		set -- "$@" "${_svc}"
	done <<- EOF
	$(_net_macos_list_services)
	EOF

	_as_root networksetup -ordernetworkservices "$@" > "/dev/null" 2>&1 || return 1
	_as_root dscacheutil -flushcache > "/dev/null" 2>&1 || true
	_as_root killall -HUP mDNSResponder > "/dev/null" 2>&1 || true
	_net_show_status_macos
	_ui_ok "Ordem de rede atualizada no macOS!"
}

### --------------------------------
### INTERFACE SWITCHING WINDOWS
### --------------------------------
_net_find_pwsh() {
	local _exe=""
	for _exe in pwsh.exe pwsh; do
		if command -v "${_exe}" > "/dev/null" 2>&1; then
			printf '%s\n' "${_exe}"
			return 0
		fi
	done
	return 1
}

_net_switch_windows() {
	local _raw_iface="$1"
	local _iface_index="${2:-0}"
	local _ps_exe=""
	local _ps_cmd=""
	_ps_exe="$(_net_find_pwsh || true)"
	if [ -z "${_ps_exe}" ]; then
		_ui_err "PowerShell (pwsh) não encontrado para gerenciar interfaces no Windows."
		return 1
	fi
	if [ "${_raw_iface}" = "status" ]; then
		_ps_cmd='Get-NetAdapter | Where-Object { $_.Status -eq "Up" } | Select-Object Name,InterfaceDescription,ifIndex,Status | Format-Table -AutoSize; Get-NetRoute -DestinationPrefix "0.0.0.0/0","::/0" -ErrorAction SilentlyContinue | Select-Object AddressFamily,InterfaceAlias,ifIndex,NextHop,RouteMetric | Format-Table -AutoSize'
	elif [ "${_raw_iface}" = "auto" ]; then
		_ps_cmd='Get-NetAdapter | Where-Object { $_.Status -eq "Up" } | ForEach-Object { Set-NetIPInterface -InterfaceIndex $_.ifIndex -AutomaticMetric Enabled -ErrorAction Stop }; Clear-DnsClientCache'
	else
		local _filter=""
		local _idx="${_iface_index:-0}"
		case "${_raw_iface}" in
			usb)       _filter='($_.InterfaceDescription -match "USB|RNDIS|Apple|Android|Remote NDIS|CDC") -or ($_.Name -match "USB|Celular|Tether")' ;;
			eth)       _filter='($_.InterfaceDescription -notmatch "Wi-Fi|Wireless|802\.11|USB|RNDIS|Virtual|Bluetooth|Loopback|Hyper-V|TAP|VPN|WAN Miniport") -and ($_.Name -notmatch "Wi-Fi|WLAN|Bluetooth|Loopback|vEthernet")' ;;
			wifi|wlan) _filter='($_.InterfaceDescription -match "Wi-Fi|Wireless|802\.11|WLAN") -or ($_.Name -match "Wi-Fi|WLAN")' ;;
			*)         _filter="(\$_.Name -like '*${_raw_iface}*') -or (\$_.InterfaceDescription -like '*${_raw_iface}*')" ;;
		esac
		_ps_cmd="\$up = @(Get-NetAdapter | Where-Object { \$_.Status -eq 'Up' }); \$cands = @(\$up | Where-Object { ${_filter} }); \$t = if (${_idx} -lt \$cands.Count) { \$cands[${_idx}] } else { \$null }; if (-not \$t) { Write-Error 'Interface nao encontrada'; exit 1 }; \$up | ForEach-Object { if (\$_.ifIndex -eq \$t.ifIndex) { Set-NetIPInterface -InterfaceIndex \$_.ifIndex -AutomaticMetric Disabled -InterfaceMetric 5 -ErrorAction Stop } else { Set-NetIPInterface -InterfaceIndex \$_.ifIndex -AutomaticMetric Disabled -InterfaceMetric 500 -ErrorAction Stop } }; Clear-DnsClientCache; Write-Output ('Ativa: ' + \$t.Name)"
	fi
	"${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -Command "${_ps_cmd}"
}

### --------------------------------
### INTERFACE SWITCHING DISPATCHER
### --------------------------------
net-switch() {
	local _arg=""
	local _force=0
	local _raw_iface=""
	local _iface_index=""
	local _os=""

	for _arg in "$@"; do
		case "${_arg}" in
			--help|-h)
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
				return 0
				;;
			--force|-f)
				_force=1
				;;
			-*)
				_ui_err "Opção desconhecida: ${_arg}"
				return 1
				;;
			*)
				if [ -z "${_raw_iface}" ]; then
					_raw_iface="${_arg}"
				elif [ -z "${_iface_index}" ]; then
					_iface_index="${_arg}"
				else
					_ui_err "Argumento excedente: ${_arg}"
					return 1
				fi
				;;
		esac
	done

	_os="$(_detect_os)"
	if [ -z "${_raw_iface}" ] || [ "${_raw_iface}" = "status" ]; then
		case "${_os}" in
			freebsd) _net_show_status_freebsd ;;
			linux)   _net_show_status_linux ;;
			openbsd) _net_show_status_openbsd ;;
			netbsd)  _net_show_status_netbsd ;;
			illumos) _net_show_status_illumos ;;
			macos)   _net_show_status_macos ;;
			windows) _net_switch_windows "status" ;;
			*)
				_ui_warn "net-switch status não suportado em '${_os}'."
				return 1
				;;
		esac
		return $?
	fi

	if [ "${_raw_iface}" = "wifibox" ] && [ "${_os}" != "freebsd" ]; then
		_ui_err "'wifibox' é exclusivo do FreeBSD; use 'wifi' neste sistema."
		return 1
	fi

	case "${_os}" in
		freebsd) _net_switch_freebsd "${_raw_iface}" "${_iface_index}" "${_force}" ;;
		linux)   _net_switch_linux "${_raw_iface}" "${_iface_index}" "${_force}" ;;
		openbsd) _net_switch_openbsd "${_raw_iface}" "${_iface_index}" ;;
		netbsd)  _net_switch_netbsd "${_raw_iface}" "${_iface_index}" ;;
		illumos) _net_switch_illumos "${_raw_iface}" "${_iface_index}" ;;
		macos)   _net_switch_macos "${_raw_iface}" "${_iface_index}" ;;
		windows) _net_switch_windows "${_raw_iface}" "${_iface_index}" ;;
		*)
			_ui_warn "net-switch não suportado em '${_os}'."
			return 1
			;;
	esac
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
	local _arg=""
	for _arg in "$@"; do
		case "${_arg}" in
			-h|--help|help)
				cat <<- 'EOF'
				Uso: net-heal (aliases: nheal, wifi-heal)

				Executa diagnóstico e auto-cura da conectividade Wi-Fi / DHCP / Wifibox.
				EOF
				return 0
				;;
			-i|--info) _shell_cmd_info "net-heal"; return 0 ;;
		esac
	done

	local _os="$(_detect_os)"
	_ui_step "Executando auto-cura de rede (${_os})..."
	case "${_os}" in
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
}

alias nheal="net-heal"
alias wifi-heal="net-heal"
