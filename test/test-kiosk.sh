#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Desktop Kiosk Module (POSIX, Zero-Python Fast Paths & E2E)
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

_TMP="$(mktemp -d)"
trap 'PATH="${_BASE_PATH}"; rm -rf -- "${_TMP}"' EXIT INT TERM

_NO_PY_BIN="${_TMP}/no-py-bin"
_make_shim_bin "${_NO_PY_BIN}" sh env printf awk sed grep tr cut cat head mkdir rm chmod mktemp uname id dirname basename pwd touch ls
cat << 'EOF' >| "${_NO_PY_BIN}/python3"
#!/bin/sh
printf 'PY_SPAWNED\n' >&2
exit 99
EOF
chmod 0755 "${_NO_PY_BIN}/python3"

_HOME="${_TMP}/home"
_RUN="${_TMP}/run"
_LOG_DIR="${_TMP}/logs"
_XDG_CFG="${_TMP}/xdg-cfg"
_XDG_DATA="${_TMP}/xdg-data"
mkdir -p "${_HOME}" "${_RUN}" "${_LOG_DIR}" "${_XDG_CFG}" "${_XDG_DATA}"

_MOCK_SESSION="${_TMP}/mock-session.sh"
cat << 'EOF' >| "${_MOCK_SESSION}"
_ui_err() { printf 'UI_ERR: %s\n' "$*" >&2; }
_detect_os() { printf 'linux\n'; }
_detect_enabled_shell() { printf '/bin/sh\n'; }
_has_bin() { command -v "$1" > "/dev/null" 2>&1; }
_resolve_bin() { command -v "$1" 2> "/dev/null"; }
_sanitize_graphical_env() {
	export RAW_TTY="dirty"
	export DBUS_SESSION_BUS_ADDRESS="unix:path=/tmp/dirty"
}
_get_shell_log_dir() { printf '%s\n' "${TEST_LOG_DIR}"; }
_resolve_graphical_app() { printf '%s\n' "$1"; }
_resolve_desktop_font() { printf 'JetBrainsMono Nerd Font\n'; }
_setup_cursor_env() { export XCURSOR_THEME="Adwaita" XCURSOR_SIZE="24"; }
_prepare_openbox_cursor_overlay() { :; }
_wayland_session_env() {
	export XDG_SESSION_TYPE="wayland"
	export _RESOLVED_COLOR_SCHEME="dark"
	export XCURSOR_THEME="Adwaita"
	export XCURSOR_SIZE="24"
}
_x11_session_env() {
	export XDG_SESSION_TYPE="x11"
	export _RESOLVED_COLOR_SCHEME="light"
	export GTK_APPLICATION_PREFER_DARK_THEME="0"
	export GTK_THEME="adw-gtk3"
	export _RESOLVED_ICON_THEME="Adwaita"
	export XCURSOR_THEME="Adwaita"
	export XCURSOR_SIZE="24"
}
_freebsd_vt_bounce() { return 0; }
_is_terminal_app() { [ "$1" = "htop" ]; }
_session_cmd_file() {
	_scf="${TEST_RUN_DIR}/cmd.sh"
	printf '#!/bin/sh\nexec "$@"\n' >| "${_scf}"
	chmod 0700 "${_scf}"
	printf '%s\n' "${_scf}"
}
_preflight_wayland() {
	[ "${TEST_PREFLIGHT_FAIL:-0}" = "1" ] && return 127
	command -v "$1" > "/dev/null" 2>&1
}
_x11_driver_preflight() { return 0; }
_resolve_vt_arg() { printf 'vt7\n'; }
_resolve_free_display() { printf ':42\n'; }
_emit_x11_root_pixmap_block() { printf 'printf root-bg > "/dev/null"\n'; }
_write_picom_conf() { printf 'vsync = true;\n' >| "$1"; }
_emit_x11_compositor_block() { printf 'printf comp > "/dev/null"\n'; }
_exec_x11() {
	printf 'EXEC_X11:%s|%s\n' "${EMACS_OS_MODE:-}" "$*" >> "${TEST_TRACE}"
	return 0
}
_dispatch_display_server() {
	printf 'DISPATCH:%s|%s|%s\n' "$1" "${_SHELL_DISPATCH_PROBE:-0}" "$2" >> "${TEST_TRACE}"
	return 0
}
_get_wayland_wm_pipeline() { printf 'sway labwc cage\n'; }
_get_x11_wm_pipeline() { printf 'openbox matchbox\n'; }
_show_wm_pipeline() { printf 'PIPELINE:%s\n' "$1"; }
_SHELL_DESKTOP_SESSION_LOADED=1
EOF

