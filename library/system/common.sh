# ----------------------------------------------------------------
# Library: System Module Common Python Bridge & Guard Helpers
# ----------------------------------------------------------------

_SHELL_SYSTEM_COMMON_LOADED=1

### ================================
### BRIDGE PYTHON INTERNO
### ================================
_sys_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$@"
	else
		printf 'ERRO: %s\n' "$*" >&2
	fi
}

_sys_py_dir() {
	if [ -n "${_SYS_DIR:-}" ] && [ -d "${_SYS_DIR}/_sys" ]; then
		printf '%s\n' "${_SYS_DIR}"
		return 0
	fi
	_sysc_cand=""
	for _sysc_cand in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/system}" \
		"${_repo:+${_repo}/library/system}" \
		"./library/system" \
		"/usr/local/share/shell/library/system" \
		"${HOME:+${HOME}/.local/share/shell/library/system}" \
		"${HOME:+${HOME}/.config/shell/library/system}" \
		"${HOME:+${HOME}/.shell/library/system}"; do
		if [ -n "${_sysc_cand}" ] && [ -d "${_sysc_cand}/_sys" ]; then
			(cd "${_sysc_cand}" 2> "/dev/null" && pwd) || printf '%s\n' "${_sysc_cand}"
			unset _sysc_cand
			return 0
		fi
	done
	unset _sysc_cand
	return 1
}

_sys_find_python_runtime_sh() {
	_sysc_ws="${WORKSPACE_DIR:-${HOME}/Workspace}"
	_sysc_wh=""
	_sysc_rt_cand=""
	if [ -n "${USERPROFILE:-}" ] && command -v cygpath > "/dev/null" 2>&1; then
		_sysc_wh="$(cygpath -u "${USERPROFILE}" 2> "/dev/null" || true)"
	fi
	for _sysc_rt_cand in \
		"${SETUP_DIR:+${SETUP_DIR}/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/.local/share/setup/common/cli/python-runtime.sh}" \
		"${_sysc_wh:+${_sysc_wh}/.local/share/setup/common/cli/python-runtime.sh}" \
		"${_sysc_ws}/Environment/Setup/common/cli/python-runtime.sh" \
		"${HOME:+${HOME}/Workspace/Environment/Setup/common/cli/python-runtime.sh}" \
		"${_sysc_wh:+${_sysc_wh}/Workspace/Environment/Setup/common/cli/python-runtime.sh}" \
		"/usr/local/share/setup/common/cli/python-runtime.sh" \
		"${HOME:+${HOME}/.config/setup/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/.setup/common/cli/python-runtime.sh}"; do
		if [ -n "${_sysc_rt_cand}" ] && [ -f "${_sysc_rt_cand}" ]; then
			printf '%s\n' "${_sysc_rt_cand}"
			unset _sysc_ws _sysc_wh _sysc_rt_cand
			return 0
		fi
	done
	unset _sysc_ws _sysc_wh _sysc_rt_cand
	return 1
}

_sys_py_ok() {
	[ -n "${1:-}" ] && [ -x "${1:-}" ] && "$1" -B -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" > "/dev/null" 2>&1
}

_sys_find_python3() {
	_sysc_bin=""
	_sysc_brew=""
	_sysc_bin="$(command -v python3 2> "/dev/null" || true)"
	if _sys_py_ok "${_sysc_bin}"; then
		printf '%s\n' "${_sysc_bin}"
		unset _sysc_bin _sysc_brew
		return 0
	fi
	if [ "$(command uname -s 2> "/dev/null" || true)" = "Darwin" ]; then
		if command -v brew > "/dev/null" 2>&1; then
			_sysc_brew="$(brew --prefix 2> "/dev/null" || true)"
		fi
		for _sysc_bin in \
			"${_sysc_brew:+${_sysc_brew}/bin/python3}" \
			"${_sysc_brew:+${_sysc_brew}/opt/python/libexec/bin/python3}" \
			"/opt/homebrew/bin/python3" \
			"/opt/homebrew/opt/python/libexec/bin/python3" \
			"/usr/local/bin/python3" \
			"/usr/local/opt/python/libexec/bin/python3"; do
			if _sys_py_ok "${_sysc_bin}"; then
				printf '%s\n' "${_sysc_bin}"
				unset _sysc_bin _sysc_brew
				return 0
			fi
		done
	fi
	unset _sysc_bin _sysc_brew
	return 1
}

_sys_ensure_python3() {
	if [ -n "${_SYS_PY:-}" ] && _sys_py_ok "${_SYS_PY}"; then
		return 0
	fi
	_sysc_py_bin="$(_sys_find_python3 || true)"
	if [ -n "${_sysc_py_bin}" ]; then
		_SYS_PY="${_sysc_py_bin}"
		unset _sysc_py_bin
		return 0
	fi
	_sysc_py_rt="$(_sys_find_python_runtime_sh || true)"
	if [ -n "${_sysc_py_rt}" ]; then
		sh "${_sysc_py_rt}" >&2 || {
			unset _sysc_py_bin _sysc_py_rt
			return 1
		}
		_sysc_py_bin="$(_sys_find_python3 || true)"
		if [ -n "${_sysc_py_bin}" ]; then
			_SYS_PY="${_sysc_py_bin}"
			unset _sysc_py_bin _sysc_py_rt
			return 0
		fi
	fi
	_sysc_py_cur="$(command -v python3 2> "/dev/null" || true)"
	if [ -n "${_sysc_py_cur}" ]; then
		_sysc_py_ver="$("${_sysc_py_cur}" -B -c "import sys; print('.'.join(map(str, sys.version_info[:3])))" 2> "/dev/null" || printf 'desconhecida')"
		_sys_err "python3 >= 3.11 requerido; encontrado ${_sysc_py_ver}."
	else
		_sys_err "python3 >= 3.11 não encontrado e 'common/cli/python-runtime.sh' indisponível."
	fi
	unset _sysc_py_bin _sysc_py_rt _sysc_py_cur _sysc_py_ver
	return 1
}

