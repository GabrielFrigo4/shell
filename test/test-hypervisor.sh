#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Anti-Nesting, Hypervisors, Containers & Wi-Fi Priority
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
_SETUP_DIR="$(cd "${_ROOT}/../Setup" 2> "/dev/null" && pwd || true)"
export SHELL_REPO_DIR="${_ROOT}"
. "${_ROOT}/core/ui.sh"
. "${_ROOT}/core/detect.sh"
. "${_ROOT}/library/hypervisor.sh"
command -v _shell_load_hypervisor > "/dev/null" 2>&1 && _shell_load_hypervisor
. "${_ROOT}/library/system/network.sh"
[ -f "${_ROOT}/target/freebsd/bhyve.sh" ] && . "${_ROOT}/target/freebsd/bhyve.sh"

for _env in bare-metal vm wsl container; do
	_got="$(SHELL_VIRT_ENV_OVERRIDE="${_env}" _detect_virt_env)"
	if [ "${_got}" != "${_env}" ]; then
		printf 'FAIL: expected _detect_virt_env=%s, got %s\n' "${_env}" "${_got}" >&2
		exit 1
	fi
done

for _blocked_env in vm wsl container; do
	for _vm_cmd in lx linux fb freebsd ob openbsd nb netbsd wn windows-vm mx macos-vm ad android virt; do
		if SHELL_VIRT_ENV_OVERRIDE="${_blocked_env}" "${_vm_cmd}" status > "/dev/null" 2>&1; then
			printf 'FAIL: %s status should be blocked inside %s\n' "${_vm_cmd}" "${_blocked_env}" >&2
			exit 1
		fi
		if ! SHELL_VIRT_ENV_OVERRIDE="${_blocked_env}" "${_vm_cmd}" --help > "/dev/null" 2>&1; then
			printf 'FAIL: %s --help should work inside %s\n' "${_vm_cmd}" "${_blocked_env}" >&2
			exit 1
		fi
	done
done

for _ct_cmd in fbc freebsd-container lxc linux-container container cntr; do
	if ! SHELL_VIRT_ENV_OVERRIDE="container" "${_ct_cmd}" --help > "/dev/null" 2>&1; then
		printf 'FAIL: %s --help failed\n' "${_ct_cmd}" >&2
		exit 1
	fi
	if SHELL_VIRT_ENV_OVERRIDE="container" "${_ct_cmd}" status > "/dev/null" 2>&1; then
		printf 'FAIL: %s status should be blocked inside container\n' "${_ct_cmd}" >&2
		exit 1
	fi
done

_out_prio="$(
	env WIFI_SSID_1="NetA" WIFI_PASS_1="passA123" WIFI_PRIORITY_1="20" \
		WIFI_SSID_2="NetB" WIFI_PASS_2="passB123" \
		sh -c '
			_auto_prio=100
			env | grep "^WIFI_SSID_" | sort | while IFS="=" read -r _n _s; do
				_suf="${_n#WIFI_SSID_}"
				eval "_p=\"\${WIFI_PRIORITY_${_suf}:-}\""
				case "${_p}" in ""|*[!0-9]*) _p="${_auto_prio}" ;; esac
				[ "${_auto_prio}" -gt 10 ] && _auto_prio=$((_auto_prio - 10)) || _auto_prio=1
				printf "%s=%s\n" "${_s}" "${_p}"
			done
		'
)"
printf '%s\n' "${_out_prio}" | grep -q '^NetA=20$' || { printf 'FAIL: explicit WIFI_PRIORITY_1=20 failed\n' >&2; exit 1; }
printf '%s\n' "${_out_prio}" | grep -q '^NetB=90$' || { printf 'FAIL: auto fallback priority=90 failed\n' >&2; exit 1; }

if [ -n "${_SETUP_DIR}" ] && [ -f "${_SETUP_DIR}/common/vm/vm-create.sh" ]; then
	for _blocked_env in vm wsl container; do
		if SHELL_VIRT_ENV_OVERRIDE="${_blocked_env}" sh "${_SETUP_DIR}/common/vm/vm-create.sh" lx --dry-run > "/dev/null" 2>&1; then
			printf 'FAIL: Setup vm-create.sh should block inside %s\n' "${_blocked_env}" >&2
			exit 1
		fi
	done
fi

_out_missing="$(
	_hyp_vm_exists() { return 1; }
	_hyp_vm_require_or_prompt "freebsd" "ob" "OpenBSD" "openbsd" < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_out_missing}" | grep -q 'ob create' || { printf 'FAIL: missing VM non-interactive should suggest ob create\n' >&2; exit 1; }
printf '%s\n' "${_out_missing}" | grep -q '^RC=1$' || { printf 'FAIL: missing VM non-interactive should return 1\n' >&2; exit 1; }

_out_declined="$(
	_hyp_vm_exists() { return 1; }
	_hyp_vm_run_create() { printf 'UNEXPECTED_CREATE %s\n' "$*"; return 0; }
	export HYP_FORCE_INTERACTIVE=1
	printf 'n\n' | _hyp_vm_require_or_prompt "freebsd" "ob" "OpenBSD" "openbsd" 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_out_declined}" | grep -q '\[s/N\]' || { printf 'FAIL: interactive prompt not shown on declined test\n' >&2; exit 1; }
printf '%s\n' "${_out_declined}" | grep -q 'UNEXPECTED_CREATE' && { printf 'FAIL: declined prompt should not invoke create\n' >&2; exit 1; }
printf '%s\n' "${_out_declined}" | grep -q '^RC=1$' || { printf 'FAIL: declined prompt should return 1\n' >&2; exit 1; }

_out_accepted="$(
	_hyp_vm_exists() { return 1; }
	_hyp_vm_run_create() { printf 'CREATED:%s\n' "$*"; return 0; }
	export HYP_FORCE_INTERACTIVE=1
	printf 's\n' | _hyp_vm_require_or_prompt "freebsd" "ob" "OpenBSD" "openbsd" 2>&1
)"
printf '%s\n' "${_out_accepted}" | grep -q 'CREATED:ob --name openbsd$' || { printf 'FAIL: accepted prompt should invoke _hyp_vm_run_create ob --name openbsd\n' >&2; exit 1; }

if ( _hyp_vm_exists() { return 1; }; _hyp_vm_require_existing "freebsd" "ob" "OpenBSD" "openbsd" > "/dev/null" 2>&1 ); then
	printf 'FAIL: _hyp_vm_require_existing should return 1 on missing VM\n' >&2
	exit 1
fi

_ct_missing="$(
	_hyp_get_os() { printf 'linux\n'; }
	incus() { return 1; }
	SHELL_VIRT_ENV_OVERRIDE="bare-metal" lxc < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_ct_missing}" | grep -q "Nenhum container Linux Incus encontrado" || { printf 'FAIL: lxc missing non-interactive should emit neutral message\n' >&2; exit 1; }
printf '%s\n' "${_ct_missing}" | grep -qi "debian" && { printf 'FAIL: lxc missing without name should not leak debian\n' >&2; exit 1; }
printf '%s\n' "${_ct_missing}" | grep -q "lxc create" || { printf 'FAIL: lxc missing non-interactive should suggest lxc create\n' >&2; exit 1; }

_ct_missing_explicit="$(
	_hyp_get_os() { printf 'linux\n'; }
	incus() { return 1; }
	SHELL_VIRT_ENV_OVERRIDE="bare-metal" lxc -n prod < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_ct_missing_explicit}" | grep -q "'prod'" || { printf 'FAIL: explicit lxc -n prod should cite prod\n' >&2; exit 1; }

_ct_missing_distro="$(
	_hyp_get_os() { printf 'linux\n'; }
	incus() { return 1; }
	SHELL_VIRT_ENV_OVERRIDE="bare-metal" lxc --distro alpine < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_ct_missing_distro}" | grep -q "Nenhum container Linux Incus (Alpine) encontrado" || { printf 'FAIL: lxc --distro alpine should mention Linux Incus (Alpine)\n' >&2; exit 1; }

_vm_neutral="$(
	_hyp_vm_exists() { return 1; }
	_hyp_vm_require_or_prompt "linux" "lx" "Linux" "debian" < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_vm_neutral}" | grep -q "Nenhuma VM Linux encontrada" || { printf 'FAIL: lx missing without name should be neutral\n' >&2; exit 1; }
printf '%s\n' "${_vm_neutral}" | grep -qi "debian" && { printf 'FAIL: lx missing without name should not leak debian\n' >&2; exit 1; }

_vm_rocky_neutral="$(
	_hyp_vm_exists() { return 1; }
	_hyp_custom_distro="rocky" _hyp_vm_require_or_prompt "linux" "lx" "Linux" "rocky" < "/dev/null" 2>&1 || true
)"
printf '%s\n' "${_vm_rocky_neutral}" | grep -q "Nenhuma VM Linux (Rocky) encontrada" || { printf 'FAIL: lx --distro rocky should mention Linux (Rocky)\n' >&2; exit 1; }

