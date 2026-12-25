#!/usr/bin/env sh
# ----------------------------------------------------------------
# Entrypoint: PowerShell -> POSIX Hypervisor Dispatcher Bridge
# ----------------------------------------------------------------
_repo="${1:-}"
_fn="${2:-}"
[ "$#" -ge 2 ] && shift 2 || exit 1

if command -v cygpath > "/dev/null" 2>&1; then
	_repo="$(cygpath -u "${_repo}" 2> "/dev/null" || printf '%s' "${_repo}")"
fi
[ -d "/usr/bin" ] && PATH="/usr/bin:${PATH}"
export PATH
SHELL_REPO_DIR="${_repo}"
export SHELL_REPO_DIR

[ -f "${_repo}/core/detect.sh" ] && . "${_repo}/core/detect.sh" 2> "/dev/null" || true
[ -f "${_repo}/core/ui.sh" ] && . "${_repo}/core/ui.sh" 2> "/dev/null" || true
[ -f "${_repo}/core/elevate.sh" ] && . "${_repo}/core/elevate.sh" 2> "/dev/null" || true
[ -f "${_repo}/core/cmd-info.sh" ] && . "${_repo}/core/cmd-info.sh" 2> "/dev/null" || true
. "${_repo}/library/hypervisor.sh"

"${_fn}" "$@"
