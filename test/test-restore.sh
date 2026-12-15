#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Universal Multi-OS & Multi-FS Restore Points
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export SHELL_REPO_DIR="${_ROOT}"
. "${_ROOT}/core/ui.sh"
. "${_ROOT}/core/detect.sh"
. "${_ROOT}/library/system.sh"

for _fn in restore-point zfs-checkpoint; do
	command -v "${_fn}" > "/dev/null" 2>&1 || { printf 'FAIL: missing %s\n' "${_fn}" >&2; exit 1; }
done
for _al in rp be-save checkpoint; do
	alias "${_al}" > "/dev/null" 2>&1 || { printf 'FAIL: missing alias %s\n' "${_al}" >&2; exit 1; }
done
restore-point --help > "/dev/null" 2>&1 || exit 1
restore-point --info > "/dev/null" 2>&1 || exit 1

if restore-point "bad/slot" > "/dev/null" 2>&1; then
	printf 'FAIL: bad/slot should fail\n' >&2
	exit 1
fi
if restore-point "--invalid" > "/dev/null" 2>&1; then
	printf 'FAIL: --invalid slot should fail\n' >&2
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
	activate)
		echo "\$*" | sed 's/^activate //' >| "${_state_dir}/activated"
		;;
	rename)
		awk -F '\t' -v o="\$2" -v n="\$3" 'BEGIN{OFS="\t"} \$1==o{\$1=n} {print}' "\${_f}" >| "\${_f}.tmp" && mv "\${_f}.tmp" "\${_f}"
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

	[ "$(restore-point backend)" = "zfs-bectl" ] || { printf 'FAIL: expected zfs-bectl backend\n' >&2; exit 1; }

	zfs-checkpoint > "/dev/null"
	[ "$(grep -c '^env-auto-manual-' "${_state_dir}/bes")" -eq 1 ] || { printf 'FAIL: zfs-checkpoint default should create manual slot\n' >&2; exit 1; }
	[ "$(grep -c '^env-auto-agent-' "${_state_dir}/bes")" -eq 0 ] || { printf 'FAIL: zfs-checkpoint default should not create agent slot\n' >&2; exit 1; }

	restore-point stage 15.3-RELEASE > "/dev/null"
	grep -q '^15.3-RELEASE[[:space:]]' "${_state_dir}/bes" || { printf 'FAIL: stage did not create 15.3-RELEASE BE\n' >&2; exit 1; }
	[ "$(cat "${_state_dir}/activated")" = "-t 15.3-RELEASE" ] || { printf 'FAIL: stage did not activate -t\n' >&2; exit 1; }

	restore-point promote > "/dev/null"
	[ "$(cat "${_state_dir}/activated")" = "default" ] || { printf 'FAIL: promote did not activate current N BE\n' >&2; exit 1; }

	restore-point rename 15.3-RELEASE 15.3-FINAL > "/dev/null"
	grep -q '^15.3-FINAL[[:space:]]' "${_state_dir}/bes" || { printf 'FAIL: rename did not rename BE\n' >&2; exit 1; }

	restore-point agent > "/dev/null"
	_c1="$(grep -c '^env-auto-agent-' "${_state_dir}/bes")"
	[ "${_c1}" -eq 1 ] || { printf 'FAIL: expected 1 agent BE, got %s\n' "${_c1}" >&2; exit 1; }

	sleep 1
	zfs-checkpoint agent > "/dev/null"
	_c2="$(grep -c '^env-auto-agent-' "${_state_dir}/bes")"
	[ "${_c2}" -eq 1 ] || { printf 'FAIL: expected 1-to-1 rotation, got %s\n' "${_c2}" >&2; exit 1; }
	grep -q '^manual-keep' "${_state_dir}/bes" || { printf 'FAIL: manual BE deleted\n' >&2; exit 1; }
	grep -q '^default' "${_state_dir}/bes" || { printf 'FAIL: default BE deleted\n' >&2; exit 1; }

	restore-point system > "/dev/null"
	[ "$(grep -c '^env-auto-system-' "${_state_dir}/bes")" -eq 1 ] || { printf 'FAIL: system slot missing\n' >&2; exit 1; }
	[ "$(grep -c '^env-auto-agent-' "${_state_dir}/bes")" -eq 1 ] || { printf 'FAIL: agent slot clobbered by system\n' >&2; exit 1; }

	restore-point devtest > "/dev/null"
	[ "$(grep -c '^env-auto-devtest-' "${_state_dir}/bes")" -eq 1 ] || { printf 'FAIL: custom slot devtest missing\n' >&2; exit 1; }

	_bes_before="$(wc -l < "${_state_dir}/bes")"
	restore-point > "/dev/null"
	_bes_after="$(wc -l < "${_state_dir}/bes")"
	[ "${_bes_before}" -eq "${_bes_after}" ] || { printf 'FAIL: restore-point without args should list, not create\n' >&2; exit 1; }

	restore-point clean system > "/dev/null"
	[ "$(grep -c '^env-auto-system-' "${_state_dir}/bes")" -eq 0 ] || { printf 'FAIL: clean system did not remove system\n' >&2; exit 1; }
	[ "$(grep -c '^env-auto-agent-' "${_state_dir}/bes")" -eq 1 ] || { printf 'FAIL: clean system removed agent\n' >&2; exit 1; }
	[ "$(grep -c '^env-auto-devtest-' "${_state_dir}/bes")" -eq 1 ] || { printf 'FAIL: clean system removed devtest\n' >&2; exit 1; }

	printf 'next-boot\tR\t-\t1G\t2026-12-15\n' >> "${_state_dir}/bes"
	restore-point clean > "/dev/null"
	[ "$(grep -c '^env-auto-agent-' "${_state_dir}/bes")" -eq 0 ] || { printf 'FAIL: clean did not remove agent\n' >&2; exit 1; }
	[ "$(grep -c '^env-auto-devtest-' "${_state_dir}/bes")" -eq 0 ] || { printf 'FAIL: clean did not remove devtest\n' >&2; exit 1; }
	! grep -q '^manual-keep' "${_state_dir}/bes" || { printf 'FAIL: clean did not remove manual-keep\n' >&2; exit 1; }
	grep -q '^default' "${_state_dir}/bes" || { printf 'FAIL: clean removed NR default BE\n' >&2; exit 1; }
	grep -q '^next-boot' "${_state_dir}/bes" || { printf 'FAIL: clean removed R next-boot BE\n' >&2; exit 1; }

	restore-point agent > "/dev/null"
	_prev="$(grep '^env-auto-agent-' "${_state_dir}/bes" | awk '{print $1}')"
	restore-point restore "${_prev}" > "/dev/null"
	[ "$(cat "${_state_dir}/activated")" = "${_prev}" ] || { printf 'FAIL: restore did not activate BE\n' >&2; exit 1; }

	: >| "${_state_dir}/fail_create"
	if restore-point agent > "/dev/null" 2>&1; then
		printf 'FAIL: expected create failure\n' >&2
		exit 1
	fi
	grep -q "^${_prev}" "${_state_dir}/bes" || { printf 'FAIL: previous BE lost after create failure\n' >&2; exit 1; }
	rm -f "${_state_dir}/fail_create"

	cat << EOF >| "${_state_dir}/bes"
