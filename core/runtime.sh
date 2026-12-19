# ----------------------------------------------------------------
# Core: Universal Multi-OS Runtime & Isolation Dispatcher
# ----------------------------------------------------------------

export SHELL_RUNTIME="${SHELL_RUNTIME:-auto}"

### ================================
### RUNTIME NORMALIZATION & RESOLVE
### ================================
_runtime_get_os() {
	if [ -n "${_DETECTED_OS:-}" ]; then
		printf '%s\n' "${_DETECTED_OS}"
	elif command -v _detect_os > "/dev/null" 2>&1; then
		_detect_os
	else
		case "$(uname -s 2> "/dev/null" || echo unknown)" in
			Linux*)                     printf '%s\n' "linux" ;;
			FreeBSD*)                   printf '%s\n' "freebsd" ;;
			OpenBSD*)                   printf '%s\n' "openbsd" ;;
			NetBSD*)                    printf '%s\n' "netbsd" ;;
			Darwin*)                    printf '%s\n' "macos" ;;
			SunOS*)                     printf '%s\n' "illumos" ;;
			MINGW*|MSYS*|CYGWIN*|*_NT*) printf '%s\n' "windows" ;;
			*)                          printf '%s\n' "unknown" ;;
		esac
	fi
}

_runtime_normalize() {
	local _raw="${1:-auto}"
	_RT_NORM=""
	case "${_raw}" in
		auto|AUTO)           _RT_NORM="auto" ;;
		native|NATIVE)       _RT_NORM="native" ;;
		compat|COMPAT)       _RT_NORM="compat" ;;
		container|CONTAINER) _RT_NORM="container" ;;
		vm|VM)               _RT_NORM="vm" ;;
		*)
			local _lower=""
			_lower="$(printf '%s' "${_raw}" | tr '[:upper:]' '[:lower:]' 2> "/dev/null" || printf '%s' "${_raw}")"
			case "${_lower}" in
				auto|native|compat|container|vm) _RT_NORM="${_lower}" ;;
				*) return 1 ;;
			esac
			;;
	esac
	return 0
}

_runtime_detect_container_backend() {
	case "${1:-unknown}" in
		freebsd)
			if command -v bastille > "/dev/null" 2>&1; then
				printf '%s\n' "bastille"
			elif command -v jexec > "/dev/null" 2>&1; then
				printf '%s\n' "jexec"
			elif command -v podman > "/dev/null" 2>&1; then
				printf '%s\n' "podman"
			else
				printf '%s\n' "jail"
			fi
			;;
		linux)
			if command -v incus > "/dev/null" 2>&1; then
				printf '%s\n' "incus"
			elif command -v podman > "/dev/null" 2>&1; then
				printf '%s\n' "podman"
			elif command -v docker > "/dev/null" 2>&1; then
				printf '%s\n' "docker"
			else
				printf '%s\n' "incus"
			fi
			;;
		macos)
			if command -v container > "/dev/null" 2>&1; then
				printf '%s\n' "container"
			elif command -v podman > "/dev/null" 2>&1; then
				printf '%s\n' "podman"
			elif command -v docker > "/dev/null" 2>&1; then
				printf '%s\n' "docker"
			else
				printf '%s\n' "container"
			fi
			;;
		windows)
			if command -v wsl.exe > "/dev/null" 2>&1; then
				printf '%s\n' "wsl"
			elif command -v podman > "/dev/null" 2>&1; then
				printf '%s\n' "podman"
			elif command -v docker > "/dev/null" 2>&1; then
				printf '%s\n' "docker"
			else
				printf '%s\n' "wsl"
			fi
			;;
		illumos)
			printf '%s\n' "zone"
			;;
		*)
			printf '%s\n' "native"
			;;
	esac
}

