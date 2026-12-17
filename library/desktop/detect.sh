# ----------------------------------------------------------------
# Library: Desktop Environment, Theme & Window Manager Detection
# ----------------------------------------------------------------

### --------------------------------
### INTERNAL DETECTION HELPERS
### --------------------------------
_dskd_has_bin() {
	PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v "$1" > "/dev/null" 2>&1
}

_dskd_has_any_bin() {
	for _dskd_hb in "$@"; do
		if PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v "${_dskd_hb}" > "/dev/null" 2>&1; then
			unset _dskd_hb
			return 0
		fi
	done
	unset _dskd_hb
	return 1
}

_dskd_lower() {
	printf '%s\n' "$1" | command tr '[:upper:]' '[:lower:]'
}

_dskd_match_full_de() {
	_dskd_md_low="$(_dskd_lower "$1")"
	case "${_dskd_md_low}" in
		*kde*|*plasma*) printf 'kde\n' ;;
		*gnome*)        printf 'gnome\n' ;;
		*mate*)         printf 'mate\n' ;;
		*cinnamon*)     printf 'cinnamon\n' ;;
		*xfce*)         printf 'xfce\n' ;;
		*lxqt*)         printf 'lxqt\n' ;;
		*lxde*)         printf 'lxde\n' ;;
		*budgie*)       printf 'budgie\n' ;;
		*pantheon*)     printf 'pantheon\n' ;;
		*deepin*|*dde*) printf 'deepin\n' ;;
		*cosmic*)       printf 'cosmic\n' ;;
		*)
			unset _dskd_md_low
			return 1
			;;
	esac
	unset _dskd_md_low
	return 0
}

_dskd_match_de_string() {
	if _dskd_match_full_de "$1"; then
		return 0
	fi
	_dskd_md_wm="$(_dskd_lower "$1")"
	case "${_dskd_md_wm}" in
		*sway*)                                         printf 'sway\n' ;;
		*hyprland*)                                     printf 'hyprland\n' ;;
		*river*)                                        printf 'river\n' ;;
		*labwc*)                                        printf 'labwc\n' ;;
		*cage*)                                         printf 'cage\n' ;;
		*niri*)                                         printf 'niri\n' ;;
		*wayfire*)                                      printf 'wayfire\n' ;;
		*dwl*)                                          printf 'dwl\n' ;;
		*hikari*)                                       printf 'hikari\n' ;;
		*weston*)                                       printf 'weston\n' ;;
		*openbox*)                                      printf 'openbox\n' ;;
		*cwm*)                                          printf 'cwm\n' ;;
		*fluxbox*)                                      printf 'fluxbox\n' ;;
		*icewm*)                                        printf 'icewm\n' ;;
		*jwm*)                                          printf 'jwm\n' ;;
		*pekwm*)                                        printf 'pekwm\n' ;;
		*twm*)                                          printf 'twm\n' ;;
		*matchbox*)                                     printf 'matchbox\n' ;;
		*i3*|*bspwm*|*dwm*|*fvwm*|*xmonad*|*qtile*|*wm*) printf 'wm\n' ;;
		*)
			unset _dskd_md_wm
			return 1
			;;
	esac
	unset _dskd_md_wm
	return 0
}

_dskd_pgrep_x() {
	_dskd_px_uid="$1"
	shift
	for _dskd_px_name in "$@"; do
		if [ -n "${_dskd_px_uid}" ]; then
			if pgrep -u "${_dskd_px_uid}" -x "${_dskd_px_name}" > "/dev/null" 2>&1; then
				unset _dskd_px_uid _dskd_px_name
				return 0
			fi
		else
			if pgrep -x "${_dskd_px_name}" > "/dev/null" 2>&1; then
				unset _dskd_px_uid _dskd_px_name
				return 0
			fi
		fi
	done
	unset _dskd_px_uid _dskd_px_name
	return 1
}

_dskd_probe_full_de_proc() {
	_dskd_pr_uid="${1:-}"
	if _dskd_pgrep_x "${_dskd_pr_uid}" plasmashell kwin_wayland kwin_x11; then
		printf 'kde\n'
	elif _dskd_pgrep_x "${_dskd_pr_uid}" gnome-shell; then
		printf 'gnome\n'
	elif _dskd_pgrep_x "${_dskd_pr_uid}" mate-session; then
		printf 'mate\n'
	elif _dskd_pgrep_x "${_dskd_pr_uid}" cinnamon; then
		printf 'cinnamon\n'
	elif _dskd_pgrep_x "${_dskd_pr_uid}" xfce4-session; then
		printf 'xfce\n'
	elif _dskd_pgrep_x "${_dskd_pr_uid}" lxqt-session; then
		printf 'lxqt\n'
	elif _dskd_pgrep_x "${_dskd_pr_uid}" lxsession; then
		printf 'lxde\n'
	elif _dskd_pgrep_x "${_dskd_pr_uid}" budgie-wm budgie-panel; then
		printf 'budgie\n'
	elif _dskd_pgrep_x "${_dskd_pr_uid}" gala wingpanel; then
		printf 'pantheon\n'
	elif _dskd_pgrep_x "${_dskd_pr_uid}" dde-desktop deepin-wm; then
		printf 'deepin\n'
	elif _dskd_pgrep_x "${_dskd_pr_uid}" cosmic-comp cosmic-session; then
		printf 'cosmic\n'
	else
		unset _dskd_pr_uid
		return 1
	fi
	unset _dskd_pr_uid
	return 0
}