env-auto-agent-20261208-000001	NR	/	37G	2026-12-08
EOF
	sleep 1
	restore-point agent > "/dev/null" 2>&1
	grep -q '^env-auto-agent-20261208-000001' "${_state_dir}/bes" || { printf 'FAIL: active N/R BE was destroyed\n' >&2; exit 1; }

	for _non_bm in container vm wsl; do
		[ "$(SHELL_VIRT_ENV_OVERRIDE="${_non_bm}" restore-point backend)" = "none" ] || { printf 'FAIL: non-bare-metal should be none\n' >&2; exit 1; }
		SHELL_VIRT_ENV_OVERRIDE="${_non_bm}" restore-point agent > "/dev/null"
	done
) || exit 1

(
	_tmp_bin="$(mktemp -d)"
	_state_dir="$(mktemp -d)"
	trap 'rm -rf "${_tmp_bin}" "${_state_dir}"' EXIT INT TERM
	: >| "${_state_dir}/snaps"
	cat << EOF >| "${_tmp_bin}/uname"
#!/bin/sh
echo "Linux"
EOF
	cat << EOF >| "${_tmp_bin}/zfs"
#!/bin/sh
_f="${_state_dir}/snaps"
case "\$1" in
	list)
		if [ "\${2:-}" = "-H" ] && [ "\${3:-}" = "-o" ]; then echo "rpool/ROOT/linux"; exit 0; fi
		cat "\${_f}"
		;;
	snapshot) echo "\$2" >> "\${_f}" ;;
	destroy)
		grep -v "^\$2\$" "\${_f}" >| "\${_f}.tmp" && mv "\${_f}.tmp" "\${_f}"
		;;
	rollback) echo "\$3" >| "${_state_dir}/rolled" ;;
