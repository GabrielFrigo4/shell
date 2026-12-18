# ----------------------------------------------------------------
# Library: Desktop Session, Display Server & Input Orchestration
# ----------------------------------------------------------------

### --------------------------------
### INTERNAL SESSION HELPERS
### --------------------------------
_dsks_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$@"
	else
		printf 'ERRO: %s\n' "$*" >&2
	fi
}

_dsks_get_os() {
	if [ -n "${_DETECTED_OS:-}" ]; then
		printf '%s\n' "${_DETECTED_OS}"
		return 0
	fi
	if command -v _detect_os > "/dev/null" 2>&1; then
		_detect_os
		return 0
	fi
	command uname -s 2> "/dev/null" | command tr '[:upper:]' '[:lower:]'
}

_dsks_sh_quote() {
	case "${1:-}" in
		*\'*) printf "'%s'" "$(printf '%s' "$1" | command sed "s/'/'\\\\''/g")" ;;
		*)    printf "'%s'" "${1:-}" ;;
	esac
}

_dsks_py_str() {
	printf "'%s'" "$(printf '%s' "${1:-}" | command tr -d '\r\n' | command sed "s/\\\\/\\\\\\\\/g; s/'/\\\\'/g")"
}

_dsks_desktop_dir() {
	if [ -n "${_DSK_DIR:-}" ] && [ -d "${_DSK_DIR}/_desktop" ]; then
		printf '%s\n' "${_DSK_DIR}"
		return 0
	fi
	for _dsks_dd_c in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/desktop}" \
		"${_repo:+${_repo}/library/desktop}" \
		"${HOME:+${HOME}/.local/share/shell/library/desktop}" \
		"${HOME:+${HOME}/.config/shell/library/desktop}" \
		"${HOME:+${HOME}/.shell/library/desktop}" \
		"/usr/local/share/shell/library/desktop" \
		"./library/desktop"; do
		if [ -n "${_dsks_dd_c}" ] && [ -d "${_dsks_dd_c}/_desktop" ]; then
			(cd "${_dsks_dd_c}" 2> "/dev/null" && pwd) || printf '%s\n' "${_dsks_dd_c}"
			unset _dsks_dd_c
			return 0
		fi
	done
	unset _dsks_dd_c
	return 1
}

_dsks_export_keyring_env() {
	_dsks_ke_out="${1:-}"
	if [ -z "${_dsks_ke_out}" ]; then
		unset _dsks_ke_out
		return 0
	fi
	while IFS='=' read -r _dsks_ke_k _dsks_ke_v; do
		case "${_dsks_ke_k}" in
			SSH_AUTH_SOCK)         export SSH_AUTH_SOCK="${_dsks_ke_v}" ;;
			GNOME_KEYRING_CONTROL) export GNOME_KEYRING_CONTROL="${_dsks_ke_v}" ;;
			GNOME_KEYRING_PID)     export GNOME_KEYRING_PID="${_dsks_ke_v}" ;;
			GPG_AGENT_INFO)        export GPG_AGENT_INFO="${_dsks_ke_v}" ;;
		esac
	done << EOF_DSKS_KR
${_dsks_ke_out}
EOF_DSKS_KR
	unset _dsks_ke_out _dsks_ke_k _dsks_ke_v
}

_dsks_xml_escape() {
	printf '%s' "${1:-}" | command sed \
		-e 's/&/\&amp;/g' \
		-e 's/</\&lt;/g' \
		-e 's/>/\&gt;/g' \
		-e 's/"/\&quot;/g' \
		-e "s/'/\\&apos;/g"
}

### --------------------------------
### GRAPHICAL HELPERS
### --------------------------------
_sanitize_graphical_env() {
	unset RAW_TTY LC_RAW_TTY UNIVERSAL_RAW_TTY FORCE_RAW_TTY NVIM_NOTTYFAST _IS_RAW_TTY_CACHED
	export COLORTERM="truecolor"
	export MICRO_TRUECOLOR=1
}

_tty_env_snapshot() {
	if [ "${RAW_TTY+set}" = "set" ]; then
		printf 'export RAW_TTY=%s\n' "$(_dsks_sh_quote "${RAW_TTY}")"
	else
		printf 'unset RAW_TTY\n'
	fi
	if [ "${LC_RAW_TTY+set}" = "set" ]; then
		printf 'export LC_RAW_TTY=%s\n' "$(_dsks_sh_quote "${LC_RAW_TTY}")"
	else
		printf 'unset LC_RAW_TTY\n'
	fi
	if [ "${UNIVERSAL_RAW_TTY+set}" = "set" ]; then
		printf 'export UNIVERSAL_RAW_TTY=%s\n' "$(_dsks_sh_quote "${UNIVERSAL_RAW_TTY}")"
	else
		printf 'unset UNIVERSAL_RAW_TTY\n'
	fi
	if [ "${FORCE_RAW_TTY+set}" = "set" ]; then
		printf 'export FORCE_RAW_TTY=%s\n' "$(_dsks_sh_quote "${FORCE_RAW_TTY}")"
	else
		printf 'unset FORCE_RAW_TTY\n'
	fi
	if [ "${NVIM_NOTTYFAST+set}" = "set" ]; then
		printf 'export NVIM_NOTTYFAST=%s\n' "$(_dsks_sh_quote "${NVIM_NOTTYFAST}")"
	else
		printf 'unset NVIM_NOTTYFAST\n'
	fi
	if [ "${COLORTERM+set}" = "set" ]; then
		printf 'export COLORTERM=%s\n' "$(_dsks_sh_quote "${COLORTERM}")"
	else
		printf 'unset COLORTERM\n'
	fi
	if [ "${MICRO_TRUECOLOR+set}" = "set" ]; then
		printf 'export MICRO_TRUECOLOR=%s\n' "$(_dsks_sh_quote "${MICRO_TRUECOLOR}")"
	else
		printf 'unset MICRO_TRUECOLOR\n'
	fi
	if [ "${_IS_RAW_TTY_CACHED+set}" = "set" ]; then
		printf '_IS_RAW_TTY_CACHED=%s\n' "$(_dsks_sh_quote "${_IS_RAW_TTY_CACHED}")"
	else
		printf 'unset _IS_RAW_TTY_CACHED\n'
	fi
}

_get_shell_log_dir() {
	_dsks_gld_dir="${XDG_STATE_HOME:-${HOME}/.local/state}/shell/logs"
	if [ ! -d "${_dsks_gld_dir}" ]; then
		command mkdir -p "${_dsks_gld_dir}" 2> "/dev/null" || true
	fi
	printf '%s\n' "${_dsks_gld_dir}"
	unset _dsks_gld_dir
}

_resolve_graphical_app() {
	_dsks_rga_target="${1:-}"
	_dsks_rga_cand=""
	case "${_dsks_rga_target}" in
		vscode|code|code-oss|codium)
			if ! command -v "${_dsks_rga_target}" > "/dev/null" 2>&1; then
				for _dsks_rga_cand in code code-oss codium vscode; do
					if command -v "${_dsks_rga_cand}" > "/dev/null" 2>&1; then
						printf '%s\n' "${_dsks_rga_cand}"
						unset _dsks_rga_target _dsks_rga_cand
						return 0
					fi
				done
			fi
			;;
		chrome|chromium|google-chrome)
			if ! command -v "${_dsks_rga_target}" > "/dev/null" 2>&1; then
				for _dsks_rga_cand in chrome chromium google-chrome brave-browser brave; do
					if command -v "${_dsks_rga_cand}" > "/dev/null" 2>&1; then
						printf '%s\n' "${_dsks_rga_cand}"
						unset _dsks_rga_target _dsks_rga_cand
						return 0
					fi
				done
			fi
			;;
	esac
	printf '%s\n' "${_dsks_rga_target}"
	unset _dsks_rga_target _dsks_rga_cand
}

_resolve_desktop_font() {
	_dsks_rdf_flavor="${1:-}"
	_dsks_rdf_list=""
	_dsks_rdf_font=""
	if command -v fc-list > "/dev/null" 2>&1; then
		_dsks_rdf_list="$(command fc-list : family 2> "/dev/null" || true)"
	fi
	if [ -n "${_dsks_rdf_list}" ]; then
		if printf '%s\n' "${_dsks_rdf_list}" | command grep -qiF -- "JetBrainsMono Nerd Font"; then
			printf '%s\n' "JetBrainsMono Nerd Font"
			unset _dsks_rdf_flavor _dsks_rdf_list _dsks_rdf_font
			return 0
		fi
		case "${_dsks_rdf_flavor}" in
			kde|plasma|lxqt)
				set -- "Noto Sans"
				;;
			gnome|budgie)
				set -- "Adwaita Sans" "Cantarell"
				;;
			pantheon)
				set -- "Inter" "Open Sans" "Cantarell"
				;;
			deepin)
				set -- "Noto Sans" "Source Han Sans" "Cantarell"
				;;
			cosmic)
				set -- "Fira Sans" "Noto Sans"
				;;
			mate|cinnamon|xfce|lxde)
				set -- "Ubuntu" "DejaVu Sans"
				;;
			*)
				set --
				;;
		esac
		for _dsks_rdf_font in "$@"; do
			if printf '%s\n' "${_dsks_rdf_list}" | command grep -qiFx -- "${_dsks_rdf_font}"; then
				printf '%s\n' "${_dsks_rdf_font}"
				unset _dsks_rdf_flavor _dsks_rdf_list _dsks_rdf_font
				return 0
			fi
		done
		for _dsks_rdf_font in "Adwaita Sans" "Cantarell" "Noto Sans" "Ubuntu" "DejaVu Sans"; do
			if printf '%s\n' "${_dsks_rdf_list}" | command grep -qiFx -- "${_dsks_rdf_font}"; then
				printf '%s\n' "${_dsks_rdf_font}"
				unset _dsks_rdf_flavor _dsks_rdf_list _dsks_rdf_font
				return 0
			fi
		done
	fi
	printf '%s\n' "Sans"
	unset _dsks_rdf_flavor _dsks_rdf_list _dsks_rdf_font
}

### --------------------------------
### CONSOLE & CURSOR HELPERS
### --------------------------------
_enable_numlock_console() {
	if [ -t 0 ] || [ -c "/dev/tty" ]; then
		if command -v setleds > "/dev/null" 2>&1; then
			command setleds -D +num > "/dev/null" 2>&1 || true
		fi
		if command -v kbdcontrol > "/dev/null" 2>&1; then
			command kbdcontrol -l num > "/dev/null" 2>&1 || true
		fi
	fi
}

_dsks_find_cursor_dir() {
	_dsks_fcd_name="${1:-}"
	if [ -z "${_dsks_fcd_name}" ]; then
		unset _dsks_fcd_name
		return 1
	fi
	for _dsks_fcd_p in \
		"${XDG_DATA_HOME:-${HOME}/.local/share}/icons" \
		"${HOME}/.local/share/icons" \
		"${HOME}/.icons" \
		"/usr/local/share/icons" \
		"/usr/share/icons"; do
		if [ -d "${_dsks_fcd_p}/${_dsks_fcd_name}/cursors" ]; then
			printf '%s\n' "${_dsks_fcd_p}/${_dsks_fcd_name}/cursors"
			unset _dsks_fcd_name _dsks_fcd_p
			return 0
		fi
	done
	unset _dsks_fcd_name _dsks_fcd_p
	return 1
}

_dsks_has_cursor_theme() {
	_dsks_find_cursor_dir "${1:-}" > "/dev/null"
}

_dsks_gsettings_cursor() {
	if command -v gsettings > "/dev/null" 2>&1; then
		command gsettings get "$1" cursor-theme 2> "/dev/null" | command tr -d "'\"" || true
	fi
}

_dsks_cursor_for_flavor() {
	_dsks_cff_flavor="${1:-}"
	_dsks_cff_probe_extra="${2:-0}"
	_dsks_cff_theme=""
	_dsks_cff_c=""
	case "${_dsks_cff_flavor}" in
		kde|plasma|lxqt)
			_dsks_cff_theme="$(_resolve_cursor_theme "${_dsks_cff_flavor}" 2> "/dev/null" || printf 'breeze_cursors')"
			;;
		gnome|budgie)
			_dsks_cff_theme="$(_dsks_gsettings_cursor "org.gnome.desktop.interface")"
			[ -n "${_dsks_cff_theme}" ] || _dsks_cff_theme="Adwaita"
			;;
		pantheon)
			_dsks_cff_theme="$(_dsks_gsettings_cursor "org.gnome.desktop.interface")"
			[ -n "${_dsks_cff_theme}" ] || _dsks_cff_theme="elementary"
			;;
		deepin)
			_dsks_cff_theme="$(_dsks_gsettings_cursor "com.deepin.dde.dock")"
			[ -n "${_dsks_cff_theme}" ] || _dsks_cff_theme="bloom"
			;;
		cosmic)
			_dsks_cff_theme="cosmic"
			;;
		mate)
			_dsks_cff_theme="$(_dsks_gsettings_cursor "org.mate.peripherals-mouse")"
			if [ -z "${_dsks_cff_theme}" ] && [ "${_dsks_cff_probe_extra}" = "1" ]; then
				for _dsks_cff_c in mate Mate Adwaita; do
					if _dsks_has_cursor_theme "${_dsks_cff_c}"; then
						_dsks_cff_theme="${_dsks_cff_c}"
						break
					fi
				done
			fi
			[ -n "${_dsks_cff_theme}" ] || _dsks_cff_theme="Adwaita"
			;;
		cinnamon)
			_dsks_cff_theme="$(_dsks_gsettings_cursor "org.cinnamon.desktop.interface")"
			if [ -z "${_dsks_cff_theme}" ] && [ "${_dsks_cff_probe_extra}" = "1" ]; then
				for _dsks_cff_c in Bibata-Modern-Classic DMZ-White Adwaita; do
					if _dsks_has_cursor_theme "${_dsks_cff_c}"; then
						_dsks_cff_theme="${_dsks_cff_c}"
						break
					fi
				done
			fi
			[ -n "${_dsks_cff_theme}" ] || _dsks_cff_theme="Adwaita"
			;;
		xfce|lxde)
			_dsks_cff_theme="Adwaita"
			;;
	esac
	[ -n "${_dsks_cff_theme}" ] && printf '%s\n' "${_dsks_cff_theme}"
	unset _dsks_cff_flavor _dsks_cff_probe_extra _dsks_cff_theme _dsks_cff_c
}

_dsks_detect_running_flavor() {
	if command -v pgrep > "/dev/null" 2>&1; then
		_dsks_drf_uid="$(command id -u 2> "/dev/null" || printf '1000')"
		for _dsks_drf_pair in \
			"gnome-shell:gnome" \
			"plasmashell:kde" \
			"mate-session:mate" \
			"cinnamon:cinnamon" \
			"xfce4-session:xfce" \
			"lxqt-session:lxqt" \
			"lxsession:lxde" \
			"budgie-daemon:budgie" \
			"io.elementary.wingpanel:pantheon" \
			"dde-desktop:deepin" \
			"cosmic-comp:cosmic"; do
			if command pgrep -u "${_dsks_drf_uid}" -x "${_dsks_drf_pair%%:*}" > "/dev/null" 2>&1; then
				printf '%s\n' "${_dsks_drf_pair#*:}"
				unset _dsks_drf_uid _dsks_drf_pair
				return 0
			fi
		done
		unset _dsks_drf_uid _dsks_drf_pair
	fi
	if [ -n "${XDG_CURRENT_DESKTOP:-}" ]; then
		case "${XDG_CURRENT_DESKTOP}" in
			*GNOME*|*gnome*)         printf 'gnome\n' ;;
			*KDE*|*kde*|*Plasma*)    printf 'kde\n' ;;
			*MATE*|*mate*)           printf 'mate\n' ;;
			*Cinnamon*|*cinnamon*)   printf 'cinnamon\n' ;;
			*XFCE*|*xfce*)           printf 'xfce\n' ;;
			*LXQt*|*lxqt*)           printf 'lxqt\n' ;;
			*LXDE*|*lxde*)           printf 'lxde\n' ;;
			*Budgie*|*budgie*)       printf 'budgie\n' ;;
			*Pantheon*|*pantheon*)   printf 'pantheon\n' ;;
			*Deepin*|*deepin*|*DDE*) printf 'deepin\n' ;;
			*COSMIC*|*cosmic*)       printf 'cosmic\n' ;;
		esac
	fi
}

_setup_cursor_env() {
	_dsks_sce_flavor="${1:-}"
	_dsks_sce_scheme="${2:-}"
	_dsks_sce_xdg_icons="${XDG_DATA_HOME:-${HOME}/.local/share}/icons"
	if [ "${_dsks_sce_xdg_icons}" != "${HOME}/.local/share/icons" ]; then
		export XCURSOR_PATH="${_dsks_sce_xdg_icons}:${HOME}/.local/share/icons:${HOME}/.icons:/usr/local/share/icons:/usr/share/icons"
	else
		export XCURSOR_PATH="${HOME}/.local/share/icons:${HOME}/.icons:/usr/local/share/icons:/usr/share/icons"
	fi
	export WLR_NO_HARDWARE_CURSORS=1

	_dsks_sce_theme="$(_dsks_cursor_for_flavor "${_dsks_sce_flavor}" 1)"
	_dsks_sce_size="${XCURSOR_SIZE:-24}"

	if [ -z "${_dsks_sce_theme}" ]; then
		_dsks_sce_flavor="$(_dsks_detect_running_flavor)"
		_dsks_sce_theme="$(_dsks_cursor_for_flavor "${_dsks_sce_flavor}" 0)"
	fi

	if [ -z "${_dsks_sce_theme}" ]; then
		if command -v gnome-shell > "/dev/null" 2>&1; then
			_dsks_sce_theme="$(_dsks_gsettings_cursor "org.gnome.desktop.interface")"
			[ -n "${_dsks_sce_theme}" ] || _dsks_sce_theme="Adwaita"
		elif command -v plasmashell > "/dev/null" 2>&1 || command -v startplasma-wayland > "/dev/null" 2>&1 || command -v startplasma-x11 > "/dev/null" 2>&1; then
			_dsks_sce_theme="$(_resolve_cursor_theme kde 2> "/dev/null" || printf 'breeze_cursors')"
		elif command -v mate-session > "/dev/null" 2>&1; then
			_dsks_sce_theme="Adwaita"
		elif command -v cinnamon-session > "/dev/null" 2>&1; then
			_dsks_sce_theme="Adwaita"
		elif command -v xfce4-session > "/dev/null" 2>&1; then
			_dsks_sce_theme="Adwaita"
		elif command -v lxqt-session > "/dev/null" 2>&1; then
			_dsks_sce_theme="$(_resolve_cursor_theme lxqt 2> "/dev/null" || printf 'breeze_cursors')"
		elif command -v lxsession > "/dev/null" 2>&1; then
			_dsks_sce_theme="Adwaita"
		elif command -v budgie-desktop > "/dev/null" 2>&1; then
			_dsks_sce_theme="Adwaita"
		elif command -v pantheon-session > "/dev/null" 2>&1 || command -v io.elementary.wingpanel > "/dev/null" 2>&1; then
			_dsks_sce_theme="elementary"
		elif command -v startdde > "/dev/null" 2>&1 || command -v dde-session > "/dev/null" 2>&1; then
			_dsks_sce_theme="bloom"
		elif command -v cosmic-session > "/dev/null" 2>&1 || command -v cosmic-comp > "/dev/null" 2>&1; then
			_dsks_sce_theme="cosmic"
		fi
	fi

	if [ -z "${_dsks_sce_theme}" ] && command -v _resolve_cursor_theme > "/dev/null" 2>&1; then
		_dsks_sce_theme="$(_resolve_cursor_theme "${_dsks_sce_flavor}" 2> "/dev/null" || true)"
	fi

	_dsks_sce_valid=""
	if [ -n "${_dsks_sce_theme}" ] && _dsks_has_cursor_theme "${_dsks_sce_theme}"; then
		_dsks_sce_valid="${_dsks_sce_theme}"
	fi
	if [ -z "${_dsks_sce_valid}" ]; then
		for _dsks_sce_c in "Adwaita" "Bibata-Modern-Classic" "breeze_cursors" "elementary" "bloom" "cosmic" "DMZ-White" "default"; do
			if _dsks_has_cursor_theme "${_dsks_sce_c}"; then
				_dsks_sce_valid="${_dsks_sce_c}"
				break
			fi
		done
	fi
	[ -n "${_dsks_sce_valid}" ] || _dsks_sce_valid="default"

	export XCURSOR_THEME="${_dsks_sce_valid}" XCURSOR_SIZE="${_dsks_sce_size}"

	if [ -z "${_dsks_sce_scheme}" ]; then
		if command -v _detect_color_scheme > "/dev/null" 2>&1; then
			_dsks_sce_scheme="$(_detect_color_scheme "${_dsks_sce_flavor}" 2> "/dev/null" || printf 'dark')"
		else
			_dsks_sce_scheme="dark"
		fi
	fi

	_dsks_sce_icon=""
	if command -v _resolve_icon_theme > "/dev/null" 2>&1; then
		_dsks_sce_icon="$(_resolve_icon_theme "${_dsks_sce_flavor}" "${_dsks_sce_scheme}" 2> "/dev/null" || true)"
	fi
	if [ -z "${_dsks_sce_icon}" ]; then
		case "${_dsks_sce_flavor}" in
			kde|plasma|lxqt)
				if [ "${_dsks_sce_scheme}" = "light" ]; then
					_dsks_sce_icon="breeze"
				else
					_dsks_sce_icon="breeze-dark"
				fi
				;;
			pantheon) _dsks_sce_icon="elementary" ;;
			deepin)   _dsks_sce_icon="bloom" ;;
			cosmic)   _dsks_sce_icon="cosmic" ;;
			*)        _dsks_sce_icon="Adwaita" ;;
		esac
	fi

	_dsks_sce_def_dir="${_dsks_sce_xdg_icons}/default"
	command mkdir -p "${HOME}/.icons/default" "${_dsks_sce_def_dir}" 2> "/dev/null" || true
	for _dsks_sce_idx in "${HOME}/.icons/default/index.theme" "${_dsks_sce_def_dir}/index.theme"; do
		if [ -L "${_dsks_sce_idx}" ]; then
			command rm -f "${_dsks_sce_idx}" 2> "/dev/null" || true
		fi
		printf '[Icon Theme]\nName=Default\nInherits=%s\n' "${_dsks_sce_valid}" >| "${_dsks_sce_idx}" 2> "/dev/null" || true
	done

	_dsks_sce_de="${_dsks_sce_flavor}"
	if [ -z "${_dsks_sce_de}" ]; then
		if command -v _detect_desktop_theme > "/dev/null" 2>&1; then
			_dsks_sce_de="$(_detect_desktop_theme 2> "/dev/null" || printf 'gnome')"
		else
			_dsks_sce_de="gnome"
		fi
	fi
	case "${_dsks_sce_de}" in
		kde|plasma) _dsks_sce_de="kde" ;;
		gnome)      _dsks_sce_de="gnome" ;;
		cosmic)     _dsks_sce_de="cosmic" ;;
		xfce)       _dsks_sce_de="xfce" ;;
		mate)       _dsks_sce_de="mate" ;;
		cinnamon)   _dsks_sce_de="cinnamon" ;;
		lxqt)       _dsks_sce_de="lxqt" ;;
		lxde)       _dsks_sce_de="lxde" ;;
		budgie)     _dsks_sce_de="budgie" ;;
		pantheon)   _dsks_sce_de="pantheon" ;;
		deepin|dde) _dsks_sce_de="deepin" ;;
		*)          _dsks_sce_de="gnome" ;;
	esac

	_dsks_sce_gtk=""
	if command -v _resolve_gtk_theme > "/dev/null" 2>&1; then
		_dsks_sce_gtk="$(_resolve_gtk_theme "${_dsks_sce_de}" "${_dsks_sce_scheme}" 2> "/dev/null" || true)"
	fi
	if [ -z "${_dsks_sce_gtk}" ]; then
		if [ "${_dsks_sce_de}" = "kde" ] || [ "${_dsks_sce_de}" = "lxqt" ]; then
			[ "${_dsks_sce_scheme}" = "light" ] && _dsks_sce_gtk="Breeze" || _dsks_sce_gtk="Breeze-Dark"
		else
			[ "${_dsks_sce_scheme}" = "light" ] && _dsks_sce_gtk="adw-gtk3" || _dsks_sce_gtk="adw-gtk3-dark"
		fi
	fi

	_dsks_sce_dark=1
	[ "${_dsks_sce_scheme}" = "light" ] && _dsks_sce_dark=0

	_sync_gtk_settings_ini "${_dsks_sce_de}" "${_dsks_sce_gtk}" "${_dsks_sce_icon}" "${_dsks_sce_valid}" "${_dsks_sce_size}" "${_dsks_sce_dark}"

	if [ -n "${DISPLAY:-}" ]; then
		if command -v xrdb > "/dev/null" 2>&1; then
			printf 'Xcursor.theme: %s\nXcursor.size: %s\nXcursor.theme_core: true\nXTerm*cursorBlink: always\nXTerm*cursorOnTime: 600\nXTerm*cursorOffTime: 600\n' "${_dsks_sce_valid}" "${_dsks_sce_size}" | command xrdb -merge - > "/dev/null" 2>&1 || true
		fi
		if command -v xsetroot > "/dev/null" 2>&1; then
			command xsetroot -cursor_name left_ptr > "/dev/null" 2>&1 || true
		fi
	fi
	if command -v gsettings > "/dev/null" 2>&1; then
		case "${_dsks_sce_de}" in
			gnome|budgie|pantheon|mate|cinnamon|xfce|lxde)
				command gsettings set org.gnome.desktop.interface cursor-theme "${_dsks_sce_valid}" > "/dev/null" 2>&1 || true
				command gsettings set org.gnome.desktop.interface cursor-size "${_dsks_sce_size}" > "/dev/null" 2>&1 || true
				command gsettings set org.gnome.desktop.interface cursor-blink true > "/dev/null" 2>&1 || true
				command gsettings set org.gnome.desktop.interface cursor-blink-time 1200 > "/dev/null" 2>&1 || true
				command gsettings set org.gnome.desktop.interface icon-theme "${_dsks_sce_icon}" > "/dev/null" 2>&1 || true
				;;
		esac
	fi
	unset _dsks_sce_flavor _dsks_sce_scheme _dsks_sce_xdg_icons _dsks_sce_theme _dsks_sce_size \
		_dsks_sce_valid _dsks_sce_c _dsks_sce_icon _dsks_sce_def_dir _dsks_sce_idx \
		_dsks_sce_de _dsks_sce_gtk _dsks_sce_dark
}

