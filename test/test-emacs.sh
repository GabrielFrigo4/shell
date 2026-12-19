#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Desktop Emacs Module (POSIX, Zero-Python, Socket & CLI)
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
_BASE_PATH="${PATH}"
_HOST_OS="$(uname -s 2> "/dev/null" || true)"

_fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}

_make_shim_bin() {
	_msb_dir="$1"
	shift
	mkdir -p "${_msb_dir}"
	for _msb_tool in "$@"; do
		_msb_real=""
		_msb_rest="${_BASE_PATH}:"
		while [ -n "${_msb_rest}" ]; do
			_msb_p="${_msb_rest%%:*}"
			_msb_rest="${_msb_rest#*:}"
			[ -n "${_msb_p}" ] || _msb_p="."
			if [ -f "${_msb_p}/${_msb_tool}" ] && [ -x "${_msb_p}/${_msb_tool}" ]; then
				_msb_real="${_msb_p}/${_msb_tool}"
				break
			fi
			if [ -f "${_msb_p}/${_msb_tool}.exe" ] && [ -x "${_msb_p}/${_msb_tool}.exe" ]; then
				_msb_real="${_msb_p}/${_msb_tool}.exe"
				break
			fi
		done
		if [ -n "${_msb_real}" ]; then
			printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_msb_real}" >| "${_msb_dir}/${_msb_tool}"
			chmod 0755 "${_msb_dir}/${_msb_tool}"
		fi
	done
	unset _msb_dir _msb_tool _msb_real _msb_rest _msb_p
}

_find_py() {
	PATH="${_BASE_PATH}" sh -eu -c '. "$1/library/desktop/common.sh" && _dsk_find_python3' _ "${_ROOT}" 2> "/dev/null" || true
}

_bind_unix_socket() {
	_bus_py="$1"
	_bus_path="$2"
	[ -n "${_bus_py}" ] || return 1
	"${_bus_py}" -B -c 'import os, socket, sys
p = sys.argv[1]
if os.path.exists(p):
    os.unlink(p)
if not hasattr(socket, "AF_UNIX"):
    raise SystemExit(1)
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.bind(p)
s.listen(1)
s.close()
' "${_bus_path}" 2> "/dev/null" || return 1
	[ -S "${_bus_path}" ]
}

