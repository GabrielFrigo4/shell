# ----------------------------------------------------------------
# Library: System Package, Network & Lifecycle Dispatcher
# ----------------------------------------------------------------

### ================================
### SYSTEM SUBMODULE LOADER
### ================================
unset _SHELL_SYSTEM_COMMON_LOADED _SHELL_SYSTEM_PACKAGES_LOADED _SHELL_SYSTEM_TOOLS_LOADED _SHELL_SYSTEM_NETWORK_LOADED _SHELL_SYSTEM_FIREWALL_LOADED _SHELL_SYSTEM_LIFECYCLE_LOADED _SHELL_SYSTEM_RESTORE_LOADED _SYS_DIR _SYS_PY 2> "/dev/null" || true

_shell_load_system_module() {
	_smod="${1:-}"
	[ -n "${_smod}" ] || return 1
	if [ -n "${SHELL_REPO_DIR:-}" ] && [ -f "${SHELL_REPO_DIR}/library/system/${_smod}" ]; then
		. "${SHELL_REPO_DIR}/library/system/${_smod}"
	elif [ -f "${HOME}/.local/share/shell/library/system/${_smod}" ]; then
		. "${HOME}/.local/share/shell/library/system/${_smod}"
	elif [ -f "${HOME}/.config/shell/library/system/${_smod}" ]; then
		. "${HOME}/.config/shell/library/system/${_smod}"
	elif [ -f "${HOME}/.shell/library/system/${_smod}" ]; then
		. "${HOME}/.shell/library/system/${_smod}"
	elif [ -f "/usr/local/share/shell/library/system/${_smod}" ]; then
		. "/usr/local/share/shell/library/system/${_smod}"
	elif [ -f "./library/system/${_smod}" ]; then
		. "./library/system/${_smod}"
	else
		unset _smod
		return 1
	fi
	unset _smod
}

### ================================
### LAZY PACKAGES MODULE
### ================================
_shell_load_system_packages() {
	[ -n "${_SHELL_SYSTEM_PACKAGES_LOADED:-}" ] && return 0
	_shell_load_system_module "packages.sh" && _SHELL_SYSTEM_PACKAGES_LOADED=1
}

update-pacman()   { _shell_load_system_packages && update-pacman "$@"; }
update-apt()      { _shell_load_system_packages && update-apt "$@"; }
update-dnf()      { _shell_load_system_packages && update-dnf "$@"; }
update-zypper()   { _shell_load_system_packages && update-zypper "$@"; }
update-xbps()     { _shell_load_system_packages && update-xbps "$@"; }
update-apk()      { _shell_load_system_packages && update-apk "$@"; }
update-pkg()      { _shell_load_system_packages && update-pkg "$@"; }
update-aur()      { _shell_load_system_packages && update-aur "$@"; }
update-flatpak()  { _shell_load_system_packages && update-flatpak "$@"; }
update-snap()     { _shell_load_system_packages && update-snap "$@"; }
update-pkg-add()  { _shell_load_system_packages && update-pkg-add "$@"; }
update-pkgin()    { _shell_load_system_packages && update-pkgin "$@"; }
update-ips()      { _shell_load_system_packages && update-ips "$@"; }
update-brew()     { _shell_load_system_packages && update-brew "$@"; }
update-mas()      { _shell_load_system_packages && update-mas "$@"; }
update-tdnf()     { _shell_load_system_packages && update-tdnf "$@"; }
update-guix()     { _shell_load_system_packages && update-guix "$@"; }
update-opkg()     { _shell_load_system_packages && update-opkg "$@"; }
update-emerge()   { _shell_load_system_packages && update-emerge "$@"; }
update-nix()      { _shell_load_system_packages && update-nix "$@"; }
update-eopkg()    { _shell_load_system_packages && update-eopkg "$@"; }
update-slackpkg() { _shell_load_system_packages && update-slackpkg "$@"; }
update-agy()      { _shell_load_system_packages && update-agy "$@"; }
update-system()   { _shell_load_system_packages && update-system "$@"; }

### ================================
### LAZY TOOLS MODULE
### ================================
_shell_load_system_tools() {
	[ -n "${_SHELL_SYSTEM_TOOLS_LOADED:-}" ] && return 0
	_shell_load_system_module "tools.sh" && _SHELL_SYSTEM_TOOLS_LOADED=1
}

