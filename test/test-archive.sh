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

if command -v git > "/dev/null" 2>&1 && command -v python3 > "/dev/null" 2>&1; then
	_ws="${_tmp}/ws_root"
	_hub="${_ws}/Hub"
	_priv="${_hub}/Vault"
	mkdir -p "${_hub}/src" "${_priv}/docs"
	git -C "${_hub}" init -q
	printf '/Vault/\n*.ignored\n' > "${_hub}/.gitignore"
	printf 'int x = 1;\n' > "${_hub}/src/app.c"
	printf 'secret_ignored\n' > "${_hub}/src/skip.ignored"
	printf 'mov eax, 1\n' > "${_hub}/src/boot.asm"
	printf '#!/usr/bin/env sh\necho hi\n' > "${_hub}/src/runner"
	printf 'noisy log line\n' > "${_hub}/src/debug.log"
	python3 -c '
import sys
from pathlib import Path
p = Path(sys.argv[1])
(p / "fake_pdf.xyz").write_bytes(b"%PDF-1.7\n" + b"\x00" * 1024)
(p / "sound.wav").write_bytes(b"RIFF\x24\x00\x00\x00WAVEfmt " + b"\x00" * 1024)
(p / "raw.bin").write_bytes(b"\x7fELF\x02\x01\x01\x00" + b"\x00" * 2048)
(p / "big.txt").write_text("a" * 20000, encoding="utf-8")
' "${_hub}/src"

	git -C "${_priv}" init -q
	printf '*.tmp\n' > "${_priv}/.gitignore"
	printf '# Vault Notes\n' > "${_priv}/docs/notes.md"
	printf 'temp\n' > "${_priv}/docs/scratch.tmp"

	_list_ws="$(make-archive -f zip -n -q "${_ws}")"
	printf '%s\n' "${_list_ws}" | grep -q 'Hub/src/app.c' || { printf 'FAIL: nested git file missing\n' >&2; exit 1; }
	if printf '%s\n' "${_list_ws}" | grep -q 'skip.ignored'; then
		printf 'FAIL: nested git .gitignore must be respected\n' >&2
		exit 1
	fi
	if printf '%s\n' "${_list_ws}" | grep -q 'Vault/docs/notes.md'; then
		printf 'FAIL: private repo must be excluded by default\n' >&2
		exit 1
	fi

	_list_priv="$(make-archive -f zip -n -q --ip "${_hub}")"
	printf '%s\n' "${_list_priv}" | grep -q 'Hub/Vault/docs/notes.md' || { printf 'FAIL: --ip must include private repo\n' >&2; exit 1; }
	if printf '%s\n' "${_list_priv}" | grep -q 'scratch.tmp'; then
		printf 'FAIL: private repo internal .gitignore must be respected\n' >&2
		exit 1
	fi

	_list_lean="$(make-archive -f zip -n -q -p lean "${_hub}")"
	printf '%s\n' "${_list_lean}" | grep -q 'Hub/src/app.c' || { printf 'FAIL: lean must keep code\n' >&2; exit 1; }
	if printf '%s\n' "${_list_lean}" | grep -qE 'fake_pdf\.xyz|sound\.wav|raw\.bin|debug\.log'; then
		printf 'FAIL: lean must exclude heavy/media/binary/log families\n' >&2
		exit 1
	fi

	_list_code="$(make-archive -f zip -n -q -p code "${_hub}")"
	printf '%s\n' "${_list_code}" | grep -q 'Hub/src/boot.asm' || { printf 'FAIL: code must keep asm\n' >&2; exit 1; }
	printf '%s\n' "${_list_code}" | grep -q 'Hub/src/runner' || { printf 'FAIL: code must keep extensionless text script\n' >&2; exit 1; }
	if printf '%s\n' "${_list_code}" | grep -qE 'fake_pdf\.xyz|sound\.wav|raw\.bin|debug\.log'; then
		printf 'FAIL: code must exclude binaries and logs\n' >&2
		exit 1
	fi

	_list_sz="$(make-archive -f zip -n -q -S 5K "${_hub}")"
	if printf '%s\n' "${_list_sz}" | grep -q 'big.txt'; then
		printf 'FAIL: -S 5K must skip 20KB file\n' >&2
		exit 1
	fi

	if make-archive -f zip -n -q -B 4K "${_hub}" > "/dev/null" 2>&1; then
		printf 'FAIL: -B 4K without --fit must abort when budget exceeded\n' >&2
		exit 1
	fi

	_list_fit="$(make-archive -f zip -n -q -p code -B 4K --fit "${_hub}")"
	printf '%s\n' "${_list_fit}" | grep -q 'Hub/src/app.c' || { printf 'FAIL: --fit must keep small code files\n' >&2; exit 1; }
	if printf '%s\n' "${_list_fit}" | grep -q 'big.txt'; then
		printf 'FAIL: --fit must drop oversized file to stay in budget\n' >&2
		exit 1
	fi

	mkdir -p "${_ws}/Alpha/sub" "${_ws}/Beta/deep"
	printf 'alpha\n' > "${_ws}/Alpha/sub/a.txt"
	printf 'beta\n' > "${_ws}/Beta/deep/b.txt"
	_list_multi="$(make-archive -f zip -n -q "${_ws}/Alpha" "${_ws}/Beta")"
	printf '%s\n' "${_list_multi}" | grep -q 'Alpha/sub/a.txt' || { printf 'FAIL: multi-target missing Alpha\n' >&2; exit 1; }
	printf '%s\n' "${_list_multi}" | grep -q 'Beta/deep/b.txt' || { printf 'FAIL: multi-target missing Beta\n' >&2; exit 1; }
	if printf '%s\n' "${_list_multi}" | grep -q 'Hub/src/app.c'; then
		printf 'FAIL: multi-target must not include sibling Hub\n' >&2
		exit 1
	fi

	_list_only="$(make-archive -f zip -n -q --only Alpha/sub --only Hub/src "${_ws}")"
	printf '%s\n' "${_list_only}" | grep -q 'ws_root/Alpha/sub/a.txt' || { printf 'FAIL: --only missing Alpha/sub\n' >&2; exit 1; }
	printf '%s\n' "${_list_only}" | grep -q 'ws_root/Hub/src/app.c' || { printf 'FAIL: --only missing Hub/src\n' >&2; exit 1; }
	if printf '%s\n' "${_list_only}" | grep -q 'Beta/deep/b.txt'; then
		printf 'FAIL: --only must exclude Beta\n' >&2
		exit 1
	fi

	_multi_zip="${_tmp}/multi.zip"
	make-archive -f zip -q -o "${_multi_zip}" "${_ws}/Alpha" "${_ws}/Beta"
	_multi_ext="${_tmp}/out_multi"
	extract-archive -q -C "${_multi_ext}" "${_multi_zip}"
	[ -f "${_multi_ext}/Alpha/sub/a.txt" ] || { printf 'FAIL: extracted multi Alpha missing\n' >&2; exit 1; }
	[ -f "${_multi_ext}/Beta/deep/b.txt" ] || { printf 'FAIL: extracted multi Beta missing\n' >&2; exit 1; }
fi

_evil_zip="${_tmp}/evil.zip"
python3 -B -c '
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as zf:
    zf.writestr("../escape.txt", "pwn")
' "${_evil_zip}"
_evil_ext="${_tmp}/out_evil"
if extract-archive -q -C "${_evil_ext}" "${_evil_zip}" > "/dev/null" 2>&1; then
	printf 'FAIL: extract-archive must reject zip-slip traversal\n' >&2
	exit 1
fi
[ ! -e "${_tmp}/escape.txt" ] || { printf 'FAIL: zip-slip escaped target directory\n' >&2; exit 1; }

printf 'OK: test-archive.sh\n'
