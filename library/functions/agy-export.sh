# ----------------------------------------------------------------
# Library: Antigravity CLI Session Exporter Wrapper
# ----------------------------------------------------------------

### ================================
### ANTIGRAVITY SESSION EXPORTER
### ================================
_agy_export_resolve_script() {
	if [ -n "${SHELL_REPO_DIR:-}" ] && [ -f "${SHELL_REPO_DIR}/.scripts/agy-export.py" ]; then
		printf '%s\n' "${SHELL_REPO_DIR}/.scripts/agy-export.py"
	elif [ -f "/usr/local/share/shell/.scripts/agy-export.py" ]; then
		printf '%s\n' "/usr/local/share/shell/.scripts/agy-export.py"
	elif [ -f "${HOME}/.local/share/shell/.scripts/agy-export.py" ]; then
		printf '%s\n' "${HOME}/.local/share/shell/.scripts/agy-export.py"
	elif [ -f "${HOME}/.config/shell/.scripts/agy-export.py" ]; then
		printf '%s\n' "${HOME}/.config/shell/.scripts/agy-export.py"
	elif [ -f "${HOME}/.shell/.scripts/agy-export.py" ]; then
		printf '%s\n' "${HOME}/.shell/.scripts/agy-export.py"
	elif [ -f "./.scripts/agy-export.py" ]; then
		printf '%s\n' "./.scripts/agy-export.py"
	else
		return 1
	fi
}

agy-export() {
	_agy_py="$(command -v python3 2> "/dev/null" || true)"
	if [ -z "${_agy_py}" ]; then
		printf '❌ python3 não encontrado no PATH para executar agy-export.\n' >&2
		unset _agy_py
		return 1
	fi
	_agy_script="$(_agy_export_resolve_script || true)"
	if [ -z "${_agy_script}" ]; then
		printf '❌ Script .scripts/agy-export.py não encontrado no runtime do Shell.\n' >&2
		unset _agy_py _agy_script _agy_home_arg _agy_vkey_arg _agy_vdir_arg
		return 1
	fi
	_agy_home_arg="${AGY_HOME:-}"
	_agy_vkey_arg="${VAULT_KEY_FILE:-}"
	_agy_vdir_arg="${VAULT_DIR:-}"
	if command -v cygpath > "/dev/null" 2>&1; then
		case "${_agy_home_arg}" in /*) _agy_home_arg="$(cygpath -m "${_agy_home_arg}")" ;; esac
		case "${_agy_vkey_arg}" in /*) _agy_vkey_arg="$(cygpath -m "${_agy_vkey_arg}")" ;; esac
		case "${_agy_vdir_arg}" in /*) _agy_vdir_arg="$(cygpath -m "${_agy_vdir_arg}")" ;; esac
	fi
	PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 \
		AGY_HOME="${_agy_home_arg}" VAULT_KEY_FILE="${_agy_vkey_arg}" VAULT_DIR="${_agy_vdir_arg}" \
		"${_agy_py}" -B "${_agy_script}" "$@"
	_agy_rc=$?
	unset _agy_py _agy_script _agy_home_arg _agy_vkey_arg _agy_vdir_arg
	return "${_agy_rc}"
}
