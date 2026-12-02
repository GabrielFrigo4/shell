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
				eval "_password=\"\${${_password_var}:-}\""

				if [ -n "${_ssid}" ] && [ -n "${_password}" ]; then
					if nmcli connection show "${_ssid}" > "/dev/null" 2>&1; then
						_ui_sub "Atualizando rede: '${_ssid}'"
						if ! nmcli connection modify "${_ssid}" wifi-sec.psk "${_password}" > "/dev/null" 2>&1; then
							_pipe_rc=1
						fi
					else
						_ui_sub "Adicionando rede: '${_ssid}'"
						if ! nmcli connection add type wifi con-name "${_ssid}" ssid "${_ssid}" wifi-sec.key-mgmt wpa-psk wifi-sec.psk "${_password}" > "/dev/null" 2>&1; then
							_pipe_rc=1
						fi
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

			cat <<- 'EOF' >| "${_temporary_config}"
				ctrl_interface=/var/run/wpa_supplicant
				ctrl_interface_group=wheel
				update_config=1

			EOF

			env | grep "^WIFI_SSID_" | sort | {
				_pipe_rc=0
				while IFS='=' read -r _name _ssid; do
					_suffix="${_name#WIFI_SSID_}"
					_password_var="WIFI_PASS_${_suffix}"
					eval "_password=\"\${${_password_var}:-}\""

					if [ -n "${_ssid}" ] && [ -n "${_password}" ]; then
						_ui_sub "Mapeando rede: '${_ssid}'"
						_ssid_esc="$(_wifi_conf_escape "${_ssid}")"
						_pass_esc="$(_wifi_conf_escape "${_password}")"
						if ! printf 'network={\n    ssid="%s"\n    psk="%s"\n}\n\n' "${_ssid_esc}" "${_pass_esc}" >> "${_temporary_config}"; then
							_pipe_rc=1
						fi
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
				eval "_password=\"\${${_password_var}:-}\""

				if [ -n "${_ssid}" ] && [ -n "${_password}" ]; then
					_ui_sub "Injetando perfil: '${_ssid}'"
					_ssid_xml="$(_wifi_xml_escape "${_ssid}")"
					_pass_xml="$(_wifi_xml_escape "${_password}")"
					_xml_file="$(command mktemp)" || { _pipe_rc=1; break; }
					chmod 0600 "${_xml_file}" 2> "/dev/null" || true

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
						                <authentication>WPA2PSK</authentication>
						                <encryption>AES</encryption>
						                <useOneX>false</useOneX>
						            </authEncryption>
						            <sharedKey>
						                <keyType>passPhrase</keyType>
						                <protected>false</protected>
						                <keyMaterial>${_pass_xml}</keyMaterial>
						            </sharedKey>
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

	if [ -z "${_lx_ip}" ]; then
		_ui_err "LINUX_HOST_IP não configurado. Defina LINUX_HOST_IP antes de executar update-linux."
		return 1
	fi

	_ui_step "Preparando atualização da máquina virtual Linux-host (Bhyve)..."
	if command -v _ensure_debian_running > "/dev/null" 2>&1; then
		_ensure_debian_running
	elif ! nc -z -w 1 "${_lx_ip}" 22 > "/dev/null" 2>&1; then
		if ! pgrep -f "bhyve.*debian" > "/dev/null" 2>&1; then
			_ui_step "Iniciando máquina virtual Debian no Bhyve..."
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
		if [ -n "${_lx_zvol}" ]; then
			_ui_sub "Criando snapshot de proteção ZFS (pre-update) em ${_lx_zvol}..."
			_as_root zfs destroy "${_lx_zvol}@pre-update-old" 2> "/dev/null" || true
			_as_root zfs rename "${_lx_zvol}@pre-update" "${_lx_zvol}@pre-update-old" 2> "/dev/null" || true
			_as_root zfs snapshot "${_lx_zvol}@pre-update" 2> "/dev/null" || true
		else
			_ui_info "FREEBSD_LINUX_ZVOL não definido; snapshot ZFS ignorado."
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
### INTERFACE SWITCHING
### --------------------------------
_net_resolve_iface() {
	local _raw_name="$1"
	local _iface_index="${2:-}"
	case "${_raw_name}" in
		auto)
			if command ifconfig re0 2> "/dev/null" | grep -q "status: active"; then
				printf '%s\n' "re0"
				return 0
			fi
			if command ifconfig wlan0 > "/dev/null" 2>&1; then
				printf '%s\n' "wlan0"
				return 0
			fi
			if command ifconfig wifibox0 > "/dev/null" 2>&1 || { [ -x "/usr/local/etc/rc.d/wifibox" ] && [ "$(command sysrc -qn wifibox_enable 2> "/dev/null" || true)" = "YES" ]; }; then
				printf '%s\n' "wifibox0"
				return 0
			fi
			if command ifconfig ue0 > "/dev/null" 2>&1; then
				printf '%s\n' "ue0"
				return 0
			fi
			printf '%s\n' "re0"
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
		ue|re|wlan|wifibox|em|igb|ix|vtnet)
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