_vm_explicit="$(
	_hyp_vm_exists() { return 1; }
	_hyp_vm_require_or_prompt "linux" "lx" "Linux" "srv" 1 < "/dev/null" 2>&1 || true
)"
printf '%s\n' "${_vm_explicit}" | grep -q "'srv'" || { printf 'FAIL: explicit VM should cite srv\n' >&2; exit 1; }

_vm_distro_prompt="$(
	_hyp_vm_exists() { return 1; }
	_hyp_vm_run_create() { printf 'CREATED:%s\n' "$*"; return 0; }
	export HYP_FORCE_INTERACTIVE=1
	printf 's\n2\n' | _hyp_vm_require_or_prompt "linux" "lx" "Linux" "debian" 2>&1
)"
printf '%s\n' "${_vm_distro_prompt}" | grep -q "Distro \[1:debian(padrão) 2:devuan 3:rocky 4:alpine 5:arch 6:artix\]:" || { printf 'FAIL: lx distro prompt should be 6/6 flat without nested parens\n' >&2; exit 1; }
_vm_distro_alpine="$(
	_hyp_vm_exists() { return 1; }
	_hyp_vm_run_create() { printf 'CREATED:%s\n' "$*"; return 0; }
	export HYP_FORCE_INTERACTIVE=1
	printf 's\n4\n' | _hyp_vm_require_or_prompt "linux" "lx" "Linux" "debian" 2>&1
)"
printf '%s\n' "${_vm_distro_alpine}" | grep -q "CREATED:lx --name alpine --distro alpine" || { printf 'FAIL: lx distro prompt choice 4 should create alpine\n%s\n' "${_vm_distro_alpine}" >&2; exit 1; }
printf '%s\n' "${_vm_distro_prompt}" | grep -Eq 'Distro \(' && { printf 'FAIL: lx distro prompt still has nested parens\n' >&2; exit 1; }

_ct_distro_prompt="$(
	_hyp_container_exists() { return 1; }
	lxc() { printf 'CREATED:%s\n' "$*"; return 0; }
	export HYP_FORCE_INTERACTIVE=1
	printf 's\n4\n' | _hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "debian" 2>&1
)"
printf '%s\n' "${_ct_distro_prompt}" | grep -q "Distro \[1:debian(padrão) 2:devuan 3:rocky 4:alpine 5:arch 6:artix\]:" || { printf 'FAIL: lxc distro prompt should be 6/6 flat without nested parens\n' >&2; exit 1; }
printf '%s\n' "${_ct_distro_prompt}" | grep -Eq 'Distro \(' && { printf 'FAIL: lxc distro prompt still has nested parens\n' >&2; exit 1; }

grep -q 'if \[ "\${_lxc_distro}" = "alpine" \]; then' "${_HYP_TEST_DIR:-Shell/library/virtualization}/containers.sh" || grep -q 'if \[ "\${_lxc_distro}" = "alpine" \]; then' "$(dirname "$0")/../library/virtualization/containers.sh" || { printf 'FAIL: Linuxulator missing explicit alpine branch\n' >&2; exit 1; }
grep -q 'elif \[ "\${_lxc_distro}" = "artix" \]; then' "$(dirname "$0")/../library/virtualization/containers.sh" || { printf 'FAIL: Linuxulator missing explicit artix branch\n' >&2; exit 1; }
grep -q 'elif \[ "\${_lxc_distro}" = "devuan" \]; then' "$(dirname "$0")/../library/virtualization/containers.sh" || { printf 'FAIL: Linuxulator missing explicit devuan branch\n' >&2; exit 1; }
grep -q 'Bootstrap Linuxulator não implementado para distro' "$(dirname "$0")/../library/virtualization/containers.sh" || { printf 'FAIL: Linuxulator missing explicit error else branch\n' >&2; exit 1; }

_pick_out="$(
	export HYP_FORCE_INTERACTIVE=1
	printf '1\n' | _hyp_pick_from_list "Containers" "lxc" "Qual container usar?" "$(printf 'a\nb\n')" "debian" 2>&1
)"
printf '%s\n' "${_pick_out}" | grep -q "Containers disponíveis:" || { printf 'FAIL: picker should omit redundant command tag\n' >&2; exit 1; }
printf '%s\n' "${_ct_missing}" | grep -q '^RC=1$' || { printf 'FAIL: lxc missing non-interactive should return 1\n' >&2; exit 1; }

_ct_declined="$(
	_hyp_get_os() { printf 'linux\n'; }
	incus() { return 1; }
	_hyp_incus_ensure_up() { printf 'UNEXPECTED_START %s\n' "$*"; }
	export HYP_FORCE_INTERACTIVE=1
	printf 'n\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" lxc 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_ct_declined}" | grep -q '\[s/N\]' || { printf 'FAIL: lxc missing should prompt interactively\n' >&2; exit 1; }
printf '%s\n' "${_ct_declined}" | grep -q 'UNEXPECTED_START' && { printf 'FAIL: lxc declined should not start container\n' >&2; exit 1; }
printf '%s\n' "${_ct_declined}" | grep -q '^RC=1$' || { printf 'FAIL: lxc declined should return 1\n' >&2; exit 1; }

_ct_stop_missing="$(
	_hyp_get_os() { printf 'linux\n'; }
	incus() { return 1; }
	export HYP_FORCE_INTERACTIVE=1
	printf 's\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" lxc stop 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_ct_stop_missing}" | grep -q 'nada a fazer' || { printf 'FAIL: lxc stop missing should report nothing to do\n' >&2; exit 1; }
printf '%s\n' "${_ct_stop_missing}" | grep -q '^RC=1$' || { printf 'FAIL: lxc stop missing should return 1\n' >&2; exit 1; }

_ct_switch="$(
	_hyp_container_exists() { return 1; }
	lxc() { printf 'CREATED:%s\n' "$*"; return 0; }
	_hyp_container_target=""
	export HYP_FORCE_INTERACTIVE=1
	printf 's\n4\n' | {
		_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "debian" 2>&1
		printf 'TARGET:%s\n' "${_hyp_container_target}"
	}
)"
printf '%s\n' "${_ct_switch}" | grep -q 'CREATED:create alpine --distro alpine$' || { printf 'FAIL: lxc distro pick should create alpine\n' >&2; exit 1; }
printf '%s\n' "${_ct_switch}" | grep -q '^TARGET:alpine$' || { printf 'FAIL: lxc distro pick should propagate target alpine\n' >&2; exit 1; }

_ct_reuse="$(
	_hyp_container_exists() { [ "$2" = "alpine" ]; }
	lxc() { printf 'UNEXPECTED_CREATE:%s\n' "$*"; return 1; }
	_hyp_container_target=""
	export HYP_FORCE_INTERACTIVE=1
	printf 's\n4\n' | {
		_hyp_container_require_or_prompt "incus" "lxc" "Linux Incus" "debian" 2>&1
		printf 'TARGET:%s\n' "${_hyp_container_target}"
	}
)"
printf '%s\n' "${_ct_reuse}" | grep -q 'UNEXPECTED_CREATE' && { printf 'FAIL: lxc distro pick should reuse existing alpine\n' >&2; exit 1; }
printf '%s\n' "${_ct_reuse}" | grep -q '^TARGET:alpine$' || { printf 'FAIL: lxc reuse should propagate target alpine\n' >&2; exit 1; }

_ct_exec_missing="$(
	_hyp_get_os() { printf 'illumos\n'; }
	_hyp_container_exists() { return 1; }
	_hyp_container_list_candidates() { :; }
	zlogin() { printf 'UNEXPECTED_ZLOGIN\n'; return 0; }
	SHELL_VIRT_ENV_OVERRIDE="bare-metal" ixc < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_ct_exec_missing}" | grep -q 'UNEXPECTED_ZLOGIN' && { printf 'FAIL: ixc missing should not invoke zlogin\n' >&2; exit 1; }
printf '%s\n' "${_ct_exec_missing}" | grep -q '^RC=1$' || { printf 'FAIL: ixc missing should return 1\n' >&2; exit 1; }

if [ -n "${_SETUP_DIR}" ] && [ -f "${_SETUP_DIR}/common/vm/profile.sh" ]; then
	sh -s -- "${_SETUP_DIR}" << 'EOF'
set -eu
_sd="$1"
. "${_sd}/core/ui.sh"
. "${_sd}/common/vm/profile.sh"

_prov_reset
[ "${_prov_shell}" -eq 1 ] && [ "${_prov_profile}" -eq 1 ] && [ "${_prov_setup_clone}" -eq 1 ] && [ -z "${_prov_setup_run}" ] && [ -z "${_prov_editors}" ] && [ "${_prov_vault}" -eq 0 ]

