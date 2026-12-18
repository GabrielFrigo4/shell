#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Desktop Session Module (POSIX, Zero-Python & Security)
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
_BASE_PATH="${PATH}"
_HOST_OS="$(uname -s 2> "/dev/null" || true)"

_fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}

_is_windows() {
	case "${_HOST_OS}" in
		MINGW*|MSYS*|CYGWIN*|*_NT*) return 0 ;;
	esac
	return 1
}

_octal_mode() {
	if command stat -c '%a' "$1" 2> "/dev/null"; then
		return 0
	fi
	command stat -f '%Lp' "$1" 2> "/dev/null"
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

_SESSION="${_ROOT}/library/desktop/session.sh"
_TMP="$(mktemp -d)"
trap 'PATH="${_BASE_PATH}"; rm -rf -- "${_TMP}"' EXIT INT TERM

if grep -Eq '(^|[[:space:];])local[[:space:]]' "${_SESSION}"; then
	_fail "session.sh must contain zero local declarations"
fi
if grep -Eq '(^|[[:space:];])eval([[:space:]]|$)' "${_SESSION}"; then
	_fail "session.sh must contain zero eval calls"
fi
if grep -qE "echo -n|grep -m" "${_SESSION}"; then
	_fail "session.sh must not use echo -n or grep -m"
fi
if grep -Fq "\$'" "${_SESSION}"; then
	_fail "session.sh must not use ANSI-C quoting"
fi
if ! grep -Fq "_SHELL_DESKTOP_SESSION_LOADED=1" "${_SESSION}"; then
	_fail "session.sh missing _SHELL_DESKTOP_SESSION_LOADED=1 guard"
fi

_NO_PY_BIN="${_TMP}/no-py-bin"
_ABSENT_PY_BIN="${_TMP}/absent-py-bin"
_make_shim_bin "${_NO_PY_BIN}" sh env printf awk sed grep tr cut cat head mkdir rm chmod mktemp uname id dirname basename pwd touch ls cp mv cmp ln stat
_make_shim_bin "${_ABSENT_PY_BIN}" sh env printf awk sed grep tr cut cat head mkdir rm chmod mktemp uname id dirname basename pwd touch ls cp mv cmp ln stat
cat << 'EOF' >| "${_NO_PY_BIN}/python3"
#!/bin/sh
printf 'PY_SPAWNED\n' >&2
exit 99
EOF
chmod 0755 "${_NO_PY_BIN}/python3"

_BOOT_SH="sh"
if ! sh -c 'f-f() { :; }' 2> "/dev/null"; then
	if PATH="${_BASE_PATH}" command -v bash > "/dev/null" 2>&1; then
		_BOOT_SH="$(PATH="${_BASE_PATH}" command -v bash)"
	elif PATH="${_BASE_PATH}" command -v zsh > "/dev/null" 2>&1; then
		_BOOT_SH="$(PATH="${_BASE_PATH}" command -v zsh)"
	fi
fi

_BOOT_HOME="${_TMP}/boot-home"
mkdir -p "${_BOOT_HOME}"
_BOOT_ERR="${_TMP}/boot.err"
if ! env HOME="${_BOOT_HOME}" PATH="${_NO_PY_BIN}" SHELL_REPO_DIR="${_ROOT}" "${_BOOT_SH}" -c '
	set -eu
	. "${SHELL_REPO_DIR}/library/desktop.sh"
	[ -z "${_SHELL_DESKTOP_SESSION_LOADED:-}" ] || exit 11
	[ -z "${_SHELL_DESKTOP_COMMON_LOADED:-}" ] || exit 12
' 2>| "${_BOOT_ERR}"; then
	cat "${_BOOT_ERR}" >&2
	_fail "desktop.sh boot failed or eagerly loaded session/common"
fi
if grep -q "PY_SPAWNED" "${_BOOT_ERR}"; then
	_fail "desktop.sh boot spawned python3"
fi

_HOME="${_TMP}/home"
_RUN="${_TMP}/run"
_XDG_CFG="${_TMP}/xdg-cfg"
_XDG_DATA="${_TMP}/xdg-data"
_XDG_STATE="${_TMP}/xdg-state"
mkdir -p "${_HOME}" "${_RUN}" "${_XDG_CFG}/qt6ct" "${_XDG_DATA}/icons/MyXdgCursor/cursors" \
	"${_XDG_DATA}/applications" "${_XDG_DATA}/profile/terminals/xterm" "${_XDG_STATE}"
touch "${_XDG_DATA}/icons/MyXdgCursor/cursors/size_ver" \
	"${_XDG_DATA}/icons/MyXdgCursor/cursors/size_hor" \
	"${_XDG_DATA}/icons/MyXdgCursor/cursors/size_fdiag" \
	"${_XDG_DATA}/icons/MyXdgCursor/cursors/size_bdiag"
printf '[Appearance]\nstyle=Fusion\n' >| "${_XDG_CFG}/qt6ct/qt6ct.conf"
printf 'XTerm*faceSize: 12\n' >| "${_XDG_DATA}/profile/terminals/xterm/Xresources"

_FC_COUNT="${_TMP}/fc.count"
_FC_MODE="${_TMP}/fc.mode"
cat << EOF >| "${_NO_PY_BIN}/fc-list"
#!/bin/sh
printf '1\n' >> "${_FC_COUNT}"
_m="\$(cat "${_FC_MODE}" 2> "/dev/null" || printf 'none')"
case "\${_m}" in
	none) printf 'SomeRandomFont\n' ;;
	nerd) printf 'DejaVu Sans\nJetBrainsMono Nerd Font,JetBrainsMono NF\n' ;;
	gnome) printf 'Cantarell\nNoto Sans\n' ;;
	kde) printf 'Noto Sans\nCantarell\n' ;;
esac
EOF
chmod 0755 "${_NO_PY_BIN}/fc-list"

cat << 'EOF' >| "${_NO_PY_BIN}/gsettings"
#!/bin/sh
if [ "${1:-}" = "get" ] && [ "${2:-}" = "org.gnome.desktop.interface" ]; then
	printf "'MyXdgCursor'\n"
