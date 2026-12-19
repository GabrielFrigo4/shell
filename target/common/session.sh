# ----------------------------------------------------------------
# Environment: Common Desktop & Login Session Theme Propagation
# ----------------------------------------------------------------

### ================================
### DESKTOP ENVIRONMENT DETECTION
### ================================
_ses_raw_de="${_DETECTED_DESKTOP_ENV:-${XDG_CURRENT_DESKTOP:-${XDG_SESSION_DESKTOP:-${DESKTOP_SESSION:-}}}}"
_ses_is_kde=0
_ses_is_full_de=0
if [ "${KDE_FULL_SESSION:-}" = "true" ]; then
	_ses_is_kde=1
	_ses_is_full_de=1
elif [ -n "${_ses_raw_de}" ]; then
	case "${_ses_raw_de}" in
		*[Kk][Dd][Ee]*|*[Pp][Ll][Aa][Ss][Mm][Aa]*)
			_ses_is_kde=1
			_ses_is_full_de=1
			;;
		*[Gg][Nn][Oo][Mm][Ee]*|*[Uu][Bb][Uu][Nn][Tt][Uu]*|*[Uu][Nn][Ii][Tt][Yy]*|*[Zz][Oo][Rr][Ii][Nn]*|*[Xx][Ff][Cc][Ee]*|*[Mm][Aa][Tt][Ee]*|*[Cc][Ii][Nn][Nn][Aa][Mm][Oo][Nn]*|*[Cc][Oo][Ss][Mm][Ii][Cc]*|*[Bb][Uu][Dd][Gg][Ii][Ee]*|*[Pp][Aa][Nn][Tt][Hh][Ee][Oo][Nn]*|*[Ll][Xx][Qq][Tt]*|*[Ll][Xx][Dd][Ee]*|*[Dd][Ee][Ee][Pp][Ii][Nn]*|*[Dd][Dd][Ee]*)
			_ses_is_full_de=1
			;;
	esac
fi
if [ "${_ses_is_full_de}" -eq 0 ] && [ -z "${_ses_raw_de}" ] && [ -z "${WSL_DISTRO_NAME:-}" ] && [ -z "${WSL_INTEROP:-}" ] && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } && PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v pgrep > "/dev/null" 2>&1; then
	_ses_uid=""
	_ses_os="${_DETECTED_OS:-}"
	[ -n "${_ses_os}" ] || _ses_os="$(uname -s 2> "/dev/null")"
	case "${_ses_os}" in
		windows|MINGW*|MSYS*|CYGWIN*|mingw*|msys*|cygwin*) _ses_uid="$(id -un 2> "/dev/null" || printf '%s' "${USER:-}")" ;;
		*) _ses_uid="$(id -u 2> "/dev/null" || id -un 2> "/dev/null" || printf '%s' "${USER:-}")" ;;
	esac
	unset _ses_os
	if [ -n "${_ses_uid}" ]; then
		if pgrep -u "${_ses_uid}" -x plasmashell > "/dev/null" 2>&1 || pgrep -u "${_ses_uid}" -x kwin_wayland > "/dev/null" 2>&1 || pgrep -u "${_ses_uid}" -x kwin_x11 > "/dev/null" 2>&1; then
			_ses_is_kde=1
			_ses_is_full_de=1
		else
			for _ses_proc in gnome-shell xfce4-session mate-session cinnamon cosmic-comp cosmic-session budgie-wm budgie-panel gala wingpanel lxqt-session lxsession dde-desktop deepin-wm; do
				if pgrep -u "${_ses_uid}" -x "${_ses_proc}" > "/dev/null" 2>&1; then
					_ses_is_full_de=1
					break
				fi
			done
			unset _ses_proc
		fi
	fi
	unset _ses_uid
fi

### ================================
### GRAPHICAL TOOLKIT THEME EXPORTS
### ================================
if [ "${_ses_is_full_de}" -eq 1 ]; then
	if [ "${_ses_is_kde}" -eq 1 ] && [ -z "${QT_QPA_PLATFORMTHEME:-}" ]; then
		export QT_QPA_PLATFORMTHEME="kde"
	fi
