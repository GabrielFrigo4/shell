### ================================
### PTY MULTI MINI PROMPT THEME
### ================================

_theme_render() {
	local _newline="
"
	local _delimiter="${_theme_color_delimiter}"
	local _git_info=""
	if [ -n "${_branch}" ]; then
		local _indicator=""
		[ -n "${_is_dirty}" ] && _indicator="${_theme_color_yellow}*"
		_git_info="─${_delimiter}${_theme_color_red}󰊢 ${_theme_color_magenta}${_branch}${_indicator}${_delimiter}"
	fi

	local _sub_info=""
	[ -n "${_subsystem:-}" ] && _sub_info=" ${_theme_color_blue} ${_theme_color_magenta}${_subsystem}"

	local _root_info=""
	if [ "${EUID:-${_THEME_UID:-1000}}" -eq 0 ]; then
		_root_info="─${_delimiter}${_user_icon_color:-${_theme_color_red}} ${_user_color}${_user}${_delimiter}"
	fi

	PS1="${_newline}${_delimiter}┌─${_os_color}${_os_icon}${_theme_color_magenta}${_os_name}${_sub_info} ${_theme_color_blue} ${_theme_color_magenta}${_shell_name}${_delimiter}─${_theme_color_yellow} ${_theme_color_cyan}${_pwd}${_delimiter}${_root_info}${_git_info}"
	PS1="${PS1}${_newline}${_delimiter}└─${_terminal_color}${_theme_color_reset} "

	[ -n "${ZSH_VERSION:-}" ] && export PROMPT="${PS1}"
	return 0
}