_dskd_probe_wm_proc() {
	for _dskd_pw_name in sway river labwc cage niri wayfire dwl hikari weston openbox cwm dwm fluxbox icewm jwm pekwm twm; do
		if pgrep -x "${_dskd_pw_name}" > "/dev/null" 2>&1; then
			printf '%s\n' "${_dskd_pw_name}"
			unset _dskd_pw_name
			return 0
		fi
	done
	unset _dskd_pw_name
	if pgrep -x Hyprland > "/dev/null" 2>&1 || pgrep -x hyprland > "/dev/null" 2>&1; then
		printf 'hyprland\n'
	elif pgrep -x fvwm3 > "/dev/null" 2>&1 || pgrep -x fvwm > "/dev/null" 2>&1; then
		printf 'fvwm\n'
	elif pgrep -x matchbox-window-manager > "/dev/null" 2>&1; then
		printf 'matchbox\n'
	else
		return 1
	fi
	return 0
}

_dskd_has_share_dir() {
	[ -d "/usr/share/$1" ] || [ -d "/usr/local/share/$1" ]
}

_dskd_probe_installed_de() {
	if _dskd_has_any_bin plasmashell startplasma-wayland startplasma-x11 || _dskd_has_share_dir plasma; then
		printf 'kde\n'
	elif _dskd_has_any_bin gnome-shell gnome-session || _dskd_has_share_dir gnome-shell; then
		printf 'gnome\n'
	elif _dskd_has_any_bin mate-session || _dskd_has_share_dir mate; then
		printf 'mate\n'
	elif _dskd_has_any_bin cinnamon cinnamon-session || _dskd_has_share_dir cinnamon; then
		printf 'cinnamon\n'
	elif _dskd_has_any_bin xfce4-session || _dskd_has_share_dir xfce4; then
		printf 'xfce\n'
	elif _dskd_has_any_bin lxqt-session || _dskd_has_share_dir lxqt; then
		printf 'lxqt\n'
	elif _dskd_has_any_bin lxsession startlxde || _dskd_has_share_dir lxde; then
		printf 'lxde\n'
	elif _dskd_has_any_bin budgie-desktop budgie-wm || _dskd_has_share_dir budgie-desktop; then
		printf 'budgie\n'
	elif _dskd_has_any_bin gala wingpanel || _dskd_has_share_dir pantheon; then
		printf 'pantheon\n'
	elif _dskd_has_any_bin dde-desktop dde-session || _dskd_has_share_dir dde; then
		printf 'deepin\n'
	elif _dskd_has_any_bin cosmic-session cosmic-comp || _dskd_has_share_dir cosmic; then
		printf 'cosmic\n'
	else
		return 1
	fi
	return 0
}

_dskd_read_kde_config() {
	if _dskd_has_bin kreadconfig6; then
		kreadconfig6 "$@" 2> "/dev/null" || true
	elif _dskd_has_bin kreadconfig5; then
		kreadconfig5 "$@" 2> "/dev/null" || true
	fi
}

_dskd_read_gsettings() {
	command gsettings get "$1" "$2" 2> "/dev/null" | command tr -d "'" || true
}

_dskd_ui_call() {
	_dskd_uc_fn="$1"
	shift
	if command -v "${_dskd_uc_fn}" > "/dev/null" 2>&1; then
		"${_dskd_uc_fn}" "$@"
	else
		printf '%s\n' "$*"
	fi
	unset _dskd_uc_fn
}

