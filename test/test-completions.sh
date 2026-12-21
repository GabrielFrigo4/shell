#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Universal Multi-Shell Completions & Virt Dispatcher
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export SHELL_REPO_DIR="${_ROOT}"

if command -v python3 > "/dev/null" 2>&1 && python3 -B -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' > "/dev/null" 2>&1; then
	PYTHONDONTWRITEBYTECODE=1 python3 -B "${_ROOT}/.scripts/gen-completions.py" --check > "/dev/null" || {
		printf 'FAIL: completions out of sync with completions-spec.json\n' >&2
		exit 1
	}
	PYTHONDONTWRITEBYTECODE=1 python3 -B "${_ROOT}/.scripts/audit-completions.py" > "/dev/null" || {
		printf 'FAIL: completions-spec.json drift audit failed\n' >&2
		exit 1
	}
fi

for _sf in \
	"${_ROOT}/completions/specs/posix.json" \
	"${_ROOT}/completions/specs/fish.json" \
	"${_ROOT}/completions/specs/nu.json" \
	"${_ROOT}/completions/specs/pwsh.json" \
	"${_ROOT}/completions/specs/cmd.json" \
	"${_ROOT}/completions/specs/parity-matrix.json"; do
	[ -s "${_sf}" ] || { printf 'FAIL: missing per-shell spec %s\n' "${_sf}" >&2; exit 1; }
done

for _cf in 	"${_ROOT}/completions/zsh/_universal-shell" 	"${_ROOT}/completions/bash/universal-shell.bash" 	"${_ROOT}/completions/fish/universal-shell.fish" 	"${_ROOT}/completions/pwsh/universal-shell.ps1" 	"${_ROOT}/completions/nu/universal-shell.nu" 	"${_ROOT}/completions/cmd/universal-shell.lua" 	"${_ROOT}/completions/emacs/aweshell-completions.el"; do
	[ -s "${_cf}" ] || { printf 'FAIL: missing completion file %s\n' "${_cf}" >&2; exit 1; }
done

if command -v bash > "/dev/null" 2>&1; then
	bash -n "${_ROOT}/completions/bash/universal-shell.bash" || { printf 'FAIL: bash completion syntax\n' >&2; exit 1; }
fi
if command -v zsh > "/dev/null" 2>&1; then
	zsh -n "${_ROOT}/completions/zsh/_universal-shell" || { printf 'FAIL: zsh completion syntax\n' >&2; exit 1; }
fi
if command -v fish > "/dev/null" 2>&1; then
	fish -n "${_ROOT}/completions/fish/universal-shell.fish" || { printf 'FAIL: fish completion syntax\n' >&2; exit 1; }
fi
if command -v luac > "/dev/null" 2>&1; then
	luac -p "${_ROOT}/completions/cmd/universal-shell.lua" || { printf 'FAIL: lua completion syntax\n' >&2; exit 1; }
fi

. "${_ROOT}/core/ui.sh"
. "${_ROOT}/core/detect.sh"
. "${_ROOT}/library/hypervisor.sh"
command -v virt > "/dev/null" 2>&1 || { printf 'FAIL: missing virt command\n' >&2; exit 1; }

printf 'OK: test-completions.sh\n'
