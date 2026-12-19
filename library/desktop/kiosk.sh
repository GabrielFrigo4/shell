# ----------------------------------------------------------------
# Library: Ephemeral GUI Launchers & Emacs OS Window Managers
# ----------------------------------------------------------------

### --------------------------------
### INTERNAL KIOSK HELPERS
### --------------------------------
_kiosk_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$@"
	else
		printf 'ERRO: %s\n' "$*" >&2
	fi
}

_kiosk_ensure_session() {
	if ! command -v _resolve_bin > "/dev/null" 2>&1; then
		if [ -n "${SHELL_REPO_DIR:-}" ] && [ -f "${SHELL_REPO_DIR}/core/path.sh" ]; then
			# shellcheck disable=SC1091
			. "${SHELL_REPO_DIR}/core/path.sh"
		fi
	fi
	[ -n "${_SHELL_DESKTOP_SESSION_LOADED:-}" ] && return 0
	for _dskk_sc in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/desktop/session.sh}" \
		"${_repo:+${_repo}/library/desktop/session.sh}" \
		"/usr/local/share/shell/library/desktop/session.sh" \
		"${HOME:+${HOME}/.local/share/shell/library/desktop/session.sh}" \
		"${HOME:+${HOME}/.config/shell/library/desktop/session.sh}" \
		"${HOME:+${HOME}/.shell/library/desktop/session.sh}" \
		"./library/desktop/session.sh"; do
		if [ -n "${_dskk_sc}" ] && [ -f "${_dskk_sc}" ]; then
			# shellcheck disable=SC1090
			. "${_dskk_sc}" || {
				unset _dskk_sc
				return 1
			}
			# shellcheck disable=SC2034
			_SHELL_DESKTOP_SESSION_LOADED=1
			unset _dskk_sc
			return 0
		fi
	done
	unset _dskk_sc
	return 1
}

_kiosk_load_common() {
	if [ -n "${_SHELL_DESKTOP_COMMON_LOADED:-}" ] && command -v _dsk_py > "/dev/null" 2>&1; then
		return 0
	fi
	for _dskk_cc in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/desktop/common.sh}" \
		"${_repo:+${_repo}/library/desktop/common.sh}" \
		"/usr/local/share/shell/library/desktop/common.sh" \
		"${HOME:+${HOME}/.local/share/shell/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.config/shell/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.shell/library/desktop/common.sh}" \
		"./library/desktop/common.sh"; do
		if [ -n "${_dskk_cc}" ] && [ -f "${_dskk_cc}" ]; then
			# shellcheck disable=SC2034
			_DSK_DIR="$(cd "${_dskk_cc%/common.sh}" 2> "/dev/null" && pwd || printf '%s' "${_dskk_cc%/common.sh}")"
			# shellcheck disable=SC1090
			. "${_dskk_cc}" || {
				unset _dskk_cc
				return 1
			}
			unset _dskk_cc
			return 0
		fi
	done
	unset _dskk_cc
	_kiosk_err "Ponte comum 'library/desktop/common.sh' não encontrada."
	return 1
}

_kiosk_ensure_py_bridge() {
	_kiosk_load_common || return 1
	_dsk_ensure_python3 || return 1
	if [ -z "${_DSK_DIR:-}" ] || [ ! -d "${_DSK_DIR}/_desktop" ]; then
		_DSK_DIR="$(_dsk_py_dir || true)"
		if [ -z "${_DSK_DIR}" ]; then
			_kiosk_err "Módulo interno '_desktop' não encontrado em library/desktop."
			return 1
		fi
	fi
	return 0
}

_kiosk_restore_ifs() {
	if [ "${1:-0}" -eq 1 ]; then
		IFS="${2:-}"
	else
		unset IFS
	fi
}

_kiosk_has_forced_backend() {
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-w|--wm)
				[ "$#" -ge 2 ] || break
				case "$2" in
					sway|labwc|river|cage|hyprland|Hyprland|niri|wayfire|dwl|hikari|weston|ewm|openbox|cwm|dwm|fvwm3|fvwm|fluxbox|icewm|jwm|pekwm|twm|matchbox|matchbox-window-manager)
						return 0
						;;
				esac
				shift 2
				;;
			--wm=*)
				case "${1#--wm=}" in
					sway|labwc|river|cage|hyprland|Hyprland|niri|wayfire|dwl|hikari|weston|ewm|openbox|cwm|dwm|fvwm3|fvwm|fluxbox|icewm|jwm|pekwm|twm|matchbox|matchbox-window-manager)
						return 0
						;;
				esac
				shift
				;;
			--sway|--labwc|--river|--cage|--hyprland|--niri|--wayfire|--dwl|--hikari|--weston|--ewm|--openbox|--cwm|--dwm|--fvwm3|--fvwm|--fluxbox|--icewm|--jwm|--pekwm|--twm|--matchbox|--matchbox-window-manager)
				return 0
				;;
			--)
				break
				;;
			*)
				shift
				;;
		esac
	done
	return 1
}

