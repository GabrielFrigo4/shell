#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Desktop Wrappers & Zero-Python Boot
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
_BASE_PATH="${PATH}"
_HOST_OS="$(uname -s 2> "/dev/null" || true)"

_fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}

_norm_path() {
	if command -v cygpath > "/dev/null" 2>&1; then
		cygpath -u "$1"
	else
		printf '%s\n' "$1"
	fi
}

_wait_nonempty() {
	_wn_file="$1"
	_wn_i=0
	while [ "${_wn_i}" -lt 60 ]; do
		[ -s "${_wn_file}" ] && { unset _wn_file _wn_i; return 0; }
		PATH="${_BASE_PATH}" sleep 0.05 2> "/dev/null" || PATH="${_BASE_PATH}" sleep 1
		_wn_i=$((_wn_i + 1))
	done
	unset _wn_file _wn_i
	return 1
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

_stub_ui() {
	_ui_step() { :; }
	_ui_sub() { :; }
	_ui_info() { :; }
	_ui_ok() { :; }
	_ui_warn() { :; }
	_ui_err() { printf 'UI_ERR: %s\n' "$*" >&2; }
	_ui_banner() { :; }
}

### --------------------------------
### ZERO PYTHON ON BOOT
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'PATH="${_BASE_PATH}" rm -rf -- "${_tmp}"' EXIT
	_bin="${_tmp}/bin"
	_home="${_tmp}/home"
	_xdg="${_tmp}/xdg"
	_marker="${_tmp}/python_called"
	mkdir -p "${_bin}" "${_home}" "${_xdg}"
	_make_shim_bin "${_bin}" awk cat grep head id mkdir printf rm sed tr uname
	printf '#!/bin/sh\nprintf "called %%s\\n" "$*" >> "%s"\nexit 99\n' "${_marker}" >| "${_bin}/python3"
	chmod 0755 "${_bin}/python3"
	printf '[Mouse]\ncursorTheme=TestCursor\ncursorSize=32\n' >| "${_xdg}/kcminputrc"

	export SHELL_REPO_DIR="${_ROOT}"
	export HOME="${_home}"
	export XDG_CONFIG_HOME="${_xdg}"
	export PATH="${_bin}"
	export _SHELL_SCAN_PATH="${_bin}"
	export DISPLAY=":0"
	export XDG_CURRENT_DESKTOP="KDE"
	unset WAYLAND_DISPLAY _SHELL_DESKTOP_COMMON_LOADED _DSK_DIR _DSK_PY _DETECTED_DESKTOP_ENV _DETECTED_COLOR_SCHEME _DETECTED_GTK_THEME _DETECTED_QT_THEME _DETECTED_QT_PLATFORM_THEME _DETECTED_CURSOR_THEME _DETECTED_CURSOR_SIZE XCURSOR_THEME XCURSOR_SIZE GTK_THEME QT_STYLE_OVERRIDE QT_QPA_PLATFORMTHEME _SHELL_CACHE_DIR

	_stub_ui
	. "${_ROOT}/library/desktop.sh"
	_desktop_apply_theme_context

	[ ! -e "${_marker}" ] || _fail "desktop boot invoked python3: $(cat "${_marker}")"
	[ -z "${_SHELL_DESKTOP_COMMON_LOADED:-}" ] || _fail "common.sh was eagerly loaded during boot"
	[ "${XCURSOR_THEME:-}" = "TestCursor" ] || _fail "expected TestCursor from XDG_CONFIG_HOME kcminputrc, got ${XCURSOR_THEME:-}"
	[ "${XCURSOR_SIZE:-}" = "32" ] || _fail "expected XCURSOR_SIZE=32, got ${XCURSOR_SIZE:-}"
	[ -z "${GTK_THEME:-}" ] || _fail "full DE KDE should not pin GTK_THEME"
	[ "${ELECTRON_OZONE_PLATFORM_HINT:-}" = "auto" ] || _fail "ELECTRON_OZONE_PLATFORM_HINT missing"
)

