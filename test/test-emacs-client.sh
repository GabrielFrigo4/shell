#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Universal Shell Windows Emacs Client Helpers
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
_restore_tty_cursor() { :; }
. "${_ROOT}/core/ui.sh"
. "${_ROOT}/context/desktop/windows.sh"

[ -n "${EMACS_SERVER_FILE:-}" ] || {
	printf 'FAIL: EMACS_SERVER_FILE is not set\n' >&2
	exit 1
}

_sock="$(_emacs_win_socket_path)"
[ -n "${_sock}" ] || {
	printf 'FAIL: _emacs_win_socket_path returned empty\n' >&2
	exit 1
}

_native="$(_emacs_win_server_file_native)"
[ -n "${_native}" ] || {
	printf 'FAIL: _emacs_win_server_file_native returned empty\n' >&2
	exit 1
}

grep -q -- '--server-file' "${_ROOT}/context/desktop/windows.sh" || {
	printf 'FAIL: windows.sh missing --server-file\n' >&2
	exit 1
}
grep -q -- '--init-directory' "${_ROOT}/context/desktop/windows.sh" || {
	printf 'FAIL: windows.sh missing --init-directory\n' >&2
	exit 1
}
grep -q -- '--no-wait' "${_ROOT}/context/desktop/windows.sh" || {
	printf 'FAIL: windows.sh missing --no-wait\n' >&2
	exit 1
}

printf 'OK: test-emacs-client.sh\n'
