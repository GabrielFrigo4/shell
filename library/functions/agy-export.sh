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
		unset _agy_py _agy_script
		return 1
	fi
	(
		if command -v cygpath > "/dev/null" 2>&1 && "${_agy_py}" -c 'import os,sys; sys.exit(0 if os.name == "nt" else 1)' > "/dev/null" 2>&1; then
			case "${AGY_HOME:-}" in /*) AGY_HOME="$(cygpath -m "${AGY_HOME}")"; export AGY_HOME ;; esac
			case "${VAULT_KEY_FILE:-}" in /*) VAULT_KEY_FILE="$(cygpath -m "${VAULT_KEY_FILE}")"; export VAULT_KEY_FILE ;; esac
		fi
		PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 \
			exec "${_agy_py}" -B "${_agy_script}" "$@"
	)
	_agy_rc=$?
	unset _agy_py _agy_script
	return "${_agy_rc}"
}