### --------------------------------
### STANDALONE / ZERO-PYTHON & PURE
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'PATH="${_BASE_PATH}" rm -rf -- "${_tmp}"' EXIT
	_bin="${_tmp}/bin"
	_home="${_tmp}/home"
	_marker="${_tmp}/python_called"
	_cursor_log="${_tmp}/cursor.log"
	mkdir -p "${_bin}" "${_home}"
	_make_shim_bin "${_bin}" awk cat chmod env grep id ln mkdir mv readlink realpath rm rmdir sed sleep stty tr uname printf
	printf '#!/bin/sh\nprintf "called %%s\\n" "$*" >> "%s"\nexit 99\n' "${_marker}" >| "${_bin}/python3"
	chmod 0755 "${_bin}/python3"

	export HOME="${_home}"
	export PATH="${_bin}"
	export TMPDIR="${_tmp}/td"
	mkdir -p "${TMPDIR}"
	export XDG_RUNTIME_DIR=""
	unset EMACS_SOCKET_NAME DISPLAY WAYLAND_DISPLAY TERM_PROGRAM KONSOLE_VERSION WT_SESSION RAW_TTY LC_RAW_TTY UNIVERSAL_RAW_TTY FORCE_RAW_TTY _SHELL_DESKTOP_COMMON_LOADED

	. "${_ROOT}/library/desktop/emacs.sh"
	[ -z "${XDG_RUNTIME_DIR+x}" ] || _fail "empty XDG_RUNTIME_DIR was not unset on source"
	[ "${EMACS_SOCKET_NAME}" = "${_home}/.emacs.d/var/server/auth/server" ] || _fail "unexpected default EMACS_SOCKET_NAME: ${EMACS_SOCKET_NAME}"
	[ -z "${_SHELL_DESKTOP_COMMON_LOADED:-}" ] || _fail "common.sh must not be loaded by emacs.sh"
	[ ! -e "${_marker}" ] || _fail "emacs.sh invoked python3 on source"

	_restore_tty_cursor() { printf 'restored\n' >> "${_cursor_log}"; }

	if _dske_has_bin "emacs"; then
		_fail "_dske_has_bin matched shell function emacs without binary"
	fi
	if _dske_has_bin "emacsclient"; then
		_fail "_dske_has_bin matched shell function emacsclient without binary"
	fi
	if _dske_has_bin ""; then
		_fail "_dske_has_bin accepted empty name"
	fi

	_rc=0
	eval 'emacs-kill' > "/dev/null" 2>&1 || _rc=$?
	[ "${_rc}" -eq 127 ] || _fail "emacs-kill without binary expected 127, got ${_rc}"
	_rc=0
	eval 'emacs-start' > "/dev/null" 2>&1 || _rc=$?
	[ "${_rc}" -eq 127 ] || _fail "emacs-start without binary expected 127, got ${_rc}"
	_rc=0
	eval 'emacs-restart' > "/dev/null" 2>&1 || _rc=$?
	[ "${_rc}" -eq 127 ] || _fail "emacs-restart without binary expected 127, got ${_rc}"
	_rc=0
	eval 'emacs-nw' > "/dev/null" 2>&1 || _rc=$?
	[ "${_rc}" -eq 127 ] || _fail "emacs-nw without binary expected 127, got ${_rc}"
	_rc=0
	eval 'emacsclient -e t' > "/dev/null" 2>&1 || _rc=$?
	[ "${_rc}" -eq 127 ] || _fail "emacsclient without binary expected 127, got ${_rc}"
	_rc=0
	eval 'emacs --version' > "/dev/null" 2>&1 || _rc=$?
	[ "${_rc}" -eq 127 ] || _fail "emacs --version without binary expected 127, got ${_rc}"
	_rc=0
	eval 'emacs-eshell' > "/dev/null" 2>&1 || _rc=$?
	[ "${_rc}" -eq 127 ] || _fail "emacs-eshell without binary expected 127, got ${_rc}"
	DISPLAY=":0"
	export DISPLAY
	_rc=0
	eval 'emacs-client' > "/dev/null" 2>&1 || _rc=$?
	[ "${_rc}" -eq 127 ] || _fail "emacs-client without binary expected 127, got ${_rc}"
	_rc=0
	eval 'emacs-open' > "/dev/null" 2>&1 || _rc=$?
	[ "${_rc}" -eq 127 ] || _fail "emacs-open without binary expected 127, got ${_rc}"
	unset DISPLAY

	_cr="$(printf '\r')"
	_nl='
