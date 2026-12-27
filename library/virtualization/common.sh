# ----------------------------------------------------------------
# Library: Hypervisor & Container Common Transport Helpers
# ----------------------------------------------------------------

### ================================
### BRIDGE PYTHON INTERNO
### ================================
_hyp_py_dir() {
	if [ -n "${_HYP_DIR:-}" ] && [ -d "${_HYP_DIR}/_hyp" ]; then
		printf '%s\n' "${_HYP_DIR}"
		return 0
	fi
	local _hpy_cand=""
	for _hpy_cand in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/virtualization}" \
		"./library/virtualization" \
		"/usr/local/share/shell/library/virtualization" \
		"${HOME:+${HOME}/.local/share/shell/library/virtualization}" \
		"${HOME:+${HOME}/.config/shell/library/virtualization}" \
		"${HOME:+${HOME}/.shell/library/virtualization}"; do
		if [ -n "${_hpy_cand}" ] && [ -d "${_hpy_cand}/_hyp" ]; then
			cd "${_hpy_cand}" 2> "/dev/null" && pwd || printf '%s\n' "${_hpy_cand}"
			return 0
		fi
	done
	return 1
}

_hyp_find_python_runtime_sh() {
	local _hpy_ws="${WORKSPACE_DIR:-${HOME}/Workspace}" _hpy_wh="" _hpy_cand=""
	if [ -n "${USERPROFILE:-}" ] && command -v cygpath > "/dev/null" 2>&1; then
		_hpy_wh="$(cygpath -u "${USERPROFILE}" 2> "/dev/null" || true)"
	fi
	for _hpy_cand in \
		"${SETUP_DIR:+${SETUP_DIR}/common/cli/python-runtime.sh}" \
		"/usr/local/share/setup/common/cli/python-runtime.sh" \
		"${HOME:+${HOME}/.local/share/setup/common/cli/python-runtime.sh}" \
		"${_hpy_wh:+${_hpy_wh}/.local/share/setup/common/cli/python-runtime.sh}" \
		"${_hpy_ws}/Environment/Setup/common/cli/python-runtime.sh" \
		"${HOME:+${HOME}/Workspace/Environment/Setup/common/cli/python-runtime.sh}" \
		"${_hpy_wh:+${_hpy_wh}/Workspace/Environment/Setup/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/.config/setup/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/.setup/common/cli/python-runtime.sh}"; do
		if [ -n "${_hpy_cand}" ] && [ -f "${_hpy_cand}" ]; then
			printf '%s\n' "${_hpy_cand}"
			return 0
		fi
	done
	return 1
}

_hyp_py_ok() {
	[ -n "${1:-}" ] && [ -x "${1:-}" ] && "$1" -B -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" > "/dev/null" 2>&1
}

_hyp_find_python3() {
	local _hpy_c="" _hpy_b=""
	_hpy_c="$(command -v python3 2> "/dev/null" || true)"
	if _hyp_py_ok "${_hpy_c}"; then
		printf '%s\n' "${_hpy_c}"
		return 0
	fi
	if [ "$(uname -s 2> "/dev/null" || true)" = "Darwin" ]; then
		command -v brew > "/dev/null" 2>&1 && _hpy_b="$(brew --prefix 2> "/dev/null" || true)"
		for _hpy_c in \
			"${_hpy_b:+${_hpy_b}/bin/python3}" \
			"${_hpy_b:+${_hpy_b}/opt/python/libexec/bin/python3}" \
			"/opt/homebrew/bin/python3" \
			"/opt/homebrew/opt/python/libexec/bin/python3" \
			"/usr/local/bin/python3" \
			"/usr/local/opt/python/libexec/bin/python3"; do
			if _hyp_py_ok "${_hpy_c}"; then
				printf '%s\n' "${_hpy_c}"
				return 0
			fi
		done
	fi
	return 1
}

_hyp_ensure_python3() {
	local _hpy_bin="" _hpy_rt="" _hpy_cur="" _hpy_ver=""
	_hpy_bin="$(_hyp_find_python3 || true)"
	if [ -n "${_hpy_bin}" ]; then
		_HYP_PY="${_hpy_bin}"
		return 0
	fi
	_hpy_rt="$(_hyp_find_python_runtime_sh || true)"
	if [ -n "${_hpy_rt}" ]; then
		sh "${_hpy_rt}" >&2 || return 1
		_hpy_bin="$(_hyp_find_python3 || true)"
		if [ -n "${_hpy_bin}" ]; then
			_HYP_PY="${_hpy_bin}"
			return 0
		fi
	fi
	_hpy_cur="$(command -v python3 2> "/dev/null" || true)"
	if [ -n "${_hpy_cur}" ]; then
		_hpy_ver="$("${_hpy_cur}" -B -c "import sys; print('.'.join(map(str, sys.version_info[:3])))" 2> "/dev/null" || printf 'desconhecida')"
		_ui_err "python3 >= 3.11 requerido; encontrado ${_hpy_ver}."
	else
		_ui_err "python3 >= 3.11 não encontrado e 'common/cli/python-runtime.sh' indisponível."
	fi
	return 1
}