_prepare_openbox_cursor_overlay() {
	_dsks_pco_theme="${1:-}"
	_dsks_pco_dir="${2:-}"
	if [ -z "${_dsks_pco_theme}" ] || [ -z "${_dsks_pco_dir}" ]; then
		unset _dsks_pco_theme _dsks_pco_dir
		return 0
	fi
	_dsks_pco_real="$(_dsks_find_cursor_dir "${_dsks_pco_theme}" || true)"
	if [ -z "${_dsks_pco_real}" ]; then
		unset _dsks_pco_theme _dsks_pco_dir _dsks_pco_real
		return 0
	fi
	if [ -e "${_dsks_pco_real}/size_ver" ] && [ -e "${_dsks_pco_real}/size_hor" ] && \
		[ -e "${_dsks_pco_real}/size_fdiag" ] && [ -e "${_dsks_pco_real}/size_bdiag" ]; then
		_dsks_pco_dst="${_dsks_pco_dir}/${_dsks_pco_theme}/cursors"
		if command mkdir -p "${_dsks_pco_dst}" 2> "/dev/null"; then
			for _dsks_pco_name in top_side bottom_side; do
				command ln -sf "${_dsks_pco_real}/size_ver" "${_dsks_pco_dst}/${_dsks_pco_name}" 2> "/dev/null" || true
			done
			for _dsks_pco_name in left_side right_side; do
				command ln -sf "${_dsks_pco_real}/size_hor" "${_dsks_pco_dst}/${_dsks_pco_name}" 2> "/dev/null" || true
			done
			for _dsks_pco_name in top_left_corner bottom_right_corner bd_double_arrow; do
				command ln -sf "${_dsks_pco_real}/size_fdiag" "${_dsks_pco_dst}/${_dsks_pco_name}" 2> "/dev/null" || true
			done
			for _dsks_pco_name in top_right_corner bottom_left_corner fd_double_arrow; do
				command ln -sf "${_dsks_pco_real}/size_bdiag" "${_dsks_pco_dst}/${_dsks_pco_name}" 2> "/dev/null" || true
			done
			printf '%s\n' "${_dsks_pco_dir}"
		fi
		unset _dsks_pco_dst _dsks_pco_name
	fi
	unset _dsks_pco_theme _dsks_pco_dir _dsks_pco_real
}

_set_ini_key() {
	_dsks_ini_file="$1"
	_dsks_ini_key="$2"
	_dsks_ini_val="$3"
	if [ -f "${_dsks_ini_file}" ]; then
		_dsks_ini_dir="$(command dirname "${_dsks_ini_file}" 2> "/dev/null" || printf '.')"
		_dsks_ini_tmp="$(command mktemp "${_dsks_ini_dir}/.ini-tmp-XXXXXX" 2> "/dev/null" || printf '%s.1' "${_dsks_ini_file}")"
		if _DSKS_INI_K="${_dsks_ini_key}" _DSKS_INI_V="${_dsks_ini_val}" command awk '
			BEGIN { k = ENVIRON["_DSKS_INI_K"]; v = ENVIRON["_DSKS_INI_V"]; pref = k "="; plen = length(pref); done = 0 }
			substr($0, 1, plen) == pref {
				if (!done) { print pref v; done = 1 }
				next
			}
			{ print }
			END { if (!done) print pref v }
		' "${_dsks_ini_file}" >| "${_dsks_ini_tmp}" 2> "/dev/null"; then
			command mv -f "${_dsks_ini_tmp}" "${_dsks_ini_file}" 2> "/dev/null" || command rm -f "${_dsks_ini_tmp}" 2> "/dev/null" || true
		else
			command rm -f "${_dsks_ini_tmp}" 2> "/dev/null" || true
		fi
		unset _dsks_ini_dir _dsks_ini_tmp
	else
		printf '%s=%s\n' "${_dsks_ini_key}" "${_dsks_ini_val}" >> "${_dsks_ini_file}" 2> "/dev/null" || true
	fi
	unset _dsks_ini_file _dsks_ini_key _dsks_ini_val
}

_sync_gtk_settings_ini() {
	_dsks_sgs_de="${1:-gnome}"
	_dsks_sgs_gtk="${2:-adw-gtk3-dark}"
	_dsks_sgs_icon="${3:-Adwaita}"
	_dsks_sgs_cur="${4:-Adwaita}"
	_dsks_sgs_size="${5:-24}"
	_dsks_sgs_dark="${6:-1}"
	_dsks_sgs_cfg="${XDG_CONFIG_HOME:-${HOME}/.config}"
	_dsks_sgs_data="${XDG_DATA_HOME:-${HOME}/.local/share}"

	for _dsks_sgs_ver in gtk-3.0 gtk-4.0; do
		_dsks_sgs_rdir="${_dsks_sgs_data}/profile/runtime/${_dsks_sgs_ver}"
		command mkdir -p "${_dsks_sgs_rdir}" 2> "/dev/null" || true
		_dsks_sgs_rfile="${_dsks_sgs_rdir}/settings-${_dsks_sgs_de}.ini"
		_dsks_sgs_tmp="$(command mktemp "${_dsks_sgs_rdir}/.settings-tmp-XXXXXX" 2> "/dev/null" || printf '%s.tmp.%s' "${_dsks_sgs_rfile}" "$$")"
		if [ -f "${_dsks_sgs_rfile}" ]; then
			command cat "${_dsks_sgs_rfile}" >| "${_dsks_sgs_tmp}" 2> "/dev/null" || true
		else
			printf '[Settings]\n' >| "${_dsks_sgs_tmp}" 2> "/dev/null" || true
		fi

		_set_ini_key "${_dsks_sgs_tmp}" "gtk-cursor-theme-name" "${_dsks_sgs_cur}"
		_set_ini_key "${_dsks_sgs_tmp}" "gtk-cursor-theme-size" "${_dsks_sgs_size}"
		_set_ini_key "${_dsks_sgs_tmp}" "gtk-cursor-blink" "true"
		_set_ini_key "${_dsks_sgs_tmp}" "gtk-cursor-blink-time" "1200"
		_set_ini_key "${_dsks_sgs_tmp}" "gtk-icon-theme-name" "${_dsks_sgs_icon}"
		_set_ini_key "${_dsks_sgs_tmp}" "gtk-theme-name" "${_dsks_sgs_gtk}"
		_set_ini_key "${_dsks_sgs_tmp}" "gtk-application-prefer-dark-theme" "${_dsks_sgs_dark}"

		command mv -f "${_dsks_sgs_tmp}" "${_dsks_sgs_rfile}" 2> "/dev/null" || true
		command rm -f "${_dsks_sgs_tmp}" "${_dsks_sgs_tmp}.1" 2> "/dev/null" || true

		_dsks_sgs_link="${_dsks_sgs_cfg}/${_dsks_sgs_ver}/settings.ini"
		command mkdir -p "${_dsks_sgs_cfg}/${_dsks_sgs_ver}" 2> "/dev/null" || true
		command rm -f "${_dsks_sgs_link}" 2> "/dev/null" || true
		command ln -s "${_dsks_sgs_rfile}" "${_dsks_sgs_link}" 2> "/dev/null" || command cp -f "${_dsks_sgs_rfile}" "${_dsks_sgs_link}" 2> "/dev/null" || true
	done
	unset _dsks_sgs_de _dsks_sgs_gtk _dsks_sgs_icon _dsks_sgs_cur _dsks_sgs_size _dsks_sgs_dark \
		_dsks_sgs_cfg _dsks_sgs_data _dsks_sgs_ver _dsks_sgs_rdir _dsks_sgs_rfile _dsks_sgs_tmp _dsks_sgs_link
}

if ! command -v _propagate_session_theme_env > "/dev/null" 2>&1; then
	if [ -n "${SHELL_REPO_DIR:-}" ] && [ -f "${SHELL_REPO_DIR}/library/desktop/theme.sh" ]; then
		# shellcheck disable=SC1091
		. "${SHELL_REPO_DIR}/library/desktop/theme.sh"
	fi
fi

### --------------------------------
### WAYLAND & X11 SESSION ENV
### --------------------------------
_apply_common_theme_exports() {
	_dsks_acte_flavor="$1"
	_dsks_acte_scheme="$2"
	_dsks_acte_full="${3:-0}"
	export _RESOLVED_THEME_FLAVOR="${_dsks_acte_flavor}"
	export _RESOLVED_COLOR_SCHEME="${_dsks_acte_scheme}"
	export SAL_USE_VCLPLUGIN="gtk3"

	_dsks_acte_gtk=""
	if command -v _resolve_gtk_theme > "/dev/null" 2>&1; then
		_dsks_acte_gtk="$(_resolve_gtk_theme "${_dsks_acte_flavor}" "${_dsks_acte_scheme}" 2> "/dev/null" || true)"
	fi
	if [ -z "${_dsks_acte_gtk}" ]; then
		if [ "${_dsks_acte_flavor}" = "kde" ] || [ "${_dsks_acte_flavor}" = "lxqt" ]; then
			[ "${_dsks_acte_scheme}" = "light" ] && _dsks_acte_gtk="Breeze" || _dsks_acte_gtk="Breeze-Dark"
		else
			[ "${_dsks_acte_scheme}" = "light" ] && _dsks_acte_gtk="adw-gtk3" || _dsks_acte_gtk="adw-gtk3-dark"
		fi
	fi

	_dsks_acte_icon="Adwaita"
	if command -v _resolve_icon_theme > "/dev/null" 2>&1; then
		_dsks_acte_icon="$(_resolve_icon_theme "${_dsks_acte_flavor}" "${_dsks_acte_scheme}" 2> "/dev/null" || printf 'Adwaita')"
	fi
	export _RESOLVED_ICON_THEME="${_dsks_acte_icon}"

	if [ "${_dsks_acte_full}" -eq 1 ]; then
		unset GTK_THEME GTK_APPLICATION_PREFER_DARK_THEME ADW_DEBUG_COLOR_SCHEME QT_STYLE_OVERRIDE 2> "/dev/null" || true
	else
		export GTK_THEME="${_dsks_acte_gtk}"
		if [ "${_dsks_acte_scheme}" = "light" ]; then
			export GTK_APPLICATION_PREFER_DARK_THEME=0 ADW_DEBUG_COLOR_SCHEME="default"
		else
			export GTK_APPLICATION_PREFER_DARK_THEME=1 ADW_DEBUG_COLOR_SCHEME="prefer-dark"
		fi
	fi

	case "${_dsks_acte_flavor}" in
		kde|plasma)
			export XDG_CURRENT_DESKTOP="KDE" DESKTOP_SESSION="${DESKTOP_SESSION:-kde}" QT_QPA_PLATFORMTHEME="kde"
			if [ "${_dsks_acte_full}" -eq 0 ]; then
				export QT_STYLE_OVERRIDE="Breeze"
			fi
			;;
		lxqt)
			export XDG_CURRENT_DESKTOP="LXQt" DESKTOP_SESSION="${DESKTOP_SESSION:-lxqt}" QT_QPA_PLATFORMTHEME="lxqt"
			[ "${_dsks_acte_full}" -eq 0 ] && export QT_STYLE_OVERRIDE="Breeze"
			;;
		cosmic)
			export XDG_CURRENT_DESKTOP="COSMIC" DESKTOP_SESSION="${DESKTOP_SESSION:-cosmic}" QT_QPA_PLATFORMTHEME="cosmic"
			;;
		budgie)
			export XDG_CURRENT_DESKTOP="Budgie:GNOME" DESKTOP_SESSION="${DESKTOP_SESSION:-budgie}" QT_QPA_PLATFORMTHEME="qt6ct"
			;;
		pantheon)
			export XDG_CURRENT_DESKTOP="Pantheon" DESKTOP_SESSION="${DESKTOP_SESSION:-pantheon}" QT_QPA_PLATFORMTHEME="qt6ct"
			;;
		deepin)
			export XDG_CURRENT_DESKTOP="DDE" DESKTOP_SESSION="${DESKTOP_SESSION:-deepin}" QT_QPA_PLATFORMTHEME="deepin"
			;;
		*)
			case "${_dsks_acte_flavor}" in
				cinnamon) export XDG_CURRENT_DESKTOP="X-Cinnamon" DESKTOP_SESSION="${DESKTOP_SESSION:-cinnamon}" ;;
				mate)     export XDG_CURRENT_DESKTOP="MATE" DESKTOP_SESSION="${DESKTOP_SESSION:-mate}" ;;
				xfce)     export XDG_CURRENT_DESKTOP="XFCE" DESKTOP_SESSION="${DESKTOP_SESSION:-xfce}" ;;
				lxde)     export XDG_CURRENT_DESKTOP="LXDE" DESKTOP_SESSION="${DESKTOP_SESSION:-lxde}" ;;
				*)        export XDG_CURRENT_DESKTOP="GNOME" DESKTOP_SESSION="${DESKTOP_SESSION:-gnome}" ;;
			esac
			unset QT_STYLE_OVERRIDE 2> "/dev/null" || true
			if [ -f "${XDG_CONFIG_HOME:-${HOME}/.config}/qt6ct/qt6ct.conf" ] || [ -f "${HOME}/.config/qt6ct/qt6ct.conf" ] || command -v qt6ct > "/dev/null" 2>&1; then
				export QT_QPA_PLATFORMTHEME="qt6ct"
			elif [ "${XDG_CURRENT_DESKTOP}" = "GNOME" ]; then
				export QT_QPA_PLATFORMTHEME="gnome"
			else
				export QT_QPA_PLATFORMTHEME="${QT_QPA_PLATFORMTHEME:-qt6ct}"
			fi
			;;
	esac
	export DESKTOP_SESSION="${DESKTOP_SESSION:-gnome}"
	unset _dsks_acte_flavor _dsks_acte_scheme _dsks_acte_full _dsks_acte_gtk _dsks_acte_icon
}

_wayland_session_env() {
	_dsks_wse_target="${1:-}"
	_dsks_wse_full="${2:-0}"
	if [ -z "${XDG_RUNTIME_DIR:-}" ]; then
		_dsks_wse_uid="$(command id -u 2> "/dev/null" || printf '1000')"
		export XDG_RUNTIME_DIR="/tmp/runtime-${_dsks_wse_uid}"
		unset _dsks_wse_uid
	fi
	if [ ! -d "${XDG_RUNTIME_DIR}" ]; then
		command mkdir -p -m 0700 "${XDG_RUNTIME_DIR}" 2> "/dev/null" || true
	fi

	unset DISPLAY XAUTHORITY 2> "/dev/null" || true
	export XDG_SESSION_TYPE="wayland"
	export XKB_DEFAULT_LAYOUT="br" XKB_DEFAULT_MODEL="abnt2" XKB_DEFAULT_OPTIONS="numpad:mac"
	export WLR_KEYBOARD_REPEAT_DELAY=200 WLR_KEYBOARD_REPEAT_RATE=50
	export GDK_BACKEND="wayland,x11" CLUTTER_BACKEND="wayland" SDL_VIDEODRIVER="wayland"
	export MOZ_ENABLE_WAYLAND=1 GTK_USE_PORTAL=1 ELECTRON_OZONE_PLATFORM_HINT="auto"
	export QT_QPA_PLATFORM="wayland;xcb"

	_dsks_wse_flavor="gnome"
	if command -v _detect_desktop_theme > "/dev/null" 2>&1; then
		_dsks_wse_flavor="$(_detect_desktop_theme "${_dsks_wse_target}" 2> "/dev/null" || printf 'gnome')"
	elif [ -n "${_dsks_wse_target}" ]; then
		_dsks_wse_flavor="${_dsks_wse_target}"
	fi
	_dsks_wse_scheme="dark"
	if command -v _detect_color_scheme > "/dev/null" 2>&1; then
		_dsks_wse_scheme="$(_detect_color_scheme "${_dsks_wse_flavor}" 2> "/dev/null" || printf 'dark')"
	fi

	_apply_common_theme_exports "${_dsks_wse_flavor}" "${_dsks_wse_scheme}" "${_dsks_wse_full}"
	_setup_cursor_env "${_dsks_wse_flavor}" "${_dsks_wse_scheme}"
	if command -v _propagate_session_theme_env > "/dev/null" 2>&1; then
		_propagate_session_theme_env "${_dsks_wse_flavor}"
	fi
	_enable_numlock_console
	unset _dsks_wse_target _dsks_wse_full _dsks_wse_flavor _dsks_wse_scheme
}

_x11_session_env() {
	_dsks_xse_target="${1:-}"
	_dsks_xse_full="${2:-0}"
	unset WAYLAND_DISPLAY 2> "/dev/null" || true
	export XDG_SESSION_TYPE="x11" GDK_BACKEND="x11" QT_QPA_PLATFORM="xcb" SDL_VIDEODRIVER="x11" CLUTTER_BACKEND="x11"
	export XORG_RUN_AS_USER_OK=1 XKB_DEFAULT_LAYOUT="br" XKB_DEFAULT_MODEL="abnt2" XKB_DEFAULT_OPTIONS="numpad:mac"
	export vblank_mode=3 __GL_SYNC_TO_VBLANK=1

	_dsks_xse_flavor="gnome"
	if command -v _detect_desktop_theme > "/dev/null" 2>&1; then
		_dsks_xse_flavor="$(_detect_desktop_theme "${_dsks_xse_target}" 2> "/dev/null" || printf 'gnome')"
	elif [ -n "${_dsks_xse_target}" ]; then
		_dsks_xse_flavor="${_dsks_xse_target}"
	fi
	_dsks_xse_scheme="dark"
	if command -v _detect_color_scheme > "/dev/null" 2>&1; then
		_dsks_xse_scheme="$(_detect_color_scheme "${_dsks_xse_flavor}" 2> "/dev/null" || printf 'dark')"
	fi

	_apply_common_theme_exports "${_dsks_xse_flavor}" "${_dsks_xse_scheme}" "${_dsks_xse_full}"

	_dsks_xse_dst="${HOME}/.Xresources"
	_dsks_xse_src=""
	_dsks_xse_xdg="${XDG_DATA_HOME:-${HOME}/.local/share}/profile/terminals/xterm/Xresources"
	_dsks_xse_prof="${PROFILE_DIR:-${PROFILE_REPO_DIR:-}}/terminals/xterm/Xresources"
	if [ -f "${_dsks_xse_xdg}" ]; then
		_dsks_xse_src="${_dsks_xse_xdg}"
	elif [ -f "${HOME}/.local/share/profile/terminals/xterm/Xresources" ]; then
		_dsks_xse_src="${HOME}/.local/share/profile/terminals/xterm/Xresources"
	elif [ -n "${PROFILE_DIR:-${PROFILE_REPO_DIR:-}}" ] && [ -f "${_dsks_xse_prof}" ]; then
		_dsks_xse_src="${_dsks_xse_prof}"
	fi
	if [ -n "${_dsks_xse_src}" ]; then
		if [ ! -f "${_dsks_xse_dst}" ] || ! command cmp -s "${_dsks_xse_src}" "${_dsks_xse_dst}" 2> "/dev/null"; then
			command cp -f "${_dsks_xse_src}" "${_dsks_xse_dst}" 2> "/dev/null" || true
		fi
	fi

	_setup_cursor_env "${_dsks_xse_flavor}" "${_dsks_xse_scheme}"
	if command -v _propagate_session_theme_env > "/dev/null" 2>&1; then
		_propagate_session_theme_env "${_dsks_xse_flavor}"
	fi
	_enable_numlock_console
	unset _dsks_xse_target _dsks_xse_full _dsks_xse_flavor _dsks_xse_scheme \
		_dsks_xse_dst _dsks_xse_src _dsks_xse_xdg _dsks_xse_prof
}

_freebsd_vt_bounce() {
	if [ "$(_dsks_get_os)" = "freebsd" ]; then
		_dsks_fvb_tty="$(command tty 2> "/dev/null" || true)"
		case "${_dsks_fvb_tty}" in
			/dev/ttyv[0-9a-fA-F]*)
				_dsks_fvb_hex="$(printf '%s\n' "${_dsks_fvb_tty}" | command sed -n 's#.*/ttyv\([0-9a-fA-F]\{1,2\}\)$#\1#p')"
				if [ -n "${_dsks_fvb_hex}" ]; then
					_dsks_fvb_idx=$(( 0x${_dsks_fvb_hex} + 1 ))
					_dsks_fvb_target=1
					[ "${_dsks_fvb_idx}" -eq 1 ] && _dsks_fvb_target=2
					command vidcontrol -s "${_dsks_fvb_target}" < "${_dsks_fvb_tty}" > "/dev/null" 2>&1 || true
					command vidcontrol -s "${_dsks_fvb_idx}" < "${_dsks_fvb_tty}" > "/dev/null" 2>&1 || command awk 'BEGIN { printf "%cc", 27 }'
				fi
				unset _dsks_fvb_hex _dsks_fvb_idx _dsks_fvb_target
				;;
		esac
		unset _dsks_fvb_tty
	fi
}

_dsks_check_desktop_file_kind() {
	_dsks_cdf_path="$1"
	_dsks_cdf_base="$2"
	[ -f "${_dsks_cdf_path}" ] || return 0
	if _DSKS_CDF_BASE="${_dsks_cdf_base}" command awk '
		BEGIN { found = 0 }
		/^Exec=/ {
			line = substr($0, 6)
			sub(/[[:space:]].*$/, "", line)
			n = split(line, parts, "/")
			if (n > 0 && parts[n] == ENVIRON["_DSKS_CDF_BASE"]) {
				found = 1
				exit 0
			}
		}
		END { exit(found ? 0 : 1) }
	' "${_dsks_cdf_path}" 2> "/dev/null"; then
		if command grep -q "^Terminal=true" "${_dsks_cdf_path}" 2> "/dev/null"; then
			printf 'term\n'
		elif command grep -q "^Type=Application" "${_dsks_cdf_path}" 2> "/dev/null"; then
			printf 'gui\n'
		fi
	fi
}

_dsks_scan_desktop_dir() {
	_dsks_sdd_dir="$1"
	_dsks_sdd_base="$2"
	command ls -A "${_dsks_sdd_dir}" 2> "/dev/null" | while IFS= read -r _dsks_sdd_fn; do
		case "${_dsks_sdd_fn}" in
			*".${_dsks_sdd_base}.desktop")
				_dsks_sdd_hit="$(_dsks_check_desktop_file_kind "${_dsks_sdd_dir}/${_dsks_sdd_fn}" "${_dsks_sdd_base}")"
				if [ -n "${_dsks_sdd_hit}" ]; then
					printf '%s\n' "${_dsks_sdd_hit}"
					break
				fi
				;;
		esac
	done
	unset _dsks_sdd_dir _dsks_sdd_base _dsks_sdd_fn _dsks_sdd_hit
}