### --------------------------------
### DETECT DESKTOP ENVIRONMENT
### --------------------------------
_detect_desktop_environment() {
	if [ -n "${_DETECTED_DESKTOP_ENV+x}" ]; then
		printf '%s\n' "${_DETECTED_DESKTOP_ENV}"
		return 0
	fi
	if [ -n "${_SHELL_CACHE_DIR:-}" ] && [ -f "${_SHELL_CACHE_DIR}/desktop_env" ] && command -v _cache_read > "/dev/null" 2>&1; then
		_DETECTED_DESKTOP_ENV="$(_cache_read "desktop_env")"
		printf '%s\n' "${_DETECTED_DESKTOP_ENV}"
		return 0
	fi

	_dskd_de_raw="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-}}"
	_DETECTED_DESKTOP_ENV=""
	if [ -n "${_dskd_de_raw}" ]; then
		_DETECTED_DESKTOP_ENV="$(_dskd_match_de_string "${_dskd_de_raw}" || true)"
	fi
	if [ -z "${_DETECTED_DESKTOP_ENV}" ] && _dskd_has_bin pgrep; then
		_DETECTED_DESKTOP_ENV="$(_dskd_probe_full_de_proc || _dskd_probe_wm_proc || true)"
	fi
	[ -z "${_DETECTED_DESKTOP_ENV}" ] && _DETECTED_DESKTOP_ENV="unknown"

	if [ -n "${_SHELL_CACHE_DIR:-}" ] && command -v _cache_write > "/dev/null" 2>&1; then
		_cache_write "desktop_env" "${_DETECTED_DESKTOP_ENV}"
	fi
	unset _dskd_de_raw
	printf '%s\n' "${_DETECTED_DESKTOP_ENV}"
}

### --------------------------------
### DETECT COLOR SCHEME
### --------------------------------
_detect_color_scheme() {
	if [ -n "${1:-}" ]; then
		_dskd_cs_flavor="$1"
	else
		_dskd_cs_flavor="$(_detect_desktop_theme 2> "/dev/null" || true)"
	fi
	_dskd_cs_scheme=""
	_dskd_cs_cfg="${XDG_CONFIG_HOME:-${HOME}/.config}"

	if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && _dskd_has_bin gdbus; then
		_dskd_cs_portal="$(gdbus call --session --dest org.freedesktop.portal.Desktop \
			--object-path /org/freedesktop/portal/desktop \
			--method org.freedesktop.portal.Settings.Read \
			"org.freedesktop.appearance" "color-scheme" 2> "/dev/null" || true)"
		case "${_dskd_cs_portal}" in
			*uint32\ 1*) _dskd_cs_scheme="dark" ;;
			*uint32\ 2*) _dskd_cs_scheme="light" ;;
		esac
	fi

	if [ -z "${_dskd_cs_scheme}" ] && { [ "${_dskd_cs_flavor}" = "kde" ] || [ "${_dskd_cs_flavor}" = "lxqt" ] || [ -z "${_dskd_cs_flavor}" ]; }; then
		_dskd_cs_kde="$(_dskd_read_kde_config --group General --key ColorScheme)"
		_dskd_cs_laf="$(_dskd_read_kde_config --group KDE --key LookAndFeelPackage)"
		if [ -f "${_dskd_cs_cfg}/kdeglobals" ]; then
			if [ -z "${_dskd_cs_kde}" ]; then
				_dskd_cs_kde="$(command sed -n 's/^[Cc]olor[Ss]cheme=//p' "${_dskd_cs_cfg}/kdeglobals" 2> "/dev/null" | command head -n 1 || true)"
			fi
			if [ -z "${_dskd_cs_laf}" ]; then
				_dskd_cs_laf="$(command sed -n 's/^[Ll]ook[Aa]nd[Ff]eel[Pp]ackage=//p' "${_dskd_cs_cfg}/kdeglobals" 2> "/dev/null" | command head -n 1 || true)"
			fi
		fi
		case "${_dskd_cs_kde}" in
			*[Dd]ark*)                              _dskd_cs_scheme="dark" ;;
			*[Ll]ight*|Breeze|breeze|BreezeClassic) _dskd_cs_scheme="light" ;;
		esac
		if [ -z "${_dskd_cs_scheme}" ] && [ -n "${_dskd_cs_laf}" ]; then
			case "${_dskd_cs_laf}" in
				*breezedark*|*[Dd]ark*)             _dskd_cs_scheme="dark" ;;
				org.kde.breeze.desktop|*[Ll]ight*)  _dskd_cs_scheme="light" ;;
			esac
		fi
	fi

	if [ -z "${_dskd_cs_scheme}" ] && [ "${_dskd_cs_flavor}" = "cosmic" ] && [ -f "${_dskd_cs_cfg}/cosmic/com.system76.CosmicTheme.Mode/v1/is_dark" ]; then
		case "$(command cat "${_dskd_cs_cfg}/cosmic/com.system76.CosmicTheme.Mode/v1/is_dark" 2> "/dev/null" || true)" in
			true)  _dskd_cs_scheme="dark" ;;
			false) _dskd_cs_scheme="light" ;;
		esac
	fi

	if [ -z "${_dskd_cs_scheme}" ] && [ "${_dskd_cs_flavor}" = "xfce" ] && _dskd_has_bin xfconf-query; then
		_dskd_cs_xfce="$(xfconf-query -c xsettings -p /Net/ThemeName 2> "/dev/null" || true)"
		case "${_dskd_cs_xfce}" in
			*[Dd]ark*) _dskd_cs_scheme="dark" ;;
			?*)        _dskd_cs_scheme="light" ;;
		esac
	fi

	if [ -z "${_dskd_cs_scheme}" ] && _dskd_has_bin gsettings; then
		_dskd_cs_gs="$(_dskd_read_gsettings org.gnome.desktop.interface color-scheme)"
		case "${_dskd_cs_gs}" in
			*prefer-dark*)  _dskd_cs_scheme="dark" ;;
			*prefer-light*) _dskd_cs_scheme="light" ;;
		esac
		if [ -z "${_dskd_cs_scheme}" ] && [ "${_dskd_cs_flavor}" = "cinnamon" ]; then
			_dskd_cs_gtk="$(_dskd_read_gsettings org.cinnamon.desktop.interface gtk-theme)"
			case "${_dskd_cs_gtk}" in
				*[Dd]ark*) _dskd_cs_scheme="dark" ;;
				?*)        _dskd_cs_scheme="light" ;;
			esac
		elif [ -z "${_dskd_cs_scheme}" ] && [ "${_dskd_cs_flavor}" = "mate" ]; then
			_dskd_cs_gtk="$(_dskd_read_gsettings org.mate.interface gtk-theme)"
			case "${_dskd_cs_gtk}" in
				*[Dd]ark*) _dskd_cs_scheme="dark" ;;
				?*)        _dskd_cs_scheme="light" ;;
			esac
		fi
		if [ -z "${_dskd_cs_scheme}" ]; then
			case "${_dskd_cs_gs}" in
				*default*) _dskd_cs_scheme="light" ;;
			esac
		fi
	fi

	if [ -z "${_dskd_cs_scheme}" ] && [ -f "${_dskd_cs_cfg}/kdeglobals" ]; then
		if command grep -qiE "^ColorScheme=.*Dark|^LookAndFeelPackage=.*[Dd]ark" "${_dskd_cs_cfg}/kdeglobals" 2> "/dev/null"; then
			_dskd_cs_scheme="dark"
		elif command grep -qiE "^ColorScheme=.*(Light|Breeze$)|^LookAndFeelPackage=org\.kde\.breeze\.desktop" "${_dskd_cs_cfg}/kdeglobals" 2> "/dev/null"; then
			_dskd_cs_scheme="light"
		fi
	fi

	[ -z "${_dskd_cs_scheme}" ] && _dskd_cs_scheme="dark"
	# shellcheck disable=SC2034
	_DETECTED_COLOR_SCHEME="${_dskd_cs_scheme}"
	printf '%s\n' "${_dskd_cs_scheme}"
	unset _dskd_cs_flavor _dskd_cs_scheme _dskd_cs_cfg _dskd_cs_portal _dskd_cs_kde _dskd_cs_laf _dskd_cs_xfce _dskd_cs_gs _dskd_cs_gtk
}

