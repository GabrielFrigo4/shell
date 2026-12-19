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
		"/usr/local/share/shell/library/desktop" \
		"${HOME:+${HOME}/.local/share/shell/library/desktop}" \
		"${HOME:+${HOME}/.config/shell/library/desktop}" \
		"${HOME:+${HOME}/.shell/library/desktop}" \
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

_dsks_load_common() {
	if [ -n "${_SHELL_DESKTOP_COMMON_LOADED:-}" ] && command -v _dsk_py_raw > "/dev/null" 2>&1; then
		return 0
	fi
	for _dsks_cc in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/desktop/common.sh}" \
		"${_repo:+${_repo}/library/desktop/common.sh}" \
		"/usr/local/share/shell/library/desktop/common.sh" \
		"${HOME:+${HOME}/.local/share/shell/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.config/shell/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.shell/library/desktop/common.sh}" \
		"./library/desktop/common.sh"; do
		if [ -n "${_dsks_cc}" ] && [ -f "${_dsks_cc}" ]; then
			# shellcheck disable=SC2034
			_DSK_DIR="$(cd "${_dsks_cc%/common.sh}" 2> "/dev/null" && pwd || printf '%s' "${_dsks_cc%/common.sh}")"
			# shellcheck disable=SC1090
			. "${_dsks_cc}" || {
				unset _dsks_cc
				return 1
			}
			unset _dsks_cc
			return 0
		fi
	done
	unset _dsks_cc
	_dsks_err "Ponte comum 'library/desktop/common.sh' não encontrada."
	return 1
}

_dsks_ensure_py_bridge() {
	_dsks_load_common || return 1
	_dsk_ensure_python3 || return 1
	if [ -z "${_DSK_DIR:-}" ] || [ ! -d "${_DSK_DIR}/_desktop" ]; then
		_DSK_DIR="$(_dsk_py_dir || true)"
		if [ -z "${_DSK_DIR}" ]; then
			_dsks_err "Módulo interno '_desktop' não encontrado em library/desktop."
			return 1
		fi
	fi
	return 0
}

_dsks_runtime_dir() {
	_dsks_rd="${XDG_RUNTIME_DIR:-/tmp}"
	if [ -d "${_dsks_rd}" ] && [ -w "${_dsks_rd}" ]; then
		printf '%s\n' "${_dsks_rd}"
	else
		printf '/tmp\n'
	fi
	unset _dsks_rd
}