_BOOT_SH=""
for _cand_sh in zsh bash ksh oksh sh; do
	_cand_path="$(PATH="${_BASE_PATH}" command -v "${_cand_sh}" 2> "/dev/null" || true)"
	if [ -n "${_cand_path}" ] && "${_cand_path}" -c 'f-f() { :; }' 2> "/dev/null"; then
		_BOOT_SH="${_cand_path}"
		break
	fi
done
unset _cand_sh _cand_path

if [ -n "${_BOOT_SH}" ]; then
	(
		export PATH="${_NO_PY_BIN}"
		export _SHELL_SCAN_PATH="${_NO_PY_BIN}"
		export HOME="${_HOME}"
		export XDG_CONFIG_HOME="${_XDG_CFG}"
		export XDG_DATA_HOME="${_XDG_DATA}"
		export SHELL_REPO_DIR="${_ROOT}"
		unset BASH_ENV ENV DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP _SHELL_DESKTOP_KIOSK_LOADED _SHELL_DESKTOP_COMMON_LOADED _SHELL_DESKTOP_SESSION_LOADED _DSK_DIR _DSK_PY _SHELL_CACHE_DIR
		# shellcheck disable=SC2016
		"${_BOOT_SH}" -eu -c '
			_ui_step() { :; }; _ui_sub() { :; }; _ui_info() { :; }; _ui_ok() { :; }; _ui_warn() { :; }; _ui_err() { :; }; _ui_banner() { :; }
			. "${SHELL_REPO_DIR}/core/detect.sh"
			. "${SHELL_REPO_DIR}/core/path.sh"
			. "${SHELL_REPO_DIR}/library/desktop.sh"
			[ -z "${_SHELL_DESKTOP_KIOSK_LOADED:-}" ] || exit 11
			for _al in graphical-launcher-wayland wgui graphical-launcher-x11 xgui graphical-launcher gui emacs-window-manager-wayland wewm wew emacs-window-manager-x11 xewm xew exwm exw emacs-window-manager ewm ew; do
				alias "${_al}" > "/dev/null" 2>&1 || { printf "missing alias %s\n" "${_al}" >&2; exit 12; }
			done
		'
	) || _fail "boot via desktop.sh spawned python3 or missed aliases"
fi

_boot_err="$(
	export PATH="${_NO_PY_BIN}"
	export HOME="${_HOME}"
	export XDG_CONFIG_HOME="${_XDG_CFG}"
	export XDG_DATA_HOME="${_XDG_DATA}"
	export XDG_RUNTIME_DIR="${_RUN}"
	export SHELL_REPO_DIR="${_ROOT}"
	export TEST_LOG_DIR="${_LOG_DIR}"
	export TEST_RUN_DIR="${_RUN}"
	export MOCK_SESSION="${_MOCK_SESSION}"
	unset BASH_ENV ENV _SHELL_DESKTOP_KIOSK_LOADED _SHELL_DESKTOP_COMMON_LOADED _SHELL_DESKTOP_SESSION_LOADED _DSK_DIR _DSK_PY _SHELL_DISPATCH_PROBE _DSKK_KEEP_EMACS_OS EMACS_OS_MODE
	# shellcheck disable=SC2016
	sh -eu -c '
		. "${MOCK_SESSION}"
		. "${SHELL_REPO_DIR}/library/desktop/kiosk.sh"
		[ -z "${_SHELL_DESKTOP_COMMON_LOADED:-}" ] || exit 21
		_kiosk_has_forced_backend -w sway foot || exit 22
		_kiosk_has_forced_backend --wm=openbox xterm || exit 23
		_kiosk_has_forced_backend --cage foot || exit 24
		if _kiosk_has_forced_backend foot; then exit 25; fi
		if _kiosk_has_forced_backend -- --sway; then exit 26; fi
		_out_w="$(graphical_launcher_wayland -l)"
		[ "${_out_w}" = "PIPELINE:wayland" ] || exit 27
		_out_x="$(graphical_launcher_x11 --list)"
		[ "${_out_x}" = "PIPELINE:x11" ] || exit 28
		_rc=0
		graphical_launcher_wayland -w 2> "/dev/null" || _rc=$?
		[ "${_rc}" -eq 2 ] || exit 29
		_rc=0
		graphical_launcher_x11 --wm 2> "/dev/null" || _rc=$?
		[ "${_rc}" -eq 2 ] || exit 30
		_rc=0
		graphical_launcher_wayland 2> "/dev/null" || _rc=$?
		[ "${_rc}" -eq 127 ] || exit 31
		_probe_err="$(_SHELL_DISPATCH_PROBE=1 graphical_launcher_wayland 2>&1 || true)"
		[ -z "${_probe_err}" ] || exit 32
		_rc=0
		graphical_launcher_x11 2> "/dev/null" || _rc=$?
		[ "${_rc}" -eq 127 ] || exit 33
		_probe_err_x="$(_SHELL_DISPATCH_PROBE=1 graphical_launcher_x11 2>&1 || true)"
		[ -z "${_probe_err_x}" ] || exit 34
	' 2>&1
)" || _fail "zero-python fast paths failed: ${_boot_err}"
case "${_boot_err}" in
	*PY_SPAWNED*) _fail "fast path spawned python3: ${_boot_err}" ;;
