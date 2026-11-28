### ================================
### PTY MULTI PROMPT THEME
### ================================

_theme_render() {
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
