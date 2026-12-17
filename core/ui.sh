# ----------------------------------------------------------------
# Core: Universal Shell UI & Emission Helper
# ----------------------------------------------------------------

### ================================
### ANSI ESCAPE SEQUENCES
### ================================
if [ -z "${_SHELL_ESC:-}" ] || [ "${#_SHELL_ESC}" -ne 1 ]; then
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
_ui_color_magenta="${_SHELL_ESC}[1;35m"

_ui_has_color() {
	[ -z "${NO_COLOR:-}" ] || return 1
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
		printf '%s  ↳%s %s\n' "${_ui_color_blue}" "${_ui_color_reset}" "$*"
	elif _ui_has_color; then
		printf '%s  ->%s %s\n' "${_ui_color_blue}" "${_ui_color_reset}" "$*"
	else
		printf '  -> %s\n' "$*"
	fi
}

_ui_ok() {
	if _ui_has_icons; then
		printf '%s  ✅%s %s\n' "${_ui_color_green}" "${_ui_color_reset}" "$*"
	elif _ui_has_color; then
		printf '%s  OK%s %s\n' "${_ui_color_green}" "${_ui_color_reset}" "$*"
	else
		printf '  OK %s\n' "$*"
	fi
}

_ui_warn() {
	if _ui_has_icons 2; then
		printf '%s  ⚠️ %s %s\n' "${_ui_color_yellow}" "${_ui_color_reset}" "$*" >&2
	elif _ui_has_color 2; then
		printf '%s  WARN%s %s\n' "${_ui_color_yellow}" "${_ui_color_reset}" "$*" >&2
	else
		printf '  WARN %s\n' "$*" >&2
	fi
}

_ui_err() {
	if _ui_has_icons 2; then
		printf '%s  ❌%s %s\n' "${_ui_color_red}" "${_ui_color_reset}" "$*" >&2
	elif _ui_has_color 2; then
		printf '%s  FAIL%s %s\n' "${_ui_color_red}" "${_ui_color_reset}" "$*" >&2
	else
		printf '  FAIL %s\n' "$*" >&2
	fi
}

_ui_info() {
	if _ui_has_icons; then
		printf '%s  ℹ️ %s %s\n' "${_ui_color_magenta}" "${_ui_color_reset}" "$*"
	elif _ui_has_color; then
		printf '%s  INFO%s %s\n' "${_ui_color_magenta}" "${_ui_color_reset}" "$*"
	else
		printf '  INFO %s\n' "$*"
	fi
}

_ui_banner() {
	local _title="$1"
	local _separator="================================================================"
	printf '\n'
	if _ui_has_color; then
		printf '%s%s%s\n' "${_ui_color_cyan}" "${_separator}" "${_ui_color_reset}"
		printf '%s  %s%s\n' "${_ui_color_bold}" "${_title}" "${_ui_color_reset}"
		printf '%s%s%s\n' "${_ui_color_cyan}" "${_separator}" "${_ui_color_reset}"
	else
		printf '%s\n' "${_separator}"
		printf '  %s\n' "${_title}"
		printf '%s\n' "${_separator}"
	fi
	printf '\n'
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
