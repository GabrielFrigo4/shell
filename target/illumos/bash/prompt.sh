### ================================
### SHELL APPEARANCE
### ================================

PROMPT_OS_ICON="${_DETECTED_DISTRO_ICON:-$(command -v _detect_distro_icon > "/dev/null" 2>&1 && _detect_distro_icon || echo " ")}"
PROMPT_OS_COLOR="yellow"
PROMPT_OS_NAME="${_DETECTED_DISTRO_VERSION:-$(command -v _detect_distro_version > "/dev/null" 2>&1 && _detect_distro_version || command uname -v 2> "/dev/null" || command uname -r 2> "/dev/null" || echo "illumos")}"

. "${SHELL_REPO_DIR}/theme/bash.sh"
if [ -z "${_SHELL_TARGET_ENV_LOADED:-}" ] && [ -f "${SHELL_REPO_DIR}/target/illumos/environment.sh" ]; then
	. "${SHELL_REPO_DIR}/target/illumos/environment.sh"
fi

SHELL_CONTEXT="${SHELL_CONTEXT:-desktop}"
if [ -z "${_SHELL_CONTEXT_LOADED:-}" ]; then
	[ -f "${SHELL_REPO_DIR}/context/${SHELL_CONTEXT}/common.sh" ] && \
		. "${SHELL_REPO_DIR}/context/${SHELL_CONTEXT}/common.sh"
	[ -f "${SHELL_REPO_DIR}/context/${SHELL_CONTEXT}/illumos.sh" ] && \
		. "${SHELL_REPO_DIR}/context/${SHELL_CONTEXT}/illumos.sh"
	_SHELL_CONTEXT_LOADED=1
fi

### ================================
### SHELL CONFIGURATION
### ================================

[ -f "${SHELL_REPO_DIR}/target/common/bash/bash.sh" ] && \
	. "${SHELL_REPO_DIR}/target/common/bash/bash.sh"