_is_terminal_app() {
	_dsks_ita_target="${1:-}"
	if [ -z "${_dsks_ita_target}" ]; then
		unset _dsks_ita_target
		return 0
	fi

	_dsks_ita_base="${_dsks_ita_target##*/}"
	case "${_dsks_ita_base}" in
		code*|vscode*|codium*|firefox*|chrome*|chromium*|google-chrome*|brave*|microsoft-edge*|vivaldi*|opera*|librewolf*|zen*|epiphany*|falkon*|qutebrowser*|electron*|emacs*|gimp*|inkscape*|blender*|libreoffice*|soffice*|onlyoffice*|desktopeditors*|vlc*|mpv*|celluloid*|wireshark*|kate*|geany*|zed*|antigravity*|kdeconnect*|thunderbird*|telegram*|discord*|vesktop*|slack*|spotify*|steam*|obs*|zathura*|evince*|papers*|okular*|pcmanfm*|thunar*|dolphin*|nautilus*|nemo*|caja*|pavucontrol*|pwvucontrol*|wezterm*|alacritty*|kitty*|foot*|xterm*|konsole*)
			unset _dsks_ita_target _dsks_ita_base
			return 1
			;;
	esac

	_dsks_ita_bin=""
	if [ -f "${_dsks_ita_target}" ] && [ -x "${_dsks_ita_target}" ]; then
		_dsks_ita_bin="${_dsks_ita_target}"
	else
		_dsks_ita_bin="$(command -v "${_dsks_ita_base}" 2> "/dev/null" || true)"
	fi
	if [ -z "${_dsks_ita_bin}" ]; then
		unset _dsks_ita_target _dsks_ita_base _dsks_ita_bin
		return 0
	fi

	for _dsks_ita_dir in /usr/share/applications /usr/local/share/applications "${XDG_DATA_HOME:-${HOME}/.local/share}/applications" /var/lib/flatpak/exports/share/applications; do
		[ -d "${_dsks_ita_dir}" ] || continue
		_dsks_ita_kind="$(_dsks_check_desktop_file_kind "${_dsks_ita_dir}/${_dsks_ita_base}.desktop" "${_dsks_ita_base}")"
		if [ -z "${_dsks_ita_kind}" ]; then
			_dsks_ita_kind="$(_dsks_scan_desktop_dir "${_dsks_ita_dir}" "${_dsks_ita_base}")"
		fi
		case "${_dsks_ita_kind}" in
			term)
				unset _dsks_ita_target _dsks_ita_base _dsks_ita_bin _dsks_ita_dir _dsks_ita_kind _dsks_cdf_path _dsks_cdf_base
				return 0
				;;
			gui)
				unset _dsks_ita_target _dsks_ita_base _dsks_ita_bin _dsks_ita_dir _dsks_ita_kind _dsks_cdf_path _dsks_cdf_base
				return 1
				;;
		esac
	done

	if command -v realpath > "/dev/null" 2>&1; then
		_dsks_ita_bin="$(command realpath "${_dsks_ita_bin}" 2> "/dev/null" || printf '%s' "${_dsks_ita_bin}")"
	elif command -v readlink > "/dev/null" 2>&1; then
		_dsks_ita_bin="$(command readlink -f "${_dsks_ita_bin}" 2> "/dev/null" || printf '%s' "${_dsks_ita_bin}")"
	fi

	if [ -f "${_dsks_ita_bin}" ] && command -v readelf > "/dev/null" 2>&1; then
		_dsks_ita_libs="$(command readelf -d "${_dsks_ita_bin}" 2> "/dev/null" | command grep "(NEEDED)" | command sed -n 's/.*\[\(lib[^]]*\)\].*/\1/p' || true)"
		if [ -n "${_dsks_ita_libs}" ]; then
			if printf '%s\n' "${_dsks_ita_libs}" | command grep -qiE "libwayland-client|libX11|libxcb|libgtk|libgdk|libQt|libfltk|libwx|libFOX|libglfw|libSDL|libraylib|libsfml|liballegro|libGL\.|libEGL\.|libGLES|libvulkan" > "/dev/null" 2>&1; then
				unset _dsks_ita_target _dsks_ita_base _dsks_ita_bin _dsks_ita_dir _dsks_ita_kind _dsks_ita_libs _dsks_cdf_path _dsks_cdf_base
				return 1
			fi
			unset _dsks_ita_target _dsks_ita_base _dsks_ita_bin _dsks_ita_dir _dsks_ita_kind _dsks_ita_libs _dsks_cdf_path _dsks_cdf_base
			return 0
		fi
	fi

	if [ -f "${_dsks_ita_bin}" ]; then
		case "$(command head -n 1 "${_dsks_ita_bin}" 2> "/dev/null" || true)" in
			"#!"*sh*)
				if command grep -qiE "(chrome|chromium|firefox|code|electron|gtk|qt|x11|wayland)" "${_dsks_ita_bin}" 2> "/dev/null"; then
					unset _dsks_ita_target _dsks_ita_base _dsks_ita_bin _dsks_ita_dir _dsks_ita_kind _dsks_ita_libs _dsks_cdf_path _dsks_cdf_base
					return 1
				fi
				;;
			"#!"*python*|"#!"*node*|"#!"*ruby*|"#!"*perl*)
				if command grep -q -E "(tkinter|PyQt|PySide|gi\.repository\.Gtk|pygame|wx)" "${_dsks_ita_bin}" 2> "/dev/null"; then
					unset _dsks_ita_target _dsks_ita_base _dsks_ita_bin _dsks_ita_dir _dsks_ita_kind _dsks_ita_libs _dsks_cdf_path _dsks_cdf_base
					return 1
				fi
				;;
		esac
	fi
	unset _dsks_ita_target _dsks_ita_base _dsks_ita_bin _dsks_ita_dir _dsks_ita_kind _dsks_ita_libs _dsks_cdf_path _dsks_cdf_base
	return 0
}

### --------------------------------
### SESSION COMMAND QUOTING
### --------------------------------
_session_quote_args() {
	_dsks_sqa_line=""
	for _dsks_sqa_arg in "$@"; do
		_dsks_sqa_line="${_dsks_sqa_line} $(_dsks_sh_quote "${_dsks_sqa_arg}")"
	done
	printf '%s\n' "${_dsks_sqa_line# }"
	unset _dsks_sqa_line _dsks_sqa_arg
}

_session_cmd_file() {
	_dsks_scf_dir="${XDG_RUNTIME_DIR:-/tmp}"
	_dsks_scf_file="$(
		umask 0077
		command mktemp "${_dsks_scf_dir}/session-cmd-XXXXXX" 2> "/dev/null" || {
			_dsks_scf_fb="${_dsks_scf_dir}/session-cmd-$$.sh"
			: >| "${_dsks_scf_fb}"
			printf '%s\n' "${_dsks_scf_fb}"
		}
	)"
	_dsks_scf_quoted="$(_session_quote_args "$@")"
	printf '#!/usr/bin/env sh\nrm -f "$0"\nexec %s\n' "${_dsks_scf_quoted}" >| "${_dsks_scf_file}"
	command chmod 0700 "${_dsks_scf_file}"
	printf '%s\n' "${_dsks_scf_file}"
	unset _dsks_scf_dir _dsks_scf_file _dsks_scf_quoted
}

### --------------------------------
### PREFLIGHT & XORG DIAGNOSTICS
### --------------------------------
_has_exec_bin() {
	_dsks_heb_bin="${1:-}"
	if [ -z "${_dsks_heb_bin}" ]; then
		unset _dsks_heb_bin
		return 1
	fi
	case "${_dsks_heb_bin}" in
		*/*)
			if [ -x "${_dsks_heb_bin}" ] && [ ! -d "${_dsks_heb_bin}" ]; then
				unset _dsks_heb_bin
				return 0
			fi
			unset _dsks_heb_bin
			return 1
			;;
	esac
	_dsks_heb_rest="${PATH:-}"
	if [ -z "${_dsks_heb_rest}" ]; then
		unset _dsks_heb_bin _dsks_heb_rest
		return 1
	fi
	while :; do
		_dsks_heb_dir="${_dsks_heb_rest%%:*}"
		[ -n "${_dsks_heb_dir}" ] || _dsks_heb_dir="."
		if [ -x "${_dsks_heb_dir}/${_dsks_heb_bin}" ] && [ ! -d "${_dsks_heb_dir}/${_dsks_heb_bin}" ]; then
			unset _dsks_heb_bin _dsks_heb_rest _dsks_heb_dir
			return 0
		fi
		case "${_dsks_heb_rest}" in
			*:*) _dsks_heb_rest="${_dsks_heb_rest#*:}" ;;
			*)   break ;;
		esac
	done
	unset _dsks_heb_bin _dsks_heb_rest _dsks_heb_dir
	return 1
}

_dsks_scan_drm_dir() {
	command ls -A "/dev/dri" 2> "/dev/null" | while IFS= read -r _dsks_sdr_e; do
		case "${_dsks_sdr_e}" in
			card*)
				if [ -c "/dev/dri/${_dsks_sdr_e}" ]; then
					printf '1\n'
					break
				fi
				;;
		esac
	done
	unset _dsks_sdr_e
}

_has_drm_card() {
	[ -d "/dev/dri" ] || return 1
	_dsks_hdc_hit="$(_dsks_scan_drm_dir)"
	if [ "${_dsks_hdc_hit}" = "1" ]; then
		unset _dsks_hdc_hit
		return 0
	fi
	unset _dsks_hdc_hit
	return 1
}

_is_full_de_cmd() {
	_dsks_ifd_cmd="${1##*/}"
	case "${_dsks_ifd_cmd}" in
		startplasma-wayland|plasma-wayland-session|startplasma-x11|startkde|gnome-session|gnome-shell|startxfce4|xfce4-session|mate-session|cinnamon-session|cinnamon-session-wayland|startlxqt|lxqt-wayland-session|startlxqt-wayland|lxqt-session|startlxde|lxsession|budgie-desktop|pantheon-session|startdde|dde-session|cosmic-session|start-cosmic)
			unset _dsks_ifd_cmd
			return 0
			;;
	esac
	unset _dsks_ifd_cmd
	return 1
}

_preflight_wayland() {
	_dsks_pfw_bin="${1:-}"
	if ! _has_exec_bin "${_dsks_pfw_bin}"; then
		unset _dsks_pfw_bin
		return 127
	fi
	unset _dsks_pfw_bin
	if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -z "${DISPLAY:-}" ] && [ -z "${WLR_BACKENDS:-}" ] && [ "${SHELL_ALLOW_NO_DRM:-0}" != "1" ]; then
		case "$(_dsks_get_os)" in
			linux|freebsd)
				_has_drm_card || return 127
				;;
		esac
	fi
	if [ "${_WAYLAND_REQUIRE_XWAYLAND:-0}" = "1" ] && [ -z "${DISPLAY:-}" ]; then
		_has_exec_bin "Xwayland" || return 127
	fi
	return 0
}

_x11_driver_preflight() {
	_dsks_xdp_log="${1:-}"
	if [ "$(_dsks_get_os)" != "freebsd" ]; then
		unset _dsks_xdp_log
		return 0
	fi
	if _has_drm_card; then
		unset _dsks_xdp_log
		return 0
	fi
	if [ -n "${_dsks_xdp_log}" ]; then
		printf 'WARNING: /dev/dri/card* ausente: Xorg usará fallback scfb (verifique kld_list i915kms/amdgpu).\n' >> "${_dsks_xdp_log}" 2> "/dev/null" || true
	fi
	unset _dsks_xdp_log
}

### --------------------------------
### GRAPHICAL SESSION LAUNCHERS
### --------------------------------
_dsks_run_with_dbus() {
	if command -v dbus-run-session > "/dev/null" 2>&1; then
		dbus-run-session -- "$@"
	elif command -v dbus-launch > "/dev/null" 2>&1; then
		dbus-launch --exit-with-session "$@"
	else
		"$@"
	fi
}

_exec_wayland() {
	_dsks_ew_bin="${1:-}"
	if ! _preflight_wayland "${_dsks_ew_bin}"; then
		if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
			if ! _has_exec_bin "${_dsks_ew_bin}"; then
				_dsks_err "Compositor Wayland '${_dsks_ew_bin}' não está instalado."
			elif [ "${_WAYLAND_REQUIRE_XWAYLAND:-0}" = "1" ] && [ -z "${DISPLAY:-}" ] && ! _has_exec_bin "Xwayland"; then
				_dsks_err "Xwayland não encontrado para sessão Wayland '${_dsks_ew_bin}'."
			else
				_dsks_err "Nenhum dispositivo DRM (/dev/dri/card*) disponível para iniciar '${_dsks_ew_bin}'."
			fi
		fi
		unset _dsks_ew_bin
		return 127
	fi
	unset _dsks_ew_bin
	(
		unset IFS
		_dsks_ew_target="${1:-}"
		_dsks_ew_ck=""
		trap '[ -n "${_dsks_ew_ck:-}" ] && command rm -f -- "${_dsks_ew_ck}" 2> "/dev/null" || true' EXIT INT TERM
		_sanitize_graphical_env
		_dsks_ew_log_dir="$(_get_shell_log_dir)"
		_dsks_ew_log="${_dsks_ew_log_dir}/wayland-session.log"
		: >| "${_dsks_ew_log}" 2> "/dev/null" || true
		_dsks_ew_full=0

		if [ "${_SESSION_IS_FULL_DE:-0}" = "1" ] || _is_full_de_cmd "${_dsks_ew_target}"; then
			_dsks_ew_full=1
			_wayland_session_env "${_WAYLAND_FLAVOR_OVERRIDE:-}" 1
		fi

		unset DBUS_SESSION_BUS_ADDRESS SYSTEMD_EXEC_PID MANAGERPID
		export MOZ_DBUS_REMOTE=0 MOZ_NO_REMOTE=1

		if [ "${_dsks_ew_full}" -eq 1 ]; then
			unset GTK_THEME GTK_APPLICATION_PREFER_DARK_THEME ADW_DEBUG_COLOR_SCHEME QT_STYLE_OVERRIDE 2> "/dev/null" || true
		fi

		if command -v gnome-keyring-daemon > "/dev/null" 2>&1; then
			_dsks_ew_kr="$(gnome-keyring-daemon --start --components=secrets,ssh,pkcs11 2>> "${_dsks_ew_log}" || true)"
			_dsks_export_keyring_env "${_dsks_ew_kr}"
			unset _dsks_ew_kr
			if command -v dbus-update-activation-environment > "/dev/null" 2>&1; then
				dbus-update-activation-environment --systemd SSH_AUTH_SOCK DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP >> "${_dsks_ew_log}" 2>&1 || \
					dbus-update-activation-environment SSH_AUTH_SOCK DISPLAY WAYLAND_DISPLAY XDG_CURRENT_DESKTOP >> "${_dsks_ew_log}" 2>&1 || true
			fi
		fi

		_dsks_ew_ret=0
		if [ "$(_dsks_get_os)" = "freebsd" ] && command -v ck-launch-session > "/dev/null" 2>&1; then
			# shellcheck disable=SC2034
			_dsks_ew_ck="$(_session_cmd_file "$@")"
			_dsks_run_with_dbus ck-launch-session "${_dsks_ew_ck}" >> "${_dsks_ew_log}" 2>&1 || _dsks_ew_ret=$?
		else
			_dsks_run_with_dbus "$@" >> "${_dsks_ew_log}" 2>&1 || _dsks_ew_ret=$?
		fi

		_freebsd_vt_bounce > "/dev/null" 2>&1 || true
		if command -v _restore_tty_cursor > "/dev/null" 2>&1; then
			_restore_tty_cursor > "/dev/null" 2>&1 || true
		fi
		[ "${_dsks_ew_ret}" -eq 127 ] && _dsks_ew_ret=1

		if [ "${_dsks_ew_ret}" -ne 0 ]; then
			_dsks_err "Sessão Wayland encerrou com erro (código ${_dsks_ew_ret}). Log: ${_dsks_ew_log}"
			exit "${_dsks_ew_ret}"
		fi
		exit 0
	)
}

# shellcheck disable=SC2120
_resolve_vt_arg() {
	if [ -n "${1:-}" ]; then
		_dsks_rva_tty="$1"
	else
		_dsks_rva_tty="$(command tty 2> "/dev/null" || true)"
	fi
	case "${_dsks_rva_tty}" in
		/dev/ttyv[0-9a-fA-F]*|/dev/ttyC[0-9a-fA-F]*|/dev/ttyE[0-9a-fA-F]*)
			_dsks_rva_hex="$(printf '%s\n' "${_dsks_rva_tty}" | command sed -n 's#.*/tty[vCE]\([0-9a-fA-F]\{1,2\}\)$#\1#p')"
			[ -n "${_dsks_rva_hex}" ] && printf 'vt%d\n' "$(( 0x${_dsks_rva_hex} + 1 ))"
			unset _dsks_rva_hex
			;;
		/dev/tty[0-9]*)
			_dsks_rva_num="$(printf '%s\n' "${_dsks_rva_tty}" | command sed -n 's#.*/tty\([0-9]\{1,3\}\)$#\1#p')"
			[ -n "${_dsks_rva_num}" ] && printf 'vt%s\n' "${_dsks_rva_num}"
			unset _dsks_rva_num
			;;
	esac
	unset _dsks_rva_tty
}

_resolve_free_display() {
	_dsks_rfd_d=0
	while [ "${_dsks_rfd_d}" -lt 256 ]; do
		if [ ! -e "/tmp/.X${_dsks_rfd_d}-lock" ] && [ ! -S "/tmp/.X11-unix/X${_dsks_rfd_d}" ]; then
			if ! { [ -r "/proc/net/unix" ] && command grep -qE "/tmp/\.X11-unix/X${_dsks_rfd_d}([[:space:]]|$)" "/proc/net/unix" 2> "/dev/null"; }; then
				printf ':%d\n' "${_dsks_rfd_d}"
				unset _dsks_rfd_d
				return 0
			fi
		fi
		_dsks_rfd_d=$(( _dsks_rfd_d + 1 ))
	done
	printf ':0\n'
	unset _dsks_rfd_d
}

_emit_x11_root_pixmap_block() {
	_dsks_erp_bg="${1:-#181b20}"
	_dsks_erp_qbg="$(_dsks_sh_quote "${_dsks_erp_bg}")"
	_dsks_erp_dir="$(_dsks_desktop_dir 2> "/dev/null" || true)"
	printf 'if command -v xsetroot > "/dev/null" 2>&1; then\n'
	printf '\txsetroot -solid %s -cursor_name left_ptr > "/dev/null" 2>&1 || true\n' "${_dsks_erp_qbg}"
	printf 'fi\n'
	if [ -n "${_dsks_erp_dir}" ]; then
		_dsks_erp_qdir="$(_dsks_sh_quote "${_dsks_erp_dir}")"
		_dsks_erp_qpkg="$(_dsks_sh_quote "${_dsks_erp_dir}/_desktop")"
		printf 'if command -v python3 > "/dev/null" 2>&1 && [ -d %s ]; then\n' "${_dsks_erp_qpkg}"
		printf '\tenv PYTHONPATH=%s PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all python3 -B -m _desktop.x11_root %s > "/dev/null" 2>&1 || true\n' "${_dsks_erp_qdir}" "${_dsks_erp_qbg}"
		printf 'fi\n'
		unset _dsks_erp_qdir _dsks_erp_qpkg
	fi
	unset _dsks_erp_bg _dsks_erp_qbg _dsks_erp_dir
}

_write_picom_conf() {
	_dsks_wpc_cfg="$1"
	cat << 'EOF_DSKS_PICOM' >| "${_dsks_wpc_cfg}"
backend = "glx";
vsync = true;
use-damage = false;
unredir-if-possible = false;
detect-transient = true;
detect-client-opacity = true;
shadow = false;
fading = false;
frame-opacity = 1.0;
inactive-opacity = 1.0;
active-opacity = 1.0;
corner-radius = 0;
dithered-present = false;
EOF_DSKS_PICOM
	unset _dsks_wpc_cfg
}

_emit_x11_compositor_block() {
	_dsks_exc_cfg="$1"
	_dsks_exc_plog="$2"
	_dsks_exc_xlog="$3"
	cat << EOF_DSKS_COMP
if [ "\${X11_NO_COMPOSITOR:-0}" != "1" ]; then
	if command -v picom > "/dev/null" 2>&1; then
		: >| "${_dsks_exc_plog}" 2> "/dev/null" || true
		if ! { pgrep -x picom > "/dev/null" 2>&1 || pkill -0 -x picom > "/dev/null" 2>&1; }; then
			_picom_log_flag=""
			picom --help 2> "/dev/null" | grep -q -- "--log-file" && _picom_log_flag="--log-file"
			if [ -n "\${_picom_log_flag}" ]; then
				picom --config "${_dsks_exc_cfg}" -b "\${_picom_log_flag}" "${_dsks_exc_plog}" >| "${_dsks_exc_plog}" 2>&1 || \
					picom --config "${_dsks_exc_cfg}" --backend xrender -b "\${_picom_log_flag}" "${_dsks_exc_plog}" >| "${_dsks_exc_plog}" 2>&1 || true
			else
				picom --config "${_dsks_exc_cfg}" -b >| "${_dsks_exc_plog}" 2>&1 || \
					picom --config "${_dsks_exc_cfg}" --backend xrender -b >| "${_dsks_exc_plog}" 2>&1 || true
			fi
		fi
	elif command -v xcompmgr > "/dev/null" 2>&1; then
		{ pgrep -x xcompmgr > "/dev/null" 2>&1 || pkill -0 -x xcompmgr > "/dev/null" 2>&1; } || \
			xcompmgr -c -C -b >| "${_dsks_exc_xlog}" 2>&1 || true
	fi
fi
EOF_DSKS_COMP
	unset _dsks_exc_cfg _dsks_exc_plog _dsks_exc_xlog
}

_write_rofi_theme() {
	_dsks_wrt_out="$1"
	_dsks_wrt_bg="$2"
	_dsks_wrt_panel="$3"
	_dsks_wrt_fg="$4"
	_dsks_wrt_border="$5"
	_dsks_wrt_accent="$6"
	_dsks_wrt_urgent="$7"
	cat << EOF_DSKS_ROFI >| "${_dsks_wrt_out}"
@theme "default"
* {
    background: ${_dsks_wrt_bg};
    lightbg: ${_dsks_wrt_panel};
    foreground: ${_dsks_wrt_fg};
    lightfg: ${_dsks_wrt_accent};
    blue: ${_dsks_wrt_accent};
    red: ${_dsks_wrt_urgent};
    separatorcolor: ${_dsks_wrt_border};
    border-color: ${_dsks_wrt_accent};
    selected-normal-background: ${_dsks_wrt_accent};
    selected-normal-foreground: #ffffff;
    selected-active-background: ${_dsks_wrt_accent};
    selected-active-foreground: #ffffff;
    alternate-normal-background: ${_dsks_wrt_panel};
    alternate-normal-foreground: ${_dsks_wrt_fg};
}
window {
    width: 420px;
    location: northeast;
    anchor: northeast;
    x-offset: -6px;
    y-offset: 34px;
    background-color: ${_dsks_wrt_bg};
    border: 2px;
    border-color: ${_dsks_wrt_accent};
    border-radius: 6px;
    padding: 8px;
}
listview {
    lines: 12;
    columns: 1;
    fixed-height: false;
    scrollbar: true;
    border: 1px solid 0px 0px;
    border-color: ${_dsks_wrt_border};
    padding: 6px 0px 0px;
    spacing: 4px;
}
inputbar {
    background-color: ${_dsks_wrt_panel};
    text-color: ${_dsks_wrt_fg};
    padding: 6px 8px;
    margin: 0px 0px 6px 0px;
    border: 1px;
    border-color: ${_dsks_wrt_border};
    border-radius: 4px;
}
element {
    padding: 6px 8px;
    border-radius: 4px;
}
EOF_DSKS_ROFI
	unset _dsks_wrt_out _dsks_wrt_bg _dsks_wrt_panel _dsks_wrt_fg _dsks_wrt_border _dsks_wrt_accent _dsks_wrt_urgent
}

_dsks_emit_x11_theme_block() {
	if [ "$1" -eq 1 ]; then
		printf 'unset GTK_THEME GTK_APPLICATION_PREFER_DARK_THEME ADW_DEBUG_COLOR_SCHEME QT_STYLE_OVERRIDE 2> "/dev/null" || true\n'
	else
		printf 'export GTK_THEME=%s\n' "$(_dsks_sh_quote "$2")"
		printf 'export GTK_APPLICATION_PREFER_DARK_THEME=%s\n' "$3"
		printf 'export ADW_DEBUG_COLOR_SCHEME=%s\n' "$(_dsks_sh_quote "$4")"
		if [ -n "${5:-}" ]; then
			printf 'export QT_STYLE_OVERRIDE=%s\n' "$(_dsks_sh_quote "$5")"
		fi
	fi
}

