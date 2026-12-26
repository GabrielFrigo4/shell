#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Universal Shell Core Detection & PATH Primitives
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
_tmp="$(TMPDIR=/tmp mktemp -d)"
if command -v cygpath > "/dev/null" 2>&1; then
	_tmp="$(cygpath -u "${_tmp}")"
fi
trap 'rm -rf "${_tmp}"' EXIT

mkdir -p "${_tmp}/runtime"
XDG_RUNTIME_DIR="${_tmp}/runtime"
export XDG_RUNTIME_DIR
unset _SHELL_CACHE_DIR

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
# Parity test: all 19 PolyCTF OSes + canonical aliases
for _pair in \
	"windows:windows" \
	"win10:windows" \
	"win11:windows" \
	"ubuntu:debian" \
	"debian:debian" \
	"devuan:debian" \
	"alpine:alpine" \
	"rocky:fedora" \
	"almalinux:fedora" \
	"alma:fedora" \
	"arch:arch" \
	"artix:arch" \
	"freebsd:bsd" \
	"openbsd:bsd" \
	"netbsd:bsd" \
	"omnios:illumos" \
	"illumos:illumos" \
	"kali:debian" \
	"amazonlinux:fedora" \
	"amzn:fedora" \
	"amazon:fedora" \
	"oraclelinux:fedora" \
	"ol:fedora" \
	"oracle:fedora" \
	"azurelinux:fedora" \
	"mariner:fedora" \
	"flatcar:flatcar" \
	"talos:talos"
do
	_id="${_pair%%:*}"
	_exp_fam="${_pair#*:}"
	_got_icon="$(_ui_os_icon --raw "${_id}")"
	if [ -z "${_got_icon}" ] || [ "${_got_icon}" = " " ]; then
		printf 'FAIL: _ui_os_icon --raw %s returned empty or generic fallback: %s\n' "${_id}" "${_got_icon}" >&2
		exit 1
	fi
	_got_fam="$(sh -c 'set -eu; _SHELL_CACHE_DISABLE=1; _SHELL_CACHE_DIR="$1"; . "$2"; unset _DETECTED_DISTRO_FAMILY; _DETECTED_DISTRO="$3"; _detect_distro_family' _ "${_tmp}/fam_${_id}" "${_ROOT}/core/detect.sh" "${_id}")"
	if [ "${_got_fam}" != "${_exp_fam}" ]; then
		printf 'FAIL: _detect_distro_family(%s) expected %s, got %s\n' "${_id}" "${_exp_fam}" "${_got_fam}" >&2
		exit 1
	fi
done
sh -c 'set -eu; _SHELL_CACHE_DIR="$1"; . "$2"; . "$3"; unset _DETECTED_DISTRO_ICON; _DETECTED_DISTRO="debian"; _DETECTED_OS="linux"; [ "$(_detect_distro_icon)" = " " ]' _ "${_tmp}/c1" "${_ROOT}/core/detect.sh" "${_ROOT}/core/ui.sh"
sh -c 'set -eu; _SHELL_CACHE_DIR="$1"; . "$2"; unset _DETECTED_DISTRO_ICON; _DETECTED_DISTRO="android"; _DETECTED_OS="linux"; [ "$(_detect_distro_icon)" = " " ]' _ "${_tmp}/c2" "${_ROOT}/core/detect.sh"
if [ ! -f "${_tmp}/c1/cache.env" ] || [ ! -f "${_tmp}/c2/cache.env" ]; then
	printf 'FAIL: _SHELL_CACHE_DIR isolation broken (expected isolated cache.env files)\n' >&2
	exit 1
fi
mkdir -p "${_tmp}/c3" "${_tmp}/c4"
printf '_DETECTED_CACHE_SCHEMA="7"\n_DETECTED_DISTRO="fedora"\n_DETECTED_DISTRO_ICON=" "\n' > "${_tmp}/c3/cache.env"
sh -c 'set -eu; _SHELL_CACHE_DIR="$1"; . "$2"; . "$3"; [ "$(_detect_distro_icon)" = " " ]' _ "${_tmp}/c3" "${_ROOT}/core/ui.sh" "${_ROOT}/core/detect.sh"
if ! grep -q '_DETECTED_DISTRO_ICON=" "' "${_tmp}/c3/cache.env"; then
	printf 'FAIL: _detect_distro_icon did not self-heal poisoned Android icon in cache.env\n' >&2
	exit 1
fi
printf '_DETECTED_CACHE_SCHEMA="7"\n_DETECTED_DISTRO="fedora"\n_DETECTED_DISTRO_ICON=" "\n' > "${_tmp}/c4/cache.env"
sh -c 'set -eu; _SHELL_CACHE_DIR="$1"; . "$2"; unset _DETECTED_DISTRO_ICON; _DETECTED_DISTRO="android"; _DETECTED_OS="linux"; [ "$(_detect_distro_icon)" = " " ]' _ "${_tmp}/c4" "${_ROOT}/core/detect.sh"
if ! grep -q '_DETECTED_DISTRO_ICON=" "' "${_tmp}/c4/cache.env"; then
	printf 'FAIL: in-memory distro spoof poisoned Fedora cache.env with Android icon\n' >&2
	exit 1
fi

if [ "${_os}" != "windows" ]; then
	_perm_repo="${_tmp}/perm_repo"
	mkdir -p "${_perm_repo}/.githooks" "${_perm_repo}/.scripts" "${_perm_repo}/test" "${_perm_repo}/library"
	printf '#!/usr/bin/env sh\nexit 0\n' > "${_perm_repo}/shell.sh"
	printf '#!/usr/bin/env sh\nexit 0\n' > "${_perm_repo}/init.sh"
	printf '#!/usr/bin/env sh\nexit 0\n' > "${_perm_repo}/install.sh"
	printf '#!/usr/bin/env sh\nexit 0\n' > "${_perm_repo}/benchmark.sh"
	printf '#!/usr/bin/env sh\nexit 0\n' > "${_perm_repo}/.githooks/pre-commit"
	printf '#!/usr/bin/env sh\nexit 0\n' > "${_perm_repo}/.scripts/helper.sh"
	printf '{}\n' > "${_perm_repo}/.scripts/data.json"
	printf '#!/usr/bin/env sh\nexit 0\n' > "${_perm_repo}/test/test-sample.sh"
	printf 'fixture\n' > "${_perm_repo}/test/test-data.txt"
	printf '# library\n' > "${_perm_repo}/library/lib.sh"
	chmod 0755 "${_perm_repo}/library/lib.sh" "${_perm_repo}/.scripts/data.json" "${_perm_repo}/test/test-data.txt"
	(
		. "${_ROOT}/core/perms.sh"
		_install_repo_perms "${_perm_repo}" "${_os}"
	)
	for _exec_f in shell.sh init.sh install.sh benchmark.sh .githooks/pre-commit .scripts/helper.sh test/test-sample.sh; do
		if [ ! -x "${_perm_repo}/${_exec_f}" ]; then
			printf 'FAIL: _install_repo_perms stripped +x from %s\n' "${_exec_f}" >&2
			exit 1
		fi
	done
	for _noexec_f in library/lib.sh .scripts/data.json test/test-data.txt; do
		if [ -x "${_perm_repo}/${_noexec_f}" ]; then
			printf 'FAIL: _install_repo_perms left +x on %s\n' "${_noexec_f}" >&2
			exit 1
		fi
	done
fi

PATH="${_saved_path}"
export PATH
printf 'OK: test-core.sh (%s)\n' "${_os}"