_kiosk_exec_wayland_logged() (
	_dskk_el_log="${1:-}"
	[ "$#" -ge 1 ] && shift
	[ -n "${_dskk_el_log}" ] || exit 1
	_dskk_el_ret=0
	_dskk_el_os="$(_detect_os 2> "/dev/null" || uname -s 2> "/dev/null" | tr '[:upper:]' '[:lower:]')"
	if [ "${_dskk_el_os}" = "freebsd" ] && _has_bin "ck-launch-session"; then
		_dskk_el_ck="$(_session_cmd_file "$@")"
		if _has_bin "dbus-run-session"; then
			command dbus-run-session -- ck-launch-session "${_dskk_el_ck}" >> "${_dskk_el_log}" 2>&1 || _dskk_el_ret=$?
		elif _has_bin "dbus-launch"; then
			command dbus-launch --exit-with-session ck-launch-session "${_dskk_el_ck}" >> "${_dskk_el_log}" 2>&1 || _dskk_el_ret=$?
		else
			command ck-launch-session "${_dskk_el_ck}" >> "${_dskk_el_log}" 2>&1 || _dskk_el_ret=$?
		fi
		rm -f "${_dskk_el_ck}" 2> "/dev/null" || true
	elif _has_bin "dbus-run-session"; then
		command dbus-run-session -- "$@" >> "${_dskk_el_log}" 2>&1 || _dskk_el_ret=$?
	elif _has_bin "dbus-launch"; then
		command dbus-launch --exit-with-session "$@" >> "${_dskk_el_log}" 2>&1 || _dskk_el_ret=$?
	else
		"$@" >> "${_dskk_el_log}" 2>&1 || _dskk_el_ret=$?
	fi
	exit "${_dskk_el_ret}"
)

_kiosk_runtime_dir() {
	_dskk_rd="${XDG_RUNTIME_DIR:-/tmp}"
	if [ -d "${_dskk_rd}" ] && [ -w "${_dskk_rd}" ]; then
		printf '%s\n' "${_dskk_rd}"
	else
		printf '/tmp\n'
	fi
	unset _dskk_rd
}

_kiosk_mktemp_dir() {
	_dskk_mb="${1:-/tmp}"
	if command -v mktemp > "/dev/null" 2>&1; then
		if ( umask 0077 && command mktemp -d "${_dskk_mb}/kiosk-XXXXXX" ) 2> "/dev/null"; then
			unset _dskk_mb
			return 0
		fi
	fi
	_dsk_py kiosk mkdtemp -- "${_dskk_mb}"
	_dskk_mr=$?
	unset _dskk_mb
	return "${_dskk_mr}"
}

_kiosk_detect_shell() {
	if command -v _detect_enabled_shell > "/dev/null" 2>&1; then
		_dskk_ds="$(_detect_enabled_shell 2> "/dev/null" || true)"
		if [ -n "${_dskk_ds}" ]; then
			printf '%s\n' "${_dskk_ds}"
			unset _dskk_ds
			return 0
		fi
		unset _dskk_ds
	fi
	printf '%s\n' "${SHELL:-sh}"
}

_kiosk_restore_tty() {
	_freebsd_vt_bounce > "/dev/null" 2>&1 || true
	if command -v _restore_tty_cursor > "/dev/null" 2>&1; then
		_restore_tty_cursor > "/dev/null" 2>&1 || true
	fi
}

_kiosk_match_flavor() {
	case "${1:-}" in
		-g|--gnome)    printf 'gnome\n' ;;
		-k|--kde)      printf 'kde\n' ;;
		-x|--xfce)     printf 'xfce\n' ;;
		-m|--mate)     printf 'mate\n' ;;
		-c|--cinnamon) printf 'cinnamon\n' ;;
		--lxqt|--lxde|--budgie|--pantheon|--deepin|--cosmic) printf '%s\n' "${1#--}" ;;
		*) return 1 ;;
	esac
}

### --------------------------------
### EPHEMERAL WAYLAND LAUNCHER
### --------------------------------
_kiosk_needs_xwayland() {
	_dskk_nx_app="$1"
	case "${_dskk_nx_app##*/}" in
		xterm|urxvt|rxvt) return 0 ;;
	esac
	_dskk_nx_path="$(_resolve_bin "${_dskk_nx_app}" 2> "/dev/null" || true)"
	if [ -n "${_dskk_nx_path}" ] && [ -f "${_dskk_nx_path}" ] && _has_bin "readelf"; then
		_dskk_nx_libs="$(command readelf -d "${_dskk_nx_path}" 2> "/dev/null" | command grep "(NEEDED)" || true)"
		if printf '%s\n' "${_dskk_nx_libs}" | command grep -qi "libX11" > "/dev/null" 2>&1 && \
			! printf '%s\n' "${_dskk_nx_libs}" | command grep -qiE "libwayland-client|libgtk-|libQt" > "/dev/null" 2>&1; then
			return 0
		fi
	fi
	return 1
}