fi
exit 0
EOF
chmod 0755 "${_NO_PY_BIN}/gsettings"

_UNIT_ERR="${_TMP}/unit.err"
env HOME="${_HOME}" XDG_RUNTIME_DIR="${_RUN}" XDG_CONFIG_HOME="${_XDG_CFG}" \
	XDG_DATA_HOME="${_XDG_DATA}" XDG_STATE_HOME="${_XDG_STATE}" \
	PATH="${_NO_PY_BIN}" SHELL_REPO_DIR="${_ROOT}" _FC_COUNT="${_FC_COUNT}" \
	_FC_MODE="${_FC_MODE}" _TMP="${_TMP}" _DETECTED_OS="linux" \
	sh -eu -c '
		_propagate_session_theme_env() { :; }
		_detect_desktop_theme() { printf "%s\n" "${1:-gnome}"; }
		_detect_color_scheme() { printf "dark\n"; }
		_resolve_gtk_theme() { printf "adw-gtk3-dark\n"; }
		_resolve_icon_theme() { printf "Adwaita\n"; }
		. "${SHELL_REPO_DIR}/library/desktop/session.sh"
		[ "${_SHELL_DESKTOP_SESSION_LOADED:-}" = "1" ] || exit 10

		for _fn in \
			_dispatch_display_server _emit_x11_compositor_block _emit_x11_root_pixmap_block \
			_exec_x11 _exec_wayland _freebsd_vt_bounce _get_shell_log_dir _is_terminal_app \
			_preflight_wayland _prepare_openbox_cursor_overlay _resolve_desktop_font \
			_resolve_free_display _resolve_graphical_app _resolve_vt_arg _sanitize_graphical_env \
			_session_cmd_file _setup_cursor_env _wayland_session_env _write_picom_conf \
			_x11_driver_preflight _x11_session_env _has_wayland _has_x11 start_session \
			desktop_session_wayland desktop_session_x11 window_manager_wayland \
			window_manager_x11 window_manager _tty_env_snapshot _generate_wwm_bar_script \
			_generate_openbox_menu_xml; do
			command -v "${_fn}" > "/dev/null" 2>&1 || { printf "missing %s\n" "${_fn}" >&2; exit 11; }
		done

		_x="$(_dsks_xml_escape "a&<b>\"c\"'\''d'\''")"
		[ "${_x}" = "a&amp;&lt;b&gt;&quot;c&quot;&apos;d&apos;" ] || { printf "xml=%s\n" "${_x}" >&2; exit 12; }

		_snap="$(RAW_TTY="it'\''s" _IS_RAW_TTY_CACHED=1 _tty_env_snapshot)"
		printf "%s\n" "${_snap}" | grep -Fq "export RAW_TTY='\''it'\''\\'\'''\''s'\''" || exit 13
		printf "%s\n" "${_snap}" | grep -Fq "_IS_RAW_TTY_CACHED='\''1'\''" || exit 14
		printf "%s\n" "${_snap}" | grep -Fq "unset LC_RAW_TTY" || exit 15

		: >| "${_FC_COUNT}"
		printf "none" >| "${_FC_MODE}"
		_f="$(_resolve_desktop_font pantheon)"
		[ "${_f}" = "Sans" ] || exit 16
		_cnt="$(awk "END{print NR+0}" "${_FC_COUNT}")"
		_cnt="$(printf "%s" "${_cnt}" | tr -d " ")"
		[ "${_cnt}" = "1" ] || { printf "fc_cnt=%s\n" "${_cnt}" >&2; exit 17; }

		printf "nerd" >| "${_FC_MODE}"
		[ "$(_resolve_desktop_font gnome)" = "JetBrainsMono Nerd Font" ] || exit 18
		printf "gnome" >| "${_FC_MODE}"
		[ "$(_resolve_desktop_font gnome)" = "Cantarell" ] || exit 19
		printf "kde" >| "${_FC_MODE}"
		[ "$(_resolve_desktop_font kde)" = "Noto Sans" ] || exit 20

		_ini="${_TMP}/test.ini"
		printf "[Settings]\na.b=keep\nkey=old\n" >| "${_ini}"
		_set_ini_key "${_ini}" "key" "v|&\\1=2"
		_set_ini_key "${_ini}" "axb" "literal"
		grep -Fqx "a.b=keep" "${_ini}" || exit 21
		grep -Fqx "key=v|&\\1=2" "${_ini}" || { cat "${_ini}" >&2; exit 22; }
		grep -Fqx "axb=literal" "${_ini}" || exit 23

		unset DISPLAY
		_setup_cursor_env gnome dark
		case ":${XCURSOR_PATH}:" in
			*":${XDG_DATA_HOME}/icons:"*) ;;
			*) printf "XCURSOR_PATH=%s\n" "${XCURSOR_PATH}" >&2; exit 24 ;;
		esac
		[ "${XCURSOR_THEME}" = "MyXdgCursor" ] || { printf "XCURSOR_THEME=%s\n" "${XCURSOR_THEME}" >&2; exit 25; }
		[ -e "${XDG_CONFIG_HOME}/gtk-3.0/settings.ini" ] || exit 26
		grep -Fq "gtk-cursor-theme-name=MyXdgCursor" "${XDG_CONFIG_HOME}/gtk-3.0/settings.ini" || exit 27
		grep -Fq "Inherits=MyXdgCursor" "${XDG_DATA_HOME}/icons/default/index.theme" || exit 28

		_ov="$(_prepare_openbox_cursor_overlay "MyXdgCursor" "${_TMP}/ov")"
		[ "${_ov}" = "${_TMP}/ov" ] || exit 29
		[ -L "${_TMP}/ov/MyXdgCursor/cursors/top_side" ] || [ -f "${_TMP}/ov/MyXdgCursor/cursors/top_side" ] || exit 30

		unset QT_QPA_PLATFORMTHEME
		_apply_common_theme_exports gnome dark 0
		[ "${QT_QPA_PLATFORMTHEME}" = "qt6ct" ] || exit 31

		WAYLAND_DISPLAY="w0"
		export WAYLAND_DISPLAY
		_x11_session_env gnome 0
		[ -z "${WAYLAND_DISPLAY:-}" ] || exit 32
		[ -f "${HOME}/.Xresources" ] || exit 33
		grep -Fq "XTerm*faceSize: 12" "${HOME}/.Xresources" || exit 34

		DISPLAY=":9"
		export DISPLAY
		_wayland_session_env gnome 0
		[ -z "${DISPLAY:-}" ] || exit 35
		[ "${XDG_SESSION_TYPE}" = "wayland" ] || exit 36

		[ "$(_resolve_vt_arg /dev/ttyv0)" = "vt1" ] || exit 37
		[ "$(_resolve_vt_arg /dev/ttyva)" = "vt11" ] || exit 38
		[ "$(_resolve_vt_arg /dev/tty3)" = "vt3" ] || exit 39

		printf "#!/bin/sh\nexit 0\n" >| "${_TMP}/myguiapp"
		chmod 0755 "${_TMP}/myguiapp"
		printf "[Desktop Entry]\nType=Application\nExec=myguiapp\nTerminal=false\n" >| "${XDG_DATA_HOME}/applications/org.test.myguiapp.desktop"
		if ( PATH="${_TMP}:${PATH}"; _is_terminal_app myguiapp ); then
			exit 40
		fi
		printf "[Desktop Entry]\nType=Application\nExec=mytermapp\nTerminal=true\n" >| "${XDG_DATA_HOME}/applications/mytermapp.desktop"
		printf "#!/bin/sh\nexit 0\n" >| "${_TMP}/mytermapp"
		chmod 0755 "${_TMP}/mytermapp"
		( PATH="${_TMP}:${PATH}"; _is_terminal_app mytermapp ) || exit 41
		printf "#!/bin/sh\nexit 0\n" >| "${_TMP}/my.gui.app"
		chmod 0755 "${_TMP}/my.gui.app"
		printf "[Desktop Entry]\nType=Application\nExec=/usr/bin/my.gui.app --flag\nTerminal=false\n" >| "${XDG_DATA_HOME}/applications/org.test.my.gui.app.desktop"
		if ( PATH="${_TMP}:${PATH}"; _is_terminal_app my.gui.app ); then
			exit 45
		fi
		printf "#!/bin/sh\nexit 0\n" >| "${_TMP}/my.lit.app"
		chmod 0755 "${_TMP}/my.lit.app"
		printf "[Desktop Entry]\nType=Application\nExec=/usr/bin/myXlitXapp\nTerminal=false\n" >| "${XDG_DATA_HOME}/applications/my.lit.app.desktop"
		( PATH="${_TMP}:${PATH}"; _is_terminal_app my.lit.app ) || exit 46
		_has_drm_card || true

		_c1="$(_session_cmd_file printf "%s|%s\n" "hello world" "it'\''s")"
		_c2="$(_session_cmd_file true)"
		[ "${_c1}" != "${_c2}" ] || exit 42
		_out1="$("${_c1}")"
		[ "${_out1}" = "hello world|it'\''s" ] || exit 43
		[ ! -e "${_c1}" ] || exit 44
		rm -f "${_c2}"
	' 2>| "${_UNIT_ERR}" || { _rc=$?; cat "${_UNIT_ERR}" >&2; _fail "POSIX session helper assertions failed (exit ${_rc})"; }

