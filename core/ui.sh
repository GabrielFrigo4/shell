# ----------------------------------------------------------------
# Core: Universal Shell UI & Emission Helper
# ----------------------------------------------------------------

### ================================
### ANSI ESCAPE SEQUENCES
### ================================
if [ -z "${_SHELL_ESC:-}" ] || [ "${#_SHELL_ESC}" -ne 1 ]; then
	# shellcheck disable=SC3003
	_SHELL_ESC=$'\e'
	if [ "${#_SHELL_ESC}" -ne 1 ]; then
		_SHELL_ESC="$(printf '\x1b')"
	fi
	if [ "${#_SHELL_ESC}" -ne 1 ]; then
		_SHELL_ESC="$(awk 'BEGIN { printf "%c", 27 }')"
	fi
fi
_ui_color_reset="${_SHELL_ESC}[0m"
_ui_color_bold="${_SHELL_ESC}[1m"
_ui_color_cyan="${_SHELL_ESC}[1;36m"
_ui_color_green="${_SHELL_ESC}[1;32m"
_ui_color_yellow="${_SHELL_ESC}[1;33m"
_ui_color_red="${_SHELL_ESC}[1;31m"
_ui_color_blue="${_SHELL_ESC}[1;34m"
_ui_color_magenta="${_SHELL_ESC}[1;36m"

_ui_has_color() {
	[ -z "${NO_COLOR:-}" ] || return 1
	[ "${CLICOLOR:-}" != "0" ] || return 1
	[ -t "${1:-1}" ] || return 1
	case "${TERM:-}" in
		dumb|"") return 1 ;;
		*) return 0 ;;
	esac
}

_ui_has_icons() {
	_ui_has_color "${1:-1}" || return 1
	[ -z "${NO_ICONS:-}" ] || return 1
	case "${FORCE_RAW_TTY:-}" in 1|true|yes) return 1 ;; esac
	case ":${RAW_TTY:-}:${LC_RAW_TTY:-}:${UNIVERSAL_RAW_TTY:-}:" in
		*:0:*|*:false:*|*:no:*) return 0 ;;
		*:1:*|*:true:*|*:yes:*) return 1 ;;
	esac
	case "${TERM:-}" in linux|cons25*|wvt25*|wsvt*|vt[0-9]*) return 1 ;; esac
	if command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty; then
		return 1
	fi
	return 0
}

### ================================
### SEMANTIC EMISSION FUNCTIONS
### ================================
_ui_step() {
	if _ui_has_color; then
		printf '%s==>%s %s\n' "${_ui_color_cyan}" "${_ui_color_reset}" "$*"
	else
		printf '==> %s\n' "$*"
	fi
}

_ui_sub() {
	if _ui_has_icons; then
		printf '%s  ↳ %s%s\n' "${_ui_color_blue}" "${_ui_color_reset}" "$*"
	elif _ui_has_color; then
		printf '%s  ->%s %s\n' "${_ui_color_blue}" "${_ui_color_reset}" "$*"
	else
		printf '  -> %s\n' "$*"
	fi
}

_ui_ok() {
	if _ui_has_icons; then
		printf '%s  ✔ %s%s\n' "${_ui_color_green}" "${_ui_color_reset}" "$*"
	elif _ui_has_color; then
		printf '%s  OK%s %s\n' "${_ui_color_green}" "${_ui_color_reset}" "$*"
	else
		printf '  OK %s\n' "$*"
	fi
}

_ui_warn() {
	if _ui_has_icons 2; then
		printf '%s  ▲ %s%s\n' "${_ui_color_yellow}" "${_ui_color_reset}" "$*" >&2
	elif _ui_has_color 2; then
		printf '%s  WARN%s %s\n' "${_ui_color_yellow}" "${_ui_color_reset}" "$*" >&2
	else
		printf '  WARN %s\n' "$*" >&2
	fi
}

_ui_err() {
	if _ui_has_icons 2; then
		printf '%s  ✘ %s%s\n' "${_ui_color_red}" "${_ui_color_reset}" "$*" >&2
	elif _ui_has_color 2; then
		printf '%s  FAIL%s %s\n' "${_ui_color_red}" "${_ui_color_reset}" "$*" >&2
	else
		printf '  FAIL %s\n' "$*" >&2
	fi
}

