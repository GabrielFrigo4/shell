#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test Suite: Standalone Shell-Only Server Mode (Hermetic)
# ----------------------------------------------------------------
set -eu

_test_dir="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)"
_repo="$(CDPATH='' cd -- "${_test_dir}/.." && pwd -P)"
_tmp="$(mktemp -d)"
trap 'rm -rf "${_tmp}"' EXIT

_fake_home="${_tmp}/home"
_fake_xdg_cfg="${_tmp}/xdg-config"
_fake_xdg_data="${_tmp}/xdg-data"
_fake_xdg_cache="${_tmp}/xdg-cache"
_fake_xdg_state="${_tmp}/xdg-state"
_fake_xdg_run="${_tmp}/xdg-run"
_fake_cache="${_tmp}/cache"
_fake_bin="${_tmp}/bin"
mkdir -p "${_fake_home}" "${_fake_xdg_cfg}" "${_fake_xdg_data}" "${_fake_xdg_cache}" "${_fake_xdg_state}" "${_fake_xdg_run}" "${_fake_cache}" "${_fake_bin}"

for _stub in btrfs snapper zfs bectl beadm tmutil; do
	printf '#!/bin/sh\nexit 127\n' > "${_fake_bin}/${_stub}"
	chmod 0755 "${_fake_bin}/${_stub}"
done

_stderr_file="${_tmp}/boot.err"
_stdout_file="${_tmp}/boot.out"

_runner="sh"
for _cand in bash zsh ksh sh; do
	if command -v "${_cand}" > "/dev/null" 2>&1 && "${_cand}" -c 'f-f() { :; }' 2> "/dev/null"; then
		_runner="${_cand}"
		break
	fi
done

unset VAULT_DIR PROFILE_DIR SETUP_DIR _VAULT_RUNTIME_LOADED _SHELL_TARGET_ENV_LOADED _SHELL_CONTEXT_LOADED SSH_AUTH_SOCK PYTHONPYCACHEPREFIX

if ! HOME="${_fake_home}" \
	XDG_CONFIG_HOME="${_fake_xdg_cfg}" \
	XDG_DATA_HOME="${_fake_xdg_data}" \
	XDG_CACHE_HOME="${_fake_xdg_cache}" \
	XDG_STATE_HOME="${_fake_xdg_state}" \
	XDG_RUNTIME_DIR="${_fake_xdg_run}" \
	_SHELL_CACHE_DIR="${_fake_cache}" \
	SHELL_CONTEXT="server" \
	SHELL_REPO_DIR="${_repo}" \
	TERM="xterm-256color" \
	PATH="${_fake_bin}:${PATH}" \
	"${_runner}" -c '
		. "${SHELL_REPO_DIR}/shell.sh"
		if command -v vault-keys > "/dev/null" 2>&1; then
			echo "vault-keys must not be defined without Vault" >&2
			exit 1
		fi
		if command -v vault-status > "/dev/null" 2>&1; then
			echo "vault-status must not be defined without Vault" >&2
			exit 1
		fi
		if update-vault --status > "/dev/null" 2>&1; then
			echo "update-vault --status must fail cleanly when Vault is absent" >&2
			exit 1
		fi
		clean-system --dry-run > "/dev/null"
		restore-point backend > "/dev/null" 2>&1 || true
	' > "${_stdout_file}" 2> "${_stderr_file}"; then
	echo "test-shell-only.sh failed during Shell-only server boot:" >&2
	[ -s "${_stdout_file}" ] && cat "${_stdout_file}" >&2
	[ -s "${_stderr_file}" ] && cat "${_stderr_file}" >&2
	exit 1
fi

if [ -s "${_stderr_file}" ]; then
	echo "Unexpected stderr during Shell-only server boot:" >&2
	cat "${_stderr_file}" >&2
	exit 1
fi

if [ -d "${_fake_home}/.local/share/vault" ] || [ -d "${_fake_home}/.local/share/profile" ]; then
	echo "Shell-only mode must not create absent ecosystem directories" >&2
	exit 1
fi

if command -v python3 > "/dev/null" 2>&1 && python3 -B -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" 2> "/dev/null"; then
	_comps="$(PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="${_repo}/library/system" python3 -B -c '
import sys
from _sys.lifecycle import detect_env_components
print(len(detect_env_components(sys.argv[1], sys.argv[2], include_system=False)))
' "${_fake_home}" "${_fake_xdg_cfg}")"
	[ "${_comps}" = "0" ] || { echo "Expected 0 resident components, got ${_comps}" >&2; exit 1; }
fi

echo "OK: test-shell-only.sh"
