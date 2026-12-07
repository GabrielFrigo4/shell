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
	for _vm_cmd in lx linux fb freebsd ob openbsd nb netbsd; do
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
	_hyp_vm_require_or_prompt "freebsd" "ob" "OpenBSD" "OpenBSD" < "/dev/null" 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_out_missing}" | grep -q 'ob create' || { printf 'FAIL: missing VM non-interactive should suggest ob create\n' >&2; exit 1; }
printf '%s\n' "${_out_missing}" | grep -q '^RC=1$' || { printf 'FAIL: missing VM non-interactive should return 1\n' >&2; exit 1; }

_out_declined="$(
	_hyp_vm_exists() { return 1; }
	_hyp_vm_run_create() { printf 'UNEXPECTED_CREATE %s\n' "$*"; return 0; }
	export HYP_FORCE_INTERACTIVE=1
	printf 'n\n' | _hyp_vm_require_or_prompt "freebsd" "ob" "OpenBSD" "OpenBSD" 2>&1 || printf '\nRC=%s\n' "$?"
)"
printf '%s\n' "${_out_declined}" | grep -q '\[s/N\]' || { printf 'FAIL: interactive prompt not shown on declined test\n' >&2; exit 1; }
printf '%s\n' "${_out_declined}" | grep -q 'UNEXPECTED_CREATE' && { printf 'FAIL: declined prompt should not invoke create\n' >&2; exit 1; }
printf '%s\n' "${_out_declined}" | grep -q '^RC=1$' || { printf 'FAIL: declined prompt should return 1\n' >&2; exit 1; }

_out_accepted="$(
	_hyp_vm_exists() { return 1; }
	_hyp_vm_run_create() { printf 'CREATED:%s\n' "$*"; return 0; }
	export HYP_FORCE_INTERACTIVE=1
	printf 's\n' | _hyp_vm_require_or_prompt "freebsd" "ob" "OpenBSD" "OpenBSD" 2>&1
)"
printf '%s\n' "${_out_accepted}" | grep -q 'CREATED:ob --name OpenBSD$' || { printf 'FAIL: accepted prompt should invoke _hyp_vm_run_create ob --name OpenBSD\n' >&2; exit 1; }

if ( _hyp_vm_exists() { return 1; }; _hyp_vm_require_existing "freebsd" "ob" "OpenBSD" "OpenBSD" > "/dev/null" 2>&1 ); then
	printf 'FAIL: _hyp_vm_require_existing should return 1 on missing VM\n' >&2
	exit 1
fi

if [ -n "${_SETUP_DIR}" ] && [ -f "${_SETUP_DIR}/common/vm/profile.sh" ]; then
	sh -s -- "${_SETUP_DIR}" << 'EOF'
set -eu
_sd="$1"
. "${_sd}/core/ui.sh"
. "${_sd}/common/vm/profile.sh"

_prov_reset
[ "${_prov_preset}" = "env" ] && [ "${_prov_shell}" -eq 1 ] && [ "${_prov_profile}" -eq 1 ] && [ "${_prov_setup_clone}" -eq 1 ] && [ -z "${_prov_setup_run}" ] && [ "${_prov_vault}" -eq 0 ]

_prov_apply_preset "virgin"
_prov_is_virgin
[ "$(_prov_to_boot_flags)" = "--with none --no-nfs" ]

_prov_reset
_prov_apply_preset "shell"
[ "${_prov_shell}" -eq 1 ] && [ "${_prov_profile}" -eq 0 ] && [ "${_prov_setup_clone}" -eq 0 ] && [ "${_prov_vault}" -eq 0 ]
[ "$(_prov_to_boot_flags)" = "--with shell --no-nfs" ]

_prov_reset
_prov_apply_preset "server"
[ "${_prov_setup_run}" = "server" ] && [ "$(_prov_to_boot_flags)" = "--with shell,profile,setup:server" ]