_prov_apply_with "none"
_prov_is_empty
[ "$(_prov_to_boot_flags)" = "--with none --no-share" ]

_prov_reset
_prov_apply_with "shell"
[ "${_prov_shell}" -eq 1 ] && [ "${_prov_profile}" -eq 0 ] && [ "${_prov_setup_clone}" -eq 0 ] && [ "${_prov_vault}" -eq 0 ]
[ "$(_prov_to_boot_flags)" = "--with shell --no-share" ]

_prov_reset
_prov_apply_setup "server"
[ "${_prov_setup_run}" = "server" ] && [ "$(_prov_to_boot_flags)" = "--with shell,setup:server,profile" ]

_prov_reset
_prov_apply_setup "dev"
[ "${_prov_setup_run}" = "dev" ] && [ "$(_prov_to_boot_flags)" = "--with shell,setup:dev,profile" ]

_prov_reset
_prov_apply_with "shell,vault"
[ "${_prov_shell}" -eq 1 ] && [ "${_prov_profile}" -eq 0 ] && [ "${_prov_vault}" -eq 1 ]
[ "$(_prov_to_boot_flags)" = "--with shell,vault --no-share" ]

_prov_reset
_prov_apply_with "shell,profile,setup:server,editors:neovim"
[ "${_prov_setup_clone}" -eq 1 ] && [ "${_prov_setup_run}" = "server" ] && [ "${_prov_editors}" = "neovim" ] && [ "${_prov_vault}" -eq 0 ]

if _prov_apply_with "invalid_layer" > "/dev/null" 2>&1; then
	printf 'FAIL: invalid --with layer should fail\n' >&2
	exit 1
fi

_prov_reset
_prov_prompt_interactive "lx-test" < "/dev/null"
[ "${_prov_shell}" -eq 1 ] && [ "${_prov_setup_clone}" -eq 1 ] && [ "${_prov_profile}" -eq 1 ] && [ -z "${_prov_editors}" ] && [ "${_prov_vault}" -eq 0 ]

export HYP_FORCE_INTERACTIVE=1
printf '\n\n\n\n\n\n' | { _prov_reset; _prov_prompt_interactive "lx-test" > "/dev/null" 2>&1; [ "${_prov_shell}" -eq 1 ] && [ "${_prov_setup_clone}" -eq 1 ] && [ "${_prov_profile}" -eq 1 ] && [ -z "${_prov_editors}" ] && [ "${_prov_vault}" -eq 0 ]; }

printf 'n\nn\nn\nn\nn\n' | { _prov_reset; _prov_prompt_interactive "lx-test" > "/dev/null" 2>&1; _prov_is_empty; }

printf 's\ns\ndev\ns\ns\ns\nneovim,vim\n' | { _prov_reset; _prov_prompt_interactive "lx-test" > "/dev/null" 2>&1; [ "${_prov_setup_run}" = "dev" ] && [ "${_prov_editors}" = "neovim,vim" ] && [ "${_prov_vault}" -eq 1 ]; }
EOF

	if [ "$(_detect_virt_env)" = "bare-metal" ]; then
		for _flag in "--none" "--shell" "--no-profile" "--setup=server" "--setup=dev" "--editors=neovim" "--no-editors" "--with=shell,vault" "--setup=base"; do
			_dry="$(sh "${_SETUP_DIR}/common/vm/vm-create.sh" lx --dry-run "${_flag}")"
			case "${_dry}" in
				*"Dry-run vm-create"*) ;;
				*) printf 'FAIL: vm-create.sh --dry-run %s failed: %s\n' "${_flag}" "${_dry}" >&2; exit 1 ;;
			esac
		done
		_dry="$(sh "${_SETUP_DIR}/common/vm/vm-create.sh" lx --dry-run --with shell,vault --setup server)"
		case "${_dry}" in
			*"Dry-run vm-create"*) ;;
			*) printf 'FAIL: vm-create.sh two-arg flags failed: %s\n' "${_dry}" >&2; exit 1 ;;
		esac
	fi
fi

(
	_hyp_pos_1="" _hyp_pos_2="" _hyp_pos_3=""
	_hyp_prov_editors="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0
	_hyp_prov_parse_args --none
	[ -z "${_hyp_pos_1}" ] && [ "${_hyp_prov_shell}" -eq 0 ] && [ "${_hyp_prov_setup_clone}" -eq 0 ]

	_hyp_prov_parse_args lab --shell --no-profile --no-setup
	[ "${_hyp_pos_1}" = "lab" ] && [ -z "${_hyp_pos_2}" ] && [ "${_hyp_prov_shell}" -eq 1 ] && [ "${_hyp_prov_profile}" -eq 0 ]

	_hyp_prov_parse_args lab 15.1-RELEASE 192.168.10.20 --setup=dev --editors=emacs --vault
	[ "${_hyp_pos_1}" = "lab" ] && [ "${_hyp_pos_2}" = "15.1-RELEASE" ] && [ "${_hyp_pos_3}" = "192.168.10.20" ] && [ "${_hyp_prov_setup_run}" = "dev" ] && [ "${_hyp_prov_editors}" = "emacs" ] && [ "${_hyp_prov_vault}" -eq 1 ]
)

[ "$(_hyp_guess_vm_type "debian")" = "lx" ] || exit 1
[ "$(_hyp_guess_vm_type "FreeBSD")" = "fb" ] || exit 1
[ "$(_hyp_guess_vm_type "ob-lab")" = "ob" ] || exit 1
[ "$(_hyp_guess_vm_type "nb-test")" = "nb" ] || exit 1

vms --help > "/dev/null" 2>&1 || exit 1
if SHELL_VIRT_ENV_OVERRIDE="container" vms > "/dev/null" 2>&1; then
	printf 'FAIL: vms should be blocked inside container\n' >&2
	exit 1
fi
if SHELL_VIRT_ENV_OVERRIDE="vm" lx ps > "/dev/null" 2>&1; then
	printf 'FAIL: lx ps should be blocked inside vm\n' >&2
	exit 1
fi

(
	_tmp_bin="$(mktemp -d)"
	trap 'rm -rf "${_tmp_bin}"' EXIT INT TERM
	cat << 'EOF' >| "${_tmp_bin}/vm"
#!/bin/sh
printf 'NAME  DATASTORE  LOADER  CPU  MEMORY  VNC  AUTO  STATE\n'
printf 'debian default uefi 2 2G - No Stopped\n'
printf 'FreeBSD default uefi 2 2G - No Running (1234)\n'
EOF
	cat << 'EOF' >| "${_tmp_bin}/bastille"
#!/bin/sh
printf ' JID  Boot  Prio  State  IP Address  Published Ports  Hostname  Release  Path\n'
printf ' 1  on  99  Up  192.168.10.10  -  lab  15.1-RELEASE  /usr/local/bastille/jails/lab\n'
EOF
	chmod 0755 "${_tmp_bin}/vm" "${_tmp_bin}/bastille"
	PATH="${_tmp_bin}:${PATH}"
	_as_root() { "$@"; }
	_t_lx="$(_hyp_list_vms_table "freebsd" "lx")"
	printf '%s\n' "${_t_lx}" | grep -q 'debian.*lx.*bhyve.*Stopped' || { printf 'FAIL: filtered lx table mismatch\n' >&2; exit 1; }
	! printf '%s\n' "${_t_lx}" | grep -q 'FreeBSD' || { printf 'FAIL: filtered lx table leaked FreeBSD\n' >&2; exit 1; }
	_t_all="$(_hyp_list_vms_table "freebsd" "all")"
	printf '%s\n' "${_t_all}" | grep -q 'FreeBSD.*fb.*bhyve' || { printf 'FAIL: all vm table missing FreeBSD\n' >&2; exit 1; }
	_t_fbc="$(_hyp_list_containers_table "freebsd" "fbc")"
	printf '%s\n' "${_t_fbc}" | grep -q 'lab.*fbc.*bastille.*Up.*192.168.10.10' || { printf 'FAIL: fbc table mismatch\n' >&2; exit 1; }
) || exit 1

(
	_fake_home="$(mktemp -d)"
	_tmp_bin="$(mktemp -d)"
	trap 'rm -rf "${_fake_home}" "${_tmp_bin}"' EXIT INT TERM
	printf '#!/bin/sh\nexit 1\n' >| "${_tmp_bin}/git"
	printf '#!/bin/sh\nexit 1\n' >| "${_tmp_bin}/gh"
	chmod 0755 "${_tmp_bin}/git" "${_tmp_bin}/gh"
	HOME="${_fake_home}" WORKSPACE_DIR="${_fake_home}/ws" VAULT_DIR="" PATH="${_tmp_bin}:${PATH}"
	_v_warn="$(_hyp_prov_container_vault_push "bastille" "lab" "/root/.local/share/vault" 2>&1)"
	printf '%s\n' "${_v_warn}" | grep -q "Vault" || { printf 'FAIL: Tier 3 vault fallback did not warn\n' >&2; exit 1; }
) || exit 1

