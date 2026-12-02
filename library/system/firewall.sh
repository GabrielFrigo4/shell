# ----------------------------------------------------------------
# Library: BSD Packet Filter Firewall & Lab Anchor Helpers
# ----------------------------------------------------------------

### --------------------------------
### INTERNAL PF HELPERS
### --------------------------------
_pf_check_host() {
	case "$(_detect_os)" in
		freebsd|openbsd) ;;
		*)
			_ui_warn "Comandos pf-* são exclusivos para estações FreeBSD e OpenBSD com PF."
			return 1
			;;
	esac
	if ! command -v pfctl > "/dev/null" 2>&1; then
		_ui_err "Utilitário pfctl não encontrado no sistema."
		return 1
	fi
	return 0
}

_pf_detect_ifaces() {
	_pf_wired=""
	_pf_wifi=""
	_pf_wifibox=""
	if [ -r "/etc/pf.conf" ]; then
		_pf_wired="$(awk -F'"' '/^[[:space:]]*wired_if[[:space:]]*=/{print $2; exit}' "/etc/pf.conf" 2> "/dev/null" || true)"
		_pf_wifi="$(awk -F'"' '/^[[:space:]]*wifi_if[[:space:]]*=/{print $2; exit}' "/etc/pf.conf" 2> "/dev/null" || true)"
		_pf_wifibox="$(awk -F'"' '/^[[:space:]]*wifibox_if[[:space:]]*=/{print $2; exit}' "/etc/pf.conf" 2> "/dev/null" || true)"
	fi
	[ -n "${_pf_wired}" ] || _pf_wired="re0"
	[ -n "${_pf_wifi}" ] || _pf_wifi="wlan0"
	if [ -n "${_pf_wifibox}" ]; then
		printf '{ %s, %s, %s }' "${_pf_wired}" "${_pf_wifi}" "${_pf_wifibox}"
	else
		printf '{ %s, %s }' "${_pf_wired}" "${_pf_wifi}"
	fi
	unset _pf_wired _pf_wifi _pf_wifibox
}

