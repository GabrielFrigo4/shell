# ----------------------------------------------------------------
# Library: Desktop Context Dispatcher & Lazy Module Registry
# ----------------------------------------------------------------

### ================================
### DESKTOP SUBMODULE LOADER
### ================================
unset _SHELL_DESKTOP_COMMON_LOADED _SHELL_DESKTOP_DETECT_LOADED _SHELL_DESKTOP_THEME_LOADED _SHELL_DESKTOP_EMACS_LOADED _SHELL_DESKTOP_APPS_LOADED _SHELL_DESKTOP_DEVICE_LOADED _SHELL_DESKTOP_KIOSK_LOADED _SHELL_DESKTOP_SESSION_LOADED _DSK_DIR _DSK_PY 2> "/dev/null" || true

_shell_load_desktop_module() {
	_dsk_submod="${1:-}"
	if [ -z "${_dsk_submod}" ]; then
		unset _dsk_submod
		return 1
	fi
	_dsk_rc=0
	if [ -n "${SHELL_REPO_DIR:-}" ] && [ -f "${SHELL_REPO_DIR}/library/desktop/${_dsk_submod}" ]; then
		. "${SHELL_REPO_DIR}/library/desktop/${_dsk_submod}" || _dsk_rc=$?
	elif [ -n "${_repo:-}" ] && [ -f "${_repo}/library/desktop/${_dsk_submod}" ]; then
		. "${_repo}/library/desktop/${_dsk_submod}" || _dsk_rc=$?
	elif [ -f "/usr/local/share/shell/library/desktop/${_dsk_submod}" ]; then
		. "/usr/local/share/shell/library/desktop/${_dsk_submod}" || _dsk_rc=$?
	elif [ -f "${HOME}/.local/share/shell/library/desktop/${_dsk_submod}" ]; then
		. "${HOME}/.local/share/shell/library/desktop/${_dsk_submod}" || _dsk_rc=$?
	elif [ -f "${HOME}/.config/shell/library/desktop/${_dsk_submod}" ]; then
		. "${HOME}/.config/shell/library/desktop/${_dsk_submod}" || _dsk_rc=$?
	elif [ -f "${HOME}/.shell/library/desktop/${_dsk_submod}" ]; then
		. "${HOME}/.shell/library/desktop/${_dsk_submod}" || _dsk_rc=$?
	elif [ -f "./library/desktop/${_dsk_submod}" ]; then
		. "./library/desktop/${_dsk_submod}" || _dsk_rc=$?
	else
		unset _dsk_submod _dsk_rc
		return 1
	fi
	unset _dsk_submod
	return "${_dsk_rc}"
}

### ================================
### LAZY DETECT & THEME MODULES
### ================================
_shell_load_desktop_detect() {
	[ -n "${_SHELL_DESKTOP_DETECT_LOADED:-}" ] && return 0
	_shell_load_desktop_module "detect.sh" && _SHELL_DESKTOP_DETECT_LOADED=1
}

_detect_desktop_environment() { _shell_load_desktop_detect && _detect_desktop_environment "$@"; }
_detect_color_scheme()        { _shell_load_desktop_detect && _detect_color_scheme "$@"; }
_detect_desktop_theme()       { _shell_load_desktop_detect && _detect_desktop_theme "$@"; }
_detect_gtk_theme()           { _shell_load_desktop_detect && _detect_gtk_theme "$@"; }
_detect_qt_theme()            { _shell_load_desktop_detect && _detect_qt_theme "$@"; }
_detect_qt_platform_theme()   { _shell_load_desktop_detect && _detect_qt_platform_theme "$@"; }
_dskd_probe_full_de_proc()    { _shell_load_desktop_detect && _dskd_probe_full_de_proc "$@"; }
_get_x11_wm_pipeline()        { _shell_load_desktop_detect && _get_x11_wm_pipeline "$@"; }
_get_wayland_wm_pipeline()    { _shell_load_desktop_detect && _get_wayland_wm_pipeline "$@"; }
_show_wm_pipeline()           { _shell_load_desktop_detect && _show_wm_pipeline "$@"; }

