#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Atomic 1-to-1 ZFS Boot Environment Checkpoints
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export SHELL_REPO_DIR="${_ROOT}"
. "${_ROOT}/core/ui.sh"
. "${_ROOT}/core/detect.sh"
. "${_ROOT}/library/system.sh"

command -v zfs-checkpoint > "/dev/null" 2>&1 || { printf 'FAIL: missing zfs-checkpoint\n' >&2; exit 1; }
for _al in be-save checkpoint; do
	alias "${_al}" > "/dev/null" 2>&1 || { printf 'FAIL: missing alias %s\n' "${_al}" >&2; exit 1; }
done
zfs-checkpoint --help > "/dev/null" 2>&1 || exit 1

if zfs-checkpoint invalid_slot > "/dev/null" 2>&1; then
	printf 'FAIL: invalid slot should fail\n' >&2
	exit 1
fi

(
	_tmp_bin="$(mktemp -d)"
	_state_dir="$(mktemp -d)"
	trap 'rm -rf "${_tmp_bin}" "${_state_dir}"' EXIT INT TERM
	cat << EOF >| "${_state_dir}/bes"
default	NR	/	37G	2026-06-28
manual-keep	-	-	1G	2026-12-01
EOF
	cat << EOF >| "${_tmp_bin}/uname"
#!/bin/sh
echo "FreeBSD"
EOF
	cat << EOF >| "${_tmp_bin}/zfs"
#!/bin/sh
if [ "\$1" = "list" ]; then echo "zroot/ROOT/default"; exit 0; fi
exit 0
EOF
	cat << EOF >| "${_tmp_bin}/bectl"
#!/bin/sh
_f="${_state_dir}/bes"
case "\$1" in
	list) cat "\${_f}" ;;
	create)
		[ -f "${_state_dir}/fail_create" ] && exit 1
		printf '%s\t-\t-\t100M\t2026-12-08\n' "\$2" >> "\${_f}"
		;;
	destroy)
		_tgt=""; for _x in "\$@"; do _tgt="\${_x}"; done
		grep -v "^\${_tgt}[[:space:]]" "\${_f}" >| "\${_f}.tmp" && mv "\${_f}.tmp" "\${_f}"
		;;
esac
EOF
	chmod 0755 "${_tmp_bin}/uname" "${_tmp_bin}/zfs" "${_tmp_bin}/bectl"
	PATH="${_tmp_bin}:${PATH}"
	export XDG_RUNTIME_DIR="${_state_dir}/runtime"
	_SHELL_CACHE_DIR="${_state_dir}/cache"
	_SHELL_CACHE_FILE="${_SHELL_CACHE_DIR}/cache.env"
	unset _DETECTED_OS _DETECTED_VIRT_ENV
	_as_root() { "$@"; }
	export SHELL_VIRT_ENV_OVERRIDE="bare-metal"

	zfs-checkpoint agent > "/dev/null"
	_c1="$(grep -c '^env-auto-agent-' "${_state_dir}/bes")"
	[ "${_c1}" -eq 1 ] || { printf 'FAIL: expected 1 agent BE, got %s\n' "${_c1}" >&2; exit 1; }

	sleep 1
	zfs-checkpoint agent > "/dev/null"
	_c2="$(grep -c '^env-auto-agent-' "${_state_dir}/bes")"
	[ "${_c2}" -eq 1 ] || { printf 'FAIL: expected 1-to-1 rotation, got %s\n' "${_c2}" >&2; exit 1; }
	grep -q '^manual-keep' "${_state_dir}/bes" || { printf 'FAIL: manual BE deleted\n' >&2; exit 1; }
	grep -q '^default' "${_state_dir}/bes" || { printf 'FAIL: default BE deleted\n' >&2; exit 1; }

	zfs-checkpoint system > "/dev/null"
	[ "$(grep -c '^env-auto-system-' "${_state_dir}/bes")" -eq 1 ] || { printf 'FAIL: system slot missing\n' >&2; exit 1; }
	[ "$(grep -c '^env-auto-agent-' "${_state_dir}/bes")" -eq 1 ] || { printf 'FAIL: agent slot clobbered by system\n' >&2; exit 1; }

	_prev="$(grep '^env-auto-agent-' "${_state_dir}/bes" | awk '{print $1}')"
	: >| "${_state_dir}/fail_create"
	if zfs-checkpoint agent > "/dev/null" 2>&1; then
		printf 'FAIL: expected create failure\n' >&2
		exit 1
	fi
	grep -q "^${_prev}" "${_state_dir}/bes" || { printf 'FAIL: previous BE lost after create failure\n' >&2; exit 1; }
	rm -f "${_state_dir}/fail_create"

	cat << EOF >| "${_state_dir}/bes"
env-auto-agent-20261208-000001	NR	/	37G	2026-12-08
EOF
	sleep 1
	zfs-checkpoint agent > "/dev/null" 2>&1
	grep -q '^env-auto-agent-20261208-000001' "${_state_dir}/bes" || { printf 'FAIL: active N/R BE was destroyed\n' >&2; exit 1; }

	for _non_bm in container vm wsl; do
		SHELL_VIRT_ENV_OVERRIDE="${_non_bm}" zfs-checkpoint agent > "/dev/null"
	done
) || exit 1

printf 'OK: test-restore.sh\n'