_ui_info() {
	if _ui_has_icons; then
		printf '%s  • %s%s\n' "${_ui_color_cyan}" "${_ui_color_reset}" "$*"
	elif _ui_has_color; then
		printf '%s  INFO%s %s\n' "${_ui_color_cyan}" "${_ui_color_reset}" "$*"
	else
		printf '  INFO %s\n' "$*"
	fi
}

_ui_banner() {
	_ui_b_title="${1:-}"
	_ui_b_sep="================================================================"
	printf '\n'
	if _ui_has_color; then
		printf '%s%s%s\n' "${_ui_color_cyan}" "${_ui_b_sep}" "${_ui_color_reset}"
		printf '%s  %s%s\n' "${_ui_color_bold}" "${_ui_b_title}" "${_ui_color_reset}"
		printf '%s%s%s\n' "${_ui_color_cyan}" "${_ui_b_sep}" "${_ui_color_reset}"
	else
		printf '%s\n' "${_ui_b_sep}"
		printf '  %s\n' "${_ui_b_title}"
		printf '%s\n' "${_ui_b_sep}"
	fi
	printf '\n'
	unset _ui_b_title _ui_b_sep
}

### ================================
### CANONICAL OS CATALOG
### ================================
_ui_os_set() {
	_UI_OS_GLYPH="$1"
	_UI_OS_ID="$2"
	_UI_OS_CLI="$3"
	_UI_OS_STYLE="$4"
}

