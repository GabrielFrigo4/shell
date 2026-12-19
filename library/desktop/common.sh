# ----------------------------------------------------------------
# Library: Desktop Module Common Python Bridge & Guard Helpers
# ----------------------------------------------------------------

# shellcheck disable=SC2034
_SHELL_DESKTOP_COMMON_LOADED=1

### ================================
### BRIDGE PYTHON INTERNO
### ================================
_dsk_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$@"
	else
		printf 'ERRO: %s\n' "$*" >&2
	fi
}

_dsk_py_dir() {
	if [ -n "${_DSK_DIR:-}" ] && [ -d "${_DSK_DIR}/_desktop" ]; then
		printf '%s\n' "${_DSK_DIR}"
		return 0
	fi
	_dskc_cand=""
	for _dskc_cand in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/desktop}" \
		"${_repo:+${_repo}/library/desktop}" \
		"./library/desktop" \
		"/usr/local/share/shell/library/desktop" \
		"${HOME:+${HOME}/.local/share/shell/library/desktop}" \
		"${HOME:+${HOME}/.config/shell/library/desktop}" \
		"${HOME:+${HOME}/.shell/library/desktop}"; do
		if [ -n "${_dskc_cand}" ] && [ -d "${_dskc_cand}/_desktop" ]; then
			(cd "${_dskc_cand}" 2> "/dev/null" && pwd) || printf '%s\n' "${_dskc_cand}"
			unset _dskc_cand
			return 0
		fi
	done
	unset _dskc_cand
	return 1
}

_dsk_find_python_runtime_sh() {
	_dskc_ws="${WORKSPACE_DIR:-${HOME}/Workspace}"
	_dskc_wh=""
	_dskc_rt_cand=""
	if [ -n "${USERPROFILE:-}" ] && command -v cygpath > "/dev/null" 2>&1; then
		_dskc_wh="$(cygpath -u "${USERPROFILE}" 2> "/dev/null" || true)"
	fi
	for _dskc_rt_cand in \
		"${SETUP_DIR:+${SETUP_DIR}/common/cli/python-runtime.sh}" \
		"/usr/local/share/setup/common/cli/python-runtime.sh" \
		"${HOME:+${HOME}/.local/share/setup/common/cli/python-runtime.sh}" \
		"${_dskc_wh:+${_dskc_wh}/.local/share/setup/common/cli/python-runtime.sh}" \
		"${_dskc_ws}/Environment/Setup/common/cli/python-runtime.sh" \
		"${HOME:+${HOME}/Workspace/Environment/Setup/common/cli/python-runtime.sh}" \
		"${_dskc_wh:+${_dskc_wh}/Workspace/Environment/Setup/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/.config/setup/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/.setup/common/cli/python-runtime.sh}"; do
		if [ -n "${_dskc_rt_cand}" ] && [ -f "${_dskc_rt_cand}" ]; then
			printf '%s\n' "${_dskc_rt_cand}"
			unset _dskc_ws _dskc_wh _dskc_rt_cand
			return 0
		fi
	done
	unset _dskc_ws _dskc_wh _dskc_rt_cand
	return 1
}

_dsk_py_ok() {
	[ -n "${1:-}" ] && [ -x "${1:-}" ] && "$1" -B -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" > "/dev/null" 2>&1
}

_dsk_find_python3() {
	_dskc_bin=""
	_dskc_brew=""
	_dskc_bin="$(command -v python3 2> "/dev/null" || true)"
	if _dsk_py_ok "${_dskc_bin}"; then
		printf '%s\n' "${_dskc_bin}"
		unset _dskc_bin _dskc_brew
		return 0
	fi
	if [ "$(command uname -s 2> "/dev/null" || true)" = "Darwin" ]; then
		if command -v brew > "/dev/null" 2>&1; then
			_dskc_brew="$(brew --prefix 2> "/dev/null" || true)"
		fi
		for _dskc_bin in \
			"${_dskc_brew:+${_dskc_brew}/bin/python3}" \
			"${_dskc_brew:+${_dskc_brew}/opt/python/libexec/bin/python3}" \
			"/opt/homebrew/bin/python3" \
			"/opt/homebrew/opt/python/libexec/bin/python3" \
			"/usr/local/bin/python3" \
			"/usr/local/opt/python/libexec/bin/python3"; do
			if _dsk_py_ok "${_dskc_bin}"; then
				printf '%s\n' "${_dskc_bin}"
				unset _dskc_bin _dskc_brew
				return 0
			fi
		done
	fi
	unset _dskc_bin _dskc_brew
	return 1
}