if grep -q "PY_SPAWNED" "${_UNIT_ERR}"; then
	_fail "POSIX session helpers spawned python3"
fi

if ! _is_windows; then
	_cf_chk="$(XDG_RUNTIME_DIR="${_RUN}" PATH="${_NO_PY_BIN}" sh -eu -c '. "$1" && _session_cmd_file true' _ "${_SESSION}")"
	_cf_mode="$(_octal_mode "${_cf_chk}" || true)"
	if [ -n "${_cf_mode}" ]; then
		[ "${_cf_mode}" = "700" ] || _fail "_session_cmd_file mode not 700"
	fi
	rm -f "${_cf_chk}"
	[ -L "${_TMP}/ov/MyXdgCursor/cursors/top_side" ] || _fail "openbox cursor overlay top_side is not a symlink"
fi

_KR_PWN="${_TMP}/kr-pwn"
_WL_TRACE="${_TMP}/wl.trace"
cat << EOF >| "${_NO_PY_BIN}/gnome-keyring-daemon"
#!/bin/sh
printf 'SSH_AUTH_SOCK=/run/kr/ssh\n'
printf 'GNOME_KEYRING_CONTROL=/run/kr/ctrl; touch %s\n' "${_KR_PWN}"
printf 'GNOME_KEYRING_PID=4242\n'
printf 'GPG_AGENT_INFO=/run/kr/gpg\n'
printf 'EVIL_VAR=pwned\n'
printf 'PATH=/evil\n'
printf 'LD_PRELOAD=/evil.so\n'
EOF
chmod 0755 "${_NO_PY_BIN}/gnome-keyring-daemon"

cat << EOF >| "${_NO_PY_BIN}/mock-comp"
#!/bin/sh
printf 'DBUS=%s\nSSH=%s\nCTRL=%s\nPID=%s\nGPG=%s\nEVIL=%s\nLD=%s\n' \
	"\${DBUS_SESSION_BUS_ADDRESS:-UNSET}" \
	"\${SSH_AUTH_SOCK:-}" \
	"\${GNOME_KEYRING_CONTROL:-}" \
	"\${GNOME_KEYRING_PID:-}" \
	"\${GPG_AGENT_INFO:-}" \
	"\${EVIL_VAR:-UNSET}" \
	"\${LD_PRELOAD:-UNSET}" >| "${_WL_TRACE}"
exit "\${MOCK_COMP_RC:-0}"
EOF
chmod 0755 "${_NO_PY_BIN}/mock-comp"