_runtime_resolve() {
	local _req="${1:-${SHELL_RUNTIME:-auto}}"
	local _os="${2:-}"
	[ -z "${_os}" ] && _os="$(_runtime_get_os)"

	if ! _runtime_normalize "${_req}"; then
		return 1
	fi

	_RT_MODE="${_RT_NORM}"
	_RT_OS="${_os}"
	_RT_TIER="native"
	_RT_BACKEND="native"

	case "${_os}" in
		freebsd)
			case "${_RT_MODE}" in
				auto|compat) _RT_TIER="compat";    _RT_BACKEND="linuxulator" ;;
				native)      _RT_TIER="native";    _RT_BACKEND="native" ;;
				container)   _RT_TIER="container"; _RT_BACKEND="$(_runtime_detect_container_backend freebsd)" ;;
				vm)          _RT_TIER="vm";        _RT_BACKEND="bhyve" ;;
			esac
			;;
		linux)
			case "${_RT_MODE}" in
				auto|native) _RT_TIER="native";    _RT_BACKEND="native" ;;
				compat)      _RT_TIER="compat";    _RT_BACKEND="compat" ;;
				container)   _RT_TIER="container"; _RT_BACKEND="$(_runtime_detect_container_backend linux)" ;;
				vm)          _RT_TIER="vm";        _RT_BACKEND="kvm" ;;
			esac
			;;
		macos)
			case "${_RT_MODE}" in
				auto|native) _RT_TIER="native";    _RT_BACKEND="native" ;;
				compat)      _RT_TIER="compat";    _RT_BACKEND="rosetta" ;;
				container)   _RT_TIER="container"; _RT_BACKEND="$(_runtime_detect_container_backend macos)" ;;
				vm)          _RT_TIER="vm";        _RT_BACKEND="vz" ;;
			esac
			;;
		windows)
			case "${_RT_MODE}" in
				auto|native) _RT_TIER="native";    _RT_BACKEND="native" ;;
				compat)      _RT_TIER="compat";    _RT_BACKEND="msys2" ;;
				container)   _RT_TIER="container"; _RT_BACKEND="$(_runtime_detect_container_backend windows)" ;;
				vm)
					_RT_TIER="vm"
					if command -v wsl.exe > "/dev/null" 2>&1; then
						_RT_BACKEND="wsl"
					elif [ -n "${HYPERV_HOST_IP:-}" ]; then
						_RT_BACKEND="hyperv"
					else
						_RT_BACKEND="wsl"
					fi
					;;
			esac
			;;
		openbsd)
			case "${_RT_MODE}" in
				vm) _RT_TIER="vm";     _RT_BACKEND="vmm" ;;
				*)  _RT_TIER="native"; _RT_BACKEND="native" ;;
			esac
			;;
		netbsd)
			case "${_RT_MODE}" in
				compat) _RT_TIER="compat"; _RT_BACKEND="linuxulator" ;;
				vm)     _RT_TIER="vm";     _RT_BACKEND="nvmm" ;;
				*)      _RT_TIER="native"; _RT_BACKEND="native" ;;
			esac
			;;
		illumos)
			case "${_RT_MODE}" in
				auto|native) _RT_TIER="native";    _RT_BACKEND="native" ;;
				compat)      _RT_TIER="compat";    _RT_BACKEND="lx" ;;
				container)   _RT_TIER="container"; _RT_BACKEND="zone" ;;
				vm)          _RT_TIER="vm";        _RT_BACKEND="bhyve" ;;
			esac
			;;
		*)
			_RT_TIER="native"
			_RT_BACKEND="native"
			;;
	esac
	return 0
}

_runtime_msg_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$*"
	else
		printf '  FAIL %s\n' "$*" >&2
	fi
}

_runtime_msg_info() {
	if command -v _ui_info > "/dev/null" 2>&1; then
		_ui_info "$*"
	else
		printf '%s\n' "$*"
	fi
}

_runtime_msg_ok() {
	if command -v _ui_ok > "/dev/null" 2>&1; then
		_ui_ok "$*"
	else
		printf '  OK %s\n' "$*"
	fi
}

