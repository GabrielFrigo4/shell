_hyp_extract_name_flag() {
	_hyp_custom_name=""
	_hyp_name_shift=0
	case "${1:-}" in
		-n|--name)
			[ "$#" -ge 2 ] || { _ui_err "Flag '$1' exige o nome da instância."; return 1; }
			_hyp_custom_name="$2"
			_hyp_name_shift=2
			;;
		--name=*)
			_hyp_custom_name="${1#--name=}"
			[ -n "${_hyp_custom_name}" ] || { _ui_err "Flag '--name=' exige o nome da instância."; return 1; }
			_hyp_name_shift=1
			;;
	esac
}

_hyp_extract_leading_flags() {
	_hyp_custom_name=""
	_hyp_custom_distro=""
	_hyp_lead_shift=0
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-n|--name)
				[ "$#" -ge 2 ] || { _ui_err "Flag '$1' exige o nome da instância."; return 1; }
				_hyp_custom_name="$2"
				_hyp_lead_shift=$((_hyp_lead_shift + 2))
				shift 2
				;;
			--name=*)
				_hyp_custom_name="${1#--name=}"
				[ -n "${_hyp_custom_name}" ] || { _ui_err "Flag '--name=' exige o nome da instância."; return 1; }
				_hyp_lead_shift=$((_hyp_lead_shift + 1))
				shift 1
				;;
			--distro)
				[ "$#" -ge 2 ] || { _ui_err "Flag '--distro' exige o nome da distribuição."; return 1; }
				_hyp_custom_distro="$2"
				_hyp_lead_shift=$((_hyp_lead_shift + 2))
				shift 2
				;;
			--distro=*)
				_hyp_custom_distro="${1#--distro=}"
				[ -n "${_hyp_custom_distro}" ] || { _ui_err "Flag '--distro=' exige o nome da distribuição."; return 1; }
				_hyp_lead_shift=$((_hyp_lead_shift + 1))
				shift 1
				;;
			*)
				break
				;;
		esac
	done
}

# ----------------------------------------------------------------
# Library: Cross-Platform Guest VM Orchestrators
# ----------------------------------------------------------------

_hyp_print_vm_help() {
	local _cmd="$1"
	local _alias="$2"
	local _guest_label="$3"
	local _extra_opts="--version <ver> | --no-verify"
	case "${_cmd}" in
		lx) _extra_opts="--distro <debian|rocky> | --version <ver> | --no-verify" ;;
		fb) _extra_opts="--fs <ufs|zfs> | --version <ver> | --no-verify" ;;
	esac
	cat <<- EOF
	Uso: ${_cmd} [-n <nome>] [subcomando] [argumentos...] (alias: ${_alias})

	Orquestrador multiplataforma da Máquina Virtual ${_guest_label} (exclusivo bare-metal):
	  • FreeBSD: Bhyve (vm-bhyve)     • Linux: KVM/QEMU (virsh)
	  • Windows: Hyper-V              • macOS: QEMU (-accel hvf)
	  • OpenBSD: vmm(4) (vmctl)       • NetBSD: QEMU (-accel nvmm)
	  • OmniOS/illumos: Bhyve (zadm)

	Subcomandos:
	  create [opções]            Baixa imagem oficial, cria VM e aplica perfil selecionado
	  bootstrap [opções]         Provisiona perfil modular na VM existente
	  destroy [--force]          Remove a VM e seu armazenamento
	  --start, -s, start, up     Inicia a VM sob demanda
	  --stop, -c, stop, down     Desliga a VM
	  --restart, -r, restart     Reinicia a VM
	  ps, -ps, --list [-a]       Lista VMs em tabela (-a inclui outros tipos)
	  --status, status, info     Exibe status detalhado do backend nativo
	  --console, console         Abre o console serial direto da VM
	  ip                         Exibe o IP resolvido da VM
	  snapshot [create|list|restore|delete] [nome]  Gerencia snapshots
	  push|pull|cp <orig> <dest> Copia arquivos (use ':' no remoto em cp)
	  forward <porta|l:r>        Abre túnel SSH para porta da VM
	  clone <novo> | resize      Clona via CoW ou redimensiona RAM/CPU/disco
	  gui | prune                Abre viewer VNC/SPICE ou limpa cache
	  ssh [...]                  Conecta via SSH ou executa comando remoto
	  --pwd, -C [cmd...]         Abre sincronizado no \$PWD do host (opt-in; padrão: \$HOME)
	  [cmd...]                   Sem argumentos abre shell; com argumentos executa
	  -n, --name <nome>          Seleciona instância (com >1 e sem -n, lista para escolher)

	Perfis (create/bootstrap):
	  --virgin | --shell | --env (padrão) | --server | --dev | --icpc | --contest
	  --setup [perfil] | --with <camadas> | --vault | --no-bootstrap
	  --gui, -g | --cli          Modo gráfico (VNC/SPICE) ou serial headless (padrão: --cli)
	  ${_extra_opts}
	  --share [dir] | --share-ro [dir] | --no-share (alias: --no-nfs)
	EOF
}

