source ../target/common/nushell/env.nu
source ../target/common/nushell/config.nu

def assert-true [cond: bool, msg: string] {
	if not $cond {
		error make { msg: $"Nu assertion failed: ($msg)" }
	}
}

assert-true (($env.EMACS_SERVER_FILE? | default "" | is-not-empty)) "EMACS_SERVER_FILE must be set by env.nu"

with-env { PROMPT_STYLE: "multi" } {
	assert-true ((create_left_prompt) | str contains "nu") "multi prompt must render nu"
}
with-env { PROMPT_STYLE: "multi-mini" } {
	assert-true ((create_left_prompt) | str starts-with "\n") "multi-mini must open with newline"
}
with-env { PROMPT_STYLE: "single" } {
	assert-true ((create_left_prompt) | str contains "nu") "single prompt must render nu"
}
with-env { PROMPT_STYLE: "single-mini" } {
	assert-true ((create_left_prompt) | str contains "nu") "single-mini prompt must render nu"
}

let tmp = (mktemp -d)
let locked_f = ($tmp | path join "locked.env")
let plain_f = ($tmp | path join "plain.env")

0x[00 47 49 54 43 52 59 50 54 00 01 02] | save -f --raw $locked_f
"FOO=bar\n" | save -f --raw $plain_f

assert-true (_is_gitcrypt_locked $locked_f) "_is_gitcrypt_locked must detect GITCRYPT header bytes"
assert-true (not (_is_gitcrypt_locked $plain_f)) "_is_gitcrypt_locked must not flag plaintext file"

let repo_root = ([$env.FILE_PWD, ".."] | path join | path expand)
with-env { SHELL_REPO_DIR: $repo_root } {
	assert-true (mkzip -h | str contains "Uso: make-archive") "mkzip -h must print make-archive usage"
}

with-env { RESTORE_WIN_ADMIN_OVERRIDE: "0" } {
	assert-true ((restore-point backend | str trim) == "ntfs-vss") "restore-point backend must return ntfs-vss"
	restore-point --help | ignore
	restore-point system | ignore
	restore-point status | ignore
	restore-point clean | ignore
	checkpoint | ignore
}

with-env { SHELL_REPO_DIR: $repo_root } {
	if (_resolve_unix_vm_ctx) != null {
		assert-true (ob --help | str contains "Orquestrador multiplataforma") "ob --help must use unified hypervisor help"
		assert-true (ob --info | str contains "OpenBSD") "ob --info must return OpenBSD info"
		assert-true (lx --info | str contains "Linux") "lx --info must return Linux info"
		assert-true (fb --info | str contains "FreeBSD") "fb --info must return FreeBSD info"
		assert-true (nb --info | str contains "NetBSD") "nb --info must return NetBSD info"
	} else {
		assert-true (ob --help | str contains "Uso: ob") "ob --help fallback must return usage"
		assert-true (ob --info | str contains "OpenBSD") "ob --info fallback must return OpenBSD"
		assert-true (lx --help | str contains "Uso: lx") "lx --help fallback must return usage"
		assert-true (fb --help | str contains "Uso: fb") "fb --help fallback must return usage"
		assert-true (nb --help | str contains "Uso: nb") "nb --help fallback must return usage"
	}
}

rm -rf $tmp
with-env { NO_COLOR: "1" } {
	assert-true (not (_ui_has_color)) "_ui_has_color must be false when NO_COLOR is set"
	assert-true (not (_ui_has_icons)) "_ui_has_icons must be false when NO_COLOR is set"
	_ui_ok "probe"
}
with-env { CLICOLOR: "0" } {
	assert-true (not (_ui_has_color)) "_ui_has_color must be false when CLICOLOR=0"
}
with-env { NO_ICONS: "1" } {
	assert-true (not (_ui_has_icons)) "_ui_has_icons must be false when NO_ICONS is set"
}
with-env { RAW_TTY: "1" } {
	assert-true (not (_ui_has_icons)) "_ui_has_icons must be false when RAW_TTY=1"
}

print "OK: test-windows-nu.nu"