_sys_py_raw() {
	if [ -z "${_SYS_DIR:-}" ] || [ ! -d "${_SYS_DIR}/_sys" ]; then
		_SYS_DIR="$(_sys_py_dir || true)"
		if [ -z "${_SYS_DIR}" ]; then
			_sys_err "Módulo interno '_sys' não encontrado em library/system."
			return 1
		fi
	fi
	env PYTHONPATH="${_SYS_DIR}" PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all \
		${FREEBSD_LINUX_VM+"FREEBSD_LINUX_VM=${FREEBSD_LINUX_VM}"} \
		${FREEBSD_LINUX_ZVOL+"FREEBSD_LINUX_ZVOL=${FREEBSD_LINUX_ZVOL}"} \
		${HOME+"HOME=${HOME}"} \
		${LANG+"LANG=${LANG}"} \
		${LC_ALL+"LC_ALL=${LC_ALL}"} \
		${LC_RAW_TTY+"LC_RAW_TTY=${LC_RAW_TTY}"} \
		${LOCALAPPDATA+"LOCALAPPDATA=${LOCALAPPDATA}"} \
		${NO_COLOR+"NO_COLOR=${NO_COLOR}"} \
		${NO_ICONS+"NO_ICONS=${NO_ICONS}"} \
		${PATH+"PATH=${PATH}"} \
		${PORTSDIR+"PORTSDIR=${PORTSDIR}"} \
		${RAW_TTY+"RAW_TTY=${RAW_TTY}"} \
		${RESTORE_BACKEND_OVERRIDE+"RESTORE_BACKEND_OVERRIDE=${RESTORE_BACKEND_OVERRIDE}"} \
		${RESTORE_BTRFS_DIR+"RESTORE_BTRFS_DIR=${RESTORE_BTRFS_DIR}"} \
		${RESTORE_WIN_ADMIN_OVERRIDE+"RESTORE_WIN_ADMIN_OVERRIDE=${RESTORE_WIN_ADMIN_OVERRIDE}"} \
		${SETUP_DIR+"SETUP_DIR=${SETUP_DIR}"} \
		${SHELL_VIRT_ENV_OVERRIDE+"SHELL_VIRT_ENV_OVERRIDE=${SHELL_VIRT_ENV_OVERRIDE}"} \
		${TERM+"TERM=${TERM}"} \
		${TZ+"TZ=${TZ}"} \
		${UNIVERSAL_RAW_TTY+"UNIVERSAL_RAW_TTY=${UNIVERSAL_RAW_TTY}"} \
		${USER+"USER=${USER}"} \
		${USERPROFILE+"USERPROFILE=${USERPROFILE}"} \
		${WIFI_COUNTRY+"WIFI_COUNTRY=${WIFI_COUNTRY}"} \
		${WIFIBOX_IPV6+"WIFIBOX_IPV6=${WIFIBOX_IPV6}"} \
		${WORKSPACE_DIR+"WORKSPACE_DIR=${WORKSPACE_DIR}"} \
		"${_SYS_PY:-python3}" -B -m _sys.cli "$@"
}

_sys_py() {
	_sys_ensure_python3 || return 1
	_sys_py_raw "$@"
}

_sys_py_eval() {
	_sys_ensure_python3 || return 1
	_sysc_eval_out=""
	_sysc_eval_rc=0
	_sysc_eval_out="$(_sys_py_raw "$@" 2>&1)" || _sysc_eval_rc=$?
	if [ "${_sysc_eval_rc}" -ne 0 ]; then
		[ -n "${_sysc_eval_out}" ] && _sys_err "${_sysc_eval_out}"
		unset _sysc_eval_out
		return "${_sysc_eval_rc}"
	fi
	eval "${_sysc_eval_out}"
	_sysc_eval_rc=$?
	unset _sysc_eval_out
	return "${_sysc_eval_rc}"
}

### ================================
### HELPERS DE AMBIENTE
### ================================
_sys_get_os() {
	if command -v _detect_os > "/dev/null" 2>&1; then
		_detect_os
		return 0
	fi
	case "$(command uname -s 2> "/dev/null" || printf 'unknown')" in
		Linux*)                     printf 'linux\n' ;;
		FreeBSD*)                   printf 'freebsd\n' ;;
		OpenBSD*)                   printf 'openbsd\n' ;;
		NetBSD*)                    printf 'netbsd\n' ;;
		Darwin*)                    printf 'macos\n' ;;
		SunOS*)                     printf 'illumos\n' ;;
		MINGW*|MSYS*|CYGWIN*|*_NT*) printf 'windows\n' ;;
		*)                          printf 'unknown\n' ;;
	esac
}

_sys_get_virt_env() {
	if [ -n "${SHELL_VIRT_ENV_OVERRIDE:-}" ]; then
		printf '%s\n' "${SHELL_VIRT_ENV_OVERRIDE}"
	elif command -v _detect_virt_env > "/dev/null" 2>&1; then
		_detect_virt_env
	else
		printf 'bare-metal\n'
	fi
}
