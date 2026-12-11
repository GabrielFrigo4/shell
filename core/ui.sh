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
	if _ui_has_color; then
		printf '%s  ↳%s %s\n' "${_ui_color_blue}" "${_ui_color_reset}" "$*"
	else
		printf '  -> %s\n' "$*"
	fi
}

_ui_ok() {
	if _ui_has_color; then
		printf '%s  ✅%s %s\n' "${_ui_color_green}" "${_ui_color_reset}" "$*"
	else
		printf '  OK %s\n' "$*"
	fi
}

_ui_warn() {
	if _ui_has_color; then
		printf '%s  ⚠️ %s %s\n' "${_ui_color_yellow}" "${_ui_color_reset}" "$*"
	else
		printf '  WARN %s\n' "$*"
	fi
}

_ui_err() {
	if _ui_has_color 2; then
		printf '%s  ❌%s %s\n' "${_ui_color_red}" "${_ui_color_reset}" "$*" >&2
	else
		printf '  FAIL %s\n' "$*" >&2
	fi
}

_ui_info() {
	if _ui_has_color; then
		printf '%s  ℹ️ %s %s\n' "${_ui_color_magenta}" "${_ui_color_reset}" "$*"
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