_shell_load_desktop_theme() {
	[ -n "${_SHELL_DESKTOP_THEME_LOADED:-}" ] && return 0
	_shell_load_desktop_module "theme.sh" && _SHELL_DESKTOP_THEME_LOADED=1
}

_propagate_session_theme_env() { _shell_load_desktop_theme && _propagate_session_theme_env "$@"; }

_desktop_apply_theme_context() {
	if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
		return 0
	fi
	if [ "${KDE_FULL_SESSION:-}" = "true" ] && [ -n "${_DETECTED_QT_PLATFORM_THEME+x}" ] && [ -n "${_DETECTED_CURSOR_THEME:-}" ] && [ -n "${_DETECTED_CURSOR_SIZE:-}" ]; then
		[ -z "${QT_QPA_PLATFORMTHEME:-}" ] && [ -n "${_DETECTED_QT_PLATFORM_THEME}" ] && export QT_QPA_PLATFORMTHEME="${_DETECTED_QT_PLATFORM_THEME}"
		[ -z "${XCURSOR_THEME:-}" ] && export XCURSOR_THEME="${_DETECTED_CURSOR_THEME}"
		[ -z "${XCURSOR_SIZE:-}" ] && export XCURSOR_SIZE="${_DETECTED_CURSOR_SIZE}"
		case ":${XCURSOR_PATH:-}:" in
			*":/usr/local/share/icons:"*) ;;
			*) export XCURSOR_PATH="${XCURSOR_PATH:+${XCURSOR_PATH}:}${HOME}/.local/share/icons:${HOME}/.icons:/usr/local/share/icons:/usr/share/icons" ;;
		esac
		return 0
	fi
	_shell_load_desktop_theme && _desktop_apply_theme_context "$@"
}

### ================================
### LAZY EMACS MODULE
### ================================
if [ -n "${XDG_RUNTIME_DIR+x}" ] && [ -z "${XDG_RUNTIME_DIR}" ]; then
	unset XDG_RUNTIME_DIR
fi
export EMACS_SOCKET_NAME="${EMACS_SOCKET_NAME:-${HOME}/.emacs.d/var/server/auth/server}"

_shell_load_desktop_emacs() {
	[ -n "${_SHELL_DESKTOP_EMACS_LOADED:-}" ] && return 0
	_shell_load_desktop_module "emacs.sh" && _SHELL_DESKTOP_EMACS_LOADED=1
}

_emacs_ensure_healthy_daemon() { _shell_load_desktop_emacs && _emacs_ensure_healthy_daemon "$@"; }
_emacs_live_socket()           { _shell_load_desktop_emacs && _emacs_live_socket "$@"; }
emacs-kill()                   { _shell_load_desktop_emacs && emacs-kill "$@"; }
emacs-start()                  { _shell_load_desktop_emacs && emacs-start "$@"; }
emacs-restart()                { _shell_load_desktop_emacs && emacs-restart "$@"; }
emacs-client()                 { _shell_load_desktop_emacs && emacs-client "$@"; }
emacs-nw()                     { _shell_load_desktop_emacs && emacs-nw "$@"; }
emacsclient()                  { _shell_load_desktop_emacs && emacsclient "$@"; }
emacs()                        { _shell_load_desktop_emacs && emacs "$@"; }
emacs-open()                   { _shell_load_desktop_emacs && emacs-open "$@"; }
emacs-open-nw()                { _shell_load_desktop_emacs && emacs-open-nw "$@"; }
emacs-eshell()                 { _shell_load_desktop_emacs && emacs-eshell "$@"; }

alias ek="emacs-kill" es="emacs-start" er="emacs-restart" ec="emacs-client"
alias en="emacs-nw" enw="emacs-nw" oe="emacs-open" open-emacs="emacs-open"
alias oen="emacs-open-nw" oenw="emacs-open-nw" open-emacs-nw="emacs-open-nw"
alias open-eshell="emacs-eshell" oes="emacs-eshell" esh="emacs-eshell"