. "${_ROOT}/library/ecosystem.sh"
for _fn in setup-run profile-run vault-run; do
	command -v "${_fn}" > "/dev/null" 2>&1 || { printf 'FAIL: missing function %s\n' "${_fn}" >&2; exit 1; }
done
for _al in setup stp profile prfl vault vlt; do
	alias "${_al}" > "/dev/null" 2>&1 || { printf 'FAIL: missing alias %s\n' "${_al}" >&2; exit 1; }
done


_vm_multi_tests() (
	_fake_state="$(mktemp -d)"
	trap 'rm -rf "${_fake_state}"' EXIT INT TERM
	export XDG_STATE_HOME="${_fake_state}"
	mkdir -p "${_fake_state}/shell/vms" "${_fake_state}/setup"
	_hyp_get_os() { printf 'linux\n'; }
	virsh() { :; }
	_hyp_find_setup_vm_tool() { return 1; }
	_hyp_virsh_cmd() {
		case "$1" in
			list) printf ' Id   Name\n------------------\n 1    debian\n 2    rocky\n 3    FreeBSD\n' ;;
			dominfo) case "$2" in debian|rocky|FreeBSD) return 0 ;; *) return 1 ;; esac ;;
			shutdown) printf 'SHUTDOWN:%s\n' "$2" ;;
			destroy) printf 'DESTROY:%s\n' "$2" ;;
			undefine) printf 'UNDEFINE:%s\n' "$2" ;;
			start) printf 'START:%s\n' "$2" ;;
			domifaddr) printf ' vnet0 52:54:00:00:00:01 ipv4 192.168.122.%s/24\n' "$([ "$2" = "rocky" ] && echo 20 || echo 10)" ;;
			*) return 0 ;;
		esac
	}

	_o="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lx stop < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?")"
	printf '%s\n' "${_o}" | grep -q 'RC=1' || { printf 'FAIL: lx stop multi non-int should fail closed\n%s\n' "${_o}" >&2; exit 1; }
	printf '%s\n' "${_o}" | grep -q 'SHUTDOWN:' && { printf 'FAIL: lx stop multi non-int must not stop\n' >&2; exit 1; }
	printf '%s\n' "${_o}" | grep -q 'debian, rocky' || { printf 'FAIL: lx stop multi non-int must list candidates\n%s\n' "${_o}" >&2; exit 1; }
	printf '%s\n' "${_o}" | grep -q 'FreeBSD' && { printf 'FAIL: lx stop multi leaked FreeBSD\n' >&2; exit 1; }

	_o="$(printf '2\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=1 lx stop 2>&1)"
	printf '%s\n' "${_o}" | grep -q '^SHUTDOWN:rocky$' || { printf 'FAIL: lx stop numeric pick 2 failed\n%s\n' "${_o}" >&2; exit 1; }

	_o="$(printf 'debian\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=1 lx stop 2>&1)"
	printf '%s\n' "${_o}" | grep -q '^SHUTDOWN:debian$' || { printf 'FAIL: lx stop name pick failed\n%s\n' "${_o}" >&2; exit 1; }

	_o="$(printf '99\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=1 lx stop 2>&1 || printf '\nRC=%s\n' "$?")"
	printf '%s\n' "${_o}" | grep -q '^RC=1$' || { printf 'FAIL: lx stop invalid pick must fail\n%s\n' "${_o}" >&2; exit 1; }
	printf '%s\n' "${_o}" | grep -q 'SHUTDOWN:' && { printf 'FAIL: lx stop invalid pick must not stop\n' >&2; exit 1; }

	_o="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lx -n rocky stop < "/dev/null" 2>&1)"
	printf '%s\n' "${_o}" | grep -q '^SHUTDOWN:rocky$' || { printf 'FAIL: lx -n bypass failed\n%s\n' "${_o}" >&2; exit 1; }

	_o="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lx --distro rocky ip < "/dev/null" 2>&1)"
	printf '%s\n' "${_o}" | grep -q '^192\.168\.122\.20$' || { printf 'FAIL: lx --distro filter failed\n%s\n' "${_o}" >&2; exit 1; }

	_o="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lx destroy -f < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?")"
	printf '%s\n' "${_o}" | grep -q '^RC=1$' || { printf 'FAIL: lx destroy -f multi non-int must fail closed\n%s\n' "${_o}" >&2; exit 1; }
	printf '%s\n' "${_o}" | grep -q 'DESTROY:' && { printf 'FAIL: lx destroy -f multi non-int must not destroy\n' >&2; exit 1; }

	_o="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lx ps < "/dev/null" 2>&1)"
	printf '%s\n' "${_o}" | grep -q 'rocky' || { printf 'FAIL: lx ps must not prompt\n%s\n' "${_o}" >&2; exit 1; }

	_hyp_virsh_cmd() {
		case "$1" in
			list) printf ' Id   Name\n------------------\n 2    my-rocky\n' ;;
			dominfo) [ "$2" = "my-rocky" ] ;;
			shutdown) printf 'SHUTDOWN:%s\n' "$2" ;;
			*) return 0 ;;
		esac
	}
	_o="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lx stop < "/dev/null" 2>&1)"
	printf '%s\n' "${_o}" | grep -q '^SHUTDOWN:my-rocky$' || { printf 'FAIL: single non-default VM should auto-select\n%s\n' "${_o}" >&2; exit 1; }

	_hyp_virsh_cmd() {
		case "$1" in
			list) printf ' Id   Name\n------------------\n' ;;
			dominfo) [ -f "${_fake_state}/created-rocky" ] && [ "$2" = "rocky" ] ;;
			start) printf 'START:%s\n' "$2" ;;
			*) return 0 ;;
		esac
	}
	_hyp_vm_run_create() { printf 'CREATE:%s\n' "$*"; : > "${_fake_state}/created-rocky"; }
	_o="$(printf 's\n2\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=1 lx start 2>&1)"
	printf '%s\n' "${_o}" | grep -q '^CREATE:lx --name rocky --distro rocky$' || { printf 'FAIL: lx rocky create failed\n%s\n' "${_o}" >&2; exit 1; }
	printf '%s\n' "${_o}" | grep -q '^START:rocky$' || { printf 'FAIL: lx rocky create did not propagate target\n%s\n' "${_o}" >&2; exit 1; }

	: > "${_fake_state}/setup/android-Android.env"
	: > "${_fake_state}/setup/android-pixel.env"
	_mock_ad="${_fake_state}/backend-android.sh"
	printf '#!/bin/sh\nprintf "AD:%%s:%%s\\n" "$1" "$2"\n' >| "${_mock_ad}"
	chmod 0755 "${_mock_ad}"
	_hyp_find_setup_vm_tool() { [ "$1" = "backend-android.sh" ] && printf '%s\n' "${_mock_ad}"; }
	_o="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 ad status < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?")"
	printf '%s\n' "${_o}" | grep -q '^RC=1$' || { printf 'FAIL: ad status multi non-int must fail closed\n%s\n' "${_o}" >&2; exit 1; }
	_o="$(printf '2\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=1 ad stop 2>&1)"
	printf '%s\n' "${_o}" | grep -q '^AD:stop:pixel$' || { printf 'FAIL: ad stop numeric pick 2 failed\n%s\n' "${_o}" >&2; exit 1; }
)
_vm_multi_tests || exit 1

