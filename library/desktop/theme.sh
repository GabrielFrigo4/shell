# ----------------------------------------------------------------
# Library: Desktop Theme Context & Session Environment Propagation
# ----------------------------------------------------------------

export BREEZE_ADWAITA_ROOT_BG="#181b20"
export BREEZE_ADWAITA_BAR_BG="#1e222a"
export BREEZE_ADWAITA_SURFACE_BG="#2a2e38"
export BREEZE_ADWAITA_BORDER="#3b404d"
export BREEZE_ADWAITA_ACCENT="#3daee9"
export BREEZE_ADWAITA_ACCENT_FG="#ffffff"
export BREEZE_ADWAITA_ALERT="#e05263"

### ================================
### SESSION THEME PROPAGATION
### ================================
_dskt_ensure_bridge() {
	if [ -n "${_SHELL_DESKTOP_COMMON_LOADED:-}" ] && command -v _dsk_py > "/dev/null" 2>&1; then
		return 0
	fi
	if command -v _shell_load_desktop_module > "/dev/null" 2>&1; then
		if _shell_load_desktop_module "common.sh"; then
			return 0
		fi
	fi
	for _dskt_bc in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/desktop/common.sh}" \
		"${_repo:+${_repo}/library/desktop/common.sh}" \
		"/usr/local/share/shell/library/desktop/common.sh" \
		"${HOME:+${HOME}/.local/share/shell/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.config/shell/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.shell/library/desktop/common.sh}" \
		"./library/desktop/common.sh"; do
		if [ -n "${_dskt_bc}" ] && [ -f "${_dskt_bc}" ]; then
			# shellcheck disable=SC2034
			_DSK_DIR="$(cd "${_dskt_bc%/common.sh}" 2> "/dev/null" && pwd || printf '%s' "${_dskt_bc%/common.sh}")"
			. "${_dskt_bc}"
			unset _dskt_bc
			return 0
		fi
	done
	unset _dskt_bc
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "Ponte 'library/desktop/common.sh' não encontrada."
	else
		printf 'ERRO: Ponte library/desktop/common.sh não encontrada.\n' >&2
	fi
	return 1
}

_strip_env_var_from_file() {
	[ -f "${1:-}" ] || return 0
	_dskt_ensure_bridge || return 1
	_dsk_py theme strip -- "$1" "${2:-}"
}

_upsert_export_in_file() {
	[ -f "${1:-}" ] || return 0
	_dskt_ensure_bridge || return 1
	_dsk_py theme upsert -- "$1" "${2:-}" "${3:-}"
}