esac

_PY_BIN="$(_find_py)"
if [ -n "${_PY_BIN}" ]; then
	_MOCK_BIN="${_TMP}/mock-bin"
	_make_shim_bin "${_MOCK_BIN}" sh env printf awk sed grep tr cut cat head mkdir rm chmod mktemp uname id dirname basename pwd touch ls
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_PY_BIN}" >| "${_MOCK_BIN}/python3"
	chmod 0755 "${_MOCK_BIN}/python3"

	_TRACE="${_TMP}/trace.log"
	: >| "${_TRACE}"

	for _wm in sway labwc cage; do
		cat << EOF >| "${_MOCK_BIN}/${_wm}"
#!/bin/sh
printf 'WM:${_wm}|EOS=%s|KEEP=%s|ARGS=%s\n' "\${EMACS_OS_MODE:-}" "\${_DSKK_KEEP_EMACS_OS:-}" "\$*" >> "${_TRACE}"
exit 0
EOF
		chmod 0755 "${_MOCK_BIN}/${_wm}"
	done

	for _noop in Xorg openbox matchbox emacs; do
		printf '#!/bin/sh\nexit 0\n' >| "${_MOCK_BIN}/${_noop}"
		chmod 0755 "${_MOCK_BIN}/${_noop}"
	done

	cat << EOF >| "${_MOCK_BIN}/xauth"
#!/bin/sh
_stdin=""
case "\$*" in
	*"source -"*) _stdin="\$(cat)" ;;
esac
printf 'XAUTH:ARGS=%s|STDIN=%s\n' "\$*" "\${_stdin}" >> "${_TRACE}"
exit 0
EOF
	chmod 0755 "${_MOCK_BIN}/xauth"

	cat << EOF >| "${_MOCK_BIN}/xinit"
#!/bin/sh
printf 'XINIT:ARGS=%s|DISP=%s|HAS_XINIT=%s\n' "\$*" "\${DISPLAY:-}" "\$([ -x "\$1" ] && echo yes || echo no)" >> "${_TRACE}"
if [ -f "\$1" ] && grep -q 'matchbox -use_titlebar no' "\$1"; then
	printf 'XINIT_MATCHBOX_OK\n' >> "${_TRACE}"
fi
if [ -f "\$1" ] && grep -q 'openbox --config-file' "\$1"; then
	printf 'XINIT_OPENBOX_OK\n' >> "${_TRACE}"
fi
exit 0
EOF
	chmod 0755 "${_MOCK_BIN}/xinit"

	cat << EOF >| "${_MOCK_BIN}/emacs-pgtk"
#!/bin/sh
printf 'EMACS_EWM:EOS=%s|MOD=%s|ARGS=%s\n' "\${EMACS_OS_MODE:-}" "\${EWM_MODULE_PATH:-}" "\$*" >> "${_TRACE}"
exit 0
EOF
	chmod 0755 "${_MOCK_BIN}/emacs-pgtk"

	_E2E_SCRIPT="${_TMP}/e2e.sh"
	cat << 'EOF' >| "${_E2E_SCRIPT}"