_hyp_py_raw() {
	if [ -z "${_HYP_DIR:-}" ] || [ ! -d "${_HYP_DIR}/_hyp" ]; then
		_HYP_DIR="$(_hyp_py_dir || true)"
		if [ -z "${_HYP_DIR}" ]; then
			_ui_err "Módulo interno '_hyp' não encontrado em library/virtualization."
			return 1
		fi
	fi
	env PYTHONPATH="${_HYP_DIR}" PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all \
		${ALPINE_CONTAINER_NAME+"ALPINE_CONTAINER_NAME=${ALPINE_CONTAINER_NAME}"} ${ALPINE_CONTAINER_USER+"ALPINE_CONTAINER_USER=${ALPINE_CONTAINER_USER}"} ${ALPINE_HOST_USER+"ALPINE_HOST_USER=${ALPINE_HOST_USER}"} ${ALPINE_VM_NAME+"ALPINE_VM_NAME=${ALPINE_VM_NAME}"} ${ANDROID_VM_NAME+"ANDROID_VM_NAME=${ANDROID_VM_NAME}"} ${ARCH_CONTAINER_IMAGE+"ARCH_CONTAINER_IMAGE=${ARCH_CONTAINER_IMAGE}"} ${ARCH_CONTAINER_NAME+"ARCH_CONTAINER_NAME=${ARCH_CONTAINER_NAME}"} ${ARCH_CONTAINER_USER+"ARCH_CONTAINER_USER=${ARCH_CONTAINER_USER}"} ${ARCH_HOST_USER+"ARCH_HOST_USER=${ARCH_HOST_USER}"} ${ARCH_VM_NAME+"ARCH_VM_NAME=${ARCH_VM_NAME}"} ${ARTIX_CONTAINER_IMAGE+"ARTIX_CONTAINER_IMAGE=${ARTIX_CONTAINER_IMAGE}"} ${ARTIX_CONTAINER_NAME+"ARTIX_CONTAINER_NAME=${ARTIX_CONTAINER_NAME}"} ${ARTIX_CONTAINER_USER+"ARTIX_CONTAINER_USER=${ARTIX_CONTAINER_USER}"} ${ARTIX_HOST_USER+"ARTIX_HOST_USER=${ARTIX_HOST_USER}"} ${ARTIX_VM_NAME+"ARTIX_VM_NAME=${ARTIX_VM_NAME}"} ${BHYVE_LINUX_WORKDIR+"BHYVE_LINUX_WORKDIR=${BHYVE_LINUX_WORKDIR}"} \
		${DEBIAN_CONTAINER_IMAGE+"DEBIAN_CONTAINER_IMAGE=${DEBIAN_CONTAINER_IMAGE}"} ${DEBIAN_CONTAINER_USER+"DEBIAN_CONTAINER_USER=${DEBIAN_CONTAINER_USER}"} ${DEVUAN_CONTAINER_IMAGE+"DEVUAN_CONTAINER_IMAGE=${DEVUAN_CONTAINER_IMAGE}"} ${DEVUAN_CONTAINER_NAME+"DEVUAN_CONTAINER_NAME=${DEVUAN_CONTAINER_NAME}"} ${DEVUAN_CONTAINER_USER+"DEVUAN_CONTAINER_USER=${DEVUAN_CONTAINER_USER}"} ${DEVUAN_HOST_USER+"DEVUAN_HOST_USER=${DEVUAN_HOST_USER}"} ${DEVUAN_KEYRING+"DEVUAN_KEYRING=${DEVUAN_KEYRING}"} ${DEVUAN_SUITE+"DEVUAN_SUITE=${DEVUAN_SUITE}"} ${DEVUAN_VM_NAME+"DEVUAN_VM_NAME=${DEVUAN_VM_NAME}"} \
		${FREEBSD_CONTAINER_USER+"FREEBSD_CONTAINER_USER=${FREEBSD_CONTAINER_USER}"} ${FREEBSD_HOST_IP+"FREEBSD_HOST_IP=${FREEBSD_HOST_IP}"} ${FREEBSD_HOST_USER+"FREEBSD_HOST_USER=${FREEBSD_HOST_USER}"} ${FREEBSD_IP+"FREEBSD_IP=${FREEBSD_IP}"} \
		${FREEBSD_JAIL_NAME+"FREEBSD_JAIL_NAME=${FREEBSD_JAIL_NAME}"} ${FREEBSD_JAIL_USER+"FREEBSD_JAIL_USER=${FREEBSD_JAIL_USER}"} ${FREEBSD_USER+"FREEBSD_USER=${FREEBSD_USER}"} ${FREEBSD_VM_NAME+"FREEBSD_VM_NAME=${FREEBSD_VM_NAME}"} \
		${CLICOLOR+"CLICOLOR=${CLICOLOR}"} ${FORCE_RAW_TTY+"FORCE_RAW_TTY=${FORCE_RAW_TTY}"} ${HOME+"HOME=${HOME}"} ${HYP_CPU_ARCH_OVERRIDE+"HYP_CPU_ARCH_OVERRIDE=${HYP_CPU_ARCH_OVERRIDE}"} ${HYP_CPU_FLAGS_OVERRIDE+"HYP_CPU_FLAGS_OVERRIDE=${HYP_CPU_FLAGS_OVERRIDE}"} ${ILLUMOS_CONTAINER_USER+"ILLUMOS_CONTAINER_USER=${ILLUMOS_CONTAINER_USER}"} \
		${ILLUMOS_HOST_IP+"ILLUMOS_HOST_IP=${ILLUMOS_HOST_IP}"} ${ILLUMOS_HOST_USER+"ILLUMOS_HOST_USER=${ILLUMOS_HOST_USER}"} ${ILLUMOS_VM_NAME+"ILLUMOS_VM_NAME=${ILLUMOS_VM_NAME}"} ${ILLUMOS_ZONE_USER+"ILLUMOS_ZONE_USER=${ILLUMOS_ZONE_USER}"} \
		${INSIDE_EMACS+"INSIDE_EMACS=${INSIDE_EMACS}"} ${LC_RAW_TTY+"LC_RAW_TTY=${LC_RAW_TTY}"} ${LINUX_CONTAINER_NAME+"LINUX_CONTAINER_NAME=${LINUX_CONTAINER_NAME}"} ${LINUX_CONTAINER_USER+"LINUX_CONTAINER_USER=${LINUX_CONTAINER_USER}"} \
		${LINUX_HOST_IP+"LINUX_HOST_IP=${LINUX_HOST_IP}"} ${LINUX_HOST_USER+"LINUX_HOST_USER=${LINUX_HOST_USER}"} ${LINUX_VM_NAME+"LINUX_VM_NAME=${LINUX_VM_NAME}"} ${LOCALAPPDATA+"LOCALAPPDATA=${LOCALAPPDATA}"} \
		${MACOS_HOST_IP+"MACOS_HOST_IP=${MACOS_HOST_IP}"} ${MACOS_HOST_USER+"MACOS_HOST_USER=${MACOS_HOST_USER}"} ${MACOS_IP+"MACOS_IP=${MACOS_IP}"} ${MACOS_USER+"MACOS_USER=${MACOS_USER}"} \
		${MACOS_VM_NAME+"MACOS_VM_NAME=${MACOS_VM_NAME}"} ${NETBSD_HOST_IP+"NETBSD_HOST_IP=${NETBSD_HOST_IP}"} ${NETBSD_HOST_USER+"NETBSD_HOST_USER=${NETBSD_HOST_USER}"} ${NETBSD_IP+"NETBSD_IP=${NETBSD_IP}"} \
		${NETBSD_USER+"NETBSD_USER=${NETBSD_USER}"} ${NETBSD_VM_NAME+"NETBSD_VM_NAME=${NETBSD_VM_NAME}"} ${NO_COLOR+"NO_COLOR=${NO_COLOR}"} ${NO_ICONS+"NO_ICONS=${NO_ICONS}"} ${OMNIOS_CONTAINER_USER+"OMNIOS_CONTAINER_USER=${OMNIOS_CONTAINER_USER}"} ${OMNIOS_IP+"OMNIOS_IP=${OMNIOS_IP}"} \
		${OMNIOS_USER+"OMNIOS_USER=${OMNIOS_USER}"} ${OPENBSD_HOST_IP+"OPENBSD_HOST_IP=${OPENBSD_HOST_IP}"} ${OPENBSD_HOST_USER+"OPENBSD_HOST_USER=${OPENBSD_HOST_USER}"} ${OPENBSD_IP+"OPENBSD_IP=${OPENBSD_IP}"} \
		${OPENBSD_USER+"OPENBSD_USER=${OPENBSD_USER}"} ${OPENBSD_VM_NAME+"OPENBSD_VM_NAME=${OPENBSD_VM_NAME}"} ${PATH+"PATH=${PATH}"} ${RAW_TTY+"RAW_TTY=${RAW_TTY}"} \
		${ROCKY_CONTAINER_IMAGE+"ROCKY_CONTAINER_IMAGE=${ROCKY_CONTAINER_IMAGE}"} ${ROCKY_CONTAINER_NAME+"ROCKY_CONTAINER_NAME=${ROCKY_CONTAINER_NAME}"} ${ROCKY_CONTAINER_USER+"ROCKY_CONTAINER_USER=${ROCKY_CONTAINER_USER}"} ${ROCKY_HOST_USER+"ROCKY_HOST_USER=${ROCKY_HOST_USER}"} \
		${ROCKY_VM_NAME+"ROCKY_VM_NAME=${ROCKY_VM_NAME}"} ${SETUP_DIR+"SETUP_DIR=${SETUP_DIR}"} ${TERM+"TERM=${TERM}"} ${UNIVERSAL_RAW_TTY+"UNIVERSAL_RAW_TTY=${UNIVERSAL_RAW_TTY}"} \
		${USER+"USER=${USER}"} ${USERPROFILE+"USERPROFILE=${USERPROFILE}"} ${VAULT_DIR+"VAULT_DIR=${VAULT_DIR}"} ${VAULT_KEY_PATH+"VAULT_KEY_PATH=${VAULT_KEY_PATH}"} \
		${VM_ROOT+"VM_ROOT=${VM_ROOT}"} ${WINDOWS_HOST_IP+"WINDOWS_HOST_IP=${WINDOWS_HOST_IP}"} ${WINDOWS_HOST_USER+"WINDOWS_HOST_USER=${WINDOWS_HOST_USER}"} ${WINDOWS_IP+"WINDOWS_IP=${WINDOWS_IP}"} \
		${WINDOWS_USER+"WINDOWS_USER=${WINDOWS_USER}"} ${WINDOWS_VM_NAME+"WINDOWS_VM_NAME=${WINDOWS_VM_NAME}"} ${WORKSPACE_DIR+"WORKSPACE_DIR=${WORKSPACE_DIR}"} ${XDG_CACHE_HOME+"XDG_CACHE_HOME=${XDG_CACHE_HOME}"} \
		${XDG_STATE_HOME+"XDG_STATE_HOME=${XDG_STATE_HOME}"} \
		"${_HYP_PY:-python3}" -B -m _hyp.cli "$@"
}

_hyp_py() {
	_hyp_ensure_python3 || return 1
	_hyp_py_raw "$@"
}

_hyp_py_eval() {
	_hyp_ensure_python3 || return 1
	local _hpy_out="" _hpy_rc=0
	_hpy_out="$(_hyp_py_raw "$@" 2>&1)" || _hpy_rc=$?
	if [ "${_hpy_rc}" -ne 0 ]; then
		[ -n "${_hpy_out}" ] && _ui_err "${_hpy_out}"
		return "${_hpy_rc}"
	fi
	eval "${_hpy_out}"
}

_hyp_py_val() {
	_hyp_ensure_python3 || return 1
	local _hpy_out="" _hpy_rc=0
	_hpy_out="$(_hyp_py_raw "$@" 2>&1)" || _hpy_rc=$?
	if [ "${_hpy_rc}" -ne 0 ]; then
		[ -n "${_hpy_out}" ] && _ui_err "${_hpy_out}"
		return "${_hpy_rc}"
	fi
	printf '%s\n' "${_hpy_out}"
}

_hyp_ct_sh_exec() {
	local _engine="$1" _target="$2" _script="$3"
	shift 3
	case "${_engine}" in
		bastille)    _as_root bastille cmd "${_target}" /bin/sh -c "${_script}" _ "$@" ;;
		linuxulator) _as_root jexec "${_target}" /bin/sh -c "${_script}" _ "$@" ;;
		zone|lxzone) _as_root zlogin "${_target}" /bin/sh -c "${_script}" _ "$@" ;;
		*)           incus exec "${_target}" -- /usr/bin/env sh -c "${_script}" _ "$@" ;;
	esac
}

### ================================
### HELPERS DE AMBIENTE E GUARDA
### ================================
_hyp_get_os() {
	if command -v _detect_os > "/dev/null" 2>&1; then
		_detect_os
	else
		case "$(uname -s 2> "/dev/null" || echo unknown)" in
			Linux*)                     echo "linux" ;;
			FreeBSD*)                   echo "freebsd" ;;
			OpenBSD*)                   echo "openbsd" ;;
			NetBSD*)                    echo "netbsd" ;;
			Darwin*)                    echo "macos" ;;
			SunOS*)                     echo "illumos" ;;
			MINGW*|MSYS*|CYGWIN*|*_NT*) echo "windows" ;;
			*)                          echo "unknown" ;;
		esac
	fi
}

_hyp_get_virt_env() {
	if [ -n "${SHELL_VIRT_ENV_OVERRIDE:-}" ]; then
		printf '%s\n' "${SHELL_VIRT_ENV_OVERRIDE}"
	elif command -v _detect_virt_env > "/dev/null" 2>&1; then
		_detect_virt_env
	else
		printf '%s\n' "bare-metal"
	fi
}

_hyp_require_bare_metal() {
	local _cmd_name="${1:-vm}"
	local _virt_env="$(_hyp_get_virt_env)"
	if [ "${_virt_env}" != "bare-metal" ]; then
		_ui_err "Operação '${_cmd_name}' bloqueada: ambiente '${_virt_env}' detectado (gerenciamento de VMs exige host bare-metal)."
		return 1
	fi
	return 0
}

_hyp_require_not_container() {
	local _cmd_name="${1:-container}"
	local _virt_env="$(_hyp_get_virt_env)"
	if [ "${_virt_env}" = "container" ]; then
		_ui_err "Operação '${_cmd_name}' bloqueada dentro de container."
		return 1
	fi
	return 0
}

