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
		auto|default|AUTO|DEFAULT)         _RT_NORM="auto" ;;
		native|NATIVE)                     _RT_NORM="native" ;;
		compat|COMPAT)                     _RT_NORM="compat" ;;
		container|CONTAINER)               _RT_NORM="container" ;;
		vm|VM)                             _RT_NORM="vm" ;;
		linuxulator|LINUXULATOR)           _RT_NORM="linuxulator" ;;
		jail|JAIL|jails|JAILS|bastille|BASTILLE) _RT_NORM="jail" ;;
		bhyve|BHYVE)                       _RT_NORM="bhyve" ;;
		incus|INCUS|lxc|LXC)               _RT_NORM="incus" ;;
		podman|PODMAN)                     _RT_NORM="podman" ;;
		kvm|KVM|qemu|QEMU)                 _RT_NORM="kvm" ;;
		vz|VZ|hvf|HVF|lima|LIMA|orb|ORB|orbstack|ORBSTACK|colima|COLIMA) _RT_NORM="vz" ;;
		rosetta|ROSETTA)                   _RT_NORM="rosetta" ;;
		msys2|MSYS2|msys|MSYS)             _RT_NORM="msys2" ;;
		wsl|WSL|wsl2|WSL2)                 _RT_NORM="wsl" ;;
		hyperv|HYPERV|hyper-v|HYPER-V)     _RT_NORM="hyperv" ;;
		vmm|VMM)                           _RT_NORM="vmm" ;;
		nvmm|NVMM)                         _RT_NORM="nvmm" ;;
		zone|ZONE|zones|ZONES)             _RT_NORM="zone" ;;
		*)
			local _lower=""
			_lower="$(printf '%s' "${_raw}" | tr '[:upper:]' '[:lower:]' 2> "/dev/null" || printf '%s' "${_raw}")"
			case "${_lower}" in
				auto|default)           _RT_NORM="auto" ;;
				native)                 _RT_NORM="native" ;;
				compat)                 _RT_NORM="compat" ;;
				container)              _RT_NORM="container" ;;
				vm)                     _RT_NORM="vm" ;;
				linuxulator)            _RT_NORM="linuxulator" ;;
				jail|jails|bastille)    _RT_NORM="jail" ;;
				bhyve)                  _RT_NORM="bhyve" ;;
				incus|lxc)              _RT_NORM="incus" ;;
				podman)                 _RT_NORM="podman" ;;
				kvm|qemu)               _RT_NORM="kvm" ;;
				vz|hvf|lima|orb|orbstack|colima) _RT_NORM="vz" ;;
				rosetta)                _RT_NORM="rosetta" ;;
				msys2|msys)             _RT_NORM="msys2" ;;
				wsl|wsl2)               _RT_NORM="wsl" ;;
				hyperv|hyper-v)         _RT_NORM="hyperv" ;;
				vmm)                    _RT_NORM="vmm" ;;
				nvmm)                   _RT_NORM="nvmm" ;;
				zone|zones)             _RT_NORM="zone" ;;
				*) return 1 ;;
			esac
			;;
	esac
	return 0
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
				auto)                                             _RT_TIER="compat";    _RT_BACKEND="linuxulator" ;;
				native)                                           _RT_TIER="native";    _RT_BACKEND="native" ;;
				compat|linuxulator|rosetta|msys2)                 _RT_TIER="compat";    _RT_BACKEND="linuxulator" ;;
				container|jail|incus|podman|zone)                 _RT_TIER="container"; _RT_BACKEND="jail" ;;
				vm|bhyve|kvm|vz|wsl|hyperv|vmm|nvmm)              _RT_TIER="vm";        _RT_BACKEND="bhyve" ;;
			esac
			;;
		linux)
			case "${_RT_MODE}" in
				auto|native)                                      _RT_TIER="native";    _RT_BACKEND="native" ;;
				compat|linuxulator|msys2|rosetta)                 _RT_TIER="compat";    _RT_BACKEND="compat" ;;
				podman)                                           _RT_TIER="container"; _RT_BACKEND="podman" ;;
				container|incus|jail|zone)                        _RT_TIER="container"; _RT_BACKEND="incus" ;;
				vm|kvm|bhyve|vz|wsl|hyperv|vmm|nvmm)              _RT_TIER="vm";        _RT_BACKEND="kvm" ;;
			esac
			;;
		macos)
			case "${_RT_MODE}" in
				auto|native)                                      _RT_TIER="native";    _RT_BACKEND="native" ;;
				compat|rosetta|linuxulator|msys2)                 _RT_TIER="compat";    _RT_BACKEND="rosetta" ;;
				container|podman|incus|jail|zone)                 _RT_TIER="container"; _RT_BACKEND="container" ;;
				vm|vz|bhyve|kvm|wsl|hyperv|vmm|nvmm)              _RT_TIER="vm";        _RT_BACKEND="vz" ;;
			esac
			;;
		windows)
			case "${_RT_MODE}" in
				auto|native)                                      _RT_TIER="native";    _RT_BACKEND="native" ;;
				compat|msys2|linuxulator|rosetta)                 _RT_TIER="compat";    _RT_BACKEND="msys2" ;;
				hyperv)                                           _RT_TIER="vm";        _RT_BACKEND="hyperv" ;;
				container|vm|wsl|bhyve|kvm|vz|vmm|nvmm|incus|podman|jail|zone) _RT_TIER="vm"; _RT_BACKEND="wsl" ;;
			esac
			;;
		openbsd)
			case "${_RT_MODE}" in
				auto|native|compat|container|linuxulator|msys2|rosetta|jail|incus|podman|zone)
					_RT_TIER="native"; _RT_BACKEND="native"
					;;
				vm|vmm|bhyve|kvm|vz|wsl|hyperv|nvmm)              _RT_TIER="vm";        _RT_BACKEND="vmm" ;;
			esac
			;;
		netbsd)
			case "${_RT_MODE}" in
				auto|native|container|jail|incus|podman|zone)     _RT_TIER="native";    _RT_BACKEND="native" ;;
				compat|linuxulator|msys2|rosetta)                 _RT_TIER="compat";    _RT_BACKEND="linuxulator" ;;
				vm|nvmm|bhyve|kvm|vz|wsl|hyperv|vmm)              _RT_TIER="vm";        _RT_BACKEND="nvmm" ;;
			esac
			;;
		illumos)
			case "${_RT_MODE}" in
				auto|native)                                      _RT_TIER="native";    _RT_BACKEND="native" ;;
				compat|linuxulator|msys2|rosetta)                 _RT_TIER="compat";    _RT_BACKEND="lx" ;;
				container|zone|jail|incus|podman)                 _RT_TIER="container"; _RT_BACKEND="zone" ;;
				vm|bhyve|kvm|vz|wsl|hyperv|vmm|nvmm)              _RT_TIER="vm";        _RT_BACKEND="bhyve" ;;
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

