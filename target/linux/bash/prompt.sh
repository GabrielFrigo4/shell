### ================================
### SHELL APPEARANCE
### ================================

unset PROMPT_OS_ICON PROMPT_OS_COLOR PROMPT_OS_NAME PROMPT_KERNEL_VERSION PROMPT_SHELL_SUBSYSTEM
PROMPT_OS_ICON="${_DETECTED_DISTRO_ICON:-$(command -v _detect_distro_icon > "/dev/null" 2>&1 && _detect_distro_icon)}"
PROMPT_OS_COLOR="blue"
PROMPT_OS_NAME="${_DETECTED_DISTRO_VERSION:-$(command -v _detect_distro_version > "/dev/null" 2>&1 && _detect_distro_version)}"

[ -f "${SHELL_REPO_DIR:-}/theme/bash.sh" ] && \
	. "${SHELL_REPO_DIR:-}/theme/bash.sh"
if [ -z "${_SHELL_TARGET_ENV_LOADED:-}" ] && [ -f "${SHELL_REPO_DIR:-}/target/linux/environment.sh" ]; then
	. "${SHELL_REPO_DIR:-}/target/linux/environment.sh"
fi

SHELL_CONTEXT="${SHELL_CONTEXT:-desktop}"
if [ -z "${_SHELL_CONTEXT_LOADED:-}" ]; then
	[ -f "${SHELL_REPO_DIR:-}/context/${SHELL_CONTEXT}/common.sh" ] && \
		. "${SHELL_REPO_DIR:-}/context/${SHELL_CONTEXT}/common.sh"
	[ -f "${SHELL_REPO_DIR:-}/context/${SHELL_CONTEXT}/linux.sh" ] && \
		. "${SHELL_REPO_DIR:-}/context/${SHELL_CONTEXT}/linux.sh"
	_SHELL_CONTEXT_LOADED=1
fi

### ================================
### SHELL CONFIGURATION
### ================================

[ -f "${SHELL_REPO_DIR:-}/target/common/bash/bash.sh" ] && \
	. "${SHELL_REPO_DIR:-}/target/common/bash/bash.sh"