### ================================
### INTERNAL BACKEND HELPERS
### ================================
_runtime_exec_oci() {
	local _cli="$1"
	[ "$#" -ge 1 ] && shift 1
	if ! command -v "${_cli}" > "/dev/null" 2>&1; then
		_runtime_msg_err "${_cli} não encontrado para executar container sob demanda."
		return 1
	fi
	local _ct="${RUNTIME_CONTAINER_NAME:-dev}"
	local _img="${RUNTIME_CONTAINER_IMAGE:-debian:stable}"
	local _running=""
	_running="$("${_cli}" container inspect -f '{{.State.Running}}' "${_ct}" 2> "/dev/null" || true)"
	if [ "${_running}" = "true" ]; then
		if [ -t 0 ] && [ -t 1 ]; then
			"${_cli}" exec -it "${_ct}" "$@"
		else
			"${_cli}" exec -i "${_ct}" "$@"
		fi
		return $?
	fi
	if [ -t 0 ] && [ -t 1 ]; then
		"${_cli}" run --rm -it -v "${PWD}:/work" -w "/work" "${_img}" "$@"
	else
		"${_cli}" run --rm -i -v "${PWD}:/work" -w "/work" "${_img}" "$@"
	fi
	return $?
}

_runtime_exec_podman() {
	_runtime_exec_oci "podman" "$@"
}

_runtime_exec_docker() {
	_runtime_exec_oci "docker" "$@"
}

_runtime_exec_apple_container() {
	if ! command -v container > "/dev/null" 2>&1; then
		_runtime_msg_err "Apple 'container' CLI não encontrado."
		return 1
	fi
	local _ct="${RUNTIME_CONTAINER_NAME:-dev}"
	local _img="${RUNTIME_CONTAINER_IMAGE:-debian:stable}"
	if container inspect "${_ct}" > "/dev/null" 2>&1; then
		if [ -t 0 ] && [ -t 1 ]; then
			container exec -it "${_ct}" "$@"
		else
			container exec -i "${_ct}" "$@"
		fi
		return $?
	fi
	if [ -t 0 ] && [ -t 1 ]; then
		container run --rm -it --mount "type=bind,src=${PWD},dst=/work" -w "/work" "${_img}" "$@"
	else
		container run --rm -i --mount "type=bind,src=${PWD},dst=/work" -w "/work" "${_img}" "$@"
	fi
	return $?
}

_runtime_exec_wsl() {
	if ! command -v wsl.exe > "/dev/null" 2>&1; then
		_runtime_msg_err "wsl.exe não encontrado para backend WSL."
		return 1
	fi
	local _win_pwd="${PWD}"
	if command -v cygpath > "/dev/null" 2>&1; then
		_win_pwd="$(cygpath -w "${PWD}" 2> "/dev/null" || printf '%s' "${PWD}")"
	fi
	wsl.exe --cd "${_win_pwd}" -- "$@"
}