### ================================
### LAZY APPS MODULE
### ================================
_shell_load_desktop_apps() {
	[ -n "${_SHELL_DESKTOP_APPS_LOADED:-}" ] && return 0
	_shell_load_desktop_module "apps.sh" && _SHELL_DESKTOP_APPS_LOADED=1
}

_restore_tty_cursor() { _shell_load_desktop_apps && _restore_tty_cursor "$@"; }
nvim()                { _shell_load_desktop_apps && nvim "$@"; }
hx()                  { _shell_load_desktop_apps && hx "$@"; }
open-helix()          { _shell_load_desktop_apps && open-helix "$@"; }
micro()               { _shell_load_desktop_apps && micro "$@"; }
open-kate()           { _shell_load_desktop_apps && open-kate "$@"; }
open-geany()          { _shell_load_desktop_apps && open-geany "$@"; }
open-code()           { _shell_load_desktop_apps && open-code "$@"; }
open-codium()         { _shell_load_desktop_apps && open-codium "$@"; }
open-antigravity()    { _shell_load_desktop_apps && open-antigravity "$@"; }
open-zed()            { _shell_load_desktop_apps && open-zed "$@"; }
open-vlc()            { _shell_load_desktop_apps && open-vlc "$@"; }
open-mpv()            { _shell_load_desktop_apps && open-mpv "$@"; }
open-wireshark()      { _shell_load_desktop_apps && open-wireshark "$@"; }
open-firefox()        { _shell_load_desktop_apps && open-firefox "$@"; }
open-browser()        { _shell_load_desktop_apps && open-browser "$@"; }
open-onlyoffice()     { _shell_load_desktop_apps && open-onlyoffice "$@"; }
open-libreoffice()    { _shell_load_desktop_apps && open-libreoffice "$@"; }
open-terminal()       { _shell_load_desktop_apps && open-terminal "$@"; }
open-thunderbird()    { _shell_load_desktop_apps && open-thunderbird "$@"; }
open-smart()          { _shell_load_desktop_apps && open-smart "$@"; }
open()                { _shell_load_desktop_apps && open "$@"; }
o()                   { _shell_load_desktop_apps && o "$@"; }

alias open-hx="open-helix" oh="open-helix" h="open-helix"
alias ok="open-kate" og="open-geany" oc="open-code" ocm="open-codium"
alias open-ant="open-antigravity" oa="open-antigravity" ant="antigravity-ide"
alias oz="open-zed" ov="open-vlc" om="open-mpv" open-shark="open-wireshark"
alias os="open-wireshark" of="open-firefox" open-web="open-browser" ow="open-browser"
alias oo="open-onlyoffice" ol="open-libreoffice" ot="open-terminal"
alias open-mail="open-thunderbird" omail="open-thunderbird" oth="open-thunderbird"

### ================================
### LAZY DEVICE MODULE
### ================================
_shell_load_desktop_device() {
	[ -n "${_SHELL_DESKTOP_DEVICE_LOADED:-}" ] && return 0
	_shell_load_desktop_module "device.sh" && _SHELL_DESKTOP_DEVICE_LOADED=1
}

_resolve_vault_ssh_key() { _shell_load_desktop_device && _resolve_vault_ssh_key "$@"; }
personal-server()        { _shell_load_desktop_device && personal-server "$@"; }
venture-server()         { _shell_load_desktop_device && venture-server "$@"; }
mount-device()           { _shell_load_desktop_device && mount-device "$@"; }
umount-device()          { _shell_load_desktop_device && umount-device "$@"; }

alias mntdev="mount-device"
alias mdev="mount-device"
alias umntdev="umount-device"
alias umdev="umount-device"
alias unmount-device="umount-device"

if ! PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v udev > "/dev/null" 2>&1; then
	alias udev="umount-device"
fi

