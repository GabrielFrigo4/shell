#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Universal Shell Core Detection & PATH Primitives
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "${_ROOT}/core/ui.sh"
. "${_ROOT}/core/detect.sh"
. "${_ROOT}/core/path.sh"

_os="$(_detect_os)"
case "${_os}" in
	linux|macos|windows|freebsd|openbsd|netbsd|illumos) ;;
	*)
		printf 'FAIL: unknown _detect_os result: %s\n' "${_os}" >&2
		exit 1
		;;
esac

_tmp="$(TMPDIR=/tmp mktemp -d)"
if command -v cygpath > "/dev/null" 2>&1; then
	_tmp="$(cygpath -u "${_tmp}")"
fi
trap 'rm -rf "${_tmp}"' EXIT

mkdir -p "${_tmp}/a" "${_tmp}/b"
printf '#!/bin/sh\n' > "${_tmp}/a/tool_probe"
chmod +x "${_tmp}/a/tool_probe"

_saved_path="${PATH}"
PATH="${_tmp}/a:${_tmp}/b:${_tmp}/a:${_saved_path}"
export PATH

path-dedup
case ":${PATH}:" in
	*":${_tmp}/a:${_tmp}/b:"*) ;;
	*)
		printf 'FAIL: path-dedup corrupted order: %s\n' "${PATH}" >&2
		exit 1
		;;
esac

_count_a=0
_rem="${PATH}:"
while [ -n "${_rem}" ]; do
	_seg="${_rem%%:*}"
	_rem="${_rem#*:}"
	[ "${_seg}" = "${_tmp}/a" ] && _count_a=$(( _count_a + 1 ))
done
if [ "${_count_a}" -ne 1 ]; then
	printf 'FAIL: expected 1 occurrence of %s/a, got %s\n' "${_tmp}" "${_count_a}" >&2
	exit 1
fi

path-front "${_tmp}/b"
case "${PATH}" in
	"${_tmp}/b:"*) ;;
	*)
		printf 'FAIL: path-front did not move directory to front: %s\n' "${PATH}" >&2
		exit 1
		;;
esac

_resolved="$(_resolve_bin tool_probe || true)"
if [ "${_resolved}" != "${_tmp}/a/tool_probe" ]; then
	printf 'FAIL: _resolve_bin expected %s/a/tool_probe, got %s\n' "${_tmp}" "${_resolved}" >&2
	exit 1
fi

if grep -q 'sync-extensions\.sh' "${_ROOT}/library/ecosystem/profile.sh"; then
	printf 'FAIL: dead sync-extensions.sh reference still present\n' >&2
	exit 1
fi

if [ "$(_ui_os_icon --raw debian)" != " " ] || [ "$(_ui_os_icon --raw android)" != " " ] || [ "$(_ui_os_icon --raw netbsd)" != " " ] || [ "$(_ui_os_icon --raw unknown linux)" != " " ] || [ "$(_ui_os_icon --raw unknown)" != " " ]; then
	printf 'FAIL: _ui_os_icon --raw returned unexpected glyph\n' >&2
	exit 1
fi
if [ "$(_ui_os_icon debian | cat)" != "" ]; then
	printf 'FAIL: _ui_os_icon must emit empty string on pipe\n' >&2
	exit 1
fi
sh -c 'set -eu; _SHELL_CACHE_DIR="$1"; . "$2"; . "$3"; unset _DETECTED_DISTRO_ICON; _DETECTED_DISTRO="debian"; _DETECTED_OS="linux"; [ "$(_detect_distro_icon)" = " " ]' _ "${_tmp}/c1" "${_ROOT}/core/detect.sh" "${_ROOT}/core/ui.sh"
sh -c 'set -eu; _SHELL_CACHE_DIR="$1"; . "$2"; unset _DETECTED_DISTRO_ICON; _DETECTED_DISTRO="android"; _DETECTED_OS="linux"; [ "$(_detect_distro_icon)" = " " ]' _ "${_tmp}/c2" "${_ROOT}/core/detect.sh"

PATH="${_saved_path}"
export PATH
printf 'OK: test-core.sh (%s)\n' "${_os}"