_dsk_ensure_python3() {
	if [ -n "${_DSK_PY:-}" ] && _dsk_py_ok "${_DSK_PY}"; then
		return 0
	fi
	_dskc_py_bin="$(_dsk_find_python3 || true)"
	if [ -n "${_dskc_py_bin}" ]; then
		_DSK_PY="${_dskc_py_bin}"
		unset _dskc_py_bin
		return 0
	fi
	_dskc_py_rt="$(_dsk_find_python_runtime_sh || true)"
	if [ -n "${_dskc_py_rt}" ]; then
		sh "${_dskc_py_rt}" >&2 || {
			unset _dskc_py_bin _dskc_py_rt
			return 1
		}
		_dskc_py_bin="$(_dsk_find_python3 || true)"
		if [ -n "${_dskc_py_bin}" ]; then
			_DSK_PY="${_dskc_py_bin}"
			unset _dskc_py_bin _dskc_py_rt
			return 0
		fi
	fi
	_dskc_py_cur="$(command -v python3 2> "/dev/null" || true)"
	if [ -n "${_dskc_py_cur}" ]; then
		_dskc_py_ver="$("${_dskc_py_cur}" -B -c "import sys; print('.'.join(map(str, sys.version_info[:3])))" 2> "/dev/null" || printf 'desconhecida')"
		_dsk_err "python3 >= 3.11 requerido; encontrado ${_dskc_py_ver}."
	else
		_dsk_err "python3 >= 3.11 não encontrado e 'common/cli/python-runtime.sh' indisponível."
	fi
	unset _dskc_py_bin _dskc_py_rt _dskc_py_cur _dskc_py_ver
	return 1
}

_dsk_py_raw() {
	if [ -z "${_DSK_DIR:-}" ] || [ ! -d "${_DSK_DIR}/_desktop" ]; then
		_DSK_DIR="$(_dsk_py_dir || true)"
		if [ -z "${_DSK_DIR}" ]; then
			_dsk_err "Módulo interno '_desktop' não encontrado em library/desktop."
			return 1
		fi
	fi
	env PYTHONPATH="${_DSK_DIR}" PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all \
		${DISPLAY+"DISPLAY=${DISPLAY}"} \
		${HOME+"HOME=${HOME}"} \
		${INSIDE_EMACS+"INSIDE_EMACS=${INSIDE_EMACS}"} \
		${LANG+"LANG=${LANG}"} \
		${LC_ALL+"LC_ALL=${LC_ALL}"} \
		${LC_RAW_TTY+"LC_RAW_TTY=${LC_RAW_TTY}"} \
		${LOCALAPPDATA+"LOCALAPPDATA=${LOCALAPPDATA}"} \
		${NO_COLOR+"NO_COLOR=${NO_COLOR}"} \
		${NO_ICONS+"NO_ICONS=${NO_ICONS}"} \
		${PATH+"PATH=${PATH}"} \
		${PERSONAL_SERVER_KEY+"PERSONAL_SERVER_KEY=${PERSONAL_SERVER_KEY}"} \
		${RAW_TTY+"RAW_TTY=${RAW_TTY}"} \
		${SETUP_DIR+"SETUP_DIR=${SETUP_DIR}"} \
		${TERM+"TERM=${TERM}"} \
		${TZ+"TZ=${TZ}"} \
		${UNIVERSAL_RAW_TTY+"UNIVERSAL_RAW_TTY=${UNIVERSAL_RAW_TTY}"} \
		${USER+"USER=${USER}"} \
		${USERPROFILE+"USERPROFILE=${USERPROFILE}"} \
		${VAULT_DIR+"VAULT_DIR=${VAULT_DIR}"} \
		${VENTURE_SERVER_KEY+"VENTURE_SERVER_KEY=${VENTURE_SERVER_KEY}"} \
		${WAYLAND_DISPLAY+"WAYLAND_DISPLAY=${WAYLAND_DISPLAY}"} \
		${WORKSPACE_DIR+"WORKSPACE_DIR=${WORKSPACE_DIR}"} \
		${XDG_CONFIG_HOME+"XDG_CONFIG_HOME=${XDG_CONFIG_HOME}"} \
		${XDG_DATA_HOME+"XDG_DATA_HOME=${XDG_DATA_HOME}"} \
		${XDG_RUNTIME_DIR+"XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR}"} \
		${_DSK_NO_SYSTEM_ROOTS+"_DSK_NO_SYSTEM_ROOTS=${_DSK_NO_SYSTEM_ROOTS}"} \
		"${_DSK_PY:-python3}" -B -m _desktop.cli "$@"
}

_dsk_py() {
	_dsk_ensure_python3 || return 1
	_dsk_py_raw "$@"
}

### ================================
### HELPERS DE AMBIENTE
### ================================
_dsk_get_os() {
	if [ -n "${_DETECTED_OS:-}" ]; then
		printf '%s\n' "${_DETECTED_OS}"
		return 0
	fi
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

_dsk_get_uid() {
	if [ -n "${EUID:-}" ]; then
		printf '%s\n' "${EUID}"
	else
		command id -u 2> "/dev/null" || printf '1000\n'
	fi
}

_dsk_collect_bins() {
	_dskc_cb_found=""
	_dskc_cb_bin=""
	for _dskc_cb_bin in "$@"; do
		if command -v "${_dskc_cb_bin}" > "/dev/null" 2>&1; then
			if [ -n "${_dskc_cb_found}" ]; then
				_dskc_cb_found="${_dskc_cb_found} ${_dskc_cb_bin}"
			else
				_dskc_cb_found="${_dskc_cb_bin}"
			fi
		fi
	done
	printf '%s\n' "${_dskc_cb_found}"
	unset _dskc_cb_found _dskc_cb_bin
}