_kiosk_probe_wayland_wm() {
	unset IFS
	unset _DSKK_KEEP_EMACS_OS
	_sanitize_graphical_env
	_dskk_sel_wm=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-l|--list|--pipeline)
				return 10
				;;
			-w|--wm)
				if [ "$#" -lt 2 ] || [ -z "${2:-}" ]; then
					_kiosk_err "Opção '$1' requer o nome de um compositor Wayland."
					return 2
				fi
				_dskk_sel_wm="$2"
				shift 2
				;;
			--wm=*)
				_dskk_sel_wm="${1#--wm=}"
				if [ -z "${_dskk_sel_wm}" ]; then
					_kiosk_err "Opção '--wm=' requer o nome de um compositor Wayland."
					return 2
				fi
				shift
				;;
			--sway|--labwc|--river|--cage|--hyprland|--niri|--wayfire|--dwl|--hikari|--weston)
				_dskk_sel_wm="${1#--}"
				shift
				;;
			-g|--gnome|-k|--kde|-x|--xfce|-m|--mate|-c|--cinnamon|--lxqt|--lxde|--budgie|--pantheon|--deepin|--cosmic)
				shift
				;;
			--)
				shift
				break
				;;
			*)
				break
				;;
		esac
	done

	_dskk_raw_app="${1:-foot}"
	_dskk_app="$(_resolve_graphical_app "${_dskk_raw_app}")"
	_dskk_is_term=0
	_is_terminal_app "${_dskk_app}" && _dskk_is_term=1
	_dskk_has_xw=0
	_has_bin "Xwayland" && _dskk_has_xw=1
	_dskk_req_xw=0
	if [ "${_dskk_is_term}" -eq 0 ] && [ "${_dskk_has_xw}" -eq 0 ] && [ -z "${DISPLAY:-}" ]; then
		_kiosk_needs_xwayland "${_dskk_app}" && _dskk_req_xw=1
	fi
	export _WAYLAND_REQUIRE_XWAYLAND="${_dskk_req_xw}"

	_dskk_target_wm=""
	if [ -n "${_dskk_sel_wm}" ]; then
		if [ "${_dskk_sel_wm}" = "hyprland" ] || [ "${_dskk_sel_wm}" = "Hyprland" ]; then
			if _preflight_wayland "Hyprland"; then
				_dskk_target_wm="Hyprland"
			elif _preflight_wayland "hyprland"; then
				_dskk_target_wm="hyprland"
			fi
		elif _preflight_wayland "${_dskk_sel_wm}"; then
			_dskk_target_wm="${_dskk_sel_wm}"
		fi
		if [ -z "${_dskk_target_wm}" ]; then
			if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
				_kiosk_err "Compositor Wayland '${_dskk_sel_wm}' indisponível."
			fi
			return 127
		fi
	else
		_dskk_pipe="$(_get_wayland_wm_pipeline) "
		while [ -n "${_dskk_pipe}" ]; do
			_dskk_cand="${_dskk_pipe%% *}"
			_dskk_pipe="${_dskk_pipe#* }"
			[ -z "${_dskk_cand}" ] && continue
			if [ "${_dskk_cand}" = "hyprland" ]; then
				if _preflight_wayland "Hyprland"; then
					_dskk_target_wm="Hyprland"
					break
				elif _preflight_wayland "hyprland"; then
					_dskk_target_wm="hyprland"
					break
				fi
			elif _preflight_wayland "${_dskk_cand}"; then
				_dskk_target_wm="${_dskk_cand}"
				break
			fi
		done
		if [ -z "${_dskk_target_wm}" ]; then
			if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
				_kiosk_err "Nenhum compositor Wayland (sway, labwc, river, hyprland, niri, wayfire, dwl, hikari, weston, cage) disponível."
			fi
			return 127
		fi
	fi
	printf '%s\n' "${_dskk_target_wm}"
	return 0
}