'
	_raw="a\\b\"c${_cr}d${_nl}e\$(id)"
	_esc="$(_emacs_elisp_escape "${_raw}")"
	[ "${_esc}" = 'a\\b\"c\rd\ne$(id)' ] || _fail "elisp escape mismatch: ${_esc}"
	_dske_elisp_escape_into "plain_value"
	[ "${_dske_ee_out}" = "plain_value" ] || _fail "elisp escape fast-path mismatch"
	_dske_elisp_escape_into "trail${_nl}"
	[ "${_dske_ee_out}" = 'trail\n' ] || _fail "elisp escape trailing newline lost: ${_dske_ee_out}"
	unset _dske_ee_out

	_uid="$(_dske_uid)"
	[ "$(_emacs_std_socket_dir)" = "${TMPDIR}/emacs${_uid}" ] || _fail "std socket dir without XDG mismatch"
	[ "$(_emacs_socket_path "custom")" = "${TMPDIR}/emacs${_uid}/custom" ] || _fail "relative socket path mismatch"
	_emacs_is_default_socket "${_home}/.emacs.d/var/server/auth/server" || _fail "auth socket not recognized as default"
	_emacs_is_default_socket "${TMPDIR}/emacs${_uid}/server" || _fail "tmp socket not recognized as default"
	if _emacs_is_default_socket "${_tmp}/custom.sock"; then
		_fail "custom socket misclassified as default"
	fi
	XDG_RUNTIME_DIR="${_tmp}/rt/"
	export XDG_RUNTIME_DIR
	[ "$(_emacs_std_socket_dir)" = "${_tmp}/rt/emacs" ] || _fail "std socket dir with XDG mismatch"
	_emacs_is_default_socket "${_tmp}/rt/emacs/server" || _fail "xdg socket not recognized as default"
	_TMP_OLD="${TMPDIR}"
	TMPDIR="/tmp"
	export TMPDIR
	unset XDG_RUNTIME_DIR
	_dup_cnt="$(_dske_default_sockets | grep -c "^/tmp/emacs${_uid}/server$")"
	[ "${_dup_cnt}" -eq 1 ] || _fail "default sockets not deduplicated: ${_dup_cnt}"
	TMPDIR="${_TMP_OLD}"
	export TMPDIR

	_blocker="${_tmp}/san/parent_file"
	mkdir -p "${_tmp}/san"
	printf 'x\n' >| "${_blocker}"
	_emacs_ensure_socket_dir "${_blocker}/server"
	[ -d "${_blocker}" ] || _fail "ensure_socket_dir did not replace blocking file"
	mkdir -p "${_blocker}/server"
	_emacs_sanitize_path "${_blocker}/server"
	[ ! -e "${_blocker}/server" ] || _fail "sanitize_path did not remove directory at socket path"
	_emacs_sanitize_path "relative/path"

	(FORCE_RAW_TTY=1; export FORCE_RAW_TTY; _emacs_is_raw_vt) || _fail "FORCE_RAW_TTY=1 must trigger raw vt"
	if (DISPLAY=":0"; export DISPLAY; _emacs_is_raw_vt); then
		_fail "DISPLAY=:0 must not trigger raw vt"
	fi
	(TERM="linux"; export TERM; _emacs_is_raw_vt) || _fail "TERM=linux must trigger raw vt"
	_gui_out="$(RAW_TTY=1; TERM=dumb; export RAW_TTY TERM; _emacs_with_gui_env env)"
	printf '%s\n' "${_gui_out}" | grep -q '^TERM=xterm-256color$' || _fail "gui env did not replace dumb TERM"
	printf '%s\n' "${_gui_out}" | grep -q '^COLORTERM=truecolor$' || _fail "gui env missing COLORTERM"
	if printf '%s\n' "${_gui_out}" | grep -q '^RAW_TTY='; then
		_fail "gui env leaked RAW_TTY"
	fi
	_tty_raw="$(FORCE_RAW_TTY=1; DISPLAY=:0; COLORTERM=truecolor; export FORCE_RAW_TTY DISPLAY COLORTERM; _emacs_with_tty_env env)"
	printf '%s\n' "${_tty_raw}" | grep -q '^RAW_TTY=1$' || _fail "raw tty env missing RAW_TTY=1"
	if printf '%s\n' "${_tty_raw}" | grep -q '^COLORTERM='; then
		_fail "raw tty env leaked COLORTERM"
	fi

	cat <<SHIM >| "${_bin}/pgrep"
#!/bin/sh
if [ "\$3" = "-x" ] || [ "\$1" = "-x" ]; then
	printf '%s\n12345\n12345\n' "\${TEST_SELF_PID:-0}"
else
	printf '12345\n67890\nnotapid\n'
fi
SHIM
	chmod 0755 "${_bin}/pgrep"
	_pids="$(TEST_SELF_PID="$$"; export TEST_SELF_PID; _emacs_list_pids "all" | tr '\n' ' ')"
	[ "${_pids}" = "12345 67890 " ] || _fail "unexpected deduped pids: ${_pids}"

	for _al in ek es er ec en enw oe open-emacs oen oenw open-emacs-nw open-eshell oes esh; do
		alias "${_al}" > "/dev/null" 2>&1 || _fail "missing emacs.sh alias: ${_al}"
	done

	[ ! -e "${_marker}" ] || _fail "emacs.sh invoked python3 during pure checks: $(cat "${_marker}")"
)