_runtime_podman_exec() {
	if ! command -v podman > "/dev/null" 2>&1; then
		_runtime_msg_err "Podman não encontrado para executar container sob demanda."
		return 1
	fi
	local _ct="${RUNTIME_CONTAINER_NAME:-dev}"
	local _img="${RUNTIME_CONTAINER_IMAGE:-debian:stable}"
	local _running=""
	_running="$(podman container inspect -f '{{.State.Running}}' "${_ct}" 2> "/dev/null" || true)"
	if [ "${_running}" = "true" ]; then
		if [ -t 0 ] && [ -t 1 ]; then
			podman exec -it "${_ct}" "$@"
		else
			podman exec -i "${_ct}" "$@"
		fi
		return $?
	fi
	if [ -t 0 ] && [ -t 1 ]; then
		podman run --rm -it -v "${PWD}:/work" -w "/work" "${_img}" "$@"
	else
		podman run --rm -i -v "${PWD}:/work" -w "/work" "${_img}" "$@"
	fi
	return $?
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
					_runtime_msg_err "Opção '$1' exige um modo de runtime."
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
					Uso: runtime-exec [-m <modo>] [--] <comando> [argumentos...] (alias: rt)

					Executa qualquer comando no backend configurado por SHELL_RUNTIME ou por -m/--mode.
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
		_runtime_msg_err "Uso: runtime-exec [-m <modo>] <comando> [argumentos...]"
		return 1
	fi

	if ! _runtime_resolve "${_override:-${SHELL_RUNTIME:-auto}}"; then
		_runtime_msg_err "Modo de runtime inválido: '${_override:-${SHELL_RUNTIME:-auto}}'."
		return 1
	fi

	case "${_RT_BACKEND}" in
		native|msys2)
			command "$@"
			;;
		linuxulator)
			if command -v linux-compat > "/dev/null" 2>&1; then
				linux-compat "$@"
			else
				command "$@"
			fi
			;;
		compat)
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
		bhyve)
			if [ "${_RT_OS}" = "freebsd" ] && command -v linux-host > "/dev/null" 2>&1; then
				linux-host "$@"
			elif [ "${_RT_OS}" = "freebsd" ] && command -v linux > "/dev/null" 2>&1; then
				linux "$@"
			elif [ -n "${BHYVE_LINUX_IP:-${LINUX_HOST_IP:-}}" ] && command -v _hyp_ssh_connect > "/dev/null" 2>&1; then
				_hyp_ssh_connect "${BHYVE_LINUX_USER:-${LINUX_HOST_USER:-${USER:-debian}}}" "${BHYVE_LINUX_IP:-${LINUX_HOST_IP}}" "$@"
			else
				_runtime_msg_err "Backend bhyve indisponível (defina BHYVE_LINUX_IP / LINUX_HOST_IP)."
				return 1
			fi
			;;
		jail)
			if command -v freebsd > "/dev/null" 2>&1 && command -v bastille > "/dev/null" 2>&1; then
				freebsd "$@"
			else
				_runtime_msg_err "BastilleBSD ou função 'freebsd' indisponível para backend jail."
				return 1
			fi
			;;
		incus)
			if command -v incus > "/dev/null" 2>&1 && command -v linux > "/dev/null" 2>&1; then
				linux "$@"
			elif command -v podman > "/dev/null" 2>&1; then
				_runtime_podman_exec "$@"
			else
				_runtime_msg_err "Nenhum runtime de container (incus ou podman) encontrado."
				return 1
			fi
			;;
		podman)
			_runtime_podman_exec "$@"
			;;
		kvm)
			if command -v _hyp_kvm_dispatch > "/dev/null" 2>&1; then
				_hyp_kvm_dispatch "Linux" "${RUNTIME_VM_NAME:-${LINUX_VM_NAME:-debian}}" "${LINUX_HOST_USER:-${USER:-debian}}" "${LINUX_HOST_IP:-}" "$@"
			else
				_runtime_msg_err "Dispatcher KVM indisponível neste shell."
				return 1
			fi
			;;
		vz)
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
			;;
		rosetta)
			if command -v arch > "/dev/null" 2>&1; then
				arch -x86_64 "$@"
			else
				_runtime_msg_err "Utilitário 'arch' (Rosetta 2) não encontrado."
				return 1
			fi
			;;
		container)
			if command -v container > "/dev/null" 2>&1; then
				local _mct="${RUNTIME_CONTAINER_NAME:-dev}"
				local _mimg="${RUNTIME_CONTAINER_IMAGE:-debian:stable}"
				if container inspect "${_mct}" > "/dev/null" 2>&1; then
					container exec -it "${_mct}" "$@"
				else
					container run --rm -it --mount "type=bind,src=${PWD},dst=/work" -w "/work" "${_mimg}" "$@"
				fi
			elif command -v podman > "/dev/null" 2>&1; then
				_runtime_podman_exec "$@"
			elif command -v docker > "/dev/null" 2>&1; then
				local _dct="${RUNTIME_CONTAINER_NAME:-dev}"
				local _dimg="${RUNTIME_CONTAINER_IMAGE:-debian:stable}"
				local _drun=""
				_drun="$(docker container inspect -f '{{.State.Running}}' "${_dct}" 2> "/dev/null" || true)"
				if [ "${_drun}" = "true" ]; then
					docker exec -i "${_dct}" "$@"
				else
					docker run --rm -i -v "${PWD}:/work" -w "/work" "${_dimg}" "$@"
				fi
			else
				_runtime_msg_err "Nenhum runtime de container (container, podman ou docker) encontrado."
				return 1
			fi
			;;
		wsl)
			if command -v wsl.exe > "/dev/null" 2>&1; then
				local _win_pwd="${PWD}"
				if command -v cygpath > "/dev/null" 2>&1; then
					_win_pwd="$(cygpath -w "${PWD}" 2> "/dev/null" || printf '%s' "${PWD}")"
				fi
				wsl.exe --cd "${_win_pwd}" -- "$@"
			else
				_runtime_msg_err "wsl.exe não encontrado para backend WSL."
				return 1
			fi
			;;
		lx)
			if [ -n "${ILLUMOS_LX_ZONE:-}" ] && command -v zlogin > "/dev/null" 2>&1; then
				_as_root zlogin "${ILLUMOS_LX_ZONE}" "$@"
			else
				command "$@"
			fi
			;;
		zone)
			if command -v zlogin > "/dev/null" 2>&1; then
				_as_root zlogin "${ILLUMOS_ZONE_NAME:-work}" "$@"
			else
				_runtime_msg_err "Utilitário 'zlogin' não encontrado para backend illumos zone."
				return 1
			fi
			;;
		hyperv|vmm|nvmm)
			local _vm_ip="" _vm_user=""
			case "${_RT_BACKEND}" in
				hyperv) _vm_ip="${HYPERV_HOST_IP:-${LINUX_HOST_IP:-}}"; _vm_user="${HYPERV_HOST_USER:-${LINUX_HOST_USER:-${USER:-debian}}}" ;;
				*)      _vm_ip="${VM_HOST_IP:-${LINUX_HOST_IP:-}}";     _vm_user="${LINUX_HOST_USER:-${USER:-debian}}" ;;
			esac
			if [ -n "${_vm_ip}" ] && command -v _hyp_ssh_connect > "/dev/null" 2>&1; then
				_hyp_ssh_connect "${_vm_user}" "${_vm_ip}" "$@"
			else
				_runtime_msg_err "Backend ${_RT_BACKEND} sem IP configurado (defina LINUX_HOST_IP / VM_HOST_IP / HYPERV_HOST_IP)."
				return 1
			fi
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

