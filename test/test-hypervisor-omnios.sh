#!/usr/bin/env bash
# ----------------------------------------------------------------
# Test: OmniOS/illumos VM/Zones, Cross-OS LXC, Host Share & Vault
# ----------------------------------------------------------------
set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export SHELL_REPO_DIR="${REPO_ROOT}"

. "${REPO_ROOT}/core/ui.sh"
_ui_step() { :; }
_ui_sub()  { :; }
_ui_ok()   { :; }
_ui_info() { :; }
_ui_warn() { :; }
_ui_err()  { printf 'ERR: %s\n' "$*" >&2; }
_as_root() { "$@"; }

. "${REPO_ROOT}/library/hypervisor.sh"
_shell_load_hypervisor

assert_eq() {
	if [ "$1" != "$2" ]; then
		printf 'FAIL: expected [%s], got [%s] (%s)\n' "$2" "$1" "$3" >&2
		exit 1
	fi
}

### ================================
### 1. CANONICAL VM USERS & IPS
### ================================
unset LINUX_HOST_USER FREEBSD_HOST_USER FREEBSD_USER OPENBSD_HOST_USER OPENBSD_USER NETBSD_HOST_USER NETBSD_USER ILLUMOS_HOST_USER OMNIOS_USER
assert_eq "$(_hyp_default_vm_user lx)" "debian"  "lx default user"
assert_eq "$(_hyp_default_vm_user fb)" "freebsd" "fb default user"
assert_eq "$(_hyp_default_vm_user ob)" "openbsd" "ob default user"
assert_eq "$(_hyp_default_vm_user nb)" "netbsd"  "nb default user"
assert_eq "$(_hyp_default_vm_user ix)" "omnios"  "ix default user"

unset FREEBSD_JAIL_USER FREEBSD_CONTAINER_USER DEVUAN_CONTAINER_USER ALPINE_CONTAINER_USER DEBIAN_CONTAINER_USER ROCKY_CONTAINER_USER LINUX_CONTAINER_USER ILLUMOS_ZONE_USER ILLUMOS_CONTAINER_USER OMNIOS_CONTAINER_USER
assert_eq "$(_hyp_default_container_user freebsd)" "freebsd" "freebsd ct user"
assert_eq "$(_hyp_default_container_user devuan)"  "devuan"  "devuan ct user"
assert_eq "$(_hyp_default_container_user alpine)"  "alpine"  "alpine ct user"
assert_eq "$(_hyp_default_container_user debian)"  "debian"  "debian ct user"
assert_eq "$(_hyp_default_container_user rocky)"   "rocky"   "rocky ct user"
assert_eq "$(_hyp_default_container_user omnios)"  "omnios"  "omnios ct user"

assert_eq "$(_hyp_default_vm_name ix)" "omnios"  "ix default vm name"
assert_eq "$(_hyp_guess_vm_type omnios)" "ix"    "guess omnios type"
assert_eq "$(_hyp_guess_vm_type OmniOS)" "ix"    "guess legacy OmniOS type"

### ================================
### 2. HOST SHARE GUARD
### ================================
if _hyp_validate_share_dir "/" "rw" > "/dev/null" 2>&1; then
	printf 'FAIL: / rw should have been blocked\n' >&2
	exit 1
fi
assert_eq "$(_hyp_validate_share_dir "/" "ro")" "/" "root ro allowed"
assert_eq "$(_hyp_validate_share_dir "/home/tester/" "rw")" "/home/tester" "home rw normalized"

### ================================
### 3. PARSE SHARE FLAGS
### ================================
_hyp_prov_parse_args myct --share /home/tester --vault
assert_eq "${_hyp_pos_1}" "myct" "positional ct name"
assert_eq "${_hyp_prov_share}" "1" "share enabled"
assert_eq "${_hyp_prov_share_mode}" "rw" "share mode rw"
assert_eq "${_hyp_prov_share_dir}" "/home/tester" "share dir parsed"
assert_eq "${_hyp_prov_vault}" "1" "vault flag parsed"

_hyp_prov_parse_args myct --share-ro /etc
assert_eq "${_hyp_prov_share}" "1" "share-ro enabled"
assert_eq "${_hyp_prov_share_mode}" "ro" "share mode ro"
assert_eq "${_hyp_prov_share_dir}" "/etc" "share-ro dir parsed"

### ================================
### 4. HELP & CROSS-OS DISPATCH
### ================================
ix --help | grep -q "illumos UNIX (OmniOS)"
ix --help | grep -q "OmniOS/illumos: Bhyve"
ixc --help | grep -q "illumos UNIX Zones"
lxc --help | grep -qi "devuan.*OpenRC"
lxc --help | grep -q "Linuxulator"
lxc --help | grep -q "LX-branded Zone"
ixc --help | grep -q "shell"
ixc --help | grep -q "exec"
ixc --help | grep -q -- "--root"
lxc --help | grep -q -- "--user"

printf 'OK: test-hypervisor-omnios.sh\n'