_kiosk_run_wayland() {
	unset IFS
	_dskk_target_wm="$1"
	shift
	if [ "${_DSKK_KEEP_EMACS_OS:-0}" = "1" ]; then
		unset _DSKK_KEEP_EMACS_OS
	else
		unset EMACS_OS_MODE
	fi
	_sanitize_graphical_env

	_dskk_flavor=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-w|--wm) shift 2 ;;
			--wm=*|--sway|--labwc|--river|--cage|--hyprland|--niri|--wayfire|--dwl|--hikari|--weston) shift ;;
			-g|--gnome|-k|--kde|-x|--xfce|-m|--mate|-c|--cinnamon|--lxqt|--lxde|--budgie|--pantheon|--deepin|--cosmic)
				_dskk_flavor="$(_kiosk_match_flavor "$1")"
				shift
				;;
			--) shift; break ;;
			*) break ;;
		esac
	done

	_dskk_raw_app="${1:-foot}"
	[ "$#" -ge 1 ] && shift
	_dskk_app="$(_resolve_graphical_app "${_dskk_raw_app}")"
	_dskk_is_term=0
	_is_terminal_app "${_dskk_app}" && _dskk_is_term=1
	_dskk_has_xw=0
	_has_bin "Xwayland" && _dskk_has_xw=1

	_wayland_session_env "${_dskk_flavor}"
	_dskk_scheme="${_RESOLVED_COLOR_SCHEME:-dark}"
	_dskk_cur_theme="${XCURSOR_THEME:-Adwaita}"
	_dskk_cur_size="${XCURSOR_SIZE:-24}"
	_dskk_ui_font="$(_resolve_desktop_font "${_dskk_flavor}")"
	_dskk_sh="$(_kiosk_detect_shell)"
	_dskk_log_dir="$(_get_shell_log_dir)"
	_dskk_log="${_dskk_log_dir}/wayland-kiosk.log"
	mkdir -p "${_dskk_log_dir}" 2> "/dev/null" || true
	: >| "${_dskk_log}" 2> "/dev/null" || true

	_dskk_run="$(_kiosk_runtime_dir)"
	_dskk_work=""
	trap 'rm -rf -- "${_dskk_work:-}" 2> "/dev/null" || true' EXIT INT TERM
	_dskk_work="$(_kiosk_mktemp_dir "${_dskk_run}")" || return 1

	_dskk_term_flag=""
	[ "${_dskk_is_term}" -eq 1 ] && _dskk_term_flag="--is-terminal"
	_dskk_xw_flag=""
	[ "${_dskk_has_xw}" -eq 1 ] && _dskk_xw_flag="--has-xwayland"
	_dsk_py kiosk render-wayland -- \
		--work-dir "${_dskk_work}" \
		--wm="${_dskk_target_wm}" \
		--app="${_dskk_app}" \
		--scheme="${_dskk_scheme}" \
		--ui-font="${_dskk_ui_font}" \
		--cursor-theme="${_dskk_cur_theme}" \
		--cursor-size="${_dskk_cur_size}" \
		--shell-bin "${_dskk_sh}" \
		--dsk-dir "${_DSK_DIR:-}" \
		--python-bin "${_DSK_PY:-python3}" \
		--home "${HOME:-}" \
		--xdg-config-home "${XDG_CONFIG_HOME:-}" \
		--xdg-data-home "${XDG_DATA_HOME:-}" \
		--profile-repo-dir "${PROFILE_REPO_DIR:-}" \
		${_dskk_term_flag:+"${_dskk_term_flag}"} \
		${_dskk_xw_flag:+"${_dskk_xw_flag}"} \
		-- "$@" || return $?

	unset DBUS_SESSION_BUS_ADDRESS SYSTEMD_EXEC_PID MANAGERPID
	export MOZ_DBUS_REMOTE=0 MOZ_NO_REMOTE=1

	_dskk_wm_bin="$(_resolve_bin "${_dskk_target_wm}" 2> "/dev/null" || printf '%s' "${_dskk_target_wm}")"
	_dskk_entry="${_dskk_work}/wayland-entry.sh"
	_dskk_ret=0
	case "${_dskk_target_wm}" in
		sway)              _kiosk_exec_wayland_logged "${_dskk_log}" "${_dskk_wm_bin}" -c "${_dskk_work}/sway-gui.conf" || _dskk_ret=$? ;;
		labwc)             _kiosk_exec_wayland_logged "${_dskk_log}" "${_dskk_wm_bin}" -C "${_dskk_work}/labwc-gui" -s "${_dskk_entry}" || _dskk_ret=$? ;;
		river)             _kiosk_exec_wayland_logged "${_dskk_log}" "${_dskk_wm_bin}" -c "${_dskk_work}/river-gui.sh" || _dskk_ret=$? ;;
		hyprland|Hyprland) _kiosk_exec_wayland_logged "${_dskk_log}" "${_dskk_wm_bin}" --config "${_dskk_work}/hyprland-gui.conf" || _dskk_ret=$? ;;
		niri)              _kiosk_exec_wayland_logged "${_dskk_log}" "${_dskk_wm_bin}" --config "${_dskk_work}/niri-gui.kdl" || _dskk_ret=$? ;;
		wayfire)           _kiosk_exec_wayland_logged "${_dskk_log}" "${_dskk_wm_bin}" -c "${_dskk_work}/wayfire-gui.ini" || _dskk_ret=$? ;;
		dwl)               _kiosk_exec_wayland_logged "${_dskk_log}" "${_dskk_wm_bin}" -s "${_dskk_work}/dwl-gui.sh" || _dskk_ret=$? ;;
		hikari)            _kiosk_exec_wayland_logged "${_dskk_log}" "${_dskk_wm_bin}" -c "${_dskk_work}/hikari-gui.conf" -a "${_dskk_entry}" || _dskk_ret=$? ;;
		weston)            _kiosk_exec_wayland_logged "${_dskk_log}" "${_dskk_wm_bin}" --config="${_dskk_work}/weston-gui.ini" || _dskk_ret=$? ;;
		cage)              _kiosk_exec_wayland_logged "${_dskk_log}" "${_dskk_wm_bin}" -s -- "${_dskk_entry}" || _dskk_ret=$? ;;
		*)                 _dskk_ret=1 ;;
	esac

	[ "${_dskk_ret}" -eq 127 ] && _dskk_ret=1
	_kiosk_restore_tty
	if [ -n "${_dskk_work:-}" ]; then
		rm -rf -- "${_dskk_work}" 2> "/dev/null" || true
		_dskk_work=""
	fi
	if [ "${_dskk_ret}" -ne 0 ]; then
		_kiosk_err "Lançador Wayland encerrou com erro (código ${_dskk_ret}). Log: ${_dskk_log}"
	fi
	return "${_dskk_ret}"
}

graphical_launcher_wayland() {
	_kiosk_ensure_session || return 1
	_dskk_wm=""
	_dskk_rc=0
	_dskk_wm="$(_kiosk_probe_wayland_wm "$@")" || _dskk_rc=$?
	if [ "${_dskk_rc}" -eq 10 ]; then
		unset _dskk_wm _dskk_rc
		_show_wm_pipeline "wayland"
		return 0
	fi
	if [ "${_dskk_rc}" -ne 0 ]; then
		unset _dskk_wm
		return "${_dskk_rc}"
	fi
	_kiosk_ensure_py_bridge || {
		unset _dskk_wm _dskk_rc
		return 1
	}
	( _kiosk_run_wayland "${_dskk_wm}" "$@" ) || _dskk_rc=$?
	unset _dskk_wm
	return "${_dskk_rc}"
}
alias graphical-launcher-wayland="graphical_launcher_wayland" wgui="graphical_launcher_wayland"