_runtime_supported_list() {
	case "$1" in
		freebsd) printf '%s\n' "auto, native, compat (linuxulator), container (jail), vm (bhyve)" ;;
		linux)   printf '%s\n' "auto, native, compat, container (incus, podman), vm (kvm)" ;;
		macos)   printf '%s\n' "auto, native, compat (rosetta), container, vm (vz)" ;;
		windows) printf '%s\n' "auto, native, compat (msys2), vm (wsl, hyperv)" ;;
		openbsd) printf '%s\n' "auto, native, vm (vmm)" ;;
		netbsd)  printf '%s\n' "auto, native, compat (linuxulator), vm (nvmm)" ;;
		illumos) printf '%s\n' "auto, native, compat (lx), container (zone), vm (bhyve)" ;;
		*)       printf '%s\n' "auto, native, compat, container, vm" ;;
	esac
}

_runtime_agy_target_label() {
	case "${_RT_BACKEND}" in
		linuxulator)
			if _agy_has_local_bin && command -v agy-compat > "/dev/null" 2>&1; then
				printf '%s\n' "agy-compat (linuxulator)"
			elif [ "${_RT_MODE}" = "auto" ] && command -v agy-bhyve > "/dev/null" 2>&1 && [ -n "${BHYVE_LINUX_IP:-${LINUX_HOST_IP:-}}" ]; then
				printf '%s\n' "agy-bhyve (fallback bhyve)"
			else
				printf '%s\n' "agy-native"
			fi
			;;
		bhyve)                              printf '%s\n' "agy-bhyve (agy-lx)" ;;
		jail|incus|podman|container|zone)   printf '%s\n' "agy-container (${_RT_BACKEND})" ;;
		kvm)                                printf '%s\n' "agy-kvm" ;;
		vz)                                 printf '%s\n' "agy-vz" ;;
		wsl)                                printf '%s\n' "agy-wsl" ;;
		rosetta|hyperv|vmm|nvmm|lx)         printf '%s\n' "runtime-exec -m ${_RT_BACKEND} agy" ;;
		*)                                  printf '%s\n' "agy-native" ;;
	esac
}