_hyp_find_setup_vm_tool() {
	local _script_name="$1" _win_home="" _found=""
	if [ -n "${USERPROFILE:-}" ] && command -v cygpath > "/dev/null" 2>&1; then
		_win_home="$(cygpath -u "${USERPROFILE}" 2> "/dev/null" || true)"
	fi
	_found="$(_hyp_py defaults find-setup-vm-tool -- "${_script_name}" "${_win_home}" || true)"
	if [ -n "${_found}" ]; then
		printf '%s\n' "${_found}"
		return 0
	fi
	if [ "${HYP_NO_AUTO_CLONE:-0}" != "1" ] && command -v git > "/dev/null" 2>&1; then
		local _auto_setup="${HOME}/.local/share/setup"
		if [ ! -e "${_auto_setup}/.git" ]; then
			mkdir -p "${HOME}/.local/share" 2> "/dev/null" || true
			git clone --depth 1 "https://github.com/GabrielFrigo4/setup.git" "${_auto_setup}" > "/dev/null" 2>&1 || true
		fi
		if [ -f "${_auto_setup}/common/vm/${_script_name}" ]; then
			printf '%s\n' "${_auto_setup}/common/vm/${_script_name}"
			return 0
		fi
	fi
	return 1
}

_hyp_find_pwsh() {
	local _la=""
	if [ -n "${LOCALAPPDATA:-}" ] && command -v cygpath > "/dev/null" 2>&1; then
		_la="$(cygpath -u "${LOCALAPPDATA}" 2> "/dev/null" || true)"
	fi
	_hyp_py defaults find-pwsh -- "${_la}"
}

_hyp_default_vm_name() { _hyp_py defaults vm-name -- "${1:-}"; }
_hyp_default_vm_user() { _hyp_py defaults vm-user -- "${1:-}"; }
_hyp_default_vm_ip()   { _hyp_py defaults vm-ip -- "${1:-}" "$(_hyp_get_os)"; }
_hyp_vm_state_read()   { _hyp_py defaults vm-state-read -- "${1:-}" "${2:-}"; }
_hyp_resolve_vm_ip()   { _hyp_py defaults resolve-vm-ip -- "${1:-}" "${2:-}" "$(_hyp_get_os)"; }
_hyp_resolve_vm_user()          { _hyp_py defaults resolve-vm-user -- "${1:-}" "${2:-}"; }
_hyp_default_container_user()   { _hyp_py defaults container-user -- "${1:-}"; }
_hyp_container_state_read()     { _hyp_py defaults container-state-read -- "${1:-}" "${2:-}" "${3:-}"; }
_hyp_container_state_save()     { _hyp_py defaults container-state-save -- "${1:-}" "${2:-}" "${3:-}" "${4:-}" "${5:-0}"; }
_hyp_container_state_delete()   { _hyp_py defaults container-state-delete -- "${1:-}" "${2:-}"; }
_hyp_resolve_container_distro() { _hyp_py defaults resolve-container-distro -- "${1:-}" "${2:-}" "${3:-}"; }
_hyp_resolve_container_user()   { _hyp_py defaults resolve-container-user -- "${1:-}" "${2:-}" "${3:-}"; }

_hyp_flua_exec() {
	[ -z "${HYP_DISABLE_FLUA:-}" ] || return 2
	[ -x "/usr/libexec/flua" ] || return 2
	if [ -z "${_HYP_DIR:-}" ] || [ ! -r "${_HYP_DIR}/freebsd.lua" ]; then
		_HYP_DIR="$(_hyp_py_dir || true)"
		[ -n "${_HYP_DIR}" ] && [ -r "${_HYP_DIR}/freebsd.lua" ] || return 2
	fi
	(
		[ -n "${FREEBSD_JAIL_NAME+x}" ] && export FREEBSD_JAIL_NAME
		[ -n "${VM_ROOT+x}" ] && export VM_ROOT
		exec /usr/libexec/flua "${_HYP_DIR}/freebsd.lua" "$@"
	)
}

_hyp_jail_running() {
	local _jail="${1:-}" _rc=0
	[ -n "${_jail}" ] || return 1
	if [ "$(_hyp_get_os)" = "freebsd" ]; then
		_hyp_flua_exec jail-exists "${_jail}" 2> "/dev/null" && return 0
		_rc=$?
		[ "${_rc}" -eq 1 ] && return 1
	fi
	command -v jls > "/dev/null" 2>&1 && jls -j "${_jail}" > "/dev/null" 2>&1
}

_hyp_jail_ip() {
	local _jail="${1:-}" _ip="" _rc=0
	[ -n "${_jail}" ] || return 1
	if [ "$(_hyp_get_os)" = "freebsd" ]; then
		_ip="$(_hyp_flua_exec jail-ip "${_jail}" 2> "/dev/null")" || _rc=$?
		if [ "${_rc}" -eq 0 ] && [ -n "${_ip}" ]; then
			printf '%s\n' "${_ip}"
			return 0
		fi
		[ "${_rc}" -eq 1 ] && return 1
	fi
	if command -v jls > "/dev/null" 2>&1; then
		_ip="$(jls -j "${_jail}" ip4.addr 2> "/dev/null" | head -n 1 || true)"
		[ -n "${_ip}" ] && { printf '%s\n' "${_ip}"; return 0; }
	fi
	return 1
}

_hyp_list_linux_jails() {
	local _root="${1:-/compat/linux-jails}" _distro="${2:-}" _out="" _rc=0
	if [ "$(_hyp_get_os)" = "freebsd" ]; then
		_out="$(_hyp_flua_exec linux-jails "${_root}" "${_distro}" 2> "/dev/null")" || _rc=$?
		if [ "${_rc}" -eq 0 ]; then
			[ -n "${_out}" ] && printf '%s\n' "${_out}"
			return 0
		fi
	fi
	_hyp_py listing linux-jails -- "${_root}" "${_distro}"
}

_hyp_linux_jail_distro() {
	local _jdir="${1:-}" _out="" _rc=0
	[ -n "${_jdir}" ] || { printf 'devuan-openrc\n'; return 0; }
	if [ "$(_hyp_get_os)" = "freebsd" ]; then
		_out="$(_hyp_flua_exec linux-jail-distro "${_jdir}" 2> "/dev/null")" || _rc=$?
		if [ "${_rc}" -eq 0 ] && [ -n "${_out}" ]; then
			printf '%s\n' "${_out}"
			return 0
		fi
	fi
	_hyp_py listing linux-jail-distro -- "${_jdir}"
}

_hyp_alloc_jail_ip() {
	local _target_name="${1:-}" _ip="" _rc=0
	if [ "$(_hyp_get_os)" = "freebsd" ]; then
		_ip="$(_hyp_flua_exec alloc-jail-ip "${_target_name}" 2> "/dev/null")" || _rc=$?
		if [ "${_rc}" -eq 0 ] && [ -n "${_ip}" ]; then
			printf '%s\n' "${_ip}"
			return 0
		fi
	fi
	if command -v jls > "/dev/null" 2>&1; then
		jls ip4.addr 2> "/dev/null" || true
	fi | _hyp_py defaults alloc-jail-ip -- "${_target_name}"
}

### ================================
### HELPERS DE TRANSPORTE SSH
### ================================
_HYP_VIRSH_MODE=""
_HYP_VIRSH_URI=""

_hyp_virsh_cmd() {
	local _uri="${LIBVIRT_DEFAULT_URI:-qemu:///system}"
	if [ "${_HYP_VIRSH_URI}" != "${_uri}" ] || [ -z "${_HYP_VIRSH_MODE}" ]; then
		_HYP_VIRSH_URI="${_uri}"
		if [ "$(id -u)" -eq 0 ] || id -Gn 2> "/dev/null" | grep -qw libvirt; then
			_HYP_VIRSH_MODE="direct"
		elif command -v _as_root > "/dev/null" 2>&1; then
			_HYP_VIRSH_MODE="as_root"
		else
			_HYP_VIRSH_MODE="sudo"
		fi
	fi
	case "${_HYP_VIRSH_MODE}" in
		direct)  LC_ALL=C virsh -c "${_uri}" "$@" ;;
		as_root) _as_root env LC_ALL=C virsh -c "${_uri}" "$@" ;;
		*)       sudo env LC_ALL=C virsh -c "${_uri}" "$@" ;;
	esac
}

_hyp_resolve_kvm_ip() {
	local _vm_name="$1" _fallback_ip="$2" _detected_ip=""
	_detected_ip="$(_hyp_virsh_cmd domifaddr "${_vm_name}" 2> "/dev/null" | _hyp_py listing virsh-domifaddr || true)"
	printf '%s\n' "${_detected_ip:-${_fallback_ip}}"
}

_hyp_bhyve_cd_prefix() {
	_hyp_py defaults bhyve-cd-prefix -- "${PWD}"
}

_hyp_qemu_img_bin() {
	if [ -n "${USERPROFILE:-}" ] || [ -n "${MSYSTEM:-}" ]; then
		local _qib_found=""
		_qib_found="$(command -v qemu-img.exe 2> "/dev/null" || true)"
		[ -n "${_qib_found}" ] && { printf '%s' "${_qib_found}"; return 0; }
		_qib_found="$(command -v qemu-img 2> "/dev/null" || true)"
		[ -n "${_qib_found}" ] && { printf '%s' "${_qib_found}"; return 0; }
		local _qib_pf=""
		if [ -n "${ProgramFiles:-}" ] && command -v cygpath > "/dev/null" 2>&1; then
			_qib_pf="$(cygpath -u "${ProgramFiles}" 2> "/dev/null" || true)/qemu"
		fi
		local _qib_dir=""
		for _qib_dir in "/c/Program Files/qemu" "/ucrt64/bin" "/mingw64/bin" "/clang64/bin" "${_qib_pf}"; do
			[ -n "${_qib_dir}" ] && [ -x "${_qib_dir}/qemu-img.exe" ] && { printf '%s' "${_qib_dir}/qemu-img.exe"; return 0; }
		done
		printf '%s' "qemu-img.exe"
		return 0
	fi
	printf '%s' "qemu-img"
}

