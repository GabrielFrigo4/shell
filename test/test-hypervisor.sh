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

printf 'OK: test-hypervisor.sh\n'