_exec_x11() {
	if ! { _has_exec_bin "startx" || _has_exec_bin "xinit"; }; then
		[ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ] && _dsks_err "xinit ou startx não encontrado para sessão Xorg."
		return 127
	fi
	if ! { _has_exec_bin "Xorg" || _has_exec_bin "X"; }; then
		[ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ] && _dsks_err "Servidor Xorg não encontrado."
		return 127
	fi
	if [ "$#" -gt 0 ] && ! _has_exec_bin "$1"; then
		[ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ] && _dsks_err "Executável X11 '$1' não encontrado."
		return 127
	fi
	(
		unset IFS
		_sanitize_graphical_env
		_dsks_ex_work=""
		_dsks_ex_display=""
		_dsks_ex_xauth_added=0
		_dsks_ex_cleanup() {
			if [ -n "${_dsks_ex_work:-}" ]; then
				command rm -rf -- "${_dsks_ex_work}" 2> "/dev/null" || true
			fi
			if [ "${_dsks_ex_xauth_added:-0}" -eq 1 ] && [ -n "${_dsks_ex_display:-}" ] && command -v xauth > "/dev/null" 2>&1; then
				_dsks_ex_xauth_added=0
				command xauth -q remove "${_dsks_ex_display}" > "/dev/null" 2>&1 || true
			fi
		}
		trap '_dsks_ex_cleanup' EXIT INT TERM

		_dsks_ex_full=0
		if [ "${_X11_SESSION_IS_FULL_DE:-0}" = "1" ] || { [ "$#" -gt 0 ] && _is_full_de_cmd "$1"; }; then
			_dsks_ex_full=1
		fi

		unset DBUS_SESSION_BUS_ADDRESS SYSTEMD_EXEC_PID MANAGERPID
		export MOZ_DBUS_REMOTE=0 MOZ_NO_REMOTE=1

		_dsks_ex_display="$(_resolve_free_display)"
		_x11_session_env "${_X11_FLAVOR_OVERRIDE:-}" "${_dsks_ex_full}"
		export DISPLAY="${_dsks_ex_display}"

		_dsks_ex_log_dir="$(_get_shell_log_dir)"
		_dsks_ex_log="${_dsks_ex_log_dir}/xorg-session.log"
		command rm -f "${_dsks_ex_log}" 2> "/dev/null" || true
		: >| "${_dsks_ex_log}" 2> "/dev/null" || true
		_x11_driver_preflight "${_dsks_ex_log}"

		_dsks_ex_run="${XDG_RUNTIME_DIR:-/tmp}"
		if [ ! -d "${_dsks_ex_run}" ]; then
			command mkdir -p -m 0700 "${_dsks_ex_run}" 2> "/dev/null" || true
		fi
		_dsks_ex_work="$(umask 0077; command mktemp -d "${_dsks_ex_run}/xinit-session-XXXXXX" 2> "/dev/null" || true)"
		if [ -z "${_dsks_ex_work}" ] || [ ! -d "${_dsks_ex_work}" ]; then
			_dsks_err "Falha ao criar diretório temporário privado para sessão Xorg."
			exit 1
		fi
		command chmod 0700 "${_dsks_ex_work}" 2> "/dev/null" || true

		_dsks_ex_cmd=""
		if [ "$#" -gt 0 ]; then
			_dsks_ex_cmd="$(_session_quote_args "$@")"
		else
			for _dsks_ex_rc in "${HOME}/.xinitrc" "${HOME}/.xsession" "${HOME}/.Xclients"; do
				if [ -f "${_dsks_ex_rc}" ]; then
					_dsks_ex_cmd="$(_session_quote_args sh "${_dsks_ex_rc}")"
					break
				fi
			done
			[ -n "${_dsks_ex_cmd}" ] || _dsks_ex_cmd="'xterm'"
		fi

		_dsks_ex_flavor="${_RESOLVED_THEME_FLAVOR:-}"
		if [ -z "${_dsks_ex_flavor}" ]; then
			if command -v _detect_desktop_theme > "/dev/null" 2>&1; then
				_dsks_ex_flavor="$(_detect_desktop_theme "${_X11_FLAVOR_OVERRIDE:-}" 2> "/dev/null" || printf 'gnome')"
			else
				_dsks_ex_flavor="gnome"
			fi
		fi
		_dsks_ex_scheme="${_RESOLVED_COLOR_SCHEME:-}"
		if [ -z "${_dsks_ex_scheme}" ]; then
			if command -v _detect_color_scheme > "/dev/null" 2>&1; then
				_dsks_ex_scheme="$(_detect_color_scheme "${_dsks_ex_flavor}" 2> "/dev/null" || printf 'dark')"
			else
				_dsks_ex_scheme="dark"
			fi
		fi
		_dsks_ex_font="$(_resolve_desktop_font "${_dsks_ex_flavor}" 2> "/dev/null" || printf 'Sans')"
		_dsks_ex_cur="${XCURSOR_THEME:-Adwaita}"
		_dsks_ex_cur_sz="${XCURSOR_SIZE:-24}"
		_dsks_ex_overlay="${_X11_CURSOR_OVERLAY_DIR:-}"
		if [ -z "${_dsks_ex_overlay}" ] && [ "$#" -gt 0 ]; then
			case "${1##*/}" in
				openbox)
					_dsks_ex_overlay="$(_prepare_openbox_cursor_overlay "${_dsks_ex_cur}" "${_dsks_ex_work}/xcursor-ob")"
					;;
			esac
		fi
		_dsks_ex_cpath="${XCURSOR_PATH:-${XDG_DATA_HOME:-${HOME}/.local/share}/icons:${HOME}/.local/share/icons:${HOME}/.icons:/usr/local/share/icons:/usr/share/icons}"
		if [ -n "${_dsks_ex_overlay}" ] && [ -d "${_dsks_ex_overlay}" ]; then
			_dsks_ex_cpath="${_dsks_ex_overlay}:${_dsks_ex_cpath}"
		fi
		_dsks_ex_icon="${_RESOLVED_ICON_THEME:-Adwaita}"
		_dsks_ex_gtk="${GTK_THEME:-}"
		if [ -z "${_dsks_ex_gtk}" ] && command -v _resolve_gtk_theme > "/dev/null" 2>&1; then
			_dsks_ex_gtk="$(_resolve_gtk_theme "${_dsks_ex_flavor}" "${_dsks_ex_scheme}" 2> "/dev/null" || true)"
		fi
		if [ -z "${_dsks_ex_gtk}" ]; then
			[ "${_dsks_ex_scheme}" = "light" ] && _dsks_ex_gtk="adw-gtk3" || _dsks_ex_gtk="adw-gtk3-dark"
		fi

		_dsks_ex_dark=1
		_dsks_ex_adw="prefer-dark"
		_dsks_ex_root_bg="${BREEZE_ADWAITA_ROOT_BG:-#181b20}"
		if [ "${_dsks_ex_scheme}" = "light" ]; then
			_dsks_ex_dark=0
			_dsks_ex_adw="default"
			_dsks_ex_root_bg="#f6f5f4"
		fi

		_dsks_ex_bg_cmd="${_X11_SESSION_BG_CMD:-}"
		_dsks_ex_vt="$(_resolve_vt_arg)"
		_dsks_ex_script="${_dsks_ex_work}/xinit-session.sh"
		_dsks_ex_xset_cfg="${_dsks_ex_work}/xsettingsd.conf"
		_dsks_ex_picom_cfg="${_dsks_ex_work}/picom.conf"
		_dsks_ex_auth="${_dsks_ex_work}/serverauth"
		_dsks_ex_q_emacs="$(_dsks_sh_quote "${EMACS_OS_MODE:-}")"
		_dsks_ex_q_xcd="$(_dsks_sh_quote "${XDG_CURRENT_DESKTOP:-GNOME}")"
		_dsks_ex_q_ds="$(_dsks_sh_quote "${DESKTOP_SESSION:-gnome}")"
		_dsks_ex_q_cpath="$(_dsks_sh_quote "${_dsks_ex_cpath}")"
		_dsks_ex_q_cur="$(_dsks_sh_quote "${_dsks_ex_cur}")"
		_dsks_ex_q_cur_sz="$(_dsks_sh_quote "${_dsks_ex_cur_sz}")"
		_dsks_ex_q_xset_cfg="$(_dsks_sh_quote "${_dsks_ex_xset_cfg}")"
		_dsks_ex_q_xset_log="$(_dsks_sh_quote "${_dsks_ex_log_dir}/xsettingsd.log")"
		_dsks_ex_q_bar_log="$(_dsks_sh_quote "${_dsks_ex_log_dir}/wwm-bar.log")"

		{
			printf '#!/usr/bin/env sh\n'
			printf 'unset DBUS_SESSION_BUS_ADDRESS SYSTEMD_EXEC_PID MANAGERPID\n'
			printf 'export MOZ_DBUS_REMOTE=0 MOZ_NO_REMOTE=1\n'
			printf 'export EMACS_OS_MODE=%s\n' "${_dsks_ex_q_emacs}"
			printf 'export XDG_CURRENT_DESKTOP=%s\n' "${_dsks_ex_q_xcd}"
			printf 'export DESKTOP_SESSION=%s\n' "${_dsks_ex_q_ds}"
			printf 'export SAL_USE_VCLPLUGIN="gtk3"\n'
			printf 'export vblank_mode=3\n'
			printf 'export __GL_SYNC_TO_VBLANK=1\n'
			_dsks_emit_x11_theme_block "${_dsks_ex_full}" "${_dsks_ex_gtk}" "${_dsks_ex_dark}" "${_dsks_ex_adw}" "${QT_STYLE_OVERRIDE:-}"
			cat << 'EOF_DSKS_XWRAP'
if [ -z "${ENVIRONMENT_SESSION_WRAPPED:-}" ]; then
	export ENVIRONMENT_SESSION_WRAPPED=1
	if [ "$(uname -s)" = "FreeBSD" ] && command -v ck-launch-session > "/dev/null" 2>&1; then
		if command -v dbus-run-session > "/dev/null" 2>&1; then
			exec dbus-run-session -- ck-launch-session "$0" "$@"
		elif command -v dbus-launch > "/dev/null" 2>&1; then
			exec dbus-launch --exit-with-session ck-launch-session "$0" "$@"
		else
			exec ck-launch-session "$0" "$@"
		fi
	else
		if command -v dbus-run-session > "/dev/null" 2>&1; then
			exec dbus-run-session -- "$0" "$@"
		elif command -v dbus-launch > "/dev/null" 2>&1; then
			exec dbus-launch --exit-with-session "$0" "$@"
		fi
	fi
fi
unset ENVIRONMENT_SESSION_WRAPPED

export XDG_SESSION_TYPE="x11"
unset WAYLAND_DISPLAY
export GDK_BACKEND="x11"
export QT_QPA_PLATFORM="xcb"
export SDL_VIDEODRIVER="x11"
export CLUTTER_BACKEND="x11"
EOF_DSKS_XWRAP
			printf 'export XDG_CURRENT_DESKTOP=%s\n' "${_dsks_ex_q_xcd}"
			printf 'export DESKTOP_SESSION=%s\n' "${_dsks_ex_q_ds}"
			printf 'export SAL_USE_VCLPLUGIN="gtk3"\n'
			printf 'export vblank_mode=3\n'
			printf 'export __GL_SYNC_TO_VBLANK=1\n'
			printf 'export QT_QPA_PLATFORMTHEME="${QT_QPA_PLATFORMTHEME:-qt6ct}"\n'
			printf 'export XCURSOR_PATH=%s\n' "${_dsks_ex_q_cpath}"
			printf 'export XCURSOR_THEME=%s\n' "${_dsks_ex_q_cur}"
			printf 'export XCURSOR_SIZE=%s\n' "${_dsks_ex_q_cur_sz}"
			printf 'export XCURSOR_THEME_CORE="true"\n'
			_dsks_emit_x11_theme_block "${_dsks_ex_full}" "${_dsks_ex_gtk}" "${_dsks_ex_dark}" "${_dsks_ex_adw}" "${QT_STYLE_OVERRIDE:-}"
			cat << 'EOF_DSKS_XRDB'
if [ -f "${HOME}/.Xresources" ] && command -v xrdb > "/dev/null" 2>&1; then
	xrdb -merge "${HOME}/.Xresources" > "/dev/null" 2>&1 || true
fi
if command -v xrdb > "/dev/null" 2>&1; then
	printf 'Xcursor.theme: %s\nXcursor.size: %s\nXcursor.theme_core: true\n' "${XCURSOR_THEME}" "${XCURSOR_SIZE}" | xrdb -merge - > "/dev/null" 2>&1 || true
fi
EOF_DSKS_XRDB
			_emit_x11_root_pixmap_block "${_dsks_ex_root_bg}"
			cat << 'EOF_DSKS_XINIT_BODY'
if command -v setxkbmap > "/dev/null" 2>&1; then
	setxkbmap -model abnt2 -layout br -option numpad:mac > "/dev/null" 2>&1 || true
fi
if command -v xset > "/dev/null" 2>&1; then
	xset r rate 200 50 > "/dev/null" 2>&1 || true
	xset led named "Num Lock" > "/dev/null" 2>&1 || true
fi
if command -v numlockx > "/dev/null" 2>&1; then
	numlockx on > "/dev/null" 2>&1 || true
fi

if command -v gnome-keyring-daemon > "/dev/null" 2>&1; then
	_kr_out="$(gnome-keyring-daemon --start --components=secrets,ssh,pkcs11 2> "/dev/null" || true)"
	if [ -n "${_kr_out}" ]; then
		while IFS='=' read -r _kr_k _kr_v; do
			case "${_kr_k}" in
				SSH_AUTH_SOCK)         export SSH_AUTH_SOCK="${_kr_v}" ;;
				GNOME_KEYRING_CONTROL) export GNOME_KEYRING_CONTROL="${_kr_v}" ;;
				GNOME_KEYRING_PID)     export GNOME_KEYRING_PID="${_kr_v}" ;;
				GPG_AGENT_INFO)        export GPG_AGENT_INFO="${_kr_v}" ;;
			esac
		done << EOF_KR_ENV
${_kr_out}
EOF_KR_ENV
	fi
	unset _kr_out _kr_k _kr_v
	if command -v dbus-update-activation-environment > "/dev/null" 2>&1; then
		dbus-update-activation-environment --systemd SSH_AUTH_SOCK DISPLAY XDG_CURRENT_DESKTOP > "/dev/null" 2>&1 || \
		dbus-update-activation-environment SSH_AUTH_SOCK DISPLAY XDG_CURRENT_DESKTOP > "/dev/null" 2>&1 || true
	fi
fi

if command -v xrandr > "/dev/null" 2>&1; then
	xrandr 2> "/dev/null" | grep " connected" | cut -d ' ' -f1 | while IFS= read -r _out; do
		[ -n "${_out}" ] || continue
		xrandr --output "${_out}" --set "TearFree" "on" > "/dev/null" 2>&1 || true
	done
fi

_xset_pid=""
_bg_pid=""
_cleanup_x11_helpers() {
	[ -n "${_bg_pid}" ] && kill "${_bg_pid}" 2> "/dev/null" || true
	[ -n "${_xset_pid}" ] && kill "${_xset_pid}" 2> "/dev/null" || true
}
trap '_cleanup_x11_helpers' EXIT TERM INT
EOF_DSKS_XINIT_BODY
			if [ "${_dsks_ex_full}" -eq 0 ]; then
				_write_picom_conf "${_dsks_ex_picom_cfg}"
				cat << EOF_DSKS_XSET
if command -v xsettingsd > "/dev/null" 2>&1; then
	_xsettings_cfg=${_dsks_ex_q_xset_cfg}
	cat << EOF_XSET >| "\${_xsettings_cfg}"
Net/ThemeName "${_dsks_ex_gtk}"
Net/IconThemeName "${_dsks_ex_icon}"
Gtk/CursorThemeName "${_dsks_ex_cur}"
Gtk/CursorThemeSize \${XCURSOR_SIZE}
Gtk/FontName "${_dsks_ex_font} 11"
Gtk/ApplicationPreferDarkTheme ${_dsks_ex_dark}
EOF_XSET
	xsettingsd -c "\${_xsettings_cfg}" >| ${_dsks_ex_q_xset_log} 2>&1 &
	_xset_pid=\$!
fi
EOF_DSKS_XSET
				_emit_x11_compositor_block "${_dsks_ex_picom_cfg}" "${_dsks_ex_log_dir}/picom.log" "${_dsks_ex_log_dir}/xcompmgr.log"
			fi
			if [ -n "${_dsks_ex_bg_cmd}" ]; then
				printf '( sleep 0.25; %s ) >| %s 2>&1 &\n' "${_dsks_ex_bg_cmd}" "${_dsks_ex_q_bar_log}"
				printf '_bg_pid=$!\n'
			fi
			printf '%s\n' "${_dsks_ex_cmd}"
			printf '_wm_ret=$?\n'
			printf '_cleanup_x11_helpers\n'
			printf 'exit "${_wm_ret}"\n'
		} >| "${_dsks_ex_script}"
		command chmod 0700 "${_dsks_ex_script}"

		_dsks_ex_use_auth=0
		if command -v xauth > "/dev/null" 2>&1; then
			( umask 0077; : >| "${_dsks_ex_auth}"; [ -f "${HOME}/.Xauthority" ] || : >| "${HOME}/.Xauthority" ) 2> "/dev/null" || true
			_dsks_ex_cookie=""
			if command -v mcookie > "/dev/null" 2>&1; then
				_dsks_ex_cookie="$(command mcookie 2> "/dev/null" || true)"
			elif [ -r "/dev/urandom" ] && command -v hexdump > "/dev/null" 2>&1; then
				_dsks_ex_cookie="$(command dd if=/dev/urandom bs=16 count=1 2> "/dev/null" | command hexdump -e '16/1 "%02x"' 2> "/dev/null" || true)"
			elif [ -r "/dev/urandom" ] && command -v od > "/dev/null" 2>&1; then
				_dsks_ex_cookie="$(command dd if=/dev/urandom bs=16 count=1 2> "/dev/null" | command od -An -tx1 2> "/dev/null" | command tr -d ' \n' || true)"
			fi
			if [ -n "${_dsks_ex_cookie}" ]; then
				if printf 'add %s . %s\n' "${_dsks_ex_display}" "${_dsks_ex_cookie}" | command xauth -q -f "${_dsks_ex_auth}" source - > "/dev/null" 2>&1; then
					if printf 'add %s . %s\n' "${_dsks_ex_display}" "${_dsks_ex_cookie}" | command xauth -q source - > "/dev/null" 2>&1; then
						# shellcheck disable=SC2034
						_dsks_ex_xauth_added=1
					fi
					_dsks_ex_use_auth=1
				fi
			fi
			unset _dsks_ex_cookie
		fi

		_dsks_ex_ret=0
		if _has_exec_bin "xinit" && [ "${_dsks_ex_use_auth}" -eq 1 ]; then
			if [ -n "${_dsks_ex_vt}" ]; then
				command xinit "${_dsks_ex_script}" -- "${_dsks_ex_display}" "${_dsks_ex_vt}" "-auth" "${_dsks_ex_auth}" >> "${_dsks_ex_log}" 2>&1 || _dsks_ex_ret=$?
			else
				command xinit "${_dsks_ex_script}" -- "${_dsks_ex_display}" "-auth" "${_dsks_ex_auth}" >> "${_dsks_ex_log}" 2>&1 || _dsks_ex_ret=$?
			fi
			[ "${_dsks_ex_ret}" -eq 127 ] && _dsks_ex_ret=1
		elif _has_exec_bin "startx"; then
			if [ -n "${_dsks_ex_vt}" ]; then
				command startx "${_dsks_ex_script}" -- "${_dsks_ex_display}" "${_dsks_ex_vt}" >> "${_dsks_ex_log}" 2>&1 || _dsks_ex_ret=$?
			else
				command startx "${_dsks_ex_script}" -- "${_dsks_ex_display}" >> "${_dsks_ex_log}" 2>&1 || _dsks_ex_ret=$?
			fi
			[ "${_dsks_ex_ret}" -eq 127 ] && _dsks_ex_ret=1
		elif _has_exec_bin "xinit"; then
			if [ -n "${_dsks_ex_vt}" ]; then
				command xinit "${_dsks_ex_script}" -- "${_dsks_ex_display}" "${_dsks_ex_vt}" >> "${_dsks_ex_log}" 2>&1 || _dsks_ex_ret=$?
			else
				command xinit "${_dsks_ex_script}" -- "${_dsks_ex_display}" >> "${_dsks_ex_log}" 2>&1 || _dsks_ex_ret=$?
			fi
			[ "${_dsks_ex_ret}" -eq 127 ] && _dsks_ex_ret=1
		else
			_dsks_ex_ret=127
			[ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ] && _dsks_err "xinit ou startx não encontrado para sessão Xorg."
		fi

		if [ "${_dsks_ex_ret}" -ne 0 ] && [ "${_dsks_ex_ret}" -ne 127 ]; then
			_dsks_err "Sessão Xorg encerrou com erro (código ${_dsks_ex_ret}). Log: ${_dsks_ex_log}"
		fi
		_freebsd_vt_bounce > "/dev/null" 2>&1 || true
		if command -v _restore_tty_cursor > "/dev/null" 2>&1; then
			_restore_tty_cursor > "/dev/null" 2>&1 || true
		fi
		exit "${_dsks_ex_ret}"
	)
}

_has_wayland() {
	[ -n "${WAYLAND_DISPLAY:-}" ] && return 0
	for _dsks_hw_dir in /usr/share/wayland-sessions /usr/local/share/wayland-sessions "${XDG_DATA_HOME:-${HOME}/.local/share}/wayland-sessions"; do
		if [ -d "${_dsks_hw_dir}" ] && [ -n "$(command ls -A "${_dsks_hw_dir}" 2> "/dev/null" || true)" ]; then
			unset _dsks_hw_dir
			return 0
		fi
	done
	unset _dsks_hw_dir
	if [ -f "${HOME}/.local/lib/libewm_core.so" ] || [ -f "${HOME}/.local/lib/libewm.so" ]; then
		return 0
	fi
	for _dsks_hw_comp in cage river labwc sway gnome-shell startplasma-wayland cosmic-session Hyprland hyprland niri wayfire dwl hikari weston ewm; do
		if _has_exec_bin "${_dsks_hw_comp}"; then
			unset _dsks_hw_comp
			return 0
		fi
	done
	unset _dsks_hw_comp
	return 1
}

_has_x11() {
	[ -n "${DISPLAY:-}" ] && return 0
	for _dsks_hx_bin in Xorg X xinit startx; do
		if _has_exec_bin "${_dsks_hx_bin}"; then
			unset _dsks_hx_bin
			return 0
		fi
	done
	unset _dsks_hx_bin
	for _dsks_hx_dir in /usr/share/xsessions /usr/local/share/xsessions /usr/X11R7/share/xsessions /usr/X11R6/share/xsessions "${XDG_DATA_HOME:-${HOME}/.local/share}/xsessions"; do
		if [ -d "${_dsks_hx_dir}" ] && [ -n "$(command ls -A "${_dsks_hx_dir}" 2> "/dev/null" || true)" ]; then
			unset _dsks_hx_dir
			return 0
		fi
	done
	unset _dsks_hx_dir
	return 1
}

_dsks_wm_backend() {
	case "${1:-}" in
		sway|labwc|river|cage|hyprland|Hyprland|niri|wayfire|dwl|hikari|weston|ewm)
			printf 'wayland\n'
			;;
		openbox|cwm|dwm|fvwm3|fvwm|fluxbox|icewm|jwm|pekwm|twm|matchbox|matchbox-window-manager)
			printf 'x11\n'
			;;
	esac
}