### --------------------------------
### EPHEMERAL X11 LAUNCHER
### --------------------------------
_kiosk_probe_x11_wm() {
	unset IFS
	_sanitize_graphical_env
	_dskk_sel_wm=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-l|--list|--pipeline)
				return 10
				;;
			-w|--wm)
				if [ "$#" -lt 2 ] || [ -z "${2:-}" ]; then
					_kiosk_err "Opção '$1' requer o nome de um gerenciador X11."
					return 2
				fi
				_dskk_sel_wm="$2"
				shift 2
				;;
			--wm=*)
				_dskk_sel_wm="${1#--wm=}"
				if [ -z "${_dskk_sel_wm}" ]; then
					_kiosk_err "Opção '--wm=' requer o nome de um gerenciador X11."
					return 2
				fi
				shift
				;;
			--openbox|--cwm|--dwm|--fvwm3|--fvwm|--fluxbox|--icewm|--jwm|--pekwm|--twm)
				_dskk_sel_wm="${1#--}"
				shift
				;;
			--matchbox|--matchbox-window-manager)
				_dskk_sel_wm="matchbox-window-manager"
				shift
				;;
			-g|--gnome|-k|--kde|-x|--xfce|-m|--mate|-c|--cinnamon|--lxqt|--lxde|--budgie|--pantheon|--deepin|--cosmic)
				shift
				;;
			--)
				shift
				break
				;;
			*)
				break
				;;
		esac
	done

	if ! _has_bin "xinit" && ! _has_bin "startx"; then
		if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
			_kiosk_err "xinit ou startx não encontrado para lançador Xorg."
		fi
		return 127
	fi
	if ! _has_bin "Xorg" && ! _has_bin "X"; then
		if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
			_kiosk_err "Servidor Xorg não encontrado."
		fi
		return 127
	fi

	_dskk_target_wm=""
	if [ -n "${_dskk_sel_wm}" ]; then
		if [ "${_dskk_sel_wm}" = "fvwm" ] || [ "${_dskk_sel_wm}" = "fvwm3" ]; then
			if _has_bin "${_dskk_sel_wm}"; then
				_dskk_target_wm="${_dskk_sel_wm}"
			elif _has_bin "fvwm3"; then
				_dskk_target_wm="fvwm3"
			elif _has_bin "fvwm"; then
				_dskk_target_wm="fvwm"
			fi
		elif [ "${_dskk_sel_wm}" = "matchbox" ] || [ "${_dskk_sel_wm}" = "matchbox-window-manager" ]; then
			if _has_bin "matchbox-window-manager"; then
				_dskk_target_wm="matchbox-window-manager"
			elif _has_bin "matchbox"; then
				_dskk_target_wm="matchbox"
			fi
		elif _has_bin "${_dskk_sel_wm}"; then
			_dskk_target_wm="${_dskk_sel_wm}"
		fi
		if [ -z "${_dskk_target_wm}" ]; then
			if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
				_kiosk_err "Gerenciador X11 '${_dskk_sel_wm}' não está instalado."
			fi
			return 127
		fi
	else
		_dskk_pipe="$(_get_x11_wm_pipeline) "
		while [ -n "${_dskk_pipe}" ]; do
			_dskk_cand="${_dskk_pipe%% *}"
			_dskk_pipe="${_dskk_pipe#* }"
			[ -z "${_dskk_cand}" ] && continue
			if _has_bin "${_dskk_cand}"; then
				_dskk_target_wm="${_dskk_cand}"
				break
			fi
		done
	fi
	printf '%s\n' "${_dskk_target_wm}"
	return 0
}