set -eu
. "${MOCK_SESSION}"
. "${SHELL_REPO_DIR}/library/desktop/kiosk.sh"
IFS=":"
trap 'printf "PARENT_TRAP_OK\n" >> "${TEST_TRACE}"' EXIT
graphical_launcher_wayland -w sway foot
graphical_launcher_wayland -w labwc foot
graphical_launcher_wayland --cage foot
[ "${IFS}" = ":" ] || exit 41
[ "${RAW_TTY}" = "orig" ] || exit 42
[ "${DISPLAY}" = ":0" ] || exit 43
[ "${WAYLAND_DISPLAY}" = "wayland-0" ] || exit 44
[ "${DBUS_SESSION_BUS_ADDRESS}" = "unix:path=/tmp/orig" ] || exit 45
[ "${XDG_SESSION_TYPE}" = "tty" ] || exit 46
[ "${EMACS_OS_MODE}" = "keep-parent" ] || exit 47
[ "${EMACSLOADPATH}" = "/orig/lisp" ] || exit 48
[ -z "${_DSKK_KEEP_EMACS_OS:-}" ] || exit 49
[ -n "${_DSK_DIR:-}" ] || exit 50
[ -n "${_DSK_PY:-}" ] || exit 51

graphical_launcher_x11 --openbox xterm
graphical_launcher_x11 --matchbox xterm
[ "${DISPLAY}" = ":0" ] || exit 52
[ "${IFS}" = ":" ] || exit 53

emacs_window_manager_wayland -k
[ "${EMACS_OS_MODE}" = "keep-parent" ] || exit 54

emacs_window_manager_x11
[ "${EMACS_OS_MODE}" = "keep-parent" ] || exit 55

