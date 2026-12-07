#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Universal Shell Navigation, Cache & Utility Helpers
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "${_ROOT}/core/ui.sh"
. "${_ROOT}/core/detect.sh"
. "${_ROOT}/library/functions/utils.sh"

_tmp="$(mktemp -d)"
_saved_pwd="${PWD}"
trap 'cd "${_saved_pwd}"; rm -rf "${_tmp}"' EXIT

(
	cd "${_tmp}"
	take-dir "${_tmp}/nested/work dir"
	[ "${PWD}" = "${_tmp}/nested/work dir" ] || {
		printf 'FAIL: take-dir did not enter created directory\n' >&2
		exit 1
	}
	if take-dir 2> "/dev/null"; then
		printf 'FAIL: take-dir with no arguments must fail\n' >&2
		exit 1
	fi
)

_git_dir="${_tmp}/gitproj"
mkdir -p "${_git_dir}/sub/deep"
git -C "${_git_dir}" init -q
(
	cd "${_git_dir}/sub/deep"
	cd-git-root
	_top="$(cd "${_git_dir}" && pwd -P)"
	_cur="$(pwd -P)"
	[ "${_cur}" = "${_top}" ] || {
		printf 'FAIL: cd-git-root landed at %s instead of %s\n' "${_cur}" "${_top}" >&2
		exit 1
	}
)

(
	cd "${_tmp}"
	if cd-git-root > "/dev/null" 2>&1; then
		printf 'FAIL: cd-git-root outside repo must return non-zero\n' >&2
		exit 1
	fi
)

_probe_cache="${_tmp}/cache_probe"
mkdir -p "${_probe_cache}"
printf 'test\n' > "${_probe_cache}/cache.env"
_old_cache="${_SHELL_CACHE_DIR}"
_SHELL_CACHE_DIR="${_probe_cache}"
_cache_clean
if [ -d "${_probe_cache}" ]; then
	printf 'FAIL: _cache_clean did not remove cache directory\n' >&2
	exit 1
fi
_SHELL_CACHE_DIR="${_old_cache}"

printf 'OK: test-pipe-clean.sh\n'