_WL_ERR="${_TMP}/wl.err"
_WL_PARENT_OK="${_TMP}/wl.parent"
env HOME="${_HOME}" XDG_RUNTIME_DIR="${_RUN}" XDG_STATE_HOME="${_XDG_STATE}" \
	PATH="${_NO_PY_BIN}" SHELL_REPO_DIR="${_ROOT}" SHELL_ALLOW_NO_DRM=1 \
	_DETECTED_OS="linux" _WL_PARENT_OK="${_WL_PARENT_OK}" \
	sh -eu -c '
		_propagate_session_theme_env() { :; }
		. "${SHELL_REPO_DIR}/library/desktop/session.sh"
		trap '\''printf "TRAP_OK\n" >| "${_WL_PARENT_OK}"'\'' EXIT
		export RAW_TTY="keep-raw"
		export COLORTERM="orig-ct"
		export DBUS_SESSION_BUS_ADDRESS="unix:path=/keep/bus"
		IFS=":"
		_rc=0
		( export _SHELL_DISPATCH_PROBE=1; _exec_wayland nonexistent-comp ) || _rc=$?
		[ "${_rc}" -eq 127 ] || exit 50
		_exec_wayland mock-comp
		[ "${RAW_TTY}" = "keep-raw" ] || exit 51
		[ "${COLORTERM}" = "orig-ct" ] || exit 52
		[ "${DBUS_SESSION_BUS_ADDRESS}" = "unix:path=/keep/bus" ] || exit 53
		[ "${IFS}" = ":" ] || exit 54
		_rc2=0
		( export MOCK_COMP_RC=127; _exec_wayland mock-comp ) 2> "/dev/null" || _rc2=$?
		[ "${_rc2}" -eq 1 ] || exit 55
		unset IFS
		_rc3=0
		start_session way mock-comp || _rc3=$?
		[ "${_rc3}" -eq 0 ] || exit 56
	' 2>| "${_WL_ERR}" || { _rc=$?; cat "${_WL_ERR}" >&2; _fail "_exec_wayland isolation or keyring test failed (exit ${_rc})"; }

if grep -q "PY_SPAWNED" "${_WL_ERR}"; then
	_fail "_exec_wayland or start_session way spawned python3"
fi
[ ! -e "${_KR_PWN}" ] || _fail "gnome-keyring-daemon command injection executed in Wayland"
grep -Fqx "DBUS=UNSET" "${_WL_TRACE}" || _fail "DBUS_SESSION_BUS_ADDRESS was not unset inside _exec_wayland"
grep -Fqx "SSH=/run/kr/ssh" "${_WL_TRACE}" || _fail "SSH_AUTH_SOCK missing inside _exec_wayland"
grep -Fqx "PID=4242" "${_WL_TRACE}" || _fail "GNOME_KEYRING_PID missing inside _exec_wayland"
grep -Fqx "GPG=/run/kr/gpg" "${_WL_TRACE}" || _fail "GPG_AGENT_INFO missing inside _exec_wayland"
grep -Fqx "EVIL=UNSET" "${_WL_TRACE}" || _fail "EVIL_VAR leaked from gnome-keyring-daemon"
grep -Fqx "LD=UNSET" "${_WL_TRACE}" || _fail "LD_PRELOAD leaked from gnome-keyring-daemon"
grep -Fqx "TRAP_OK" "${_WL_PARENT_OK}" || _fail "parent EXIT trap clobbered by _exec_wayland"

_XAUTH_ARGV="${_TMP}/xauth.argv"
_XAUTH_STDIN="${_TMP}/xauth.stdin"
_XINIT_TRACE="${_TMP}/xinit.trace"
_XINIT_MODE="${_TMP}/xinit.mode"
_XINIT_COPY="${_TMP}/xinit-session.copy.sh"
_COOKIE_VAL="deadbeef0123456789abcdef01234567"
_X11_BIN="${_TMP}/x11-bin"
_make_shim_bin "${_X11_BIN}" sh env printf awk sed grep tr cut cat head mkdir rm chmod mktemp uname id dirname basename pwd touch ls cp mv cmp ln stat
cp "${_NO_PY_BIN}/gnome-keyring-daemon" "${_X11_BIN}/gnome-keyring-daemon"
printf '#!/bin/sh\nexit 0\n' >| "${_X11_BIN}/Xorg"
printf '#!/bin/sh\nprintf "%s\\n"\n' "${_COOKIE_VAL}" >| "${_X11_BIN}/mcookie"
cat << EOF >| "${_X11_BIN}/xauth"
#!/bin/sh
printf 'ARGV:%s\n' "\$*" >> "${_XAUTH_ARGV}"
for _a in "\$@"; do
	if [ "\${_a}" = "source" ]; then
		cat >> "${_XAUTH_STDIN}"
		break
	fi
done
exit 0
EOF
cat << EOF >| "${_X11_BIN}/xinit"
#!/bin/sh
_scr="\$1"
_dir="\$(dirname "\${_scr}")"
_auth=""
_prev=""
for _a in "\$@"; do
	[ "\${_prev}" = "-auth" ] && _auth="\${_a}"
	_prev="\${_a}"
done
cp "\${_scr}" "${_XINIT_COPY}"
{
	printf 'DIR=%s\n' "\${_dir}"
	printf 'SCR=%s\n' "\${_scr}"
	printf 'AUTH=%s\n' "\${_auth}"
	if command -v stat > "/dev/null" 2>&1 && stat -c '%a' "\${_dir}" > "/dev/null" 2>&1; then
		printf 'DMODE=%s\n' "\$(stat -c '%a' "\${_dir}")"
		printf 'SMODE=%s\n' "\$(stat -c '%a' "\${_scr}")"
		printf 'AMODE=%s\n' "\$(stat -c '%a' "\${_auth}")"
	elif command -v stat > "/dev/null" 2>&1 && stat -f '%Lp' "\${_dir}" > "/dev/null" 2>&1; then
		printf 'DMODE=%s\n' "\$(stat -f '%Lp' "\${_dir}")"
		printf 'SMODE=%s\n' "\$(stat -f '%Lp' "\${_scr}")"
		printf 'AMODE=%s\n' "\$(stat -f '%Lp' "\${_auth}")"
	else
		printf 'MODE_SKIP=1\n'
	fi
} >| "${_XINIT_MODE}"
sh -n "\${_scr}" || exit 88
sh "\${_scr}"
EOF
cat << EOF >| "${_X11_BIN}/mock-xwm"
#!/bin/sh
printf 'XSSH=%s\nXEVIL=%s\nXTYPE=%s\nXDISP=%s\n' \
	"\${SSH_AUTH_SOCK:-}" "\${EVIL_VAR:-UNSET}" "\${XDG_SESSION_TYPE:-}" "\${DISPLAY:-}" >| "${_XINIT_TRACE}"