_hyp_win_openssh_tool() {
	local _wot_name="$1"
	if [ -n "${USERPROFILE:-}" ]; then
		local _wot_sr="" _wot_cand="" _wot_win_exe=""
		if [ -n "${SYSTEMROOT:-}" ] && command -v cygpath > "/dev/null" 2>&1; then
			_wot_sr="$(cygpath -u "${SYSTEMROOT}" 2> "/dev/null" || true)/System32/OpenSSH/${_wot_name}.exe"
		fi
		for _wot_cand in "/c/Windows/System32/OpenSSH/${_wot_name}.exe" "${_wot_sr}"; do
			if [ -n "${_wot_cand}" ] && [ -x "${_wot_cand}" ]; then
				_wot_win_exe="${_wot_cand}"
				break
			fi
		done
		if [ -n "${_wot_win_exe}" ]; then
			local _path_tool=""
			_path_tool="$(command -v "${_wot_name}" 2> "/dev/null" || true)"
			case "${_path_tool}" in
				""|"/usr/bin/${_wot_name}"|"/usr/bin/${_wot_name}.exe"|"/bin/${_wot_name}"|"/bin/${_wot_name}.exe"|"/ucrt64/bin/${_wot_name}"*|"/mingw64/bin/${_wot_name}"*|"/c/Windows/System32/OpenSSH/${_wot_name}.exe")
					printf '%s' "${_wot_win_exe}"
					return 0
					;;
			esac
		fi
	fi
	printf '%s' "${_wot_name}"
}

_hyp_ssh_bin() {
	_hyp_win_openssh_tool "ssh"
}

_hyp_scp_bin() {
	_hyp_win_openssh_tool "scp"
}

_hyp_ssh_key_path() {
	[ -n "${USERPROFILE:-}" ] || return 0
	case "$(_hyp_ssh_bin)" in
		*OpenSSH/ssh.exe) ;;
		*) return 0 ;;
	esac
	local _hwp="" _hwk=""
	if command -v cygpath > "/dev/null" 2>&1; then
		_hwp="$(cygpath -u "${USERPROFILE}" 2> "/dev/null" || printf '%s' "${USERPROFILE}")"
	else
		_hwp="${USERPROFILE}"
	fi
	for _hwk in "${_hwp}/.ssh/id_ed25519" "${_hwp}/.ssh/id_ecdsa" "${_hwp}/.ssh/id_rsa"; do
		if [ -f "${_hwk}" ]; then
			if command -v cygpath > "/dev/null" 2>&1; then
				cygpath -m "${_hwk}" 2> "/dev/null" || printf '%s' "${_hwk}"
			else
				printf '%s' "${_hwk}"
			fi
			return 0
		fi
	done
}

_hyp_ssh_id_opt() {
	local _hsi_key=""
	_hsi_key="$(_hyp_ssh_key_path)"
	[ -n "${_hsi_key}" ] && printf '%s' "-i \"${_hsi_key}\" -o IdentitiesOnly=yes" || true
}

_hyp_ssh_connect() {
	[ -n "${ZSH_VERSION:-}" ] && setopt LOCAL_OPTIONS SH_WORD_SPLIT 2> "/dev/null" || true
	local _user="$1" _host="$2"
	[ "$#" -ge 2 ] && shift 2
	local _ssh_port="${_hyp_ssh_port:-22}" _tty=""
	[ -t 0 ] && [ -t 1 ] && _tty="-t"
	local _host_os_name="$(_hyp_get_os)"
	[ "${_host_os_name}" = "unknown" ] && _host_os_name="$(uname -s 2> "/dev/null" || echo "unix")"
	local _tty_env="export HOST_OS=\"${_host_os_name}\"; "
	local _ssh_bin="$(_hyp_ssh_bin)" _ssh_key="$(_hyp_ssh_key_path)"
	local _ssh_opts="-x -p ${_ssh_port} -o ForwardX11=no -o ConnectTimeout=5 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o GlobalKnownHostsFile=/dev/null -o LogLevel=ERROR -o SendEnv=HOST_OS -o SetEnv=HOST_OS=${_host_os_name}"
	local _is_raw=0
	case "${RAW_TTY:-}${LC_RAW_TTY:-}${UNIVERSAL_RAW_TTY:-}" in
		*1*|*true*|*yes*) _is_raw=1 ;;
	esac
	if [ "${_is_raw}" -eq 1 ] || { command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty; }; then
		local _raw_term="xterm"
		[ "${TERM:-}" = "linux" ] && _raw_term="linux"
		_tty_env="${_tty_env}export RAW_TTY=1 LC_RAW_TTY=1 UNIVERSAL_RAW_TTY=1; unset COLORTERM; export TERM=${_raw_term}; "
		_ssh_opts="${_ssh_opts} -o SendEnv=LC_RAW_TTY -o SetEnv=LC_RAW_TTY=1"
	fi
	local _want_pwd="${_hyp_bhyve_sync_pwd:-0}"
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--pwd|-C)  _want_pwd=1; shift 1 ;;
			-|--login) _want_pwd=0; shift 1 ;;
			--root)    _user="root"; shift 1 ;;
			-u|--user)
				if [ "$#" -lt 2 ] || [ -z "${2:-}" ]; then
					_ui_err "Flag '$1' exige o nome do usuário."
					return 1
				fi
				_user="$2"; shift 2
				;;
			--user=*)
				_user="${1#--user=}"
				if [ -z "${_user}" ]; then
					_ui_err "Flag '--user=' exige o nome do usuário."
					return 1
				fi
				shift 1
				;;
			--) shift 1; break ;;
			*)  break ;;
		esac
	done
	local _cd_prefix=""
	[ "${_want_pwd}" = "1" ] && _cd_prefix="$(_hyp_bhyve_cd_prefix)"
	local _remote_cmd=""
	if [ "$#" -gt 0 ]; then
		_remote_cmd="${_tty_env}${_cd_prefix}$*"
	else
		_tty="-t"
		_remote_cmd="${_tty_env}${_cd_prefix}exec \${SHELL:-sh} -l"
	fi
	set -- ${_ssh_opts}
	[ -n "${_ssh_key}" ] && set -- "$@" -i "${_ssh_key}" -o IdentitiesOnly=yes
	[ -n "${_tty}" ] && set -- "$@" "${_tty}"
	MSYS2_ARG_CONV_EXCL="*" "${_ssh_bin}" "$@" "${_user}@${_host}" "${_remote_cmd}"
}

### ================================
### HELPERS DE BOOT SOB DEMANDA
### ================================
_hyp_ssh_port_ready() {
	local _user="$1" _ip="$2"
	command -v nc > "/dev/null" 2>&1 || return 1
	nc -z -w 1 "${_ip}" 22 > "/dev/null" 2>&1 || return 1
	local _pbin="$(_hyp_ssh_bin)" _pkey="$(_hyp_ssh_key_path)"
	set -- -x -o BatchMode=yes -o ConnectTimeout=2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o GlobalKnownHostsFile=/dev/null -o LogLevel=ERROR
	[ -n "${_pkey}" ] && set -- "$@" -i "${_pkey}" -o IdentitiesOnly=yes
	MSYS2_ARG_CONV_EXCL="*" "${_pbin}" "$@" "${_user}@${_ip}" true > "/dev/null" 2>&1
}

_hyp_bhyve_ensure_up() {
	local _label="$1" _vm_name="$2" _vm_ip="$3" _vm_user="${4:-${LINUX_HOST_USER:-debian}}"
	local _is_running=0 _wait_count=0 _started=0
	[ -z "${_vm_ip}" ] && return 1
	_hyp_ssh_port_ready "${_vm_user}" "${_vm_ip}" && return 0
	if command -v _hyp_bhyve_is_active > "/dev/null" 2>&1 && _hyp_bhyve_is_active "${_vm_name}"; then
		_is_running=1
	elif [ -e "/dev/vmm/${_vm_name}" ]; then
		_is_running=1
	elif command -v vm > "/dev/null" 2>&1; then
		if { _as_root vm list 2> "/dev/null" || vm list 2> "/dev/null" || true; } | _hyp_py listing vm-list-state-matches -- "${_vm_name}" "Running" "Locked"; then
			_is_running=1
		fi
	fi
	if [ "${_is_running}" -eq 0 ] && pgrep -f "bhyve.*${_vm_name}" > "/dev/null" 2>&1; then
		_is_running=1
	fi
	if [ "${_is_running}" -eq 0 ]; then
		_ui_step "Iniciando VM ${_label} no Bhyve (${_vm_name}) sob demanda..."
		if command -v _as_root > "/dev/null" 2>&1; then
			_as_root vm start "${_vm_name}" > "/dev/null" 2>&1 || true
		else
			sudo vm start "${_vm_name}" > "/dev/null" 2>&1 || true
		fi
		_started=1
	fi
	while [ "${_wait_count}" -lt 90 ]; do
		_hyp_ssh_port_ready "${_vm_user}" "${_vm_ip}" && return 0
		if [ "${_started}" -eq 0 ] && [ "${_wait_count}" -ge 15 ]; then
			if ! ( [ -e "/dev/vmm/${_vm_name}" ] || pgrep -f "bhyve.*${_vm_name}" > "/dev/null" 2>&1 ); then
				_ui_err "VM '${_vm_name}' (${_label}) não está ativa no Bhyve."
				return 1
			fi
		fi
		sleep 1
		_wait_count=$(( _wait_count + 1 ))
	done
	_ui_err "Timeout aguardando SSH em ${_vm_user}@${_vm_ip} (${_label})."
	return 1
}

