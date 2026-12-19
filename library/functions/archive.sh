# ----------------------------------------------------------------
# Library: Clean Working-Tree Archive Builder & Extractor
# ----------------------------------------------------------------

### ================================
### FORMAT EXTENSIONS & DISCOVERY
### ================================
_mkar_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$*"
	else
		printf '  FAIL %s\n' "$*" >&2
	fi
}

_mkar_format_extension() {
	case "${1:-}" in
		zip) printf '.zip\n' ;;
		tar) printf '.tar\n' ;;
		tgz) printf '.tar.gz\n' ;;
		txz) printf '.tar.xz\n' ;;
		tbz2) printf '.tar.bz2\n' ;;
		tzst) printf '.tar.zst\n' ;;
		tlz4) printf '.tar.lz4\n' ;;
		tbr) printf '.tar.br\n' ;;
		tlz) printf '.tar.lz\n' ;;
		tlzma) printf '.tar.lzma\n' ;;
		tlzo) printf '.tar.lzo\n' ;;
		tZ) printf '.tar.Z\n' ;;
		*) return 1 ;;
	esac
}

_mkar_py_dir() {
	local _cand=""
	for _cand in \
		"${_MKAR_DIR:-}" \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/functions}" \
		"${_SHELL_ROOT:+${_SHELL_ROOT}/library/functions}" \
		"${_repo:+${_repo}/library/functions}" \
		"${_ROOT:+${_ROOT}/library/functions}" \
		"./library/functions" \
		"/usr/local/share/shell/library/functions" \
		"${XDG_DATA_HOME:+${XDG_DATA_HOME}/shell/library/functions}" \
		"${HOME:+${HOME}/.local/share/shell/library/functions}" \
		"${HOME:+${HOME}/.config/shell/library/functions}" \
		"${HOME:+${HOME}/.shell/library/functions}"; do
		if [ -n "${_cand}" ] && [ -d "${_cand}/_archive" ]; then
			(cd "${_cand}" 2> "/dev/null" && pwd -P) || printf '%s\n' "${_cand}"
			return 0
		fi
	done
	return 1
}

_mkar_find_python_runtime_sh() {
	local _fn_dir="${1:-}" _ws="${WORKSPACE_DIR:-${HOME:-}/Workspace}" _sys_setup="" _cand=""
	[ "${_MKAR_NO_SYSTEM_ROOTS:-0}" = "1" ] || _sys_setup="/usr/local/share/setup/common/cli/python-runtime.sh"
	for _cand in \
		"${SETUP_DIR:+${SETUP_DIR}/common/cli/python-runtime.sh}" \
		"${_fn_dir:+${_fn_dir}/../../../Setup/common/cli/python-runtime.sh}" \
		"${XDG_DATA_HOME:+${XDG_DATA_HOME}/setup/common/cli/python-runtime.sh}" \
		"${_sys_setup}" \
		"${HOME:+${HOME}/.local/share/setup/common/cli/python-runtime.sh}" \
		"${_ws:+${_ws}/Environment/Setup/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/Workspace/Environment/Setup/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/.config/setup/common/cli/python-runtime.sh}" \
		"${HOME:+${HOME}/.setup/common/cli/python-runtime.sh}"; do
		if [ -n "${_cand}" ] && [ -f "${_cand}" ]; then
			printf '%s\n' "${_cand}"
			return 0
		fi
	done
	return 1
}

_mkar_py_ok() {
	[ -n "${1:-}" ] && [ -x "${1:-}" ] && "$1" -B -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" > "/dev/null" 2>&1
}

_mkar_find_python3() {
	local _c="" _b=""
	_c="$(command -v python3 2> "/dev/null" || true)"
	if _mkar_py_ok "${_c}"; then
		printf '%s\n' "${_c}"
		return 0
	fi
	if [ "$(uname -s 2> "/dev/null" || true)" = "Darwin" ]; then
		command -v brew > "/dev/null" 2>&1 && _b="$(brew --prefix 2> "/dev/null" || true)"
		for _c in \
			"${_b:+${_b}/bin/python3}" \
			"${_b:+${_b}/opt/python/libexec/bin/python3}" \
			"/opt/homebrew/bin/python3" \
			"/opt/homebrew/opt/python/libexec/bin/python3" \
			"/usr/local/bin/python3" \
			"/usr/local/opt/python/libexec/bin/python3"; do
			if _mkar_py_ok "${_c}"; then
				printf '%s\n' "${_c}"
				return 0
			fi
		done
	fi
	return 1
}

