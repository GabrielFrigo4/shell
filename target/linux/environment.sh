### ================================
### SHELL ENVIRONMENT
### ================================

### --------------------------------
### PATH
### --------------------------------
path-front "${HOME}/.local/bin" "${HOME}/.cargo/bin"
path-back  "${HOME}/.platformio/penv/bin"


### --------------------------------
### COMMANDS
### --------------------------------
PATH="${_SHELL_SCAN_PATH:-${PATH}}" command -v incus > "/dev/null" 2>&1 && alias incus="LC_ALL=C incus"
_SHELL_TARGET_ENV_LOADED=1