_propagate_session_theme_env() {
	if [ -n "${1:-}" ]; then
		_dskt_flavor="$1"
	elif command -v _detect_desktop_theme > "/dev/null" 2>&1; then
		_dskt_flavor="$(_detect_desktop_theme 2> "/dev/null" || printf 'gnome')"
	else
		_dskt_flavor="gnome"
	fi
	_dskt_scheme="dark"
	if command -v _detect_color_scheme > "/dev/null" 2>&1; then
		_dskt_scheme="$(_detect_color_scheme "${_dskt_flavor}" 2> "/dev/null" || printf 'dark')"
	fi

	_dskt_gtk_theme="adw-gtk3-dark"
	_dskt_qt_platform="kde"
	if command -v _resolve_gtk_theme > "/dev/null" 2>&1; then
		_dskt_gtk_theme="$(_resolve_gtk_theme "${_dskt_flavor}" "${_dskt_scheme}" 2> "/dev/null" || printf 'adw-gtk3-dark')"
	fi
	case "${_dskt_flavor}" in
		kde|plasma)
			_dskt_qt_platform="kde"
			if [ "${_dskt_scheme}" = "light" ]; then
				_dskt_gtk_theme="Breeze"
			else
				_dskt_gtk_theme="Breeze-Dark"
			fi
			;;
		lxqt)
			_dskt_qt_platform="lxqt"
			if [ "${_dskt_scheme}" = "light" ]; then
				_dskt_gtk_theme="Breeze"
			else
				_dskt_gtk_theme="Breeze-Dark"
			fi
			;;
		*)
			if command -v _detect_qt_platform_theme > "/dev/null" 2>&1; then
				_dskt_qt_platform="$(_detect_qt_platform_theme 2> "/dev/null" || printf 'qt6ct')"
			fi
			[ -z "${_dskt_qt_platform}" ] && _dskt_qt_platform="qt6ct"
			;;
	esac

	if _dskt_ensure_bridge; then
		_dsk_py theme propagate -- "${HOME}" "${XDG_CONFIG_HOME:-}" "${_dskt_qt_platform}" > "/dev/null" || true
	fi

	if PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v gsettings > "/dev/null" 2>&1; then
		case "${_dskt_flavor}" in
			gnome|budgie|pantheon|adwaita)
				gsettings set org.gnome.desktop.interface gtk-theme "${_dskt_gtk_theme}" > "/dev/null" 2>&1 || true
				;;
		esac
	fi

	_dskt_bin_wrapper=""
	for _dskt_wc in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/.scripts/emacs-client}" \
		"${HOME}/.local/share/shell/.scripts/emacs-client" \
		"${HOME}/.config/shell/.scripts/emacs-client" \
		"${HOME}/.shell/.scripts/emacs-client" \
		"/usr/local/share/shell/.scripts/emacs-client"; do
		if [ -n "${_dskt_wc}" ] && [ -x "${_dskt_wc}" ]; then
			_dskt_bin_wrapper="${_dskt_wc}"
			break
		fi
	done
	if [ -n "${_dskt_bin_wrapper}" ]; then
		command mkdir -p "${HOME}/.local/bin" 2> "/dev/null" || true
		if [ ! -e "${HOME}/.local/bin/emacs-client" ] || [ -L "${HOME}/.local/bin/emacs-client" ]; then
			command ln -sf "${_dskt_bin_wrapper}" "${HOME}/.local/bin/emacs-client" 2> "/dev/null" || true
		fi
	fi
	unset _dskt_flavor _dskt_scheme _dskt_gtk_theme _dskt_qt_platform _dskt_bin_wrapper _dskt_wc
}

### ================================
### DESKTOP THEME CONTEXT
### ================================
_dskt_probe_uid() {
	case "$(command uname -s 2> "/dev/null" || true)" in
		MINGW*|MSYS*|CYGWIN*) command id -un 2> "/dev/null" || printf '%s\n' "${USER:-}" ;;
		*)                    command id -u 2> "/dev/null" || command id -un 2> "/dev/null" || printf '%s\n' "${USER:-}" ;;
	esac
}

_dskt_match_de_name() {
	if command -v _dskd_match_full_de > "/dev/null" 2>&1; then
		if _dskd_match_full_de "$1"; then
			return 0
		fi
	fi
	_dskt_mn_low="$(printf '%s' "$1" | command tr '[:upper:]' '[:lower:]')"
	case "${_dskt_mn_low}" in
		*kde*|*plasma*)         printf 'kde\n' ;;
		*gnome*|*ubuntu*|*unity*|*zorin*) printf 'gnome\n' ;;
		*mate*)                 printf 'mate\n' ;;
		*cinnamon*)             printf 'cinnamon\n' ;;
		*xfce*)                 printf 'xfce\n' ;;
		*lxqt*)                 printf 'lxqt\n' ;;
		*lxde*)                 printf 'lxde\n' ;;
		*budgie*)               printf 'budgie\n' ;;
		*pantheon*)             printf 'pantheon\n' ;;
		*deepin*|*dde*)         printf 'deepin\n' ;;
		*cosmic*)               printf 'cosmic\n' ;;
		*)
			unset _dskt_mn_low
			return 1
			;;
	esac
	unset _dskt_mn_low
	return 0
}