### --------------------------------
### ARG PARSING / FALLBACK & ESHELL
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'PATH="${_BASE_PATH}" rm -rf -- "${_tmp}"' EXIT
	_bin="${_tmp}/bin"
	_home="${_tmp}/home"
	_em_log="${_tmp}/em.log"
	_ec_log="${_tmp}/ec.log"
	_cur_log="${_tmp}/cur.log"
	_marker="${_tmp}/python_called"
	mkdir -p "${_bin}" "${_home}"
	_make_shim_bin "${_bin}" awk cat chmod env grep id mkdir nohup rm sed sleep stty tr uname printf
	printf '#!/bin/sh\nprintf "called %%s\\n" "$*" >> "%s"\nexit 99\n' "${_marker}" >| "${_bin}/python3"
	printf '#!/bin/sh\nfor a in "$@"; do case "$a" in --daemon=*) [ "${EM_DAEMON_FAIL:-0}" = "1" ] && exit 1 ;; esac; printf "[%%s]\\n" "$a"; done > "%s"\nprintf "CT=%%s\\nRT=%%s\\n" "${COLORTERM:-}" "${RAW_TTY:-}" >> "%s"\n' "${_em_log}" "${_em_log}" >| "${_bin}/emacs"
	printf '#!/bin/sh\nfor a in "$@"; do printf "[%%s]\\n" "$a"; done > "%s"\nprintf "CT=%%s\\nRT=%%s\\n" "${COLORTERM:-}" "${RAW_TTY:-}" >> "%s"\nexit "${EC_EXIT:-0}"\n' "${_ec_log}" "${_ec_log}" >| "${_bin}/emacsclient"
	chmod 0755 "${_bin}/python3" "${_bin}/emacs" "${_bin}/emacsclient"

	export HOME="${_home}"
	export PATH="${_bin}"
	export XDG_RUNTIME_DIR="${_tmp}/rt space"
	mkdir -p "${XDG_RUNTIME_DIR}"
	export EMACS_SOCKET_NAME="${_tmp}/no_such.sock"
	unset DISPLAY WAYLAND_DISPLAY RAW_TTY LC_RAW_TTY UNIVERSAL_RAW_TTY FORCE_RAW_TTY

	. "${_ROOT}/library/desktop/emacs.sh"
	_restore_tty_cursor() { printf 'ok\n' >> "${_cur_log}"; }

	_emacs_run_nw -t --tty -nw -- -t -nw file.txt
	grep -qF '[--no-site-file]' "${_em_log}" || _fail "_emacs_run_nw missing --no-site-file"
	grep -qF '[--]' "${_em_log}" || _fail "_emacs_run_nw dropped --"
	[ "$(grep -cF '[-t]' "${_em_log}")" -eq 1 ] || _fail "_emacs_run_nw stripped -t after --"
	[ "$(grep -cF '[-nw]' "${_em_log}")" -eq 2 ] || _fail "_emacs_run_nw expected 2 -nw (flag + arg after --)"

	: >| "${_ec_log}"
	DISPLAY=":0"
	export DISPLAY
	RAW_TTY="1"
	export RAW_TTY
	eval 'emacsclient -- -e'
	grep -qF 'CT=truecolor' "${_ec_log}" || _fail "emacsclient -- -e should stay GUI mode, not raw"
	grep -qF '[--]' "${_ec_log}" || _fail "emacsclient dropped --"

	: >| "${_ec_log}"
	: >| "${_cur_log}"
	_rc=0
	(EC_EXIT=7; export EC_EXIT; eval 'emacsclient -e t') || _rc=$?
	[ "${_rc}" -eq 7 ] || _fail "emacsclient -e exit code expected 7, got ${_rc}"
	grep -qF 'RT=1' "${_ec_log}" || _fail "emacsclient -e should run raw without stripping RAW_TTY"
	[ -s "${_cur_log}" ] || _fail "emacsclient failed to restore cursor on non-zero exit under set -e"

	: >| "${_ec_log}"
	(FORCE_RAW_TTY=1; export FORCE_RAW_TTY; eval 'emacsclient -t file.txt')
	grep -qF 'RT=1' "${_ec_log}" || _fail "emacsclient -t should use raw tty env"

	case "${_HOST_OS}" in
		MINGW*|MSYS*|CYGWIN*) ;;
		*)
			_tricky="${_tmp}/dir \"q\" \\b"
			mkdir -p "${_tricky}"
			unset DISPLAY
			: >| "${_em_log}"
			(EM_DAEMON_FAIL=1; export EM_DAEMON_FAIL; eval 'emacs-eshell "${_tricky}"')
			grep -qF -- 'dir \"q\" \\b/' "${_em_log}" || _fail "emacs-eshell did not escape Elisp dir: $(cat "${_em_log}")"
			;;
	esac

	DISPLAY=":0"
	export DISPLAY
	: >| "${_em_log}"
	(EM_DAEMON_FAIL=1; export EM_DAEMON_FAIL; eval 'emacs-client gui.txt')
	grep -qF '[--no-site-file]' "${_em_log}" || _fail "emacs-client GUI fallback missing --no-site-file"
	grep -qF '[gui.txt]' "${_em_log}" || _fail "emacs-client GUI fallback missing arg"
	unset DISPLAY

	[ ! -e "${_marker}" ] || _fail "emacs.sh invoked python3 during arg/fallback checks"
)