exit 0
EOF
chmod 0755 "${_X11_BIN}/Xorg" "${_X11_BIN}/mcookie" "${_X11_BIN}/xauth" "${_X11_BIN}/xinit" "${_X11_BIN}/mock-xwm"

_X11_PARENT_OK="${_TMP}/x11.parent"
_X11_ERR="${_TMP}/x11.err"
env HOME="${_HOME}" XDG_RUNTIME_DIR="${_RUN}" XDG_CONFIG_HOME="${_XDG_CFG}" \
	XDG_DATA_HOME="${_XDG_DATA}" XDG_STATE_HOME="${_XDG_STATE}" \
	PATH="${_X11_BIN}" SHELL_REPO_DIR="${_ROOT}" _DETECTED_OS="linux" \
	_X11_PARENT_OK="${_X11_PARENT_OK}" \
	sh -eu -c '
		_propagate_session_theme_env() { :; }
		_detect_desktop_theme() { printf "gnome\n"; }
		_detect_color_scheme() { printf "dark\n"; }
		_resolve_gtk_theme() { printf "adw-gtk3-dark\n"; }
		_resolve_icon_theme() { printf "Adwaita\n"; }
		. "${SHELL_REPO_DIR}/library/desktop/session.sh"
		trap '\''printf "XTRAP_OK\n" >| "${_X11_PARENT_OK}"'\'' EXIT
		unset DISPLAY
		export RAW_TTY="x-keep"
		IFS=","
		start_session xorg mock-xwm
		[ -z "${DISPLAY:-}" ] || exit 60
		[ "${RAW_TTY}" = "x-keep" ] || exit 61
		[ "${IFS}" = "," ] || exit 62
		unset IFS
		_rc_miss=0
		( PATH="'"${_ABSENT_PY_BIN}"'"; export PATH; export _SHELL_DISPATCH_PROBE=1; _exec_x11 mock-xwm ) || _rc_miss=$?
		[ "${_rc_miss}" -eq 127 ] || exit 63
	' 2>| "${_X11_ERR}" || { _rc=$?; cat "${_X11_ERR}" >&2; _fail "_exec_x11 E2E test failed (exit ${_rc})"; }

[ ! -e "${_KR_PWN}" ] || _fail "gnome-keyring-daemon command injection executed in xinit-session"
if grep -Fq "${_COOKIE_VAL}" "${_XAUTH_ARGV}"; then
	_fail "xauth cookie leaked in argv"
fi
grep -Fq "${_COOKIE_VAL}" "${_XAUTH_STDIN}" || _fail "xauth cookie not sent via stdin"
grep -Fq "source -" "${_XAUTH_ARGV}" || _fail "xauth did not use source -"
grep -Fq "remove :" "${_XAUTH_ARGV}" || _fail "xauth remove not called on cleanup"
grep -Fq "_desktop.x11_root" "${_XINIT_COPY}" || _fail "xinit-session missing _desktop.x11_root call"
if grep -Fq "EOF_ROOTPMAP" "${_XINIT_COPY}"; then
	_fail "xinit-session still contains inline EOF_ROOTPMAP"
fi
grep -Fqx "XSSH=/run/kr/ssh" "${_XINIT_TRACE}" || _fail "SSH_AUTH_SOCK missing inside xinit-session"
grep -Fqx "XEVIL=UNSET" "${_XINIT_TRACE}" || _fail "EVIL_VAR leaked inside xinit-session"
grep -Fqx "XTYPE=x11" "${_XINIT_TRACE}" || _fail "XDG_SESSION_TYPE not x11 inside xinit-session"
grep -Fqx "XTRAP_OK" "${_X11_PARENT_OK}" || _fail "parent EXIT trap clobbered by _exec_x11"

_X11_LEFTOVER="$(sh -c 'for _e in "$1/$2"*; do if [ -e "${_e}" ] || [ -L "${_e}" ]; then printf "%s\n" "${_e}"; fi; done' _ "${_RUN}" "xinit-session-")"
[ -z "${_X11_LEFTOVER}" ] || _fail "xinit-session work dir leaked: ${_X11_LEFTOVER}"

if ! _is_windows && ! grep -Fqx "MODE_SKIP=1" "${_XINIT_MODE}"; then
	grep -Fqx "DMODE=700" "${_XINIT_MODE}" || { cat "${_XINIT_MODE}" >&2; _fail "xinit work dir not 700"; }
	grep -Fqx "SMODE=700" "${_XINIT_MODE}" || { cat "${_XINIT_MODE}" >&2; _fail "xinit script not 700"; }
	grep -Fqx "AMODE=600" "${_XINIT_MODE}" || { cat "${_XINIT_MODE}" >&2; _fail "serverauth not 600"; }
fi