_ct_multi_tests() (
	_hyp_get_os() { printf 'linux\n'; }
	incus() {
		case "$1" in
			list)
				if [ "${2:-}" = "-c" ] && [ "${3:-}" = "n" ]; then
					printf 'debian\nrocky\n'
				else
					printf 'debian,RUNNING,10.0.0.2\nrocky,STOPPED,\n'
				fi
				;;
			info) case "$2" in debian|rocky) printf 'Name: %s\nStatus: Stopped\n' "$2" ;; *) return 1 ;; esac ;;
			stop) printf 'CT_STOP:%s\n' "$2" ;;
			delete) printf 'CT_DEL:%s\n' "$*" ;;
			*) return 0 ;;
		esac
	}

	_o="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lxc stop < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?")"
	printf '%s\n' "${_o}" | grep -q '^RC=1$' || { printf 'FAIL: lxc stop multi non-int must fail closed\n%s\n' "${_o}" >&2; exit 1; }
	printf '%s\n' "${_o}" | grep -q 'CT_STOP:' && { printf 'FAIL: lxc stop multi non-int must not stop\n' >&2; exit 1; }

	_o="$(printf '2\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=1 lxc stop 2>&1)"
	printf '%s\n' "${_o}" | grep -q '^CT_STOP:rocky$' || { printf 'FAIL: lxc stop pick 2 failed\n%s\n' "${_o}" >&2; exit 1; }

	_o="$(printf '2\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=1 lxc status 2>&1)"
	printf '%s\n' "${_o}" | grep -q '^Name: rocky$' || { printf 'FAIL: lxc status pick 2 should scope to rocky\n%s\n' "${_o}" >&2; exit 1; }

	_o="$(printf '99\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=1 lxc destroy -f 2>&1 || printf '\nRC=%s\n' "$?")"
	printf '%s\n' "${_o}" | grep -q '^RC=1$' || { printf 'FAIL: lxc destroy invalid pick must return 1\n%s\n' "${_o}" >&2; exit 1; }
	printf '%s\n' "${_o}" | grep -q 'CT_DEL:' && { printf 'FAIL: lxc destroy invalid pick must not delete\n' >&2; exit 1; }

	_o="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lxc destroy -f < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?")"
	printf '%s\n' "${_o}" | grep -q '^RC=1$' || { printf 'FAIL: lxc destroy non-int multi must return 1\n%s\n' "${_o}" >&2; exit 1; }
	printf '%s\n' "${_o}" | grep -q 'CT_DEL:' && { printf 'FAIL: lxc destroy non-int multi must not delete\n' >&2; exit 1; }

	_o="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lxc ps < "/dev/null" 2>&1)"
	printf '%s\n' "${_o}" | grep -q 'rocky' || { printf 'FAIL: lxc ps must not prompt\n%s\n' "${_o}" >&2; exit 1; }

	_as_root() { "$@"; }
	bastille() {
		printf ' JID  Boot  Prio  State  IP Address  Published Ports  Hostname  Release  Path\n'
		printf ' 1  on  99  Up  192.168.10.10  -  lab1  15.1-RELEASE  /usr/local/bastille/jails/lab1\n'
		printf ' 2  on  99  Up  192.168.10.11  -  lab2  15.1-RELEASE  /usr/local/bastille/jails/lab2/root\n'
	}
	_b_cands="$(_hyp_container_list_candidates "bastille" | tr '\n' ' ')"
	[ "${_b_cands}" = "lab1 lab2 " ] || { printf 'FAIL: bastille candidates expected names not JIDs, got [%s]\n' "${_b_cands}" >&2; exit 1; }

	zoneadm() {
		printf '0:global:running:/::ipkg:shared\n'
		printf '1:vm1:running:/zones/vm1::bhyve:excl\n'
		printf '2:devuan:running:/zones/devuan::lx:excl\n'
		printf '3:omnios:running:/zones/omnios::sparse:excl\n'
	}
	_z_lx="$(_hyp_container_list_candidates "lxzone")"
	_z_ix="$(_hyp_container_list_candidates "zone")"
	[ "${_z_lx}" = "devuan" ] || { printf 'FAIL: lxzone expected devuan, got [%s]\n' "${_z_lx}" >&2; exit 1; }
	[ "${_z_ix}" = "omnios" ] || { printf 'FAIL: zone expected omnios, got [%s]\n' "${_z_ix}" >&2; exit 1; }
)
_ct_multi_tests || exit 1


_onda1_tests() (
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM

	unset LINUX_VM_NAME FREEBSD_VM_NAME OPENBSD_VM_NAME NETBSD_VM_NAME ILLUMOS_VM_NAME WINDOWS_VM_NAME MACOS_VM_NAME ANDROID_VM_NAME
	[ "$(_hyp_default_vm_name lx)" = "debian" ]  || { printf 'FAIL: default lx\n' >&2; exit 1; }
	[ "$(_hyp_default_vm_name fb)" = "freebsd" ] || { printf 'FAIL: default fb\n' >&2; exit 1; }
	[ "$(_hyp_default_vm_name ob)" = "openbsd" ] || { printf 'FAIL: default ob\n' >&2; exit 1; }
	[ "$(_hyp_default_vm_name nb)" = "netbsd" ]  || { printf 'FAIL: default nb\n' >&2; exit 1; }
	[ "$(_hyp_default_vm_name ix)" = "omnios" ]  || { printf 'FAIL: default ix\n' >&2; exit 1; }
	[ "$(_hyp_default_vm_name wn)" = "windows" ] || { printf 'FAIL: default wn\n' >&2; exit 1; }
	[ "$(_hyp_default_vm_name mx)" = "macos" ]   || { printf 'FAIL: default mx\n' >&2; exit 1; }
	[ "$(_hyp_default_vm_name ad)" = "android" ] || { printf 'FAIL: default ad\n' >&2; exit 1; }
	[ "$(_hyp_guess_vm_type freebsd)" = "fb" ]   || { printf 'FAIL: guess freebsd\n' >&2; exit 1; }

	UI_FORCE_INTERACTIVE=0 HYP_FORCE_INTERACTIVE=0 _ui_is_interactive < "/dev/null" && { printf 'FAIL: _ui_is_interactive should fail on /dev/null\n' >&2; exit 1; }
	_p_out="${_tmp}/p.out"
	_p_err="${_tmp}/p.err"
	_marker="${_tmp}/pwned"
	_ans=""
	printf '$(touch %s)\n' "${_marker}" | (
		UI_FORCE_INTERACTIVE=1 _ui_prompt _ans "Digite: " "def" > "${_p_out}" 2> "${_p_err}"
		printf '%s' "${_ans}" > "${_tmp}/p.val"
	)
	[ ! -e "${_marker}" ] || { printf 'FAIL: _ui_prompt executed command substitution\n' >&2; exit 1; }
	[ ! -s "${_p_out}" ] || { printf 'FAIL: _ui_prompt leaked to stdout: %s\n' "$(cat "${_p_out}")" >&2; exit 1; }
	grep -q 'Digite: ' "${_p_err}" || { printf 'FAIL: _ui_prompt did not write prompt to stderr\n' >&2; exit 1; }
	[ "$(cat "${_tmp}/p.val")" = "\$(touch ${_marker})" ] || { printf 'FAIL: _ui_prompt corrupted literal value\n' >&2; exit 1; }

	UI_FORCE_INTERACTIVE=0 HYP_FORCE_INTERACTIVE=0 _ui_confirm "Confirmar?" < "/dev/null" 2> "/dev/null" && { printf 'FAIL: _ui_confirm must fail closed\n' >&2; exit 1; }
	printf 's\n' | UI_FORCE_INTERACTIVE=1 _ui_confirm "Confirmar?" 2> "/dev/null" || { printf 'FAIL: _ui_confirm should accept s\n' >&2; exit 1; }
	printf 'n\n' | UI_FORCE_INTERACTIVE=1 _ui_confirm "Confirmar?" 2> "/dev/null" && { printf 'FAIL: _ui_confirm should reject n\n' >&2; exit 1; }

	_ui_warn "aviso-teste" > "${_p_out}" 2> "${_p_err}"
	[ ! -s "${_p_out}" ] || { printf 'FAIL: _ui_warn leaked to stdout\n' >&2; exit 1; }
	grep -q 'aviso-teste' "${_p_err}" || { printf 'FAIL: _ui_warn missing from stderr\n' >&2; exit 1; }

	_hyp_get_os() { printf 'linux\n'; }
	virsh() { :; }
	_hyp_virsh_cmd() {
		case "$1" in
			list) printf ' Id   Name\n------------------\n' ;;
			dominfo) return 1 ;;
		esac
	}
	SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lx ip < "/dev/null" > "${_p_out}" 2> "${_p_err}" || true
	[ ! -s "${_p_out}" ] || { printf 'FAIL: lx ip missing VM leaked to stdout: %s\n' "$(cat "${_p_out}")" >&2; exit 1; }
	printf 'n\n' | SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=1 lx ip > "${_p_out}" 2> "${_p_err}" || true
	[ ! -s "${_p_out}" ] || { printf 'FAIL: lx ip declined prompt leaked to stdout: %s\n' "$(cat "${_p_out}")" >&2; exit 1; }

	HYP_CPU_ARCH_OVERRIDE=x86_64 HYP_CPU_FLAGS_OVERRIDE="fpu sse4_2 popcnt" _hyp_cpu_supports_x86_64_v3 && { printf 'FAIL: x86-64-v2 detected as v3 (flags=%s)\n' "$(HYP_CPU_ARCH_OVERRIDE=x86_64 HYP_CPU_FLAGS_OVERRIDE="fpu sse4_2 popcnt" _hyp_cpu_flags 2>&1 || true)" >&2; exit 1; }
	(
		unset HYP_CPU_ARCH_OVERRIDE HYP_CPU_FLAGS_OVERRIDE
		HYP_CPU_ARCH_OVERRIDE=x86_64
		HYP_CPU_FLAGS_OVERRIDE="fpu sse4_2 popcnt"
		! _hyp_cpu_supports_x86_64_v3
	) || { printf 'FAIL: unexported HYP_CPU_FLAGS_OVERRIDE not forwarded to _hyp.cli\n' >&2; exit 1; }
	(
		unset HYP_CPU_ARCH_OVERRIDE HYP_CPU_FLAGS_OVERRIDE
		HYP_CPU_ARCH_OVERRIDE=x86_64
		HYP_CPU_FLAGS_OVERRIDE=""
		_hyp_cpu_supports_x86_64_v3
	) || { printf 'FAIL: unexported empty HYP_CPU_FLAGS_OVERRIDE not preserved\n' >&2; exit 1; }
	HYP_CPU_ARCH_OVERRIDE=x86_64 HYP_CPU_FLAGS_OVERRIDE="fpu sse4_2" _hyp_warn_x86_64_v3 "Rocky Linux" > "${_p_out}" 2> "${_p_err}"
	[ ! -s "${_p_out}" ] || { printf 'FAIL: _hyp_warn_x86_64_v3 leaked to stdout\n' >&2; exit 1; }
	grep -q 'x86-64-v3' "${_p_err}" || { printf 'FAIL: _hyp_warn_x86_64_v3 missing hint\n' >&2; exit 1; }
	HYP_CPU_ARCH_OVERRIDE=x86_64 HYP_CPU_FLAGS_OVERRIDE="fpu sse3 lahf_lm cx16 popcnt sse4_1 sse4_2 ssse3 avx avx2 bmi1 bmi2 f16c fma lzcnt movbe osxsave" _hyp_cpu_supports_x86_64_v3 || { printf 'FAIL: valid v3 rejected\n' >&2; exit 1; }
	HYP_CPU_ARCH_OVERRIDE=aarch64 HYP_CPU_FLAGS_OVERRIDE="" _hyp_cpu_supports_x86_64_v3 || { printf 'FAIL: aarch64 rejected\n' >&2; exit 1; }
	HYP_CPU_ARCH_OVERRIDE=x86_64 HYP_CPU_FLAGS_OVERRIDE="" _hyp_cpu_supports_x86_64_v3 || { printf 'FAIL: unknown flags must default safe\n' >&2; exit 1; }

	mkdir -p "${_tmp}/state/shell/vms" "${_tmp}/state/setup/vms" "${_tmp}/cache/vm-images"
	: > "${_tmp}/state/shell/vms/debian.env"
	: > "${_tmp}/state/setup/vms/keep.env"
	: > "${_tmp}/cache/vm-images/old.qcow2"
	XDG_STATE_HOME="${_tmp}/state" XDG_CACHE_HOME="${_tmp}/cache" _hyp_prune_all > "/dev/null" 2>&1
	[ ! -e "${_tmp}/state/shell/vms/debian.env" ] || { printf 'FAIL: _hyp_prune_all did not clean shell/vms\n' >&2; exit 1; }
	[ -e "${_tmp}/state/setup/vms/keep.env" ] || { printf 'FAIL: _hyp_prune_all touched setup/vms\n' >&2; exit 1; }

	mkdir -p "${_tmp}/state2/shell/vms" "${_tmp}/cache2/vm-images"
	: > "${_tmp}/state2/shell/vms/unexp.env"
	(
		unset XDG_STATE_HOME XDG_CACHE_HOME
		XDG_STATE_HOME="${_tmp}/state2"
		XDG_CACHE_HOME="${_tmp}/cache2"
		_hyp_prune_all > "/dev/null" 2>&1
	)
	[ ! -e "${_tmp}/state2/shell/vms/unexp.env" ] || { printf 'FAIL: unexported XDG_STATE_HOME not forwarded to _hyp_prune_all\n' >&2; exit 1; }

	if [ -n "${_SETUP_DIR}" ] && [ -x "${_SETUP_DIR}/common/cli/python-runtime.sh" ]; then
		sh "${_SETUP_DIR}/common/cli/python-runtime.sh" > "${_p_out}" 2> "${_p_err}"
		grep -q 'python3' "${_p_out}" || { printf 'FAIL: python-runtime.sh unexpected output\n' >&2; exit 1; }
		sh -c 'set -eu; . "$1/core/ui.sh"; . "$1/core/virt.sh"; ! SETUP_CPU_ARCH_OVERRIDE=x86_64 SETUP_CPU_FLAGS_OVERRIDE="sse4_2" _setup_cpu_supports_x86_64_v3; SETUP_CPU_ARCH_OVERRIDE=x86_64 SETUP_CPU_FLAGS_OVERRIDE="sse3 lahf_lm cx16 popcnt sse4_1 sse4_2 ssse3 avx avx2 bmi1 bmi2 f16c fma lzcnt movbe osxsave" _setup_cpu_supports_x86_64_v3' sh "${_SETUP_DIR}"
	fi
)
_onda1_tests || exit 1