### --------------------------------
### DETECT DESKTOP THEME FLAVOR
### --------------------------------
_detect_desktop_theme() {
	if [ -n "${1:-}" ]; then
		case "$1" in
			kde|gnome|mate|cinnamon|xfce|lxqt|lxde|budgie|pantheon|deepin|cosmic|adwaita)
				printf '%s\n' "$1"
				return 0
				;;
		esac
	elif [ -n "${_DETECTED_DESKTOP_THEME:-}" ]; then
		printf '%s\n' "${_DETECTED_DESKTOP_THEME}"
		return 0
	fi

	_dskd_dt_raw="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-}}"
	if [ -n "${_dskd_dt_raw}" ] && _dskd_match_full_de "${_dskd_dt_raw}"; then
		unset _dskd_dt_raw
		return 0
	fi
	unset _dskd_dt_raw

	if _dskd_has_bin pgrep && _dskd_probe_full_de_proc; then
		return 0
	fi

	if _dskd_probe_installed_de; then
		return 0
	fi

	printf 'adwaita\n'
}

### --------------------------------
### RESOLVE & DETECT GTK THEME
### --------------------------------
_theme_dir_exists() {
	_dskd_td_name="${1:-}"
	if [ -z "${_dskd_td_name}" ]; then
		unset _dskd_td_name
		return 1
	fi
	[ -d "/usr/share/themes/${_dskd_td_name}" ] || \
		[ -d "/usr/local/share/themes/${_dskd_td_name}" ] || \
		[ -d "${HOME}/.themes/${_dskd_td_name}" ] || \
		[ -d "${XDG_DATA_HOME:-${HOME}/.local/share}/themes/${_dskd_td_name}" ]
	_dskd_td_rc=$?
	unset _dskd_td_name
	return "${_dskd_td_rc}"
}

_icon_dir_exists() {
	_dskd_id_name="${1:-}"
	if [ -z "${_dskd_id_name}" ]; then
		unset _dskd_id_name
		return 1
	fi
	[ -d "/usr/share/icons/${_dskd_id_name}" ] || \
		[ -d "/usr/local/share/icons/${_dskd_id_name}" ] || \
		[ -d "${HOME}/.icons/${_dskd_id_name}" ] || \
		[ -d "${XDG_DATA_HOME:-${HOME}/.local/share}/icons/${_dskd_id_name}" ]
	_dskd_id_rc=$?
	unset _dskd_id_name
	return "${_dskd_id_rc}"
}