_DISP_TRACE="${_TMP}/disp.trace"
env HOME="${_HOME}" XDG_RUNTIME_DIR="${_RUN}" PATH="${_NO_PY_BIN}" SHELL_REPO_DIR="${_ROOT}" \
	_DISP_TRACE="${_DISP_TRACE}" \
	sh -eu -c '
		_propagate_session_theme_env() { :; }
		. "${SHELL_REPO_DIR}/library/desktop/session.sh"
		_has_wayland() { return 0; }
		_has_x11() { return 0; }
		window_manager_wayland() { printf "WAY:%s|%s\n" "${_SHELL_DISPATCH_PROBE:-UNSET}" "$*" >> "${_DISP_TRACE}"; }
		window_manager_x11() { printf "X11:%s|%s\n" "${_SHELL_DISPATCH_PROBE:-UNSET}" "$*" >> "${_DISP_TRACE}"; }
		export _SHELL_DISPATCH_PROBE=1
		_dispatch_display_server window-manager --sway -w openbox
		[ "${_SHELL_DISPATCH_PROBE}" = "1" ] || exit 70
		_dispatch_display_server window-manager --openbox --wm=sway
		_dispatch_display_server window-manager -w openbox --sway
		_dispatch_display_server window-manager --sway -- --openbox
	' || _fail "_dispatch_display_server precedence failed"

_DISP_EXP="X11:UNSET|--sway -w openbox
WAY:UNSET|--openbox --wm=sway
WAY:UNSET|-w openbox --sway
WAY:UNSET|--sway -- --openbox"
_DISP_GOT="$(cat "${_DISP_TRACE}")"
[ "${_DISP_GOT}" = "${_DISP_EXP}" ] || { printf 'got:\n%s\n' "${_DISP_GOT}" >&2; _fail "_dispatch_display_server mismatch"; }

_WM_TRACE="${_TMP}/wm.trace"
_WM_ERR="${_TMP}/wm.err"
_AT_COPY="${_TMP}/autotile.sh"
_SWAY_CFG_COPY="${_TMP}/sway.conf"
_OB_RC_COPY="${_TMP}/openbox-rc.xml"
_WM_MODE_FILE="${_TMP}/wm.mode"
_WM_BG_FILE="${_TMP}/wm.bg"
for _fb in sway openbox Xorg xinit fakewm; do
	cat << 'EOF' >| "${_ABSENT_PY_BIN}/${_fb}"
#!/bin/sh
exit 0
EOF
	chmod 0755 "${_ABSENT_PY_BIN}/${_fb}"
done
for _fb in fakewm Xorg xinit; do
	cat << 'EOF' >| "${_NO_PY_BIN}/${_fb}"
#!/bin/sh
exit 0
EOF
	chmod 0755 "${_NO_PY_BIN}/${_fb}"
done
env HOME="${_HOME}" XDG_RUNTIME_DIR="${_RUN}" XDG_CONFIG_HOME="${_XDG_CFG}" \
	XDG_DATA_HOME="${_XDG_DATA}" XDG_STATE_HOME="${_XDG_STATE}" \
	PATH="${_NO_PY_BIN}" SHELL_REPO_DIR="${_ROOT}" _WM_TRACE="${_WM_TRACE}" \
	sh -eu -c '
		_propagate_session_theme_env() { :; }
		. "${SHELL_REPO_DIR}/library/desktop/session.sh"
		emacs_window_manager_wayland() { printf "EWM_W:%s\n" "$*" >> "${_WM_TRACE}"; }
		emacs_window_manager_x11() { printf "EWM_X:%s\n" "$*" >> "${_WM_TRACE}"; }
		start_session() { printf "SS:%s\n" "$*" >> "${_WM_TRACE}"; }
		for _fn in window_manager_wayland window_manager_x11; do
			_rc=0; "${_fn}" -w 2> "/dev/null" || _rc=$?; [ "${_rc}" -eq 2 ] || exit 71
			_rc=0; "${_fn}" --wm 2> "/dev/null" || _rc=$?; [ "${_rc}" -eq 2 ] || exit 72
			_rc=0; "${_fn}" -w "" 2> "/dev/null" || _rc=$?; [ "${_rc}" -eq 2 ] || exit 73
			_rc=0; "${_fn}" --wm= 2> "/dev/null" || _rc=$?; [ "${_rc}" -eq 2 ] || exit 74
		done
		window_manager_wayland --ewm -k
		window_manager_x11 -w ewm --gnome
		window_manager_wayland kde
		window_manager_x11 xfce
	' 2>| "${_WM_ERR}" || { _rc=$?; cat "${_WM_ERR}" >&2; _fail "wwm/xwm flag validation or delegation failed (exit ${_rc})"; }

if grep -q "PY_SPAWNED" "${_WM_ERR}"; then
	_fail "wwm/xwm validation or ewm delegation spawned python3"
fi
grep -Fqx "EWM_W:--kde" "${_WM_TRACE}" || _fail "wwm --ewm delegation mismatch"
grep -Fqx "EWM_X:--gnome" "${_WM_TRACE}" || _fail "xwm -w ewm delegation mismatch"
grep -Fqx "SS:way kde" "${_WM_TRACE}" || _fail "wwm positional delegation mismatch"
grep -Fqx "SS:xorg xfce" "${_WM_TRACE}" || _fail "xwm positional delegation mismatch"

_UNSUP_ERR="${_TMP}/unsup.err"
env HOME="${_HOME}" XDG_RUNTIME_DIR="${_RUN}" XDG_CONFIG_HOME="${_XDG_CFG}" \
	XDG_DATA_HOME="${_XDG_DATA}" XDG_STATE_HOME="${_XDG_STATE}" \
	PATH="${_NO_PY_BIN}" SHELL_REPO_DIR="${_ROOT}" SHELL_ALLOW_NO_DRM=1 \
	_DETECTED_OS="linux" \
	sh -eu -c '
		_propagate_session_theme_env() { :; }
		. "${SHELL_REPO_DIR}/library/desktop/session.sh"
		_rc=0; window_manager_wayland -w fakewm 2> "/dev/null" || _rc=$?; [ "${_rc}" -eq 127 ] || exit 81
		_rc=0; window_manager_x11 -w fakewm 2> "/dev/null" || _rc=$?; [ "${_rc}" -eq 127 ] || exit 82
		_rc=0; window_manager_wayland -w missingwm 2> "/dev/null" || _rc=$?; [ "${_rc}" -eq 127 ] || exit 83
		_rc=0; window_manager_x11 -w missingwm 2> "/dev/null" || _rc=$?; [ "${_rc}" -eq 127 ] || exit 84
	' 2>| "${_UNSUP_ERR}" || { _rc=$?; cat "${_UNSUP_ERR}" >&2; _fail "unsupported WM check failed (exit ${_rc})"; }