_kiosk_run_x11() {
	unset IFS
	_dskk_target_wm="$1"
	shift
	unset EMACS_OS_MODE
	_sanitize_graphical_env

	_dskk_flavor=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-w|--wm) shift 2 ;;
			--wm=*|--openbox|--cwm|--dwm|--fvwm3|--fvwm|--fluxbox|--icewm|--jwm|--pekwm|--twm|--matchbox|--matchbox-window-manager) shift ;;
			-g|--gnome|-k|--kde|-x|--xfce|-m|--mate|-c|--cinnamon|--lxqt|--lxde|--budgie|--pantheon|--deepin|--cosmic)
				_dskk_flavor="$(_kiosk_match_flavor "$1")"
				shift
				;;
			--) shift; break ;;
			*) break ;;
		esac
	done

	_dskk_raw_app="${1:-xterm}"
	[ "$#" -ge 1 ] && shift
	_dskk_app="$(_resolve_graphical_app "${_dskk_raw_app}")"

	_dskk_log_dir="$(_get_shell_log_dir)"
	_dskk_plog="${_dskk_log_dir}/xorg-kiosk.log"
	mkdir -p "${_dskk_log_dir}" 2> "/dev/null" || true
	: >| "${_dskk_plog}" 2> "/dev/null" || true

	unset DBUS_SESSION_BUS_ADDRESS SYSTEMD_EXEC_PID MANAGERPID
	export MOZ_DBUS_REMOTE=0 MOZ_NO_REMOTE=1

	_dskk_display="$(_resolve_free_display)"
	_x11_session_env "${_dskk_flavor}"
	export DISPLAY="${_dskk_display}"
	_x11_driver_preflight "${_dskk_plog}"

	_dskk_scheme="${_RESOLVED_COLOR_SCHEME:-dark}"
	_dskk_prefer_dark="${GTK_APPLICATION_PREFER_DARK_THEME:-1}"
	_dskk_cur_theme="${XCURSOR_THEME:-Adwaita}"
	_dskk_cur_size="${XCURSOR_SIZE:-24}"
	_dskk_icon_theme="${_RESOLVED_ICON_THEME:-Adwaita}"
	_dskk_ui_font="$(_resolve_desktop_font "${_dskk_flavor}")"
	_dskk_gtk_theme="${GTK_THEME:-adw-gtk3-dark}"
	_dskk_root_bg="#181b20"
	[ "${_dskk_scheme}" = "light" ] && _dskk_root_bg="#f6f5f4"
	_dskk_is_term=0
	_is_terminal_app "${_dskk_app}" && _dskk_is_term=1

	_dskk_run="$(_kiosk_runtime_dir)"
	_dskk_work=""
	_dskk_xauth_added=0
	trap 'rm -rf -- "${_dskk_work:-}" 2> "/dev/null" || true; if [ "${_dskk_xauth_added:-0}" -eq 1 ] && [ -n "${_dskk_display:-}" ] && command -v xauth > "/dev/null" 2>&1; then _dskk_xauth_added=0; command xauth -q remove "${_dskk_display}" > "/dev/null" 2>&1 || true; fi' EXIT INT TERM
	_dskk_work="$(_kiosk_mktemp_dir "${_dskk_run}")" || return 1

	_dskk_xcursor_path="${XCURSOR_PATH:-${HOME}/.local/share/icons:${HOME}/.icons:/usr/local/share/icons:/usr/share/icons}"
	if [ "${_dskk_target_wm}" = "openbox" ]; then
		_dskk_overlay="$(_prepare_openbox_cursor_overlay "${_dskk_cur_theme}" "${_dskk_work}/xcursor-ob")"
		if [ -n "${_dskk_overlay}" ] && [ -d "${_dskk_overlay}" ]; then
			_dskk_xcursor_path="${_dskk_overlay}:${_dskk_xcursor_path}"
		fi
	fi

	_dskk_sh="$(_kiosk_detect_shell)"
	_dskk_vt="$(_resolve_vt_arg)"
	_dskk_picom="${_dskk_work}/picom-gui.conf"
	_dskk_root_inc="${_dskk_work}/root-pixmap.inc"
	_dskk_comp_inc="${_dskk_work}/compositor.inc"
	_write_picom_conf "${_dskk_picom}"
	_emit_x11_root_pixmap_block "${_dskk_root_bg}" >| "${_dskk_root_inc}"
	_emit_x11_compositor_block "${_dskk_picom}" "${_dskk_log_dir}/picom-kiosk.log" "${_dskk_log_dir}/xcompmgr-kiosk.log" >| "${_dskk_comp_inc}"

	_dskk_term_flag=""
	[ "${_dskk_is_term}" -eq 1 ] && _dskk_term_flag="--is-terminal"
	_dsk_py kiosk render-x11 -- \
		--work-dir "${_dskk_work}" \
		--wm="${_dskk_target_wm}" \
		--scheme="${_dskk_scheme}" \
		--prefer-dark="${_dskk_prefer_dark}" \
		--ui-font="${_dskk_ui_font}" \
		--gtk-theme="${_dskk_gtk_theme}" \
		--icon-theme="${_dskk_icon_theme}" \
		--cursor-theme="${_dskk_cur_theme}" \
		--cursor-size="${_dskk_cur_size}" \
		--xcursor-path "${_dskk_xcursor_path}" \
		--xdg-current-desktop="${XDG_CURRENT_DESKTOP:-GNOME}" \
		--desktop-session="${DESKTOP_SESSION:-gnome}" \
		--adw-color-scheme="${ADW_DEBUG_COLOR_SCHEME:-prefer-dark}" \
		--shell-bin "${_dskk_sh}" \
		--log-dir "${_dskk_log_dir}" \
		--persistent-log "${_dskk_plog}" \
		--picom-cfg "${_dskk_picom}" \
		--dsk-dir "${_DSK_DIR:-}" \
		--python-bin "${_DSK_PY:-python3}" \
		--home "${HOME:-}" \
		--xdg-data-home "${XDG_DATA_HOME:-}" \
		--root-pixmap-file "${_dskk_root_inc}" \
		--compositor-file "${_dskk_comp_inc}" \
		--gtk3="${_KIOSK_GTK3_MODE:-auto}" \
		${_dskk_term_flag:+"${_dskk_term_flag}"} || return $?

	_dskk_xinit="${_dskk_work}/xinit-gui.sh"
	_dskk_auth="${_dskk_work}/serverauth"
	_dskk_use_auth=0
	if _has_bin "xauth" && [ -r "${_dskk_work}/xauth-cookie" ]; then
		IFS= read -r _dskk_cookie < "${_dskk_work}/xauth-cookie" || _dskk_cookie=""
		if [ -n "${_dskk_cookie}" ]; then
			( umask 0077; : >| "${_dskk_auth}"; [ -f "${HOME}/.Xauthority" ] || : >| "${HOME}/.Xauthority" ) 2> "/dev/null" || true
			if printf 'add %s . %s\n' "${_dskk_display}" "${_dskk_cookie}" | command xauth -q -f "${_dskk_auth}" source - > "/dev/null" 2>&1; then
				if printf 'add %s . %s\n' "${_dskk_display}" "${_dskk_cookie}" | command xauth -q source - > "/dev/null" 2>&1; then
					# shellcheck disable=SC2034
					_dskk_xauth_added=1
				fi
				_dskk_use_auth=1
			fi
		fi
		rm -f "${_dskk_work}/xauth-cookie" 2> "/dev/null" || true
		unset _dskk_cookie
	fi

	_dskk_ret=0
	if _has_bin "xinit" && [ "${_dskk_use_auth}" -eq 1 ]; then
		if [ -n "${_dskk_vt}" ]; then
			command xinit "${_dskk_xinit}" "${_dskk_app}" "$@" -- "${_dskk_display}" "${_dskk_vt}" "-auth" "${_dskk_auth}" >> "${_dskk_plog}" 2>&1 || _dskk_ret=$?
		else
			command xinit "${_dskk_xinit}" "${_dskk_app}" "$@" -- "${_dskk_display}" "-auth" "${_dskk_auth}" >> "${_dskk_plog}" 2>&1 || _dskk_ret=$?
		fi
	elif _has_bin "startx"; then
		if [ -n "${_dskk_vt}" ]; then
			command startx "${_dskk_xinit}" "${_dskk_app}" "$@" -- "${_dskk_display}" "${_dskk_vt}" >> "${_dskk_plog}" 2>&1 || _dskk_ret=$?
		else
			command startx "${_dskk_xinit}" "${_dskk_app}" "$@" -- "${_dskk_display}" >> "${_dskk_plog}" 2>&1 || _dskk_ret=$?
		fi
	elif _has_bin "xinit"; then
		if [ -n "${_dskk_vt}" ]; then
			command xinit "${_dskk_xinit}" "${_dskk_app}" "$@" -- "${_dskk_display}" "${_dskk_vt}" >> "${_dskk_plog}" 2>&1 || _dskk_ret=$?
		else
			command xinit "${_dskk_xinit}" "${_dskk_app}" "$@" -- "${_dskk_display}" >> "${_dskk_plog}" 2>&1 || _dskk_ret=$?
		fi
	else
		_dskk_ret=1
	fi
	[ "${_dskk_ret}" -eq 127 ] && _dskk_ret=1

	_kiosk_restore_tty
	if [ "${_dskk_xauth_added:-0}" -eq 1 ] && [ -n "${_dskk_display:-}" ] && command -v xauth > "/dev/null" 2>&1; then
		_dskk_xauth_added=0
		command xauth -q remove "${_dskk_display}" > "/dev/null" 2>&1 || true
	fi
	if [ -n "${_dskk_work:-}" ]; then
		rm -rf -- "${_dskk_work}" 2> "/dev/null" || true
		_dskk_work=""
	fi
	if [ "${_dskk_ret}" -ne 0 ] && [ "${_dskk_ret}" -ne 127 ]; then
		_kiosk_err "Lançador Xorg encerrou com erro (código ${_dskk_ret}). Log: ${_dskk_plog}"
	fi
	return "${_dskk_ret}"
}