_dskd_match_gsettings_gtk() {
	_dskd_mg_theme="$1"
	_dskd_mg_scheme="$2"
	case "${_dskd_mg_theme}" in
		adw-gtk3|adw-gtk3-dark|Adwaita|Adwaita-dark|Adwaita:dark)
			if [ "${_dskd_mg_scheme}" = "light" ]; then
				_detect_first_match "_theme_dir_exists" "adw-gtk3 Adwaita"
			else
				_detect_first_match "_theme_dir_exists" "adw-gtk3-dark Adwaita-dark"
			fi
			;;
		*)
			if [ "${_dskd_mg_scheme}" = "light" ]; then
				case "${_dskd_mg_theme}" in
					*-dark|*-Dark)
						_dskd_mg_light="${_dskd_mg_theme%-dark}"
						_dskd_mg_light="${_dskd_mg_light%-Dark}"
						_theme_dir_exists "${_dskd_mg_light}" && printf '%s\n' "${_dskd_mg_light}"
						;;
					*)
						_theme_dir_exists "${_dskd_mg_theme}" && printf '%s\n' "${_dskd_mg_theme}"
						;;
				esac
			else
				case "${_dskd_mg_theme}" in
					*-dark|*-Dark)
						_theme_dir_exists "${_dskd_mg_theme}" && printf '%s\n' "${_dskd_mg_theme}"
						;;
					*)
						if _theme_dir_exists "${_dskd_mg_theme}-dark"; then
							printf '%s-dark\n' "${_dskd_mg_theme}"
						elif _theme_dir_exists "${_dskd_mg_theme}-Dark"; then
							printf '%s-Dark\n' "${_dskd_mg_theme}"
						elif _theme_dir_exists "${_dskd_mg_theme}"; then
							printf '%s\n' "${_dskd_mg_theme}"
						else
							false
						fi
						;;
				esac
			fi
			;;
	esac
	_dskd_mg_rc=$?
	unset _dskd_mg_theme _dskd_mg_scheme _dskd_mg_light
	return "${_dskd_mg_rc}"
}

_resolve_gtk_theme() {
	if [ -n "${1:-}" ]; then
		_dskd_gt_flavor="$(_detect_desktop_theme "$1")"
	else
		_dskd_gt_flavor="$(_detect_desktop_theme)"
	fi
	if [ -n "${2:-}" ]; then
		_dskd_gt_scheme="$2"
	else
		_dskd_gt_scheme="$(_detect_color_scheme "${_dskd_gt_flavor}")"
	fi

	case "${_dskd_gt_flavor}" in
		gnome|budgie|pantheon|adwaita)
			if _dskd_has_bin gsettings; then
				_dskd_gt_gset="$(_dskd_read_gsettings org.gnome.desktop.interface gtk-theme)"
				if [ -n "${_dskd_gt_gset}" ] && _dskd_gt_matched="$(_dskd_match_gsettings_gtk "${_dskd_gt_gset}" "${_dskd_gt_scheme}")"; then
					printf '%s\n' "${_dskd_gt_matched}"
					unset _dskd_gt_flavor _dskd_gt_scheme _dskd_gt_gset _dskd_gt_matched
					return 0
				fi
			fi
			;;
		kde)
			if [ "${_dskd_gt_scheme}" = "light" ]; then
				printf 'Breeze\n'
			else
				printf 'Breeze-Dark\n'
			fi
			unset _dskd_gt_flavor _dskd_gt_scheme
			return 0
			;;
	esac

	_dskd_gt_cands=""
	if [ "${_dskd_gt_scheme}" = "light" ]; then
		case "${_dskd_gt_flavor}" in
			xfce)     _dskd_gt_cands="Greybird adw-gtk3 Adwaita" ;;
			cinnamon) _dskd_gt_cands="Mint-Y adw-gtk3 Adwaita" ;;
			mate)     _dskd_gt_cands="Yaru-MATE TraditionalOk adw-gtk3 Adwaita" ;;
			lxqt)     _dskd_gt_cands="Breeze adw-gtk3 Adwaita Arc" ;;
			lxde)     _dskd_gt_cands="Clearlooks-Phenix Arc adw-gtk3 Adwaita Numix" ;;
			budgie)   _dskd_gt_cands="Materia Arc Yaru adw-gtk3 Adwaita" ;;
			pantheon) _dskd_gt_cands="io.elementary.stylesheet.blueberry adw-gtk3 Adwaita" ;;
			deepin)   _dskd_gt_cands="deepin adw-gtk3 Adwaita" ;;
			cosmic)   _dskd_gt_cands="cosmic adw-gtk3 Adwaita" ;;
			*)        _dskd_gt_cands="adw-gtk3 Adwaita Yaru Breeze Greybird" ;;
		esac
	else
		case "${_dskd_gt_flavor}" in
			xfce)     _dskd_gt_cands="Greybird-dark adw-gtk3-dark Adwaita-dark Greybird" ;;
			cinnamon) _dskd_gt_cands="Mint-Y-Dark adw-gtk3-dark Adwaita-dark" ;;
			mate)     _dskd_gt_cands="Yaru-MATE-dark BlackMATE adw-gtk3-dark Adwaita-dark" ;;
			lxqt)     _dskd_gt_cands="Breeze-Dark adw-gtk3-dark Adwaita-dark Arc-Dark" ;;
			lxde)     _dskd_gt_cands="Clearlooks-Phenix Arc-Dark adw-gtk3-dark Adwaita-dark Numix" ;;
			budgie)   _dskd_gt_cands="Materia-dark Arc-Dark Yaru-dark adw-gtk3-dark Adwaita-dark" ;;
			pantheon) _dskd_gt_cands="io.elementary.stylesheet.blueberry-dark io.elementary.stylesheet.blueberry adw-gtk3-dark Adwaita-dark" ;;
			deepin)   _dskd_gt_cands="deepin-dark deepin adw-gtk3-dark Adwaita-dark" ;;
			cosmic)   _dskd_gt_cands="cosmic-dark cosmic adw-gtk3-dark Adwaita-dark" ;;
			*)        _dskd_gt_cands="adw-gtk3-dark Yaru-dark Adwaita-dark Breeze-Dark Greybird-dark" ;;
		esac
	fi

	if _dskd_gt_found="$(_detect_first_match "_theme_dir_exists" "${_dskd_gt_cands}")"; then
		printf '%s\n' "${_dskd_gt_found}"
	elif [ "${_dskd_gt_scheme}" = "light" ]; then
		_detect_first_match "_theme_dir_exists" "adw-gtk3" || printf 'Adwaita\n'
	else
		_detect_first_match "_theme_dir_exists" "adw-gtk3-dark Adwaita-dark" || printf 'Adwaita\n'
	fi
	unset _dskd_gt_flavor _dskd_gt_scheme _dskd_gt_gset _dskd_gt_matched _dskd_gt_cands _dskd_gt_found
}