esac
EOF
	chmod 0755 "${_tmp_bin}/uname" "${_tmp_bin}/zfs"
	PATH="${_tmp_bin}:${PATH}"
	export XDG_RUNTIME_DIR="${_state_dir}/runtime"
	_SHELL_CACHE_DIR="${_state_dir}/cache"
	_SHELL_CACHE_FILE="${_SHELL_CACHE_DIR}/cache.env"
	unset _DETECTED_OS _DETECTED_VIRT_ENV
	_as_root() { "$@"; }
	export SHELL_VIRT_ENV_OVERRIDE="bare-metal"

	[ "$(restore-point backend)" = "zfs-snapshot" ] || { printf 'FAIL: expected zfs-snapshot\n' >&2; exit 1; }
	restore-point agent > "/dev/null"
	[ "$(grep -c '^rpool/ROOT/linux@env-auto-agent-' "${_state_dir}/snaps")" -eq 1 ] || { printf 'FAIL: zfs snapshot create\n' >&2; exit 1; }
	_s="$(head -n 1 "${_state_dir}/snaps")"
	restore-point restore "${_s}" > "/dev/null"
	[ "$(cat "${_state_dir}/rolled")" = "${_s}" ] || { printf 'FAIL: zfs rollback\n' >&2; exit 1; }
) || exit 1

(
	_tmp_bin="$(mktemp -d)"
	_state_dir="$(mktemp -d)"
	trap 'rm -rf "${_tmp_bin}" "${_state_dir}"' EXIT INT TERM
	mkdir -p "${_state_dir}/btrfs-snaps"
	cat << EOF >| "${_tmp_bin}/btrfs"
#!/bin/sh
case "\$2" in
	snapshot)
		if [ "\$3" = "-r" ]; then mkdir -p "\$5"; else mkdir -p "\$4"; fi
		;;
	delete) rm -rf "\$3" ;;
	list) ls -1 "\$3" ;;
esac
EOF
	chmod 0755 "${_tmp_bin}/btrfs"
	PATH="${_tmp_bin}:${PATH}"
	_as_root() { "$@"; }
	export SHELL_VIRT_ENV_OVERRIDE="bare-metal"
	export RESTORE_BACKEND_OVERRIDE="btrfs-subvol"
	export RESTORE_BTRFS_DIR="${_state_dir}/btrfs-snaps"

	[ "$(restore-point backend)" = "btrfs-subvol" ] || { printf 'FAIL: expected btrfs-subvol\n' >&2; exit 1; }
	restore-point agent > "/dev/null"
	_cnt="$(ls -1 "${_state_dir}/btrfs-snaps" | grep -c '^env-auto-agent-')"
	[ "${_cnt}" -eq 1 ] || { printf 'FAIL: btrfs-subvol create\n' >&2; exit 1; }
	_bname="$(ls -1 "${_state_dir}/btrfs-snaps" | head -n 1)"
	restore-point restore "${_bname}" > "/dev/null"
	[ -d "${_state_dir}/btrfs-snaps/${_bname}-restored" ] || { printf 'FAIL: btrfs-subvol restore clone\n' >&2; exit 1; }
) || exit 1