### --------------------------------
### DETECT MODULE STANDALONE
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'PATH="${_BASE_PATH}" rm -rf -- "${_tmp}"' EXIT
	_bin="${_tmp}/bin"
	_xdg="${_tmp}/xdg"
	mkdir -p "${_bin}" "${_xdg}"
	_make_shim_bin "${_bin}" cat grep head mkdir printf rm sed tr uname
	cat <<'SHIM' >| "${_bin}/gsettings"
#!/bin/sh
if [ "$2" = "org.gnome.desktop.interface" ] && [ "$3" = "color-scheme" ]; then
	printf "'default'\n"
elif [ "$2" = "org.cinnamon.desktop.interface" ] && [ "$3" = "gtk-theme" ]; then
	printf "'Mint-Y-Dark'\n"
elif [ "$2" = "org.mate.interface" ] && [ "$3" = "gtk-theme" ]; then
	printf "'BlackMATE'\n"
fi
SHIM
	chmod 0755 "${_bin}/gsettings"

	export PATH="${_bin}"
	export _SHELL_SCAN_PATH="${_bin}"
	export XDG_CONFIG_HOME="${_xdg}"
	export HOME="${_tmp}/home"
	mkdir -p "${HOME}"
	unset _SHELL_CACHE_DIR _DETECTED_DESKTOP_ENV _DETECTED_COLOR_SCHEME _DETECTED_DESKTOP_THEME DBUS_SESSION_BUS_ADDRESS XDG_CURRENT_DESKTOP DESKTOP_SESSION
	. "${_ROOT}/library/desktop/detect.sh"

	XDG_CURRENT_DESKTOP="X-Cinnamon"
	[ "$(_detect_desktop_environment)" = "cinnamon" ] || _fail "expected cinnamon DE"
	unset _DETECTED_DESKTOP_ENV
	[ "$(_detect_color_scheme cinnamon)" = "dark" ] || _fail "cinnamon dark theme was shadowed by gsettings default"
	[ "$(_detect_color_scheme mate)" = "light" ] || _fail "mate theme without dark word should resolve light"
	[ "$(_detect_color_scheme gnome)" = "light" ] || _fail "gnome default color-scheme should resolve light"

	printf '[General]\nColorScheme=Custom\n[KDE]\nLookAndFeelPackage=org.kde.breezedark.desktop\n' >| "${_xdg}/kdeglobals"
	[ "$(_detect_color_scheme kde)" = "dark" ] || _fail "kde LookAndFeelPackage dark fallback failed"

	[ -n "$(_get_x11_wm_pipeline linux)" ] || _fail "empty x11 pipeline"
	[ "$(_get_x11_wm_pipeline openbsd)" = "$(_get_x11_wm_pipeline linux)" ] || _fail "x11 pipeline mismatch"
	[ -n "$(_get_wayland_wm_pipeline)" ] || _fail "empty wayland pipeline"
)

