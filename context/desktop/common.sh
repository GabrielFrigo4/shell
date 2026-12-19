### ================================
### DESKTOP CONTEXT COMMON
### ================================

### --------------------------------
### SESSION & GRAPHICAL THEME
### --------------------------------
[ -n "${SHELL_REPO_DIR:-}" ] && [ -f "${SHELL_REPO_DIR}/target/common/session.sh" ] && . "${SHELL_REPO_DIR}/target/common/session.sh"

export ELECTRON_OZONE_PLATFORM_HINT="auto"
export _JAVA_AWT_WM_NONREPARENTING=1
export SAL_USE_VCLPLUGIN="gtk3"
export PYTHONPYCACHEPREFIX="${XDG_CACHE_HOME:-${HOME}/.cache}/pycache"

if { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } && command -v _desktop_apply_theme_context > "/dev/null" 2>&1; then
	_desktop_apply_theme_context
fi

### --------------------------------
### LIGHTWEIGHT CLI ALIASES
### --------------------------------
if ! PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v delta > "/dev/null" 2>&1 && PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v git-delta > "/dev/null" 2>&1; then
	alias delta="git-delta"
fi
