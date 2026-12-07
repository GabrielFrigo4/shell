#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Universal Shell Archive Builder & Extractor
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "${_ROOT}/core/ui.sh"
. "${_ROOT}/library/functions/archive.sh"

_tmp="$(mktemp -d)"
_saved_pwd="${PWD}"
trap 'cd "${_saved_pwd}"; rm -rf "${_tmp}"' EXIT

_proj="${_tmp}/sample_proj"
mkdir -p "${_proj}/src" "${_proj}/node_modules/pkg" "${_proj}/.git" "${_proj}/pasta com espaco"
printf 'int main(void) { return 0; }\n' > "${_proj}/src/main.c"
printf 'ok\n' > "${_proj}/pasta com espaco/dados.txt"
printf 'junk\n' > "${_proj}/node_modules/pkg/index.js"
printf 'ref: refs/heads/main\n' > "${_proj}/.git/HEAD"

_tar_out="${_tmp}/sample.tar.gz"
make-archive -f tgz -q -o "${_tar_out}" "${_proj}"
[ -f "${_tar_out}" ] || {
	printf 'FAIL: sample.tar.gz was not created\n' >&2
	exit 1
}

_ext_dir="${_tmp}/out_tgz"
extract-archive -q -C "${_ext_dir}" "${_tar_out}"
[ -f "${_ext_dir}/sample_proj/pasta com espaco/dados.txt" ] || {
	printf 'FAIL: extracted file with space missing\n' >&2
	exit 1
}
[ ! -e "${_ext_dir}/sample_proj/.git" ] || {
	printf 'FAIL: .git must be excluded from archive\n' >&2
	exit 1
}
[ ! -e "${_ext_dir}/sample_proj/node_modules" ] || {
	printf 'FAIL: node_modules must be excluded from archive\n' >&2
	exit 1
}

if make-archive -f formato_invalido -q "${_proj}" > "/dev/null" 2>&1; then
	printf 'FAIL: make-archive must fail on invalid format\n' >&2
	exit 1
fi

if extract-archive -q "${_tmp}/missing.tar.gz" > "/dev/null" 2>&1; then
	printf 'FAIL: extract-archive must fail on missing archive\n' >&2
	exit 1
fi

printf 'OK: test-archive.sh\n'