_hyp_kvm_ensure_up() {
	local _label="$1" _vm_name="$2" _vm_ip="$3" _target_ip="" _wait_count=0
	_target_ip="$(_hyp_resolve_kvm_ip "${_vm_name}" "${_vm_ip}")"
	if [ -n "${_target_ip}" ] && command -v nc > "/dev/null" 2>&1 && nc -z -w 1 "${_target_ip}" 22 > "/dev/null" 2>&1; then
		return 0
	fi
	if ! _hyp_virsh_cmd domstate "${_vm_name}" 2> "/dev/null" | grep -qi "running"; then
		_ui_step "Iniciando VM ${_label} no KVM (${_vm_name}) sob demanda..."
		_hyp_virsh_cmd start "${_vm_name}" > "/dev/null" 2>&1 || true
	fi
	while [ "${_wait_count}" -lt 90 ]; do
		_target_ip="$(_hyp_resolve_kvm_ip "${_vm_name}" "${_vm_ip}")"
		if [ -n "${_target_ip}" ] && command -v nc > "/dev/null" 2>&1 && nc -z -w 1 "${_target_ip}" 22 > "/dev/null" 2>&1; then
			return 0
		fi
		sleep 1
		_wait_count=$(( _wait_count + 1 ))
	done
}

_hyp_bastille_ensure_up() {
	local _jail="$1"
	_hyp_jail_running "${_jail}" && return 0
	_ui_step "Iniciando Jail FreeBSD (${_jail}) sob demanda..."
	_as_root bastille start "${_jail}" > "/dev/null" 2>&1 || true
}

_hyp_incus_net_compat() {
	local _br="${1:-incusbr0}"
	[ -d "/sys/class/net/${_br}" ] || return 0
	if command -v firewall-cmd > "/dev/null" 2>&1 && _as_root firewall-cmd --state > "/dev/null" 2>&1; then
		if [ "$(_as_root firewall-cmd --get-zone-of-interface="${_br}" 2> "/dev/null" || true)" != "trusted" ]; then
			_as_root firewall-cmd --zone=trusted --change-interface="${_br}" > "/dev/null" 2>&1 || true
			_as_root firewall-cmd --zone=trusted --change-interface="${_br}" --permanent > "/dev/null" 2>&1 || true
		fi
	fi
	if command -v iptables > "/dev/null" 2>&1 && _as_root iptables -n -L DOCKER-USER > "/dev/null" 2>&1; then
		_as_root iptables -C DOCKER-USER -i "${_br}" -j ACCEPT > "/dev/null" 2>&1 \
			|| _as_root iptables -I DOCKER-USER -i "${_br}" -j ACCEPT > "/dev/null" 2>&1 || true
		_as_root iptables -C DOCKER-USER -o "${_br}" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT > "/dev/null" 2>&1 \
			|| _as_root iptables -I DOCKER-USER -o "${_br}" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT > "/dev/null" 2>&1 || true
	fi
}

_hyp_incus_ensure_up() {
	local _ct="$1"
	if LC_ALL=C incus info "${_ct}" 2> "/dev/null" | grep -qi "^Status:[[:space:]]*Running"; then
		return 0
	fi
	_hyp_incus_net_compat
	_ui_step "Iniciando container Linux Incus (${_ct}) sob demanda..."
	incus start "${_ct}" > "/dev/null" 2>&1 || true
}

_hyp_incus_login_shell() {
	local _ct="$1"
	incus exec "${_ct}" -- /usr/bin/env sh -c 's="$(command -v zsh 2> "/dev/null" || command -v bash 2> "/dev/null" || command -v sh 2> "/dev/null" || echo sh)"; exec "${s}" -l'
}

### ================================
### DETECCAO E CRIACAO INTERATIVA
### ================================
_hyp_vm_exists() {
	local _host_os="$1" _vm_name="$2" _guest_id="${3:-}"
	local _d="" _ps_exe="" _ps_script="" _win_script=""
	case "${_host_os}" in
		illumos)
			if command -v zadm > "/dev/null" 2>&1; then
				_as_root zadm list 2> "/dev/null" | _hyp_py listing zadm-vm-exists -- "${_vm_name}" && return 0
			elif command -v zoneadm > "/dev/null" 2>&1; then
				zoneadm list -cp 2> "/dev/null" | _hyp_py listing zoneadm-vm-exists -- "${_vm_name}" && return 0
			fi
			return 1
			;;
		freebsd)
			[ -f "/zroot/vm/${_vm_name}/${_vm_name}.conf" ] && return 0
			if command -v vm > "/dev/null" 2>&1; then
				{ _as_root vm list 2> "/dev/null" || vm list 2> "/dev/null" || true; } | _hyp_py listing vm-list-contains -- "${_vm_name}" && return 0
			fi
			return 1
			;;
		linux)
			command -v virsh > "/dev/null" 2>&1 && _hyp_virsh_cmd dominfo "${_vm_name}" > "/dev/null" 2>&1
			;;
		macos|netbsd|windows)
			if [ "${_host_os}" = "macos" ] && [ "${_guest_id}" = "mx" ]; then
				if command -v lume > "/dev/null" 2>&1; then
					lume get "${_vm_name}" > "/dev/null" 2>&1
				elif command -v tart > "/dev/null" 2>&1; then
					tart get "${_vm_name}" > "/dev/null" 2>&1
				else
					return 1
				fi
			else
				_d="${XDG_DATA_HOME:-${HOME}/.local/share}/vms/${_vm_name}"
				[ -f "${_d}/disk0.qcow2" ] || [ -f "${_d}/disk0.raw" ]
			fi
			;;
		openbsd)
			if command -v vmctl > "/dev/null" 2>&1 && _as_root vmctl status "${_vm_name}" > "/dev/null" 2>&1; then
				return 0
			fi
			grep -q "^vm \"${_vm_name}\"" /etc/vm.conf 2> "/dev/null"
			;;
		*)
			return 1
			;;
	esac
}

_hyp_is_interactive() { _ui_is_interactive; }
_hyp_cpu_flags() { _hyp_py cpu flags; }
_hyp_cpu_supports_x86_64_v3() { _hyp_py cpu supports-v3; }

_hyp_warn_x86_64_v3() {
	_hyp_cpu_supports_x86_64_v3 && return 0
	_ui_warn "CPU x86_64 deste host não anuncia suporte x86-64-v3 (AVX2/BMI1/BMI2/FMA/MOVBE/F16C); a release mais recente de '${1:-guest}' pode falhar aqui (SIGILL/boot). Defina uma imagem compatível (${2:---version}) ou prefira Debian/Alpine."
	return 0
}

_hyp_pick_from_list() {
	local _kind="$1" _cmd="$2" _prompt_label="$3" _list="$4" _default_name="$5"
	local _clean="" _n=0 _opts="" _csv="" _item="" _pick="" _match=""
	_hyp_picked_item="${_default_name}"
	_hyp_picked_count=0
	_hyp_was_picked=0
	_hyp_ensure_python3 || return 1
	local _hpy_prep="" _icon_flag=""
	command -v _ui_has_icons > "/dev/null" 2>&1 && _ui_has_icons 2 && _icon_flag="--icons"
	if [ -n "${_icon_flag}" ]; then
		_hpy_prep="$(printf '%s\n' "${_list}" | _hyp_py_raw listing pick-prepare -- --icons "${_default_name}" "${_cmd}")" || return 1
	else
		_hpy_prep="$(printf '%s\n' "${_list}" | _hyp_py_raw listing pick-prepare -- "${_default_name}" "${_cmd}")" || return 1
	fi
	eval "${_hpy_prep}"
	[ "${_n}" -gt 0 ] || return 0
	_hyp_picked_count="${_n}"
	if [ "${_n}" -eq 1 ]; then
		_hyp_picked_item="${_item}"
		return 0
	fi
	if ! _hyp_is_interactive; then
		_ui_err "Múltiplas instâncias (${_kind}) disponíveis: ${_csv}. Especifique com '${_cmd} -n <nome>'."
		return 1
	fi
	local _nl="
"
	_ui_prompt _pick "${_kind} disponíveis:${_nl}${_prompt_label} [${_opts}]: " "" || _pick=""
	if [ -z "${_pick}" ]; then
		_ui_err "Seleção vazia; operação cancelada. Use '${_cmd} -n <nome>' para escolher diretamente."
		return 1
	fi
	_match="$(printf '%s\n' "${_clean}" | _hyp_py listing pick-resolve -- "${_pick}" || true)"
	if [ -z "${_match}" ]; then
		_ui_err "Seleção inválida: '${_pick}'."
		return 1
	fi
	_hyp_picked_item="${_match}"
	_hyp_was_picked=1
	return 0
}

_hyp_distro_title() {
	_ui_os_style "${1:-}"
}

_hyp_distro_menu_cell() {
	local _num="$1" _key="$2" _tag="${3:-}" _fd="${4:-2}"
	local _ico="" _cli="" _txt="" _pad="" _w=11
	_ico="$(_ui_os_icon --fd "${_fd}" "${_key}")"
	_cli="$(_ui_os_cli "${_key}")"
	_txt="${_cli}${_tag}"
	local _len="${#_txt}"
	while [ "${_len}" -lt "${_w}" ]; do
		_pad="${_pad} "
		_len=$((_len + 1))
	done
	printf '%2d) %s %s%s' "${_num}" "${_ico}" "${_txt}" "${_pad}"
}

_hyp_distro_menu_render() {
	local _mode="${1:-full}" _fd="${2:-2}"
	if [ "${_mode}" = "nosystemd" ]; then
		printf '  %-7s | %s %s
' "Forks"  "$(_hyp_distro_menu_cell 1 devuan '*' "${_fd}")" "$(_hyp_distro_menu_cell 2 artix '' "${_fd}")"
		printf '  %-7s | %s %s
' "Musl"   "$(_hyp_distro_menu_cell 3 alpine '' "${_fd}")"  "$(_hyp_distro_menu_cell 4 chimera '' "${_fd}")"
		printf '  %-7s | %s %s
' "Outras" "$(_hyp_distro_menu_cell 5 gentoo '' "${_fd}")"  "$(_hyp_distro_menu_cell 6 void '' "${_fd}")"
	else
		printf '  %-7s | %s %s
'    "Debian" "$(_hyp_distro_menu_cell 1 debian '*' "${_fd}")" "$(_hyp_distro_menu_cell 2 devuan '' "${_fd}")"
		printf '  %-7s | %s %s %s
' "RedHat" "$(_hyp_distro_menu_cell 3 rocky '' "${_fd}")"   "$(_hyp_distro_menu_cell 4 almalinux '' "${_fd}")" "$(_hyp_distro_menu_cell 5 fedora '' "${_fd}")"
		printf '  %-7s | %s %s
'    "Arch"   "$(_hyp_distro_menu_cell 6 arch '' "${_fd}")"    "$(_hyp_distro_menu_cell 7 artix '' "${_fd}")"
		printf '  %-7s | %s %s
'    "Musl"   "$(_hyp_distro_menu_cell 8 alpine '' "${_fd}")"  "$(_hyp_distro_menu_cell 9 chimera '' "${_fd}")"
		printf '  %-7s | %s %s
'    "Outras" "$(_hyp_distro_menu_cell 10 gentoo '' "${_fd}")" "$(_hyp_distro_menu_cell 11 void '' "${_fd}")"
	fi
}

