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

if command -v git > "/dev/null" 2>&1; then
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

fi

_got_repo="${_tmp}/got_proj"
mkdir -p "${_got_repo}/.got"
printf 'refs/heads/feature/got-test\n' > "${_got_repo}/.got/head-ref"
cd "${_got_repo}"
_git_branch
[ "${_branch}" = "feature/got-test" ] || {
	printf 'FAIL: Got head-ref expected feature/got-test, got %s\n' "${_branch}" >&2
	exit 1
}

if command -v git > "/dev/null" 2>&1; then
	(
		_bare="${_tmp}/bare.git"
		_sync="${_tmp}/sync_repo"
		git init -q --bare "${_bare}"
		git clone -q "${_bare}" "${_sync}" 2> "/dev/null"
		git -C "${_sync}" config user.name "Test"
		git -C "${_sync}" config user.email "test@example.local"
		if [ "$(git -C "${_sync}" config --get core.fileMode 2> "/dev/null" || echo false)" = "true" ]; then
			printf '#!/bin/sh\necho ok\n' > "${_sync}/mode_only.sh"
			printf '#!/bin/sh\necho keep\n' > "${_sync}/mode_and_content.sh"
			printf 'orig\n' > "${_sync}/content_only.txt"
			printf 'bin\000data' > "${_sync}/bin_mode_only.bin"
			chmod 0755 "${_sync}/mode_only.sh" "${_sync}/mode_and_content.sh" "${_sync}/bin_mode_only.bin"
			chmod 0644 "${_sync}/content_only.txt"
			git -C "${_sync}" add -A
			git -C "${_sync}" commit -q -m "init"
			_br="$(git -C "${_sync}" branch --show-current)"
			git -C "${_sync}" push -q -u origin "${_br}"

			chmod 0644 "${_sync}/mode_only.sh" "${_sync}/bin_mode_only.bin"
			chmod 0644 "${_sync}/mode_and_content.sh"
			printf 'local-edit\n' >> "${_sync}/mode_and_content.sh"
			printf 'local-text\n' >> "${_sync}/content_only.txt"

			. "${_ROOT}/core/detect.sh"
			. "${_ROOT}/core/ui.sh"
			. "${_ROOT}/core/elevate.sh"
			. "${_ROOT}/library/functions/git.sh"
			_git_revert_mode_only "${_sync}" 0 ""

			[ -x "${_sync}/mode_only.sh" ] || { printf 'FAIL: mode_only.sh not restored to +x\n' >&2; exit 1; }
			[ -x "${_sync}/bin_mode_only.bin" ] || { printf 'FAIL: bin_mode_only.bin not restored to +x\n' >&2; exit 1; }
			grep -qF 'local-edit' "${_sync}/mode_and_content.sh" || { printf 'FAIL: mode_and_content.sh lost local edit\n' >&2; exit 1; }
			grep -qF 'local-text' "${_sync}/content_only.txt" || { printf 'FAIL: content_only.txt lost local edit\n' >&2; exit 1; }
			if git -C "${_sync}" status --porcelain | grep -qE 'mode_only\.sh|bin_mode_only\.bin'; then
				printf 'FAIL: mode-only files still dirty in git status\n' >&2
				exit 1
			fi
		fi
	)

fi

printf 'OK: test-git.sh\n'