graphical_launcher foot
graphical_launcher -w sway foot
[ -z "${_SHELL_DISPATCH_PROBE:-}" ] || exit 56
EOF

	_e2e_rc=0
	(
		export PATH="${_MOCK_BIN}"
		export HOME="${_HOME}"
		export XDG_CONFIG_HOME="${_XDG_CFG}"
		export XDG_DATA_HOME="${_XDG_DATA}"
		export XDG_RUNTIME_DIR="${_RUN}"
		export SHELL_REPO_DIR="${_ROOT}"
		export TEST_LOG_DIR="${_LOG_DIR}"
		export TEST_RUN_DIR="${_RUN}"
		export TEST_TRACE="${_TRACE}"
		export MOCK_SESSION="${_MOCK_SESSION}"
		export _KIOSK_GTK3_MODE="no"
		export RAW_TTY="orig"
		export DISPLAY=":0"
		export WAYLAND_DISPLAY="wayland-0"
		export DBUS_SESSION_BUS_ADDRESS="unix:path=/tmp/orig"
		export XDG_SESSION_TYPE="tty"
		export EMACS_OS_MODE="keep-parent"
		export EMACSLOADPATH="/orig/lisp"
		unset BASH_ENV ENV _SHELL_DESKTOP_KIOSK_LOADED _SHELL_DESKTOP_COMMON_LOADED _SHELL_DESKTOP_SESSION_LOADED _DSK_DIR _DSK_PY _SHELL_DISPATCH_PROBE _DSKK_KEEP_EMACS_OS PROFILE_REPO_DIR
		sh -eu "${_E2E_SCRIPT}"
	) || _e2e_rc=$?
	[ "${_e2e_rc}" -eq 0 ] || _fail "mocked launcher execution or isolation failed (rc=${_e2e_rc})"

	grep -q 'WM:sway|EOS=|KEEP=|ARGS=-c .*/sway-gui.conf' "${_TRACE}" || _fail "sway launch trace mismatch"
	grep -q 'WM:labwc|EOS=|KEEP=|ARGS=-C .*/labwc-gui -s .*/wayland-entry.sh' "${_TRACE}" || _fail "labwc launch trace mismatch"
	grep -q 'WM:cage|EOS=|KEEP=|ARGS=-s -- .*/wayland-entry.sh' "${_TRACE}" || _fail "cage launch trace mismatch"
	grep -q 'WM:sway|EOS=wayland|KEEP=|ARGS=-c .*/sway-gui.conf' "${_TRACE}" || _fail "wewm fallback did not preserve EMACS_OS_MODE or leaked flag"
	grep -q 'XINIT_OPENBOX_OK' "${_TRACE}" || _fail "openbox xinit marker missing"
	grep -q 'XINIT_MATCHBOX_OK' "${_TRACE}" || _fail "matchbox xinit marker missing"
	grep -q 'XAUTH:ARGS=-q -f .*/serverauth source -|STDIN=add :42 \. [0-9a-f]' "${_TRACE}" || _fail "xauth cookie not sent via stdin"
	grep -q 'XAUTH:ARGS=-q remove :42|' "${_TRACE}" || _fail "xauth remove missing on cleanup"
	if grep -Eq 'XAUTH:ARGS=[^|]*[0-9a-f]{32}' "${_TRACE}"; then
		_fail "xauth cookie leaked in argv"
	fi
	grep -q 'EXEC_X11:x11|.*/emacs -mm' "${_TRACE}" || _fail "xewm launch trace mismatch"
	grep -q 'DISPATCH:graphical-launcher|1|foot' "${_TRACE}" || _fail "gui probe flag missing"
	grep -q 'DISPATCH:graphical-launcher|0|-w' "${_TRACE}" || _fail "gui probe flag set on forced backend"
	grep -q 'PARENT_TRAP_OK' "${_TRACE}" || _fail "parent EXIT trap was clobbered"

	_leftover="$(sh -c 'for _e in "$1/$2"*; do if [ -e "${_e}" ] || [ -L "${_e}" ]; then printf "%s\n" "${_e}"; fi; done' _ "${_RUN}" "kiosk-")"
	[ -z "${_leftover}" ] || _fail "kiosk work_dir not cleaned up: ${_leftover}"

	mkdir -p "${_HOME}/.local/lib"
	touch "${_HOME}/.local/lib/libewm_core.so"
	_NATIVE_BIN="${_TMP}/native-bin"
	_make_shim_bin "${_NATIVE_BIN}" sh env printf awk sed grep tr cut cat head mkdir rm chmod mktemp uname id dirname basename pwd touch ls
	cp "${_NO_PY_BIN}/python3" "${_NATIVE_BIN}/python3"
	cp "${_MOCK_BIN}/emacs-pgtk" "${_NATIVE_BIN}/emacs-pgtk"
	cp "${_MOCK_BIN}/emacs" "${_NATIVE_BIN}/emacs"
	cp "${_MOCK_BIN}/Xorg" "${_NATIVE_BIN}/Xorg"
	cp "${_MOCK_BIN}/xinit" "${_NATIVE_BIN}/xinit"

	_native_err="$(
		export PATH="${_NATIVE_BIN}"
		export HOME="${_HOME}"
		export XDG_CONFIG_HOME="${_XDG_CFG}"
		export XDG_DATA_HOME="${_XDG_DATA}"
		export XDG_RUNTIME_DIR="${_RUN}"
		export SHELL_REPO_DIR="${_ROOT}"
		export TEST_LOG_DIR="${_LOG_DIR}"
		export TEST_RUN_DIR="${_RUN}"
		export TEST_TRACE="${_TRACE}"
		export MOCK_SESSION="${_MOCK_SESSION}"
		unset BASH_ENV ENV _SHELL_DESKTOP_KIOSK_LOADED _SHELL_DESKTOP_COMMON_LOADED _SHELL_DESKTOP_SESSION_LOADED _DSK_DIR _DSK_PY _SHELL_DISPATCH_PROBE _DSKK_KEEP_EMACS_OS EMACS_OS_MODE
		# shellcheck disable=SC2016
		sh -eu -c '
			. "${MOCK_SESSION}"
			. "${SHELL_REPO_DIR}/library/desktop/kiosk.sh"
			emacs_window_manager_wayland --debug-init
			emacs_window_manager_x11 --debug-init
		' 2>&1
	)" || _fail "native wewm/xewm failed: ${_native_err}"
	case "${_native_err}" in
		*PY_SPAWNED*) _fail "native wewm/xewm spawned python3: ${_native_err}" ;;
	esac
	grep -q 'EMACS_EWM:EOS=wayland|MOD=.*/libewm_core.so|ARGS=--fg-daemon=ewm' "${_TRACE}" || _fail "native wewm trace missing"
fi

[ ! -e "${_ROOT}/library/desktop/_desktop/__pycache__" ] || _fail "unexpected __pycache__ in _desktop"

case "${_HOST_OS}" in
	MINGW*|MSYS*|CYGWIN*|*_NT*) ;;
	*)
		sh -n "${_ROOT}/library/desktop/kiosk.sh" || _fail "sh -n kiosk.sh failed"
		sh -n "$0" || _fail "sh -n test-kiosk.sh failed"
		;;
esac

printf 'OK: test-kiosk.sh\n'