### ================================
### LINUX VM
### ================================
linux() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				_hyp_print_vm_help "lx" "linux" "Linux (Debian | Rocky Linux)"
				return 0
				;;
			-i|--info) _shell_cmd_info "lx"; return 0 ;;
		esac
	fi

	_hyp_require_bare_metal "lx" || return 1

	local _hyp_custom_name="" _hyp_custom_distro="" _hyp_lead_shift=0
	_hyp_extract_leading_flags "$@" || return 1
	[ "${_hyp_lead_shift}" -gt 0 ] && shift "${_hyp_lead_shift}"
	if [ -n "${_hyp_custom_distro}" ]; then
		case "${_hyp_custom_distro}" in
			debian|rocky) ;;
			*) _ui_err "Distro inválida: '${_hyp_custom_distro}' (use debian ou rocky)."; return 1 ;;
		esac
	fi

	local _host_os="$(_hyp_get_os)"
	local _vm_name="${_hyp_custom_name:-}"
	if [ -z "${_vm_name}" ]; then
		if [ "${_hyp_custom_distro}" = "rocky" ]; then
			_vm_name="${ROCKY_VM_NAME:-rocky}"
		else
			_vm_name="$(_hyp_default_vm_name lx)"
		fi
	fi
	local _lx_user="$(_hyp_resolve_vm_user lx "${_vm_name}")"
	if [ "${_hyp_custom_distro}" = "rocky" ] && [ "${_lx_user}" = "debian" ]; then
		_lx_user="${ROCKY_HOST_USER:-rocky}"
	fi
	local _lx_ip="$(_hyp_resolve_vm_ip lx "${_vm_name}")"
	local _action="${1:-}"

	if [ -z "${_hyp_custom_name}" ] && [ -z "${_hyp_custom_distro}" ] && [ "${_host_os}" = "freebsd" ] && command -v linux-host > "/dev/null" 2>&1; then
		case "${_action}" in
			create|init|bootstrap|destroy|rm|delete|snapshot|snap|ip|gui|vnc|clone|resize|push|pull|cp|forward|ports|prune|clean|--gui|-g|--cli|--start|-s|start|up|--stop|--close|-c|-k|stop|down|poweroff|--restart|-r|restart|reboot|--status|--list|-l|status|list|info|ps|-ps|--ps|--console|console)
				_hyp_vm_dispatch "lx" "Linux" "${_vm_name}" "${_lx_user}" "${_lx_ip}" "$@"
				;;
			ssh)
				[ "$#" -ge 1 ] && shift 1
				linux-host "$@"
				;;
			*)
				linux-host "$@"
				;;
		esac
	else
		_hyp_vm_dispatch "lx" "Linux" "${_vm_name}" "${_lx_user}" "${_lx_ip}" "$@"
	fi
}
unalias lx > "/dev/null" 2>&1 || true
lx() { linux "$@"; }