### --------------------------------
### THEME PROPAGATION ATOMICITY
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'PATH="${_BASE_PATH}" rm -rf -- "${_tmp}"' EXIT
	_home="${_tmp}/home"
	_xdg="${_tmp}/xdg"
	mkdir -p "${_home}" "${_xdg}/environment.d"
	printf 'GTK_THEME=stale\n' >| "${_xdg}/environment.d/gtk-dark.conf"
	printf 'export GTK_THEME="old"\nexport KEEP="ok"\n' >| "${_home}/.profile"

	export HOME="${_home}"
	export XDG_CONFIG_HOME="${_xdg}"
	unset SHELL_REPO_DIR _DSK_DIR _DSK_PY _SHELL_DESKTOP_COMMON_LOADED
	_repo="${_ROOT}"
	. "${_ROOT}/library/desktop/theme.sh"

	_propagate_session_theme_env "kde"
	[ ! -e "${_xdg}/environment.d/gtk-dark.conf" ] || _fail "legacy gtk-dark.conf not removed"
	grep -q '^QT_QPA_PLATFORMTHEME=kde$' "${_xdg}/environment.d/10-theme.conf" || _fail "10-theme.conf missing kde"
	[ -f "${_home}/.xprofile" ] || _fail ".xprofile not created"
	case "${_HOST_OS}" in
		MINGW*|MSYS*|CYGWIN*) ;;
		*) [ -x "${_home}/.xprofile" ] || _fail ".xprofile not executable" ;;
	esac
	if grep -q 'GTK_THEME' "${_home}/.profile"; then
		_fail "GTK_THEME not stripped from .profile"
	fi
	grep -q '^export KEEP="ok"$' "${_home}/.profile" || _fail "KEEP removed from .profile"
	grep -q '^export QT_QPA_PLATFORMTHEME="kde"$' "${_home}/.profile" || _fail "QT_QPA_PLATFORMTHEME missing from .profile"

	_upsert_export_in_file "${_home}/.profile" "CUSTOM_TRICKY" 'x|y&"z"\$1'
	grep -qF 'export CUSTOM_TRICKY="x|y&\"z\"\\\$1"' "${_home}/.profile" || _fail "special char escaping failed"
	_strip_env_var_from_file "${_home}/.profile" "CUSTOM_TRICKY"
	if grep -q 'CUSTOM_TRICKY' "${_home}/.profile"; then
		_fail "CUSTOM_TRICKY not stripped"
	fi
)

### --------------------------------
### APPS & OPEN-SMART ROUTING
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'PATH="${_BASE_PATH}" rm -rf -- "${_tmp}"' EXIT
	_bin="${_tmp}/bin"
	_ec_log="${_tmp}/ec.log"
	_xo_log="${_tmp}/xo.log"
	mkdir -p "${_bin}" "${_tmp}/home"
	_make_shim_bin "${_bin}" cat env grep nohup printf rm tr uname

	printf '#!/bin/sh\nprintf "EC:%%s\\n" "$*" >> "%s"\n' "${_ec_log}" >| "${_bin}/emacsclient"
	printf '#!/bin/sh\nprintf "XO:%%s\\n" "$*" >> "%s"\n' "${_xo_log}" >| "${_bin}/xdg-open"
	chmod 0755 "${_bin}/emacsclient" "${_bin}/xdg-open"

	_real_py="$(PATH="${_BASE_PATH}" sh -eu -c '. "$1/library/desktop/common.sh" && _dsk_find_python3' _ "${_ROOT}")"
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_real_py}" >| "${_bin}/python3"
	chmod 0755 "${_bin}/python3"

	export HOME="${_tmp}/home"
	export PATH="${_bin}"
	export SHELL_REPO_DIR="${_ROOT}"
	export _DETECTED_OS="linux"
	export DISPLAY=":0"
	unset INSIDE_EMACS WAYLAND_DISPLAY _DSK_DIR _DSK_PY _SHELL_DESKTOP_COMMON_LOADED
	_stub_ui
	_emacs_ensure_healthy_daemon() { return 0; }
	_emacs_live_socket() { printf 'test-sock\n'; }
	. "${_ROOT}/library/desktop/apps.sh"

	if eval 'open-smart' 2> "/dev/null"; then
		_fail "open-smart with no args should return non-zero"
	fi

	eval 'open-smart "doc.PDF" "https://example.org/remote.pdf"'
	_wait_nonempty "${_ec_log}" || _fail "emacsclient not invoked for doc.PDF"
	_wait_nonempty "${_xo_log}" || _fail "xdg-open not invoked for URL ending in .pdf"
	grep -qF -- '--create-frame -n doc.PDF' "${_ec_log}" || _fail "unexpected emacsclient args: $(cat "${_ec_log}")"
	grep -qF -- 'https://example.org/remote.pdf' "${_xo_log}" || _fail "unexpected xdg-open args: $(cat "${_xo_log}")"

	: > "${_ec_log}"
	: > "${_xo_log}"
	INSIDE_EMACS="29.4"
	export INSIDE_EMACS
	eval 'open-smart "sheet.docx" "https://example.org/a.md"'
	_wait_nonempty "${_ec_log}" || _fail "emacsclient not invoked for sheet.docx inside emacs"
	_wait_nonempty "${_xo_log}" || _fail "xdg-open not invoked for URL inside emacs"
	if grep -qF -- '--create-frame' "${_ec_log}"; then
		_fail "emacsclient should omit --create-frame inside emacs"
	fi
	grep -qF -- '-s test-sock -n sheet.docx' "${_ec_log}" || _fail "unexpected inside-emacs args: $(cat "${_ec_log}")"

	rm -f "${_bin}/xdg-open" "${_bin}/emacsclient"
	unset INSIDE_EMACS
	_miss_rc=0
	eval 'open-smart "sheet.docx"' > "/dev/null" 2>&1 || _miss_rc=$?
	[ "${_miss_rc}" -eq 127 ] || _fail "expected exit 127 when no opener available, got ${_miss_rc}"

	for _al in open-hx oh h ok og oc ocm open-ant oa ant oz ov om open-shark os of open-web ow oo ol ot open-mail omail oth; do
		alias "${_al}" > "/dev/null" 2>&1 || _fail "missing apps.sh alias: ${_al}"
	done
)