runtime() {
	local _sub="${1:-status}"
	case "${_sub}" in
		-h|--help|help)
			cat <<- 'EOF'
				Uso: runtime [modo|status|exec <cmd>...]

				Camadas universais:
				  auto       Padrão inteligente por SO (compat no FreeBSD, native nos demais)
				  native     Execução direta no host sem wrappers ou virtualização
				  compat     Camada de compatibilidade (linuxulator, rosetta, msys2, lx)
				  container  Isolamento por container do SO (jail, incus, podman, zone)
				  vm         Execução em VM nativa do SO (bhyve, kvm, vz, wsl, vmm, nvmm)

				Tecnologias explícitas:
				  linuxulator, jail, bhyve, incus, podman, kvm, vz, rosetta, msys2, wsl, hyperv, vmm, nvmm, zone

				Subcomandos:
				  status            Exibe o runtime ativo, backend resolvido e despacho do agy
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
			_runtime_msg_info "Camada resolvida:    ${_RT_TIER} (${_RT_BACKEND})"
			_runtime_msg_info "Despacho agy():      $(_runtime_agy_target_label)"
			_runtime_msg_info "Modos nesta plataforma: $(_runtime_supported_list "${_RT_OS}")"
			return 0
			;;
	esac

	if ! _runtime_resolve "${_sub}"; then
		_runtime_msg_err "Modo de runtime inválido '${_sub}'. Execute 'runtime --help' para listar opções."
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
	runtime-exec -m container -- agy "$@"
}