_ui_os_meta() {
	_UI_OS_GLYPH=""
	_UI_OS_ID=""
	_UI_OS_CLI=""
	_UI_OS_STYLE=""
	_ui_om_key="${1:-}"
	case "${_ui_om_key}" in
		*[A-Z]*) _ui_om_key="$(printf '%s' "${_ui_om_key}" | command tr '[:upper:]' '[:lower:]')" ;;
	esac
	case "${_ui_om_key}" in
		# Tuple: (glyph, os-release id, cli, style)
		fedora)                                  _ui_os_set "" "fedora"        "fedora"       "Fedora" ;;
		arch)                                    _ui_os_set "" "arch"          "arch"         "Arch Linux" ;;
		manjaro)                                 _ui_os_set "" "manjaro"       "manjaro"      "Manjaro" ;;
		endeavouros)                             _ui_os_set "" "endeavouros"   "endeavour"    "EndeavourOS" ;;
		garuda)                                  _ui_os_set "󰛓" "garuda"        "garuda"       "Garuda Linux" ;;
		cachyos)                                 _ui_os_set "" "cachyos"       "cachyos"      "CachyOS" ;;
		artix)                                   _ui_os_set "" "artix"         "artix"        "Artix Linux" ;;
		debian)                                  _ui_os_set "" "debian"        "debian"       "Debian" ;;
		devuan)                                  _ui_os_set "" "devuan"        "devuan"       "Devuan" ;;
		ubuntu)                                  _ui_os_set "" "ubuntu"        "ubuntu"       "Ubuntu" ;;
		kubuntu)                                 _ui_os_set "" "kubuntu"       "kubuntu"      "Kubuntu" ;;
		xubuntu)                                 _ui_os_set "" "xubuntu"       "xubuntu"      "Xubuntu" ;;
		lubuntu)                                 _ui_os_set "" "lubuntu"       "lubuntu"      "Lubuntu" ;;
		linuxmint|mint)                          _ui_os_set "" "linuxmint"     "mint"         "Linux Mint" ;;
		pop)                                     _ui_os_set "" "pop"           "pop"          "Pop!_OS" ;;
		kali)                                    _ui_os_set "" "kali"          "kali"         "Kali Linux" ;;
		parrot)                                  _ui_os_set "" "parrot"        "parrot"       "Parrot OS" ;;
		tails)                                   _ui_os_set "" "tails"         "tails"        "Tails" ;;
		mx)                                      _ui_os_set "" "mx"            "mx"           "MX Linux" ;;
		zorin)                                   _ui_os_set "" "zorin"         "zorin"        "Zorin OS" ;;
		elementary)                              _ui_os_set "" "elementary"    "elementary"   "elementary OS" ;;
		neon)                                    _ui_os_set "" "neon"          "neon"         "KDE neon" ;;
		nobara)                                  _ui_os_set "" "nobara"        "nobara"       "Nobara" ;;
		solus)                                   _ui_os_set "" "solus"         "solus"        "Solus" ;;
		slackware)                               _ui_os_set "" "slackware"     "slackware"    "Slackware" ;;
		raspbian)                                _ui_os_set "" "raspbian"      "raspbian"     "Raspbian" ;;
		rocky)                                   _ui_os_set "" "rocky"         "rocky"        "Rocky Linux" ;;
		alma|almalinux)                          _ui_os_set "" "almalinux"     "alma"         "Alma Linux" ;;
		centos)                                  _ui_os_set "" "centos"        "centos"       "CentOS" ;;
		rhel)                                    _ui_os_set "" "rhel"          "rhel"         "Red Hat" ;;
		ol|oracle|oraclelinux)                   _ui_os_set "󰆼" "ol"   "oracle"       "Oracle Linux" ;;
		azure|azurelinux|mariner)                _ui_os_set "󰠅" "azurelinux"    "azure"        "Azure Linux" ;;
		amzn|amazon|amazonlinux)                 _ui_os_set "" "amzn"          "amazon"       "Amazon Linux" ;;
		coreos|fedora-coreos|fcos)               _ui_os_set "" "fedora-coreos" "coreos"       "Fedora CoreOS" ;;
		flatcar)                                 _ui_os_set "" "flatcar"       "flatcar"      "Flatcar" ;;
		talos)                                   _ui_os_set "󱃾" "talos"         "talos"        "Talos Linux" ;;
		qubes)                                   _ui_os_set "" "qubes"         "qubes"        "Qubes OS" ;;
		guix)                                    _ui_os_set "" "guix"          "guix"         "Guix System" ;;
		openwrt)                                 _ui_os_set "" "openwrt"       "openwrt"      "OpenWrt" ;;
		puppy)                                   _ui_os_set "" "puppy"         "puppy"        "Puppy Linux" ;;
		mageia)                                  _ui_os_set "" "mageia"        "mageia"       "Mageia" ;;
		opensuse*|sles)                          _ui_os_set "" "opensuse"      "opensuse"     "openSUSE" ;;
		void)                                    _ui_os_set "" "void"          "void"         "Void Linux" ;;
		alpine)                                  _ui_os_set "" "alpine"        "alpine"       "Alpine Linux" ;;
		chimera)                                 _ui_os_set "" "chimera"       "chimera"      "Chimera Linux" ;;
		gentoo)                                  _ui_os_set "" "gentoo"        "gentoo"       "Gentoo" ;;
		nixos)                                   _ui_os_set "" "nixos"         "nixos"        "NixOS" ;;
		linux|tux)                               _ui_os_set "" "linux"         "linux"        "Linux" ;;
		android)                                 _ui_os_set "" "android"       "android"      "Android" ;;
		freebsd|ghostbsd|nomadbsd)               _ui_os_set "" "freebsd"       "freebsd"      "FreeBSD" ;;
		openbsd)                                 _ui_os_set "" "openbsd"       "openbsd"      "OpenBSD" ;;
		netbsd)                                  _ui_os_set "" "netbsd"        "netbsd"       "NetBSD" ;;
		dragonfly|dragonflybsd)                  _ui_os_set "" "dragonfly"     "dragonflybsd" "DragonFly BSD" ;;
		solaris|sunos)                           _ui_os_set "󰖨" "solaris"       "solaris"      "Solaris" ;;
		omnios|smartos|openindiana|illumos)      _ui_os_set "" "omnios"        "omnios"       "OmniOS" ;;
		macos|darwin)                            _ui_os_set "" "darwin"        "macos"        "macOS" ;;
		windows10|win10|windows-legacy)          _ui_os_set "" "windows10"     "windows10"    "Windows 10" ;;
		windows|windows11|win11|win|msys*|mingw*|cygwin*) _ui_os_set "" "windows" "windows"   "Windows" ;;
		unix|aix)                                _ui_os_set "" "unix"          "unix"         "Unix" ;;
		*)                                       _ui_os_set ""  ""              ""             "" ;;
	esac
	unset _ui_om_key
}

_ui_os_glyph_match() {
	_ui_os_meta "${1:-}"
}

_ui_os_id() {
	_ui_os_meta "${1:-}"
	printf '%s' "${_UI_OS_ID:-${1:-}}"
}