_net_strip_iface() {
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

_net_show_status() {
	local _iface=""
	local _route_summary=""
	local _resolv_ifaces=""
	local _resolv_dns=""
	_ui_step "Estado atual das interfaces e rotas..."
	_route_summary="$(command route -n get 1.1.1.1 2> "/dev/null" | awk '/(gateway|interface):/{gsub(/:/, "", $1); printf "%s=%s ", $1, $2}' || true)"
	_ui_info "Rota 1.1.1.1 (IPv4): ${_route_summary:-ausente}"
	_route_summary="$(command netstat -rn -6 2> "/dev/null" | awk '$1=="default"{printf "%s (%s) ", $2, $4}' || true)"
	_ui_info "Rota default (IPv6): ${_route_summary:-ausente}"
	for _iface in $(command ifconfig -l 2> "/dev/null"); do
		case "${_iface}" in
			re[0-9]*|ue[0-9]*|wifibox[0-9]*|wlan[0-9]*|em[0-9]*|igb[0-9]*|ix[0-9]*|vtnet[0-9]*)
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
		_ui_info "Modo: automático (re > wlan > wifibox > ue)"
	fi
	if command -v wifibox > "/dev/null" 2>&1 && [ -x "/usr/local/etc/rc.d/wifibox" ]; then
		if _as_root service wifibox status > "/dev/null" 2>&1; then
			_ui_info "Wifibox: em execução"
		else
			_ui_info "Wifibox: parado"
		fi
	fi
}

net-switch() {
	local _arg=""
	local _force=0
	local _raw_iface=""
	local _iface_index=""
	local _target_iface=""
	local _other_iface=""
	local _keep_up=0
	local _wait_count=0
	local _route_summary=""
	local _resolv_dns=""

	for _arg in "$@"; do
		case "${_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: net-switch [opções] <interface|auto|status> [índice]
				Aliases: net-use, nsw, netsw, nuse, use-{auto,ue,re,wlan,wifibox,wifi}, sw-{auto,ue,re,wlan,wifibox,wifi}

				Alterna a interface ativa de saída no FreeBSD, resolvendo prefixos sem número
				para índice 0 por padrão (ue -> ue0, re -> re0, wlan -> wlan0, wifibox -> wifibox0).
				Em modo manual (ue/wlan/wifibox), fixa o seletor em /var/run/net-switch.pin até rodar auto/re ou desplugar USB.

				Argumentos:
				  status            Exibe rotas default IPv4/IPv6, interfaces e DNS ativo
				  auto              Restaura cascata automática de prioridade (re > wlan > wifibox > ue)
				  <interface> [N]   Prefixo ou nome completo da interface (padrão: índice 0)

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

	if [ "$(_detect_os)" != "freebsd" ]; then
		_ui_warn "net-switch é exclusivo para estações FreeBSD."
		return 1
	fi

	if [ -z "${_raw_iface}" ] || [ "${_raw_iface}" = "status" ]; then
		_net_show_status
		return 0
	fi

	if [ "${_raw_iface}" = "auto" ]; then
		_as_root rm -f "/var/run/net-switch.pin" > "/dev/null" 2>&1 || true
	fi

	_target_iface="$(_net_resolve_iface "${_raw_iface}" "${_iface_index}")"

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
			re[0-9]*|em[0-9]*|igb[0-9]*|ix[0-9]*)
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
			re[0-9]*|ue[0-9]*)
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
		_net_strip_iface "${_other_iface}" "${_keep_up}"
	done

	_as_root route -4 delete default > "/dev/null" 2>&1 || true
	_as_root route -6 delete default > "/dev/null" 2>&1 || true
	_as_root resolvconf -f -d "${_target_iface}" > "/dev/null" 2>&1 || true
	_as_root resolvconf -f -d "${_target_iface}:slaac" > "/dev/null" 2>&1 || true

	case "${_target_iface}" in
		wifibox*)
			_as_root service wifibox status > "/dev/null" 2>&1 || _as_root service wifibox onestart > "/dev/null" 2>&1 || true
			_as_root ifconfig "${_target_iface}" inet6 -ifdisabled accept_rtadv up > "/dev/null" 2>&1 || true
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

	_as_root /usr/sbin/rtsold -i -F -m -p "/var/run/rtsold.pid" "${_target_iface}" > "/dev/null" 2>&1 || true

	if [ "${_raw_iface}" != "auto" ]; then
		case "${_target_iface}" in
			re[0-9]*|em[0-9]*|igb[0-9]*|ix[0-9]*)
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

alias net-use="net-switch"
alias nsw="net-switch"
alias netsw="net-switch"
alias nuse="net-switch"
alias use-ue="net-switch ue"
alias sw-ue="net-switch ue"
alias use-re="net-switch re"
alias sw-re="net-switch re"
alias use-wlan="net-switch wlan"
alias sw-wlan="net-switch wlan"
alias use-wifibox="net-switch wifibox"
alias sw-wifibox="net-switch wifibox"
alias use-wifi="net-switch wifi"
alias sw-wifi="net-switch wifi"
alias use-auto="net-switch auto"
alias sw-auto="net-switch auto"