_dskt_cursor_from_de() {
	_dskt_cf_de="$1"
	_dskt_cf_cfg="${XDG_CONFIG_HOME:-${HOME}/.config}"
	_dskt_ctx_ctheme=""
	_dskt_ctx_csize=""
	case "${_dskt_cf_de}" in
		kde)
			if [ -f "${_dskt_cf_cfg}/kcminputrc" ]; then
				_dskt_ctx_ctheme="$(command awk -F= '/^[[:space:]]*cursorTheme[[:space:]]*=/ {gsub(/[[:space:]]/, "", $2); print $2}' "${_dskt_cf_cfg}/kcminputrc" 2> "/dev/null" | command head -n 1 || true)"
				_dskt_ctx_csize="$(command awk -F= '/^[[:space:]]*cursorSize[[:space:]]*=/ {gsub(/[[:space:]]/, "", $2); print $2}' "${_dskt_cf_cfg}/kcminputrc" 2> "/dev/null" | command head -n 1 || true)"
			fi
			[ -z "${_dskt_ctx_ctheme}" ] && _dskt_ctx_ctheme="breeze_cursors"
			;;
		gnome|budgie|pantheon)
			if PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v gsettings > "/dev/null" 2>&1; then
				_dskt_ctx_ctheme="$(gsettings get org.gnome.desktop.interface cursor-theme 2> "/dev/null" | command tr -d "'\"")" || true
				_dskt_ctx_csize="$(gsettings get org.gnome.desktop.interface cursor-size 2> "/dev/null" | command tr -d "'\"")" || true
			fi
			[ -z "${_dskt_ctx_ctheme}" ] && _dskt_ctx_ctheme="Adwaita"
			;;
		mate)
			if PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v gsettings > "/dev/null" 2>&1; then
				_dskt_ctx_ctheme="$(gsettings get org.mate.peripherals-mouse cursor-theme 2> "/dev/null" | command tr -d "'\"")" || true
			fi
			[ -z "${_dskt_ctx_ctheme}" ] && _dskt_ctx_ctheme="Adwaita"
			;;
		cinnamon)
			if PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v gsettings > "/dev/null" 2>&1; then
				_dskt_ctx_ctheme="$(gsettings get org.cinnamon.desktop.interface cursor-theme 2> "/dev/null" | command tr -d "'\"")" || true
			fi
			[ -z "${_dskt_ctx_ctheme}" ] && _dskt_ctx_ctheme="Adwaita"
			;;
		lxqt)
			_dskt_ctx_ctheme="breeze_cursors"
			;;
		xfce|lxde|deepin|cosmic)
			_dskt_ctx_ctheme="Adwaita"
			;;
	esac
	unset _dskt_cf_de _dskt_cf_cfg
}