_pf_active_dev_anchors() {
	_pf_anchors="$(_as_root pfctl -a dev -sA 2> "/dev/null" || true)"
	for _pf_anc in ${_pf_anchors}; do
		case "${_pf_anc}" in
			dev/*) ;;
			*)     _pf_anc="dev/${_pf_anc}" ;;
		esac
		if [ -n "$(_as_root pfctl -a "${_pf_anc}" -sr 2> "/dev/null" || true)" ]; then
			printf '%s\n' "${_pf_anc}"
		fi
	done
	unset _pf_anchors _pf_anc
}

### --------------------------------
### PF STATUS
### --------------------------------
pf-status() {
	for _pf_arg in "$@"; do
		case "${_pf_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: pf-status [opções]

				Exibe o estado operacional do firewall PF, regras carregadas,
				âncoras efêmeras ativas em dev/* e IPs bloqueados em <bruteforce>.

				Opções:
				  -h, --help    Exibe esta ajuda
				EOF
				unset _pf_arg
				return 0
				;;
		esac
	done
	unset _pf_arg

	_pf_check_host || return 1

	_ui_step "Estado operacional do PF (pfctl -si)..."
	_as_root pfctl -si 2> "/dev/null" | head -n 15 || true

	_ui_step "Regras de filtragem ativas (pfctl -sr)..."
	_as_root pfctl -sr 2> "/dev/null" || true

	_ui_step "Âncoras efêmeras de laboratório (dev/*)..."
	_pf_anchors="$(_pf_active_dev_anchors)"
	if [ -n "${_pf_anchors}" ]; then
		for _pf_anc in ${_pf_anchors}; do
			_ui_sub "${_pf_anc}:"
			_as_root pfctl -a "${_pf_anc}" -sr 2> "/dev/null" || true
		done
	else
		_ui_info "Nenhuma porta temporária aberta em dev/*."
	fi

	_ui_step "Tabela anti-bruteforce (<bruteforce>)..."
	_pf_banned="$(_as_root pfctl -t bruteforce -T show 2> "/dev/null" || true)"
	if [ -n "${_pf_banned}" ]; then
		printf '%s\n' "${_pf_banned}"
	else
		_ui_info "Nenhum IP banido na tabela <bruteforce>."
	fi
	unset _pf_anchors _pf_anc _pf_banned
}

### --------------------------------
### PF EPHEMERAL DEV ANCHORS
### --------------------------------
pf-open() {
	for _pf_arg in "$@"; do
		case "${_pf_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: pf-open <porta|inicio:fim> [tcp|udp|both] [nome]

				Abre temporariamente uma porta (ou faixa) em memória via anchor "dev/<nome>"
				restrita à tabela <lan_nets>, sem modificar /etc/pf.conf.

				Argumentos:
				  <porta>       Porta única (ex: 8080) ou faixa (ex: 8000:8010)
				  [proto]       Protocolo: tcp (padrão), udp ou both
				  [nome]        Identificador da sub-âncora em dev/<nome> (padrão: p<porta>)

				Opções:
				  -h, --help    Exibe esta ajuda
				EOF
				unset _pf_arg
				return 0
				;;
		esac
	done
	unset _pf_arg

	_pf_check_host || return 1

	_pf_port="${1:-}"
	_pf_proto="${2:-tcp}"
	_pf_name="${3:-}"

	if [ -z "${_pf_port}" ]; then
		_ui_err "Informe a porta ou faixa. Uso: pf-open <porta|inicio:fim> [tcp|udp|both] [nome]"
		unset _pf_port _pf_proto _pf_name
		return 1
	fi

	if ! printf '%s\n' "${_pf_port}" | grep -Eq '^[0-9]+(:[0-9]+)?$'; then
		_ui_err "Porta inválida: '${_pf_port}'. Use número (ex: 8080) ou faixa (ex: 8000:8010)."
		unset _pf_port _pf_proto _pf_name
		return 1
	fi

	case "${_pf_proto}" in
		tcp)      _pf_proto_spec="tcp" ;;
		udp)      _pf_proto_spec="udp" ;;
		both|all) _pf_proto_spec="{ tcp, udp }" ;;
		*)
			_ui_err "Protocolo inválido: '${_pf_proto}'. Use tcp, udp ou both."
			unset _pf_port _pf_proto _pf_name
			return 1
			;;
	esac

	if [ -z "${_pf_name}" ]; then
		_pf_name="p$(printf '%s' "${_pf_port}" | tr ':' '_')"
	fi

	if ! printf '%s\n' "${_pf_name}" | grep -Eq '^[a-zA-Z0-9_-]+$'; then
		_ui_err "Nome de âncora inválido: '${_pf_name}'. Use apenas letras, números, '-' ou '_'."
		unset _pf_port _pf_proto _pf_name _pf_proto_spec
		return 1
	fi

	_pf_ifaces="$(_pf_detect_ifaces)"
	_pf_rule="pass in quick on ${_pf_ifaces} proto ${_pf_proto_spec} from <lan_nets> to any port ${_pf_port}"

	_ui_step "Abrindo porta temporária ${_pf_port} (${_pf_proto}) em dev/${_pf_name}..."
	if printf '%s\n' "${_pf_rule}" | _as_root pfctl -a "dev/${_pf_name}" -f -; then
		_ui_ok "Regra ativa em dev/${_pf_name}: ${_pf_rule}"
		unset _pf_port _pf_proto _pf_name _pf_proto_spec _pf_ifaces _pf_rule
		return 0
	fi

	_ui_err "Falha ao carregar âncora dev/${_pf_name}."
	unset _pf_port _pf_proto _pf_name _pf_proto_spec _pf_ifaces _pf_rule
	return 1
}

pf-close() {
	for _pf_arg in "$@"; do
		case "${_pf_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: pf-close <nome|--all>

				Remove regras temporárias abertas em memória sob anchor "dev/*".

				Argumentos:
				  <nome>        Remove apenas a sub-âncora dev/<nome> (ex: p8080)
				  --all, -a     Remove todas as sub-âncoras ativas em dev/*

				Opções:
				  -h, --help    Exibe esta ajuda
				EOF
				unset _pf_arg
				return 0
				;;
		esac
	done
	unset _pf_arg

	_pf_check_host || return 1

	_pf_target="${1:-}"
	if [ -z "${_pf_target}" ]; then
		_pf_anchors="$(_pf_active_dev_anchors)"
		if [ -n "${_pf_anchors}" ]; then
			_ui_info "Sub-âncoras ativas em dev/*:"
			printf '%s\n' "${_pf_anchors}"
		else
			_ui_info "Nenhuma sub-âncora ativa em dev/*."
		fi
		_ui_info "Uso: pf-close <nome> ou pf-close --all"
		unset _pf_target _pf_anchors
		return 0
	fi

	case "${_pf_target}" in
		--all|-a|all)
			_ui_step "Removendo todas as regras temporárias em dev/*..."
			_pf_anchors="$(_pf_active_dev_anchors)"
			for _pf_anc in ${_pf_anchors}; do
				_as_root pfctl -a "${_pf_anc}" -F all > "/dev/null" 2>&1 || true
			done
			_as_root pfctl -a dev -F all > "/dev/null" 2>&1 || true
			_ui_ok "Todas as portas temporárias em dev/* foram fechadas."
			unset _pf_target _pf_anchors _pf_anc
			return 0
			;;
		*)
			if ! printf '%s\n' "${_pf_target}" | grep -Eq '^[a-zA-Z0-9_-]+$'; then
				_ui_err "Nome de âncora inválido: '${_pf_target}'."
				unset _pf_target
				return 1
			fi
			_ui_step "Fechando âncora temporária dev/${_pf_target}..."
			_as_root pfctl -a "dev/${_pf_target}" -F all > "/dev/null" 2>&1 || true
			_ui_ok "Âncora dev/${_pf_target} removida."
			unset _pf_target
			return 0
			;;
	esac
}

### --------------------------------
### PF REALTIME LOG
### --------------------------------
pf-log() {
	for _pf_arg in "$@"; do
		case "${_pf_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: pf-log [filtros_tcpdump...]

				Monitora em tempo real os pacotes registrados na interface pflog0.

				Exemplos:
				  pf-log
				  pf-log port 8080
				  pf-log host 192.168.8.2

				Opções:
				  -h, --help    Exibe esta ajuda
				EOF
				unset _pf_arg
				return 0
				;;
		esac
	done
	unset _pf_arg

	_pf_check_host || return 1

	if ! command -v tcpdump > "/dev/null" 2>&1; then
		_ui_err "tcpdump não encontrado no sistema."
		return 1
	fi

	_ui_step "Monitorando tráfego bloqueado/logado em pflog0 (Ctrl+C para sair)..."
	_as_root tcpdump -n -e -ttt -i pflog0 "$@"
}

### --------------------------------
### PF BRUTEFORCE TABLE
### --------------------------------
pf-unban() {
	for _pf_arg in "$@"; do
		case "${_pf_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: pf-unban [ip|--all]

				Lista ou desbloqueia endereços IP da tabela <bruteforce> do PF.

				Argumentos:
				  (sem args)    Lista os IPs atualmente bloqueados em <bruteforce>
				  <ip>          Remove o IP especificado da tabela <bruteforce>
				  --all, -a     Limpa todos os IPs da tabela <bruteforce>

				Opções:
				  -h, --help    Exibe esta ajuda
				EOF
				unset _pf_arg
				return 0
				;;
		esac
	done
	unset _pf_arg

	_pf_check_host || return 1

	_pf_target="${1:-}"
	if [ -z "${_pf_target}" ]; then
		_ui_step "Endereços bloqueados em <bruteforce>:"
		_pf_banned="$(_as_root pfctl -t bruteforce -T show 2> "/dev/null" || true)"
		if [ -n "${_pf_banned}" ]; then
			printf '%s\n' "${_pf_banned}"
		else
			_ui_info "Nenhum IP banido no momento."
		fi
		unset _pf_target _pf_banned
		return 0
	fi

	case "${_pf_target}" in
		--all|-a|all)
			_ui_step "Limpando tabela <bruteforce>..."
			_as_root pfctl -t bruteforce -T flush
			_ui_ok "Tabela <bruteforce> limpa com sucesso."
			;;
		*)
			_ui_step "Removendo '${_pf_target}' de <bruteforce>..."
			_as_root pfctl -t bruteforce -T delete "${_pf_target}"
			_ui_ok "Endereço '${_pf_target}' removido de <bruteforce>."
			;;
	esac
	unset _pf_target
}