_ui_os_cli() {
	_ui_os_meta "${1:-}"
	printf '%s' "${_UI_OS_CLI:-${1:-}}"
}

_ui_os_style() {
	_ui_os_meta "${1:-}"
	printf '%s' "${_UI_OS_STYLE:-${1:-}}"
}
_ui_os_icon() {
	_ui_oi_raw=0
	_ui_oi_space=" "
	_ui_oi_fd="1"
	while [ "$#" -gt 0 ]; do
		case "$1" in
			--raw) _ui_oi_raw=1; shift ;;
			--no-space) _ui_oi_space=""; shift ;;
			--fd)
				if [ "$#" -lt 2 ]; then
					unset _ui_oi_raw _ui_oi_space _ui_oi_fd
					return 2
				fi
				_ui_oi_fd="$2"
				shift 2
				;;
			--) shift; break ;;
			*) break ;;
		esac
	done
	if [ "${_ui_oi_raw}" -eq 0 ] && ! _ui_has_icons "${_ui_oi_fd}"; then
		unset _ui_oi_raw _ui_oi_space _ui_oi_fd
		return 0
	fi
	_UI_OS_GLYPH=""
	_ui_os_glyph_match "${1:-}"
	if [ -z "${_UI_OS_GLYPH}" ] && [ -n "${2:-}" ]; then
		_ui_os_glyph_match "${2}"
	fi
	[ -n "${_UI_OS_GLYPH}" ] || _UI_OS_GLYPH=""
	printf '%s%s' "${_UI_OS_GLYPH}" "${_ui_oi_space}"
	unset _ui_oi_raw _ui_oi_space _ui_oi_fd _UI_OS_GLYPH
}

### ================================
### INTERACTIVE PROMPT CONTRACT
### ================================
_ui_has_tty() {
	( : < "/dev/tty" && : > "/dev/tty" ) 2> "/dev/null"
}

_ui_is_interactive() {
	if [ "${UI_FORCE_INTERACTIVE:-0}" = "1" ] || [ "${HYP_FORCE_INTERACTIVE:-0}" = "1" ]; then
		return 0
	fi
	[ -t 0 ] || return 1
	_ui_has_tty && return 0
	[ -t 2 ]
}

_ui_prompt() {
	_ui_p_var="${1:-}"
	_ui_p_msg="${2:-}"
	_ui_p_def="${3-}"
	case "${_ui_p_var}" in
		""|[0-9]*|*[!A-Za-z0-9_]*)
			unset _ui_p_var _ui_p_msg _ui_p_def
			return 2
			;;
	esac
	_ui_p_ans=""
	if [ "${UI_FORCE_INTERACTIVE:-0}" = "1" ] || [ "${HYP_FORCE_INTERACTIVE:-0}" = "1" ]; then
		printf "%s" "${_ui_p_msg}" >&2
		if ! read -r _ui_p_ans; then _ui_p_ans="${_ui_p_def}"; fi
		[ -t 0 ] || printf "\n" >&2
	elif [ -t 0 ] && _ui_has_tty; then
		printf "%s" "${_ui_p_msg}" > "/dev/tty"
		if ! read -r _ui_p_ans < "/dev/tty"; then _ui_p_ans="${_ui_p_def}"; fi
	elif [ -t 0 ] && [ -t 2 ]; then
		printf "%s" "${_ui_p_msg}" >&2
		if ! read -r _ui_p_ans; then _ui_p_ans="${_ui_p_def}"; fi
	else
		eval "${_ui_p_var}=\"\${_ui_p_def}\""
		unset _ui_p_var _ui_p_msg _ui_p_def _ui_p_ans
		return 1
	fi
	eval "${_ui_p_var}=\"\${_ui_p_ans}\""
	unset _ui_p_var _ui_p_msg _ui_p_def _ui_p_ans
	return 0
}

_ui_confirm() {
	_ui_c_ans=""
	_ui_prompt _ui_c_ans "${1:-Confirmar?} [s/N]: " "n" || { unset _ui_c_ans; return 1; }
	case "${_ui_c_ans}" in
		s|S|y|Y) unset _ui_c_ans; return 0 ;;
		*) unset _ui_c_ans; return 1 ;;
	esac
}