_desktop_apply_theme_context() {
	if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
		return 0
	fi

	_dskt_ctx_raw="${_DETECTED_DESKTOP_ENV:-${XDG_CURRENT_DESKTOP:-${XDG_SESSION_DESKTOP:-${DESKTOP_SESSION:-}}}}"
	_dskt_ctx_full_de=0
	_dskt_ctx_de=""
	_dskt_ctx_probed=0

	if [ "${KDE_FULL_SESSION:-}" = "true" ]; then
		_dskt_ctx_full_de=1
		_dskt_ctx_de="kde"
	elif [ -n "${_dskt_ctx_raw}" ]; then
		_dskt_ctx_de="$(_dskt_match_de_name "${_dskt_ctx_raw}" || true)"
		[ -n "${_dskt_ctx_de}" ] && _dskt_ctx_full_de=1
	elif PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v pgrep > "/dev/null" 2>&1; then
		_dskt_ctx_probed=1
		_dskt_ctx_uid="$(_dskt_probe_uid)"
		if [ -n "${_dskt_ctx_uid}" ]; then
			if command -v _dskd_probe_full_de_proc > "/dev/null" 2>&1; then
				_dskt_ctx_de="$(_dskd_probe_full_de_proc "${_dskt_ctx_uid}" || true)"
			else
				for _dskt_ctx_proc in plasmashell kwin_wayland kwin_x11 gnome-shell xfce4-session mate-session cinnamon cosmic-comp cosmic-session budgie-wm budgie-panel gala wingpanel lxqt-session lxsession dde-desktop deepin-wm; do
					if pgrep -u "${_dskt_ctx_uid}" -x "${_dskt_ctx_proc}" > "/dev/null" 2>&1; then
						_dskt_ctx_full_de=1
						break
					fi
				done
			fi
		fi
		[ -n "${_dskt_ctx_de}" ] && _dskt_ctx_full_de=1
	fi

	if [ "${_dskt_ctx_full_de}" -eq 0 ]; then
		if [ -z "${GTK_THEME:-}" ]; then
			if [ -n "${_DETECTED_GTK_THEME:-}" ]; then
				export GTK_THEME="${_DETECTED_GTK_THEME}"
			elif [ -z "${_DETECTED_GTK_THEME+x}" ] && command -v _detect_gtk_theme > "/dev/null" 2>&1; then
				_dskt_ctx_gtk="$(_detect_gtk_theme)"
				[ -n "${_SHELL_CACHE_DIR:-}" ] && command -v _cache_write > "/dev/null" 2>&1 && _cache_write "gtk_theme" "${_dskt_ctx_gtk}"
				[ -n "${_dskt_ctx_gtk}" ] && export GTK_THEME="${_dskt_ctx_gtk}"
			fi
		fi

		if [ -z "${QT_STYLE_OVERRIDE:-}" ]; then
			if [ -n "${_DETECTED_QT_THEME:-}" ]; then
				export QT_STYLE_OVERRIDE="${_DETECTED_QT_THEME}"
			elif [ -z "${_DETECTED_QT_THEME+x}" ] && command -v _detect_qt_theme > "/dev/null" 2>&1; then
				_dskt_ctx_qts="$(_detect_qt_theme)"
				[ -n "${_SHELL_CACHE_DIR:-}" ] && command -v _cache_write > "/dev/null" 2>&1 && _cache_write "qt_theme" "${_dskt_ctx_qts}"
				[ -n "${_dskt_ctx_qts}" ] && export QT_STYLE_OVERRIDE="${_dskt_ctx_qts}"
			fi
		fi
	fi

	if [ -z "${QT_QPA_PLATFORMTHEME:-}" ]; then
		if [ -n "${_DETECTED_QT_PLATFORM_THEME:-}" ]; then
			export QT_QPA_PLATFORMTHEME="${_DETECTED_QT_PLATFORM_THEME}"
		elif [ -z "${_DETECTED_QT_PLATFORM_THEME+x}" ] && command -v _detect_qt_platform_theme > "/dev/null" 2>&1; then
			_dskt_ctx_qtp="$(_detect_qt_platform_theme)"
			[ -n "${_SHELL_CACHE_DIR:-}" ] && command -v _cache_write > "/dev/null" 2>&1 && _cache_write "qt_platform_theme" "${_dskt_ctx_qtp}"
			[ -n "${_dskt_ctx_qtp}" ] && export QT_QPA_PLATFORMTHEME="${_dskt_ctx_qtp}"
		fi
	fi

	export ELECTRON_OZONE_PLATFORM_HINT="auto"
	export _JAVA_AWT_WM_NONREPARENTING=1
	export SAL_USE_VCLPLUGIN="gtk3"

	_dskt_ctx_cpaths="${HOME}/.local/share/icons:${HOME}/.icons:/usr/local/share/icons:/usr/share/icons"
	case ":${XCURSOR_PATH:-}:" in
		*":/usr/local/share/icons:"*) ;;
		*) export XCURSOR_PATH="${XCURSOR_PATH:+${XCURSOR_PATH}:}${_dskt_ctx_cpaths}" ;;
	esac

	if [ -z "${XCURSOR_THEME:-}" ] || [ -z "${XCURSOR_SIZE:-}" ]; then
		if [ -n "${_DETECTED_CURSOR_THEME:-}" ] && [ -n "${_DETECTED_CURSOR_SIZE:-}" ]; then
			[ -z "${XCURSOR_THEME:-}" ] && export XCURSOR_THEME="${_DETECTED_CURSOR_THEME}"
			[ -z "${XCURSOR_SIZE:-}" ] && export XCURSOR_SIZE="${_DETECTED_CURSOR_SIZE}"
		else
			_dskt_ctx_ctheme=""
			_dskt_ctx_csize=""
			_dskt_ctx_cde="${_dskt_ctx_de}"
			if [ -z "${_dskt_ctx_cde}" ] && [ "${_dskt_ctx_probed}" -eq 0 ] && [ -z "${_DETECTED_DESKTOP_ENV:-}" ] && [ -z "${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-}}" ] && PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v pgrep > "/dev/null" 2>&1; then
				_dskt_ctx_uid="$(_dskt_probe_uid)"
				if [ -n "${_dskt_ctx_uid}" ] && command -v _dskd_probe_full_de_proc > "/dev/null" 2>&1; then
					_dskt_ctx_cde="$(_dskd_probe_full_de_proc "${_dskt_ctx_uid}" || true)"
				fi
			fi
			if [ -n "${_dskt_ctx_cde}" ]; then
				_dskt_cursor_from_de "${_dskt_ctx_cde}"
			fi
			if [ -z "${_dskt_ctx_ctheme}" ] && command -v _dskd_probe_installed_de > "/dev/null" 2>&1; then
				_dskt_ctx_inst="$(_dskd_probe_installed_de || true)"
				[ -n "${_dskt_ctx_inst}" ] && _dskt_cursor_from_de "${_dskt_ctx_inst}"
			fi
			if [ -z "${_dskt_ctx_ctheme}" ]; then
				for _dskt_ctx_ccand in Adwaita breeze_cursors Bibata-Modern-Classic DMZ-White default; do
					for _dskt_ctx_idir in "${HOME}/.local/share/icons" "${HOME}/.icons" "/usr/local/share/icons" "/usr/share/icons"; do
						if [ -d "${_dskt_ctx_idir}/${_dskt_ctx_ccand}/cursors" ]; then
							_dskt_ctx_ctheme="${_dskt_ctx_ccand}"
							break 2
						fi
					done
				done
			fi

			[ -z "${_dskt_ctx_ctheme}" ] && _dskt_ctx_ctheme="default"
			[ -z "${_dskt_ctx_csize}" ] && _dskt_ctx_csize="${XCURSOR_SIZE:-24}"
			if [ -n "${_SHELL_CACHE_DIR:-}" ] && command -v _cache_write > "/dev/null" 2>&1; then
				_cache_write "cursor_theme" "${_dskt_ctx_ctheme}"
				_cache_write "cursor_size" "${_dskt_ctx_csize}"
			fi
			[ -z "${XCURSOR_THEME:-}" ] && export XCURSOR_THEME="${_dskt_ctx_ctheme}"
			[ -z "${XCURSOR_SIZE:-}" ] && export XCURSOR_SIZE="${_dskt_ctx_csize}"
		fi
	fi

	unset _dskt_ctx_raw _dskt_ctx_full_de _dskt_ctx_de _dskt_ctx_probed _dskt_ctx_uid _dskt_ctx_proc \
		_dskt_ctx_gtk _dskt_ctx_qts _dskt_ctx_qtp _dskt_ctx_cpaths _dskt_ctx_ctheme _dskt_ctx_csize \
		_dskt_ctx_cde _dskt_ctx_inst _dskt_ctx_ccand _dskt_ctx_idir
}