_hyp_vm_require_or_prompt() {
	local _host_os="$1" _guest_id="$2" _label="$3" _vm_name="$4"
	local _explicit="${5:-${_hyp_target_explicit:-0}}" _desc="${_label}"
	[ -n "${_hyp_custom_name:-}" ] && _explicit=1
	if [ "${_guest_id}" = "lx" ] && [ -n "${_hyp_custom_distro:-}" ]; then
		_desc="${_label} ($(_hyp_distro_title "${_hyp_custom_distro}"))"
	fi
	_hyp_resolved_vm="${_vm_name}"
	_hyp_vm_exists "${_host_os}" "${_vm_name}" "${_guest_id}" && return 0
	local _confirm_msg="" _hint_cmd="${_guest_id} create"
	if [ "${_explicit}" -eq 1 ]; then
		_ui_warn "VM ${_desc} ('${_vm_name}') ainda não existe neste host."
		_confirm_msg="Deseja criar e provisionar '${_vm_name}' agora?"
		_hint_cmd="${_guest_id} -n ${_vm_name} create"
	else
		_ui_warn "Nenhuma VM ${_desc} encontrada neste host."
		_confirm_msg="Deseja criar e provisionar uma VM ${_desc} agora?"
	fi
	if _hyp_is_interactive; then
		if _ui_confirm "${_confirm_msg}"; then
			if [ "${_guest_id}" = "lx" ] && [ -z "${_hyp_custom_distro:-}" ] && [ "${_explicit}" -eq 0 ]; then
				local _d_ans=""
				_hyp_distro_menu_render "full" 2 >&2
				_ui_prompt _d_ans "Distro [1-11, padrão=1]: " "1" || _d_ans="1"
				case "${_d_ans}" in
					2|devuan)         _hyp_custom_distro="devuan";    _vm_name="${DEVUAN_VM_NAME:-devuan}" ;;
					3|rocky)          _hyp_custom_distro="rocky";     _vm_name="${ROCKY_VM_NAME:-rocky}" ;;
					4|alma|almalinux) _hyp_custom_distro="almalinux"; _vm_name="${ALMALINUX_VM_NAME:-almalinux}" ;;
					5|fedora)         _hyp_custom_distro="fedora";    _vm_name="${FEDORA_VM_NAME:-fedora}" ;;
					6|arch)           _hyp_custom_distro="arch";      _vm_name="${ARCH_VM_NAME:-arch}" ;;
					7|artix)          _hyp_custom_distro="artix";     _vm_name="${ARTIX_VM_NAME:-artix}" ;;
					8|alpine)         _hyp_custom_distro="alpine";    _vm_name="${ALPINE_VM_NAME:-alpine}" ;;
					9|chimera)        _hyp_custom_distro="chimera";   _vm_name="${CHIMERA_VM_NAME:-chimera}" ;;
					10|gentoo)        _hyp_custom_distro="gentoo";    _vm_name="${GENTOO_VM_NAME:-gentoo}" ;;
					11|void)          _hyp_custom_distro="void";      _vm_name="${VOID_VM_NAME:-void}" ;;
					*)                _hyp_custom_distro="debian";    _vm_name="${LINUX_VM_NAME:-debian}" ;;
				esac
			fi
			_hyp_resolved_vm="${_vm_name}"
			if _hyp_vm_exists "${_host_os}" "${_vm_name}" "${_guest_id}"; then
				_ui_info "VM ${_label} '${_vm_name}' já existe neste host; reutilizando." >&2
				return 0
			fi
			if [ -n "${_hyp_custom_distro:-}" ]; then
				_hyp_vm_run_create "${_guest_id}" --name "${_vm_name}" --distro "${_hyp_custom_distro}"
			else
				_hyp_vm_run_create "${_guest_id}" --name "${_vm_name}"
			fi
			return $?
		fi
		if [ "${_explicit}" -eq 1 ]; then
			_ui_info "Execute '${_hint_cmd}' quando quiser criar esta VM." >&2
		else
			_ui_info "Execute '${_hint_cmd}' quando quiser criar uma VM ${_desc}." >&2
		fi
		return 1
	fi
	if [ "${_explicit}" -eq 1 ]; then
		_ui_info "Execute '${_hint_cmd}' para criar e provisionar esta VM." >&2
	else
		_ui_info "Execute '${_hint_cmd}' para criar e provisionar uma VM ${_desc}." >&2
	fi
	return 1
}

_hyp_vm_require_existing() {
	local _host_os="$1" _guest_id="$2" _label="$3" _vm_name="$4"
	local _explicit="${5:-${_hyp_target_explicit:-0}}" _desc="${_label}"
	[ -n "${_hyp_custom_name:-}" ] && _explicit=1
	if [ "${_guest_id}" = "lx" ] && [ -n "${_hyp_custom_distro:-}" ]; then
		_desc="${_label} ($(_hyp_distro_title "${_hyp_custom_distro}"))"
	fi
	_hyp_vm_exists "${_host_os}" "${_vm_name}" "${_guest_id}" && return 0
	if [ "${_explicit}" -eq 1 ]; then
		_ui_warn "VM ${_desc} ('${_vm_name}') não existe neste host (nada a fazer)."
		_ui_info "Execute '${_guest_id} -n ${_vm_name} create' para criar esta VM." >&2
	else
		_ui_warn "Nenhuma VM ${_desc} encontrada neste host (nada a fazer)."
		_ui_info "Execute '${_guest_id} create' para criar uma VM ${_desc}." >&2
	fi
	return 1
}

_hyp_vm_match_candidate() {
	_hyp_py listing match-vm -- "${1:-}" "${2:-}" "${_hyp_custom_distro:-}"
}

_hyp_vm_list_candidates() {
	local _host_os="$1" _guest_id="$2" _raw="" _vroot="" _vdir="" _zds="" _zmp="" _ps_exe=""
	case "${_host_os}" in
		linux)
			command -v virsh > "/dev/null" 2>&1 || return 0
			_raw="$(LC_ALL=C _hyp_virsh_cmd list --all 2> "/dev/null" | _hyp_py listing virsh-names || true)"
			;;
		freebsd)
			if command -v vm > "/dev/null" 2>&1; then
				_raw="$({ _as_root vm list 2> "/dev/null" || vm list 2> "/dev/null" || true; } | _hyp_py listing vm-list-names || true)"
			fi
			if [ -z "${_raw}" ]; then
				if [ -z "${VM_ROOT:-}" ] && command -v sysrc > "/dev/null" 2>&1; then
					_vdir="$(sysrc -qn vm_dir 2> "/dev/null" || true)"
					case "${_vdir}" in
						zfs:*)
							_zds="${_vdir#zfs:}"
							_zmp="$(zfs get -H -o value mountpoint "${_zds}" 2> "/dev/null" || true)"
							;;
					esac
				fi
				_vroot="$(_hyp_py defaults resolve-vm-dir -- "${_vdir}" "${_zmp}")"
				if _raw="$(_hyp_flua_exec vm-dirs "${_vroot}" 2> "/dev/null")"; then
					:
				else
					_raw="$(_hyp_py listing vm-dirs -- "${_vroot}" || true)"
				fi
			fi
			;;
		openbsd)
			_raw="$({
				if command -v vmctl > "/dev/null" 2>&1; then
					_as_root vmctl status 2> "/dev/null" | _hyp_py listing vmctl-names || true
				fi
				if [ -r /etc/vm.conf ]; then
					_hyp_py listing vm-conf-names < /etc/vm.conf 2> "/dev/null" || true
				fi
			})"
			;;
		macos|netbsd)
			if [ "${_host_os}" = "macos" ] && [ "${_guest_id}" = "mx" ]; then
				if command -v lume > "/dev/null" 2>&1; then
					_raw="$(lume ls 2> "/dev/null" | _hyp_py listing lume-names || true)"
				elif command -v tart > "/dev/null" 2>&1; then
					_raw="$(tart list 2> "/dev/null" | _hyp_py listing tart-names || true)"
				fi
			else
				_raw="$(_hyp_py listing qemu-dirs -- "${XDG_DATA_HOME:-${HOME}/.local/share}/vms" || true)"
			fi
			;;
		illumos)
			if command -v zadm > "/dev/null" 2>&1; then
				_raw="$(_as_root zadm list 2> "/dev/null" | _hyp_py listing zadm-bhyve-names || true)"
			elif command -v zoneadm > "/dev/null" 2>&1; then
				_raw="$(zoneadm list -cp 2> "/dev/null" | _hyp_py listing zoneadm-bhyve-names || true)"
			fi
			;;
		windows)
			_ps_exe="$(_hyp_find_pwsh || true)"
			[ -n "${_ps_exe}" ] || return 0
			_raw="$("${_ps_exe}" -NoProfile -ExecutionPolicy Bypass -Command "Get-VM | ForEach-Object { \$_.Name }" 2> "/dev/null" | tr -d '\r')"
			;;
	esac
	[ -n "${_raw}" ] || return 0
	printf '%s\n' "${_raw}" | _hyp_py listing filter-vm-candidates -- "${_guest_id}" "${_hyp_custom_distro:-}"
}