_prov_reset
_prov_apply_preset "dev"
[ "${_prov_setup_run}" = "dev" ] && [ "$(_prov_to_boot_flags)" = "--with shell,profile,setup:dev" ]

_prov_reset
_prov_apply_with "shell,vault"
[ "${_prov_shell}" -eq 1 ] && [ "${_prov_profile}" -eq 0 ] && [ "${_prov_vault}" -eq 1 ]
[ "$(_prov_to_boot_flags)" = "--with shell,vault --no-nfs" ]

_prov_reset
_prov_apply_with "shell,profile,setup:server"
[ "${_prov_setup_clone}" -eq 1 ] && [ "${_prov_setup_run}" = "server" ] && [ "${_prov_vault}" -eq 0 ]

_prov_reset
_prov_apply_with "none"
_prov_is_virgin

if _prov_apply_with "invalid_layer" > "/dev/null" 2>&1; then
	printf 'FAIL: invalid --with layer should fail\n' >&2
	exit 1
fi

_prov_reset
_prov_prompt_interactive "lx-test" < "/dev/null"
[ "${_prov_preset}" = "env" ] && [ "${_prov_vault}" -eq 0 ]

export HYP_FORCE_INTERACTIVE=1
printf '\n\n' | { _prov_reset; _prov_prompt_interactive "lx-test" > "/dev/null"; [ "${_prov_preset}" = "env" ] && [ "${_prov_vault}" -eq 0 ]; }

printf '1\n' | { _prov_reset; _prov_prompt_interactive "lx-test" > "/dev/null"; [ "${_prov_preset}" = "virgin" ] && _prov_is_virgin; }

printf '2\ns\n' | { _prov_reset; _prov_prompt_interactive "lx-test" > "/dev/null"; [ "${_prov_preset}" = "shell" ] && [ "${_prov_vault}" -eq 1 ]; }

printf '4\nn\n' | { _prov_reset; _prov_prompt_interactive "lx-test" > "/dev/null"; [ "${_prov_preset}" = "server" ] && [ "${_prov_setup_run}" = "server" ] && [ "${_prov_vault}" -eq 0 ]; }

printf '5\ns\n' | { _prov_reset; _prov_prompt_interactive "lx-test" > "/dev/null"; [ "${_prov_preset}" = "dev" ] && [ "${_prov_setup_run}" = "dev" ] && [ "${_prov_vault}" -eq 1 ]; }
EOF

	if [ "$(_detect_virt_env)" = "bare-metal" ]; then
		for _flag in "--virgin" "--shell" "--env" "--server" "--dev" "--with=shell,vault" "--setup=base"; do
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
	_hyp_prov_preset="" _hyp_prov_explicit=0 _hyp_prov_shell=0 _hyp_prov_profile=0 _hyp_prov_setup_clone=0 _hyp_prov_setup_run="" _hyp_prov_vault=0
	_hyp_prov_parse_args --virgin
	[ -z "${_hyp_pos_1}" ] && [ "${_hyp_prov_preset}" = "virgin" ] && [ "${_hyp_prov_shell}" -eq 0 ]

	_hyp_prov_parse_args lab --shell
	[ "${_hyp_pos_1}" = "lab" ] && [ -z "${_hyp_pos_2}" ] && [ "${_hyp_prov_preset}" = "shell" ] && [ "${_hyp_prov_shell}" -eq 1 ] && [ "${_hyp_prov_profile}" -eq 0 ]

	_hyp_prov_parse_args lab 15.1-RELEASE 192.168.10.20 --dev --vault
	[ "${_hyp_pos_1}" = "lab" ] && [ "${_hyp_pos_2}" = "15.1-RELEASE" ] && [ "${_hyp_pos_3}" = "192.168.10.20" ] && [ "${_hyp_prov_preset}" = "dev" ] && [ "${_hyp_prov_setup_run}" = "dev" ] && [ "${_hyp_prov_vault}" -eq 1 ]
)

printf 'OK: test-hypervisor.sh\n'
