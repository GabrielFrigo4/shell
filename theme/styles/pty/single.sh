### ================================
### PTY SINGLE PROMPT THEME
### ================================

_theme_layout() {
	_trim_string "${_os_name}" 5 "~"
	_os_name="${_trimmed}"

	local _kernel_info=""
	if [ "${_os_type:-}" = "linux" ] && [ -n "${_kernel_release:-}" ]; then
		_trim_string "${_kernel_release}" 8 "~"
		_kernel_release="${_trimmed}"
		_kernel_info=" ${_theme_color_blue} ${_theme_color_magenta}${_kernel_release}"
	elif [ "${_os_type:-}" = "windows" ] && [ -n "${_kernel_release:-}" ]; then
		_trim_string "${_kernel_release}" 8 "~"
		_kernel_release="${_trimmed}"
		_kernel_info=" ${_theme_color_blue}󰣆 ${_theme_color_magenta}${_kernel_release}"
	fi

	local _git_frame_string=""
	local _indicator=""
	if [ -n "${_branch}" ]; then
		[ -n "${_is_dirty}" ] && _indicator="${_theme_color_yellow}*"
		_git_frame_string=" ${_theme_color_red}󰊢 ${_theme_color_magenta}${_indicator}"
	fi

	local _sub_info=""
	[ -n "${_subsystem:-}" ] && _sub_info=" ${_theme_color_blue} ${_theme_color_magenta}${_subsystem}"

	_fixed_string="${_theme_color_delimiter}${_os_color}${_os_icon}${_theme_color_magenta}${_os_name}${_kernel_info}${_sub_info} ${_theme_color_blue} ${_theme_color_magenta}${_shell_name}${_theme_color_delimiter} ${_theme_color_yellow} ${_theme_color_cyan}${_git_frame_string} ${_terminal_color}${_theme_color_reset} "
}

_theme_render() {
	local _kernel_info=""
	if [ "${_os_type:-}" = "linux" ] && [ -n "${_kernel_release:-}" ]; then
		_kernel_info=" ${_theme_color_blue} ${_theme_color_magenta}${_kernel_release}"
	elif [ "${_os_type:-}" = "windows" ] && [ -n "${_kernel_release:-}" ]; then
		_kernel_info=" ${_theme_color_blue}󰣆 ${_theme_color_magenta}${_kernel_release}"
	fi

	local _git_info=""
	if [ -n "${_branch}" ]; then
		local _indicator=""
		[ -n "${_is_dirty}" ] && _indicator="${_theme_color_yellow}*"
		_git_info=" ${_theme_color_red}󰊢 ${_theme_color_magenta}${_branch}${_indicator}"
	fi

	local _sub_info=""
	[ -n "${_subsystem:-}" ] && _sub_info=" ${_theme_color_blue} ${_theme_color_magenta}${_subsystem}"

	PS1="${_theme_color_delimiter}${_os_color}${_os_icon}${_theme_color_magenta}${_os_name}${_kernel_info}${_sub_info} ${_theme_color_blue} ${_theme_color_magenta}${_shell_name}${_theme_color_delimiter} ${_theme_color_yellow} ${_theme_color_cyan}${_pwd}${_git_info} ${_terminal_color}${_theme_color_reset} "
	[ -n "${ZSH_VERSION:-}" ] && export PROMPT="${PS1}"
	return 0
}