_hyp_vm_pick_target() {
	local _host_os="$1" _guest_id="$2" _default_name="$3" _prompt_label="${4:-Qual VM usar?}"
	local _cands="" _hyp_picked_item="" _hyp_picked_count=0 _hyp_was_picked=0
	_hyp_picked_vm="${_default_name}"
	_hyp_vm_was_picked=0
	[ -n "${_hyp_custom_name:-}" ] && return 0
	_cands="$(_hyp_vm_list_candidates "${_host_os}" "${_guest_id}")"
	[ -n "${_cands}" ] || return 0
	_hyp_pick_from_list "VMs" "${_guest_id}" "${_prompt_label}" "${_cands}" "${_default_name}" || return 1
	_hyp_picked_vm="${_hyp_picked_item}"
	_hyp_vm_was_picked="${_hyp_was_picked}"
	return 0
}

_hyp_vm_pick_destroy_target() {
	_hyp_vm_pick_target "$1" "$2" "$3" "Qual VM remover?"
}

### ================================
### PROVISIONAMENTO MODULAR
### ================================
_hyp_validate_share_dir() { _hyp_py_val defaults validate-share-dir -- "${1:-}" "${2:-rw}"; }
_hyp_prov_reset()         { _hyp_py_eval profile reset; }
_hyp_prov_valid_setup()   { _hyp_py_eval profile valid-setup -- "${1:-}"; }
_hyp_prov_apply_setup()   { _hyp_py_eval profile apply-setup -- "${1:-}"; }
_hyp_prov_apply_with()    { _hyp_py_eval profile apply-with -- "${1:-}"; }
_hyp_prov_parse_args()    { _hyp_py_eval profile parse -- "$@"; }

_hyp_prov_prompt() {
	if [ "${_hyp_prov_explicit}" -eq 1 ] || [ "${_hyp_prov_vault}" -eq 1 ]; then
		return 0
	fi
	_hyp_is_interactive || return 0
	local _ans="" _norm=""
	_ui_info "Componentes (${1:-container}):"
	_ui_prompt _ans "Shell? [S/n]: " "s" || _ans="s"
	case "${_ans}" in [nN]*) _hyp_prov_shell=0 ;; *) _hyp_prov_shell=1 ;; esac
	_ui_prompt _ans "Setup? [S/n]: " "s" || _ans="s"
	case "${_ans}" in
		[nN]*) _hyp_prov_setup_clone=0; _hyp_prov_setup_run="" ;;
		*)
			_hyp_prov_setup_clone=1; _hyp_prov_setup_run=""
			printf '  Receita (número, nome ou CSV ex: dev,icpc):\n' >&2
			printf '    Padrão:      0) %-15s\n' "nenhuma (padrão)" >&2
			printf '    Base:        1) %-15s  2) %-15s\n' "base" "server" >&2
			printf '    Derivadas:   3) %-15s  4) %-15s  5) %-15s\n' "dev" "icpc" "contest" >&2
			printf '                 6) %-15s  7) %-15s  8) %-15s\n' "ai" "security" "workspace" >&2
			_ui_prompt _ans "  ↳ Receita [0]: " "0" || _ans="0"
			if _norm="$(_hyp_py profile normalize-setup -- "${_ans}" 2> "/dev/null")"; then
				_hyp_prov_setup_run="${_norm}"
			else
				_ui_warn "Receita '${_ans}' inválida; mantendo nenhuma."
				_hyp_prov_setup_run=""
			fi
			;;
	esac
	_ui_prompt _ans "Profile? [S/n]: " "s" || _ans="s"
	case "${_ans}" in [nN]*) _hyp_prov_profile=0 ;; *) _hyp_prov_profile=1 ;; esac
	_ui_prompt _ans "Vault? [s/N]: " "n" || _ans="n"
	case "${_ans}" in [sSyY]*) _hyp_prov_vault=1 ;; *) _hyp_prov_vault=0 ;; esac
	_ui_prompt _ans "Editors? [s/N]: " "n" || _ans="n"
	case "${_ans}" in
		[sSyY]*)
			printf '  Editores (Enter = all | número, nome ou CSV ex: vim,neovim):\n' >&2
			printf '    0) %-10s 1) %-10s 2) %-10s 3) %-10s 4) %-10s\n' "all" "emacs" "helix" "neovim" "vim" >&2
			_ui_prompt _ans "  ↳ Editores [all]: " "all" || _ans="all"
			if _norm="$(_hyp_py profile normalize-editors -- "${_ans:-all}" 2> "/dev/null")"; then
				_hyp_prov_editors="${_norm}"
			else
				_ui_warn "Editor '${_ans}' inválido; mantendo all."
				_hyp_prov_editors="all"
			fi
			;;
		*) _hyp_prov_editors="" ;;
	esac
	return 0
}

_hyp_prov_find_vault_dir() { _hyp_py defaults find-vault-dir; }

_hyp_prov_container_vault_push() {
	local _engine="$1" _target="$2" _dst="$3" _owner="${4:-root}" _home="${5:-}"
	local _src="" _tmp_bare="" _tmp_b="" _vkey=""
	_src="$(_hyp_prov_find_vault_dir || true)"
	if [ -z "${_src}" ]; then
		_tmp_bare="$(mktemp -d "${TMPDIR:-/tmp}/vault-bare-XXXXXX")"
		chmod 0700 "${_tmp_bare}"
		if { command -v gh > "/dev/null" 2>&1 && gh repo clone "GabrielFrigo4/vault" "${_tmp_bare}" -- --bare > "/dev/null" 2>&1; } || \
			git clone --bare "git@github.com:GabrielFrigo4/vault.git" "${_tmp_bare}" > "/dev/null" 2>&1; then
			_src="${_tmp_bare}"
		else
			rm -rf "${_tmp_bare}"
			_tmp_bare=""
		fi
	fi
	if [ -z "${_src}" ]; then
		_ui_warn "Vault não encontrado localmente e clone remoto indisponível; execute 'vlt' dentro do container quando tiver acesso."
		return 0
	fi
	_tmp_b="$(mktemp "${TMPDIR:-/tmp}/vault-XXXXXX.bundle")"
	chmod 0600 "${_tmp_b}"
	if ! git -C "${_src}" bundle create "${_tmp_b}" HEAD > "/dev/null" 2>&1; then
		if ! git -C "${_src}" bundle create "${_tmp_b}" --all > "/dev/null" 2>&1; then
			rm -f "${_tmp_b}"
			[ -n "${_tmp_bare}" ] && rm -rf "${_tmp_bare}"
			_ui_warn "Não foi possível empacotar o Vault; execute 'vlt' dentro do container quando tiver acesso."
			return 0
		fi
	fi
	[ -n "${_tmp_bare}" ] && rm -rf "${_tmp_bare}"
	_ui_sub "Transferindo clone isolado do Vault para '${_target}' (${_dst})..."
	local _cmd='set -eu; umask 077; _d="$1"; _o="${2:-root}"; _h="${3:-}"; if [ -z "${_h}" ]; then _h="$(while IFS=: read -r _u _ _ _ _ _hd _; do [ "${_u}" = "${_o}" ] && { printf "%s" "${_hd}"; break; }; done < /etc/passwd 2> "/dev/null" || true)"; fi; [ -n "${_h}" ] || { if [ "${_o}" = "root" ]; then _h="/root"; else _h="/home/${_o}"; fi; }; mkdir -p "${_d%/*}" /tmp; if [ "${_o}" = "root" ]; then chmod 0700 "${_d%/*}" 2> "/dev/null" || true; else chown "${_o}" "${_h}/.local" "${_d%/*}" 2> "/dev/null" || true; fi; cat > /tmp/.vault.bundle; chmod 0600 /tmp/.vault.bundle; rm -rf "${_d}"; git clone /tmp/.vault.bundle "${_d}" > "/dev/null" 2>&1; chmod 0700 "${_d}"; git -C "${_d}" remote set-url origin git@github.com:GabrielFrigo4/vault.git; if [ "${_o}" != "root" ]; then chown -R "${_o}" "${_d}" 2> "/dev/null" || true; fi; rm -f /tmp/.vault.bundle'
	_hyp_ct_sh_exec "${_engine}" "${_target}" "${_cmd}" "${_dst}" "${_owner}" "${_home}" < "${_tmp_b}"
	rm -f "${_tmp_b}"
	_vkey="$(_hyp_py defaults find-vault-key || true)"
	if [ -n "${_vkey}" ]; then
		_ui_sub "Transferindo vault.key (0700/0600) e destravando Vault em '${_target}'..."
		local _kcmd='set -eu; umask 077; _d="$1"; _o="${2:-root}"; _h="${3:-}"; if [ -z "${_h}" ]; then _h="$(while IFS=: read -r _u _ _ _ _ _hd _; do [ "${_u}" = "${_o}" ] && { printf "%s" "${_hd}"; break; }; done < /etc/passwd 2> "/dev/null" || true)"; fi; [ -n "${_h}" ] || { if [ "${_o}" = "root" ]; then _h="/root"; else _h="/home/${_o}"; fi; }; _kd="${_h}/.config/vault"; mkdir -p "${_kd}"; chmod 0700 "${_kd}"; cat > "${_kd}/vault.key"; chmod 0600 "${_kd}/vault.key"; if [ "${_o}" != "root" ]; then chown "${_o}" "${_h}/.config" 2> "/dev/null" || true; chown -R "${_o}" "${_kd}" 2> "/dev/null" || true; fi; if [ -e "${_d}/.git" ] && command -v git-crypt > "/dev/null" 2>&1; then if [ "${_o}" != "root" ]; then HOME="${_h}" USER="${_o}" LOGNAME="${_o}" _VD="${_d}" _VK="${_kd}/vault.key" su "${_o}" -c "cd \"${_VD}\" && git-crypt unlock \"${_VK}\"" > "/dev/null" 2>&1 || true; chown -R "${_o}" "${_d}" 2> "/dev/null" || true; else (cd "${_d}" && git-crypt unlock "${_kd}/vault.key") > "/dev/null" 2>&1 || true; fi; fi'
		_hyp_ct_sh_exec "${_engine}" "${_target}" "${_kcmd}" "${_dst}" "${_owner}" "${_home}" < "${_vkey}"
		_ui_ok "Vault clonado e destravado em '${_dst}'!"
		return 0
	fi
	_ui_info "Vault clonado em '${_dst}' (protegido). Copie vault.key ou use 'vlt' para destravar segredos."
	return 0
}

