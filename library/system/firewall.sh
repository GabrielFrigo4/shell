# ----------------------------------------------------------------
# Library: BSD Packet Filter Firewall & Lab Anchor Helpers
# ----------------------------------------------------------------

### --------------------------------
### SYSTEM BRIDGE GUARD
### --------------------------------
if ! command -v _sys_py > "/dev/null" 2>&1; then
	for _sys_common_cand in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/system/common.sh}" \
		"${_repo:+${_repo}/library/system/common.sh}" \
		"${HOME:+${HOME}/.local/share/shell/library/system/common.sh}" \
		"${HOME:+${HOME}/.config/shell/library/system/common.sh}" \
		"${HOME:+${HOME}/.shell/library/system/common.sh}" \
		"/usr/local/share/shell/library/system/common.sh" \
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
### INTERNAL PF HELPERS
### --------------------------------
_pf_check_host() {
	case "$(_sys_get_os)" in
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
	_sys_py firewall detect-ifaces -- "${1:-${PF_CONF:-/etc/pf.conf}}"
}

_pf_active_dev_anchors() {
	_as_root pfctl -a dev -sA 2> "/dev/null" | _sys_py firewall dev-anchors | while IFS= read -r _pfa_anc; do
		[ -n "${_pfa_anc}" ] || continue
		if [ -n "$(_as_root pfctl -a "${_pfa_anc}" -sr 2> "/dev/null" || true)" ]; then
			printf '%s\n' "${_pfa_anc}"
		fi
	done
}