_resolve_icon_theme() {
	if [ -n "${1:-}" ]; then
		_dskd_it_flavor="$(_detect_desktop_theme "$1")"
	else
		_dskd_it_flavor="$(_detect_desktop_theme)"
	fi
	if [ -n "${2:-}" ]; then
		_dskd_it_scheme="$2"
	else
		_dskd_it_scheme="$(_detect_color_scheme "${_dskd_it_flavor}")"
	fi

	case "${_dskd_it_flavor}" in
		gnome|budgie|pantheon|adwaita)
			if _dskd_has_bin gsettings; then
				_dskd_it_gset="$(_dskd_read_gsettings org.gnome.desktop.interface icon-theme)"
				if [ -n "${_dskd_it_gset}" ] && _icon_dir_exists "${_dskd_it_gset}"; then
					printf '%s\n' "${_dskd_it_gset}"
					unset _dskd_it_flavor _dskd_it_scheme _dskd_it_gset
					return 0
				fi
			fi
			;;
	esac

	_dskd_it_cands=""
	if [ "${_dskd_it_scheme}" = "light" ]; then
		case "${_dskd_it_flavor}" in
			kde|lxqt) _dskd_it_cands="breeze breeze-dark Adwaita" ;;
			xfce)     _dskd_it_cands="elementary-xfce Tango Adwaita" ;;
			cinnamon) _dskd_it_cands="Mint-Y Adwaita" ;;
			mate)     _dskd_it_cands="Yaru-MATE MATE Adwaita" ;;
			*)        _dskd_it_cands="Adwaita Papirus Yaru breeze hicolor" ;;
		esac
	else
		case "${_dskd_it_flavor}" in
			kde|lxqt) _dskd_it_cands="breeze-dark breeze Adwaita" ;;
			xfce)     _dskd_it_cands="elementary-xfce-dark elementary-xfce Adwaita" ;;
			cinnamon) _dskd_it_cands="Mint-Y-Dark Mint-Y Adwaita" ;;
			mate)     _dskd_it_cands="Yaru-MATE-dark MATE Adwaita" ;;
			*)        _dskd_it_cands="Adwaita Papirus-Dark Yaru breeze-dark hicolor" ;;
		esac
	fi

	if _dskd_it_found="$(_detect_first_match "_icon_dir_exists" "${_dskd_it_cands}")"; then
		printf '%s\n' "${_dskd_it_found}"
	else
		case "${_dskd_it_flavor}" in
			kde|lxqt)
				if [ "${_dskd_it_scheme}" = "light" ]; then
					printf 'breeze\n'
				else
					printf 'breeze-dark\n'
				fi
				;;
			*) printf 'Adwaita\n' ;;
		esac
	fi
	unset _dskd_it_flavor _dskd_it_scheme _dskd_it_gset _dskd_it_cands _dskd_it_found
}