### ================================
### LISTAGEM EM TABELA
### ================================
_hyp_print_table_header() {
	if [ "${1:-0}" = "1" ]; then
		_hyp_py listing table-header -- --icons
	else
		_hyp_py listing table-header
	fi
}
_hyp_guess_vm_type()      { _hyp_py defaults guess-vm-type -- "${1:-}"; }

_hyp_list_vms_rows() {
	local _host_os="$1" _filter="${2:-all}" _icons="${3:-0}"
	local _name="" _state="" _type="" _ip="" _d="" _vms_root=""
	local _iflag=""
	[ "${_icons}" = "1" ] && _iflag="--icons"
	case "${_host_os}" in
		illumos)
			command -v zoneadm > "/dev/null" 2>&1 || return 0
			if [ -n "${_iflag}" ]; then
				zoneadm list -cp 2> "/dev/null" | _hyp_py listing format-vms -- --icons illumos "${_filter}" illumos
			else
				zoneadm list -cp 2> "/dev/null" | _hyp_py listing format-vms -- illumos "${_filter}" illumos
			fi
			;;
		freebsd)
			command -v vm > "/dev/null" 2>&1 || return 0
			if [ -n "${_iflag}" ]; then
				{ _as_root vm list 2> "/dev/null" || vm list 2> "/dev/null" || true; } | _hyp_py listing format-vms -- --icons freebsd "${_filter}" freebsd
			else
				{ _as_root vm list 2> "/dev/null" || vm list 2> "/dev/null" || true; } | _hyp_py listing format-vms -- freebsd "${_filter}" freebsd
			fi
			;;
		linux)
			command -v virsh > "/dev/null" 2>&1 || return 0
			_hyp_virsh_cmd list --all 2> "/dev/null" | _hyp_py listing virsh-pairs | while IFS='|' read -r _name _state; do
				_type="$(_hyp_guess_vm_type "${_name}")"
				[ "${_filter}" != "all" ] && [ "${_type}" != "${_filter}" ] && continue
				_ip="$(_hyp_resolve_kvm_ip "${_name}" "-" 2> "/dev/null" || echo "-")"
				if [ -n "${_iflag}" ]; then
					_hyp_py listing format-row -- --icons "${_name}" "${_type}" "kvm" "${_state}" "${_ip:-"-"}" "libvirt"
				else
					_hyp_py listing format-row -- "${_name}" "${_type}" "kvm" "${_state}" "${_ip:-"-"}" "libvirt"
				fi
			done
			;;
		openbsd)
			command -v vmctl > "/dev/null" 2>&1 || return 0
			if [ -n "${_iflag}" ]; then
				_as_root vmctl status 2> "/dev/null" | _hyp_py listing format-vms -- --icons openbsd "${_filter}" openbsd
			else
				_as_root vmctl status 2> "/dev/null" | _hyp_py listing format-vms -- openbsd "${_filter}" openbsd
			fi
			;;
		macos|netbsd|windows)
			_vms_root="${XDG_DATA_HOME:-${HOME}/.local/share}/vms"
			_hyp_py listing qemu-dirs -- "${_vms_root}" | while IFS= read -r _name; do
				[ -n "${_name}" ] || continue
				_type="$(_hyp_guess_vm_type "${_name}")"
				[ "${_filter}" != "all" ] && [ "${_type}" != "${_filter}" ] && continue
				_d="${_vms_root}/${_name}"
				_state="stopped"
				if [ -f "${_d}/qemu.pid" ]; then
					_qpid="$(cat "${_d}/qemu.pid" 2> "/dev/null" || echo 0)"
					if kill -0 "${_qpid}" 2> "/dev/null" || { [ "${_host_os}" = "windows" ] && command -v tasklist.exe > "/dev/null" 2>&1 && MSYS2_ARG_CONV_EXCL="*" tasklist.exe /FI "PID eq ${_qpid}" /NH 2> "/dev/null" | grep -Eq "(^|[[:space:]])${_qpid}([[:space:]]|$)"; }; then
						_state="running"
					fi
				fi
				if [ -n "${_iflag}" ]; then
					_hyp_py listing format-row -- --icons "${_name}" "${_type}" "qemu" "${_state}" "127.0.0.1" "userland"
				else
					_hyp_py listing format-row -- "${_name}" "${_type}" "qemu" "${_state}" "127.0.0.1" "userland"
				fi
			done
			;;
	esac
}

_hyp_list_containers_rows() {
	local _host_os="$1" _filter="${2:-all}" _icons="${3:-0}"
	local _name="" _state="" _ip="" _ldistro="" _d=""
	local _iflag=""
	[ "${_icons}" = "1" ] && _iflag="--icons"
	case "${_host_os}" in
		freebsd)
			if { [ "${_filter}" = "all" ] || [ "${_filter}" = "fbc" ]; } && command -v bastille > "/dev/null" 2>&1; then
				if [ -n "${_iflag}" ]; then
					{ _as_root bastille list all 2> "/dev/null" || bastille list all 2> "/dev/null" || true; } \
						| _hyp_py listing format-containers -- --icons bastille "${_filter}"
				else
					{ _as_root bastille list all 2> "/dev/null" || bastille list all 2> "/dev/null" || true; } \
						| _hyp_py listing format-containers -- bastille "${_filter}"
				fi
			fi
			if [ "${_filter}" = "all" ] || [ "${_filter}" = "lxc" ]; then
				_hyp_list_linux_jails "/compat/linux-jails" | while IFS= read -r _name; do
					[ -n "${_name}" ] || continue
					_d="/compat/linux-jails/${_name}"
					_state="stopped"
					_hyp_jail_running "${_name}" && _state="running"
					_ip="-"
					[ -f "${_d}/.lxc-ip" ] && _ip="$(cat "${_d}/.lxc-ip" 2> "/dev/null" || echo "-")"
					_ldistro="$(_hyp_linux_jail_distro "${_d}")"
					if [ -n "${_iflag}" ]; then
						_hyp_py listing format-row -- --icons "${_name}" "lxc" "linuxul" "${_state}" "${_ip}" "${_ldistro}"
					else
						_hyp_py listing format-row -- "${_name}" "lxc" "linuxul" "${_state}" "${_ip}" "${_ldistro}"
					fi
				done
			fi
			;;
		illumos)
			command -v zoneadm > "/dev/null" 2>&1 || return 0
			if [ -n "${_iflag}" ]; then
				zoneadm list -cp 2> "/dev/null" | _hyp_py listing format-containers -- --icons zoneadm "${_filter}"
			else
				zoneadm list -cp 2> "/dev/null" | _hyp_py listing format-containers -- zoneadm "${_filter}"
			fi
			;;
		linux)
			[ "${_filter}" != "all" ] && [ "${_filter}" != "lxc" ] && return 0
			command -v incus > "/dev/null" 2>&1 || return 0
			if [ -n "${_iflag}" ]; then
				LC_ALL=C incus list -c ns4 --format csv 2> "/dev/null" | _hyp_py listing format-containers -- --icons incus "${_filter}"
			else
				LC_ALL=C incus list -c ns4 --format csv 2> "/dev/null" | _hyp_py listing format-containers -- incus "${_filter}"
			fi
			;;
	esac
}

_hyp_list_vms_table() {
	local _host_os="$1" _filter="${2:-all}" _rows="" _icons=0
	command -v _ui_has_icons > "/dev/null" 2>&1 && _ui_has_icons 1 && _icons=1
	_rows="$(_hyp_list_vms_rows "${_host_os}" "${_filter}" "${_icons}")"
	if [ -z "${_rows}" ]; then
		_ui_info "Nenhuma VM encontrada (filtro: ${_filter})."
		return 0
	fi
	_hyp_print_table_header "${_icons}"
	printf '%s\n' "${_rows}"
}

_hyp_list_containers_table() {
	local _host_os="$1" _filter="${2:-all}" _rows="" _icons=0
	command -v _ui_has_icons > "/dev/null" 2>&1 && _ui_has_icons 1 && _icons=1
	_rows="$(_hyp_list_containers_rows "${_host_os}" "${_filter}" "${_icons}")"
	if [ -z "${_rows}" ]; then
		_ui_info "Nenhum container encontrado (filtro: ${_filter})."
		return 0
	fi
	_hyp_print_table_header "${_icons}"
	printf '%s\n' "${_rows}"
}

_hyp_list_all_table() {
	local _host_os="$(_hyp_get_os)" _virt_env="$(_hyp_get_virt_env)"
	local _rows="" _vm_rows="" _ct_rows="" _icons=0
	command -v _ui_has_icons > "/dev/null" 2>&1 && _ui_has_icons 1 && _icons=1
	[ "${_virt_env}" = "bare-metal" ] && _vm_rows="$(_hyp_list_vms_rows "${_host_os}" "all" "${_icons}")"
	[ "${_virt_env}" != "container" ] && _ct_rows="$(_hyp_list_containers_rows "${_host_os}" "all" "${_icons}")"
	if [ -n "${_vm_rows}" ] && [ -n "${_ct_rows}" ]; then
		_rows="$(printf '%s\n%s' "${_vm_rows}" "${_ct_rows}")"
	else
		_rows="${_vm_rows}${_ct_rows}"
	fi
	if [ -z "${_rows}" ]; then
		_ui_info "Nenhuma VM ou container encontrado neste host (${_host_os})."
		return 0
	fi
	_hyp_print_table_header "${_icons}"
	printf '%s\n' "${_rows}"
}