### --------------------------------
### DEVICE / SSH / GIO & MOUNTS
### --------------------------------
(
	_tmp="$(mktemp -d)"
	trap 'PATH="${_BASE_PATH}" rm -rf -- "${_tmp}"' EXIT
	_bin="${_tmp}/bin"
	_home="${_tmp}/home"
	_rt="${_tmp}/rt"
	_ssh_log="${_tmp}/ssh.log"
	_gio_log="${_tmp}/gio.log"
	_mounted_flag="${_tmp}/is_mounted"
	mkdir -p "${_bin}" "${_home}" "${_rt}"
	_make_shim_bin "${_bin}" cat chmod env grep head id ln mkdir nohup printf readlink rm rmdir tr uname

	_real_py="$(PATH="${_BASE_PATH}" sh -eu -c '. "$1/library/desktop/common.sh" && _dsk_find_python3' _ "${_ROOT}")"
	printf '#!/bin/sh\nexec '\''%s'\'' "$@"\n' "${_real_py}" >| "${_bin}/python3"
	printf '#!/bin/sh\nfor a in "$@"; do printf "[%%s]\\n" "$a"; done > "%s"\n' "${_ssh_log}" >| "${_bin}/ssh"
	printf '#!/bin/sh\nprintf "GIO:%%s\\n" "$*" > "%s"\n' "${_gio_log}" >| "${_bin}/gio"
	cat <<EOF >| "${_bin}/mount"
#!/bin/sh
if [ -f "${_mounted_flag}" ]; then
	printf 'adbfs on %s/Device type fuse.adbfs (rw)\n' "${_home}"
fi
EOF
	cat <<EOF >| "${_bin}/fusermount3"
#!/bin/sh
rm -f "${_mounted_flag}"
EOF
	chmod 0755 "${_bin}/python3" "${_bin}/ssh" "${_bin}/gio" "${_bin}/mount" "${_bin}/fusermount3"

	export HOME="${_home}"
	export XDG_RUNTIME_DIR="${_rt}"
	export PATH="${_bin}"
	export SHELL_REPO_DIR="${_ROOT}"
	export _DETECTED_OS="linux"
	export DISPLAY=":0"
	export VAULT_DIR=""
	export _DSK_NO_SYSTEM_ROOTS="1"
	unset PERSONAL_SERVER_KEY VENTURE_SERVER_KEY XDG_DATA_HOME XDG_CONFIG_HOME FILEMANAGER _DSK_DIR _DSK_PY _SHELL_DESKTOP_COMMON_LOADED
	_stub_ui
	_is_raw_tty() { return 0; }
	. "${_ROOT}/library/desktop/device.sh"

	if _resolve_vault_ssh_key "" "personal-server.key" > "/dev/null" 2>&1; then
		_fail "expected empty key lookup with empty VAULT_DIR to fail"
	fi
	if _resolve_vault_ssh_key "" "" > "/dev/null" 2>&1; then
		_fail "expected empty key_name lookup to fail"
	fi

	export PERSONAL_SERVER_IP="10.0.0.5"
	export PERSONAL_SERVER_USER="admin"
	eval 'personal-server -- hostname'
	grep -qF '[-o]' "${_ssh_log}" || _fail "ssh missing separate -o token"
	grep -qF '[SendEnv=LC_RAW_TTY]' "${_ssh_log}" || _fail "ssh missing SendEnv token"
	grep -qF '[SetEnv=LC_RAW_TTY=1]' "${_ssh_log}" || _fail "ssh missing SetEnv token"
	grep -qF '[admin@10.0.0.5]' "${_ssh_log}" || _fail "ssh missing user@ip"

	_vault="${_tmp}/vault"
	mkdir -p "${_vault}/keys/ssh"
	printf 'secret\n' >| "${_vault}/keys/ssh/personal-server.key"
	export VAULT_DIR="${_vault}"
	_got_key="$(_resolve_vault_ssh_key "" "personal-server.key")"
	[ "$(_norm_path "${_got_key}")" = "$(_norm_path "${_vault}/keys/ssh/personal-server.key")" ] || _fail "vault key mismatch: ${_got_key}"
	eval 'personal-server'
	grep -qF '[-i]' "${_ssh_log}" || _fail "ssh missing -i when key resolved"

	_mtp="${_rt}/gvfs/mtp-host-Phone"
	mkdir -p "${_mtp}/storage/emulated/0"
	eval 'mount-device'
	_wait_nonempty "${_gio_log}" || _fail "gio not invoked by mount-device"
	grep -qF 'GIO:open ' "${_gio_log}" || _fail "gio invoked without open subcommand: $(cat "${_gio_log}")"
	if [ -L "${_home}/Device" ]; then
		_link_tgt="$(readlink "${_home}/Device")"
		[ "$(_norm_path "${_link_tgt}")" = "$(_norm_path "${_mtp}/storage/emulated/0")" ] || _fail "unexpected symlink target: ${_link_tgt}"
		eval 'umount-device'
		[ ! -L "${_home}/Device" ] || _fail "umount-device did not remove symlink"
	else
		rm -rf "${_home}/Device"
	fi
	rm -rf "${_rt}/gvfs"

	mkdir -p "${_home}/Device"
	: >| "${_mounted_flag}"
	eval 'umount-device'
	[ ! -f "${_mounted_flag}" ] || _fail "umount-device did not call fusermount3"
	[ ! -d "${_home}/Device" ] || _fail "umount-device did not remove empty mount dir"

	cat <<'SHIM' >| "${_bin}/adb"
#!/bin/sh
printf 'List of devices attached\nSER999\tdevice\n'
SHIM
	_adb_log="${_tmp}/adb.log"
	printf '#!/bin/sh\nprintf "ADB:%%s\\n" "$*" > "%s"\n' "${_adb_log}" >| "${_bin}/adbfs"
	chmod 0755 "${_bin}/adb" "${_bin}/adbfs"
	eval 'mount-device'
	[ -s "${_adb_log}" ] || _fail "adbfs not invoked when ADB device connected"
	grep -qF 'ADB:' "${_adb_log}" || _fail "unexpected adbfs invocation"
	rm -rf "${_home}/Device" "${_bin}/adb" "${_bin}/adbfs"

	if eval 'mount-device' > "/dev/null" 2>&1; then
		_fail "mount-device should fail when no device is present"
	fi

	for _al in mntdev mdev umntdev umdev unmount-device; do
		alias "${_al}" > "/dev/null" 2>&1 || _fail "missing device.sh alias: ${_al}"
	done
)

printf 'OK: test-desktop.sh\n'