if grep -q "PY_SPAWNED" "${_UNSUP_ERR}"; then
	_fail "unsupported or missing WM spawned python3"
fi

_FAILCLOSED_ERR="${_TMP}/failclosed.err"
env HOME="${_HOME}" XDG_RUNTIME_DIR="${_RUN}" XDG_CONFIG_HOME="${_XDG_CFG}" \
	XDG_DATA_HOME="${_XDG_DATA}" XDG_STATE_HOME="${_XDG_STATE}" \
	PATH="${_ABSENT_PY_BIN}" SHELL_REPO_DIR="${_ROOT}" SHELL_ALLOW_NO_DRM=1 \
	SETUP_DIR="${_TMP}/no-setup" WORKSPACE_DIR="${_TMP}/no-ws" _DSK_PY="" _DETECTED_OS="linux" \
	sh -eu -c '
		_propagate_session_theme_env() { :; }
		. "${SHELL_REPO_DIR}/library/desktop/common.sh"
		_dsk_find_python3() { return 1; }
		_dsk_find_python_runtime_sh() { return 1; }
		. "${SHELL_REPO_DIR}/library/desktop/session.sh"
		_rc=0; window_manager_wayland --sway 2> "/dev/null" || _rc=$?
		[ "${_rc}" -ne 0 ] && [ "${_rc}" -ne 127 ] || exit 85
		_rc=0; window_manager_x11 --openbox 2> "/dev/null" || _rc=$?
		[ "${_rc}" -ne 0 ] && [ "${_rc}" -ne 127 ] || exit 86
	' 2>| "${_FAILCLOSED_ERR}" || { _rc=$?; cat "${_FAILCLOSED_ERR}" >&2; _fail "wwm/xwm fail-closed check failed (exit ${_rc})"; }

_BAR_SHIM="${_TMP}/wwm-bar.py"
_MENU_FALLBACK="${_TMP}/menu-fallback.xml"
env HOME="${_HOME}" XDG_RUNTIME_DIR="${_RUN}" PATH="${_ABSENT_PY_BIN}" SHELL_REPO_DIR="${_ROOT}" \
	sh -eu -c '
		_propagate_session_theme_env() { :; }
		. "${SHELL_REPO_DIR}/library/desktop/session.sh"
		_generate_wwm_bar_script "$1"
		_generate_openbox_menu_xml "$2" "b & 1" "t < 2" "f > 3" "e \"4\" '\''5'\''" xterm
	' _ "${_BAR_SHIM}" "${_MENU_FALLBACK}" || _fail "bar shim or menu fallback failed"

grep -Fq "from _desktop.wwm_bar import main" "${_BAR_SHIM}" || _fail "bar shim missing import"
grep -Fq "sys.dont_write_bytecode = True" "${_BAR_SHIM}" || _fail "bar shim missing bytecode guard"
grep -Fq "b &amp; 1" "${_MENU_FALLBACK}" || _fail "menu fallback did not escape &"
grep -Fq "t &lt; 2" "${_MENU_FALLBACK}" || _fail "menu fallback did not escape <"
grep -Fq "f &gt; 3" "${_MENU_FALLBACK}" || _fail "menu fallback did not escape >"
grep -Fq "e &quot;4&quot; &apos;5&apos;" "${_MENU_FALLBACK}" || _fail "menu fallback did not escape quotes"
grep -Fq 'label="Web Browser"' "${_MENU_FALLBACK}" || _fail "menu fallback missing Web Browser"
grep -Fq 'name="Reconfigure"' "${_MENU_FALLBACK}" || _fail "menu fallback missing Reconfigure"
grep -Fq 'name="Exit"' "${_MENU_FALLBACK}" || _fail "menu fallback missing Exit"