_runtime_exec_container() {
	local _os="${_RT_OS:-$(_runtime_get_os)}"
	case "${_os}" in
		freebsd)
			if command -v bastille > "/dev/null" 2>&1 && command -v freebsd-container > "/dev/null" 2>&1; then
				freebsd-container "$@"
			elif command -v jexec > "/dev/null" 2>&1; then
				_as_root jexec "${FREEBSD_JAIL_NAME:-freebsd}" "$@"
			elif command -v podman > "/dev/null" 2>&1; then
				_runtime_exec_podman "$@"
			else
				_runtime_msg_err "Nenhum runtime de container (bastille, jexec ou podman) encontrado no FreeBSD."
				return 1
			fi
			;;
		linux)
			if command -v incus > "/dev/null" 2>&1 && command -v linux-container > "/dev/null" 2>&1; then
				linux-container "$@"
			elif command -v podman > "/dev/null" 2>&1; then
				_runtime_exec_podman "$@"
			elif command -v docker > "/dev/null" 2>&1; then
				_runtime_exec_docker "$@"
			else
				_runtime_msg_err "Nenhum runtime de container (incus, podman ou docker) encontrado no Linux."
				return 1
			fi
			;;
		macos)
			if command -v container > "/dev/null" 2>&1; then
				_runtime_exec_apple_container "$@"
			elif command -v podman > "/dev/null" 2>&1; then
				_runtime_exec_podman "$@"
			elif command -v docker > "/dev/null" 2>&1; then
				_runtime_exec_docker "$@"
			else
				_runtime_msg_err "Nenhum runtime de container (container, podman ou docker) encontrado no macOS."
				return 1
			fi
			;;
		windows)
			if command -v wsl.exe > "/dev/null" 2>&1; then
				_runtime_exec_wsl "$@"
			elif command -v podman > "/dev/null" 2>&1; then
				_runtime_exec_podman "$@"
			elif command -v docker > "/dev/null" 2>&1; then
				_runtime_exec_docker "$@"
			else
				_runtime_msg_err "Nenhum runtime de container (wsl.exe, podman ou docker) encontrado no Windows."
				return 1
			fi
			;;
		illumos)
			if command -v zlogin > "/dev/null" 2>&1; then
				_as_root zlogin "${ILLUMOS_ZONE_NAME:-omnios}" "$@"
			else
				_runtime_msg_err "Utilitário 'zlogin' não encontrado para Zona illumos."
				return 1
			fi
			;;
		openbsd|netbsd)
			command "$@"
			;;
		*)
			_runtime_msg_err "Runtime container indisponível na plataforma '${_os}'."
			return 1
			;;
	esac
}

