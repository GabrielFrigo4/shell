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

	(
		. "${_ROOT}/core/detect.sh"
		. "${_ROOT}/core/ui.sh"
		. "${_ROOT}/core/elevate.sh"
		. "${_ROOT}/library/functions/git.sh"

		_real_bare="${_tmp}/real_bare.git"
		_real_work="${_tmp}/real_work"
		_real_other="${_tmp}/real_other"
		git init -q --bare -b main "${_real_bare}"
		git clone -q "${_real_bare}" "${_real_work}" 2> "/dev/null"
		git -C "${_real_work}" config user.name "Test"
		git -C "${_real_work}" config user.email "test@example.local"
		printf 'base\n' > "${_real_work}/file.txt"
		git -C "${_real_work}" add file.txt
		git -C "${_real_work}" commit -q -m "init"
		git -C "${_real_work}" push -q -u origin main

		git clone -q "${_real_bare}" "${_real_other}" 2> "/dev/null"
		git -C "${_real_other}" config user.name "Test"
		git -C "${_real_other}" config user.email "test@example.local"
		printf 'remote\n' > "${_real_other}/remote.txt"
		git -C "${_real_other}" add remote.txt
		git -C "${_real_other}" commit -q -m "remote-update"
		git -C "${_real_other}" push -q origin main

		printf 'local-mod\n' >> "${_real_work}/file.txt"
		printf 'untracked\n' > "${_real_work}/new.txt"
		_out_real="$(_git_pull_resilient "${_real_work}" 2>&1)"
		printf '%s\n' "${_out_real}" | grep -qF 'Criando auto-stash defensivo' || {
			printf 'FAIL: expected auto-stash warning for real local changes\n%s\n' "${_out_real}" >&2
			exit 1
		}
		grep -qF 'remote' "${_real_work}/remote.txt" || {
			printf 'FAIL: remote commit not pulled\n' >&2
			exit 1
		}
		grep -qF 'local-mod' "${_real_work}/file.txt" || {
			printf 'FAIL: tracked local modification lost after auto-stash pop\n' >&2
			exit 1
		}
		grep -qF 'untracked' "${_real_work}/new.txt" || {
			printf 'FAIL: untracked file lost after auto-stash pop\n' >&2
			exit 1
		}

		printf 'prod-mod\n' >> "${_real_work}/file.txt"
		_out_prod="$(_git_pull_resilient "${_real_work}" --clean-prod 2>&1)"
		[ -n "$(git -C "${_real_work}" rev-parse -q --verify refs/stash 2> "/dev/null" || true)" ] || {
			printf 'FAIL: expected stash entry under --clean-prod\n%s\n' "${_out_prod}" >&2
			exit 1
		}
		if grep -qF 'prod-mod' "${_real_work}/file.txt"; then
			printf 'FAIL: --clean-prod should leave working tree clean\n' >&2
			exit 1
		fi

		_sub_bare="${_tmp}/sub_bare.git"
		_sub_seed="${_tmp}/sub_seed"
		_sup_bare="${_tmp}/sup_bare.git"
		_sup_work="${_tmp}/sup_work"
		git init -q --bare -b main "${_sub_bare}"
		git clone -q "${_sub_bare}" "${_sub_seed}" 2> "/dev/null"
		git -C "${_sub_seed}" config user.name "Test"
		git -C "${_sub_seed}" config user.email "test@example.local"
		printf 'v1\n' > "${_sub_seed}/sub.txt"
		git -C "${_sub_seed}" add sub.txt
		git -C "${_sub_seed}" commit -q -m "sub-v1"
		git -C "${_sub_seed}" push -q -u origin main

		git init -q --bare -b main "${_sup_bare}"
		git clone -q "${_sup_bare}" "${_sup_work}" 2> "/dev/null"
		git -C "${_sup_work}" config user.name "Test"
		git -C "${_sup_work}" config user.email "test@example.local"
		git -C "${_sup_work}" -c protocol.file.allow=always submodule add -q "${_sub_bare}" "mods/demo"
		git -C "${_sup_work}" commit -q -m "add-submodule"
		git -C "${_sup_work}" push -q -u origin main

		printf 'v2\n' > "${_sup_work}/mods/demo/sub.txt"
		git -C "${_sup_work}/mods/demo" config user.name "Test"
		git -C "${_sup_work}/mods/demo" config user.email "test@example.local"
		git -C "${_sup_work}/mods/demo" add sub.txt
		git -C "${_sup_work}/mods/demo" commit -q -m "sub-v2"
		_sub_head="$(git -C "${_sup_work}/mods/demo" rev-parse HEAD)"

		_out_sub="$(_git_pull_resilient "${_sup_work}" 2>&1)"
		if [ -n "$(git -C "${_sup_work}" rev-parse -q --verify refs/stash 2> "/dev/null" || true)" ]; then
			printf 'FAIL: stale submodule pointer must not create stash\n%s\n' "${_out_sub}" >&2
			exit 1
		fi
		if printf '%s\n' "${_out_sub}" | grep -qF 'Criando auto-stash defensivo'; then
			printf 'FAIL: stale submodule pointer triggered auto-stash message\n%s\n' "${_out_sub}" >&2
			exit 1
		fi
		printf '%s\n' "${_out_sub}" | grep -qF 'Ponteiros de submódulo desatualizados' || {
			printf 'FAIL: missing stale submodule pointer warning\n%s\n' "${_out_sub}" >&2
			exit 1
		}
		printf '%s\n' "${_out_sub}" | grep -qF 'mods/demo' || {
			printf 'FAIL: stale submodule pointer warning missing submodule path\n%s\n' "${_out_sub}" >&2
			exit 1
		}
		[ "$(git -C "${_sup_work}/mods/demo" rev-parse HEAD)" = "${_sub_head}" ] || {
			printf 'FAIL: stale submodule HEAD was unexpectedly reverted\n' >&2
			exit 1
		}
	)

fi

printf 'OK: test-git.sh\n'