_onda2e_tests() (
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	export XDG_STATE_HOME="${_tmp}/state"
	unset FREEBSD_JAIL_USER FREEBSD_CONTAINER_USER DEVUAN_CONTAINER_USER ALPINE_CONTAINER_USER DEBIAN_CONTAINER_USER ROCKY_CONTAINER_USER LINUX_CONTAINER_USER ILLUMOS_ZONE_USER ILLUMOS_CONTAINER_USER OMNIOS_CONTAINER_USER
	[ "$(_hyp_default_container_user freebsd)" = "freebsd" ] || exit 1
	[ "$(_hyp_default_container_user alpine)" = "alpine" ] || exit 1
	(
		ALPINE_CONTAINER_USER="alpdev"
		[ "$(_hyp_default_container_user alpine)" = "alpdev" ]
	) || { printf 'FAIL: unexported ALPINE_CONTAINER_USER not forwarded\n' >&2; exit 1; }

	_ssh_log="${_tmp}/ssh.log"
	ssh() { printf '%s\n' "$*" >> "${_ssh_log}"; }
	_hyp_ssh_connect "debian" "192.168.8.2" --root id -u
	_hyp_ssh_connect "debian" "192.168.8.2" -u bob whoami
	_hyp_ssh_connect "debian" "192.168.8.2" --user=carol uname
	grep -q 'root@192.168.8.2 .*id -u$' "${_ssh_log}" || { printf 'FAIL: _hyp_ssh_connect --root mismatch\n' >&2; cat "${_ssh_log}" >&2; exit 1; }
	grep -q 'bob@192.168.8.2 .*whoami$' "${_ssh_log}" || { printf 'FAIL: _hyp_ssh_connect -u bob mismatch\n' >&2; exit 1; }
	grep -q 'carol@192.168.8.2 .*uname$' "${_ssh_log}" || { printf 'FAIL: _hyp_ssh_connect --user=carol mismatch\n' >&2; exit 1; }
	if _hyp_ssh_connect "debian" "192.168.8.2" -u > "/dev/null" 2>&1; then
		printf 'FAIL: _hyp_ssh_connect -u without value must fail\n' >&2; exit 1
	fi

	_ct_log="${_tmp}/ct.log"
	_hyp_ct_sh_exec() { printf 'EXEC:%s|%s|%s|%s|%s\nSCRIPT:%s\n' "$1" "$2" "${4:-}" "${5:-}" "${7:-}" "$3" >> "${_ct_log}"; }
	_hyp_prov_editors=""; _hyp_prov_agents=""; _hyp_prov_shell=0; _hyp_prov_profile=0; _hyp_prov_setup_clone=0; _hyp_prov_setup_run=""; _hyp_prov_vault=0; _hyp_prov_user=""; _hyp_custom_user=""; _hyp_custom_distro=""
	_hyp_container_finish_create "incus" "deb1" "v" "ok" "debian" "debian" > "/dev/null" 2>&1
	[ "$(_hyp_container_state_read incus deb1 CT_USER)" = "debian" ] || { printf 'FAIL: virgin container did not save CT_USER\n' >&2; exit 1; }
	[ "$(_hyp_container_state_read incus deb1 CT_SERVER)" = "0" ] || { printf 'FAIL: virgin container CT_SERVER != 0\n' >&2; exit 1; }
	grep -q 'NOPASSWD: ALL' "${_ct_log}" || { printf 'FAIL: setup_user missing NOPASSWD branch\n' >&2; exit 1; }

	_hyp_prov_setup_run="server"
	_hyp_container_setup_user "bastille" "srvj" "freebsd" "freebsd" "1" > "/dev/null" 2>&1
	[ "$(_hyp_container_state_read bastille srvj CT_SERVER)" = "1" ] || { printf 'FAIL: server CT_SERVER != 1\n' >&2; exit 1; }
	grep -q 'EXEC:bastille|srvj|bastille|freebsd|1' "${_ct_log}" || { printf 'FAIL: server flag not passed to bastille setup_user\n' >&2; exit 1; }
	grep -q 'pkg install -y sudo' "${_ct_log}" || { printf 'FAIL: bastille setup_user missing sudo parity\n' >&2; exit 1; }
	if grep -q 'security/sudo' "${_ct_log}"; then printf 'FAIL: bastille setup_user must not use port origin security/sudo\n' >&2; exit 1; fi
	grep -q 'apk add --no-cache doas sudo' "${_ct_log}" || { printf 'FAIL: alpine setup_user missing doas+sudo parity\n' >&2; exit 1; }
	grep -q 'opendoas' "${_ct_log}" || { printf 'FAIL: linux setup_user missing doas parity\n' >&2; exit 1; }
	(
		ALPINE_VM_NAME="alpvm"
		ALPINE_HOST_USER="alpdev"
		_vm_name=""; _lx_user=""; _lx_ip=""
		_hyp_py_eval defaults resolve-lx-target -- "" "alpine" "linux"
		[ "${_vm_name}" = "alpvm" ] && [ "${_lx_user}" = "alpdev" ]
	) || { printf 'FAIL: unexported ALPINE_VM_NAME/ALPINE_HOST_USER not forwarded\n' >&2; exit 1; }

	_inc_log="${_tmp}/incus.log"
	_hyp_get_os() { printf 'linux\n'; }
	incus() {
		case "$1" in
			info) printf 'Status: Running\n'; return 0 ;;
			list) printf 'deb1\n'; return 0 ;;
			delete) printf 'DELETE:%s\n' "$*" >> "${_inc_log}"; return 0 ;;
			exec) printf 'INCUS_EXEC:%s\n' "$*" >> "${_inc_log}"; return 0 ;;
			*) return 0 ;;
		esac
	}
	_hyp_container_passwd_entry() { printf ''; }
	_warn="$(SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lxc -n deb1 exec id 2>&1)"
	printf '%s\n' "${_warn}" | grep -q 'legado' || { printf 'FAIL: legacy fallback warning missing\n%s\n' "${_warn}" >&2; exit 1; }
	grep -q '^INCUS_EXEC:exec deb1 -- id$' "${_inc_log}" || { printf 'FAIL: legacy fallback did not run as root\n' >&2; cat "${_inc_log}" >&2; exit 1; }

	: > "${_inc_log}"
	_hyp_container_passwd_entry() { printf '1000|1000|/home/debian|/bin/zsh'; }
	SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lxc -n deb1 exec id > "/dev/null" 2>&1
	grep -q '^INCUS_EXEC:exec --user 1000 --group 1000 --cwd /home/debian --env HOME=/home/debian --env USER=debian --env LOGNAME=debian deb1 -- id$' "${_inc_log}" || { printf 'FAIL: non-root incus exec mismatch\n' >&2; cat "${_inc_log}" >&2; exit 1; }

	: > "${_inc_log}"
	SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lxc -n deb1 --root exec id > "/dev/null" 2>&1
	grep -q '^INCUS_EXEC:exec deb1 -- id$' "${_inc_log}" || { printf 'FAIL: --root incus exec mismatch\n' >&2; cat "${_inc_log}" >&2; exit 1; }

	: > "${_inc_log}"
	SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lxc -n deb1 shell --root uname > "/dev/null" 2>&1
	grep -q '^INCUS_EXEC:exec deb1 -- uname$' "${_inc_log}" || { printf 'FAIL: shell --root mismatch\n' >&2; cat "${_inc_log}" >&2; exit 1; }

	if SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lxc -n deb1 exec > "/dev/null" 2>&1; then
		printf 'FAIL: lxc exec without command must fail\n' >&2; exit 1
	fi

	mkdir -p "${_tmp}/state/shell/containers"
	printf '/home/demo\n' > "${_tmp}/state/shell/containers/incus-deb1.share"
	SHELL_VIRT_ENV_OVERRIDE="bare-metal" HYP_FORCE_INTERACTIVE=0 lxc destroy --force deb1 > "/dev/null" 2>&1
	[ ! -e "${_tmp}/state/shell/containers/incus-deb1.env" ] || { printf 'FAIL: destroy did not remove .env\n' >&2; exit 1; }
	[ ! -e "${_tmp}/state/shell/containers/incus-deb1.share" ] || { printf 'FAIL: destroy did not remove .share\n' >&2; exit 1; }

	_as_log="${_tmp}/as.log"
	_as_root() { printf 'AS:%s\n' "$*" >> "${_as_log}"; }
	_hyp_container_passwd_entry() { printf '1001|1001|/home/devuan|/bin/sh'; }
	_hyp_container_exec_as "linuxulator" "lxc" "dev1" "devuan" "" id -u
	grep -q 'su -' "${_as_log}" || { printf 'FAIL: linuxulator must use su -\n' >&2; cat "${_as_log}" >&2; exit 1; }
	! grep -q 'jexec -l' "${_as_log}" || { printf 'FAIL: linuxulator must never use jexec -l\n' >&2; cat "${_as_log}" >&2; exit 1; }
)
_onda2e_tests || exit 1