_dispatch_display_server() {
	_dsks_disp_base="${1:-}"
	[ "$#" -ge 1 ] && shift

	_dsks_disp_backend=""
	_dsks_disp_expect_wm=0
	for _dsks_disp_arg in "$@"; do
		if [ "${_dsks_disp_expect_wm}" -eq 1 ]; then
			_dsks_disp_expect_wm=0
			_dsks_disp_hit="$(_dsks_wm_backend "${_dsks_disp_arg}")"
			[ -n "${_dsks_disp_hit}" ] && _dsks_disp_backend="${_dsks_disp_hit}"
			continue
		fi
		case "${_dsks_disp_arg}" in
			--)
				break
				;;
			-l|--list|--pipeline)
				_show_wm_pipeline "all"
				unset _dsks_disp_base _dsks_disp_backend _dsks_disp_expect_wm _dsks_disp_arg _dsks_disp_hit
				return 0
				;;
			-w|--wm)
				_dsks_disp_expect_wm=1
				;;
			--wm=*)
				_dsks_disp_hit="$(_dsks_wm_backend "${_dsks_disp_arg#--wm=}")"
				[ -n "${_dsks_disp_hit}" ] && _dsks_disp_backend="${_dsks_disp_hit}"
				;;
			--sway|--labwc|--river|--cage|--hyprland|--niri|--wayfire|--dwl|--hikari|--weston|--ewm)
				_dsks_disp_backend="wayland"
				;;
			--openbox|--cwm|--dwm|--fvwm3|--fvwm|--fluxbox|--icewm|--jwm|--pekwm|--twm|--matchbox|--matchbox-window-manager)
				_dsks_disp_backend="x11"
				;;
		esac
	done

	case "${_dsks_disp_base}" in
		window-manager|window_manager)             _dsks_disp_fn="window_manager" ;;
		graphical-launcher|graphical_launcher)     _dsks_disp_fn="graphical_launcher" ;;
		desktop-session|desktop_session)           _dsks_disp_fn="desktop_session" ;;
		start-session|start_session)               _dsks_disp_fn="start_session" ;;
		emacs-window-manager|emacs_window_manager) _dsks_disp_fn="emacs_window_manager" ;;
		*) _dsks_disp_fn="$(printf '%s' "${_dsks_disp_base}" | command tr '-' '_')" ;;
	esac

	if [ "${_dsks_disp_backend}" = "wayland" ] || [ "${_dsks_disp_backend}" = "x11" ]; then
		_dsks_disp_prev_probe="${_SHELL_DISPATCH_PROBE:-}"
		unset _SHELL_DISPATCH_PROBE
		_dsks_disp_ret=0
		if [ "${_dsks_disp_backend}" = "wayland" ]; then
			"${_dsks_disp_fn}_wayland" "$@" || _dsks_disp_ret=$?
		else
			"${_dsks_disp_fn}_x11" "$@" || _dsks_disp_ret=$?
		fi
		_restore_probe_flag "${_dsks_disp_prev_probe}"
		_dsks_disp_out="${_dsks_disp_ret}"
		unset _dsks_disp_base _dsks_disp_backend _dsks_disp_expect_wm _dsks_disp_arg _dsks_disp_hit \
			_dsks_disp_fn _dsks_disp_prev_probe _dsks_disp_ret
		return "${_dsks_disp_out}"
	fi

	_dsks_disp_ret=127
	if _has_wayland && command -v "${_dsks_disp_fn}_wayland" > "/dev/null" 2>&1; then
		_dsks_disp_ret=0
		"${_dsks_disp_fn}_wayland" "$@" || _dsks_disp_ret=$?
		if [ "${_dsks_disp_ret}" -ne 127 ]; then
			_dsks_disp_out="${_dsks_disp_ret}"
			unset _dsks_disp_base _dsks_disp_backend _dsks_disp_expect_wm _dsks_disp_arg _dsks_disp_hit \
				_dsks_disp_fn _dsks_disp_ret
			return "${_dsks_disp_out}"
		fi
	fi
	if _has_x11 && command -v "${_dsks_disp_fn}_x11" > "/dev/null" 2>&1; then
		_dsks_disp_ret=0
		"${_dsks_disp_fn}_x11" "$@" || _dsks_disp_ret=$?
		if [ "${_dsks_disp_ret}" -ne 127 ]; then
			_dsks_disp_out="${_dsks_disp_ret}"
			unset _dsks_disp_base _dsks_disp_backend _dsks_disp_expect_wm _dsks_disp_arg _dsks_disp_hit \
				_dsks_disp_fn _dsks_disp_ret
			return "${_dsks_disp_out}"
		fi
	fi
	if [ "${_dsks_disp_ret}" -eq 127 ]; then
		_dsks_err "Nenhum backend gráfico suportado (Wayland ou X11) disponível para '${_dsks_disp_base}'."
	fi
	_dsks_disp_out="${_dsks_disp_ret}"
	unset _dsks_disp_base _dsks_disp_backend _dsks_disp_expect_wm _dsks_disp_arg _dsks_disp_hit \
		_dsks_disp_fn _dsks_disp_ret
	return "${_dsks_disp_out}"
}

_restore_probe_flag() {
	if [ -n "${1:-}" ]; then
		export _SHELL_DISPATCH_PROBE="$1"
	else
		unset _SHELL_DISPATCH_PROBE
	fi
}

_try_wayland() {
	_dsks_tw_prev="${_SHELL_DISPATCH_PROBE:-}"
	export _SHELL_DISPATCH_PROBE=1
	for _dsks_tw_bin in "$@"; do
		_has_exec_bin "${_dsks_tw_bin}" || continue
		_dsks_tw_ret=0
		if [ "${_dsks_tw_bin}" = "gnome-session" ]; then
			( export XDG_SESSION_TYPE="wayland"; _exec_wayland gnome-session --session=gnome ) || _dsks_tw_ret=$?
		elif [ "${_dsks_tw_bin}" = "gnome-shell" ]; then
			( export XDG_SESSION_TYPE="wayland"; _exec_wayland gnome-shell --wayland ) || _dsks_tw_ret=$?
		else
			_exec_wayland "${_dsks_tw_bin}" || _dsks_tw_ret=$?
		fi
		if [ "${_dsks_tw_ret}" -ne 127 ]; then
			_restore_probe_flag "${_dsks_tw_prev}"
			_dsks_tw_out="${_dsks_tw_ret}"
			unset _dsks_tw_prev _dsks_tw_bin _dsks_tw_ret
			return "${_dsks_tw_out}"
		fi
	done
	_restore_probe_flag "${_dsks_tw_prev}"
	unset _dsks_tw_prev _dsks_tw_bin _dsks_tw_ret
	return 127
}

_try_xorg() {
	_dsks_tx_prev="${_SHELL_DISPATCH_PROBE:-}"
	export _SHELL_DISPATCH_PROBE=1
	for _dsks_tx_bin in "$@"; do
		_has_exec_bin "${_dsks_tx_bin}" || continue
		_dsks_tx_res="$(command -v "${_dsks_tx_bin}" 2> "/dev/null" || true)"
		[ -x "${_dsks_tx_res}" ] || _dsks_tx_res="${_dsks_tx_bin}"
		_dsks_tx_ret=0
		if [ "${_dsks_tx_bin}" = "gnome-session" ]; then
			_exec_x11 "${_dsks_tx_res}" --session=gnome-xorg || _dsks_tx_ret=$?
		else
			_exec_x11 "${_dsks_tx_res}" || _dsks_tx_ret=$?
		fi
		if [ "${_dsks_tx_ret}" -ne 127 ]; then
			_restore_probe_flag "${_dsks_tx_prev}"
			_dsks_tx_out="${_dsks_tx_ret}"
			unset _dsks_tx_prev _dsks_tx_bin _dsks_tx_res _dsks_tx_ret
			return "${_dsks_tx_out}"
		fi
	done
	_restore_probe_flag "${_dsks_tx_prev}"
	unset _dsks_tx_prev _dsks_tx_bin _dsks_tx_res _dsks_tx_ret
	return 127
}

_wayland_drm_missing() {
	[ -z "${WAYLAND_DISPLAY:-}" ] && [ -z "${DISPLAY:-}" ] && [ -z "${WLR_BACKENDS:-}" ] && [ "${SHELL_ALLOW_NO_DRM:-0}" != "1" ] || return 1
	case "$(_dsks_get_os)" in
		linux|freebsd)
			_has_drm_card || return 0
			;;
	esac
	return 1
}

_wayland_cand_list() {
	case "${1:-}" in
		kde|plasma)    printf '%s\n' "startplasma-wayland plasma-wayland-session" ;;
		gnome)         printf '%s\n' "gnome-session gnome-shell" ;;
		hyprland|hypr) printf '%s\n' "Hyprland hyprland" ;;
		sway)          printf '%s\n' "sway" ;;
		cosmic)        printf '%s\n' "cosmic-session start-cosmic" ;;
		lxqt)          printf '%s\n' "lxqt-wayland-session startlxqt-wayland" ;;
		budgie)        printf '%s\n' "budgie-desktop" ;;
		pantheon)      printf '%s\n' "pantheon-session io.elementary.wingpanel" ;;
		deepin)        printf '%s\n' "startdde dde-session" ;;
		niri)          printf '%s\n' "niri-session niri" ;;
		river)         printf '%s\n' "river" ;;
		wayfire)       printf '%s\n' "wayfire" ;;
		labwc)         printf '%s\n' "labwc" ;;
		dwl)           printf '%s\n' "dwl" ;;
		hikari)        printf '%s\n' "hikari" ;;
		weston)        printf '%s\n' "weston" ;;
		"")            printf '%s\n' "startplasma-wayland plasma-wayland-session gnome-session Hyprland hyprland sway cosmic-session start-cosmic lxqt-wayland-session startlxqt-wayland budgie-desktop pantheon-session startdde niri-session niri river wayfire labwc dwl hikari weston" ;;
		*)             printf '%s\n' "$1" ;;
	esac
}

_has_wayland_candidate_bin() {
	_dsks_hwc_list="$(_wayland_cand_list "${1:-}")"
	while [ -n "${_dsks_hwc_list}" ]; do
		case "${_dsks_hwc_list}" in
			*" "*)
				_dsks_hwc_bin="${_dsks_hwc_list%% *}"
				_dsks_hwc_list="${_dsks_hwc_list#* }"
				;;
			*)
				_dsks_hwc_bin="${_dsks_hwc_list}"
				_dsks_hwc_list=""
				;;
		esac
		if [ -n "${_dsks_hwc_bin}" ] && _has_exec_bin "${_dsks_hwc_bin}"; then
			unset _dsks_hwc_list _dsks_hwc_bin
			return 0
		fi
	done
	unset _dsks_hwc_list _dsks_hwc_bin
	return 1
}

_start_wayland() {
	case "${1:-}" in
		kde|plasma)    _try_wayland startplasma-wayland plasma-wayland-session ;;
		gnome)         _try_wayland gnome-session gnome-shell ;;
		hyprland|hypr) _try_wayland Hyprland hyprland ;;
		sway)          _try_wayland sway ;;
		cosmic)        _try_wayland cosmic-session start-cosmic ;;
		lxqt)          _try_wayland lxqt-wayland-session startlxqt-wayland ;;
		budgie)        _try_wayland budgie-desktop ;;
		pantheon)      _try_wayland pantheon-session io.elementary.wingpanel ;;
		deepin)        _try_wayland startdde dde-session ;;
		niri)          _try_wayland niri-session niri ;;
		river)         _try_wayland river ;;
		wayfire)       _try_wayland wayfire ;;
		labwc)         _try_wayland labwc ;;
		dwl)           _try_wayland dwl ;;
		hikari)        _try_wayland hikari ;;
		weston)        _try_wayland weston ;;
		"")            _try_wayland startplasma-wayland plasma-wayland-session gnome-session Hyprland hyprland sway cosmic-session start-cosmic lxqt-wayland-session startlxqt-wayland budgie-desktop pantheon-session startdde niri-session niri river wayfire labwc dwl hikari weston ;;
		*)             _try_wayland "$1" ;;
	esac
}

_start_xorg() {
	{ _has_exec_bin "startx" || _has_exec_bin "xinit"; } || return 127
	{ _has_exec_bin "Xorg" || _has_exec_bin "X"; } || return 127
	case "${1:-}" in
		kde|plasma) _try_xorg startplasma-x11 startkde ;;
		gnome)      _try_xorg gnome-session ;;
		xfce|xfce4) _try_xorg startxfce4 ;;
		mate)       _try_xorg mate-session ;;
		cinnamon)   _try_xorg cinnamon-session ;;
		lxqt)       _try_xorg startlxqt ;;
		lxde)       _try_xorg startlxde ;;
		budgie)     _try_xorg budgie-desktop ;;
		pantheon)   _try_xorg pantheon-session io.elementary.wingpanel ;;
		deepin)     _try_xorg startdde dde-session ;;
		cosmic)     _try_xorg start-cosmic cosmic-session ;;
		openbox)    _try_xorg openbox-session openbox ;;
		fvwm3|fvwm) _try_xorg fvwm3 fvwm ;;
		cwm)        _try_xorg cwm ;;
		dwm)        _try_xorg dwm ;;
		fluxbox)    _try_xorg startfluxbox fluxbox ;;
		icewm)      _try_xorg icewm-session icewm ;;
		jwm)        _try_xorg jwm ;;
		pekwm)      _try_xorg pekwm ;;
		twm)        _try_xorg twm ;;
		matchbox|matchbox-window-manager) _try_xorg matchbox-window-manager ;;
		"")
			if [ -f "${HOME}/.xinitrc" ] || [ -f "${HOME}/.xsession" ] || [ -f "${HOME}/.Xclients" ]; then
				_exec_x11
				return $?
			fi
			_dsks_sx_ret=0
			_try_xorg startplasma-x11 startxfce4 gnome-session mate-session cinnamon-session startlxqt startlxde budgie-desktop pantheon-session startdde cosmic-session openbox-session openbox fvwm3 fvwm || _dsks_sx_ret=$?
			if [ "${_dsks_sx_ret}" -ne 127 ]; then
				_dsks_sx_out="${_dsks_sx_ret}"
				unset _dsks_sx_ret
				return "${_dsks_sx_out}"
			fi
			unset _dsks_sx_ret
			_exec_x11
			return $?
			;;
		*) _try_xorg "$1" ;;
	esac
}

start_session() {
	(
		unset IFS
		_dsks_ss_type=""
		_dsks_ss_env=""
		while [ "$#" -gt 0 ]; do
			case "$1" in
				way|wayland)   _dsks_ss_type="way"; shift ;;
				xorg|x11)      _dsks_ss_type="xorg"; shift ;;
				-g|--gnome)    _dsks_ss_env="gnome"; shift ;;
				-k|--kde)      _dsks_ss_env="kde"; shift ;;
				-x|--xfce)     _dsks_ss_env="xfce"; shift ;;
				-m|--mate)     _dsks_ss_env="mate"; shift ;;
				-c|--cinnamon) _dsks_ss_env="cinnamon"; shift ;;
				--lxqt)        _dsks_ss_env="lxqt"; shift ;;
				--lxde)        _dsks_ss_env="lxde"; shift ;;
				--budgie)      _dsks_ss_env="budgie"; shift ;;
				--pantheon)    _dsks_ss_env="pantheon"; shift ;;
				--deepin)      _dsks_ss_env="deepin"; shift ;;
				--cosmic)      _dsks_ss_env="cosmic"; shift ;;
				--)            shift; break ;;
				*)
					if [ -z "${_dsks_ss_type}" ]; then
						case "$1" in
							way*|xorg*|x11*) _dsks_ss_type="$1" ;;
							*)               _dsks_ss_env="$1" ;;
						esac
					elif [ -z "${_dsks_ss_env}" ]; then
						_dsks_ss_env="$1"
					fi
					shift
					;;
			esac
		done
		_dsks_ss_ret=127
		_dsks_ss_orig_probe="${_SHELL_DISPATCH_PROBE:-}"
		_WAYLAND_FLAVOR_OVERRIDE="${_dsks_ss_env}"
		_X11_FLAVOR_OVERRIDE="${_dsks_ss_env}"
		case "${_dsks_ss_type}" in
			way|wayland)
				_dsks_ss_ret=0
				_start_wayland "${_dsks_ss_env}" || _dsks_ss_ret=$?
				if [ "${_dsks_ss_ret}" -eq 127 ] && [ "${_dsks_ss_orig_probe:-0}" != "1" ]; then
					if _has_wayland_candidate_bin "${_dsks_ss_env}"; then
						if [ "${_WAYLAND_REQUIRE_XWAYLAND:-0}" = "1" ] && [ -z "${DISPLAY:-}" ] && ! _has_exec_bin "Xwayland"; then
							_dsks_err "Xwayland não encontrado para sessão Wayland '${_dsks_ss_env:-detectado}'."
						elif _wayland_drm_missing; then
							_dsks_err "Nenhum dispositivo DRM (/dev/dri/card*) disponível para sessão Wayland '${_dsks_ss_env:-detectado}'."
						else
							_dsks_err "Nenhum compositor Wayland '${_dsks_ss_env:-detectado}' encontrado."
						fi
					else
						_dsks_err "Nenhum compositor Wayland '${_dsks_ss_env:-detectado}' encontrado."
					fi
				fi
				exit "${_dsks_ss_ret}"
				;;
			xorg|x11)
				_dsks_ss_ret=0
				_start_xorg "${_dsks_ss_env}" || _dsks_ss_ret=$?
				if [ "${_dsks_ss_ret}" -eq 127 ] && [ "${_dsks_ss_orig_probe:-0}" != "1" ]; then
					if ! _has_exec_bin "startx" && ! _has_exec_bin "xinit"; then
						_dsks_err "Nenhum iniciador Xorg (xinit/startx) encontrado no PATH."
					elif ! _has_exec_bin "Xorg" && ! _has_exec_bin "X"; then
						_dsks_err "Servidor Xorg (Xorg/X) não encontrado no PATH."
					else
						_dsks_err "Nenhum ambiente Xorg '${_dsks_ss_env:-detectado}' encontrado."
					fi
				fi
				exit "${_dsks_ss_ret}"
				;;
			"")
				export _SHELL_DISPATCH_PROBE=1
				_dsks_ss_ret=0
				_start_wayland "${_dsks_ss_env}" || _dsks_ss_ret=$?
				if [ "${_dsks_ss_ret}" -eq 127 ]; then
					_dsks_ss_ret=0
					_start_xorg "${_dsks_ss_env}" || _dsks_ss_ret=$?
				fi
				_restore_probe_flag "${_dsks_ss_orig_probe}"
				if [ "${_dsks_ss_ret}" -eq 127 ] && [ "${_dsks_ss_orig_probe:-0}" != "1" ]; then
					_dsks_err "Nenhum ambiente gráfico encontrado."
				fi
				exit "${_dsks_ss_ret}"
				;;
			*)
				_WAYLAND_FLAVOR_OVERRIDE="${_dsks_ss_type}"
				_X11_FLAVOR_OVERRIDE="${_dsks_ss_type}"
				export _SHELL_DISPATCH_PROBE=1
				_dsks_ss_ret=0
				_start_wayland "${_dsks_ss_type}" || _dsks_ss_ret=$?
				if [ "${_dsks_ss_ret}" -eq 127 ]; then
					_dsks_ss_ret=0
					_start_xorg "${_dsks_ss_type}" || _dsks_ss_ret=$?
				fi
				_restore_probe_flag "${_dsks_ss_orig_probe}"
				if [ "${_dsks_ss_ret}" -eq 127 ] && [ "${_dsks_ss_orig_probe:-0}" != "1" ]; then
					_dsks_err "Ambiente '${_dsks_ss_type}' não encontrado."
				fi
				exit "${_dsks_ss_ret}"
				;;
		esac
	)
}
alias start-session="start_session"

desktop_session_wayland() { start_session way "$@"; }
alias desktop-session-wayland="desktop_session_wayland" way="desktop_session_wayland" wayland="desktop_session_wayland" start-way="desktop_session_wayland" start-wayland="desktop_session_wayland"

desktop_session_x11() { start_session xorg "$@"; }
alias desktop-session-x11="desktop_session_x11" xorg="desktop_session_x11" x11="desktop_session_x11" start-xorg="desktop_session_x11" start-x11="desktop_session_x11"

### --------------------------------
### DESKTOP MENU & BAR
### --------------------------------
_generate_wwm_bar_script() {
	_dsks_gw_out="${1:-}"
	if [ -z "${_dsks_gw_out}" ]; then
		unset _dsks_gw_out
		return 1
	fi
	_dsks_gw_dir="$(_dsks_desktop_dir 2> "/dev/null" || true)"
	_dsks_gw_pystr="$(_dsks_py_str "${_dsks_gw_dir}")"
	cat << EOF_WBAR >| "${_dsks_gw_out}"
#!/usr/bin/env python3
"""Launch the modular desktop top bar runtime."""

import os
import sys

sys.dont_write_bytecode = True
_DSK_DIR = os.environ.get("WWM_DSK_DIR") or ${_dsks_gw_pystr}
if _DSK_DIR and _DSK_DIR not in sys.path:
    sys.path.insert(0, _DSK_DIR)

from _desktop.wwm_bar import main

raise SystemExit(main())
EOF_WBAR
	command chmod 0755 "${_dsks_gw_out}"
	unset _dsks_gw_out _dsks_gw_dir _dsks_gw_pystr
}

_generate_openbox_menu_xml() {
	_dsks_om_out="${1:-}"
	_dsks_om_b="${2:-}"
	_dsks_om_t="${3:-}"
	_dsks_om_f="${4:-}"
	_dsks_om_e="${5:-}"
	_dsks_om_term="${6:-xterm}"
	if [ -z "${_dsks_om_out}" ]; then
		unset _dsks_om_out _dsks_om_b _dsks_om_t _dsks_om_f _dsks_om_e _dsks_om_term
		return 1
	fi
	_dsks_om_ok=0
	_dsks_om_dir="$(_dsks_desktop_dir 2> "/dev/null" || true)"
	if [ -n "${_dsks_om_dir}" ] && [ -f "${_dsks_om_dir}/_desktop/openbox_menu.py" ] && command -v python3 > "/dev/null" 2>&1; then
		if env PYTHONPATH="${_dsks_om_dir}" PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all \
			python3 -B -m _desktop.openbox_menu "${_dsks_om_out}" "${_dsks_om_b}" "${_dsks_om_t}" "${_dsks_om_f}" "${_dsks_om_e}" "${_dsks_om_term}" > "/dev/null" 2>&1 \
			&& [ -s "${_dsks_om_out}" ]; then
			_dsks_om_ok=1
		fi
	fi
	if [ "${_dsks_om_ok}" -ne 1 ]; then
		_dsks_om_xb="$(_dsks_xml_escape "${_dsks_om_b}")"
		_dsks_om_xt="$(_dsks_xml_escape "${_dsks_om_t}")"
		_dsks_om_xf="$(_dsks_xml_escape "${_dsks_om_f}")"
		_dsks_om_xe="$(_dsks_xml_escape "${_dsks_om_e}")"
		command mkdir -p "$(command dirname "${_dsks_om_out}")" 2> "/dev/null" || true
		cat << EOF_OM >| "${_dsks_om_out}"
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu xmlns="http://openbox.org/3.4/menu">
  <menu id="root-menu" label="Universal Environment">
    <item label="Web Browser">
      <action name="Execute"><command>${_dsks_om_xb}</command></action>
    </item>
    <item label="Terminal">
      <action name="Execute"><command>${_dsks_om_xt}</command></action>
    </item>
    <item label="Files">
      <action name="Execute"><command>${_dsks_om_xf}</command></action>
    </item>
    <item label="Emacs">
      <action name="Execute"><command>${_dsks_om_xe}</command></action>
    </item>
    <separator/>
    <item label="Reconfigure">
      <action name="Reconfigure"/>
    </item>
    <item label="Exit">
      <action name="Exit"/>
    </item>
  </menu>
</openbox_menu>
EOF_OM
		unset _dsks_om_xb _dsks_om_xt _dsks_om_xf _dsks_om_xe
	fi
	unset _dsks_om_out _dsks_om_b _dsks_om_t _dsks_om_f _dsks_om_e _dsks_om_term _dsks_om_ok _dsks_om_dir
}