else
	if [ -z "${GTK_THEME:-}" ]; then
		if [ -n "${_DETECTED_GTK_THEME:-}" ]; then
			export GTK_THEME="${_DETECTED_GTK_THEME}"
		else
			_ses_gtk_ini="${XDG_CONFIG_HOME:-${HOME}/.config}/gtk-3.0/settings.ini"
			if [ -r "${_ses_gtk_ini}" ]; then
				_ses_ini=""
				_ses_cr=$'\r'
				[ "${#_ses_cr}" -eq 1 ] || _ses_cr="$(printf '\r')"
				while IFS='=' read -r _ses_key _ses_val || [ -n "${_ses_key}" ]; do
					while :; do
						case "${_ses_key}" in
							" "*|"	"*) _ses_key="${_ses_key#?}" ;;
							*" "|*"	") _ses_key="${_ses_key%?}" ;;
							*) break ;;
						esac
					done
					if [ "${_ses_key}" = "gtk-theme-name" ]; then
						while :; do
							case "${_ses_val}" in
								" "*|"	"*) _ses_val="${_ses_val#?}" ;;
								*" "|*"	"|*"${_ses_cr}") _ses_val="${_ses_val%?}" ;;
								*) break ;;
							esac
						done
						_ses_ini="${_ses_val}"
						break
					fi
				done < "${_ses_gtk_ini}"
				[ -n "${_ses_ini}" ] && export GTK_THEME="${_ses_ini}"
				unset _ses_ini _ses_key _ses_val _ses_cr
			fi
			unset _ses_gtk_ini
			[ -z "${GTK_THEME:-}" ] && export GTK_THEME="adw-gtk3-dark"
		fi
	fi
fi
[ -z "${SAL_USE_VCLPLUGIN:-}" ] && export SAL_USE_VCLPLUGIN="gtk3"
unset _ses_raw_de _ses_is_kde _ses_is_full_de

### ================================
### PYTHON PERFORMANCE CACHE
### ================================
[ -z "${PYTHONPYCACHEPREFIX:-}" ] && export PYTHONPYCACHEPREFIX="${XDG_CACHE_HOME:-${HOME}/.cache}/pycache"
[ -d "${PYTHONPYCACHEPREFIX}" ] || { mkdir -p "${PYTHONPYCACHEPREFIX}" && chmod 0700 "${PYTHONPYCACHEPREFIX}"; } 2> "/dev/null" || true

### ================================
### JAVA RUNTIME ENVIRONMENT
### ================================
if [ -z "${JAVA_HOME:-}" ] && [ -z "${_SHELL_JAVA_SCANNED:-}" ]; then
	_ses_detect_java_home() {
		[ -n "${ZSH_VERSION:-}" ] && setopt localoptions nullglob nonomatch 2> "/dev/null" || true
		_java_best=""
		for _java_cand in \
			/usr/local/openjdk* \
			/usr/lib/jvm/java-*-openjdk-* \
			/usr/lib/jvm/java-*-openjdk \
			/usr/lib/jvm/openjdk* \
			/usr/local/jdk-* \
			/usr/pkg/java/openjdk* \
			/opt/homebrew/opt/openjdk*/libexec/openjdk.jdk/Contents/Home \
			/usr/local/opt/openjdk*/libexec/openjdk.jdk/Contents/Home; do
			[ -x "${_java_cand}/bin/javac" ] && _java_best="${_java_cand}"
		done
		[ -n "${_java_best}" ] && export JAVA_HOME="${_java_best}"
		unset _java_cand _java_best
	}
	_ses_detect_java_home
	unset -f _ses_detect_java_home 2> "/dev/null" || true
fi
if [ -n "${JAVA_HOME:-}" ] && [ -d "${JAVA_HOME}/bin" ]; then
	case ":${PATH}:" in
		*":${JAVA_HOME}/bin:"*) ;;
		*) export PATH="${JAVA_HOME}/bin:${PATH}" ;;
	esac
fi