_dsks_mktemp_dir() {
	_dsks_mb="${1:-/tmp}"
	_dsks_mp="${2:-wwm-session-}"
	if command -v mktemp > "/dev/null" 2>&1; then
		if ( umask 0077 && command mktemp -d "${_dsks_mb}/${_dsks_mp}XXXXXX" ) 2> "/dev/null"; then
			unset _dsks_mb _dsks_mp
			return 0
		fi
	fi
	_dsk_py_raw session mkdtemp -- "${_dsks_mb}" "${_dsks_mp}"
	_dsks_mr=$?
	unset _dsks_mb _dsks_mp
	return "${_dsks_mr}"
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

	case "${_target_wm}" in
		sway|labwc|river|Hyprland|hyprland|niri|wayfire|dwl|hikari|weston|cage) ;;
		*)
			if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
				_dsks_err "Compositor Wayland '${_target_wm}' não suportado pelo wwm."
			fi
			return 127
			;;
	esac

	_dsks_ensure_py_bridge || return 1

	_WAYLAND_FLAVOR_OVERRIDE="${_flavor}"
	_wayland_session_env "${_flavor}"

	_scheme="${_RESOLVED_COLOR_SCHEME:-dark}"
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

	_xw_flag=""
	_has_exec_bin "Xwayland" && _xw_flag="--has-xwayland"
	_bg_flag=""
	command -v swaybg > "/dev/null" 2>&1 && _bg_flag="--has-swaybg"

	_run_dir="$(_dsks_runtime_dir)"
	_work=""
	trap 'if [ -n "${_work:-}" ]; then command rm -rf -- "${_work}" 2> "/dev/null" || true; fi' EXIT INT TERM
	_work="$(_dsks_mktemp_dir "${_run_dir}" "wwm-session-")" || return 1

	_dsk_py_raw session render-wayland -- \
		--work-dir "${_work}" \
		--wm="${_target_wm}" \
		--scheme="${_scheme}" \
		--ui-font="${_ui_font}" \
		--cursor-theme="${_cur_theme}" \
		--cursor-size="${_cur_size}" \
		--wm-term="${_wm_term}" \
		--log-dir "${_log_dir}" \
		--dsk-dir "${_DSK_DIR:-}" \
		--python-bin "${_DSK_PY:-python3}" \
		--gtk3="${_SESSION_GTK3_MODE:-auto}" \
		${_xw_flag:+"${_xw_flag}"} \
		${_bg_flag:+"${_bg_flag}"} || return $?

	_ret=0
	case "${_target_wm}" in
		sway)              _exec_wayland sway -c "${_work}/sway.conf" || _ret=$? ;;
		labwc)             _exec_wayland labwc -C "${_work}/labwc" || _ret=$? ;;
		river)             _exec_wayland river -c "${_work}/river.sh" || _ret=$? ;;
		Hyprland|hyprland) _exec_wayland "${_target_wm}" --config "${_work}/hyprland.conf" || _ret=$? ;;
		niri)              _exec_wayland niri --config "${_work}/niri.kdl" || _ret=$? ;;
		wayfire)           _exec_wayland wayfire -c "${_work}/wayfire.ini" || _ret=$? ;;
		dwl)               _exec_wayland dwl -s "${_work}/dwl-startup.sh" || _ret=$? ;;
		hikari)            _exec_wayland hikari -c "${_work}/hikari.conf" || _ret=$? ;;
		weston)            _exec_wayland weston --config="${_work}/weston.ini" || _ret=$? ;;
		cage)
			if [ "${_wm_term}" = "foot -o dpi-aware=no" ]; then
				_exec_wayland cage -s -- foot -o dpi-aware=no || _ret=$?
			else
				_exec_wayland cage -s -- "${_wm_term}" || _ret=$?
			fi
			;;
	esac
	command rm -rf -- "${_work}" 2> "/dev/null" || true
	_work=""
	return "${_ret}"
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

	case "${_target_wm}" in
		openbox|cwm|fvwm3|fvwm|fluxbox|icewm|jwm|pekwm|dwm|twm|matchbox|matchbox-window-manager) ;;
		*)
			if [ "${_SHELL_DISPATCH_PROBE:-0}" != "1" ]; then
				_dsks_err "Gerenciador X11 '${_target_wm}' não suportado pelo xwm."
			fi
			return 127
			;;
	esac

	_dsks_ensure_py_bridge || return 1

	_X11_FLAVOR_OVERRIDE="${_flavor}"
	_x11_session_env "${_flavor}"
	_valid_theme="${XCURSOR_THEME:-Adwaita}"
	_scheme="${_RESOLVED_COLOR_SCHEME:-dark}"
	_ui_font="$(_resolve_desktop_font "${_flavor}")"

	_wm_x11_term="xterm"
	_t=""
	for _t in alacritty kitty xterm; do
		if command -v "${_t}" > "/dev/null" 2>&1; then
			_wm_x11_term="${_t}"
			break
		fi
	done

	_run_dir="$(_dsks_runtime_dir)"
	_work=""
	trap 'if [ -n "${_work:-}" ]; then command rm -rf -- "${_work}" 2> "/dev/null" || true; fi' EXIT INT TERM
	_work="$(_dsks_mktemp_dir "${_run_dir}" "xwm-session-")" || return 1

	_dsk_py_raw session render-x11 -- \
		--work-dir "${_work}" \
		--wm="${_target_wm}" \
		--scheme="${_scheme}" \
		--ui-font="${_ui_font}" \
		--wm-term="${_wm_x11_term}" \
		--dsk-dir "${_DSK_DIR:-}" \
		--python-bin "${_DSK_PY:-python3}" \
		--home "${HOME:-}" \
		--gtk3="${_SESSION_GTK3_MODE:-auto}" || return $?

	_X11_SESSION_BG_CMD=""
	if [ -x "${_work}/bar-launch.sh" ]; then
		_X11_SESSION_BG_CMD="exec $(_dsks_sh_quote "${_work}/bar-launch.sh")"
	fi

	_ret=0
	case "${_target_wm}" in
		openbox)
			_ob_cursor_overlay="$(_prepare_openbox_cursor_overlay "${_valid_theme}" "${_work}/xcursor-ob")"
			(
				if [ -n "${_ob_cursor_overlay}" ]; then
					export _X11_CURSOR_OVERLAY_DIR="${_ob_cursor_overlay}"
				else
					unset _X11_CURSOR_OVERLAY_DIR
				fi
				_exec_x11 openbox --config-file "${_work}/openbox/rc.xml"
			) || _ret=$?
			;;
		cwm)
			_exec_x11 cwm -c "${_work}/cwmrc" || _ret=$?
			;;
		fvwm3|fvwm)
			_exec_x11 "${_fvwm_bin}" -f "${_work}/fvwm.conf" || _ret=$?
			;;
		fluxbox)
			_exec_x11 fluxbox -rc "${_work}/fluxbox/init" || _ret=$?
			;;
		icewm)
			(
				export ICEWM_PRIVCFG="${_work}/icewm"
				_exec_x11 icewm -c "${_work}/icewm/preferences"
			) || _ret=$?
			;;
		jwm)
			_exec_x11 jwm -f "${_work}/jwm.xml" || _ret=$?
			;;
		pekwm)
			_exec_x11 pekwm --config "${_work}/pekwm/config" || _ret=$?
			;;
		dwm|twm)
			_exec_x11 "${_target_wm}" || _ret=$?
			;;
		matchbox|matchbox-window-manager)
			_exec_x11 sh -c '(command -v xterm > "/dev/null" 2>&1 && xterm &); exec matchbox-window-manager' || _ret=$?
			;;
	esac
	command rm -rf -- "${_work}" 2> "/dev/null" || true
	_work=""
	return "${_ret}"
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