_runtime_bhyve_ip() {
	if [ -n "${BHYVE_LINUX_IP:-${LINUX_HOST_IP:-}}" ]; then
		printf '%s
' "${BHYVE_LINUX_IP:-${LINUX_HOST_IP}}"
		return 0
	fi
	local _sdir="${XDG_STATE_HOME:-${HOME}/.local/state}/shell/vms" _sf="" _gid="" _sip=""
	if [ -d "${_sdir}" ]; then
		for _sf in "${_sdir}"/*.env; do
			[ -f "${_sf}" ] || continue
			_gid="$(awk -F= '$1 == "VM_GUEST_ID" { print $2; exit }' "${_sf}" 2> "/dev/null" || true)"
			if [ "${_gid}" = "lx" ]; then
				_sip="$(awk -F= '$1 == "VM_IP" { print $2; exit }' "${_sf}" 2> "/dev/null" || true)"
				if [ -n "${_sip}" ]; then
					printf '%s
' "${_sip}"
					return 0
				fi
			fi
		done
	fi
	return 1
}

_runtime_exec_bhyve() {
	local _bip=""
	if [ "${_RT_OS:-$(_runtime_get_os)}" = "freebsd" ] && command -v linux-host > "/dev/null" 2>&1; then
		linux-host "$@"
	elif [ "${_RT_OS:-$(_runtime_get_os)}" = "freebsd" ] && command -v linux > "/dev/null" 2>&1; then
		linux "$@"
	elif _bip="$(_runtime_bhyve_ip)" && [ -n "${_bip}" ] && { command -v _hyp_ssh_connect > "/dev/null" 2>&1 || { command -v _shell_load_hypervisor > "/dev/null" 2>&1 && _shell_load_hypervisor && command -v _hyp_ssh_connect > "/dev/null" 2>&1; }; }; then
		_hyp_ssh_connect "${BHYVE_LINUX_USER:-${LINUX_HOST_USER:-${USER:-debian}}}" "${_bip}" "$@"
	else
		_runtime_msg_err "Backend Bhyve indisponível (crie a VM via 'lx' ou defina BHYVE_LINUX_IP)."
		return 1
	fi
}

_runtime_exec_kvm() {
	command -v _hyp_kvm_dispatch > "/dev/null" 2>&1 || { command -v _shell_load_hypervisor > "/dev/null" 2>&1 && _shell_load_hypervisor; } || true
	if command -v _hyp_kvm_dispatch > "/dev/null" 2>&1 && command -v virsh > "/dev/null" 2>&1; then
		_hyp_kvm_dispatch "lx" "Linux" "${RUNTIME_VM_NAME:-${LINUX_VM_NAME:-debian}}" "${LINUX_HOST_USER:-${USER:-debian}}" "${LINUX_HOST_IP:-}" "$@"
	elif [ -n "${LINUX_HOST_IP:-}" ] && command -v _hyp_ssh_connect > "/dev/null" 2>&1; then
		_hyp_ssh_connect "${LINUX_HOST_USER:-${USER:-debian}}" "${LINUX_HOST_IP}" "$@"
	else
		_runtime_msg_err "Backend KVM indisponível (instale virsh/libvirt ou defina LINUX_HOST_IP)."
		return 1
	fi
}

_runtime_exec_vz() {
	if command -v orb > "/dev/null" 2>&1; then
		orb -m "${MACOS_VM_NAME:-default}" "$@"
	elif command -v limactl > "/dev/null" 2>&1; then
		limactl shell "${MACOS_VM_NAME:-default}" -- "$@"
	elif command -v colima > "/dev/null" 2>&1; then
		colima ssh -- "$@"
	else
		_runtime_msg_err "Nenhum runtime Apple Virtualization (orb, limactl ou colima) encontrado."
		return 1
	fi
}

_runtime_exec_vm() {
	if command -v _is_bare_metal > "/dev/null" 2>&1 && ! _is_bare_metal; then
		_runtime_msg_err "Execução em VM bloqueada: ambiente '$(_detect_virt_env)' detectado (requer host bare-metal)."
		return 1
	fi
	local _os="${_RT_OS:-$(_runtime_get_os)}"
	case "${_os}" in
		freebsd|illumos) _runtime_exec_bhyve "$@" ;;
		linux)           _runtime_exec_kvm "$@" ;;
		macos)           _runtime_exec_vz "$@" ;;
		windows)
			if command -v wsl.exe > "/dev/null" 2>&1; then
				_runtime_exec_wsl "$@"
			elif [ -n "${HYPERV_HOST_IP:-${LINUX_HOST_IP:-}}" ] && { command -v _hyp_ssh_connect > "/dev/null" 2>&1 || { command -v _shell_load_hypervisor > "/dev/null" 2>&1 && _shell_load_hypervisor && command -v _hyp_ssh_connect > "/dev/null" 2>&1; }; }; then
				_hyp_ssh_connect "${HYPERV_HOST_USER:-${LINUX_HOST_USER:-${USER:-debian}}}" "${HYPERV_HOST_IP:-${LINUX_HOST_IP}}" "$@"
			else
				_runtime_msg_err "Nenhum backend VM (wsl.exe ou HYPERV_HOST_IP) disponível no Windows."
				return 1
			fi
			;;
		openbsd|netbsd)
			command -v _hyp_ssh_connect > "/dev/null" 2>&1 || { command -v _shell_load_hypervisor > "/dev/null" 2>&1 && _shell_load_hypervisor; } || true
			if [ -n "${VM_HOST_IP:-${LINUX_HOST_IP:-}}" ] && command -v _hyp_ssh_connect > "/dev/null" 2>&1; then
				_hyp_ssh_connect "${LINUX_HOST_USER:-${USER:-debian}}" "${VM_HOST_IP:-${LINUX_HOST_IP}}" "$@"
			else
				_runtime_msg_err "Backend VM (${_RT_BACKEND:-vm}) sem IP configurado (defina VM_HOST_IP / LINUX_HOST_IP)."
				return 1
			fi
			;;
		*)
			_runtime_msg_err "Backend VM indisponível na plataforma '${_os}'."
			return 1
			;;
	esac
}

### ================================
### UNIVERSAL RUNTIME DISPATCHER
### ================================
unalias runtime-exec rt > "/dev/null" 2>&1 || true

runtime-exec() {
	local _override=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-m|--mode)
				if [ "$#" -lt 2 ]; then
					_runtime_msg_err "Opção '$1' exige um modo: auto, native, compat, container ou vm."
					return 1
				fi
				_override="$2"
				[ "$#" -ge 2 ] && shift 2
				;;
			-m=*|--mode=*)
				_override="${1#*=}"
				[ "$#" -ge 1 ] && shift 1
				;;
			--)
				[ "$#" -ge 1 ] && shift 1
				break
				;;
			-h|--help)
				cat <<- 'EOF'
					Uso: runtime-exec [-m <auto|native|compat|container|vm>] [--] <comando> [argumentos...] (alias: rt)

					Executa qualquer comando na camada definida por SHELL_RUNTIME ou -m/--mode com fallback em cascata por SO.
				EOF
				return 0
				;;
			-*)
				_runtime_msg_err "Opção desconhecida para runtime-exec: $1"
				return 1
				;;
			*)
				break
				;;
		esac
	done

	if [ "$#" -eq 0 ]; then
		_runtime_msg_err "Uso: runtime-exec [-m <auto|native|compat|container|vm>] <comando> [argumentos...]"
		return 1
	fi

	if ! _runtime_resolve "${_override:-${SHELL_RUNTIME:-auto}}"; then
		_runtime_msg_err "Modo de runtime inválido '${_override:-${SHELL_RUNTIME:-auto}}'. Use 'auto', 'native', 'compat', 'container' ou 'vm'."
		return 1
	fi

	case "${_RT_TIER}" in
		native)
			command "$@"
			;;
		compat)
			case "${_RT_OS}" in
				freebsd|netbsd)
					if command -v linux-compat > "/dev/null" 2>&1; then
						linux-compat "$@"
					else
						command "$@"
					fi
					;;
				linux)
					case "${1:-}" in
						*.exe|*.EXE)
							if command -v wine > "/dev/null" 2>&1; then
								wine "$@"
							else
								_runtime_msg_err "Wine não encontrado para executar binário Windows '${1}'."
								return 1
							fi
							;;
						*)
							command "$@"
							;;
					esac
					;;
				macos)
					if command -v arch > "/dev/null" 2>&1; then
						arch -x86_64 "$@"
					else
						_runtime_msg_err "Utilitário 'arch' (Rosetta 2) não encontrado."
						return 1
					fi
					;;
				illumos)
					if [ -n "${ILLUMOS_LX_ZONE:-}" ] && command -v zlogin > "/dev/null" 2>&1; then
						_as_root zlogin "${ILLUMOS_LX_ZONE}" "$@"
					else
						command "$@"
					fi
					;;
				*)
					command "$@"
					;;
			esac
			;;
		container)
			_runtime_exec_container "$@"
			;;
		vm)
			_runtime_exec_vm "$@"
			;;
		*)
			command "$@"
			;;
	esac
}

alias rt="runtime-exec"

### ================================
### INTERACTIVE RUNTIME CONTROL
### ================================
unalias runtime > "/dev/null" 2>&1 || true

_runtime_cascade_summary() {
	case "$1" in
		freebsd) printf '%s\n' "auto/compat=linuxulator | container=bastille>jexec>podman | vm=bhyve" ;;
		linux)   printf '%s\n' "auto=native | compat=wine | container=incus>podman>docker | vm=kvm" ;;
		macos)   printf '%s\n' "auto=native | compat=rosetta | container=container>podman>docker | vm=vz(orb>limactl>colima)" ;;
		windows) printf '%s\n' "auto=native | compat=msys2 | container=wsl>podman>docker | vm=wsl>hyperv" ;;
		openbsd) printf '%s\n' "auto=native | vm=vmm" ;;
		netbsd)  printf '%s\n' "auto=native | compat=linuxulator | vm=nvmm" ;;
		illumos) printf '%s\n' "auto=native | compat=lx | container=zone | vm=bhyve" ;;
		*)       printf '%s\n' "auto | native | compat | container | vm" ;;
	esac
}

_runtime_agy_target_label() {
	case "${_RT_TIER}" in
		compat)
			case "${_RT_OS}" in
				freebsd)
					if _agy_has_local_bin && command -v agy-compat > "/dev/null" 2>&1; then
						printf '%s\n' "agy-compat (linuxulator)"
					elif [ "${_RT_MODE}" = "auto" ] && command -v agy-bhyve > "/dev/null" 2>&1 && _runtime_bhyve_ip > "/dev/null" 2>&1; then
						printf '%s\n' "agy-bhyve (fallback bhyve)"
					else
						printf '%s\n' "agy-native"
					fi
					;;
				macos)   printf '%s\n' "runtime-exec -m compat agy (rosetta)" ;;
				illumos) printf '%s\n' "runtime-exec -m compat agy (lx)" ;;
				*)       printf '%s\n' "agy-native (${_RT_BACKEND})" ;;
			esac
			;;
		container)
			case "${_RT_OS}" in
				openbsd|netbsd) printf '%s\n' "agy-native" ;;
				*)              printf '%s\n' "agy-container (${_RT_BACKEND})" ;;
			esac
			;;
		vm)
			if command -v _is_bare_metal > "/dev/null" 2>&1 && ! _is_bare_metal; then
				_runtime_msg_err "Despacho VM bloqueado: ambiente '$(_detect_virt_env)' detectado (requer host bare-metal)."
				return 1
			fi
			case "${_RT_OS}" in
				freebsd)        printf '%s\n' "agy-bhyve (agy-lx)" ;;
				linux)          printf '%s\n' "agy-kvm" ;;
				macos)          printf '%s\n' "agy-vz" ;;
				windows)
					if [ "${_RT_BACKEND}" = "hyperv" ]; then
						printf '%s\n' "runtime-exec -m vm agy (hyperv)"
					else
						printf '%s\n' "agy-wsl"
					fi
					;;
				*)              printf '%s\n' "runtime-exec -m vm agy (${_RT_BACKEND})" ;;
			esac
			;;
		*)
			printf '%s\n' "agy-native"
			;;
	esac
}

runtime() {
	local _sub="${1:-status}"
	case "${_sub}" in
		-h|--help|help)
			cat <<- 'EOF'
				Uso: runtime [auto|native|compat|container|vm|status|exec <cmd>...]

				Modos válidos de SHELL_RUNTIME:
				  auto       Padrão inteligente por SO (compat no FreeBSD, native nos demais)
				  native     Execução direta no host sem wrappers ou virtualização
				  compat     Camada de compatibilidade ABI (linuxulator, rosetta, msys2, lx, wine)
				  container  Isolamento por container com fallback automático em cascata
				  vm         Execução em VM nativa do SO (bhyve, kvm, vz, wsl>hyperv, vmm, nvmm)

				Subcomandos:
				  status            Exibe o modo ativo, backend detectado na cascata e despacho do agy
				  exec <cmd...>     Executa comando via runtime-exec respeitando SHELL_RUNTIME
			EOF
			return 0
			;;
		exec)
			[ "$#" -ge 1 ] && shift 1
			runtime-exec "$@"
			return $?
			;;
		status)
			_runtime_resolve "${SHELL_RUNTIME:-auto}"
			_runtime_msg_info "Runtime configurado: ${SHELL_RUNTIME:-auto}"
			_runtime_msg_info "Sistema operacional: ${_RT_OS}"
			_runtime_msg_info "Modo resolvido:      ${_RT_TIER} (${_RT_BACKEND})"
			_runtime_msg_info "Despacho agy():      $(_runtime_agy_target_label)"
			_runtime_msg_info "Cascatas (${_RT_OS}): $(_runtime_cascade_summary "${_RT_OS}")"
			_runtime_msg_info "Modos válidos:       auto, native, compat, container, vm"
			return 0
			;;
	esac

	if ! _runtime_resolve "${_sub}"; then
		_runtime_msg_err "Modo de runtime inválido '${_sub}'. Use 'auto', 'native', 'compat', 'container' ou 'vm'."
		return 1
	fi

	if [ "${_RT_TIER}" = "vm" ] && command -v _is_bare_metal > "/dev/null" 2>&1 && ! _is_bare_metal; then
		_runtime_msg_err "Modo 'vm' bloqueado: ambiente '$(_detect_virt_env)' detectado (requer host bare-metal)."
		return 1
	fi

	export SHELL_RUNTIME="${_RT_NORM}"
	if [ "${2:-}" != "--silent" ]; then
		_runtime_msg_ok "SHELL_RUNTIME alternado para '${SHELL_RUNTIME}' -> ${_RT_TIER} (${_RT_BACKEND}) | agy: $(_runtime_agy_target_label)"
	fi
	return 0
}

### ================================
### UNIVERSAL AGY DISPATCHER
### ================================
_agy_has_local_bin() {
	if command -v _has_bin > "/dev/null" 2>&1 && _has_bin "agy"; then
		return 0
	fi
	if [ -x "/usr/local/bin/agy" ] || [ -x "${HOME}/.gemini/antigravity-cli/bin/agy" ] || [ -x "${HOME}/.local/bin/agy" ]; then
		return 0
	fi
	return 1
}

unalias agy agy-native agy-container agy-ct agy-kvm agy-vz agy-wsl > "/dev/null" 2>&1 || true

agy-native() {
	if [ -t 1 ] && command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty; then
		COLORTERM="" TERM="${TERM:-linux}" command agy "$@"
	else
		command agy "$@"
	fi
}

agy-container() {
	_runtime_exec_container agy "$@"
}

agy-kvm() {
	_runtime_exec_kvm agy "$@"
}

agy-vz() {
	_runtime_exec_vz agy "$@"
}

agy-wsl() {
	_runtime_exec_wsl agy "$@"
}

alias agy-ct="agy-container"

eval 'agy() {
	_runtime_resolve "${SHELL_RUNTIME:-auto}"
	case "${_RT_TIER}" in
		compat)
			case "${_RT_OS}" in
				freebsd)
					if _agy_has_local_bin && command -v agy-compat > "/dev/null" 2>&1; then
						agy-compat "$@"
						return $?
					fi
					if [ "${_RT_MODE}" = "auto" ] && command -v agy-bhyve > "/dev/null" 2>&1 && _runtime_bhyve_ip > "/dev/null" 2>&1; then
						agy-bhyve "$@"
						return $?
					fi
					agy-native "$@"
					;;
				macos|illumos)
					runtime-exec -m compat -- agy "$@"
					;;
				*)
					agy-native "$@"
					;;
			esac
			;;
		container)
			agy-container "$@"
			;;
		vm)
			if command -v _is_bare_metal > "/dev/null" 2>&1 && ! _is_bare_metal; then
				_runtime_msg_err "Despacho VM bloqueado: ambiente '\''$(_detect_virt_env)'\'' detectado (requer host bare-metal)."
				return 1
			fi
			case "${_RT_OS}" in
				freebsd)
					if command -v agy-bhyve > "/dev/null" 2>&1; then
						agy-bhyve "$@"
					else
						_runtime_exec_bhyve agy "$@"
					fi
					;;
				*)
					_runtime_exec_vm agy "$@"
					;;
			esac
			;;
		*)
			agy-native "$@"
			;;
	esac
}'

alias a="agy"
alias aa="agy --dangerously-skip-permissions"
alias agy-continue="agy -c" agyc="agy -c"
alias agy-return="agy -c" agyr="agy -c"
alias agy-auto="agy --dangerously-skip-permissions" agy-danger="agy --dangerously-skip-permissions"
alias agya="agy --dangerously-skip-permissions" agyd="agy --dangerously-skip-permissions"
alias agy-continue-auto="agy -c --dangerously-skip-permissions"
alias agy-continue-danger="agy -c --dangerously-skip-permissions"
alias agy-return-auto="agy -c --dangerously-skip-permissions"
alias agy-return-danger="agy -c --dangerously-skip-permissions"
alias agyca="agy -c --dangerously-skip-permissions" agycd="agy -c --dangerously-skip-permissions"
alias agyra="agy -c --dangerously-skip-permissions" agyrd="agy -c --dangerously-skip-permissions"