graphical_launcher_x11() {
	_kiosk_ensure_session || return 1
	_dskk_wm=""
	_dskk_rc=0
	_dskk_wm="$(_kiosk_probe_x11_wm "$@")" || _dskk_rc=$?
	if [ "${_dskk_rc}" -eq 10 ]; then
		unset _dskk_wm _dskk_rc
		_show_wm_pipeline "x11"
		return 0
	fi
	if [ "${_dskk_rc}" -ne 0 ]; then
		unset _dskk_wm
		return "${_dskk_rc}"
	fi
	_kiosk_ensure_py_bridge || {
		unset _dskk_wm _dskk_rc
		return 1
	}
	( _kiosk_run_x11 "${_dskk_wm}" "$@" ) || _dskk_rc=$?
	unset _dskk_wm
	return "${_dskk_rc}"
}
alias graphical-launcher-x11="graphical_launcher_x11" xgui="graphical_launcher_x11"

graphical_launcher() {
	_kiosk_ensure_session || return 1
	(
		if ! _kiosk_has_forced_backend "$@"; then
			export _SHELL_DISPATCH_PROBE=1
		fi
		_dispatch_display_server "graphical-launcher" "$@"
	)
}
alias graphical-launcher="graphical_launcher" gui="graphical_launcher"

### --------------------------------
### EMACS OS WINDOW MANAGERS
### --------------------------------
_kiosk_run_wewm() {
	unset IFS
	_sanitize_graphical_env
	_dskk_flavor=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-g|--gnome|-k|--kde|-x|--xfce|-m|--mate|-c|--cinnamon|--lxqt|--lxde|--budgie|--pantheon|--deepin|--cosmic)
				_dskk_flavor="$(_kiosk_match_flavor "$1")"
				shift
				;;
			--) shift; break ;;
			*) break ;;
		esac
	done

	_wayland_session_env "${_dskk_flavor}"
	export EMACS_OS_MODE="wayland"

	_dskk_emacs="$(_resolve_bin "emacs-pgtk" 2> "/dev/null" || _resolve_bin "emacs" 2> "/dev/null" || true)"
	if [ -z "${_dskk_emacs}" ]; then
		if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
			_kiosk_err "emacs não encontrado."
		fi
		return 127
	fi

	_dskk_ewm_so=""
	if [ -f "${HOME}/.local/lib/libewm_core.so" ]; then
		_dskk_ewm_so="${HOME}/.local/lib/libewm_core.so"
	elif [ -f "${HOME}/.local/lib/libewm.so" ]; then
		_dskk_ewm_so="${HOME}/.local/lib/libewm.so"
	fi

	_dskk_ret=0
	if [ -n "${_dskk_ewm_so}" ]; then
		if ! _preflight_wayland "${_dskk_emacs}"; then
			if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
				_kiosk_err "Pré-requisitos Wayland (/dev/dri/card* ou compositor) indisponíveis para EWM."
			fi
			return 127
		fi
		unset DBUS_SESSION_BUS_ADDRESS SYSTEMD_EXEC_PID MANAGERPID
		export MOZ_DBUS_REMOTE=0 MOZ_NO_REMOTE=1
		export EWM_MODULE_PATH="${_dskk_ewm_so}"
		export EMACSLOADPATH="${HOME}/.local/share/emacs/site-lisp/ewm:${EMACSLOADPATH:-}:"
		export RUST_LOG="${RUST_LOG:-ewm=info,ewm_core::dbus_login1=error,ewm_core::xwayland::satellite=error,smithay=warn}"
		rm -f "${XDG_RUNTIME_DIR:-/tmp}/emacs/ewm" 2> "/dev/null" || true

		_dskk_log_dir="$(_get_shell_log_dir)"
		_dskk_ewm_log="${_dskk_log_dir}/ewm-wayland.log"
		mkdir -p "${_dskk_log_dir}" 2> "/dev/null" || true
		: >| "${_dskk_ewm_log}" 2> "/dev/null" || true
		unset WAYLAND_DISPLAY DISPLAY
		_kiosk_exec_wayland_logged "${_dskk_ewm_log}" "${_dskk_emacs}" --fg-daemon=ewm -L "${HOME}/.local/share/emacs/site-lisp/ewm" -l ewm -f ewm-start-module "$@" || _dskk_ret=$?
		[ "${_dskk_ret}" -eq 127 ] && _dskk_ret=1
		if [ "${_dskk_ret}" -ne 0 ]; then
			_kiosk_err "EWM Wayland encerrou com erro (código ${_dskk_ret}). Log: ${_dskk_ewm_log}"
		fi
	else
		export _DSKK_KEEP_EMACS_OS=1
		if [ -n "${_dskk_flavor}" ]; then
			graphical_launcher_wayland "--${_dskk_flavor}" emacs "$@" || _dskk_ret=$?
		else
			graphical_launcher_wayland emacs "$@" || _dskk_ret=$?
		fi
	fi

	_kiosk_restore_tty
	return "${_dskk_ret}"
}

