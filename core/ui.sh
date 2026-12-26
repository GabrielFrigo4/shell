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
### CANONICAL OS GLYPH LOOKUP
### ================================
_ui_os_glyph_match() {
	_ui_og_key="${1:-}"
	case "${_ui_og_key}" in
		*[A-Z]*) _ui_og_key="$(printf '%s' "${_ui_og_key}" | command tr '[:upper:]' '[:lower:]')" ;;
	esac
	case "${_ui_og_key}" in
		fedora)                                  _UI_OS_GLYPH="" ;;
		arch)                                    _UI_OS_GLYPH="" ;;
		manjaro)                                 _UI_OS_GLYPH="" ;;
		endeavouros)                             _UI_OS_GLYPH="" ;;
		garuda)                                  _UI_OS_GLYPH="󰛓" ;;
		cachyos)                                 _UI_OS_GLYPH="" ;;
		artix)                                   _UI_OS_GLYPH="" ;;
		debian)                                  _UI_OS_GLYPH="" ;;
		devuan)                                  _UI_OS_GLYPH="" ;;
		ubuntu)                                  _UI_OS_GLYPH="" ;;
		kubuntu)                                 _UI_OS_GLYPH="" ;;
		xubuntu)                                 _UI_OS_GLYPH="" ;;
		lubuntu)                                 _UI_OS_GLYPH="" ;;
		linuxmint|mint)                          _UI_OS_GLYPH="" ;;
		pop)                                     _UI_OS_GLYPH="" ;;
		kali)                                    _UI_OS_GLYPH="" ;;
		parrot)                                  _UI_OS_GLYPH="" ;;
		tails)                                   _UI_OS_GLYPH="" ;;
		mx)                                      _UI_OS_GLYPH="" ;;
		zorin)                                   _UI_OS_GLYPH="" ;;
		elementary)                              _UI_OS_GLYPH="" ;;
		neon)                                    _UI_OS_GLYPH="" ;;
		nobara)                                  _UI_OS_GLYPH="" ;;
		solus)                                   _UI_OS_GLYPH="" ;;
		slackware)                               _UI_OS_GLYPH="" ;;
		raspbian)                                _UI_OS_GLYPH="" ;;
		rocky)                                   _UI_OS_GLYPH="" ;;
		alma|almalinux)                          _UI_OS_GLYPH="" ;;
		centos)                                  _UI_OS_GLYPH="" ;;
		rhel)                                    _UI_OS_GLYPH="" ;;
		ol|oracle|oraclelinux)                   _UI_OS_GLYPH="󰌷" ;;
		azurelinux|mariner)                      _UI_OS_GLYPH="󰠅" ;;
		amzn|amazon|amazonlinux)                 _UI_OS_GLYPH="" ;;
		flatcar)                                 _UI_OS_GLYPH="" ;;
		talos)                                   _UI_OS_GLYPH="󱃾" ;;
		qubes)                                   _UI_OS_GLYPH="" ;;
		guix)                                    _UI_OS_GLYPH="" ;;
		openwrt)                                 _UI_OS_GLYPH="" ;;
		puppy)                                   _UI_OS_GLYPH="" ;;
		mageia)                                  _UI_OS_GLYPH="" ;;
		opensuse*|sles)                          _UI_OS_GLYPH="" ;;
		void)                                    _UI_OS_GLYPH="" ;;
		alpine)                                  _UI_OS_GLYPH="" ;;
		gentoo)                                  _UI_OS_GLYPH="" ;;
		nixos)                                   _UI_OS_GLYPH="" ;;
		linux|tux)                               _UI_OS_GLYPH="" ;;
		android)                                 _UI_OS_GLYPH="" ;;
		freebsd|ghostbsd|nomadbsd)               _UI_OS_GLYPH="" ;;
		openbsd)                                 _UI_OS_GLYPH="" ;;
		netbsd)                                  _UI_OS_GLYPH="" ;;
		dragonfly|dragonflybsd)                  _UI_OS_GLYPH="" ;;
		solaris|sunos)                           _UI_OS_GLYPH="󰖨" ;;
		omnios|smartos|openindiana|illumos)      _UI_OS_GLYPH="" ;;
		macos|darwin)                            _UI_OS_GLYPH="" ;;
		windows10|win10|windows-legacy)          _UI_OS_GLYPH="" ;;
		windows|windows11|win11|win|msys*|mingw*|cygwin*) _UI_OS_GLYPH="" ;;
		unix|aix)                                _UI_OS_GLYPH="" ;;
		*)                                       _UI_OS_GLYPH="" ;;
	esac
	unset _ui_og_key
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