### --------------------------------
### WAYLAND WINDOW MANAGERS
### --------------------------------
window_manager_wayland() {
	_dsks_wwm_flavor=""
	_dsks_wwm_sel=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-l|--list|--pipeline)
				_show_wm_pipeline "wayland"
				unset _dsks_wwm_flavor _dsks_wwm_sel
				return 0
				;;
			-w|--wm)
				if [ "$#" -lt 2 ] || [ -z "${2:-}" ]; then
					_dsks_err "Opção '$1' requer o nome do gerenciador de janelas."
					unset _dsks_wwm_flavor _dsks_wwm_sel
					return 2
				fi
				_dsks_wwm_sel="$2"
				shift 2
				;;
			--wm=*)
				_dsks_wwm_sel="${1#--wm=}"
				if [ -z "${_dsks_wwm_sel}" ]; then
					_dsks_err "Opção '--wm=' requer o nome do gerenciador de janelas."
					unset _dsks_wwm_flavor _dsks_wwm_sel
					return 2
				fi
				shift
				;;
			--sway|--labwc|--river|--cage|--hyprland|--niri|--wayfire|--dwl|--hikari|--weston|--ewm)
				_dsks_wwm_sel="${1#--}"
				shift
				;;
			-g|--gnome)    _dsks_wwm_flavor="gnome"; shift ;;
			-k|--kde)      _dsks_wwm_flavor="kde"; shift ;;
			-x|--xfce)     _dsks_wwm_flavor="xfce"; shift ;;
			-m|--mate)     _dsks_wwm_flavor="mate"; shift ;;
			-c|--cinnamon) _dsks_wwm_flavor="cinnamon"; shift ;;
			--lxqt)        _dsks_wwm_flavor="lxqt"; shift ;;
			--lxde)        _dsks_wwm_flavor="lxde"; shift ;;
			--budgie)      _dsks_wwm_flavor="budgie"; shift ;;
			--pantheon)    _dsks_wwm_flavor="pantheon"; shift ;;
			--deepin)      _dsks_wwm_flavor="deepin"; shift ;;
			--cosmic)      _dsks_wwm_flavor="cosmic"; shift ;;
			--)            shift; break ;;
			*)             break ;;
		esac
	done

	if [ "$#" -gt 0 ]; then
		unset _dsks_wwm_flavor _dsks_wwm_sel
		( unset EMACS_OS_MODE; start_session way "$@" )
		return $?
	fi

	if [ "${_dsks_wwm_sel}" = "ewm" ]; then
		_dsks_wwm_ef="${_dsks_wwm_flavor}"
		unset _dsks_wwm_flavor _dsks_wwm_sel
		_dsks_wwm_rc=0
		if [ -n "${_dsks_wwm_ef}" ]; then
			( unset EMACS_OS_MODE; emacs_window_manager_wayland "--${_dsks_wwm_ef}" ) || _dsks_wwm_rc=$?
		else
			( unset EMACS_OS_MODE; emacs_window_manager_wayland ) || _dsks_wwm_rc=$?
		fi
		unset _dsks_wwm_ef
		return "${_dsks_wwm_rc}"
	fi

	_dsks_wwm_rc=0
	(
		unset IFS
		unset EMACS_OS_MODE
		_dsks_wwm_run "${_dsks_wwm_flavor}" "${_dsks_wwm_sel}"
	) || _dsks_wwm_rc=$?
	unset _dsks_wwm_flavor _dsks_wwm_sel
	return "${_dsks_wwm_rc}"
}

_dsks_wwm_run() {
	_flavor="${1:-}"
	_selected_wm="${2:-}"
	_target_wm="${_selected_wm}"
	if [ -n "${_target_wm}" ]; then
		if [ "${_target_wm}" = "hyprland" ] && ! _has_exec_bin "hyprland" && _has_exec_bin "Hyprland"; then
			_target_wm="Hyprland"
		elif ! _has_exec_bin "${_target_wm}"; then
			if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
				_dsks_err "Compositor Wayland '${_target_wm}' não está instalado."
			fi
			return 127
		fi
	else
		_w_cand=""
		_w_rest=""
		_w_any_bin=0
		_w_rest="$(_get_wayland_wm_pipeline | tr '\n\t' '  ')"
		while [ -n "${_w_rest}" ]; do
			case "${_w_rest}" in
				*" "*)
					_w_cand="${_w_rest%% *}"
					_w_rest="${_w_rest#* }"
					;;
				*)
					_w_cand="${_w_rest}"
					_w_rest=""
					;;
			esac
			[ -n "${_w_cand}" ] || continue
			if [ "${_w_cand}" = "hyprland" ] && ! _has_exec_bin "hyprland" && _has_exec_bin "Hyprland"; then
				_w_any_bin=1
				if _preflight_wayland "Hyprland"; then
					_target_wm="Hyprland"
					break
				fi
			else
				_has_exec_bin "${_w_cand}" && _w_any_bin=1
				if _preflight_wayland "${_w_cand}"; then
					_target_wm="${_w_cand}"
					break
				fi
			fi
		done
	fi
	if [ -z "${_target_wm}" ]; then
		if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
			if [ "${_w_any_bin:-0}" -eq 1 ]; then
				if [ "${_WAYLAND_REQUIRE_XWAYLAND:-0}" = "1" ] && [ -z "${DISPLAY:-}" ] && ! _has_exec_bin "Xwayland"; then
					_dsks_err "Xwayland não encontrado para sessão Wayland."
				elif _wayland_drm_missing; then
					_dsks_err "Nenhum dispositivo DRM (/dev/dri/card*) disponível para iniciar compositor Wayland."
				else
					_dsks_err "Nenhum compositor Wayland compatível encontrado."
				fi
			else
				_dsks_err "Nenhum compositor Wayland instalado no pipeline."
			fi
		fi
		return 127
	fi

	_check_bin="${_target_wm}"
	if ! _preflight_wayland "${_check_bin}"; then
		if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
			if ! _has_exec_bin "${_check_bin}"; then
				_dsks_err "Compositor Wayland '${_check_bin}' não está instalado."
			elif [ "${_WAYLAND_REQUIRE_XWAYLAND:-0}" = "1" ] && [ -z "${DISPLAY:-}" ] && ! _has_exec_bin "Xwayland"; then
				_dsks_err "Xwayland não encontrado para sessão Wayland '${_check_bin}'."
			else
				_dsks_err "Nenhum dispositivo DRM (/dev/dri/card*) disponível para iniciar '${_check_bin}'."
			fi
		fi
		return 127
	fi

	_WAYLAND_FLAVOR_OVERRIDE="${_flavor}"
	_wayland_session_env "${_flavor}"

	_scheme="${_RESOLVED_COLOR_SCHEME:-dark}"
	_c_root="#181b20" _c_bg="#1e222a" _c_panel="#2a2e38" _c_fg="#ffffff" _c_muted="#9a9996" _c_border="#3b404d" _c_accent="#3daee9" _c_urgent="#e05263"
	if [ "${_scheme}" = "light" ]; then
		_c_root="#f6f5f4"
		_c_bg="#f6f5f4"
		_c_panel="#ffffff"
		_c_fg="#241f31"
		_c_muted="#5e5c64"
		_c_border="#cdc7c2"
	fi
	_hex_root="${_c_root#\#}" _hex_bg="${_c_bg#\#}" _hex_fg="${_c_fg#\#}" _hex_border="${_c_border#\#}" _hex_accent="${_c_accent#\#}"

	_cur_theme="${XCURSOR_THEME:-Adwaita}"
	_cur_size="${XCURSOR_SIZE:-24}"
	_ui_font="$(_resolve_desktop_font "${_flavor}")"
	_log_dir="$(_get_shell_log_dir)"

	_wm_term="foot -o dpi-aware=no"
	_t=""
	for _t in foot alacritty kitty xterm; do
		if command -v "${_t}" > "/dev/null" 2>&1; then
			[ "${_t}" = "foot" ] && _wm_term="foot -o dpi-aware=no" || _wm_term="${_t}"
			break
		fi
	done

	_run_dir="${XDG_RUNTIME_DIR:-/tmp}"
	_term_script="${_run_dir}/wwm-term-$$.sh"
	_browser_script="${_run_dir}/wwm-browser-$$.sh"
	_files_script="${_run_dir}/wwm-files-$$.sh"
	_emacs_script="${_run_dir}/wwm-emacs-$$.sh"
	_menu_script="${_run_dir}/wwm-menu-$$.sh"
	_status_script="${_run_dir}/wwm-status-$$.sh"
	_bar_script="${_run_dir}/wwm-bar-$$.py"
	_wofi_css="${_run_dir}/wwm-wofi-$$.css"
	_rofi_theme="${_run_dir}/wwm-rofi-$$.rasi"
	_autotile_script="${_run_dir}/wwm-autotile-$$.sh"

	_has_gtk3_bar=0
	if command -v python3 > "/dev/null" 2>&1 && env PYTHONDONTWRITEBYTECODE=1 python3 -B -c 'import gi; gi.require_version("Gtk", "3.0"); from gi.repository import Gtk' > "/dev/null" 2>&1; then
		_has_gtk3_bar=1
		_generate_wwm_bar_script "${_bar_script}"
	fi

	cat << EOF >| "${_term_script}"
#!/usr/bin/env sh
exec ${_wm_term} "\$@"
EOF
	chmod 0755 "${_term_script}"

	cat << 'EOF' >| "${_browser_script}"
#!/usr/bin/env sh
for _b in firefox chromium google-chrome-stable google-chrome brave-browser; do
	if command -v "${_b}" > "/dev/null" 2>&1; then
		exec "${_b}" "$@"
	fi
done
EOF
	chmod 0755 "${_browser_script}"

	cat << EOF >| "${_files_script}"
#!/usr/bin/env sh
for _fm in nautilus dolphin thunar pcmanfm caja nemo; do
	if command -v "\${_fm}" > "/dev/null" 2>&1; then
		exec "\${_fm}" "\$@"
	fi
done
exec ${_wm_term} -e sh -c 'ls -la; exec sh'
EOF
	chmod 0755 "${_files_script}"

	cat << 'EOF' >| "${_emacs_script}"
#!/usr/bin/env sh
export GDK_BACKEND="wayland"
for _e in emacs-pgtk emacs; do
	if command -v "${_e}" > "/dev/null" 2>&1; then
		exec "${_e}" "$@"
	fi
done
EOF
	chmod 0755 "${_emacs_script}"

	cat << EOF >| "${_wofi_css}"
window {
    background-color: ${_c_bg};
    border: 2px solid ${_c_accent};
    border-radius: 6px;
    color: ${_c_fg};
}
window #input {
    background-color: ${_c_panel};
    border: 1px solid ${_c_border};
    color: ${_c_fg};
    margin: 6px;
    padding: 6px;
}
window #inner-box {
    margin: 4px;
    background-color: ${_c_bg};
}
window #entry {
    padding: 6px;
    color: ${_c_fg};
    border-radius: 4px;
}
window #entry:selected {
    background-color: ${_c_accent};
    color: #ffffff;
}
EOF

	_write_rofi_theme "${_rofi_theme}" "${_c_bg}" "${_c_panel}" "${_c_fg}" "${_c_border}" "${_c_accent}" "${_c_urgent}"

	cat << EOF >| "${_menu_script}"
#!/usr/bin/env sh
if command -v wofi > "/dev/null" 2>&1; then
	exec wofi --show drun --style "${_wofi_css}" --location top_right --xoffset -6 --yoffset 34 --width 420 --height 420
elif command -v fuzzel > "/dev/null" 2>&1; then
	exec fuzzel --background="${_hex_bg}ff" --text-color="${_hex_fg}ff" --match-color="${_hex_accent}ff" --selection-color="${_hex_accent}ff" --selection-text-color="ffffffff" --selection-match-color="ffffffff" --border-color="${_hex_accent}ff" --border-width=2
elif command -v rofi > "/dev/null" 2>&1; then
	exec rofi -show drun -theme "${_rofi_theme}"
elif command -v bemenu-run > "/dev/null" 2>&1; then
	exec bemenu-run --tb "${_c_bg}" --tf "${_c_accent}" --fb "${_c_bg}" --ff "${_c_fg}" --nb "${_c_bg}" --nf "${_c_fg}" --hb "${_c_accent}" --hf "#ffffff" --sb "${_c_accent}" --sf "#ffffff" --bdr "${_c_border}"
else
	exec ${_wm_term}
fi
EOF
	chmod 0755 "${_menu_script}"

	cat << EOF >| "${_status_script}"
#!/usr/bin/env sh
_term="${_term_script}"
_browser="${_browser_script}"
_files="${_files_script}"
_emacs="${_emacs_script}"
_menu="${_menu_script}"

(
	printf '{"version":1,"click_events":true}\n[\n'
	while :; do
		_date_str="\$(date "+%Y-%m-%d %H:%M:%S")"
		printf '[{"name":"browser","full_text":" Web Browser ","background":"${_c_panel}","color":"${_c_fg}","border":"${_c_accent}"},'
		printf '{"name":"term","full_text":" Terminal ","background":"${_c_panel}","color":"${_c_fg}","border":"${_c_accent}"},'
		printf '{"name":"files","full_text":" Files ","background":"${_c_panel}","color":"${_c_fg}","border":"${_c_accent}"},'
		printf '{"name":"emacs","full_text":" Emacs ","background":"${_c_panel}","color":"${_c_fg}","border":"${_c_accent}"},'
		printf '{"name":"menu","full_text":" Menu ","background":"${_c_panel}","color":"${_c_fg}","border":"${_c_accent}"},'
		printf '{"name":"close","full_text":" Close ","background":"${_c_panel}","color":"${_c_fg}","border":"${_c_urgent}"},'
		printf '{"name":"exit","full_text":" Exit ","background":"${_c_panel}","color":"${_c_fg}","border":"${_c_urgent}"},'
		printf '{"name":"time","full_text":" %s ","background":"${_c_bg}","color":"${_c_muted}","border":"${_c_border}"}],\n' "\${_date_str}"
		sleep 1
	done
) &
_clock_pid=\$!
trap "kill \${_clock_pid} 2> \"/dev/null\" || true; exit" EXIT TERM INT

while IFS= read -r _click_line; do
	case "\${_click_line}" in
		*"\"name\""*"\"browser\""*) "\${_browser}" > "/dev/null" 2>&1 & ;;
		*"\"name\""*"\"term\""*)    "\${_term}" > "/dev/null" 2>&1 & ;;
		*"\"name\""*"\"files\""*)   "\${_files}" > "/dev/null" 2>&1 & ;;
		*"\"name\""*"\"emacs\""*)   "\${_emacs}" > "/dev/null" 2>&1 & ;;
		*"\"name\""*"\"menu\""*)    "\${_menu}" > "/dev/null" 2>&1 & ;;
		*"\"name\""*"\"close\""*)   swaymsg kill > "/dev/null" 2>&1 & ;;
		*"\"name\""*"\"exit\""*)    swaymsg exit > "/dev/null" 2>&1 & ;;
	esac
done
EOF
	chmod 0755 "${_status_script}"

	_xwayland_line="xwayland disable" _bar_gdk="wayland"
	if _has_exec_bin "Xwayland"; then
		_xwayland_line="xwayland enable"
		_bar_gdk="x11"
	fi

	case "${_target_wm}" in
		sway)
			_sway_cfg="${_run_dir}/sway-wm-$$.conf"
			_dsk_at_dir="$(_dsks_desktop_dir 2> "/dev/null" || true)"
			_dsk_at_qdir="$(_dsks_sh_quote "${_dsk_at_dir}")"
			_dsk_at_qpkg="$(_dsks_sh_quote "${_dsk_at_dir}/_desktop")"
			cat << EOF_AT >| "${_autotile_script}"
#!/usr/bin/env sh
if [ -n ${_dsk_at_qdir} ] && [ -d ${_dsk_at_qpkg} ] && command -v python3 > "/dev/null" 2>&1; then
	exec env PYTHONPATH=${_dsk_at_qdir} PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 PYTHON_LAZY_IMPORTS=all python3 -B -m _desktop.sway_autotile
fi
EOF_AT
			chmod 0755 "${_autotile_script}"
			cat << EOF >| "${_sway_cfg}"
output * bg ${_c_root} solid_color
font pango:${_ui_font} Bold 10
workspace_layout default
gaps inner 4
gaps outer 0
titlebar_padding 10 6
default_border pixel 2
default_floating_border pixel 2
client.focused ${_c_accent} ${_c_accent} #ffffff ${_c_accent} ${_c_accent}
client.focused_inactive ${_c_border} ${_c_panel} ${_c_fg} ${_c_border} ${_c_border}
client.unfocused ${_c_border} ${_c_bg} ${_c_muted} ${_c_border} ${_c_border}
client.urgent ${_c_urgent} ${_c_urgent} #ffffff ${_c_urgent} ${_c_urgent}
for_window [window_type="dialog"] floating enable
for_window [window_type="utility"] floating enable
for_window [window_type="toolbar"] floating enable
for_window [window_type="splash"] floating enable
for_window [window_type="menu"] floating enable
for_window [window_role="pop-up"] floating enable
for_window [window_role="bubble"] floating enable
for_window [window_role="dialog"] floating enable
for_window [app_id="rofi"] floating enable, sticky enable
for_window [class="Rofi"] floating enable, sticky enable
for_window [app_id="wofi"] floating enable, sticky enable
seat * xcursor_theme ${_cur_theme} ${_cur_size}
seat * fallback true
seat * hide_cursor when-typing disable
seat * pointer_constraint enable
input type:pointer {
    accel_profile adaptive
    pointer_accel 0.35
    natural_scroll disabled
}
input type:touchpad {
    accel_profile adaptive
    pointer_accel 0.4
    tap enabled
    natural_scroll enabled
    dwt enabled
}
input type:keyboard {
    xkb_layout br
    xkb_model abnt2
    xkb_options numpad:mac
    repeat_delay 200
    repeat_rate 50
    xkb_numlock enabled
}
focus_follows_mouse yes
${_xwayland_line}
bindsym Mod4+Return exec ${_term_script}
bindsym Ctrl+Mod1+t exec ${_term_script}
bindsym Mod4+b exec ${_browser_script}
bindsym Mod4+e exec ${_emacs_script}
bindsym Mod4+f exec ${_files_script}
bindsym Mod4+d exec ${_menu_script}
bindsym Mod4+1 workspace number 1
bindsym Mod4+2 workspace number 2
bindsym Mod4+3 workspace number 3
bindsym Mod4+4 workspace number 4
bindsym Mod4+5 workspace number 5
bindsym Mod4+6 workspace number 6
bindsym Mod4+7 workspace number 7
bindsym Mod4+8 workspace number 8
bindsym Mod4+9 workspace number 9
bindsym Mod4+Shift+1 move container to workspace number 1
bindsym Mod4+Shift+2 move container to workspace number 2
bindsym Mod4+Shift+3 move container to workspace number 3
bindsym Mod4+Shift+4 move container to workspace number 4
bindsym Mod4+Shift+5 move container to workspace number 5
bindsym Mod4+Shift+6 move container to workspace number 6
bindsym Mod4+Shift+7 move container to workspace number 7
bindsym Mod4+Shift+8 move container to workspace number 8
bindsym Mod4+Shift+9 move container to workspace number 9
bindsym Mod4+Shift+f fullscreen toggle
bindsym F11 fullscreen toggle
bindsym Mod4+Shift+space floating toggle
bindsym Mod4+Left focus left
bindsym Mod4+Down focus down
bindsym Mod4+Up focus up
bindsym Mod4+Right focus right
bindsym Mod1+Tab focus next
bindsym Mod4+Tab focus next
bindsym Mod4+q kill
bindsym Mod1+F4 kill
bindsym Mod4+Shift+q exec swaymsg exit
EOF
			if [ "${_has_gtk3_bar}" -eq 1 ]; then
				cat << EOF >> "${_sway_cfg}"
floating_minimum_size 1 x 1
gaps top 32
no_focus [instance="wwm-bar"]
no_focus [app_id="wwm-bar"]
for_window [instance="wwm-bar"] floating enable, sticky enable, border none, resize set 100 ppt 32 px, move absolute position 0 0
for_window [app_id="wwm-bar"] floating enable, sticky enable, border none, resize set 100 ppt 32 px, move absolute position 0 0
exec "${_autotile_script}"
exec sh -c 'env GDK_BACKEND=${_bar_gdk} WWM_TERM="${_term_script}" WWM_BROWSER="${_browser_script}" WWM_FILES="${_files_script}" WWM_EMACS="${_emacs_script}" WWM_MENU="${_menu_script}" WWM_FONT="${_ui_font}" WWM_SCHEME="${_scheme}" WWM_WM="sway" PYTHONDONTWRITEBYTECODE=1 python3 -B "${_bar_script}" >| "${_log_dir}/wwm-bar.log" 2>&1'
EOF
			else
				cat << EOF >> "${_sway_cfg}"
exec "${_autotile_script}"
bar {
    position bottom
    status_command "${_status_script}"
    font pango:${_ui_font} Bold 10
    colors {
        background ${_c_bg}
        statusline ${_c_fg}
        separator ${_c_border}
        focused_workspace ${_c_accent} ${_c_accent} #ffffff
        inactive_workspace ${_c_bg} ${_c_panel} ${_c_muted}
        urgent_workspace ${_c_urgent} ${_c_urgent} #ffffff
    }
}
EOF
			fi
			_ret=0
			_exec_wayland sway -c "${_sway_cfg}" || _ret=$?
			rm -f "${_sway_cfg}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		labwc)
			_labwc_dir="${_run_dir}/labwc-wm-$$"
			mkdir -p "${_labwc_dir}"
			cat << EOF >| "${_labwc_dir}/themerc"
window.active.title.bg.color: ${_c_panel}
window.active.label.text.color: ${_c_fg}
window.inactive.title.bg.color: ${_c_bg}
window.inactive.label.text.color: ${_c_muted}
border.width: 2
border.color: ${_c_border}
window.active.border.color: ${_c_accent}
window.inactive.border.color: ${_c_border}
menu.border.width: 2
menu.border.color: ${_c_border}
menu.items.bg.color: ${_c_bg}
menu.items.text.color: ${_c_fg}
menu.items.active.bg.color: ${_c_accent}
menu.items.active.text.color: #ffffff
EOF
			_generate_openbox_menu_xml "${_labwc_dir}/menu.xml" "${_browser_script}" "${_term_script}" "${_files_script}" "${_emacs_script}" "${_wm_term}"
			cat << EOF >| "${_labwc_dir}/rc.xml"
<?xml version="1.0"?>
<labwc_config>
  <theme>
    <name>kiosk</name>
    <cornerRadius>0</cornerRadius>
    <border.width>2</border.width>
    <border.color>${_c_border}</border.color>
  </theme>
  <keyboard>
    <repeatRate>50</repeatRate>
    <repeatDelay>200</repeatDelay>
    <numlock>on</numlock>
    <keybind key="W-Return"><action name="Execute" command="${_term_script}"/></keybind>
    <keybind key="C-A-t"><action name="Execute" command="${_term_script}"/></keybind>
    <keybind key="W-b"><action name="Execute" command="${_browser_script}"/></keybind>
    <keybind key="W-e"><action name="Execute" command="${_emacs_script}"/></keybind>
    <keybind key="W-f"><action name="Execute" command="${_files_script}"/></keybind>
    <keybind key="W-m"><action name="ToggleMaximize"/></keybind>
    <keybind key="A-Tab"><action name="NextWindow"/></keybind>
    <keybind key="W-Tab"><action name="NextWindow"/></keybind>
    <keybind key="W-q"><action name="Close"/></keybind>
    <keybind key="W-S-q"><action name="Exit"/></keybind>
    <keybind key="A-F4"><action name="Close"/></keybind>
  </keyboard>
  <desktops>
    <number>1</number>
    <names>
      <name>1</name>
    </names>
  </desktops>
  <margin top="32" bottom="0" left="0" right="0"/>
  <windowRules>
    <windowRule identifier="wwm-bar" serverDecoration="no" skipTaskbar="yes"/>
  </windowRules>
  <mouse>
    <context name="Titlebar">
      <mousebind button="Left" action="Drag"><action name="Move"/></mousebind>
    </context>
    <context name="Root">
      <mousebind button="Middle" action="Press">
        <action name="ShowMenu"><menu>client-list-combined-menu</menu></action>
      </mousebind>
      <mousebind button="Right" action="Press">
        <action name="ShowMenu"><menu>root-menu</menu></action>
      </mousebind>
    </context>
  </mouse>
  <libinput>
    <device category="default">
      <accelProfile>adaptive</accelProfile>
      <accelSpeed>0.35</accelSpeed>
      <tap>yes</tap>
    </device>
    <device category="touchpad">
      <accelProfile>adaptive</accelProfile>
      <accelSpeed>0.4</accelSpeed>
      <tap>yes</tap>
      <naturalScroll>yes</naturalScroll>
    </device>
  </libinput>
</labwc_config>
EOF
			if [ "${_has_gtk3_bar}" -eq 1 ] || command -v swaybg > "/dev/null" 2>&1; then
				printf '#!/usr/bin/env sh\n' >| "${_labwc_dir}/autostart"
				if command -v swaybg > "/dev/null" 2>&1; then
					printf 'swaybg -c "%s" > "/dev/null" 2>&1 &\n' "${_c_root}" >> "${_labwc_dir}/autostart"
				fi
				if [ "${_has_gtk3_bar}" -eq 1 ]; then
					cat << EOF >> "${_labwc_dir}/autostart"