update-npm()      { _shell_load_system_tools && update-npm "$@"; }
update-pnpm()     { _shell_load_system_tools && update-pnpm "$@"; }
update-bun()      { _shell_load_system_tools && update-bun "$@"; }
update-deno()     { _shell_load_system_tools && update-deno "$@"; }
update-uv()       { _shell_load_system_tools && update-uv "$@"; }
update-pipx()     { _shell_load_system_tools && update-pipx "$@"; }
update-rustup()   { _shell_load_system_tools && update-rustup "$@"; }
update-cargo()    { _shell_load_system_tools && update-cargo "$@"; }
update-go()       { _shell_load_system_tools && update-go "$@"; }
update-zig()      { _shell_load_system_tools && update-zig "$@"; }
update-gem()      { _shell_load_system_tools && update-gem "$@"; }
update-composer() { _shell_load_system_tools && update-composer "$@"; }
update-mise()     { _shell_load_system_tools && update-mise "$@"; }
update-tools()    { _shell_load_system_tools && update-tools "$@"; }

### ================================
### LAZY NETWORK MODULE
### ================================
_shell_load_system_network() {
	[ -n "${_SHELL_SYSTEM_NETWORK_LOADED:-}" ] && return 0
	_shell_load_system_module "network.sh" && _SHELL_SYSTEM_NETWORK_LOADED=1
}

update-wifi()    { _shell_load_system_network && update-wifi "$@"; }
update-network() { _shell_load_system_network && update-network "$@"; }
update-linux()   { _shell_load_system_network && update-linux "$@"; }
update-ports()   { _shell_load_system_network && update-ports "$@"; }
net-switch()     { _shell_load_system_network && net-switch "$@"; }
net-heal()       { _shell_load_system_network && net-heal "$@"; }

alias upp="update-ports"
alias upport="update-ports"
alias upprts="update-ports"
alias net-use="net-switch"
alias nsw="net-switch"
alias netsw="net-switch"

### ================================
### LAZY FIREWALL MODULE
### ================================
_shell_load_system_firewall() {
	[ -n "${_SHELL_SYSTEM_FIREWALL_LOADED:-}" ] && return 0
	_shell_load_system_module "firewall.sh" && _SHELL_SYSTEM_FIREWALL_LOADED=1
}

pf-status() { _shell_load_system_firewall && pf-status "$@"; }
pf-open()   { _shell_load_system_firewall && pf-open "$@"; }
pf-close()  { _shell_load_system_firewall && pf-close "$@"; }
pf-log()    { _shell_load_system_firewall && pf-log "$@"; }
pf-unban()  { _shell_load_system_firewall && pf-unban "$@"; }

### ================================
### LAZY LIFECYCLE MODULE
### ================================
_shell_load_system_lifecycle() {
	[ -n "${_SHELL_SYSTEM_LIFECYCLE_LOADED:-}" ] && return 0
	_shell_load_system_module "lifecycle.sh" && _SHELL_SYSTEM_LIFECYCLE_LOADED=1
}

clean-system()       { _shell_load_system_lifecycle && clean-system "$@"; }
update-packages()    { _shell_load_system_lifecycle && update-packages "$@"; }
update-environment() { _shell_load_system_lifecycle && update-environment "$@"; }
update-all()         { _shell_load_system_lifecycle && update-all "$@"; }
poweroff()     { _shell_load_system_lifecycle && poweroff "$@"; }
reboot()       { _shell_load_system_lifecycle && reboot "$@"; }

alias cleansys="clean-system"
alias clearsys="clean-system"
alias sysclean="clean-system"
alias syscls="clean-system"
alias clear-system="clean-system"

### ================================
### LAZY RESTORE MODULE
### ================================
_shell_load_system_restore() {
	[ -n "${_SHELL_SYSTEM_RESTORE_LOADED:-}" ] && return 0
	_shell_load_system_module "restore.sh" && _SHELL_SYSTEM_RESTORE_LOADED=1
}

restore-point()  { _shell_load_system_restore && restore-point "$@"; }
zfs-checkpoint() {
	_shell_load_system_restore || return $?
	if [ "$#" -eq 0 ]; then restore-point manual; else restore-point "$@"; fi
}

alias rp="restore-point"
alias be-save="zfs-checkpoint"
alias checkpoint="zfs-checkpoint"