_resolve_cursor_theme() {
	if [ -n "${1:-}" ]; then
		_dskd_ct_flavor="$(_detect_desktop_theme "$1")"
	else
		_dskd_ct_flavor="$(_detect_desktop_theme)"
	fi
	_dskd_ct_cfg="${XDG_CONFIG_HOME:-${HOME}/.config}"

	if [ "${_dskd_ct_flavor}" = "kde" ] || [ "${_dskd_ct_flavor}" = "lxqt" ]; then
		_dskd_ct_kde="$(_dskd_read_kde_config --file kcminputrc --group Mouse --key cursorTheme)"
		if [ -z "${_dskd_ct_kde}" ] && [ -f "${_dskd_ct_cfg}/kcminputrc" ]; then
			_dskd_ct_kde="$(command sed -n 's/^cursorTheme=//p' "${_dskd_ct_cfg}/kcminputrc" 2> "/dev/null" | command head -n 1 || true)"
		fi
		if [ -n "${_dskd_ct_kde}" ]; then
			printf '%s\n' "${_dskd_ct_kde}"
			unset _dskd_ct_flavor _dskd_ct_cfg _dskd_ct_kde
			return 0
		fi
		_detect_first_match "_icon_dir_exists" "breeze_cursors Breeze_Snow Adwaita default" || printf 'breeze_cursors\n'
	else
		if _dskd_has_bin gsettings; then
			_dskd_ct_gset="$(_dskd_read_gsettings org.gnome.desktop.interface cursor-theme)"
			if [ -n "${_dskd_ct_gset}" ]; then
				printf '%s\n' "${_dskd_ct_gset}"
				unset _dskd_ct_flavor _dskd_ct_cfg _dskd_ct_gset
				return 0
			fi
		fi
		_detect_first_match "_icon_dir_exists" "Adwaita default DMZ-Black breeze_cursors" || printf 'Adwaita\n'
	fi
	unset _dskd_ct_flavor _dskd_ct_cfg _dskd_ct_kde _dskd_ct_gset
}

_detect_gtk_theme() {
	_dskd_dg_flavor="$(_detect_desktop_theme)"
	_dskd_dg_scheme="$(_detect_color_scheme "${_dskd_dg_flavor}")"
	_DETECTED_GTK_THEME="$(_resolve_gtk_theme "${_dskd_dg_flavor}" "${_dskd_dg_scheme}")"
	unset _dskd_dg_flavor _dskd_dg_scheme
	printf '%s\n' "${_DETECTED_GTK_THEME}"
}

### --------------------------------
### DETECT QT THEME & PLATFORM
### --------------------------------
_detect_qt_theme() {
	_dskd_dq_flavor="$(_detect_desktop_theme)"
	case "${_dskd_dq_flavor}" in
		kde|lxqt) _DETECTED_QT_THEME="Breeze" ;;
		deepin)   _DETECTED_QT_THEME="chameleon" ;;
		*)        _DETECTED_QT_THEME="" ;;
	esac
	unset _dskd_dq_flavor
	printf '%s\n' "${_DETECTED_QT_THEME}"
}

_detect_qt_platform_theme() {
	_dskd_dp_env="$(_detect_desktop_environment)"
	case "${_dskd_dp_env}" in
		unknown|wm|sway|hyprland|river|labwc|cage|niri|wayfire|dwl|hikari|weston|openbox|cwm|dwm|fvwm|fluxbox|icewm|jwm|pekwm|twm|matchbox)
			_dskd_dp_env="$(_detect_desktop_theme)"
			;;
	esac

	case "${_dskd_dp_env}" in
		kde)                     _DETECTED_QT_PLATFORM_THEME="kde" ;;
		lxqt)                    _DETECTED_QT_PLATFORM_THEME="lxqt" ;;
		deepin)                  _DETECTED_QT_PLATFORM_THEME="deepin" ;;
		xfce|mate|cinnamon|lxde) _DETECTED_QT_PLATFORM_THEME="gtk3" ;;
		*)
			if _dskd_has_bin qt6ct; then
				_DETECTED_QT_PLATFORM_THEME="qt6ct"
			elif _dskd_has_bin qt5ct; then
				_DETECTED_QT_PLATFORM_THEME="qt5ct"
			else
				case "${_dskd_dp_env}" in
					gnome|budgie|pantheon|cosmic) _DETECTED_QT_PLATFORM_THEME="xdgdesktopportal" ;;
					*)                            _DETECTED_QT_PLATFORM_THEME="" ;;
				esac
			fi
			;;
	esac
	unset _dskd_dp_env
	printf '%s\n' "${_DETECTED_QT_PLATFORM_THEME}"
}