_mkar_ensure_python3() {
	local _fn_dir="${1:-}" _bin="" _rt="" _cur="" _ver=""
	_bin="$(_mkar_find_python3 || true)"
	if [ -n "${_bin}" ]; then
		_MKAR_PY="${_bin}"
		return 0
	fi
	_rt="$(_mkar_find_python_runtime_sh "${_fn_dir}" || true)"
	if [ -n "${_rt}" ]; then
		sh "${_rt}" >&2 || return 1
		_bin="$(_mkar_find_python3 || true)"
		if [ -n "${_bin}" ]; then
			_MKAR_PY="${_bin}"
			return 0
		fi
	fi
	_cur="$(command -v python3 2> "/dev/null" || true)"
	if [ -n "${_cur}" ]; then
		_ver="$("${_cur}" -B -c "import sys; print('.'.join(map(str, sys.version_info[:3])))" 2> "/dev/null" || printf 'desconhecida')"
		_mkar_err "python3 >= 3.11 requerido; encontrado ${_ver}."
	else
		_mkar_err "python3 >= 3.11 não encontrado e 'common/cli/python-runtime.sh' indisponível."
	fi
	return 1
}

_mkar_wants_info() {
	local _mode="$1"
	shift
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--) return 1 ;;
			-h|--help) return 1 ;;
			-i|--info) return 0 ;;
			-f|--format|-o|--output|-p|--profile|-S|--max-size|-B|--max-total|-x|--exclude|-I|--include|--only)
				if [ "${_mode}" = "make" ] && [ "$#" -ge 2 ]; then
					shift 2
					continue
				fi
				shift
				;;
			-C|--directory)
				if [ "${_mode}" = "extract" ] && [ "$#" -ge 2 ]; then
					shift 2
					continue
				fi
				shift
				;;
			*) shift ;;
		esac
	done
	return 1
}

_mkar_show_info() {
	local _cmd="$1" _root="" _cand=""
	if ! command -v _shell_cmd_info > "/dev/null" 2>&1; then
		_cand="$(_mkar_py_dir || true)"
		for _root in \
			"${_SHELL_ROOT:-}" \
			"${SHELL_REPO_DIR:-}" \
			"${_repo:-}" \
			"${_ROOT:-}" \
			"${_cand:+${_cand%/library/functions}}" \
			"/usr/local/share/shell" \
			"${XDG_DATA_HOME:+${XDG_DATA_HOME}/shell}" \
			"${HOME:+${HOME}/.local/share/shell}" \
			"."; do
			if [ -n "${_root}" ] && [ -f "${_root}/core/cmd-info.sh" ]; then
				. "${_root}/core/cmd-info.sh"
				break
			fi
		done
	fi
	if command -v _shell_cmd_info > "/dev/null" 2>&1; then
		_shell_cmd_info "${_cmd}"
		return 0
	fi
	_mkar_err "Módulo core/cmd-info.sh não encontrado."
	return 1
}

_mkar_dispatch() {
	local _sub="$1" _cmd="$2" _fn_dir=""
	shift 2
	if _mkar_wants_info "${_sub}" "$@"; then
		_mkar_show_info "${_cmd}"
		return $?
	fi
	_fn_dir="$(_mkar_py_dir || true)"
	if [ -z "${_fn_dir}" ]; then
		_mkar_err "Módulo interno '_archive' não encontrado em library/functions."
		return 1
	fi
	_mkar_ensure_python3 "${_fn_dir}" || return 1
	env PYTHONPATH="${_fn_dir}" PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all \
		${PATH+"PATH=${PATH}"} \
		${HOME+"HOME=${HOME}"} \
		${TMPDIR+"TMPDIR=${TMPDIR}"} \
		${MKAR_PROFILE+"MKAR_PROFILE=${MKAR_PROFILE}"} \
		${NO_COLOR+"NO_COLOR=${NO_COLOR}"} \
		${CLICOLOR+"CLICOLOR=${CLICOLOR}"} \
		${NO_ICONS+"NO_ICONS=${NO_ICONS}"} \
		${FORCE_RAW_TTY+"FORCE_RAW_TTY=${FORCE_RAW_TTY}"} \
		${RAW_TTY+"RAW_TTY=${RAW_TTY}"} \
		${LC_RAW_TTY+"LC_RAW_TTY=${LC_RAW_TTY}"} \
		${UNIVERSAL_RAW_TTY+"UNIVERSAL_RAW_TTY=${UNIVERSAL_RAW_TTY}"} \
		${TERM+"TERM=${TERM}"} \
		"${_MKAR_PY:-python3}" -B -m _archive.cli "${_sub}" -- "$@"
}

### ================================
### PUBLIC ENTRYPOINTS
### ================================
make-archive() {
	_mkar_dispatch "make" "${_cmd_name:-make-archive}" "$@"
}

extract-archive() {
	_mkar_dispatch "extract" "extract-archive" "$@"
}