env GDK_BACKEND=${_bar_gdk} WWM_TERM="${_term_script}" WWM_BROWSER="${_browser_script}" WWM_FILES="${_files_script}" WWM_EMACS="${_emacs_script}" WWM_MENU="${_menu_script}" WWM_FONT="${_ui_font}" WWM_SCHEME="${_scheme}" WWM_WM="labwc" PYTHONDONTWRITEBYTECODE=1 python3 -B "${_bar_script}" >| "${_log_dir}/wwm-bar.log" 2>&1 &
EOF
				fi
				chmod 0755 "${_labwc_dir}/autostart"
			fi
			_ret=0
			_exec_wayland labwc -C "${_labwc_dir}" || _ret=$?
			rm -rf "${_labwc_dir}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		river)
			_river_init="${_run_dir}/river-wm-$$.sh"
			cat << EOF >| "${_river_init}"
#!/usr/bin/env sh
riverctl border-width 2
riverctl border-color-focused "0x${_hex_accent}"
riverctl border-color-unfocused "0x${_hex_border}"
riverctl background-color "0x${_hex_root}"
riverctl xcursor-theme "${_cur_theme}" "${_cur_size}"
riverctl input pointer-* accel-profile adaptive
riverctl input pointer-* pointer-accel 0.35
riverctl input touchpad-* accel-profile adaptive
riverctl input touchpad-* pointer-accel 0.4
riverctl input touchpad-* tap enabled
riverctl input touchpad-* natural-scroll enabled
riverctl keyboard-layout -model abnt2 -options numpad:mac br
riverctl set-repeat 50 200
riverctl default-attach-mode top
riverctl map normal Super Return spawn "${_term_script}"
riverctl map normal Control+Alt T spawn "${_term_script}"
riverctl map normal Super B spawn "${_browser_script}"
riverctl map normal Super E spawn "${_emacs_script}"
riverctl map normal Super F spawn "${_files_script}"
riverctl map normal Super Tab focus-view next
riverctl map normal Alt Tab focus-view next
riverctl map normal Super M toggle-fullscreen
riverctl map normal Super Q close
riverctl map normal Super+Shift Q spawn "riverctl exit"
EOF
			if [ "${_has_gtk3_bar}" -eq 1 ]; then
				cat << EOF >> "${_river_init}"
env GDK_BACKEND=${_bar_gdk} WWM_TERM="${_term_script}" WWM_BROWSER="${_browser_script}" WWM_FILES="${_files_script}" WWM_EMACS="${_emacs_script}" WWM_MENU="${_menu_script}" WWM_FONT="${_ui_font}" WWM_SCHEME="${_scheme}" WWM_WM="river" PYTHONDONTWRITEBYTECODE=1 python3 -B "${_bar_script}" >| "${_log_dir}/wwm-bar.log" 2>&1 &
EOF
			fi
			chmod 0755 "${_river_init}"
			_ret=0
			_exec_wayland river -c "${_river_init}" || _ret=$?
			rm -f "${_river_init}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		Hyprland|hyprland)
			_hypr_cfg="${_run_dir}/hyprland-wm-$$.conf"
			cat << EOF >| "${_hypr_cfg}"
monitor=,preferred,auto,1
env = XCURSOR_THEME,${_cur_theme}
env = XCURSOR_SIZE,${_cur_size}
env = HYPRCURSOR_THEME,${_cur_theme}
env = HYPRCURSOR_SIZE,${_cur_size}
exec-once = hyprctl setcursor ${_cur_theme} ${_cur_size}
general {
    border_size = 2
    gaps_in = 2
    gaps_out = 4
    col.active_border = rgb(${_hex_accent})
    col.inactive_border = rgb(${_hex_border})
}
misc {
    disable_hyprland_logo = true
    background_color = rgb(${_hex_root})
}
input {
    kb_layout = br
    kb_model = abnt2
    kb_options = numpad:mac
    repeat_rate = 50
    repeat_delay = 200
    touchpad {
        natural_scroll = true
        tap-to-click = true
    }
}
bind = SUPER, Return, exec, ${_term_script}
bind = CTRL ALT, T, exec, ${_term_script}
bind = SUPER, B, exec, ${_browser_script}
bind = SUPER, E, exec, ${_emacs_script}
bind = SUPER, F, exec, ${_files_script}
bind = SUPER, D, exec, ${_menu_script}
bind = SUPER, Tab, cyclenext
bind = ALT, Tab, cyclenext
bind = SUPER, M, fullscreen, 1
bind = SUPER, Q, killactive
bind = SUPER SHIFT, Q, exit
bind = SUPER, 1, workspace, 1
bind = SUPER, 2, workspace, 2
bind = SUPER, 3, workspace, 3
bind = SUPER, 4, workspace, 4
bind = SUPER, 5, workspace, 5
bind = SUPER, 6, workspace, 6
bind = SUPER, 7, workspace, 7
bind = SUPER, 8, workspace, 8
bind = SUPER, 9, workspace, 9
bind = SUPER SHIFT, 1, movetoworkspace, 1
bind = SUPER SHIFT, 2, movetoworkspace, 2
bind = SUPER SHIFT, 3, movetoworkspace, 3
bind = SUPER SHIFT, 4, movetoworkspace, 4
bind = SUPER SHIFT, 5, movetoworkspace, 5
bind = SUPER SHIFT, 6, movetoworkspace, 6
bind = SUPER SHIFT, 7, movetoworkspace, 7
bind = SUPER SHIFT, 8, movetoworkspace, 8
bind = SUPER SHIFT, 9, movetoworkspace, 9
EOF
			if [ "${_has_gtk3_bar}" -eq 1 ]; then
				cat << EOF >> "${_hypr_cfg}"
windowrulev2 = float, class:^(wwm-bar)$
windowrulev2 = pin, class:^(wwm-bar)$
windowrulev2 = noborder, class:^(wwm-bar)$
windowrulev2 = nofocus, class:^(wwm-bar)$
windowrulev2 = move 0 0, class:^(wwm-bar)$
windowrulev2 = float, title:^(wwm-bar)$
windowrulev2 = pin, title:^(wwm-bar)$
windowrulev2 = noborder, title:^(wwm-bar)$
windowrulev2 = nofocus, title:^(wwm-bar)$
windowrulev2 = move 0 0, title:^(wwm-bar)$
exec-once = sh -c 'env GDK_BACKEND=${_bar_gdk} WWM_TERM="${_term_script}" WWM_BROWSER="${_browser_script}" WWM_FILES="${_files_script}" WWM_EMACS="${_emacs_script}" WWM_MENU="${_menu_script}" WWM_FONT="${_ui_font}" WWM_SCHEME="${_scheme}" WWM_WM="hyprland" PYTHONDONTWRITEBYTECODE=1 python3 -B "${_bar_script}" >| "${_log_dir}/wwm-bar.log" 2>&1'
EOF
			fi
			_ret=0
			_exec_wayland "${_target_wm}" --config "${_hypr_cfg}" || _ret=$?
			rm -f "${_hypr_cfg}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		niri)
			_niri_cfg="${_run_dir}/niri-wm-$$.kdl"
			cat << EOF >| "${_niri_cfg}"
prefer-no-csd
layout {
    border {
        width 2
        active-color "${_c_accent}"
        inactive-color "${_c_border}"
    }
}
binds {
    Mod+Return { spawn "${_term_script}"; }
    Ctrl+Alt+T { spawn "${_term_script}"; }
    Mod+B { spawn "${_browser_script}"; }
    Mod+E { spawn "${_emacs_script}"; }
    Mod+F { spawn "${_files_script}"; }
    Mod+D { spawn "${_menu_script}"; }
    Mod+1 { focus-workspace 1; }
    Mod+2 { focus-workspace 2; }
    Mod+3 { focus-workspace 3; }
    Mod+4 { focus-workspace 4; }
    Mod+5 { focus-workspace 5; }
    Mod+6 { focus-workspace 6; }
    Mod+7 { focus-workspace 7; }
    Mod+8 { focus-workspace 8; }
    Mod+9 { focus-workspace 9; }
    Mod+Shift+1 { move-column-to-workspace 1; }
    Mod+Shift+2 { move-column-to-workspace 2; }
    Mod+Shift+3 { move-column-to-workspace 3; }
    Mod+Shift+4 { move-column-to-workspace 4; }
    Mod+Shift+5 { move-column-to-workspace 5; }
    Mod+Shift+6 { move-column-to-workspace 6; }
    Mod+Shift+7 { move-column-to-workspace 7; }
    Mod+Shift+8 { move-column-to-workspace 8; }
    Mod+Shift+9 { move-column-to-workspace 9; }
    Mod+Q { close-window; }
    Mod+Shift+Q { quit; }
}
window-rule {
    match app-id="^wwm-bar$"
    match title="^wwm-bar$"
    open-floating true
    open-focused false
}
EOF
			if [ "${_has_gtk3_bar}" -eq 1 ]; then
				printf 'spawn-at-startup "sh" "-c" "env GDK_BACKEND=%s WWM_TERM=%s WWM_BROWSER=%s WWM_FILES=%s WWM_EMACS=%s WWM_MENU=%s WWM_FONT=%s WWM_SCHEME=%s WWM_WM=niri PYTHONDONTWRITEBYTECODE=1 python3 -B %s >| %s/wwm-bar.log 2>&1"\n' \
					"${_bar_gdk}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_ui_font}" "${_scheme}" "${_bar_script}" "${_log_dir}" >> "${_niri_cfg}"
			fi
			_ret=0
			_exec_wayland niri --config "${_niri_cfg}" || _ret=$?
			rm -f "${_niri_cfg}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		wayfire)
			_wf_cfg="${_run_dir}/wayfire-wm-$$.ini"
			cat << EOF >| "${_wf_cfg}"
[core]
plugins = autostart command wm-actions resize move grid
close_top_view = <super> KEY_Q
[command]
binding_term = <super> KEY_ENTER
command_term = ${_term_script}
binding_browser = <super> KEY_B
command_browser = ${_browser_script}
binding_emacs = <super> KEY_E
command_emacs = ${_emacs_script}
binding_files = <super> KEY_F
command_files = ${_files_script}
binding_menu = <super> KEY_D
command_menu = ${_menu_script}
EOF
			if [ "${_has_gtk3_bar}" -eq 1 ]; then
				cat << EOF >> "${_wf_cfg}"
[autostart]
bar = sh -c 'env GDK_BACKEND=${_bar_gdk} WWM_TERM="${_term_script}" WWM_BROWSER="${_browser_script}" WWM_FILES="${_files_script}" WWM_EMACS="${_emacs_script}" WWM_MENU="${_menu_script}" WWM_FONT="${_ui_font}" WWM_SCHEME="${_scheme}" WWM_WM="wayfire" PYTHONDONTWRITEBYTECODE=1 python3 -B "${_bar_script}" >| "${_log_dir}/wwm-bar.log" 2>&1'
EOF
			fi
			_ret=0
			_exec_wayland wayfire -c "${_wf_cfg}" || _ret=$?
			rm -f "${_wf_cfg}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		dwl)
			_dwl_startup="${_run_dir}/dwl-startup-$$.sh"
			cat << EOF >| "${_dwl_startup}"
#!/usr/bin/env sh
if [ "${_has_gtk3_bar}" -eq 1 ]; then
	env GDK_BACKEND=${_bar_gdk} WWM_TERM="${_term_script}" WWM_BROWSER="${_browser_script}" WWM_FILES="${_files_script}" WWM_EMACS="${_emacs_script}" WWM_MENU="${_menu_script}" WWM_FONT="${_ui_font}" WWM_SCHEME="${_scheme}" WWM_WM="dwl" PYTHONDONTWRITEBYTECODE=1 python3 -B "${_bar_script}" >| "${_log_dir}/wwm-bar.log" 2>&1 &
fi
exec ${_wm_term}
EOF
			chmod 0755 "${_dwl_startup}"
			_ret=0
			_exec_wayland dwl -s "${_dwl_startup}" || _ret=$?
			rm -f "${_dwl_startup}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		hikari)
			_hikari_cfg="${_run_dir}/hikari-wm-$$.conf"
			cat << EOF >| "${_hikari_cfg}"
ui {
  border = 2
  gap = 4
  active = 0x${_hex_accent}
  inactive = 0x${_hex_border}
}
actions {
  terminal = "${_term_script}"
  browser = "${_browser_script}"
  emacs = "${_emacs_script}"
  files = "${_files_script}"
}
bindings {
  keyboard {
    "L+Return" = action-terminal
    "CA+t" = action-terminal
    "L+b" = action-browser
    "L+e" = action-emacs
    "L+f" = action-files
    "L+q" = view-quit
    "LS+q" = quit
  }
}
EOF
			_ret=0
			_exec_wayland hikari -c "${_hikari_cfg}" || _ret=$?
			rm -f "${_hikari_cfg}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		weston)
			_weston_cfg="${_run_dir}/weston-wm-$$.ini"
			cat << EOF >| "${_weston_cfg}"
[core]
xwayland=true
[shell]
background-color=0xff${_hex_root}
panel-position=top
[keyboard]
keymap_layout=br
keymap_model=abnt2
repeat-delay=200
repeat-rate=50
[launcher]
path=${_term_script}
[launcher]
path=${_browser_script}
[launcher]
path=${_emacs_script}
EOF
			_ret=0
			_exec_wayland weston --config="${_weston_cfg}" || _ret=$?
			rm -f "${_weston_cfg}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		cage)
			_ret=0
			if [ "${_wm_term}" = "foot -o dpi-aware=no" ]; then
				_exec_wayland cage -s -- foot -o dpi-aware=no || _ret=$?
			else
				_exec_wayland cage -s -- "${_wm_term}" || _ret=$?
			fi
			rm -f "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		*)
			rm -f "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_status_script}" "${_bar_script}" "${_wofi_css}" "${_rofi_theme}" "${_autotile_script}" 2> "/dev/null" || true
			if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
				_dsks_err "Compositor Wayland '${_target_wm}' não suportado pelo wwm."
			fi
			return 127
			;;
	esac
}
alias window-manager-wayland="window_manager_wayland" wwm="window_manager_wayland"

### --------------------------------
### X11 WINDOW MANAGERS
### --------------------------------
window_manager_x11() {
	_dsks_xwm_flavor=""
	_dsks_xwm_sel=""
	while [ "$#" -gt 0 ]; do
		case "$1" in
			-l|--list|--pipeline)
				_show_wm_pipeline "x11"
				unset _dsks_xwm_flavor _dsks_xwm_sel
				return 0
				;;
			-w|--wm)
				if [ "$#" -lt 2 ] || [ -z "${2:-}" ]; then
					_dsks_err "Opção '$1' requer o nome do gerenciador de janelas."
					unset _dsks_xwm_flavor _dsks_xwm_sel
					return 2
				fi
				_dsks_xwm_sel="$2"
				shift 2
				;;
			--wm=*)
				_dsks_xwm_sel="${1#--wm=}"
				if [ -z "${_dsks_xwm_sel}" ]; then
					_dsks_err "Opção '--wm=' requer o nome do gerenciador de janelas."
					unset _dsks_xwm_flavor _dsks_xwm_sel
					return 2
				fi
				shift
				;;
			--openbox|--cwm|--dwm|--fvwm3|--fvwm|--fluxbox|--icewm|--jwm|--pekwm|--twm)
				_dsks_xwm_sel="${1#--}"
				shift
				;;
			--matchbox|--matchbox-window-manager)
				_dsks_xwm_sel="matchbox-window-manager"
				shift
				;;
			-g|--gnome)    _dsks_xwm_flavor="gnome"; shift ;;
			-k|--kde)      _dsks_xwm_flavor="kde"; shift ;;
			-x|--xfce)     _dsks_xwm_flavor="xfce"; shift ;;
			-m|--mate)     _dsks_xwm_flavor="mate"; shift ;;
			-c|--cinnamon) _dsks_xwm_flavor="cinnamon"; shift ;;
			--lxqt)        _dsks_xwm_flavor="lxqt"; shift ;;
			--lxde)        _dsks_xwm_flavor="lxde"; shift ;;
			--budgie)      _dsks_xwm_flavor="budgie"; shift ;;
			--pantheon)    _dsks_xwm_flavor="pantheon"; shift ;;
			--deepin)      _dsks_xwm_flavor="deepin"; shift ;;
			--cosmic)      _dsks_xwm_flavor="cosmic"; shift ;;
			--)            shift; break ;;
			*)             break ;;
		esac
	done

	if [ "$#" -gt 0 ]; then
		unset _dsks_xwm_flavor _dsks_xwm_sel
		( unset EMACS_OS_MODE; start_session xorg "$@" )
		return $?
	fi

	if [ "${_dsks_xwm_sel}" = "ewm" ]; then
		_dsks_xwm_ef="${_dsks_xwm_flavor}"
		unset _dsks_xwm_flavor _dsks_xwm_sel
		_dsks_xwm_rc=0
		if [ -n "${_dsks_xwm_ef}" ]; then
			( unset EMACS_OS_MODE; emacs_window_manager_x11 "--${_dsks_xwm_ef}" ) || _dsks_xwm_rc=$?
		else
			( unset EMACS_OS_MODE; emacs_window_manager_x11 ) || _dsks_xwm_rc=$?
		fi
		unset _dsks_xwm_ef
		return "${_dsks_xwm_rc}"
	fi

	_dsks_xwm_rc=0
	(
		unset IFS
		unset EMACS_OS_MODE
		_dsks_xwm_run "${_dsks_xwm_flavor}" "${_dsks_xwm_sel}"
	) || _dsks_xwm_rc=$?
	unset _dsks_xwm_flavor _dsks_xwm_sel
	return "${_dsks_xwm_rc}"
}

_dsks_xwm_run() {
	_flavor="${1:-}"
	_selected_wm="${2:-}"
	if ! _has_exec_bin "startx" && ! _has_exec_bin "xinit"; then
		[ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ] && _dsks_err "Nenhum iniciador Xorg (xinit/startx) encontrado no PATH."
		return 127
	fi
	if ! _has_exec_bin "Xorg" && ! _has_exec_bin "X"; then
		[ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ] && _dsks_err "Servidor Xorg (Xorg/X) não encontrado no PATH."
		return 127
	fi

	_target_wm="${_selected_wm}" _fvwm_bin=""
	case "${_target_wm}" in
		fvwm3|fvwm)
			if [ "${_target_wm}" = "fvwm3" ] && _has_exec_bin "fvwm3"; then
				_fvwm_bin="$(command -v fvwm3 2> "/dev/null" || true)"
				[ -x "${_fvwm_bin}" ] || _fvwm_bin="fvwm3"
			elif _has_exec_bin "fvwm3"; then
				_fvwm_bin="$(command -v fvwm3 2> "/dev/null" || true)"
				[ -x "${_fvwm_bin}" ] || _fvwm_bin="fvwm3"
			elif _has_exec_bin "fvwm"; then
				_fvwm_bin="$(command -v fvwm 2> "/dev/null" || true)"
				[ -x "${_fvwm_bin}" ] || _fvwm_bin="fvwm"
			fi
			if [ -z "${_fvwm_bin}" ]; then
				if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
					_dsks_err "Gerenciador X11 '${_target_wm}' não está instalado."
				fi
				return 127
			fi
			_target_wm="${_fvwm_bin##*/}"
			;;
		matchbox)
			_target_wm="matchbox-window-manager"
			;;
	esac

	if [ -n "${_target_wm}" ]; then
		if [ "${_target_wm}" != "fvwm3" ] && [ "${_target_wm}" != "fvwm" ] && ! _has_exec_bin "${_target_wm}"; then
			if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
				_dsks_err "Gerenciador X11 '${_target_wm}' não está instalado."
			fi
			return 127
		fi
	else
		_x_cand=""
		_x_rest=""
		_x_rest="$(_get_x11_wm_pipeline | tr '\n\t' '  ')"
		while [ -n "${_x_rest}" ]; do
			case "${_x_rest}" in
				*" "*)
					_x_cand="${_x_rest%% *}"
					_x_rest="${_x_rest#* }"
					;;
				*)
					_x_cand="${_x_rest}"
					_x_rest=""
					;;
			esac
			[ -n "${_x_cand}" ] || continue
			if _has_exec_bin "${_x_cand}"; then
				_target_wm="${_x_cand}"
				case "${_x_cand}" in
					fvwm3|fvwm)
						_fvwm_bin="$(command -v "${_x_cand}" 2> "/dev/null" || true)"
						[ -x "${_fvwm_bin}" ] || _fvwm_bin="${_x_cand}"
						;;
				esac
				break
			fi
		done
	fi
	if [ -z "${_target_wm}" ]; then
		[ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ] && _dsks_err "Nenhum gerenciador de janelas X11 instalado no pipeline."
		return 127
	fi

	_X11_FLAVOR_OVERRIDE="${_flavor}"
	_x11_session_env "${_flavor}"
	_valid_theme="${XCURSOR_THEME:-Adwaita}"

	_scheme="${_RESOLVED_COLOR_SCHEME:-dark}"
	_c_root="#181b20" _c_bg="#1e222a" _c_panel="#2a2e38" _c_menu_bg="#1e222a" _c_fg="#ffffff" _c_muted="#9a9996" _c_dis="#5e5c64" _c_border="#3b404d" _c_accent="#3daee9" _c_urgent="#e05263"
	if [ "${_scheme}" = "light" ]; then
		_c_root="#f6f5f4"
		_c_bg="#f6f5f4"
		_c_panel="#ffffff"
		_c_menu_bg="#ffffff"
		_c_fg="#241f31"
		_c_muted="#5e5c64"
		_c_dis="#9a9996"
		_c_border="#cdc7c2"
	fi

	_ui_font="$(_resolve_desktop_font "${_flavor}")"

	_xwm_theme_dir="${HOME}/.local/share/themes/xwm-kiosk/openbox-3"
	mkdir -p "${_xwm_theme_dir}" 2> "/dev/null" || true
	cat << OTM >| "${_xwm_theme_dir}/themerc"
border.width: 2
border.color: ${_c_border}
padding.width: 8
padding.height: 5
window.handle.width: 0
window.client.padding.width: 0

window.active.border.color: ${_c_accent}
window.active.title.bg: flat solid
window.active.title.bg.color: ${_c_panel}
window.active.label.bg: flat solid
window.active.label.bg.color: ${_c_panel}
window.active.label.text.color: ${_c_fg}
window.active.handle.bg: flat solid
window.active.handle.bg.color: ${_c_panel}
window.active.grip.bg: flat solid
window.active.grip.bg.color: ${_c_accent}
window.active.button.unpressed.bg: parentrelative
window.active.button.unpressed.image.color: ${_c_fg}
window.active.button.pressed.bg: flat solid
window.active.button.pressed.bg.color: ${_c_accent}
window.active.button.pressed.image.color: #ffffff
window.active.button.hover.bg: flat solid
window.active.button.hover.bg.color: ${_c_accent}
window.active.button.hover.image.color: #ffffff
window.active.button.disabled.bg: parentrelative
window.active.button.disabled.image.color: ${_c_dis}
window.inactive.border.color: ${_c_border}
window.inactive.title.bg: flat solid
window.inactive.title.bg.color: ${_c_bg}
window.inactive.label.bg: flat solid
window.inactive.label.bg.color: ${_c_bg}
window.inactive.label.text.color: ${_c_muted}
window.inactive.handle.bg: flat solid
window.inactive.handle.bg.color: ${_c_bg}
window.inactive.grip.bg: flat solid
window.inactive.grip.bg.color: ${_c_panel}
window.inactive.button.unpressed.bg: parentrelative
window.inactive.button.unpressed.image.color: ${_c_muted}
window.inactive.button.pressed.bg: flat solid
window.inactive.button.pressed.bg.color: ${_c_border}
window.inactive.button.pressed.image.color: ${_c_fg}
window.inactive.button.hover.bg: flat solid
window.inactive.button.hover.bg.color: ${_c_border}
window.inactive.button.hover.image.color: ${_c_fg}
window.inactive.button.disabled.bg: parentrelative
window.inactive.button.disabled.image.color: ${_c_dis}
osd.border.width: 2
osd.border.color: ${_c_accent}
osd.bg: flat solid
osd.bg.color: ${_c_panel}
osd.label.bg: parentrelative
osd.label.text.color: ${_c_fg}
osd.hilight.bg: flat solid
osd.hilight.bg.color: ${_c_accent}
osd.unhilight.bg: flat solid
osd.unhilight.bg.color: ${_c_bg}
osd.button.unpressed.bg: flat solid
osd.button.unpressed.bg.color: ${_c_bg}
osd.button.unpressed.text.color: ${_c_fg}
osd.button.unpressed.border.color: ${_c_border}
osd.button.pressed.bg: flat solid
osd.button.pressed.bg.color: ${_c_accent}
osd.button.pressed.text.color: #ffffff
osd.button.pressed.border.color: ${_c_accent}
osd.button.focused.bg: flat solid
osd.button.focused.bg.color: ${_c_accent}
osd.button.focused.text.color: #ffffff
osd.button.focused.border.color: ${_c_accent}
menu.border.width: 2
menu.border.color: ${_c_border}
menu.title.bg: flat solid
menu.title.bg.color: ${_c_bg}
menu.title.text.color: ${_c_accent}
menu.items.bg: flat solid
menu.items.bg.color: ${_c_menu_bg}
menu.items.text.color: ${_c_fg}
menu.items.disabled.text.color: ${_c_dis}
menu.items.active.bg: flat solid
menu.items.active.bg.color: ${_c_accent}
menu.items.active.text.color: #ffffff
menu.separator.color: ${_c_border}
OTM

	_wm_x11_term="xterm"
	_t=""
	for _t in alacritty kitty xterm; do
		if command -v "${_t}" > "/dev/null" 2>&1; then
			_wm_x11_term="${_t}"
			break
		fi
	done

	_run_dir="${XDG_RUNTIME_DIR:-/tmp}"
	_term_script="${_run_dir}/xwm-term-$$.sh"
	_browser_script="${_run_dir}/xwm-browser-$$.sh"
	_files_script="${_run_dir}/xwm-files-$$.sh"
	_emacs_script="${_run_dir}/xwm-emacs-$$.sh"
	_menu_script="${_run_dir}/xwm-menu-$$.sh"
	_bar_script="${_run_dir}/xwm-bar-$$.py"
	_rofi_theme="${_run_dir}/xwm-rofi-$$.rasi"

	_has_gtk3_bar=0
	if command -v python3 > "/dev/null" 2>&1 && env PYTHONDONTWRITEBYTECODE=1 python3 -B -c 'import gi; gi.require_version("Gtk", "3.0"); from gi.repository import Gtk' > "/dev/null" 2>&1; then
		_has_gtk3_bar=1
		_generate_wwm_bar_script "${_bar_script}"
	fi

	cat << EOF >| "${_term_script}"