emacs_window_manager_wayland() {
	_kiosk_ensure_session || return 1
	( _kiosk_run_wewm "$@" )
}
alias emacs-window-manager-wayland="emacs_window_manager_wayland" wewm="emacs_window_manager_wayland" wew="emacs_window_manager_wayland"

_kiosk_run_xewm() {
	unset IFS
	_sanitize_graphical_env
	_dskk_flavor=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-g|--gnome|-k|--kde|-x|--xfce|-m|--mate|-c|--cinnamon|--lxqt|--lxde|--budgie|--pantheon|--deepin|--cosmic)
				_dskk_flavor="$(_kiosk_match_flavor "$1")"
				shift
				;;
			--) shift; break ;;
			*) break ;;
		esac
	done

	if ! _has_bin "xinit" && ! _has_bin "startx"; then
		if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
			_kiosk_err "xinit ou startx não encontrado para EWM Xorg."
		fi
		return 127
	fi
	if ! _has_bin "Xorg" && ! _has_bin "X"; then
		if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
			_kiosk_err "Servidor Xorg não encontrado para EWM."
		fi
		return 127
	fi

	_dskk_emacs="$(_resolve_bin "emacs-gtk+x11" 2> "/dev/null" || _resolve_bin "emacs-x11" 2> "/dev/null" || _resolve_bin "emacs-lucid" 2> "/dev/null" || _resolve_bin "emacs-gtk" 2> "/dev/null" || _resolve_bin "emacs" 2> "/dev/null" || _resolve_bin "emacs-nw" 2> "/dev/null" || true)"
	if [ -z "${_dskk_emacs}" ]; then
		if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
			_kiosk_err "emacs não encontrado."
		fi
		return 127
	fi

	export EMACS_OS_MODE="x11"
	export _X11_FLAVOR_OVERRIDE="${_dskk_flavor}"
	_setup_cursor_env "${_dskk_flavor}"
	unset DBUS_SESSION_BUS_ADDRESS SYSTEMD_EXEC_PID MANAGERPID
	export MOZ_DBUS_REMOTE=0 MOZ_NO_REMOTE=1

	_dskk_ret=0
	_exec_x11 "${_dskk_emacs}" -mm "$@" || _dskk_ret=$?
	_kiosk_restore_tty
	return "${_dskk_ret}"
}

emacs_window_manager_x11() {
	_kiosk_ensure_session || return 1
	( _kiosk_run_xewm "$@" )
}
alias emacs-window-manager-x11="emacs_window_manager_x11" xewm="emacs_window_manager_x11" xew="emacs_window_manager_x11" exwm="emacs_window_manager_x11" exw="emacs_window_manager_x11"

emacs_window_manager() {
	_kiosk_ensure_session || return 1
	(
		if ! _kiosk_has_forced_backend "$@"; then
			export _SHELL_DISPATCH_PROBE=1
		fi
		_dispatch_display_server "emacs-window-manager" "$@"
	)
}
alias emacs-window-manager="emacs_window_manager" ewm="emacs_window_manager" ew="emacs_window_manager"

# shellcheck disable=SC2034
_SHELL_DESKTOP_KIOSK_LOADED=1
