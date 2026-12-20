# ----------------------------------------------------------------
# Library: Cross-Platform Hypervisor & Container Dispatcher
# ----------------------------------------------------------------

### ================================
### LAZY HYPERVISOR MODULE
### ================================
unset _SHELL_HYPERVISOR_LOADED _HYP_DIR 2> "/dev/null" || true

_shell_load_hypervisor() {
	[ -n "${_SHELL_HYPERVISOR_LOADED:-}" ] && return 0
	_hyp_base="${SHELL_REPO_DIR:-}"
	if [ -z "${_hyp_base}" ] || [ ! -d "${_hyp_base}/library/virtualization" ]; then
		if [ -d "/usr/local/share/shell/library/virtualization" ]; then
			_hyp_base="/usr/local/share/shell"
		elif [ -d "${HOME}/.local/share/shell/library/virtualization" ]; then
			_hyp_base="${HOME}/.local/share/shell"
		elif [ -d "${HOME}/.config/shell/library/virtualization" ]; then
			_hyp_base="${HOME}/.config/shell"
		elif [ -d "${HOME}/.shell/library/virtualization" ]; then
			_hyp_base="${HOME}/.shell"
		elif [ -d "./library/virtualization" ]; then
			_hyp_base="."
		fi
	fi
	if [ -z "${_hyp_base}" ] || [ ! -d "${_hyp_base}/library/virtualization" ]; then
		unset _hyp_base
		return 1
	fi
	case "${_hyp_base}" in
		/*) _HYP_DIR="${_hyp_base}/library/virtualization" ;;
		*)  _HYP_DIR="$(cd "${_hyp_base}/library/virtualization" 2> "/dev/null" && pwd || printf '%s' "${_hyp_base}/library/virtualization")" ;;
	esac
	_hyp_loaded=0
	for _hyp_part in common.sh ops.sh backends.sh managers.sh containers.sh; do
		if [ -f "${_HYP_DIR}/${_hyp_part}" ]; then
			. "${_HYP_DIR}/${_hyp_part}"
			_hyp_loaded=1
		fi
	done
	if [ "${_hyp_loaded}" -eq 1 ]; then
		_SHELL_HYPERVISOR_LOADED=1
		unset _hyp_base _hyp_part _hyp_loaded
		return 0
	fi
	unset _hyp_base _hyp_part _hyp_loaded
	return 1
}

unalias lx fb ob nb ix wn mx android ad virt vms fbc lxc ixc container cntr 2> "/dev/null" || true

linux()             { _shell_load_hypervisor && linux "$@"; }
lx()                { _shell_load_hypervisor && lx "$@"; }
freebsd()           { _shell_load_hypervisor && freebsd "$@"; }
fb()                { _shell_load_hypervisor && fb "$@"; }
openbsd()           { _shell_load_hypervisor && openbsd "$@"; }
ob()                { _shell_load_hypervisor && ob "$@"; }
netbsd()            { _shell_load_hypervisor && netbsd "$@"; }
nb()                { _shell_load_hypervisor && nb "$@"; }
illumos()           { _shell_load_hypervisor && illumos "$@"; }
ix()                { _shell_load_hypervisor && ix "$@"; }
windows-vm()        { _shell_load_hypervisor && windows-vm "$@"; }
wn()                { _shell_load_hypervisor && wn "$@"; }
macos-vm()          { _shell_load_hypervisor && macos-vm "$@"; }
mx()                { _shell_load_hypervisor && mx "$@"; }
android()           { _shell_load_hypervisor && android "$@"; }
ad()                { _shell_load_hypervisor && ad "$@"; }
virt()              { _shell_load_hypervisor && virt "$@"; }
vms()               { _shell_load_hypervisor && vms "$@"; }
freebsd-container() { _shell_load_hypervisor && freebsd-container "$@"; }
fbc()               { _shell_load_hypervisor && fbc "$@"; }
linux-container()   { _shell_load_hypervisor && linux-container "$@"; }
lxc()               { _shell_load_hypervisor && lxc "$@"; }
illumos-container() { _shell_load_hypervisor && illumos-container "$@"; }
ixc()               { _shell_load_hypervisor && ixc "$@"; }
container()         { _shell_load_hypervisor && container "$@"; }
cntr()              { _shell_load_hypervisor && cntr "$@"; }