_PY_BIN="$(_find_py)"
if [ -n "${_PY_BIN}" ]; then
	_FAKE_DSK="${_TMP}/fake-dsk"
	mkdir -p "${_FAKE_DSK}/_desktop"
	: >| "${_FAKE_DSK}/_desktop/__init__.py"
	printf 'def main():\n    print("FAKE_BAR_OK")\n    return 0\n' >| "${_FAKE_DSK}/_desktop/wwm_bar.py"
	_BAR_OUT="$(env PYTHONDONTWRITEBYTECODE=1 WWM_DSK_DIR="${_FAKE_DSK}" "${_PY_BIN}" -B "${_BAR_SHIM}")"
	[ "${_BAR_OUT}" = "FAKE_BAR_OK" ] || _fail "bar shim failed to dispatch fake _desktop.wwm_bar"

	_MENU_PY="${_TMP}/menu-py.xml"
	_PY_BIN_DIR="${_TMP}/py-bin"
	_make_shim_bin "${_PY_BIN_DIR}" sh env printf awk sed grep tr cut cat head mkdir rm chmod mktemp uname id dirname basename pwd touch ls cp mv cmp ln stat
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_PY_BIN}" >| "${_PY_BIN_DIR}/python3"
	printf '#!/bin/sh\nexit 0\n' >| "${_PY_BIN_DIR}/mybrowser"
	chmod 0755 "${_PY_BIN_DIR}/python3" "${_PY_BIN_DIR}/mybrowser"
	_MENU_XDG="${_TMP}/menu-xdg"
	mkdir -p "${_MENU_XDG}/applications"
	printf '[Desktop Entry]\nType=Application\nName=Test Browser\nExec=mybrowser %%U\nCategories=WebBrowser;\n' >| "${_MENU_XDG}/applications/test-browser.desktop"
	env HOME="${_HOME}" XDG_DATA_HOME="${_MENU_XDG}" PATH="${_PY_BIN_DIR}" SHELL_REPO_DIR="${_ROOT}" \
		sh -eu -c '
			_propagate_session_theme_env() { :; }
			. "${SHELL_REPO_DIR}/library/desktop/session.sh"
			_generate_openbox_menu_xml "$1" /bin/b /bin/t /bin/f /bin/e xterm
		' _ "${_MENU_PY}" || _fail "openbox menu python path failed"
	grep -Fq 'label="Test Browser"' "${_MENU_PY}" || _fail "openbox menu python path missing desktop entry"

	for _fb in sway openbox Xorg xinit; do
		printf '#!/bin/sh\nexit 0\n' >| "${_PY_BIN_DIR}/${_fb}"
		chmod 0755 "${_PY_BIN_DIR}/${_fb}"
	done
	_WM_STAGE_ERR="${_TMP}/wm-stage.err"
	env HOME="${_HOME}" XDG_RUNTIME_DIR="${_RUN}" XDG_CONFIG_HOME="${_XDG_CFG}" \
		XDG_DATA_HOME="${_XDG_DATA}" XDG_STATE_HOME="${_XDG_STATE}" \
		PATH="${_PY_BIN_DIR}" SHELL_REPO_DIR="${_ROOT}" SHELL_ALLOW_NO_DRM=1 \
		_SESSION_GTK3_MODE="yes" _DETECTED_OS="linux" \
		_AT_COPY="${_AT_COPY}" _SWAY_CFG_COPY="${_SWAY_CFG_COPY}" \
		_OB_RC_COPY="${_OB_RC_COPY}" _WM_MODE_FILE="${_WM_MODE_FILE}" _WM_BG_FILE="${_WM_BG_FILE}" \
		sh -eu -c '
			_propagate_session_theme_env() { :; }
			_detect_desktop_theme() { printf "gnome\n"; }
			_detect_color_scheme() { printf "dark\n"; }
			_resolve_gtk_theme() { printf "adw-gtk3-dark\n"; }
			_resolve_icon_theme() { printf "Adwaita\n"; }
			unset XDG_CURRENT_DESKTOP DESKTOP_SESSION XCURSOR_THEME XCURSOR_SIZE XCURSOR_PATH DISPLAY WAYLAND_DISPLAY QT_QPA_PLATFORMTHEME
			. "${SHELL_REPO_DIR}/library/desktop/session.sh"
			_setup_cursor_env() { export XCURSOR_THEME="MyXdgCursor" XCURSOR_SIZE="24" XCURSOR_PATH="${XDG_DATA_HOME}/icons"; }
			_exec_wayland() {
				[ "$1" = "sway" ] && [ "$2" = "-c" ] || return 41
				_wd="$(dirname "$3")"
				case "$(basename "${_wd}")" in wwm-session-*) ;; *) return 42 ;; esac
				(stat -c "%a" "${_wd}" 2> "/dev/null" || stat -f "%Lp" "${_wd}") >| "${_WM_MODE_FILE}"
				cp "${_wd}/sway-autotile.sh" "${_AT_COPY}"
				cp "$3" "${_SWAY_CFG_COPY}"
				[ -x "${_wd}/bar-launch.sh" ] || return 43
				return 0
			}
			_exec_x11() {
				[ "$1" = "openbox" ] && [ "$2" = "--config-file" ] || return 51
				_wd="$(dirname "$(dirname "$3")")"
				case "$(basename "${_wd}")" in xwm-session-*) ;; *) return 52 ;; esac
				cp "$3" "${_OB_RC_COPY}"
				[ "${XCURSOR_THEME:-}" = "MyXdgCursor" ] || { printf "CUR=%s\n" "${XCURSOR_THEME:-}" >&2; return 54; }
				[ -d "${_X11_CURSOR_OVERLAY_DIR:-}" ] || { printf "CUR=%s OV=%s\n" "${XCURSOR_THEME:-}" "${_X11_CURSOR_OVERLAY_DIR:-}" >&2; return 53; }
				printf "%s\n" "${_X11_SESSION_BG_CMD:-}" >| "${_WM_BG_FILE}"
				return 0
			}
			window_manager_wayland --sway
			window_manager_x11 --openbox
		' 2>| "${_WM_STAGE_ERR}" || { _rc=$?; cat "${_WM_STAGE_ERR}" >&2; _fail "wwm/xwm staging test failed (exit ${_rc})"; }

	if ! _is_windows; then
		[ "$(cat "${_WM_MODE_FILE}")" = "700" ] || _fail "wwm work_dir mode is not 700"
	fi
	grep -Fq "_desktop.sway_autotile" "${_AT_COPY}" || _fail "autotile shim missing _desktop.sway_autotile"
	sh -n "${_AT_COPY}" || _fail "autotile shim failed sh -n"
	grep -Fq "bar-launch.sh" "${_SWAY_CFG_COPY}" || _fail "sway.conf missing bar-launch.sh"
	grep -Fq "bar-launch.sh" "${_WM_BG_FILE}" || _fail "xwm missing bar-launch.sh background cmd"
	_OB_THEMERC="${_HOME}/.local/share/themes/xwm-kiosk/openbox-3/themerc"
	grep -Fqx "border.width: 2" "${_OB_THEMERC}" || _fail "xwm themerc missing border.width: 2"

	_leftover="$(sh -c 'for _p in wwm-session- xwm-session-; do for _e in "$1/${_p}"*; do if [ -e "${_e}" ] || [ -L "${_e}" ]; then printf "%s\n" "${_e}"; fi; done; done' _ "${_RUN}")"
	[ -z "${_leftover}" ] || _fail "session work_dir not cleaned up: ${_leftover}"

	env PYTHONDONTWRITEBYTECODE=1 "${_PY_BIN}" -B -c '
import sys, xml.etree.ElementTree as ET
for p in sys.argv[1:]:
    ET.parse(p)
' "${_MENU_FALLBACK}" "${_MENU_PY}" "${_OB_RC_COPY}" || _fail "generated Openbox XML is invalid"
fi

printf 'OK: test-session.sh\n'