#!/usr/bin/env sh
exec ${_wm_x11_term} "\$@"
EOF
	chmod 0755 "${_term_script}"

	cat << 'EOF' >| "${_browser_script}"
#!/usr/bin/env sh
for _b in firefox chromium google-chrome-stable google-chrome brave-browser; do
	if command -v "${_b}" > "/dev/null" 2>&1; then
		exec "${_b}" "$@"
	fi
done
EOF
	chmod 0755 "${_browser_script}"

	cat << EOF >| "${_files_script}"
#!/usr/bin/env sh
for _fm in nautilus dolphin thunar pcmanfm caja nemo; do
	if command -v "\${_fm}" > "/dev/null" 2>&1; then
		exec "\${_fm}" "\$@"
	fi
done
exec ${_wm_x11_term} -e sh -c 'ls -la; exec sh'
EOF
	chmod 0755 "${_files_script}"

	cat << 'EOF' >| "${_emacs_script}"
#!/usr/bin/env sh
for _e in emacs-gtk+x11 emacs-x11 emacs-lucid emacs-gtk emacs-nw emacs; do
	if command -v "${_e}" > "/dev/null" 2>&1; then
		exec "${_e}" "$@"
	fi
done
EOF
	chmod 0755 "${_emacs_script}"

	_write_rofi_theme "${_rofi_theme}" "${_c_bg}" "${_c_panel}" "${_c_fg}" "${_c_border}" "${_c_accent}" "${_c_urgent}"

	cat << EOF >| "${_menu_script}"
#!/usr/bin/env sh
if command -v rofi > "/dev/null" 2>&1; then
	exec rofi -show drun -theme "${_rofi_theme}"
elif command -v dmenu_run > "/dev/null" 2>&1; then
	exec dmenu_run -nb "${_c_bg}" -nf "${_c_fg}" -sb "${_c_accent}" -sf "#ffffff"
else
	exec ${_wm_x11_term}
fi
EOF
	chmod 0755 "${_menu_script}"

	_X11_SESSION_BG_CMD=""
	if [ "${_has_gtk3_bar}" -eq 1 ]; then
		_X11_SESSION_BG_CMD="exec env GDK_BACKEND=x11 WWM_TERM=\"${_term_script}\" WWM_BROWSER=\"${_browser_script}\" WWM_FILES=\"${_files_script}\" WWM_EMACS=\"${_emacs_script}\" WWM_MENU=\"${_menu_script}\" WWM_FONT=\"${_ui_font}\" WWM_SCHEME=\"${_scheme}\" WWM_WM=\"${_target_wm}\" PYTHONDONTWRITEBYTECODE=1 python3 -B \"${_bar_script}\""
	fi

	_ret=0
	case "${_target_wm}" in
		openbox)
			_ob_menu_cfg="${_run_dir}/openbox-menu-$$.xml"
			_ob_wm_cfg="${_run_dir}/openbox-wm-$$.xml"
			_ob_cursor_overlay=""
			_prev_x11_cursor_overlay="${_X11_CURSOR_OVERLAY_DIR:-}"
			_ob_cursor_overlay="$(_prepare_openbox_cursor_overlay "${_valid_theme}" "${_run_dir}/xcursor-ob-$$")"
			if [ -n "${_ob_cursor_overlay}" ]; then
				export _X11_CURSOR_OVERLAY_DIR="${_ob_cursor_overlay}"
			else
				unset _X11_CURSOR_OVERLAY_DIR
			fi
			_generate_openbox_menu_xml "${_ob_menu_cfg}" "${_browser_script}" "${_term_script}" "${_files_script}" "${_emacs_script}" "${_wm_x11_term}"
			cat << EOF >| "${_ob_wm_cfg}"
<?xml version="1.0" encoding="UTF-8"?>
<openbox_config xmlns="http://openbox.org/3.4/rc">
  <theme>
    <name>xwm-kiosk</name>
    <titleLayout>NLIMC</titleLayout>
    <keepBorder>no</keepBorder>
    <animateIconify>no</animateIconify>
    <font place="ActiveWindow"><name>${_ui_font}</name><size>10</size><weight>Bold</weight><slant>Normal</slant></font>
    <font place="InactiveWindow"><name>${_ui_font}</name><size>10</size><weight>Normal</weight><slant>Normal</slant></font>
    <font place="MenuHeader"><name>${_ui_font}</name><size>10</size><weight>Bold</weight><slant>Normal</slant></font>
    <font place="MenuItem"><name>${_ui_font}</name><size>10</size><weight>Normal</weight><slant>Normal</slant></font>
    <font place="ActiveOnScreenDisplay"><name>${_ui_font}</name><size>10</size><weight>Bold</weight><slant>Normal</slant></font>
    <font place="InactiveOnScreenDisplay"><name>${_ui_font}</name><size>10</size><weight>Normal</weight><slant>Normal</slant></font>
  </theme>
  <margins>
    <top>32</top>
    <bottom>0</bottom>
    <left>0</left>
    <right>0</right>
  </margins>
  <mouse>
    <dragThreshold>1</dragThreshold>
    <doubleClickTime>500</doubleClickTime>
    <screenEdgeWarpTime>0</screenEdgeWarpTime>
    <screenEdgeWarpMouse>false</screenEdgeWarpMouse>
    <context name="Frame">
      <mousebind button="A-Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="A-Left" action="Drag"><action name="Move"/></mousebind>
      <mousebind button="A-Right" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="A-Right" action="Drag"><action name="Resize"/></mousebind>
    </context>
    <context name="Titlebar">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Move"/></mousebind>
      <mousebind button="Left" action="DoubleClick"><action name="ToggleMaximize"/></mousebind>
    </context>
    <context name="Top">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"><edge>top</edge></action></mousebind>
    </context>
    <context name="Bottom">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"><edge>bottom</edge></action></mousebind>
    </context>
    <context name="Left">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"><edge>left</edge></action></mousebind>
    </context>
    <context name="Right">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"><edge>right</edge></action></mousebind>
    </context>
    <context name="TLCorner">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"/></mousebind>
    </context>
    <context name="TRCorner">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"/></mousebind>
    </context>
    <context name="BLCorner">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"/></mousebind>
    </context>
    <context name="BRCorner">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"/></mousebind>
    </context>
    <context name="Handle">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"><edge>bottom</edge></action></mousebind>
    </context>
    <context name="BLGrip">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"/></mousebind>
    </context>
    <context name="BRGrip">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Drag"><action name="Resize"/></mousebind>
    </context>
    <context name="Iconify">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Click"><action name="Iconify"/></mousebind>
    </context>
    <context name="Maximize">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Click"><action name="ToggleMaximize"/></mousebind>
    </context>
    <context name="Close">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Left" action="Click"><action name="Close"/></mousebind>
    </context>
    <context name="Client">
      <mousebind button="Left" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Middle" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
      <mousebind button="Right" action="Press"><action name="Focus"/><action name="Raise"/></mousebind>
    </context>
    <context name="Root">
      <mousebind button="Middle" action="Press">
        <action name="ShowMenu"><menu>client-list-combined-menu</menu></action>
      </mousebind>
      <mousebind button="Right" action="Press">
        <action name="ShowMenu"><menu>root-menu</menu></action>
      </mousebind>
    </context>
  </mouse>
  <menu>
    <file>${_ob_menu_cfg}</file>
  </menu>
  <keyboard>
    <keybind key="W-Return"><action name="Execute"><command>${_term_script}</command></action></keybind>
    <keybind key="C-A-t"><action name="Execute"><command>${_term_script}</command></action></keybind>
    <keybind key="W-b"><action name="Execute"><command>${_browser_script}</command></action></keybind>
    <keybind key="W-e"><action name="Execute"><command>${_emacs_script}</command></action></keybind>
    <keybind key="W-f"><action name="Execute"><command>${_files_script}</command></action></keybind>
    <keybind key="W-m"><action name="ToggleMaximize"/></keybind>
    <keybind key="A-F4"><action name="Close"/></keybind>
    <keybind key="W-q"><action name="Close"/></keybind>
    <keybind key="A-Tab"><action name="NextWindow"/></keybind>
    <keybind key="W-Tab"><action name="NextWindow"/></keybind>
    <keybind key="W-1"><action name="GoToDesktop"><to>1</to></action></keybind>
    <keybind key="W-2"><action name="GoToDesktop"><to>2</to></action></keybind>
    <keybind key="W-3"><action name="GoToDesktop"><to>3</to></action></keybind>
    <keybind key="W-4"><action name="GoToDesktop"><to>4</to></action></keybind>
    <keybind key="W-5"><action name="GoToDesktop"><to>5</to></action></keybind>
    <keybind key="W-6"><action name="GoToDesktop"><to>6</to></action></keybind>
    <keybind key="W-7"><action name="GoToDesktop"><to>7</to></action></keybind>
    <keybind key="W-8"><action name="GoToDesktop"><to>8</to></action></keybind>
    <keybind key="W-9"><action name="GoToDesktop"><to>9</to></action></keybind>
    <keybind key="W-S-1"><action name="SendToDesktop"><to>1</to></action></keybind>
    <keybind key="W-S-2"><action name="SendToDesktop"><to>2</to></action></keybind>
    <keybind key="W-S-3"><action name="SendToDesktop"><to>3</to></action></keybind>
    <keybind key="W-S-4"><action name="SendToDesktop"><to>4</to></action></keybind>
    <keybind key="W-S-5"><action name="SendToDesktop"><to>5</to></action></keybind>
    <keybind key="W-S-6"><action name="SendToDesktop"><to>6</to></action></keybind>
    <keybind key="W-S-7"><action name="SendToDesktop"><to>7</to></action></keybind>
    <keybind key="W-S-8"><action name="SendToDesktop"><to>8</to></action></keybind>
    <keybind key="W-S-9"><action name="SendToDesktop"><to>9</to></action></keybind>
    <keybind key="W-S-q"><action name="Exit"/></keybind>
  </keyboard>
  <desktops>
    <number>1</number>
    <firstdesk>1</firstdesk>
    <names>
      <name>1</name>
    </names>
    <popupTime>0</popupTime>
  </desktops>
  <applications>
    <application name="wwm-bar">
      <decor>no</decor>
      <position><x>0</x><y>0</y></position>
      <desktop>all</desktop>
      <layer>above</layer>
      <skip_taskbar>yes</skip_taskbar>
      <skip_pager>yes</skip_pager>
      <focus>no</focus>
    </application>
    <application class="wwm-bar">
      <decor>no</decor>
      <position><x>0</x><y>0</y></position>
      <desktop>all</desktop>
      <layer>above</layer>
      <skip_taskbar>yes</skip_taskbar>
      <skip_pager>yes</skip_pager>
      <focus>no</focus>
    </application>
    <application class="Wwm-bar">
      <decor>no</decor>
      <position><x>0</x><y>0</y></position>
      <desktop>all</desktop>
      <layer>above</layer>
      <skip_taskbar>yes</skip_taskbar>
      <skip_pager>yes</skip_pager>
      <focus>no</focus>
    </application>
  </applications>
</openbox_config>
EOF
			_ret=0
			_exec_x11 openbox --config-file "${_ob_wm_cfg}" || _ret=$?
			if [ -n "${_prev_x11_cursor_overlay}" ]; then
				export _X11_CURSOR_OVERLAY_DIR="${_prev_x11_cursor_overlay}"
			else
				unset _X11_CURSOR_OVERLAY_DIR
			fi
			rm -rf "${_run_dir}/xcursor-ob-$$" 2> "/dev/null" || true
			rm -f "${_ob_menu_cfg}" "${_ob_wm_cfg}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_bar_script}" "${_rofi_theme}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		cwm)
			_cwm_cfg="${_run_dir}/cwmrc-wm-$$"
			cat << EOF >| "${_cwm_cfg}"
borderwidth 2
color activeborder "${_c_accent}"
color inactiveborder "${_c_border}"
color groupborder "${_c_accent}"
color urgencyborder "${_c_urgent}"
color menubg "${_c_bg}"
color menufg "${_c_fg}"
color font "${_c_fg}"
color selfont "#ffffff"
fontname "${_ui_font}:pixelsize=11:bold"
gap 32 0 0 0
ignore wwm-bar
sticky yes
autogroup 1 "xterm,XTerm"
autogroup 1 "emacs,Emacs"
bind-key 4-Return "${_term_script}"
bind-key CM-t "${_term_script}"
bind-key 4-b "${_browser_script}"
bind-key 4-e "${_emacs_script}"
bind-key 4-f "${_files_script}"
bind-key 4-m window-maximize
bind-key M-Tab window-cycle
bind-key 4-Tab window-cycle
bind-key 4-q window-close
bind-key M-F4 window-close
bind-key 4S-q quit
EOF
			_ret=0
			_exec_x11 cwm -c "${_cwm_cfg}" || _ret=$?
			rm -f "${_cwm_cfg}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_bar_script}" "${_rofi_theme}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		fvwm3|fvwm)
			_fvwm_cfg="${_run_dir}/fvwm-wm-$$.conf"
			cat << EOF >| "${_fvwm_cfg}"
DesktopSize 1x1
EwmhBaseStruts 0 0 32 0
Style * BorderWidth 2, HandleWidth 2
Style * HilightBorderColor ${_c_accent}, BorderColor ${_c_border}
Style * HilightFore ${_c_fg}, HilightBack ${_c_panel}
Style * ForeColor ${_c_muted}, BackColor ${_c_bg}
Style * Font "xft:${_ui_font}:size=10:bold"
Style "wwm-bar" !Title, !Borders, !Handles, Sticky, WindowListSkip, CirculateSkip, StaysOnTop, PositionPlacement 0 0, FixedPosition
Key Return A 4 Exec exec ${_term_script}
Key b A 4 Exec exec ${_browser_script}
Key e A 4 Exec exec ${_emacs_script}
Key f A 4 Exec exec ${_files_script}
Key m A 4 Maximize 100 100
Key Tab A 4 Next (AcceptsFocus) Focus
Key Tab A M Next (AcceptsFocus) Focus
Key q A 4 Close
Key F4 A M Close
Key q A 4S Quit
EOF
			_ret=0
			_exec_x11 "${_fvwm_bin}" -f "${_fvwm_cfg}" || _ret=$?
			rm -f "${_fvwm_cfg}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_bar_script}" "${_rofi_theme}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		fluxbox)
			_fb_dir="${_run_dir}/fluxbox-wm-$$"
			mkdir -p "${_fb_dir}"
			cat << EOF >| "${_fb_dir}/keys"
Mod4 Return :Exec ${_term_script}
Control Mod1 t :Exec ${_term_script}
Mod4 b :Exec ${_browser_script}
Mod4 e :Exec ${_emacs_script}
Mod4 f :Exec ${_files_script}
Mod4 m :Maximize
Mod1 Tab :NextWindow
Mod4 Tab :NextWindow
Mod4 q :Close
Mod1 F4 :Close
Mod4 Shift q :Exit
EOF
			cat << EOF >| "${_fb_dir}/overlay"
background: solid
background.color: ${_c_root}
window.borderWidth: 2
window.borderColor: ${_c_border}
window.title.focus.color: ${_c_panel}
window.title.unfocus.color: ${_c_bg}
window.label.focus.textColor: ${_c_fg}
window.label.unfocus.textColor: ${_c_muted}
window.frame.focusColor: ${_c_accent}
window.frame.unfocusColor: ${_c_border}
EOF
			cat << 'EOF' >| "${_fb_dir}/apps"
[app] (name=wwm-bar)
  [Sticky] {yes}
  [Layer] {AboveDock}
  [Deco] {NONE}
  [Position] (UPPERLEFT) {0 0}
[end]
[app] (class=wwm-bar)
  [Sticky] {yes}
  [Layer] {AboveDock}
  [Deco] {NONE}
  [Position] (UPPERLEFT) {0 0}
[end]
EOF
			cat << EOF >| "${_fb_dir}/init"
session.screen0.workspaces: 1
session.screen0.toolbar.visible: false
session.screen0.struts: 0,0,32,0
session.keyFile: ${_fb_dir}/keys
session.styleOverlay: ${_fb_dir}/overlay
session.appsFile: ${_fb_dir}/apps
EOF
			_ret=0
			_exec_x11 fluxbox -rc "${_fb_dir}/init" || _ret=$?
			rm -rf "${_fb_dir}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_bar_script}" "${_rofi_theme}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		icewm)
			_ice_dir="${_run_dir}/icewm-wm-$$"
			mkdir -p "${_ice_dir}"
			cat << EOF >| "${_ice_dir}/preferences"
WorkspaceNames=" 1 "
ShowTaskBar=0
BorderSizeX=2
BorderSizeY=2
DesktopBackgroundColor="${_c_root}"
ColorActiveTitleBar="${_c_panel}"
ColorNormalTitleBar="${_c_bg}"
ColorActiveTitleBarText="${_c_fg}"
ColorNormalTitleBarText="${_c_muted}"
ColorActiveBorder="${_c_accent}"
ColorNormalBorder="${_c_border}"
EOF
			cat << EOF >| "${_ice_dir}/keys"
key "Super+Return" ${_term_script}
key "Ctrl+Alt+t" ${_term_script}
key "Super+b" ${_browser_script}
key "Super+e" ${_emacs_script}
key "Super+f" ${_files_script}
EOF
			cat << 'EOF' >| "${_ice_dir}/winoptions"
wwm-bar.ignoreTaskBar: 1
wwm-bar.dTitleBar: 0
wwm-bar.dBorder: 0
wwm-bar.allWorkspaces: 1
EOF
			_ret=0
			ICEWM_PRIVCFG="${_ice_dir}" _exec_x11 icewm -c "${_ice_dir}/preferences" || _ret=$?
			rm -rf "${_ice_dir}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_bar_script}" "${_rofi_theme}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		jwm)
			_jwm_cfg="${_run_dir}/jwm-wm-$$.xml"
			cat << EOF >| "${_jwm_cfg}"
<?xml version="1.0"?>
<JWM>
  <Desktops width="1" height="1">
    <Background type="solid">${_c_root}</Background>
  </Desktops>
  <WindowStyle>
    <Font>${_ui_font}-10:bold</Font>
    <Width>2</Width>
    <Height>22</Height>
    <Foreground>${_c_muted}</Foreground>
    <Background>${_c_bg}</Background>
    <Outline>${_c_border}</Outline>
    <Active>
      <Foreground>${_c_fg}</Foreground>
      <Background>${_c_panel}</Background>
      <Outline>${_c_accent}</Outline>
    </Active>
  </WindowStyle>
  <Group>
    <Name>wwm-bar</Name>
    <Option>nolist</Option>
    <Option>noborder</Option>
    <Option>notitle</Option>
    <Option>sticky</Option>
    <Option>layer:above</Option>
  </Group>
  <Key mask="4" key="Return">exec:${_term_script}</Key>
  <Key mask="CA" key="t">exec:${_term_script}</Key>
  <Key mask="4" key="b">exec:${_browser_script}</Key>
  <Key mask="4" key="e">exec:${_emacs_script}</Key>
  <Key mask="4" key="f">exec:${_files_script}</Key>
  <Key mask="4" key="m">maximize</Key>
  <Key mask="A" key="Tab">next</Key>
  <Key mask="4" key="Tab">next</Key>
  <Key mask="4" key="q">close</Key>
  <Key mask="A" key="F4">close</Key>
  <Key mask="4S" key="q">exit</Key>
</JWM>
EOF
			_ret=0
			_exec_x11 jwm -f "${_jwm_cfg}" || _ret=$?
			rm -f "${_jwm_cfg}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_bar_script}" "${_rofi_theme}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		pekwm)
			_pekwm_dir="${_run_dir}/pekwm-wm-$$"
			mkdir -p "${_pekwm_dir}"
			cat << EOF >| "${_pekwm_dir}/config"
Files {
    Keys = "${_pekwm_dir}/keys"
    AutoProps = "${_pekwm_dir}/autoproperties"
}
Screen {
    Workspaces = "1"
    EdgeSize = "2"
    EdgeIndent = "True"
}
EOF
			cat << EOF >| "${_pekwm_dir}/keys"
Global {
    KeyPress = "Mod4 Return" { Actions = "Exec ${_term_script}" }
    KeyPress = "Ctrl Mod1 t" { Actions = "Exec ${_term_script}" }
    KeyPress = "Mod4 b" { Actions = "Exec ${_browser_script}" }
    KeyPress = "Mod4 e" { Actions = "Exec ${_emacs_script}" }
    KeyPress = "Mod4 f" { Actions = "Exec ${_files_script}" }
    KeyPress = "Mod4 m" { Actions = "Toggle Maximized True True" }
    KeyPress = "Mod1 Tab" { Actions = "NextFrame EndRaise" }
    KeyPress = "Mod4 Tab" { Actions = "NextFrame EndRaise" }
    KeyPress = "Mod4 q" { Actions = "Close" }
    KeyPress = "Mod4 Shift q" { Actions = "Exit" }
}
EOF
			cat << 'EOF' >| "${_pekwm_dir}/autoproperties"
Property = "wwm-bar,wwm-bar" {
    Titlebar = "False";
    Border = "False";
    Sticky = "True";
    Skip = "Taskbar FocusToggle";
    Layer = "AboveDock";
}
EOF
			_ret=0
			_exec_x11 pekwm --config "${_pekwm_dir}/config" || _ret=$?
			rm -rf "${_pekwm_dir}" "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_bar_script}" "${_rofi_theme}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		dwm|twm)
			_ret=0
			_exec_x11 "${_target_wm}" || _ret=$?
			rm -f "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_bar_script}" "${_rofi_theme}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		matchbox|matchbox-window-manager)
			_ret=0
			_exec_x11 sh -c '(command -v xterm > "/dev/null" 2>&1 && xterm &); exec matchbox-window-manager' || _ret=$?
			rm -f "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_bar_script}" "${_rofi_theme}" 2> "/dev/null" || true
			return "${_ret}"
			;;
		*)
			rm -f "${_term_script}" "${_browser_script}" "${_files_script}" "${_emacs_script}" "${_menu_script}" "${_bar_script}" "${_rofi_theme}" 2> "/dev/null" || true
			if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
				_dsks_err "Gerenciador X11 '${_target_wm}' não suportado pelo xwm."
			fi
			return 127
			;;
	esac
}
alias window-manager-x11="window_manager_x11" xwm="window_manager_x11"

### --------------------------------
### WINDOW MANAGER ENTRYPOINT
### --------------------------------
window_manager() {
	(
		export _SHELL_DISPATCH_PROBE=1
		_dispatch_display_server "window-manager" "$@"
	)
}
alias window-manager="window_manager" wm="window_manager" win="window_manager" win-man="window_manager" window="window_manager"
# shellcheck disable=SC2034
_SHELL_DESKTOP_SESSION_LOADED=1
