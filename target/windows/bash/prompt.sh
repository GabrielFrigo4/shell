### ================================
### SHELL APPEARANCE
### ================================

unset PROMPT_OS_ICON PROMPT_OS_COLOR PROMPT_OS_NAME PROMPT_KERNEL_VERSION PROMPT_SHELL_SUBSYSTEM
PROMPT_OS_ICON="${_DETECTED_DISTRO_ICON:-$(command -v _detect_distro_icon > "/dev/null" 2>&1 && _detect_distro_icon || echo " ")}"
PROMPT_OS_COLOR="blue"
PROMPT_OS_NAME="${_DETECTED_DISTRO_VERSION:-$(command -v _detect_distro_version > "/dev/null" 2>&1 && _detect_distro_version)}"
PROMPT_KERNEL_VERSION="${_DETECTED_NT_VERSION:-$(command -v _detect_nt_version > "/dev/null" 2>&1 && _detect_nt_version)}"
PROMPT_SHELL_SUBSYSTEM="$(command -v _detect_windows_subsystem > "/dev/null" 2>&1 && _detect_windows_subsystem)"

[ -f "${SHELL_REPO_DIR:-}/theme/bash.sh" ] && \
	. "${SHELL_REPO_DIR:-}/theme/bash.sh"

### ================================
### SHELL ENVIRONMENT
### ================================

command_not_found_handle() {
	local _command_name="${1:-}"
	local _extension=""
	[ -n "${_command_name}" ] || return 127
	[ "$#" -ge 1 ] && shift 1
	for _extension in .bat .cmd .exe; do
		if command -v "${_command_name}${_extension}" > "/dev/null" 2>&1; then
			"${_command_name}${_extension}" "$@"
			return "$?"
		fi
	done
	echo "bash: ${_command_name}: command not found" >&2
	return 127
}

if [ -z "${_SHELL_TARGET_ENV_LOADED:-}" ] && [ -f "${SHELL_REPO_DIR:-}/target/windows/environment.sh" ]; then
	. "${SHELL_REPO_DIR:-}/target/windows/environment.sh"
fi

SHELL_CONTEXT="${SHELL_CONTEXT:-desktop}"
if [ -z "${_SHELL_CONTEXT_LOADED:-}" ]; then
	[ -f "${SHELL_REPO_DIR:-}/context/${SHELL_CONTEXT}/common.sh" ] && \
		. "${SHELL_REPO_DIR:-}/context/${SHELL_CONTEXT}/common.sh"
	[ -f "${SHELL_REPO_DIR:-}/context/${SHELL_CONTEXT}/windows.sh" ] && \
		. "${SHELL_REPO_DIR:-}/context/${SHELL_CONTEXT}/windows.sh"
	_SHELL_CONTEXT_LOADED=1
fi

### ================================
### SHELL CONFIGURATION
### ================================

[ -f "${SHELL_REPO_DIR:-}/target/common/bash/bash.sh" ] && \
	. "${SHELL_REPO_DIR:-}/target/common/bash/bash.sh"