### ================================
### FREEBSD VM
### ================================
freebsd() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				_hyp_print_vm_help "fb" "freebsd" "FreeBSD"
				return 0
				;;
			-i|--info) _shell_cmd_info "fb"; return 0 ;;
		esac
	fi

	_hyp_require_bare_metal "fb" || return 1

	local _hyp_custom_name="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _vm_name="${_hyp_custom_name:-$(_hyp_default_vm_name fb)}"
	local _fb_user="$(_hyp_resolve_vm_user fb "${_vm_name}")"
	local _fb_ip="$(_hyp_resolve_vm_ip fb "${_vm_name}")"
	_hyp_vm_dispatch "fb" "FreeBSD" "${_vm_name}" "${_fb_user}" "${_fb_ip}" "$@"
}
unalias fb > "/dev/null" 2>&1 || true
fb() { freebsd "$@"; }

### ================================
### OPENBSD VM
### ================================
openbsd() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				_hyp_print_vm_help "ob" "openbsd" "OpenBSD"
				return 0
				;;
			-i|--info) _shell_cmd_info "ob"; return 0 ;;
		esac
	fi

	_hyp_require_bare_metal "ob" || return 1

	local _hyp_custom_name="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _vm_name="${_hyp_custom_name:-$(_hyp_default_vm_name ob)}"
	local _ob_user="$(_hyp_resolve_vm_user ob "${_vm_name}")"
	local _ob_ip="$(_hyp_resolve_vm_ip ob "${_vm_name}")"
	_hyp_vm_dispatch "ob" "OpenBSD" "${_vm_name}" "${_ob_user}" "${_ob_ip}" "$@"
}
unalias ob > "/dev/null" 2>&1 || true
ob() { openbsd "$@"; }

### ================================
### NETBSD VM
### ================================
netbsd() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				_hyp_print_vm_help "nb" "netbsd" "NetBSD"
				return 0
				;;
			-i|--info) _shell_cmd_info "nb"; return 0 ;;
		esac
	fi

	_hyp_require_bare_metal "nb" || return 1

	local _hyp_custom_name="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _vm_name="${_hyp_custom_name:-$(_hyp_default_vm_name nb)}"
	local _nb_user="$(_hyp_resolve_vm_user nb "${_vm_name}")"
	local _nb_ip="$(_hyp_resolve_vm_ip nb "${_vm_name}")"
	_hyp_vm_dispatch "nb" "NetBSD" "${_vm_name}" "${_nb_user}" "${_nb_ip}" "$@"
}
unalias nb > "/dev/null" 2>&1 || true
nb() { netbsd "$@"; }

### ================================
### ILLUMOS OMNIOS VM
### ================================
illumos() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				_hyp_print_vm_help "ix" "illumos" "illumos UNIX (OmniOS)"
				return 0
				;;
			-i|--info) _shell_cmd_info "ix"; return 0 ;;
		esac
	fi

	_hyp_require_bare_metal "ix" || return 1

	local _hyp_custom_name="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _vm_name="${_hyp_custom_name:-$(_hyp_default_vm_name ix)}"
	local _il_user="$(_hyp_resolve_vm_user ix "${_vm_name}")"
	local _il_ip="$(_hyp_resolve_vm_ip ix "${_vm_name}")"
	_hyp_vm_dispatch "ix" "OmniOS" "${_vm_name}" "${_il_user}" "${_il_ip}" "$@"
}
unalias ix > "/dev/null" 2>&1 || true
ix() { illumos "$@"; }

### ================================
### WINDOWS VM
### ================================
windows-vm() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				_hyp_print_vm_help "wn" "windows-vm" "Windows"
				return 0
				;;
			-i|--info) _shell_cmd_info "wn"; return 0 ;;
		esac
	fi

	_hyp_require_bare_metal "wn" || return 1

	local _hyp_custom_name="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _vm_name="${_hyp_custom_name:-$(_hyp_default_vm_name wn)}"
	local _vm_user="$(_hyp_resolve_vm_user wn "${_vm_name}")"
	local _vm_ip="$(_hyp_resolve_vm_ip wn "${_vm_name}")"
	_hyp_vm_dispatch "wn" "Windows" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@"
}
unalias wn > "/dev/null" 2>&1 || true
wn() { windows-vm "$@"; }