_agents_container_tests() (
	_tmp="$(mktemp -d)"
	trap 'rm -rf "${_tmp}"' EXIT INT TERM
	export XDG_STATE_HOME="${_tmp}/state"
	export HOME="${_tmp}/host_home"
	unset XDG_RUNTIME_DIR LOGNAME
	mkdir -p "${HOME}/.gemini/antigravity-cli" "${HOME}/.gemini/config" "${_tmp}/deb_home/.local/share/setup/common/ai" "${_tmp}/bsd_home/.local/share/setup/common/ai" "${_tmp}/root_home/.local/share/setup/common/ai" "${_tmp}/bin_linux" "${_tmp}/bin_freebsd"
	printf '{"token":"test-secret"}\n' > "${HOME}/.gemini/antigravity-cli/antigravity-oauth-token"
	printf '{"userSettings":{"cliRemoteControlHostname":"Host"}}\n' > "${HOME}/.gemini/config/config.json"

	_ag_log="${_tmp}/agents.log"
	for _hd in "${_tmp}/deb_home" "${_tmp}/bsd_home" "${_tmp}/root_home"; do
		: > "${_hd}/.local/share/setup/setup.sh"
		cat << EOF > "${_hd}/.local/share/setup/common/ai/agents.sh"
#!/usr/bin/env sh
printf 'AGENTS:%s|%s|%s|%s|%s|%s|%s|%s\n' "\$1" "\${HOME:-}" "\${ANTIGRAVITY_REMOTE_USER:-}" "\${ANTIGRAVITY_REMOTE_HOME:-}" "\${SUDO_USER:-}" "\${USER:-}" "\${LOGNAME:-}" "\${XDG_RUNTIME_DIR:-}" >> "${_ag_log}"
EOF
		chmod 0755 "${_hd}/.local/share/setup/common/ai/agents.sh"
	done

	cat << 'EOF' > "${_tmp}/bin_linux/uname"
#!/usr/bin/env sh
printf 'Linux\n'
EOF
	cat << 'EOF' > "${_tmp}/bin_linux/id"
#!/usr/bin/env sh
if [ "${1:-}" = "-u" ]; then printf '1000\n'; else printf 'uid=1000\n'; fi
EOF
	cat << EOF > "${_tmp}/bin_linux/su"
#!/usr/bin/env sh
_u="\$1"; shift 1
[ "\${1:-}" = "-c" ] && shift 1
printf 'SU:%s\n' "\${_u}" >> "${_ag_log}"
sh -c "\$1"
EOF
	cat << 'EOF' > "${_tmp}/bin_freebsd/uname"
#!/usr/bin/env sh
printf 'FreeBSD\n'
EOF
	chmod 0755 "${_tmp}/bin_linux/uname" "${_tmp}/bin_linux/id" "${_tmp}/bin_linux/su" "${_tmp}/bin_freebsd/uname"

	_hyp_container_setup_user() { :; }
	_hyp_container_passwd_entry() {
		case "$2:$3" in
			deb1:debian) printf '1000|1000|%s|/bin/sh\n' "${_tmp}/deb_home" ;;
			fb1:freebsd) printf '1001|1001|%s|/bin/sh\n' "${_tmp}/bsd_home" ;;
			*) printf '' ;;
		esac
	}

	_ct_calls="${_tmp}/ct_calls.log"
	_test_bin=""
	_hyp_ct_sh_exec() {
		_e="$1"; _t="$2"; _script="$3"; shift 3
		case "${_script}" in
			*'ANTIGRAVITY_REMOTE_USER'*)
				_m_cu="$1"; _m_ag="$2"; _m_h="$3"
				printf 'AG_EXEC:%s|%s|%s|%s\n' "${_e}" "${_m_cu}" "${_m_ag}" "${_m_h}" >> "${_ct_calls}"
				if [ "${_m_h}" = "/root" ]; then
					_orig_stp="${_tmp}/root_home/.local/share/setup"
					_patched_script="$(printf '%s' "${_script}" | sed "s|/usr/local/share/setup|${_tmp}/no_global_setup|g; s|\\\${_h}/.local/share/setup|${_orig_stp}|g")"
					PATH="${_test_bin}:${PATH}" sh -c "${_patched_script}" _ "${_m_cu}" "${_m_ag}" "${_m_h}"
				else
					_patched_script="$(printf '%s' "${_script}" | sed "s|/usr/local/share/setup|${_tmp}/no_global_setup|g")"
					PATH="${_test_bin}:${PATH}" sh -c "${_patched_script}" _ "${_m_cu}" "${_m_ag}" "${_m_h}"
				fi
				;;
			*'.gemini/antigravity-cli'*|*'.gemini/config'*)
				_m_h="$1"; _m_cu="$2"
				[ "${_m_h}" = "/root" ] && _m_h="${_tmp}/root_home"
				sh -c "${_script}" _ "${_m_h}" "${_m_cu}"
				;;
			*)
				printf 'BASE_PAYLOAD:%s|%s\n' "${_e}" "${_t}" >> "${_ct_calls}"
				;;
		esac
	}

	_test_bin="${_tmp}/bin_linux"
	_hyp_prov_editors=""; _hyp_prov_agents=""; _hyp_prov_explicit=0; _hyp_prov_shell=0; _hyp_prov_profile=0; _hyp_prov_setup_clone=0; _hyp_prov_setup_run=""; _hyp_prov_vault=0; _hyp_prov_user=""; _hyp_custom_user=""; _hyp_custom_distro=""
	_hyp_prov_parse_args --none --agents
	_out="$(_hyp_container_finish_create "incus" "deb1" "VIRGIN_SKIP" "READY_OK" "debian" "debian" 2>&1)"
	! printf '%s\n' "${_out}" | grep -q 'VIRGIN_SKIP' || { printf 'FAIL: --none --agents hit virgin skip guard\n' >&2; exit 1; }
	grep -q '^BASE_PAYLOAD:incus|deb1$' "${_ct_calls}" || { printf 'FAIL: --none --agents did not invoke _hyp_container_apply\n' >&2; exit 1; }
	grep -q '^SU:debian$' "${_ag_log}" || { printf 'FAIL: Linux non-root did not switch user via su\n' >&2; cat "${_ag_log}" >&2; exit 1; }
	grep -q "^AGENTS:antigravity|${_tmp}/deb_home||||debian|debian|/run/user/1000$" "${_ag_log}" || { printf 'FAIL: Linux non-root _ag_payload env mismatch\n' >&2; cat "${_ag_log}" >&2; exit 1; }

	[ -d "${_tmp}/deb_home/.gemini/antigravity-cli" ] || { printf 'FAIL: antigravity-cli dir missing\n' >&2; exit 1; }
	[ -f "${_tmp}/deb_home/.gemini/antigravity-cli/antigravity-oauth-token" ] || { printf 'FAIL: oauth token missing\n' >&2; exit 1; }
	[ -f "${_tmp}/deb_home/.gemini/config/config.json" ] || { printf 'FAIL: config.json missing\n' >&2; exit 1; }
	case "$(uname -s 2> "/dev/null" || true)" in
		MINGW*|MSYS*|CYGWIN*) ;;
		*)
			[ "$(ls -ld "${_tmp}/deb_home/.gemini" | awk '{print substr($1,1,10)}')" = "drwx------" ] || { printf 'FAIL: .gemini dir not 0700\n' >&2; exit 1; }
			[ "$(ls -ld "${_tmp}/deb_home/.gemini/antigravity-cli" | awk '{print substr($1,1,10)}')" = "drwx------" ] || { printf 'FAIL: antigravity-cli dir not 0700\n' >&2; exit 1; }
			[ "$(ls -ld "${_tmp}/deb_home/.gemini/antigravity-cli/antigravity-oauth-token" | awk '{print substr($1,1,10)}')" = "-rw-------" ] || { printf 'FAIL: oauth token not 0600\n' >&2; exit 1; }
			[ "$(ls -ld "${_tmp}/deb_home/.gemini/config" | awk '{print substr($1,1,10)}')" = "drwx------" ] || { printf 'FAIL: config dir not 0700\n' >&2; exit 1; }
			[ "$(ls -ld "${_tmp}/deb_home/.gemini/config/config.json" | awk '{print substr($1,1,10)}')" = "-rw-------" ] || { printf 'FAIL: config.json not 0600\n' >&2; exit 1; }
			;;
	esac
	grep -q 'test-secret' "${_tmp}/deb_home/.gemini/antigravity-cli/antigravity-oauth-token" || { printf 'FAIL: oauth token content mismatch\n' >&2; exit 1; }

	: > "${_ct_calls}"
	: > "${_ag_log}"
	_hyp_prov_parse_args --none
	[ -z "${_hyp_prov_agents}" ] || { printf 'FAIL: consecutive --none leaked _hyp_prov_agents=%s\n' "${_hyp_prov_agents}" >&2; exit 1; }
	_out="$(_hyp_container_finish_create "incus" "deb1" "VIRGIN_SKIP" "READY_OK" "debian" "debian" 2>&1)"
	printf '%s\n' "${_out}" | grep -q 'VIRGIN_SKIP' || { printf 'FAIL: consecutive --none did not hit virgin skip guard\n' >&2; exit 1; }
	[ ! -s "${_ct_calls}" ] || { printf 'FAIL: consecutive --none invoked _hyp_container_apply\n' >&2; exit 1; }

	_hyp_container_pick_target() { _hyp_picked_ct="deb1"; }
	_hyp_container_require_or_prompt() { _hyp_container_target="deb1"; }
	_hyp_container_maybe_share() { :; }
	_hyp_resolve_container_distro() { printf 'debian\n'; }
	_hyp_resolve_container_user() { printf 'debian\n'; }
	_hyp_prov_agents="antigravity"
	_hyp_container_run_bootstrap "incus" "lxc" "Linux Incus" "deb1" "" --none > "/dev/null" 2>&1
	[ "${_hyp_prov_agents}" = "antigravity" ] || { printf 'FAIL: _hyp_container_run_bootstrap mutated outer _hyp_prov_agents\n' >&2; exit 1; }
	[ ! -s "${_ct_calls}" ] || { printf 'FAIL: _hyp_container_run_bootstrap --none leaked outer _hyp_prov_agents\n' >&2; exit 1; }

	: > "${_ct_calls}"
	: > "${_ag_log}"
	_test_bin="${_tmp}/bin_freebsd"
	_hyp_prov_editors=""; _hyp_prov_agents=""; _hyp_prov_explicit=0; _hyp_prov_shell=0; _hyp_prov_profile=0; _hyp_prov_setup_clone=0; _hyp_prov_setup_run=""; _hyp_prov_vault=0; _hyp_prov_user=""; _hyp_custom_user=""; _hyp_custom_distro=""
	_hyp_prov_parse_args --none --agents=all
	_hyp_container_finish_create "bastille" "fb1" "VIRGIN_SKIP" "READY_OK" "freebsd" "freebsd" > "/dev/null" 2>&1
	grep -q "^AG_EXEC:bastille|freebsd|all|${_tmp}/bsd_home$" "${_ct_calls}" || { printf 'FAIL: FreeBSD non-root _ag_payload args mismatch\n' >&2; exit 1; }
	grep -q "^AGENTS:all|${_tmp}/bsd_home|freebsd|${_tmp}/bsd_home|freebsd|freebsd|.*|$" "${_ag_log}" || { printf 'FAIL: FreeBSD non-root _ag_payload env mismatch\n' >&2; cat "${_ag_log}" >&2; exit 1; }

	: > "${_ct_calls}"
	: > "${_ag_log}"
	_test_bin="${_tmp}/bin_linux"
	_hyp_prov_editors=""; _hyp_prov_agents=""; _hyp_prov_explicit=0; _hyp_prov_shell=0; _hyp_prov_profile=0; _hyp_prov_setup_clone=0; _hyp_prov_setup_run=""; _hyp_prov_vault=0; _hyp_prov_user=""; _hyp_custom_user=""; _hyp_custom_distro=""
	_hyp_prov_parse_args --none --agents
	_hyp_container_finish_create "incus" "deb1" "VIRGIN_SKIP" "READY_OK" "debian" "root" > "/dev/null" 2>&1
	grep -q '^AG_EXEC:incus|root|antigravity|/root$' "${_ct_calls}" || { printf 'FAIL: root _ag_payload args mismatch\n' >&2; exit 1; }
	grep -q '^AGENTS:antigravity|/root|root|/root|root|root|.*|$' "${_ag_log}" || { printf 'FAIL: root _ag_payload env mismatch\n' >&2; cat "${_ag_log}" >&2; exit 1; }
	! grep -q '^SU:' "${_ag_log}" || { printf 'FAIL: root path must not invoke su\n' >&2; exit 1; }
)
_agents_container_tests || exit 1

printf 'OK: test-hypervisor.sh\n'