### --------------------------------
### PF STATUS
### --------------------------------
pf-status() {
	for _pfs_arg in "$@"; do
		case "${_pfs_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: pf-status [opções]

				Exibe o estado operacional do firewall PF, regras carregadas,
				âncoras efêmeras ativas em dev/* e IPs bloqueados em <bruteforce>.

				Opções:
				  -h, --help    Exibe esta ajuda
				EOF
				unset _pfs_arg
				return 0
				;;
		esac
	done
	unset _pfs_arg

	_pf_check_host || return 1

	_ui_step "Estado operacional do PF (pfctl -si)..."
	_as_root pfctl -si 2> "/dev/null" | head -n 15 || true

	_ui_step "Regras de filtragem ativas (pfctl -sr)..."
	_as_root pfctl -sr 2> "/dev/null" || true

	_ui_step "Âncoras efêmeras de laboratório (dev/*)..."
	_pfs_anchors="$(_pf_active_dev_anchors)"
	if [ -n "${_pfs_anchors}" ]; then
		printf '%s\n' "${_pfs_anchors}" | while IFS= read -r _pfs_anc; do
			[ -n "${_pfs_anc}" ] || continue
			_ui_sub "${_pfs_anc}:"
			_as_root pfctl -a "${_pfs_anc}" -sr 2> "/dev/null" || true
		done
	else
		_ui_info "Nenhuma porta temporária aberta em dev/*."
	fi

	_ui_step "Tabela anti-bruteforce (<bruteforce>)..."
	_pfs_banned="$(_as_root pfctl -t bruteforce -T show 2> "/dev/null" || true)"
	if [ -n "${_pfs_banned}" ]; then
		printf '%s\n' "${_pfs_banned}"
	else
		_ui_info "Nenhum IP banido na tabela <bruteforce>."
	fi
	unset _pfs_anchors _pfs_banned
}

### --------------------------------
### PF EPHEMERAL DEV ANCHORS
### --------------------------------
pf-open() {
	for _pfo_arg in "$@"; do
		case "${_pfo_arg}" in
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
				unset _pfo_arg
				return 0
				;;
		esac
	done
	unset _pfo_arg

	_pf_check_host || return 1

	_pfo_port="${1:-}"
	_pfo_proto="${2:-tcp}"
	_pfo_name_raw="${3:-}"
	_pf_name=""
	_pf_ifaces=""
	_pf_rule=""

	if ! _sys_py_eval firewall open-rule -- "${_pfo_port}" "${_pfo_proto}" "${_pfo_name_raw}" "${PF_CONF:-/etc/pf.conf}"; then
		unset _pfo_port _pfo_proto _pfo_name_raw _pf_name _pf_ifaces _pf_rule
		return 1
	fi

	_ui_step "Abrindo porta temporária ${_pfo_port} (${_pfo_proto}) em dev/${_pf_name}..."
	if printf '%s\n' "${_pf_rule}" | _as_root pfctl -a "dev/${_pf_name}" -f -; then
		_ui_ok "Regra ativa em dev/${_pf_name}: ${_pf_rule}"
		unset _pfo_port _pfo_proto _pfo_name_raw _pf_name _pf_ifaces _pf_rule
		return 0
	fi

	_ui_err "Falha ao carregar âncora dev/${_pf_name}."
	unset _pfo_port _pfo_proto _pfo_name_raw _pf_name _pf_ifaces _pf_rule
	return 1
}

pf-close() {
	for _pfc_arg in "$@"; do
		case "${_pfc_arg}" in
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
				unset _pfc_arg
				return 0
				;;
		esac
	done
	unset _pfc_arg

	_pf_check_host || return 1

	_pfc_target="${1:-}"
	if [ -z "${_pfc_target}" ]; then
		_pfc_anchors="$(_pf_active_dev_anchors)"
		if [ -n "${_pfc_anchors}" ]; then
			_ui_info "Sub-âncoras ativas em dev/*:"
			printf '%s\n' "${_pfc_anchors}"
		else
			_ui_info "Nenhuma sub-âncora ativa em dev/*."
		fi
		_ui_info "Uso: pf-close <nome> ou pf-close --all"
		unset _pfc_target _pfc_anchors
		return 0
	fi

	case "${_pfc_target}" in
		--all|-a|all)
			_ui_step "Removendo todas as regras temporárias em dev/*..."
			_pf_active_dev_anchors | while IFS= read -r _pfc_anc; do
				[ -n "${_pfc_anc}" ] || continue
				_as_root pfctl -a "${_pfc_anc}" -F all > "/dev/null" 2>&1 || true
			done
			_as_root pfctl -a dev -F all > "/dev/null" 2>&1 || true
			_ui_ok "Todas as portas temporárias em dev/* foram fechadas."
			unset _pfc_target
			return 0
			;;
		*)
			_pfc_err="$(_sys_py firewall valid-anchor -- "${_pfc_target}" 2>&1)" || {
				_ui_err "${_pfc_err:-Nome de âncora inválido: '${_pfc_target}'.}"
				unset _pfc_target _pfc_err
				return 1
			}
			_ui_step "Fechando âncora temporária dev/${_pfc_target}..."
			_as_root pfctl -a "dev/${_pfc_target}" -F all > "/dev/null" 2>&1 || true
			_ui_ok "Âncora dev/${_pfc_target} removida."
			unset _pfc_target _pfc_err
			return 0
			;;
	esac
}

### --------------------------------
### PF REALTIME LOG
### --------------------------------
pf-log() {
	for _pfl_arg in "$@"; do
		case "${_pfl_arg}" in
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
				unset _pfl_arg
				return 0
				;;
		esac
	done
	unset _pfl_arg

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
	for _pfu_arg in "$@"; do
		case "${_pfu_arg}" in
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
				unset _pfu_arg
				return 0
				;;
		esac
	done
	unset _pfu_arg

	_pf_check_host || return 1

	_pfu_target="${1:-}"
	if [ -z "${_pfu_target}" ]; then
		_ui_step "Endereços bloqueados em <bruteforce>:"
		_pfu_banned="$(_as_root pfctl -t bruteforce -T show 2> "/dev/null" || true)"
		if [ -n "${_pfu_banned}" ]; then
			printf '%s\n' "${_pfu_banned}"
		else
			_ui_info "Nenhum IP banido no momento."
		fi
		unset _pfu_target _pfu_banned
		return 0
	fi

	case "${_pfu_target}" in
		--all|-a|all)
			_ui_step "Limpando tabela <bruteforce>..."
			_as_root pfctl -t bruteforce -T flush
			_ui_ok "Tabela <bruteforce> limpa com sucesso."
			;;
		*)
			_pfu_err="$(_sys_py firewall valid-unban -- "${_pfu_target}" 2>&1)" || {
				_ui_err "${_pfu_err:-Alvo inválido para <bruteforce>: '${_pfu_target}'.}"
				unset _pfu_target _pfu_err
				return 1
			}
			_ui_step "Removendo '${_pfu_target}' de <bruteforce>..."
			_as_root pfctl -t bruteforce -T delete "${_pfu_target}"
			_ui_ok "Endereço '${_pfu_target}' removido de <bruteforce>."
			unset _pfu_err
			;;
	esac
	unset _pfu_target
}