### ================================
### ANDROID RUNTIME / VM
### ================================
android() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				cat <<- 'EOF'
				Uso: ad [subcomando] [argumentos...] (alias: android)

				Orquestrador multi-engine de Android (exclusivo bare-metal):
				  • Linux:   waydroid (padrão) | emulator | x86
				  • Windows: emulator (padrão) | x86
				  • macOS:   emulator (padrão) | x86
				  • FreeBSD / NetBSD / illumos / OpenBSD: x86 (OpenBSD apenas --cli)

				Subcomandos:
				  create | start | stop | restart | status | console | adb | ip | destroy
				  --engine <waydroid|emulator|x86>   Seleciona engine explícita
				  --gui, -g | --cli                  Interface gráfica ou headless (padrão: --cli)
				  --name NOME | --ram 4G | --cpus 4 | --disk 32G | --iso CAMINHO | --dry-run
				EOF
				return 0
				;;
			-i|--info) _shell_cmd_info "ad"; return 0 ;;
		esac
	fi

	_hyp_require_bare_metal "ad" || return 1

	local _hyp_custom_name="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _vm_name="${_hyp_custom_name:-$(_hyp_default_vm_name ad 2> "/dev/null" || echo "${ANDROID_VM_NAME:-Android}")}"
	local _tool=""
	_tool="$(_hyp_find_setup_vm_tool "backend-android.sh" || true)"
	if [ -z "${_tool}" ]; then
		_ui_err "Backend Android 'common/vm/backend-android.sh' não encontrado no Setup."
		return 1
	fi
	local _act="${1:-status}"
	[ "$#" -ge 1 ] && shift 1 || true
	case "${_act}" in
		--start|-s|up)     _act="start" ;;
		--stop|-c|down)    _act="stop" ;;
		--restart|-r)      _act="restart" ;;
		--status|info)     _act="status" ;;
		--console)         _act="console" ;;
		--gui|-g)          _act="create"; set -- --gui "$@" ;;
		--cli)             _act="create"; set -- --cli "$@" ;;
		init)              _act="create" ;;
		rm|delete)         _act="destroy" ;;
	esac
	local _has_ad_name=0 _ad_arg=""
	[ -n "${_hyp_custom_name:-}" ] && _has_ad_name=1
	for _ad_arg in "$@"; do
		case "${_ad_arg}" in -n|--name|--name=*) _has_ad_name=1 ;; esac
	done
	if [ "${_act}" != "create" ] && [ "${_has_ad_name}" -eq 0 ]; then
		[ -n "${ZSH_VERSION:-}" ] && eval 'setopt local_options nullglob'
		local _ad_dir="${XDG_STATE_HOME:-${HOME}/.local/state}/setup" _ad_f="" _ad_cands="" _ad_b=""
		_ad_cands="$(for _ad_f in "${_ad_dir}"/android-*.env; do
			[ -f "${_ad_f}" ] || continue
			_ad_b="${_ad_f##*/android-}"
			_ad_b="${_ad_b%.env}"
			[ -n "${_ad_b}" ] && printf '%s\n' "${_ad_b}"
		done | LC_ALL=C sort)"
		if [ -n "${_ad_cands}" ]; then
			local _ad_prompt="Qual instância Android usar?"
			[ "${_act}" = "destroy" ] && _ad_prompt="Qual instância Android remover?"
			local _hyp_picked_item="" _hyp_picked_count=0 _hyp_was_picked=0
			_hyp_pick_from_list "Instâncias Android" "ad" "${_ad_prompt}" "${_ad_cands}" "${_vm_name}" || return 1
			_vm_name="${_hyp_picked_item}"
		fi
	fi
	sh "${_tool}" "${_act}" "${_vm_name}" "$@"
}
unalias ad > "/dev/null" 2>&1 || true
ad() { android "$@"; }

