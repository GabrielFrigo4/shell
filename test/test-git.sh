#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Universal Shell Git & Got Branch Detection
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "${_ROOT}/theme/common/git.sh"

_tmp="$(mktemp -d)"
_saved_pwd="${PWD}"
trap 'cd "${_saved_pwd}"; rm -rf "${_tmp}"' EXIT

cd "${_tmp}"
_git_branch
[ -z "${_branch}" ] || {
	printf 'FAIL: expected empty branch outside git repo, got %s\n' "${_branch}" >&2
	exit 1
}

_repo="${_tmp}/repo"
mkdir -p "${_repo}"
git -C "${_repo}" init -q -b main
git -C "${_repo}" config user.name "Test"
git -C "${_repo}" config user.email "test@example.com"
printf 'hello\n' > "${_repo}/README.md"
git -C "${_repo}" add README.md
git -C "${_repo}" commit -q -m "init"

cd "${_repo}"
_git_branch
[ "${_branch}" = "main" ] || {
	printf 'FAIL: expected main, got %s\n' "${_branch}" >&2
	exit 1
}
[ -z "${_is_dirty}" ] || {
	printf 'FAIL: clean repo reported dirty\n' >&2
	exit 1
}

printf 'dirty\n' >> "${_repo}/README.md"
_git_branch
[ "${_is_dirty}" = "*" ] || {
	printf 'FAIL: modified tracked file did not mark _is_dirty\n' >&2
	exit 1
}
git -C "${_repo}" checkout -- README.md

_sha="$(git -C "${_repo}" rev-parse --short=7 HEAD)"
git -C "${_repo}" checkout -q --detach HEAD
_git_branch
[ "${_branch}" = "${_sha}" ] || {
	printf 'FAIL: detached HEAD expected %s, got %s\n' "${_sha}" "${_branch}" >&2
	exit 1
}

_got_repo="${_tmp}/got_proj"
mkdir -p "${_got_repo}/.got"
printf 'refs/heads/feature/got-test\n' > "${_got_repo}/.got/head-ref"
cd "${_got_repo}"
_git_branch
[ "${_branch}" = "feature/got-test" ] || {
	printf 'FAIL: Got head-ref expected feature/got-test, got %s\n' "${_branch}" >&2
	exit 1
}

printf 'OK: test-git.sh\n'