(
	_tmp_bin="$(mktemp -d)"
	_state_dir="$(mktemp -d)"
	trap 'rm -rf "${_tmp_bin}" "${_state_dir}"' EXIT INT TERM
	cat << EOF >| "${_tmp_bin}/powershell.exe"
#!/bin/sh
echo "\$*" >> "${_state_dir}/ps.log"
EOF
	chmod 0755 "${_tmp_bin}/powershell.exe"
	PATH="${_tmp_bin}:${PATH}"
	export SHELL_VIRT_ENV_OVERRIDE="bare-metal"
	export RESTORE_BACKEND_OVERRIDE="ntfs-vss"

	[ "$(restore-point backend)" = "ntfs-vss" ] || { printf 'FAIL: expected ntfs-vss\n' >&2; exit 1; }
	restore-point agent > "/dev/null"
	grep -q 'Checkpoint-Computer' "${_state_dir}/ps.log" || { printf 'FAIL: ntfs-vss create\n' >&2; exit 1; }
	restore-point restore 42 > "/dev/null"
	grep -q 'Restore-Computer -RestorePoint 42' "${_state_dir}/ps.log" || { printf 'FAIL: ntfs-vss restore\n' >&2; exit 1; }
) || exit 1

(
	_tmp_bin="$(mktemp -d)"
	_state_dir="$(mktemp -d)"
	trap 'rm -rf "${_tmp_bin}" "${_state_dir}"' EXIT INT TERM
	cat << EOF >| "${_tmp_bin}/powershell.exe"
#!/bin/sh
echo "\$*" >> "${_state_dir}/ps.log"
EOF
	chmod 0755 "${_tmp_bin}/powershell.exe"
	PATH="${_tmp_bin}:${PATH}"
	export SHELL_VIRT_ENV_OVERRIDE="bare-metal"
	export RESTORE_BACKEND_OVERRIDE="ntfs-vss"
	export RESTORE_WIN_ADMIN_OVERRIDE="0"

	restore-point system > "/dev/null" 2>&1 || { printf 'FAIL: ntfs-vss non-admin system should succeed\n' >&2; exit 1; }
	if restore-point manual > "/dev/null" 2>&1; then printf 'FAIL: ntfs-vss non-admin manual should fail\n' >&2; exit 1; fi
	if restore-point status > "/dev/null" 2>&1; then printf 'FAIL: ntfs-vss non-admin status should fail\n' >&2; exit 1; fi
	if restore-point restore 42 > "/dev/null" 2>&1; then printf 'FAIL: ntfs-vss non-admin restore should fail\n' >&2; exit 1; fi
	[ ! -s "${_state_dir}/ps.log" ] || { printf 'FAIL: ntfs-vss non-admin must not invoke powershell.exe\n' >&2; exit 1; }
) || exit 1

(
	_tmp_bin="$(mktemp -d)"
	_state_dir="$(mktemp -d)"
	trap 'rm -rf "${_tmp_bin}" "${_state_dir}"' EXIT INT TERM
	cat << EOF >| "${_tmp_bin}/tmutil"
#!/bin/sh
echo "\$*" >> "${_state_dir}/tm.log"
EOF
	chmod 0755 "${_tmp_bin}/tmutil"
	PATH="${_tmp_bin}:${PATH}"
	_as_root() { "$@"; }
	export SHELL_VIRT_ENV_OVERRIDE="bare-metal"
	export RESTORE_BACKEND_OVERRIDE="apfs-tmutil"

	[ "$(restore-point backend)" = "apfs-tmutil" ] || { printf 'FAIL: expected apfs-tmutil\n' >&2; exit 1; }
	restore-point agent > "/dev/null"
	grep -q '^localsnapshot$' "${_state_dir}/tm.log" || { printf 'FAIL: apfs-tmutil create\n' >&2; exit 1; }
) || exit 1

printf 'OK: test-restore.sh\n'