### --------------------------------
### LIVE SOCKET / SYNC & TIMEOUT
### --------------------------------
(
	_stmp="$(mktemp -d /tmp/emXXXXXX)"
	trap 'PATH="${_BASE_PATH}" rm -rf -- "${_stmp}"' EXIT
	_py="$(_find_py)"
	_sock="${_stmp}/s"
	if ! _bind_unix_socket "${_py}" "${_sock}"; then
		exit 0
	fi
	_bin="${_stmp}/bin"
	_home="${_stmp}/h"
	_log="${_stmp}/ec.log"
	_env_log="${_stmp}/sge.log"
	_em_log="${_stmp}/em.log"
	_cur_log="${_stmp}/cur.log"
	_marker="${_stmp}/py"
	_fail_once="${_stmp}/fail_once"
	mkdir -p "${_bin}" "${_home}"
	_make_shim_bin "${_bin}" awk cat chmod env grep id ln mkdir nohup readlink realpath rm rmdir sed sleep stty tr uname printf
	printf '#!/bin/sh\nprintf "called\\n" >> "%s"\nexit 99\n' "${_marker}" >| "${_bin}/python3"

	cat <<SHIM >| "${_bin}/emacsclient"
#!/bin/sh
if [ "\${EC_HANG:-0}" = "1" ]; then
	exec sleep 10
fi
_prev=""
_eval=""
_has_cf=0
for a in "\$@"; do
	if [ "\${_prev}" = "e" ]; then
		_eval="\$a"
		_prev=""
	else
		case "\$a" in
			-e|--eval) _prev="e" ;;
			--create-frame) _has_cf=1 ;;
		esac
	fi
done
case "\${_eval}" in
	*"(+ 1 1)"*)
		[ -S "${_sock}" ] || exit 1
		printf '2\n'
		exit 0
		;;
	*"featurep"*)
		printf '"pgtk"\n'
		exit 0
		;;
	*"(setenv "*)
		printf '%s\n' "\${_eval}" > "${_env_log}"
		exit 0
		;;
	*"seq-some"*)
		exit 0
		;;
	*"(kill-emacs)"*)
		rm -f "${_sock}"
		printf 'KILLED\n' >> "${_log}"
		exit 0
		;;
esac
if [ "\${_has_cf}" -eq 1 ] && [ -f "${_fail_once}" ]; then
	rm -f "${_fail_once}"
	printf 'FAIL_ONCE\n' >> "${_log}"
	exit 1
fi
printf 'RUN:' >> "${_log}"
for a in "\$@"; do printf '[%s]' "\$a" >> "${_log}"; done
printf '\n' >> "${_log}"
exit 0
SHIM

	cat <<SHIM >| "${_bin}/emacs"
#!/bin/sh
printf 'START:XDG=[%s] ARGS=' "\${XDG_RUNTIME_DIR:-}" >> "${_em_log}"
for a in "\$@"; do printf '[%s]' "\$a" >> "${_em_log}"; done
printf '\n' >> "${_em_log}"
if [ "\${EM_REBIND:-0}" = "1" ]; then
	'${_py}' -B -c 'import os, socket, sys