### --------------------------------
### WINDOW MANAGER PIPELINES
### --------------------------------
_get_x11_wm_pipeline() {
	printf '%s\n' "openbox cwm dwm fvwm3 fvwm fluxbox icewm jwm pekwm twm matchbox-window-manager"
}

_get_wayland_wm_pipeline() {
	printf '%s\n' "sway labwc river hyprland niri wayfire dwl hikari weston cage"
}

_detect_first_match() {
	_dskd_fm_fn="$1"
	_dskd_fm_rest="${2:-}"
	_dskd_fm_item=""
	while [ -n "${_dskd_fm_rest}" ]; do
		case "${_dskd_fm_rest}" in
			*" "*)
				_dskd_fm_item="${_dskd_fm_rest%% *}"
				_dskd_fm_rest="${_dskd_fm_rest#* }"
				;;
			*)
				_dskd_fm_item="${_dskd_fm_rest}"
				_dskd_fm_rest=""
				;;
		esac
		[ -n "${_dskd_fm_item}" ] || continue
		if "${_dskd_fm_fn}" "${_dskd_fm_item}"; then
			printf '%s\n' "${_dskd_fm_item}"
			unset _dskd_fm_fn _dskd_fm_rest _dskd_fm_item
			return 0
		fi
	done
	unset _dskd_fm_fn _dskd_fm_rest _dskd_fm_item
	return 1
}

_show_wm_pipeline_section() {
	_dskd_ws_banner="$1"
	_dskd_ws_step="$2"
	_dskd_ws_empty="$3"
	_dskd_ws_clean="$(printf '%s' "${4:-}" | command tr '\n\t' '  ')"
	_dskd_ui_call _ui_banner "${_dskd_ws_banner}"

	_dskd_ws_primary="$(_detect_first_match "_dskd_has_bin" "${_dskd_ws_clean}" || true)"
	_dskd_ui_call _ui_step "${_dskd_ws_step}"

	_dskd_ws_rest="${_dskd_ws_clean}"
	_dskd_ws_wm=""
	_dskd_ws_bin=""
	while [ -n "${_dskd_ws_rest}" ]; do
		case "${_dskd_ws_rest}" in
			*" "*)
				_dskd_ws_wm="${_dskd_ws_rest%% *}"
				_dskd_ws_rest="${_dskd_ws_rest#* }"
				;;
			*)
				_dskd_ws_wm="${_dskd_ws_rest}"
				_dskd_ws_rest=""
				;;
		esac
		[ -n "${_dskd_ws_wm}" ] || continue
		if _dskd_has_bin "${_dskd_ws_wm}"; then
			_dskd_ws_bin="$(PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v "${_dskd_ws_wm}")"
			if [ "${_dskd_ws_wm}" = "${_dskd_ws_primary}" ]; then
				_dskd_ui_call _ui_ok "${_dskd_ws_wm} -> ${_dskd_ws_bin} [SELECIONADO]"
			else
				_dskd_ui_call _ui_ok "${_dskd_ws_wm} -> ${_dskd_ws_bin}"
			fi
		else
			_dskd_ui_call _ui_warn "${_dskd_ws_wm} (ausente)"
		fi
	done
	if [ -z "${_dskd_ws_primary}" ]; then
		_dskd_ui_call _ui_warn "${_dskd_ws_empty}"
	fi
	unset _dskd_ws_banner _dskd_ws_step _dskd_ws_empty _dskd_ws_clean _dskd_ws_primary _dskd_ws_rest _dskd_ws_wm _dskd_ws_bin
}

_show_wm_pipeline() {
	_dskd_wp_target="${1:-all}"
	if [ -n "${_DETECTED_OS:-}" ]; then
		_dskd_wp_os="${_DETECTED_OS}"
	elif command -v _detect_os > "/dev/null" 2>&1; then
		_dskd_wp_os="$(_detect_os 2> "/dev/null" || printf 'unknown')"
	else
		_dskd_wp_os="$(command uname -s 2> "/dev/null" | command tr '[:upper:]' '[:lower:]' || printf 'unknown')"
	fi

	if [ "${_dskd_wp_target}" = "wayland" ] || [ "${_dskd_wp_target}" = "all" ]; then
		_show_wm_pipeline_section \
			"PIPELINE WAYLAND (${_dskd_wp_os})" \
			"Ordem de compositores Wayland:" \
			"Nenhum compositor Wayland disponível no sistema." \
			"$(_get_wayland_wm_pipeline)"
	fi

	if [ "${_dskd_wp_target}" = "x11" ] || [ "${_dskd_wp_target}" = "all" ]; then
		_show_wm_pipeline_section \
			"PIPELINE X11 (${_dskd_wp_os})" \
			"Ordem de gerenciadores X11:" \
			"Nenhum gerenciador X11 disponível no sistema." \
			"$(_get_x11_wm_pipeline "${_dskd_wp_os}")"
	fi
	unset _dskd_wp_target _dskd_wp_os
}
