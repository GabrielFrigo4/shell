### ================================
### PTY MULTI PROMPT THEME
### ================================

_theme_raw_sgr() {
	local _s="$1"
	_s="${_s#\\\[}"
	_s="${_s%\\\]}"
	printf '%s' "${_s}"
}

_theme_layout() {
	_trim_string "${_os_name}" 5 "~"
	_os_name="${_trimmed}"

	local _e="${_THEME_ESCAPE}"
	local _newline="
"
	local _os_raw="$(_theme_raw_sgr "${_os_color}")"
	local _git_frame=""
	if [ -n "${_branch}" ]; then
		local _indicator=""
		[ -n "${_is_dirty}" ] && _indicator="${_e}[93m*"
		_git_frame="─${_e}[91m󰊢 ${_e}[95m${_indicator}${_e}[90m"
	fi

	local _root_frame=""
	if [ "${EUID:-${_THEME_UID:-1000}}" -eq 0 ]; then
		_root_frame="─${_e}[91m ${_e}[95mroot${_e}[90m"
	fi

	local _line1="${_e}[90m┌─${_os_raw}${_os_icon}${_e}[95m${_os_name} ${_e}[94m ${_e}[95m${_shell_name}${_e}[90m─${_e}[93m ${_e}[96m${_e}[90m${_root_frame}${_git_frame}"
	_fixed_string="\[${_line1}${_newline}${_e}[90m\]└─${_terminal_color}${_theme_color_reset} "
}

_theme_render() {
	if [ "${_shell_name:-}" = "sh" ]; then
		local _e="${_THEME_ESCAPE}"
		local _newline="
"
		local _os_raw="$(_theme_raw_sgr "${_os_color}")"
		local _git_info=""
		if [ -n "${_branch}" ]; then
			local _indicator=""
			[ -n "${_is_dirty}" ] && _indicator="${_e}[93m*"
			_git_info="─${_e}[91m󰊢 ${_e}[95m${_branch}${_indicator}${_e}[90m"
		fi

		local _root_info=""
		if [ "${EUID:-${_THEME_UID:-1000}}" -eq 0 ]; then
			_root_info="─${_e}[91m ${_e}[95mroot${_e}[90m"
		fi

		local _line1="${_e}[90m┌─${_os_raw}${_os_icon}${_e}[95m${_os_name} ${_e}[94m ${_e}[95m${_shell_name}${_e}[90m─${_e}[93m ${_e}[96m${_pwd}${_e}[90m${_root_info}${_git_info}"
		PS1="\[${_line1}${_newline}${_e}[90m\]└─${_terminal_color}${_theme_color_reset} "
		return 0
	fi

	local _delimiter="${_theme_color_delimiter}"
	local _git_info=""
	if [ -n "${_branch}" ]; then
		local _indicator=""
		[ -n "${_is_dirty}" ] && _indicator="${_theme_color_yellow}*"
		_git_info=" ${_delimiter}${_theme_color_red}󰊢 ${_theme_color_magenta}${_branch}${_indicator}${_delimiter}"
	fi

	local _time=""
	local _date=""
	if [ -n "${ZSH_VERSION:-}" ]; then
		_time="%D{%H:%M:%S}"
		_date="%D{%d/%m/%y}"
	elif [ -n "${BASH_VERSION:-}" ]; then
		_time="\t"
		_date="\D{%d/%m/%y}"
	else
		local _datetime="$(command date '+%H:%M:%S %d/%m/%y' 2> "/dev/null" || true)"
		_time="${_datetime% *}"
		_date="${_datetime#* }"
	fi

	local _newline="
"

	local _kernel_info=""
	if [ "${_os_type:-}" = "linux" ] && [ -n "${_kernel_release:-}" ]; then
		_kernel_info=" ${_theme_color_blue} ${_theme_color_magenta}${_kernel_release}"
	elif [ "${_os_type:-}" = "windows" ] && [ -n "${_kernel_release:-}" ]; then
		_kernel_info=" ${_theme_color_blue}󰣆 ${_theme_color_magenta}${_kernel_release}"
	fi

	local _sub_info=""
	[ -n "${_subsystem:-}" ] && _sub_info=" ${_theme_color_blue} ${_theme_color_magenta}${_subsystem}"

	PS1="${_newline}${_delimiter}${_os_color}${_os_icon}${_theme_color_magenta}${_os_name}${_kernel_info}${_sub_info} ${_theme_color_blue} ${_theme_color_magenta}${_shell_name}${_delimiter}"
	PS1="${PS1}${_newline}${_delimiter}┌──${_theme_color_blue} ${_theme_color_green}${_time}${_delimiter}─${_theme_color_blue} ${_theme_color_green}${_date}${_delimiter}─${_theme_color_yellow} ${_theme_color_cyan}${_pwd}${_delimiter}─ ${_user_icon_color:-${_theme_color_blue}} ${_user_color}${_user}${_delimiter}${_git_info}"
	PS1="${PS1}${_newline}${_delimiter}└─${_terminal_color}${_theme_color_reset} "

	[ -n "${ZSH_VERSION:-}" ] && export PROMPT="${PS1}"
	return 0
}
