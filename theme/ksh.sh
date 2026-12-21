### ================================
### KORN SHELL APPEARANCE
### ================================

_base_dir="${SHELL_REPO_DIR:-/usr/local/share/shell}"
[ -f "${_base_dir}/theme/common/colors.sh" ] && . "${_base_dir}/theme/common/colors.sh"
[ -f "${_base_dir}/theme/common/git.sh" ] && . "${_base_dir}/theme/common/git.sh"
unset _base_dir

if [ -z "${_THEME_USER:-}" ]; then
	_THEME_USER="${USER:-${USERNAME:-${LOGNAME:-$(command id -un 2> "/dev/null" || echo "user")}}}"
fi
if [ -z "${_THEME_UID:-}" ]; then
	_THEME_UID="${EUID:-$(command id -u 2> "/dev/null" || echo 1000)}"
fi
if [ -z "${_THEME_HOST:-}" ]; then
	_THEME_HOST="${HOSTNAME:-$(command uname -n 2> "/dev/null" || echo "host")}"
	_THEME_HOST="${_THEME_HOST%%.*}"
fi

_ksh_prompt() {
	local _shell_name="ksh"
	local _THEME_NO_BRACKETS=0
	case "${0#-}" in
		sh|*/sh) _shell_name="sh"; _THEME_NO_BRACKETS=1 ;;
	esac
	_setup_colors

	local _pwd="${PWD:-$(command pwd)}"
	if [ "${_pwd}" = "${HOME}" ]; then
		_pwd="~"
	elif [ "${_pwd}" = "/" ]; then
		_pwd="/"
	else
		_pwd="${_pwd##*/}"
		[ -z "${_pwd}" ] && _pwd="/"
	fi

	local _subsystem="${PROMPT_SHELL_SUBSYSTEM:-}"
	local _branch _is_dirty
	_git_branch

	local _mode="pty"
	if command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty; then
		_mode="tty"
	fi

	local _style="${PROMPT_STYLE:-multi}"
	[ "${_mode}" = "tty" ] && _style="${PROMPT_STYLE:-single}"
	case "${_style}" in
		single|single-mini) ;;
		multi|multi-mini) [ "${_mode}" = "tty" ] && _style="single" ;;
		*) _style="single" ;;
	esac

	local _user="${USER:-${USERNAME:-${LOGNAME:-${_THEME_USER}}}}"
	local _user_color="${_theme_color_green}"
	local _user_icon_color="${_theme_color_blue}"
	local _terminal_color="${_theme_color_blue}"
	local _prompt_symbol="\$"
	local _prompt_symbol_color="${_theme_color_cyan}"
	if [ "${EUID:-${_THEME_UID}}" -eq 0 ]; then
		_user="root"
		_user_icon_color="${_theme_color_red}"
		_terminal_color="${_theme_color_red}"
		if [ "${_mode}" = "tty" ]; then
			_user_color="${_theme_color_red}"
		else
			_user_color="${_theme_color_magenta}"
		fi
		_prompt_symbol="#"
		_prompt_symbol_color="${_theme_color_red}"
	fi

	local _host="${HOSTNAME:-${_THEME_HOST}}"
	_host="${_host%%.*}"

	local _os_icon="${PROMPT_OS_ICON:-${_DETECTED_DISTRO_ICON:- }}"
	local _os_name="${PROMPT_OS_NAME:-${_DETECTED_DISTRO_VERSION:-$(_detect_distro_version 2> "/dev/null" || _detect_kernel_release 2> "/dev/null" || uname -r 2> "/dev/null" || uname -s 2> "/dev/null" || echo "UNIX")}}"
	_os_name="${_os_name%%[-+~_]*}"
	local _kernel_release=""
	if [ -n "${PROMPT_KERNEL_VERSION+x}" ]; then
		_kernel_release="${PROMPT_KERNEL_VERSION}"
	else
		_kernel_release="${_DETECTED_KERNEL_RELEASE:-$(_detect_kernel_release 2> "/dev/null" || uname -r 2> "/dev/null" || echo "")}"
	fi
	_kernel_release="${_kernel_release%%[-+~_]*}"
	local _os_type="${PROMPT_OS_TYPE:-${_DETECTED_OS:-$(_detect_os 2> "/dev/null" || uname -s 2> "/dev/null" | tr '[:upper:]' '[:lower:]' || echo "unix")}}"

	local _os_color="${_theme_color_blue}"
	case "${PROMPT_OS_COLOR:-blue}" in
		red)     _os_color="${_theme_color_red}" ;;
		green)   _os_color="${_theme_color_green}" ;;
		yellow)  _os_color="${_theme_color_yellow}" ;;
		blue)    _os_color="${_theme_color_blue}" ;;
		magenta) _os_color="${_theme_color_magenta}" ;;
		cyan)    _os_color="${_theme_color_cyan}" ;;
		white)   _os_color="${_theme_color_white}" ;;
		*)       _os_color="${_theme_color_blue}" ;;
	esac

	local _base_dir="${SHELL_REPO_DIR:-/usr/local/share/shell}"
	if [ "${_mode}_${_style}" != "${_LOADED_PROMPT_STYLE_KSH:-}" ]; then
		if [ -f "${_base_dir}/theme/styles/${_mode}/${_style}.sh" ]; then
			. "${_base_dir}/theme/styles/${_mode}/${_style}.sh"
			_LOADED_PROMPT_STYLE_KSH="${_mode}_${_style}"
		fi
	fi

	if command -v _theme_render > "/dev/null" 2>&1; then
		_theme_render
	fi

	if [ -t 2 ]; then
		if [ "${_mode}" = "tty" ]; then
			[ "${TERM:-}" = "linux" ] && [ "${_os_type}" = "linux" ] && printf '\x1b%s\x1b[?16;238;0c' '%G' >&2
		elif [ "${TERM:-}" != "dumb" ]; then
			printf '\x1b[1 q' >&2
		fi
	fi

	if [ -n "${PS1:-}" ]; then
		printf '%s' "${PS1}"
	fi
}

export PS1='$(_ksh_prompt)'

_update_prompt() {
	_ksh_prompt "$@"
}