p = sys.argv[1]
if os.path.exists(p): os.unlink(p)
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.bind(p); s.close()' "${_sock}"
fi
exit 0
SHIM
	chmod 0755 "${_bin}/python3" "${_bin}/emacsclient" "${_bin}/emacs"

	export HOME="${_home}"
	export PATH="${_bin}"
	export EMACS_SOCKET_NAME="${_sock}"
	export DISPLAY=":9"
	export WAYLAND_DISPLAY="wayland-7"
	export XDG_CURRENT_DESKTOP='KDE "Test" \$(id)'
	export XDG_RUNTIME_DIR="${_stmp}/rt dir"
	mkdir -p "${XDG_RUNTIME_DIR}"
	unset GTK_THEME RAW_TTY LC_RAW_TTY UNIVERSAL_RAW_TTY FORCE_RAW_TTY

	. "${_ROOT}/library/desktop/emacs.sh"
	_restore_tty_cursor() { printf 'ok\n' >> "${_cur_log}"; }

	[ "$(_emacs_target_display "${_sock}")" = "wayland-7" ] || _fail "pgtk target display should prefer WAYLAND_DISPLAY"
	_to_rc=0
	(EC_HANG=1; export EC_HANG; _emacs_timeout_eval 1 "(+ 1 1)" "${_sock}") || _to_rc=$?
	[ "${_to_rc}" -ne 0 ] || _fail "fallback timeout_eval did not abort hung emacsclient"
	_td_hang="$(EC_HANG=1; export EC_HANG; _emacs_target_display "${_sock}")"
	[ "${_td_hang}" = ":9" ] || _fail "target_display timeout fallback expected :9, got ${_td_hang}"

	_emacs_sync_gui_env "${_sock}"
	grep -qF '(setenv "XDG_CURRENT_DESKTOP" "KDE \"Test\" \\$(id)")' "${_env_log}" || _fail "sync_gui_env escaped or evaled value wrong: $(cat "${_env_log}")"
	grep -qF '(setenv "GTK_THEME" nil)' "${_env_log}" || _fail "sync_gui_env did not nil unset GTK_THEME"
	grep -qF '(setenv "RAW_TTY" nil)' "${_env_log}" || _fail "sync_gui_env did not nil RAW_TTY"

	: >| "${_log}"
	eval 'emacs-client -- -t'
	grep -qF '[--display][wayland-7][--create-frame][--][-t]' "${_log}" || _fail "emacs-client -- -t did not open GUI frame: $(cat "${_log}")"

	: >| "${_fail_once}"
	: >| "${_log}"
	: >| "${_em_log}"
	(EM_REBIND=1; export EM_REBIND; eval 'emacs-client note.org')
	grep -qF 'FAIL_ONCE' "${_log}" || _fail "expected initial frame failure"
	grep -qF 'KILLED' "${_log}" || _fail "recovery did not stop daemon"
	grep -qF "START:XDG=[${XDG_RUNTIME_DIR}]" "${_em_log}" || _fail "start_daemon mangled XDG_RUNTIME_DIR with spaces: $(cat "${_em_log}")"
	grep -qF '[--create-frame][note.org]' "${_log}" || _fail "recovery did not reopen frame"

	: >| "${_log}"
	_emacs_sync_auth_symlink "${_sock}"
	[ -e "${_home}/.emacs.d/var/server/auth/server" ] || _fail "sync_auth_symlink did not create auth link"
	eval 'emacs-kill'
	[ ! -e "${_sock}" ] || _fail "emacs-kill did not remove socket"

	if _bind_unix_socket "${_py}" "${_sock}"; then
		_emacs_cleanup_socket "${_sock}"
		[ ! -e "${_sock}" ] || _fail "_emacs_cleanup_socket did not remove owned stale socket"
	fi
	[ ! -e "${_marker}" ] || _fail "emacs.sh invoked python3 during live socket tests"
)

printf 'OK: test-emacs.sh\n'