agy-kvm() {
	runtime-exec -m kvm -- agy "$@"
}

agy-vz() {
	runtime-exec -m vz -- agy "$@"
}

agy-wsl() {
	runtime-exec -m wsl -- agy "$@"
}

alias agy-ct="agy-container"

eval 'agy() {
	_runtime_resolve "${SHELL_RUNTIME:-auto}"
	case "${_RT_BACKEND}" in
		linuxulator)
			if _agy_has_local_bin && command -v agy-compat > "/dev/null" 2>&1; then
				agy-compat "$@"
				return $?
			fi
			if [ "${_RT_MODE}" = "auto" ] && command -v agy-bhyve > "/dev/null" 2>&1 && [ -n "${BHYVE_LINUX_IP:-${LINUX_HOST_IP:-}}" ]; then
				agy-bhyve "$@"
				return $?
			fi
			agy-native "$@"
			;;
		bhyve)
			if command -v agy-bhyve > "/dev/null" 2>&1; then
				agy-bhyve "$@"
			else
				runtime-exec -m bhyve -- agy "$@"
			fi
			;;
		jail|incus|podman|container|zone)
			agy-container "$@"
			;;
		kvm)
			agy-kvm "$@"
			;;
		vz)
			agy-vz "$@"
			;;
		wsl)
			agy-wsl "$@"
			;;
		rosetta|hyperv|vmm|nvmm|lx)
			runtime-exec -m "${_RT_BACKEND}" -- agy "$@"
			;;
		*)
			agy-native "$@"
			;;
	esac
}'

alias a="agy"
alias aa="agy --dangerously-skip-permissions" ad="agy --dangerously-skip-permissions"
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