### ================================
### LAZY KIOSK MODULE
### ================================
_shell_load_desktop_kiosk() {
	[ -n "${_SHELL_DESKTOP_KIOSK_LOADED:-}" ] && return 0
	_shell_load_desktop_module "kiosk.sh" && _SHELL_DESKTOP_KIOSK_LOADED=1
}

graphical_launcher_wayland()    { _shell_load_desktop_kiosk && graphical_launcher_wayland "$@"; }
graphical_launcher_x11()        { _shell_load_desktop_kiosk && graphical_launcher_x11 "$@"; }
graphical_launcher()            { _shell_load_desktop_kiosk && graphical_launcher "$@"; }
emacs_window_manager_wayland()  { _shell_load_desktop_kiosk && emacs_window_manager_wayland "$@"; }
emacs_window_manager_x11()      { _shell_load_desktop_kiosk && emacs_window_manager_x11 "$@"; }
emacs_window_manager()          { _shell_load_desktop_kiosk && emacs_window_manager "$@"; }

alias graphical-launcher-wayland="graphical_launcher_wayland" wgui="graphical_launcher_wayland"
alias graphical-launcher-x11="graphical_launcher_x11" xgui="graphical_launcher_x11"
alias graphical-launcher="graphical_launcher" gui="graphical_launcher"
alias emacs-window-manager-wayland="emacs_window_manager_wayland" wewm="emacs_window_manager_wayland" wew="emacs_window_manager_wayland"
alias emacs-window-manager-x11="emacs_window_manager_x11" xewm="emacs_window_manager_x11" xew="emacs_window_manager_x11" exwm="emacs_window_manager_x11" exw="emacs_window_manager_x11"
alias emacs-window-manager="emacs_window_manager" ewm="emacs_window_manager" ew="emacs_window_manager"

### ================================
### LAZY SESSION MODULE
### ================================
_shell_load_desktop_session() {
	[ -n "${_SHELL_DESKTOP_SESSION_LOADED:-}" ] && return 0
	_shell_load_desktop_module "session.sh" && _SHELL_DESKTOP_SESSION_LOADED=1
}

_setup_cursor_env()            { _shell_load_desktop_session && _setup_cursor_env "$@"; }
_wayland_session_env()         { _shell_load_desktop_session && _wayland_session_env "$@"; }
_x11_session_env()             { _shell_load_desktop_session && _x11_session_env "$@"; }
_resolve_graphical_app()       { _shell_load_desktop_session && _resolve_graphical_app "$@"; }
_resolve_desktop_font()        { _shell_load_desktop_session && _resolve_desktop_font "$@"; }
_has_wayland()                 { _shell_load_desktop_session && _has_wayland "$@"; }
_has_x11()                     { _shell_load_desktop_session && _has_x11 "$@"; }
_dispatch_display_server()     { _shell_load_desktop_session && _dispatch_display_server "$@"; }
start_session()                { _shell_load_desktop_session && start_session "$@"; }
desktop_session_wayland()      { _shell_load_desktop_session && desktop_session_wayland "$@"; }
desktop_session_x11()          { _shell_load_desktop_session && desktop_session_x11 "$@"; }
window_manager_wayland()       { _shell_load_desktop_session && window_manager_wayland "$@"; }
window_manager_x11()           { _shell_load_desktop_session && window_manager_x11 "$@"; }
window_manager()               { _shell_load_desktop_session && window_manager "$@"; }

alias start-session="start_session"
alias desktop-session-wayland="desktop_session_wayland" way="desktop_session_wayland" wayland="desktop_session_wayland" start-way="desktop_session_wayland" start-wayland="desktop_session_wayland"
alias desktop-session-x11="desktop_session_x11" xorg="desktop_session_x11" x11="desktop_session_x11" start-xorg="desktop_session_x11" start-x11="desktop_session_x11"
alias window-manager-wayland="window_manager_wayland" wwm="window_manager_wayland"
alias window-manager-x11="window_manager_x11" xwm="window_manager_x11"
alias window-manager="window_manager" wm="window_manager" win="window_manager" win-man="window_manager" window="window_manager"