### ================================
### MACOS VM
### ================================
macos-vm() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				cat <<- 'EOF'
				Uso: mx [subcomando] [argumentos...] (alias: macos-vm)

				Orquestrador nativo de Máquina Virtual macOS XNU (exclusivo macOS bare-metal):
				  • Engine: Apple Virtualization.framework (IPSW oficial automático, sem --iso)

				Subcomandos:
				  create [opções]            Baixa IPSW oficial, cria VM e aplica perfil selecionado
				  bootstrap [opções]         Provisiona perfil modular na VM existente
				  destroy [--force]          Remove a VM e seu armazenamento
				  --start, -s, start, up     Inicia a VM sob demanda
				  --stop, -c, stop, down     Desliga a VM
				  --restart, -r, restart     Reinicia a VM
				  ps, -ps, --list [-a]       Lista VMs em tabela
				  --status, status, info     Exibe status detalhado
				  --console, console         Abre o console serial da VM
				  ip                         Exibe o IP resolvido da VM
				  ssh [...]                  Conecta via SSH ou executa comando remoto

				Perfis (create/bootstrap):
				  --virgin | --shell | --env (padrão) | --server | --dev | --icpc | --contest
				  --setup [perfil] | --with <camadas> | --vault | --no-bootstrap
				EOF
				return 0
				;;
			-i|--info) _shell_cmd_info "mx"; return 0 ;;
		esac
	fi

	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" != "macos" ]; then
		_ui_err "mx (macOS VM) é exclusivo do macOS (Virtualization.framework / IPSW automático; SO atual: '${_host_os}')."
		return 1
	fi

	_hyp_require_bare_metal "mx" || return 1

	local _hyp_custom_name="" _hyp_name_shift=0
	_hyp_extract_name_flag "$@" || return 1
	[ "${_hyp_name_shift}" -gt 0 ] && shift "${_hyp_name_shift}"
	local _vm_name="${_hyp_custom_name:-$(_hyp_default_vm_name mx)}"
	local _vm_user="$(_hyp_resolve_vm_user mx "${_vm_name}")"
	local _vm_ip="$(_hyp_resolve_vm_ip mx "${_vm_name}")"
	_hyp_vm_dispatch "mx" "macOS" "${_vm_name}" "${_vm_user}" "${_vm_ip}" "$@"
}
unalias mx > "/dev/null" 2>&1 || true
mx() { macos-vm "$@"; }

### ================================
### VISAO GERAL DE VMS E CONTAINERS
### ================================
unalias vms > "/dev/null" 2>&1 || true
vms() {
	case "${1:-}" in
		-h|--help|help)
			cat <<- 'EOF'
			Uso: vms [ps|--list]

			Lista em tabela unificada todas as VMs e containers do host atual.
			EOF
			return 0
			;;
		-i|--info) _shell_cmd_info "vms"; return 0 ;;
	esac
	_hyp_require_not_container "vms" || return 1
	_hyp_list_all_table
}

### ================================
### DESPACHANTE UNIFICADO DE VM
### ================================
unalias virt > "/dev/null" 2>&1 || true
virt() {
	case "${1:-}" in
		-h|--help|help)
			cat <<- 'EOF'
			Uso: virt [subcomando] [argumentos...]

			Despachante unificado da VM nativa do SO atual (bare-metal):
			  • FreeBSD -> fb       • Linux   -> lx      • OpenBSD -> ob
			  • NetBSD  -> nb       • illumos -> ix      • macOS   -> mx
			  • Windows -> wn
			EOF
			return 0
			;;
		-i|--info) _shell_cmd_info "virt"; return 0 ;;
	esac
	local _host_os="$(_hyp_get_os)"
	case "${_host_os}" in
		freebsd) freebsd "$@" ;;
		linux)   linux "$@" ;;
		openbsd) openbsd "$@" ;;
		netbsd)  netbsd "$@" ;;
		illumos) illumos "$@" ;;
		macos)   macos-vm "$@" ;;
		windows) windows-vm "$@" ;;
		*) _ui_err "Despachante virt indisponível para '${_host_os}'."; return 1 ;;
	esac
}
