# ----------------------------------------------------------------
# Module: NuShell Interactive Configuration
# ----------------------------------------------------------------

### ================================
### SHELL ENVIRONMENT
### ================================

def _first_or_null [] { if ($in | is-empty) { null } else { $in | first } }
def _nth_or_empty [n: int] { if (($in | length) > $n) { $in | get $n } else { "" } }

$env.config.buffer_editor = (if $nu.os-info.name == "windows" { "notepad++" } else { $env.EDITOR? | default "vim" });
$env.config.show_banner = false;
$env.config.completions.external.enable = true;
$env.config.completions.external.max_results = 100;
$env.config.completions.external.completer = {|place|
	let spans = if (($place | describe) | str starts-with "record") { $place.command } else { $place }
	if ($spans | is-empty) { return null }
	let cmd_name = ($spans.0 | path basename | str replace -r '\.exe$' '' | str lowercase)
	if (which carapace | is-not-empty) {
		try { return (^carapace $cmd_name nushell ...$spans | from json) } catch { return null }
	}
	if $cmd_name == "gh" and (which gh | is-not-empty) {
		let args = if (($spans | length) > 1) { $spans | skip 1 } else { [""] }
		let raw = (try { ^gh __complete ...$args | lines } catch { [] })
		let items = ($raw | where {|l| ($l | is-not-empty) and (not ($l | str starts-with ":")) } | each {|l|
			let p = ($l | split row (char tab))
			{ value: ($p | get 0), description: (if (($p | length) > 1) { $p | get 1 } else { $p | get 0 }) }
		})
		if ($items | is-not-empty) { return $items }
	}
	let spec_path = if ($env.SHELL_REPO_DIR? | is-not-empty) {
		[$env.SHELL_REPO_DIR, ".scripts", "completions-spec.json"] | path join
	} else {
		[$nu.home-path, ".local", "share", "shell", ".scripts", "completions-spec.json"] | path join
	}
	if ($spec_path | path exists) {
		let spec = (try { open $spec_path } catch { null })
		if ($spec != null) {
			let cur = if (($spans | length) > 1) { $spans | last } else { "" }
			for grp in ($spec.groups | values) {
				if ($cmd_name in $grp.commands) {
					let raw_subs = if ("subcommands" in $grp) { $grp.subcommands } else { [] }
					let raw_flgs = if ("flags" in $grp) { $grp.flags } else { [] }
					let subs = ($raw_subs | each {|it| { value: ($it | get 0), description: (if (($it | length) > 1) { $it | get 1 } else { $it | get 0 }) } })
					let flgs = ($raw_flgs | each {|it| { value: ($it | get 0), description: (if (($it | length) > 1) { $it | get 1 } else { $it | get 0 }) } })
					return ($subs | append $flgs | where {|x| $x.value | str starts-with $cur })
				}
			}
		}
	}
	null
};

let MsysHome = if ($env._MSYS_HOME? | is-not-empty) {
	$env._MSYS_HOME
} else if ($nu.os-info.name == "windows") {
	let _msys_root = ($env.MSYS2_ROOT? | default "C:\\msys64")
	let _msys_home_base = ($env.MSYS2_HOME? | default ($env.MSYS_HOME? | default ([$_msys_root, "home"] | path join)))
	let _msys_user = ($env.MSYS2_USER? | default ($env.USERNAME? | default ""))
	let _msys_target = if ($_msys_user | is-not-empty) { [$_msys_home_base, $_msys_user] | path join } else { "" }
	let _msys_target_lower = if ($_msys_user | is-not-empty) { [$_msys_home_base, ($_msys_user | str lowercase)] | path join } else { "" }
	if ([$_msys_home_base, ".local"] | path join | path exists) or ([$_msys_home_base, ".emacs.d"] | path join | path exists) {
		$_msys_home_base
	} else if ($_msys_target | is-not-empty) and ($_msys_target | path exists) {
		$_msys_target
	} else if ($_msys_target_lower | is-not-empty) and ($_msys_target_lower | path exists) {
		$_msys_target_lower
	} else {
		""
	}
} else {
	""
}
$env._MSYS_HOME = $MsysHome

def get-msys-shell [] {
	let roots = [
		($env.MSYS2_ROOT? | default ""),
		"C:\\msys64",
		"D:\\msys64",
		"E:\\msys64",
		(if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Programs", "msys64"] | path join } else { "" }),
		"C:\\Program Files\\Git"
	]
	let candidate_shells = ["zsh.exe", "bash.exe", "sh.exe", "ksh.exe"]
	for sh_name in $candidate_shells {
		for r in $roots {
			if ($r | is-not-empty) {
				let bin1 = ([$r, "usr", "bin", $sh_name] | path join)
				if ($bin1 | path exists) { return $bin1 }
				let bin2 = ([$r, "bin", $sh_name] | path join)
				if ($bin2 | path exists) { return $bin2 }
			}
		}
	}
	for sh_name in ["zsh", "bash", "sh", "ksh"] {
		let detected = (which -a $sh_name | where { |it| not ($it.path | str lowercase | str contains "system32") } | _first_or_null)
		if ($detected | is-not-empty) {
			return $detected.path
		}
	}
	null
}

def get-git-cmd [] {
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let candidates = [
		"C:\\Program Files\\Git\\cmd\\git.exe",
		"C:\\Program Files\\Git\\bin\\git.exe",
		"C:\\Program Files (x86)\\Git\\cmd\\git.exe",
		(if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Programs", "Git", "cmd", "git.exe"] | path join } else { "" }),
		(if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Programs", "Git", "bin", "git.exe"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, "scoop", "shims", "git.exe"] | path join } else { "" })
	]
	for c in $candidates {
		if ($c | is-not-empty) and ($c | path exists) { return $c }
	}
	let detected = (which -a git | where { |it| not ($it.path | str lowercase | str contains "msys64") } | each { |it| $it.path } | _first_or_null | default "git")
	$detected
}

def get-gh-cmd [] {
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let candidates = [
		"C:\\Program Files\\GitHub CLI\\gh.exe",
		"C:\\Program Files (x86)\\GitHub CLI\\gh.exe",
		(if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Programs", "GitHub CLI", "gh.exe"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, "scoop", "shims", "gh.exe"] | path join } else { "" })
	]
	for c in $candidates {
		if ($c | is-not-empty) and ($c | path exists) { return $c }
	}
	let detected = (which -a gh | where { |it| not ($it.path | str lowercase | str contains "msys64") } | each { |it| $it.path } | _first_or_null | default "")
	$detected
}

let _vault_candidates = [
	($env.VAULT_DIR? | default ""),
	(($env.USERPROFILE? | default ($env.HOME? | default "~")) | path join ".local" "share" "vault"),
	(($env.USERPROFILE? | default ($env.HOME? | default "~")) | path join ".config" "vault"),
	(($env.USERPROFILE? | default ($env.HOME? | default "~")) | path join ".vault"),
	(if ($MsysHome | is-not-empty) { [$MsysHome, ".local", "share", "vault"] | path join } else { "" }),
	(if ($MsysHome | is-not-empty) { [$MsysHome, ".config", "vault"] | path join } else { "" }),
	(if ($MsysHome | is-not-empty) { [$MsysHome, ".vault"] | path join } else { "" })
]
let _active_vault = ($_vault_candidates | where { |p| ($p | is-not-empty) and ($p | path exists) } | _first_or_null)

def _is_gitcrypt_locked [file_path: string] {
	try {
		((open --raw $file_path | bytes at 0..15 | bytes index-of 0x[4749544352595054]) >= 0)
	} catch {
		false
	}
}

def _is_windows [] {
	($nu.os-info.name | str lowercase) == "windows"
}

def _win_pwsh [] {
	if (which pwsh | is-not-empty) { "pwsh" } else { "powershell.exe" }
}

def _ps_quote [s: string] {
	let escaped = ($s | str replace -a "'" "''")
	$"'($escaped)'"
}

def _win_start_gui [file_path: string, raw_args: list<string>, --hidden] {
	if not (_is_windows) {
		if (which xdg-open | is-not-empty) { ^xdg-open $file_path ...$raw_args } else if (which open | is-not-empty) { ^open $file_path ...$raw_args } else { ^$file_path ...$raw_args }
		return
	}
	let flag = if $hidden { ["/b"] } else { [] }
	try { ^cmd.exe /c start "" ...$flag $file_path ...$raw_args } catch {
		let pw = (_win_pwsh)
		let f_q = (_ps_quote $file_path)
		^$pw -NoProfile -Command $"Start-Process -FilePath ($f_q)"
	}
}

if ($_active_vault | is-not-empty) {
	$env.VAULT_DIR = $_active_vault
	let _pattern = ($"($_active_vault)/**/*.env" | str replace -a '\' '/')
	let _env_files = (glob $_pattern | where { |f|
		let b = ($f | path basename)
		(not ($b | str contains "template")) and (not ($b | str contains "example"))
	})
	let _vault_home = ($env.USERPROFILE? | default ($env.HOME? | default "~"))
	mut _unlocked = false
	mut _vault_env = {}
	for f in $_env_files {
		mut raw_bytes = (try { open --raw $f } catch { null })
		if ($raw_bytes == null) { continue }
		let is_locked = (try { (($raw_bytes | bytes at 0..15 | bytes index-of 0x[4749544352595054]) >= 0) } catch { false })
		if $is_locked {
			if not $_unlocked {
				let _key_path = ([$_active_vault, "keys", "vault.key"] | path join)
				if ($_key_path | path exists) and (which git-crypt | is-not-empty) {
					try { do { cd $_active_vault; ^git-crypt unlock $_key_path } | complete }
					$_unlocked = true
					$raw_bytes = (try { open --raw $f } catch { null })
				}
			}
			if ($raw_bytes == null) or (try { (($raw_bytes | bytes at 0..15 | bytes index-of 0x[4749544352595054]) >= 0) } catch { true }) {
				continue
			}
		}
		let raw_lines = (try {
			$raw_bytes | decode utf-8 | lines | where { |it|
				let trimmed = ($it | str trim)
				($trimmed | is-not-empty) and (not ($trimmed | str starts-with '#')) and ($trimmed | str contains '=')
			}
		} catch { [] })
		for line in $raw_lines {
			let parts = ($line | split row -n 2 '=')
			let key = ($parts | get 0 | str trim | str replace -r '^export\s+' '')
			if ($key | is-empty) { continue }
			mut val = ($parts | get 1 | str trim | str replace -r '^"(.*)"$' '$1' | str replace -r "^'(.*)'$" '$1')
			$val = ($val | str replace -r '\$\{VAULT_DIR:-[^\}]+\}' $_active_vault)
			$val = ($val | str replace -a '${VAULT_DIR}' $_active_vault | str replace -a '$VAULT_DIR' $_active_vault)
			$val = ($val | str replace -a '${HOME}' $_vault_home | str replace -a '$HOME' $_vault_home)
			$_vault_env = ($_vault_env | upsert $key $val)
		}
	}
	if ($_vault_env | is-not-empty) {
		load-env $_vault_env
	}
}

### ================================
### SHELL VARIABLES
### ================================

let Home = ($env.USERPROFILE? | default ($env.HOME? | default "~"));
let System32 = "C:\\Windows\\System32";
let OneDrive = ($env.OneDrive? | default ([$Home, "OneDrive"] | path join));
let _usf_reg = if ($nu.os-info.name == "windows") {
	try { registry query --hkcu 'SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' } catch { [] }
} else {
	[]
}

def _resolve_known_folder [reg_table: list, reg_name: string, fallback: string] {
	if ($reg_table | is-empty) { return $fallback }
	let raw = (try { $reg_table | where name == $reg_name | each { |it| $it.value } | _first_or_null | default "" | into string } catch { "" })
	if ($raw | is-empty) { return $fallback }
	let home = ($env.USERPROFILE? | default ($env.HOME? | default "~"))
	let expanded = ($raw
		| str replace -a '%USERPROFILE%' ($env.USERPROFILE? | default $home)
		| str replace -a '%OneDrive%' ($env.OneDrive? | default $"($home)\\OneDrive")
		| str replace -a '%OneDriveConsumer%' ($env.OneDriveConsumer? | default $"($home)\\OneDrive"))
	if ($expanded | is-not-empty) { $expanded } else { $fallback }
}

let Desktop = (_resolve_known_folder $_usf_reg "Desktop" ([$Home, "Desktop"] | path join));
let Documents = (_resolve_known_folder $_usf_reg "Personal" ([$Home, "Documents"] | path join));
let Images = (_resolve_known_folder $_usf_reg "My Pictures" ([$Home, "Pictures"] | path join));
let Workspace = ([$Home, "Workspace"] | path join);
let Downloads = (_resolve_known_folder $_usf_reg "{374DE290-123F-4565-9164-39C4925E467B}" ([$Home, "Downloads"] | path join));
$env.DESKTOP = $Desktop
$env.DOCUMENTS = $Documents
$env.IMAGES = $Images
$env.DOWNLOADS = $Downloads
let VIRTUAL_STORE = ([($env.LOCALAPPDATA? | default ([$Home, "AppData", "Local"] | path join)), "VirtualStore"] | path join);
let FASM_STORE = ([$VIRTUAL_STORE, "Program Files", "FASM"] | path join);
let FASM2_STORE = ([$VIRTUAL_STORE, "Program Files", "FASM2"] | path join);
let FASMG_STORE = ([$VIRTUAL_STORE, "Program Files", "FASMG"] | path join);
let FASMARM_STORE = ([$VIRTUAL_STORE, "Program Files", "FASMARM"] | path join);

### ================================
### WINDOWS FUNCTIONS
### ================================

def win-man [term: string] {
	start $"https://learn.microsoft.com/en-us/search/?terms=($term)";
};

### ================================
### UNIX FUNCTIONS
### ================================

def unix-man [section: string, command: string] {
	mut number = $section;
	if (not ('0123456789' | str contains ($section | str substring (-1..)))) {
		$number = $section | str substring (..-2);
	}
	wsl w3m $"https://www.man7.org/linux/man-pages/man($number)/($command).($section).html";
};

### ================================
### SSH KEY RESOLUTION
### ================================

def resolve-vault-ssh-key [explicit_key: string, key_name: string] {
	let msys_home = ($env._MSYS_HOME? | default "")
	if ($explicit_key | is-not-empty) and ($explicit_key | path exists) {
		return $explicit_key
	}
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default "~"))
	let candidates = [
		(if ($env.VAULT_DIR? | is-not-empty) { [$env.VAULT_DIR, "keys", "ssh", $key_name] | path join } else { "" }),
		(if ($env.VAULT_DIR? | is-not-empty) { [$env.VAULT_DIR, "keys", $key_name] | path join } else { "" }),
		([$user_home, ".local", "share", "vault", "keys", "ssh", $key_name] | path join),
		([$user_home, ".local", "share", "vault", "keys", $key_name] | path join),
		([$user_home, ".config", "vault", "keys", "ssh", $key_name] | path join),
		([$user_home, ".config", "vault", "keys", $key_name] | path join),
		([$user_home, ".vault", "keys", "ssh", $key_name] | path join),
		([$user_home, ".vault", "keys", $key_name] | path join),
		(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "vault", "keys", "ssh", $key_name] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "vault", "keys", $key_name] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".config", "vault", "keys", "ssh", $key_name] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".config", "vault", "keys", $key_name] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".vault", "keys", "ssh", $key_name] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".vault", "keys", $key_name] | path join } else { "" })
	]
	$candidates | where { |p| ($p | is-not-empty) and ($p | path exists) } | _first_or_null
}

### ================================
### SHELL ALIASES
### ================================

alias wh = which;
alias show = start .;
alias brw = lynx -use_mouse=on -nobrowse=on -nopause=on -show_cursor=off;
def --wrapped man [...args: string] { if (_is_windows) { ^wsl man ...$args } else { ^man ...$args } }
alias wman = win-man;
alias uman = unix-man;
alias mandoc = unix-man;
def --env Goto-Home [] { cd ($env.HOME? | default ($env.USERPROFILE? | default "~")) }
def --env Goto-OneDrive [] { cd ($env.ONEDRIVE? | default ([$env.USERPROFILE? | default "~", "OneDrive"] | path join)) }
def --env Goto-Desktop [] { cd ($env.DESKTOP? | default ([$env.USERPROFILE? | default "~", "Desktop"] | path join)) }
def --env Goto-Documents [] { cd ($env.DOCUMENTS? | default ([$env.USERPROFILE? | default "~", "Documents"] | path join)) }
def --env Goto-Workspace [] { cd ($env.WORKSPACE? | default ([$env.USERPROFILE? | default "~", "Workspace"] | path join)) }
def --env Goto-Images [] { cd ($env.IMAGES? | default ([$env.USERPROFILE? | default "~", "Pictures"] | path join)) }
def --env Goto-Downloads [] { cd ($env.DOWNLOADS? | default ([$env.USERPROFILE? | default "~", "Downloads"] | path join)) }
def --env Goto-Virtual-Store [] { cd ($env.VIRTUAL_STORE? | default ([$env.LOCALAPPDATA? | default "~", "VirtualStore"] | path join)) }
def --env Goto-FASM-Store [] { cd ($env.FASM_STORE? | default ([$env.LOCALAPPDATA? | default "~", "VirtualStore", "Program Files", "FASM"] | path join)) }
def --env Goto-Machine [] { cd ($env.SYSTEM32? | default "C:\\Windows\\System32") }
def --env Goto-Msys [] { let m = ($env._MSYS_HOME? | default ""); cd (if ($m | is-not-empty) { $m } else { "C:\\msys64" }) }
alias Goto-User = Goto-Home;
def Show-Explorer [] { ^explorer.exe . }
def Show-Home [] { ^explorer.exe ($env.HOME? | default ($env.USERPROFILE? | default "~")) }
def Show-OneDrive [] { ^explorer.exe ($env.ONEDRIVE? | default ([$env.USERPROFILE? | default "~", "OneDrive"] | path join)) }
def Show-Desktop [] { ^explorer.exe ($env.DESKTOP? | default ([$env.USERPROFILE? | default "~", "Desktop"] | path join)) }
def Show-Documents [] { ^explorer.exe ($env.DOCUMENTS? | default ([$env.USERPROFILE? | default "~", "Documents"] | path join)) }
def Show-Workspace [] { ^explorer.exe ($env.WORKSPACE? | default ([$env.USERPROFILE? | default "~", "Workspace"] | path join)) }
def Show-Images [] { ^explorer.exe ($env.IMAGES? | default ([$env.USERPROFILE? | default "~", "Pictures"] | path join)) }
def Show-Downloads [] { ^explorer.exe ($env.DOWNLOADS? | default ([$env.USERPROFILE? | default "~", "Downloads"] | path join)) }
def Show-Virtual-Store [] { ^explorer.exe ($env.VIRTUAL_STORE? | default ([$env.LOCALAPPDATA? | default "~", "VirtualStore"] | path join)) }
def Show-FASM-Store [] { ^explorer.exe ($env.FASM_STORE? | default ([$env.LOCALAPPDATA? | default "~", "VirtualStore", "Program Files", "FASM"] | path join)) }
def Show-Machine [] { ^explorer.exe ($env.SYSTEM32? | default "C:\\Windows\\System32") }
def Show-Msys [] { let m = ($env._MSYS_HOME? | default ""); ^explorer.exe (if ($m | is-not-empty) { $m } else { "C:\\msys64" }) }
alias Show-User = Show-Home;

def --wrapped personal-server [...rest] {
	let ip = ($env.PERSONAL_SERVER_IP? | default "")
	if ($ip | is-empty) {
		_ui_err "PERSONAL_SERVER_IP não definida (configure no Vault ou variável de ambiente)."
		return
	}
	let user = ($env.PERSONAL_SERVER_USER? | default "ubuntu")
	let key = (resolve-vault-ssh-key ($env.PERSONAL_SERVER_KEY? | default "") "personal-server.key")
	if ($key | is-not-empty) {
		$env.PERSONAL_SERVER_KEY = $key
		ssh -i $key $"($user)@($ip)" ...$rest
	} else {
		ssh $"($user)@($ip)" ...$rest
	}
}

def --wrapped venture-server [...rest] {
	let ip = ($env.VENTURE_SERVER_IP? | default "")
	if ($ip | is-empty) {
		_ui_err "VENTURE_SERVER_IP não definida (configure no Vault ou variável de ambiente)."
		return
	}
	let user = ($env.VENTURE_SERVER_USER? | default "ubuntu")
	let key = (resolve-vault-ssh-key ($env.VENTURE_SERVER_KEY? | default "") "venture-server.key")
	if ($key | is-not-empty) {
		$env.VENTURE_SERVER_KEY = $key
		ssh -i $key $"($user)@($ip)" ...$rest
	} else {
		ssh $"($user)@($ip)" ...$rest
	}
}

def _emacs_server_file [] {
	let env_srv = ($env.EMACS_SERVER_FILE? | default ($env.EMACS_SOCKET_NAME? | default ""))
	if ($env_srv | is-not-empty) { return $env_srv }
	let base_home = ($env.HOME? | default ($env.USERPROFILE? | default "~"))
	[$base_home, ".emacs.d", "var", "server", "auth", "server"] | path join
}

def _emacs_init_dir [] {
	let base_home = ($env.HOME? | default ($env.USERPROFILE? | default "~"))
	[$base_home, ".emacs.d"] | path join
}

def ek [] {
	let srv = (_emacs_server_file)
	mut graceful = false
	if ($srv | path exists) and (which emacsclient | is-not-empty) {
		let res = (try { do { ^emacsclient --server-file $srv --eval "(kill-emacs)" } | complete } catch { { exit_code: 1 } })
		if $res.exit_code == 0 {
			$graceful = true
			sleep 300ms
		}
	}
	if (_is_windows) {
		if not $graceful or ((do { ^tasklist /FI "IMAGENAME eq emacs.exe" } | complete).stdout | str contains "emacs.exe") {
			try { do { ^taskkill /IM emacs.exe /F } | complete | ignore }
		}
	} else if not $graceful {
		try { do { ^pkill -f emacs } | complete | ignore }
	}
	if ($srv | path exists) { try { rm -f $srv } }
}

def es [] {
	let srv = (_emacs_server_file)
	if ($srv | path exists) and (which emacsclient | is-not-empty) {
		let probe = (try { do { ^emacsclient --server-file $srv --eval "t" } | complete } catch { { exit_code: 1 } })
		if $probe.exit_code != 0 {
			try { rm -f $srv }
		}
	}
	let init_dir = (_emacs_init_dir)
	_win_start_gui "runemacs" ["--no-site-file", "--fg-daemon", "--init-directory", $init_dir] --hidden
}

def er [] {
	try { ek }
	es
}

def --wrapped ec [...rest: string] {
	let srv = (_emacs_server_file)
	let init_dir = (_emacs_init_dir)
	if (which emacsclientw | is-not-empty) {
		let args = if ($rest | is-empty) {
			["--create-frame", "--no-wait", "--server-file", $srv, "--alternate-editor", ""]
		} else {
			["--create-frame", "--server-file", $srv, "--alternate-editor", ""] | append $rest
		}
		^emacsclientw ...$args
	} else if (which runemacs | is-not-empty) {
		_win_start_gui "runemacs" (["--no-site-file", "--init-directory", $init_dir] | append $rest)
	} else {
		_ui_err "emacs not found."
	}
}

def --wrapped oe [...rest: string] {
	let srv = (_emacs_server_file)
	let init_dir = (_emacs_init_dir)
	let target = if ($rest | is-empty) { ["."] } else { $rest }
	if (which emacsclientw | is-not-empty) {
		^emacsclientw --create-frame --no-wait --server-file $srv --alternate-editor "" ...$target
	} else if (which runemacs | is-not-empty) {
		_win_start_gui "runemacs" (["--no-site-file", "--init-directory", $init_dir] | append $target)
	} else {
		_ui_err "emacs not found."
	}
}

alias emacs-kill = ek;
alias emacs-start = es;
alias emacs-restart = er;
alias emacs-client = ec;
alias emacs-open = oe;
alias clr = clear;
alias .. = cd ..;
alias ... = cd ../..;
alias .... = cd ../../..;
def --env ~ [] { cd ($env.HOME? | default ($env.USERPROFILE? | default "~")) }
def poweroff [] { if (_is_windows) { ^shutdown.exe /s /t 0 } else { ^poweroff } }
def reboot [] { if (_is_windows) { ^shutdown.exe /r /t 0 } else { ^reboot } }
def --env --wrapped z [...rest] {
	if ($rest | is-empty) {
		cd ($env.USERPROFILE? | default ($env.HOME? | default "~"))
	} else if (which zoxide | is-not-empty) {
		let target = (do { ^zoxide query --exclude $env.PWD ...$rest } | complete)
		if $target.exit_code == 0 and ($target.stdout | str trim | is-not-empty) {
			cd ($target.stdout | str trim)
		} else {
			cd ($rest | first)
		}
	} else {
		cd ($rest | first)
	}
}
def --env --wrapped zi [...rest] {
	if (which zoxide | is-not-empty) {
		let target = (do { ^zoxide query -i ...$rest } | complete)
		if $target.exit_code == 0 and ($target.stdout | str trim | is-not-empty) {
			cd ($target.stdout | str trim)
		}
	}
}
def --wrapped emacs-nw [...rest] {
	if (which emacs | is-not-empty) {
		^emacs --no-site-file -nw ...$rest
	} else if (which emacs.exe | is-not-empty) {
		^emacs.exe --no-site-file -nw ...$rest
	} else {
		_ui_err "emacs not found."
	}
}
def --wrapped emacs-open-nw [...rest] {
	let target = if ($rest | is-empty) { ["."] } else { $rest }
	emacs-nw ...$target
}
alias en = emacs-nw;
alias enw = emacs-nw;
alias oen = emacs-open-nw;
alias oenw = emacs-open-nw;
alias open-emacs-nw = emacs-open-nw;

def emacs-eshell [dir?: string] {
	let target_dir = if ($dir | is-empty) { "." } else { $dir }
	let full_dir = if ($target_dir | path exists) { ($target_dir | path expand | str replace -a '\' '/') } else { "." }
	let safe_dir = ($full_dir | str replace -a '"' '\"')
	let eval_expr = '(progn (cd "' + $safe_dir + '/")(aweshell/new))'
	let srv = (_emacs_server_file)
	let init_dir = (_emacs_init_dir)
	if (which emacsclientw | is-not-empty) {
		^emacsclientw --create-frame --no-wait --server-file $srv --alternate-editor "" --eval $eval_expr
	} else if (which runemacs | is-not-empty) {
		_win_start_gui "runemacs" ["--no-site-file", "--init-directory", $init_dir, "--eval", $eval_expr]
	} else {
		_ui_err "emacs not found."
	}
}
alias open-eshell = emacs-eshell;
alias oes = emacs-eshell;
alias esh = emacs-eshell;
def open-vlc [...args: string] {
	_win_start_gui "vlc" $args
}
alias ov = open-vlc;

def open-mpv [...args: string] {
	if ($args | is-empty) {
		^mpv .
	} else {
		^mpv ...$args
	}
}
alias om = open-mpv;

def open-wireshark [...args: string] {
	_win_start_gui "wireshark" $args
}
alias open-shark = open-wireshark;
alias os = open-wireshark;

def open-firefox [...args: string] {
	_win_start_gui "firefox" $args
}
alias of = open-firefox;

def open-browser [...args: string] {
	let candidates = [
		"google-chrome", "google-chrome-stable", "chrome",
		"brave-browser", "brave",
		"chromium", "chromium-browser",
		"microsoft-edge", "msedge",
		"firefox"
	]
	mut chosen = ""
	for b in $candidates {
		if (which $b | is-not-empty) {
			$chosen = $b
			break
		}
	}
	if ($chosen | is-empty) {
		let paths = [
			"C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe",
			"C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe",
			(if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Google", "Chrome", "Application", "chrome.exe"] | path join } else { "" }),
			"C:\\Program Files\\BraveSoftware\\Brave-Browser\\Application\\brave.exe",
			"C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe",
			"C:\\Program Files\\Mozilla Firefox\\firefox.exe"
		]
		for p in $paths {
			if ($p | is-not-empty) and ($p | path exists) {
				$chosen = $p
				break
			}
		}
	}
	if ($chosen | is-not-empty) {
		_win_start_gui $chosen $args
	} else {
		_ui_err "Nenhum navegador suportado encontrado."
	}
}
alias open-web = open-browser;
alias ow = open-browser;

def open-onlyoffice [...args: string] {
	mut bin = ""
	for b in ["onlyoffice-desktopeditors", "desktopeditors"] {
		if (which $b | is-not-empty) { $bin = $b; break }
	}
	if ($bin | is-empty) and ("C:\\Program Files\\ONLYOFFICE\\DesktopEditors\\DesktopEditors.exe" | path exists) {
		$bin = "C:\\Program Files\\ONLYOFFICE\\DesktopEditors\\DesktopEditors.exe"
	}
	if ($bin | is-not-empty) {
		_win_start_gui $bin $args
	} else {
		_ui_err "OnlyOffice não encontrado."
	}
}
alias oo = open-onlyoffice;

def open-libreoffice [...args: string] {
	mut bin = ""
	for b in ["libreoffice", "soffice"] {
		if (which $b | is-not-empty) { $bin = $b; break }
	}
	if ($bin | is-empty) and ("C:\\Program Files\\LibreOffice\\program\\soffice.exe" | path exists) {
		$bin = "C:\\Program Files\\LibreOffice\\program\\soffice.exe"
	}
	if ($bin | is-not-empty) {
		_win_start_gui $bin $args
	} else {
		_ui_err "LibreOffice não encontrado."
	}
}
alias ol = open-libreoffice;

def open-terminal [...args: string] {
	if (which wt.exe | is-not-empty) or (which wt | is-not-empty) {
		_win_start_gui "wt.exe" $args
	} else {
		_win_start_gui "pwsh.exe" $args
	}
}
alias ot = open-terminal;

def open-thunderbird [...args: string] {
	mut bin = if (which thunderbird | is-not-empty) { "thunderbird" } else { "" }
	if ($bin | is-empty) and ("C:\\Program Files\\Mozilla Thunderbird\\thunderbird.exe" | path exists) {
		$bin = "C:\\Program Files\\Mozilla Thunderbird\\thunderbird.exe"
	}
	if ($bin | is-not-empty) {
		_win_start_gui $bin $args
	} else {
		_ui_err "Thunderbird não encontrado."
	}
}
alias open-mail = open-thunderbird;
alias omail = open-thunderbird;
alias oth = open-thunderbird;

alias open-emacs = oe;
alias open-code = code .;
alias oc = code .;
alias open-codium = codium .;
alias ocm = codium .;
alias open-zed = zed .;
alias oz = zed .;
def open-antigravity [...args: string] {
	let target = if ($args | is-empty) { ["."] } else { $args }
	let local_exe = if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Programs", "Antigravity IDE", "Antigravity IDE.exe"] | path join } else { "" }
	let bin = if ($local_exe | is-not-empty) and ($local_exe | path exists) { $local_exe } else { "antigravity-ide" }
	_win_start_gui $bin $target --hidden
}
alias open-ant = open-antigravity;
alias oa = open-antigravity;
def ant [...args: string] {
	if ($args | is-empty) {
		let local_exe = if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Programs", "Antigravity IDE", "Antigravity IDE.exe"] | path join } else { "" }
		let bin = if ($local_exe | is-not-empty) and ($local_exe | path exists) { $local_exe } else { "antigravity-ide" }
		_win_start_gui $bin [] --hidden
	} else {
		open-antigravity ...$args
	}
}

def open-kate [...args: string] {
	let target = if ($args | is-empty) { ["."] } else { $args }
	_win_start_gui "kate" $target --hidden
}
alias ok = open-kate;

def open-geany [...args: string] {
	let target = if ($args | is-empty) { ["."] } else { $args }
	_win_start_gui "geany" $target --hidden
}
alias og = open-geany;

def --wrapped open-helix [...rest] {
	let target = if ($rest | is-empty) { ["."] } else { $rest }
	if (which hx | is-not-empty) {
		^hx ...$target
	} else if (which hx.exe | is-not-empty) {
		^hx.exe ...$target
	} else {
		_ui_err "hx não encontrado."
	}
}
alias open-hx = open-helix;
alias oh = open-helix;
alias h = open-helix;

def --wrapped editor [...rest] {
	let target = if ($rest | is-empty) { ["."] } else { $rest }
	if (which nvim | is-not-empty) {
		^nvim ...$target
	} else if (which hx | is-not-empty) {
		^hx ...$target
	} else if (which vim | is-not-empty) {
		^vim ...$target
	} else if (which emacs | is-not-empty) {
		^emacs --no-site-file -nw ...$target
	} else if (which emacs.exe | is-not-empty) {
		^emacs.exe --no-site-file -nw ...$target
	} else {
		notepad.exe ...$target
	}
}
alias e = editor;

def open-smart [...args: string] {
	if ($args | is-empty) {
		_ui_warn "Uso: o <arquivo|diretorio|url>"
		return
	}
	for target in $args {
		if ($target | str starts-with "http://") or ($target | str starts-with "https://") {
			let pw = (_win_pwsh)
			^$pw -NoProfile -Command $"Start-Process (_ps_quote $target)"
		} else if ($target | path exists) and ($target | path type) == "dir" {
			explorer.exe $target
		} else {
			let doc_exts = [".pdf", ".epub", ".djvu", ".sqlite", ".sqlite3", ".db", ".org", ".md", ".txt", ".tex", ".el", ".sh", ".py", ".c", ".h", ".rs", ".go", ".js", ".ts", ".json", ".yaml", ".yml", ".toml", ".xml", ".csv", ".log", ".diff", ".patch", ".zip", ".tar", ".gz", ".xz", ".7z"]
			let ext = ($target | path parse | get -o extension | default "" | str lowercase)
			let dot_ext = $".($ext)"
			if ($doc_exts | any { |e| $e == $dot_ext }) and (which emacsclientw | is-not-empty) {
				let srv = (_emacs_server_file)
				_win_start_gui "emacsclientw" ["--server-file", $srv, "--no-wait", $target] --hidden
			} else {
				let pw = (_win_pwsh)
				^$pw -NoProfile -Command $"Start-Process (_ps_quote $target)"
			}
		}
	}
}
alias o = open-smart;

def --env take [dir: string] {
	mkdir $dir
	cd $dir
}
alias take-dir = take;
alias mkcd = take;

def --env cd-git-root [] {
	let git_bin = (get-git-cmd)
	let res = (do { ^$git_bin rev-parse --show-toplevel } | complete)
	let root = ($res.stdout | str trim)
	if $res.exit_code == 0 and ($root | is-not-empty) {
		cd $root
	} else {
		_ui_err "Não está dentro de um repositório git."
	}
}
alias cdb = cd-git-root;

def hist [term?: string] {
	if ($term | is-empty) {
		history | last 30
	} else {
		history | where command =~ $term
	}
}
alias hg = hist;

def --wrapped _archive-dispatch [ps_func: string, sh_func: string, preset_format: string, ...rest] {
	let all_args = (if ($preset_format | is-not-empty) { ["-f", $preset_format] | append $rest } else { $rest })
	if $nu.os-info.name == "windows" {
		let pwsh_exe = (if (which pwsh | is-not-empty) { "pwsh" }  else { "" })
		if ($pwsh_exe | is-empty) {
			_ui_err $"PowerShell não encontrado para executar ($sh_func) no Windows."
			error make { msg: $"PowerShell não encontrado para executar ($sh_func) no Windows." }
		}
		let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
		let candidates = [
			(if ($env.SHELL_REPO_DIR? | is-not-empty) { [$env.SHELL_REPO_DIR, "target", "windows", "powershell", "lib", "archive.ps1"] | path join } else { "" }),
			(if ($env.XDG_DATA_HOME? | is-not-empty) { [$env.XDG_DATA_HOME, "shell", "target", "windows", "powershell", "lib", "archive.ps1"] | path join } else { "" }),
			(if ($user_home | is-not-empty) { [$user_home, ".local", "share", "shell", "target", "windows", "powershell", "lib", "archive.ps1"] | path join } else { "" }),
			(if ($user_home | is-not-empty) { [$user_home, ".config", "shell", "target", "windows", "powershell", "lib", "archive.ps1"] | path join } else { "" }),
			(if ($user_home | is-not-empty) { [$user_home, ".shell", "target", "windows", "powershell", "lib", "archive.ps1"] | path join } else { "" }),
			'C:\Program Files\Shell\target\windows\powershell\lib\archive.ps1'
		]
		let ps1_path = ($candidates | where { |p| ($p | is-not-empty) and ($p | path exists) } | _first_or_null | default "")
		let loader = (if ($ps1_path | is-not-empty) {
			let escaped_ps1 = ($ps1_path | str replace -a "'" "''")
			$". '($escaped_ps1)'"
		} else {
			let sq = "'"
			['if ($PROFILE -and (Test-Path -LiteralPath $PROFILE)) { . $PROFILE }; if (-not (Get-Command ', $sq, $ps_func, $sq, ' -ErrorAction SilentlyContinue)) { [Console]::Error.WriteLine(', $sq, 'Módulo target/windows/powershell/lib/archive.ps1 não encontrado.', $sq, '); exit 1 }'] | str join ""
		})
		let quoted_args = ($all_args | each { |item|
			let escaped = (($item | into string) | str replace -a "'" "''")
			$"'($escaped)'"
		} | str join " ")
		let invocation = (if ($quoted_args | is-not-empty) { $"($ps_func) ($quoted_args)" } else { $ps_func })
		let ps_exit_guard = 'if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 }'
		^$pwsh_exe -NoProfile -ExecutionPolicy Bypass -Command $"& { ($loader); ($invocation); ($ps_exit_guard) }"
	} else {
		let user_home = ($env.HOME? | default "")
		let candidates = [
			($env.SHELL_REPO_DIR? | default ""),
			"/usr/local/share/shell",
			(if ($user_home | is-not-empty) { [$user_home, ".local", "share", "shell"] | path join } else { "" }),
			(if ($user_home | is-not-empty) { [$user_home, ".config", "shell"] | path join } else { "" }),
			(if ($user_home | is-not-empty) { [$user_home, ".shell"] | path join } else { "" })
		]
		let repo = ($candidates | where { |p| ($p | is-not-empty) and ([$p, "library", "functions", "archive.sh"] | path join | path exists) } | _first_or_null | default "")
		if ($repo | is-empty) {
			_ui_err "Módulo library/functions/archive.sh não encontrado."
			error make { msg: "Módulo library/functions/archive.sh não encontrado." }
		}
		let runner = (if (which zsh | is-not-empty) { "zsh" } else if (which bash | is-not-empty) { "bash" } else { "sh" })
		^$runner -c '_repo="$1"; _fn="$2"; shift 2; [ -f "${_repo}/core/ui.sh" ] && . "${_repo}/core/ui.sh" 2> "/dev/null" || true; . "${_repo}/library/functions/archive.sh"; "${_fn}" "$@"' _ $repo $sh_func ...$all_args
	}
}

def --wrapped _mkar-dispatch [preset_format: string, ...rest] {
	_archive-dispatch "Invoke-MakeArchive" "make-archive" $preset_format ...$rest
}

def --wrapped extract-archive [...rest] { _archive-dispatch "Invoke-ExtractArchive" "extract-archive" "" ...$rest }
def --wrapped extract [...rest] { _archive-dispatch "Invoke-ExtractArchive" "extract-archive" "" ...$rest }
def --wrapped x [...rest] { _archive-dispatch "Invoke-ExtractArchive" "extract-archive" "" ...$rest }
def --wrapped make-archive [...rest] { _mkar-dispatch "" ...$rest }
def --wrapped mkar [...rest] { _mkar-dispatch "" ...$rest }
def --wrapped mkzip [...rest] { _mkar-dispatch "zip" ...$rest }
def --wrapped mktar [...rest] { _mkar-dispatch "tar" ...$rest }
def --wrapped mktgz [...rest] { _mkar-dispatch "tgz" ...$rest }
def --wrapped mktxz [...rest] { _mkar-dispatch "txz" ...$rest }
def --wrapped mktbz2 [...rest] { _mkar-dispatch "tbz2" ...$rest }
def --wrapped mktzst [...rest] { _mkar-dispatch "tzst" ...$rest }
def --wrapped mktlz4 [...rest] { _mkar-dispatch "tlz4" ...$rest }
def --wrapped mktbr [...rest] { _mkar-dispatch "tbr" ...$rest }
def --wrapped mktlz [...rest] { _mkar-dispatch "tlz" ...$rest }
def --wrapped mktlzma [...rest] { _mkar-dispatch "tlzma" ...$rest }
def --wrapped mktlzo [...rest] { _mkar-dispatch "tlzo" ...$rest }
def --wrapped mktZ [...rest] { _mkar-dispatch "tZ" ...$rest }
def --wrapped mktz [...rest] { _mkar-dispatch "tZ" ...$rest }

def --env path-front [dir: string] {
	if ($dir | path exists) {
		$env.PATH = ($env.PATH | prepend $dir | uniq)
	}
}
def --env path-back [dir: string] {
	if ($dir | path exists) {
		$env.PATH = ($env.PATH | append $dir | uniq)
	}
}
def --env path-dedup [] {
	$env.PATH = ($env.PATH | uniq)
}

def --wrapped delta [...rest] {
	if (which delta | is-not-empty) {
		^delta ...$rest
	} else if (which git-delta | is-not-empty) {
		^git-delta ...$rest
	}
}

def --wrapped r [...rest] {
	if (which rg | is-not-empty) {
		if (is-terminal --stdout) {
			^rg --smart-case ...$rest
		} else {
			^rg --smart-case --color=never ...$rest
		}
	} else {
		find ...$rest
	}
}
def --wrapped g [...rest] {
	r ...$rest
}
def --wrapped _shell_eza [flags: list<string>, ...rest] {
	if (is-terminal --stdout) {
		^eza ...$flags --icons=auto --group-directories-first ...$rest
	} else {
		^eza ...$flags --icons=never --color=never --group-directories-first ...$rest
	}
}
def --wrapped l [...rest] {
	if (which eza | is-not-empty) {
		_shell_eza [] ...$rest
	} else {
		ls ...$rest
	}
}
def --wrapped ll [...rest] {
	if (which eza | is-not-empty) {
		_shell_eza [-la --git] ...$rest
	} else {
		ls -l ...$rest
	}
}
def --wrapped la [...rest] {
	if (which eza | is-not-empty) {
		_shell_eza [-a] ...$rest
	} else {
		ls -a ...$rest
	}
}
def --wrapped lt [...rest] {
	if (which eza | is-not-empty) {
		_shell_eza [--tree] ...$rest
	} else {
		ls ...$rest
	}
}
def --wrapped lr [...rest] {
	if (which eza | is-not-empty) {
		_shell_eza [-R] ...$rest
	} else {
		ls ...$rest
	}
}
def --wrapped lar [...rest] {
	if (which eza | is-not-empty) {
		_shell_eza [-aR] ...$rest
	} else {
		ls -a ...$rest
	}
}
def --wrapped llr [...rest] {
	if (which eza | is-not-empty) {
		_shell_eza [-laR --git] ...$rest
	} else {
		ls -l ...$rest
	}
}
def --wrapped c [...rest] {
	if (which bat | is-not-empty) {
		if (is-terminal --stdout) {
			^bat --paging=never ...$rest
		} else {
			^bat --plain --color=never --paging=never ...$rest
		}
	} else {
		open ...$rest
	}
}
def --wrapped b [...rest] {
	if (which bat | is-not-empty) {
		if (is-terminal --stdout) {
			^bat ...$rest
		} else {
			^bat --plain --color=never --paging=never ...$rest
		}
	} else {
		open ...$rest
	}
}
def --wrapped f [...rest] {
	if (which fd | is-not-empty) {
		if (is-terminal --stdout) {
			^fd ...$rest
		} else {
			^fd --color=never ...$rest
		}
	} else {
		find ...$rest
	}
}
def --wrapped ff [...rest] {
	if (which fd | is-not-empty) {
		if (is-terminal --stdout) {
			^fd --hidden --no-ignore ...$rest
		} else {
			^fd --hidden --no-ignore --color=never ...$rest
		}
	} else {
		find ...$rest
	}
}
def --wrapped d [...rest] {
	if (which dust | is-not-empty) {
		if (is-terminal --stdout) {
			^dust ...$rest
		} else {
			with-env { NO_COLOR: "1" } { ^dust ...$rest }
		}
	} else {
		ls ...$rest
	}
}
def --wrapped p [...rest] {
	if (which procs | is-not-empty) {
		if (is-terminal --stdout) {
			^procs ...$rest
		} else {
			with-env { NO_COLOR: "1" } { ^procs --color disable ...$rest }
		}
	} else {
		ps
	}
}
def --wrapped pst [...rest] {
	if (which procs | is-not-empty) {
		if (is-terminal --stdout) {
			^procs --tree ...$rest
		} else {
			with-env { NO_COLOR: "1" } { ^procs --tree --color disable ...$rest }
		}
	} else {
		ps
	}
}
def --wrapped t [...rest] {
	if (which btm | is-not-empty) {
		^btm ...$rest
	} else {
		ps
	}
}

### ================================
### UNIVERSAL RUNTIME & AGY DISPATCH
### ================================

def _runtime_normalize [mode?: string] {
	let m = ($mode | default ($env.SHELL_RUNTIME? | default "auto") | str lowercase)
	if ($m in ["auto", "native"]) {
		"native"
	} else if ($m == "compat") {
		"msys2"
	} else if ($m == "container") {
		if (which wsl.exe | is-not-empty) {
			"wsl"
		} else if (which podman | is-not-empty) {
			"podman"
		} else if (which docker | is-not-empty) {
			"docker"
		} else {
			"wsl"
		}
	} else if ($m == "vm") {
		if (which wsl.exe | is-not-empty) {
			"wsl"
		} else if ($env.HYPERV_HOST_IP? | default "" | is-not-empty) {
			"hyperv"
		} else {
			"wsl"
		}
	} else {
		""
	}
}

def --wrapped agy-native [...rest] {
	^agy ...$rest
}

def --wrapped agy-wsl [...rest] {
	let win_pwd = ($env.PWD | str trim)
	^wsl.exe --cd $win_pwd -- agy ...$rest
}

def --wrapped runtime-exec [...rest] {
	mut mode = ""
	mut args_list = $rest
	if ($args_list | length) > 0 {
		let first = ($args_list | get 0)
		if ($first | str starts-with "-m=") or ($first | str starts-with "--mode=") {
			$mode = ($first | split row -n 2 "=" | get 1)
			$args_list = ($args_list | skip 1)
		} else if ($args_list | length) >= 2 and ($first == "-m" or $first == "--mode") {
			$mode = ($args_list | get 1)
			$args_list = ($args_list | skip 2)
		}
	}
	if ($args_list | length) > 0 and ($args_list | get 0) == "--" {
		$args_list = ($args_list | skip 1)
	}
	if ($args_list | is-empty) {
		error make { msg: "Uso: runtime-exec [-m <auto|native|compat|container|vm>] <comando> [args...]" }
	}
	let eff = if ($mode | is-not-empty) { $mode } else { ($env.SHELL_RUNTIME? | default "auto") }
	let res = (_runtime_normalize $eff)
	if ($res | is-empty) {
		error make { msg: $"Modo de runtime inválido '($eff)'." }
	}
	let bin = ($args_list | get 0)
	let cmd_rest = ($args_list | skip 1)
	if $res == "wsl" {
		^wsl.exe --cd ($env.PWD | str trim) -- $bin ...$cmd_rest
	} else if ($res in ["podman", "docker"]) {
		let ct = ($env.RUNTIME_CONTAINER_NAME? | default "dev")
		let img = ($env.RUNTIME_CONTAINER_IMAGE? | default "debian:stable")
		let st = (try { do { ^$res container inspect -f '{{.State.Running}}' $ct } | complete | get stdout | str trim } catch { "" })
		if $st == "true" {
			^$res exec -it $ct $bin ...$cmd_rest
		} else {
			^$res run --rm -it -v $"($env.PWD):/work" -w /work $img $bin ...$cmd_rest
		}
	} else if $res == "hyperv" {
		if ($env.HYPERV_HOST_IP? | is-not-empty) and ($env.HYPERV_HOST_USER? | is-not-empty) {
			^ssh $"($env.HYPERV_HOST_USER)@($env.HYPERV_HOST_IP)" $bin ...$cmd_rest
		} else {
			error make { msg: "Backend hyperv sem HYPERV_HOST_IP/HYPERV_HOST_USER configurado." }
		}
	} else if $res == "msys2" {
		let sh = (get-msys-shell)
		if ($sh | is-not-empty) {
			let cmd_line = ([$bin] | append $cmd_rest | each { |a| "'" + ($a | str replace -a "'" "'\\''") + "'" } | str join " ")
			^$sh -lc $cmd_line
		} else {
			^$bin ...$cmd_rest
		}
	} else {
		^$bin ...$cmd_rest
	}
}
alias rt = runtime-exec;

def --wrapped agy-container [...rest] {
	runtime-exec -m container -- agy ...$rest
}
alias agy-ct = agy-container;

def --wrapped agy-compat [...rest] {
	runtime-exec -m compat -- agy ...$rest
}
alias agy-cp = agy-compat;

def --wrapped agy-bhyve [...rest] {
	runtime-exec -m vm -- agy ...$rest
}
alias agy-lx = agy-bhyve;

def --env --wrapped runtime [...rest] {
	let action = if ($rest | is-empty) { "status" } else { $rest | first | str lowercase }
	if ($action in ["-h", "--help", "help"]) {
		print "Uso: runtime [auto|native|compat|container|vm|status|exec <cmd>...]"
		return
	}
	if ($action == "exec") {
		let cmd_rest = ($rest | skip 1)
		runtime-exec ...$cmd_rest
		return
	}
	if ($action == "status") {
		let cur = ($env.SHELL_RUNTIME? | default "auto")
		let res = (_runtime_normalize $cur)
		print $"Runtime configurado: ($cur)\nSistema operacional: ($nu.os-info.name)\nBackend resolvido:   ($res)\nModos válidos:       auto, native, compat, container, vm"
		return
	}
	let norm = (_runtime_normalize $action)
	if ($norm | is-empty) {
		error make { msg: $"Modo de runtime inválido '($action)'. Use 'auto', 'native', 'compat', 'container' ou 'vm'." }
	}
	$env.SHELL_RUNTIME = ($action | str lowercase)
}

def --wrapped agy [...rest] {
	let res = (_runtime_normalize)
	if ($res == "wsl") {
		agy-wsl ...$rest
	} else if ($res in ["podman", "docker"]) {
		let ct = ($env.RUNTIME_CONTAINER_NAME? | default "dev")
		let img = ($env.RUNTIME_CONTAINER_IMAGE? | default "debian:stable")
		let st = (try { do { ^$res container inspect -f '{{.State.Running}}' $ct } | complete | get stdout | str trim } catch { "" })
		if $st == "true" {
			^$res exec -it $ct agy ...$rest
		} else {
			^$res run --rm -it -v $"($env.PWD):/work" -w /work $img agy ...$rest
		}
	} else if $res == "hyperv" {
		if ($env.HYPERV_HOST_IP? | is-not-empty) and ($env.HYPERV_HOST_USER? | is-not-empty) {
			^ssh $"($env.HYPERV_HOST_USER)@($env.HYPERV_HOST_IP)" agy ...$rest
		} else {
			error make { msg: "Backend hyperv sem HYPERV_HOST_IP/HYPERV_HOST_USER configurado." }
		}
	} else {
		agy-native ...$rest
	}
}

alias a = agy;

alias agy-continue = agy -c;
alias agyc = agy -c;
alias agyr = agy -c;
alias agy-return = agy -c;

alias agy-auto = agy --dangerously-skip-permissions;
alias agy-danger = agy --dangerously-skip-permissions;
alias agya = agy --dangerously-skip-permissions;
alias agyd = agy --dangerously-skip-permissions;
alias aa = agy --dangerously-skip-permissions;

alias agy-continue-auto = agy -c --dangerously-skip-permissions;
alias agy-continue-danger = agy -c --dangerously-skip-permissions;
alias agyca = agy -c --dangerously-skip-permissions;
alias agycd = agy -c --dangerously-skip-permissions;
alias agyra = agy -c --dangerously-skip-permissions;
alias agyrd = agy -c --dangerously-skip-permissions;
alias agy-return-auto = agy -c --dangerously-skip-permissions;
alias agy-return-danger = agy -c --dangerously-skip-permissions;

### ================================
### VERSION CONTROL ALIASES
### ================================

def --wrapped gs [...rest] { ^git status -sb ...$rest }
def --wrapped gd [...rest] { ^git diff ...$rest }
alias vcs-status = gs;
alias vcs-diff = gd;
def --wrapped gst [...rest] { ^git status ...$rest }
def --wrapped gco [...rest] { ^git checkout ...$rest }
def --wrapped gcb [...rest] { ^git checkout -b ...$rest }
def --wrapped gsw [...rest] { ^git switch ...$rest }
def --wrapped gswc [...rest] { ^git switch -c ...$rest }
def --wrapped gcm [...rest] { ^git commit -m ...$rest }
def --wrapped gaa [...rest] { ^git add --all ...$rest }
def --wrapped gl [...rest] { ^git pull ...$rest }
def --wrapped gp [...rest] { ^git push ...$rest }
def --wrapped glog [...rest] { ^git log --oneline --decorate --graph -n 20 ...$rest }

### ================================
### EMISSAO E UI SEMANTICA
### ================================

def _ui_has_color [--stderr] {
	if ($env.NO_COLOR? | default "" | into string | is-not-empty) { return false }
	if (($env.CLICOLOR? | default "" | into string) == "0") { return false }
	let term = ($env.TERM? | default "" | into string)
	if $term == "dumb" or (($nu.os-info.name != "windows") and ($term | is-empty)) { return false }
	if $stderr { is-terminal --stderr } else { is-terminal --stdout }
}

def _ui_has_icons [--stderr] {
	let colored = if $stderr { _ui_has_color --stderr } else { _ui_has_color }
	if not $colored { return false }
	if ($env.NO_ICONS? | default "" | into string | is-not-empty) { return false }
	if (($env.FORCE_RAW_TTY? | default "" | into string) in ["1" "true" "yes"]) { return false }
	let flags = [
		($env.RAW_TTY? | default "" | into string)
		($env.LC_RAW_TTY? | default "" | into string)
		($env.UNIVERSAL_RAW_TTY? | default "" | into string)
	]
	if ($flags | any { |f| $f in ["0" "false" "no"] }) { return true }
	if ($flags | any { |f| $f in ["1" "true" "yes"] }) { return false }
	let term = ($env.TERM? | default "" | into string)
	if ($term == "linux") or ($term =~ '^(cons25|wvt25|wsvt|vt[0-9])') { return false }
	true
}

def _ui_emit [color: string, glyph: string, plain: string, msg: string, --stderr] {
	let icons = if $stderr { _ui_has_icons --stderr } else { _ui_has_icons }
	let colored = if $stderr { _ui_has_color --stderr } else { _ui_has_color }
	let line = if $icons {
		$"($color)($glyph) (ansi reset)($msg)"
	} else if $colored {
		$"($color)($plain)(ansi reset) ($msg)"
	} else {
		$"($plain) ($msg)"
	}
	if $stderr { print -e $line } else { print $line }
}

def _ui_step [msg: string] { _ui_emit (ansi cyan_bold) "==>" "==>" $msg }
def _ui_sub  [msg: string] { _ui_emit (ansi blue_bold) "  ↳" "  ->" $msg }
def _ui_ok   [msg: string] { _ui_emit (ansi green_bold) "  ✔" "  OK" $msg }
def _ui_warn [msg: string] { _ui_emit (ansi yellow_bold) "  ▲" "  WARN" $msg --stderr }
def _ui_err  [msg: string] { _ui_emit (ansi red_bold) "  ✘" "  FAIL" $msg --stderr }
def _ui_info [msg: string] { _ui_emit (ansi magenta_bold) "  •" "  INFO" $msg }

def _ui_banner [title: string] {
	let sep = "================================================================"
	print ""
	if (_ui_has_color) {
		print $"(ansi cyan_bold)($sep)(ansi reset)"
		print $"(ansi white_bold)  ($title)(ansi reset)"
		print $"(ansi cyan_bold)($sep)(ansi reset)"
	} else {
		print $sep
		print $"  ($title)"
		print $sep
	}
	print ""
}

### ================================
### SHELL FUNCTIONS
### ================================

def upget [] {
	if (which winget | is-empty) {
		_ui_info "Winget não encontrado no sistema."
		return
	}
	_ui_step "Atualizando pacotes via Winget..."
	winget upgrade --all
	_ui_ok "Winget atualizado com sucesso!"
}

def upscp [] {
	if (which scoop | is-empty) {
		_ui_info "Scoop não encontrado no sistema."
		return
	}
	_ui_step "Atualizando pacotes via Scoop..."
	scoop update
	scoop update --all
	_ui_ok "Scoop atualizado com sucesso!"
}

def upcho [] {
	if (which choco | is-empty) {
		_ui_info "Chocolatey não encontrado no sistema."
		return
	}
	_ui_step "Atualizando pacotes via Chocolatey..."
	let pw = "pwsh"
	^$pw -NoProfile -Command "Start-Process choco -ArgumentList 'upgrade all -y' -Verb RunAs -Wait"
	_ui_ok "Chocolatey atualizado com sucesso!"
}

def upwin [] {
	_ui_step "Executando Windows Update com reinicialização automática se necessário..."
	let pw = "pwsh"
	^$pw -NoProfile -Command "Get-WindowsUpdate -AcceptAll -Install -AutoReboot"
	_ui_ok "Windows Update finalizado!"
}
alias update-windows = upwin;

def upsys [] {
	_ui_step "Atualizando gerenciadores de pacotes do sistema..."
	mut found = false
	if (which winget | is-not-empty) {
		$found = true
		upget
	}
	if (which scoop | is-not-empty) {
		$found = true
		upscp
	}
	if (which choco | is-not-empty) {
		$found = true
		upcho
	}
	if not $found {
		_ui_warn "Nenhum gerenciador de pacotes suportado (winget, scoop, choco) encontrado no sistema."
		return
	}
	_ui_ok "Atualização de pacotes do sistema concluída!"
}

def clean-system [...args: string] {
	let sub_args = ($args | str join " ")
	if ($sub_args | str contains "--help") or ($sub_args | str contains "-h") {
		print "Uso: clean-system [opções] (alias: cleansys, sysclean, syscls, clear-system, clearsys)"
		print ""
		print "Limpeza de pacotes órfãos e caches no Windows."
		return
	}
	_ui_step "Executando limpeza de pacotes e caches do sistema..."
	if (which scoop | is-not-empty) {
		_ui_sub "Limpando cache do Scoop..."
		try { ^scoop cache rm '*' }
		try { ^scoop cleanup '*' }
	}
	if (which choco | is-not-empty) {
		_ui_sub "Limpando cache do Chocolatey..."
		let pw = (_win_pwsh)
		try { ^$pw -NoProfile -Command "Start-Process choco -ArgumentList 'cache remove' -Verb RunAs -Wait" }
	}
	_ui_ok "Limpeza do sistema concluída!"
}

def _is_prod_repo [repo: string] {
	let msys_home = ($env._MSYS_HOME? | default "")
	if ($repo | is-empty) or not ($repo | path exists) { return false }
	let norm = (try { ($repo | path expand | str replace -a '\' '/' | str trim -r -c '/' | str lowercase) } catch { ($repo | str replace -a '\' '/' | str trim -r -c '/' | str lowercase) })
	if $norm in ["c:/program files/shell", "/usr/local/share/shell", "/usr/local/share/profile", "/usr/local/share/setup"] {
		return true
	}
	mut bases = []
	for b in [($env.HOME? | default ""), ($env.USERPROFILE? | default ""), $msys_home] {
		if ($b | is-not-empty) and ($b | path exists) {
			let nb = (try { ($b | path expand | str replace -a '\' '/' | str trim -r -c '/' | str lowercase) } catch { "" })
			if ($nb | is-not-empty) and not ($nb in $bases) {
				$bases = ($bases | append $nb)
			}
		}
	}
	let rels = [
		".local/share/profile", ".local/share/shell", ".local/share/setup", ".local/share/vault",
		".config/profile", ".config/shell", ".config/setup", ".config/vault",
		".config/nvim", ".config/helix", ".config/emacs",
		".profile", ".shell", ".setup", ".vault", ".emacs.d", ".vim", "vimfiles",
		"appdata/roaming/helix", "appdata/roaming/.emacs.d", "appdata/local/nvim"
	]
	for base in $bases {
		for rel in $rels {
			if $norm == $"($base)/($rel)" { return true }
		}
	}
	false
}

def _git_pull_resilient [repo: string, --clean-prod] {
	if ($repo | is-empty) or not ([$repo, ".git"] | path join | path exists) { return false }
	let git_bin = (get-git-cmd)
	let numstat = ((do { ^$git_bin -C $repo diff --numstat } | complete).stdout | lines)
	for line in $numstat {
		let cols = ($line | split row "\t")
		if ($cols | length) >= 3 and ($cols | get 0) == "0" and ($cols | get 1) == "0" and (($cols | get 2) | is-not-empty) {
			do { ^$git_bin -C $repo checkout -- ($cols | get 2) } | complete | ignore
		}
	}
	mut has_stash = false
	let st = ((do { ^$git_bin -C $repo status --porcelain --ignore-submodules=all } | complete).stdout | str trim)
	if ($st | is-not-empty) {
		let stash_before = ((do { ^$git_bin -C $repo rev-parse -q --verify refs/stash } | complete).stdout | str trim)
		_ui_warn $"Alterações locais ou arquivos novos detectados em ($repo)."
		_ui_sub "Criando auto-stash defensivo antes da sincronização..."
		let ts = (date now | format date "%s")
		do { ^$git_bin -C $repo stash push -u -m $"autostash-before-update-($ts)" } | complete | ignore
		let stash_after = ((do { ^$git_bin -C $repo rev-parse -q --verify refs/stash } | complete).stdout | str trim)
		if ($stash_after | is-not-empty) and ($stash_before != $stash_after) {
			$has_stash = true
		}
	}
	if ([$repo, ".gitmodules"] | path join | path exists) {
		let stale_subs = (
			(do { ^$git_bin -C $repo diff --raw --ignore-submodules=dirty } | complete).stdout
			| lines
			| where ($it | str starts-with ":160000 160000 ")
			| each { |line| let parts = ($line | split row "\t"); if ($parts | length) >= 2 { $parts | get 1 } else { "" } }
			| where ($it | is-not-empty)
		)
		if ($stale_subs | is-not-empty) {
			let joined = ($stale_subs | str join ", ")
			_ui_warn $"Ponteiros de submódulo desatualizados em ($repo) \(($joined)\): faça commit/push no superprojeto."
		}
	}
	let sync_res = (with-env { GIT_TERMINAL_PROMPT: "0" } {
		let br_res = (do { ^$git_bin -C $repo branch --show-current } | complete)
		let current_branch = ($br_res.stdout | str trim)
		let fetch_res = (do { ^$git_bin -C $repo fetch } | complete)
		if $fetch_res.exit_code != 0 {
			{ ok: false, err: $"($fetch_res.stdout)\n($fetch_res.stderr)" }
		} else if ($current_branch | is-empty) {
			{ ok: true, err: "" }
		} else {
			let up_res = (do { ^$git_bin -C $repo rev-parse --abbrev-ref --symbolic-full-name '@{u}' } | complete)
			let upstream = ($up_res.stdout | str trim)
			if ($upstream | is-empty) {
				{ ok: false, err: $"Branch '($current_branch)' sem upstream configurado." }
			} else {
				let ff_res = (do { ^$git_bin -C $repo merge --ff-only $upstream } | complete)
				if $ff_res.exit_code == 0 {
					{ ok: true, err: "" }
				} else {
					let rb_res = (do { ^$git_bin -C $repo rebase $upstream } | complete)
					if $rb_res.exit_code == 0 {
						{ ok: true, err: "" }
					} else {
						do { ^$git_bin -C $repo rebase --abort } | complete | ignore
						let mg_res = (do { ^$git_bin -C $repo merge --no-edit $upstream } | complete)
						if $mg_res.exit_code == 0 {
							{ ok: true, err: "" }
						} else {
							do { ^$git_bin -C $repo merge --abort } | complete | ignore
							{ ok: false, err: $"($mg_res.stdout)\n($mg_res.stderr)" }
						}
					}
				}
			}
		}
	})
	if $sync_res.ok {
		if $has_stash {
			if $clean_prod {
				_ui_warn "Alterações anômalas em produção isoladas em 'git stash list' (Zero-Dirty preservado)."
			} else {
				let pop_res = (do { ^$git_bin -C $repo stash pop } | complete)
				if $pop_res.exit_code != 0 {
					do { ^$git_bin -C $repo reset --merge } | complete | ignore
					_ui_warn $"Conflito detectado ao restaurar alterações locais em ($repo)."
					_ui_info "Sua versão local foi preservada com segurança em 'git stash list'."
				}
			}
		}
		return true
	}
	_ui_err $"Falha na sincronização Git de ($repo)."
	let err_lines = ($sync_res.err | lines | each { |l| $l | str trim } | where { |l| $l | is-not-empty } | first 6)
	for err_line in $err_lines {
		_ui_warn $err_line
	}
	false
}

def upgit [
	root?: string      # Diretório raiz para busca (padrão: '.')
	--status (-s)      # Audita status de branches, commits divergentes e alterações
	--dry-run (-n)     # Simula a sincronização sem efetuar git pull
	...args: string
] {
	let is_status = $status
	let is_dry = $dry_run
	let target_root = if ($root | is-not-empty) { $root } else { "." }

	let action_title = if ($is_status) { "Auditando status de" } else if ($is_dry) { "Simulando atualização de" } else { "Buscando e atualizando" }
	_ui_step $"($action_title) repositórios Git em: ($target_root)"
	print ""

	let norm_root = ($target_root | str replace -a '\' '/' | str trim -r -c '/')
	let g1 = (try { glob $"($norm_root)/.git" } catch { [] })
	let g2 = (try { glob $"($norm_root)/*/.git" } catch { [] })
	let g3 = (try { glob $"($norm_root)/*/*/.git" } catch { [] })
	let repos = ($g1 | append $g2 | append $g3 | uniq)

	if ($repos | is-empty) {
		_ui_info $"Nenhum repositório Git encontrado em ($target_root) \(profundidade máxima: 3\)."
		return
	}

	let git_bin = (get-git-cmd)
	for repo in $repos {
		let dir = ($repo | path dirname)
		let branch = (do { ^$git_bin -C $dir branch --show-current } | complete).stdout | str trim
		let branch_lbl = if ($branch | is-empty) { "detached" } else { $branch }

		if ($is_status) {
			let st = (do { ^$git_bin -C $dir status -s } | complete).stdout | str trim
			let unpushed = (do { ^$git_bin -C $dir cherry -v } | complete).stdout | str trim
			if ($st | is-not-empty) or ($unpushed | is-not-empty) {
				_ui_warn $"($dir) [($branch_lbl)]: divergências detectadas"
				if ($unpushed | is-not-empty) { _ui_sub "Commits pendentes de push" }
				if ($st | is-not-empty) { print $"  (ansi dark_gray)($st)(ansi reset)" }
			} else {
				_ui_ok $"($dir) [($branch_lbl)]: sincronizado e limpo"
			}
		} else if ($is_dry) {
			_ui_sub $"[DRY-RUN PULL] ($dir) [($branch_lbl)]"
		} else {
			_ui_sub $"Atualizando ($dir)..."
			if (_is_prod_repo $dir) {
				_git_pull_resilient $dir --clean-prod | ignore
			} else {
				_git_pull_resilient $dir | ignore
			}
		}
	}
	print ""
	_ui_ok "Operação Git concluída!"
}

def psgit [
	root?: string      # Diretório raiz para busca (padrão: '.')
	--status (-s)      # Audita commits locais pendentes de envio (cherry -v)
	--dry-run (-n)     # Simula o push sem enviar commits
	...args: string
] {
	let is_status = $status
	let is_dry = $dry_run
	let target_root = if ($root | is-not-empty) { $root } else { "." }

	let action_title = if ($is_status) { "Auditando commits pendentes em" } else if ($is_dry) { "Simulando push de" } else { "Buscando e enviando" }
	_ui_step $"($action_title) repositórios Git em: ($target_root)"
	print ""

	let norm_root = ($target_root | str replace -a '\' '/' | str trim -r -c '/')
	let g1 = (try { glob $"($norm_root)/.git" } catch { [] })
	let g2 = (try { glob $"($norm_root)/*/.git" } catch { [] })
	let g3 = (try { glob $"($norm_root)/*/*/.git" } catch { [] })
	let repos = ($g3 | append $g2 | append $g1 | uniq)

	if ($repos | is-empty) {
		_ui_info $"Nenhum repositório Git encontrado em ($target_root) \(profundidade máxima: 3\)."
		return
	}

	let git_bin = (get-git-cmd)
	for repo in $repos {
		let dir = ($repo | path dirname)
		let unpushed = (do { ^$git_bin -C $dir cherry -v } | complete).stdout | str trim
		let branch = (do { ^$git_bin -C $dir branch --show-current } | complete).stdout | str trim
		let branch_lbl = if ($branch | is-empty) { "detached" } else { $branch }

		if ($unpushed | is-not-empty) {
			if ($is_status) {
				_ui_warn $"($dir) [($branch_lbl)]: commits pendentes de envio"
				print $"  (ansi yellow_bold)($unpushed)(ansi reset)"
			} else if ($is_dry) {
				_ui_sub $"[DRY-RUN PUSH] ($dir) [($branch_lbl)]"
			} else {
				_ui_sub $"Enviando ($dir) [($branch_lbl)]..."
				let res = (do { ^$git_bin -C $dir push } | complete)
				if $res.exit_code == 0 {
					_ui_ok $"($dir): push concluído com sucesso!"
				} else {
					_ui_err $"($dir): falha no push."
				}
			}
		} else {
			if ($is_status) {
				_ui_ok $"($dir) [($branch_lbl)]: nada a enviar"
			} else {
				_ui_ok $"($dir): já atualizado com o remote."
			}
		}
	}
	print ""
	_ui_ok "Operação Push Git concluída!"
}

def sync-extensions [
	--export           # Exporta lista declarativa de extensões
	--status (-s)      # Audita extensões declaradas no manifesto
	--dry-run (-n)     # Simula a sincronização sem modificar o ambiente
	target_arg?: string # Editor alvo (auto, code, codium, antigravity)
	...args: string
] {
	let msys_home = ($env._MSYS_HOME? | default "")
	_ui_step "Sincronizando extensões de IDE declarativas..."
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let candidates = [
		($env.PROFILE_DIR? | default ""),
		(if ($user_home | is-not-empty) { [$user_home, ".local", "share", "profile"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".config", "profile"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".profile"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, "OneDrive", "Documentos", "Profile"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, "Documents", "Profile"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "profile"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".config", "profile"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".profile"] | path join } else { "" })
	]
	let target = ($candidates | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | _first_or_null)

	if ($target | is-not-empty) {
		let action_arg = if $export { "export" } else if $status { "status" } else { "install" }
		let sub_flags = [
			$action_arg,
			(if $dry_run { "--dry-run" } else { null }),
			(if ($target_arg | is-not-empty) { $target_arg } else { null })
		] | compact
		let sub_args = ($sub_flags | append $args | str join " ")

		let sh = (get-msys-shell)
		if ($sh | is-not-empty) {
			let target_fwd = ($target | str replace -a '\' '/')
			let target_posix = if ($target_fwd =~ '^[A-Za-z]:') {
				$"/($target_fwd | str substring 0..<1 | str lowercase)($target_fwd | str substring 2..)"
			} else {
				$target_fwd
			}
			^$sh -c $"MSYS=winsymlinks:nativestrict '($target_posix)/profile.sh' extensions ($sub_args)"
		} else {
			_ui_warn "Ambiente MSYS2/POSIX shell não detectado no PATH."
		}
	} else {
		_ui_info "Repositório do Profile não encontrado."
	}
}

def ensure-vim-junction [vimfiles_dir: string, is_status: bool, is_dry: bool] {
	let msys_home = ($env._MSYS_HOME? | default "")
	if not ($vimfiles_dir | path exists) {
		return
	}
	let src_full = (try { ($vimfiles_dir | path expand) } catch { $vimfiles_dir })
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let raw_dests = [
		(if ($env.HOME? | is-not-empty) { [$env.HOME, ".vim"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".vim"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) and ($msys_home | path exists) { [$msys_home, ".vim"] | path join } else { "" })
	]

	mut seen = []
	mut dests = []
	for d in $raw_dests {
		if ($d | is-empty) { continue }
		let parent = ($d | path dirname)
		if not ($parent | path exists) { continue }
		let parent_exp = (try { ($parent | path expand) } catch { $parent })
		let full_d = ([$parent_exp, ".vim"] | path join)
		let key = ($full_d | str replace -a '/' '\' | str trim -r -c '\' | str lowercase)
		if not ($key in $seen) {
			$seen = ($seen | append $key)
			$dests = ($dests | append $full_d)
		}
	}

	let pw = if (which pwsh | is-not-empty) { "pwsh" }  else { "" }
	if ($pw | is-empty) {
		_ui_warn "PowerShell não encontrado para gerenciar junction Vim."
		return
	}

	let mode = if $is_status { "status" } else if $is_dry { "dry-run" } else { "update" }
	let ps_cmd = '$d=$env:VIM_JUNC_DST; $s=[System.IO.Path]::GetFullPath($env:VIM_JUNC_SRC).TrimEnd([char[]]("\/")); $a=$env:VIM_JUNC_MODE; $i=Get-Item -LiteralPath $d -Force -ErrorAction SilentlyContinue; $rp=$false; $dirRp=$false; if($null -ne $i){ $rp=($i.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0; $dirRp=$i.PSIsContainer -or (($i.Attributes -band [System.IO.FileAttributes]::Directory) -ne 0) }else{ try{ $at=[System.IO.File]::GetAttributes($d); if(($at -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){ $rp=$true; $dirRp=($at -band [System.IO.FileAttributes]::Directory) -ne 0 } }catch{} }; if($rp){ $t=$null; if(($null -ne $i) -and $i.PSObject.Properties["Target"] -and $i.Target){ $t=@($i.Target)[0] }elseif(($null -ne $i) -and $i.PSObject.Properties["LinkTarget"] -and $i.LinkTarget){ $t=$i.LinkTarget }; $ok=$false; if($t){ if($t.StartsWith("\\?\") -or $t.StartsWith("\??\")){ $t=$t.Substring(4) }; if(-not [System.IO.Path]::IsPathRooted($t)){ $t=[System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($d),$t) }; try{ $ft=[System.IO.Path]::GetFullPath($t).TrimEnd([char[]]("\/")); if([string]::Equals($ft,$s,[System.StringComparison]::OrdinalIgnoreCase) -and [System.IO.Directory]::Exists($d)){ $ok=$true } }catch{} }; if($ok){ "OK"; exit 0 }; if($a -eq "update"){ try{ if($dirRp){ [System.IO.Directory]::Delete($d,$false) }else{ [System.IO.File]::Delete($d) }; New-Item -ItemType Junction -Path $d -Target $s -ErrorAction Stop | Out-Null; "RECREATED" }catch{ "ERR:" + $_.Exception.Message } }else{ if([System.IO.Directory]::Exists($d)){ "DIVERGENT" }else{ "BROKEN" } }; exit 0 }; if($null -eq $i){ if($a -eq "update"){ try{ New-Item -ItemType Junction -Path $d -Target $s -ErrorAction Stop | Out-Null; "CREATED" }catch{ "ERR:" + $_.Exception.Message } }else{ "MISSING" }; exit 0 }; if($i.PSIsContainer){ $ne=$true; try{ $ne=@([System.IO.Directory]::GetFileSystemEntries($d)).Count -gt 0 }catch{ $ne=$true }; if($ne){ "NONEMPTY" }elseif($a -eq "update"){ try{ [System.IO.Directory]::Delete($d,$false); New-Item -ItemType Junction -Path $d -Target $s -ErrorAction Stop | Out-Null; "CREATED" }catch{ "ERR:" + $_.Exception.Message } }else{ "EMPTY" } }else{ "FILE" }'

	for dst in $dests {
		let res = (with-env { VIM_JUNC_DST: $dst, VIM_JUNC_SRC: $src_full, VIM_JUNC_MODE: $mode } {
			do { ^$pw -NoProfile -NonInteractive -Command $ps_cmd } | complete
		})
		let status_out = ($res.stdout | str trim)
		if $status_out == "OK" {
			if $is_status {
				_ui_ok $"Junction Vim sincronizada: ($dst) -> ($src_full)"
			} else if $is_dry {
				_ui_sub $"[IN-SYNC] Junction Vim: ($dst) -> ($src_full)"
			}
		} else if ($status_out == "CREATED") or ($status_out == "RECREATED") {
			_ui_ok $"Junction Vim configurada: ($dst) -> ($src_full)"
		} else if $status_out == "MISSING" {
			if $is_status {
				_ui_warn $"Junction Vim ausente: ($dst) -> ($src_full)"
			} else if $is_dry {
				_ui_sub $"[DRY-RUN JUNCTION] ($dst) -> ($src_full)"
			}
		} else if $status_out == "BROKEN" {
			if $is_status {
				_ui_warn $"Junction Vim quebrada: ($dst) \(esperado: ($src_full)\)"
			} else if $is_dry {
				_ui_sub $"[DRY-RUN JUNCTION] Recriar ($dst) -> ($src_full)"
			}
		} else if $status_out == "DIVERGENT" {
			if $is_status {
				_ui_warn $"Junction Vim divergente: ($dst) \(esperado: ($src_full)\)"
			} else if $is_dry {
				_ui_sub $"[DRY-RUN JUNCTION] Recriar ($dst) -> ($src_full)"
			}
		} else if $status_out == "EMPTY" {
			if $is_status {
				_ui_warn $"Diretório vazio em ($dst) bloqueia junction para ($src_full)"
			} else if $is_dry {
				_ui_sub $"[DRY-RUN JUNCTION] Remover diretório vazio e criar ($dst) -> ($src_full)"
			}
		} else if $status_out == "NONEMPTY" {
			_ui_warn $"Diretório real não-vazio encontrado em ($dst); preservando dados do usuário sem criar junction."
		} else if $status_out == "FILE" {
			_ui_warn $"Arquivo existente em ($dst) impede criação da junction para ($src_full)."
		} else if ($status_out | str starts-with "ERR:") {
			let err_msg = ($status_out | str substring 4..)
			_ui_warn $"Falha ao configurar junction Vim em ($dst): ($err_msg)"
		} else {
			let err_detail = ($res.stderr | str trim)
			_ui_warn $"Não foi possível verificar junction Vim em ($dst): ($err_detail)"
		}
	}
}

def uped [
	--status (-s)        # Audita o status Git de cada editor instalado
	--dry-run (-n)       # Simula a sincronização sem puxar alterações
	--extensions (-e)    # Sincroniza também as extensões declarativas de IDE
	...args: string
] {
	let msys_home = ($env._MSYS_HOME? | default "")
	let is_status = $status
	let is_dry = $dry_run
	let is_ext = $extensions
	let action_title = if ($is_status) { "Auditando status da" } else if ($is_dry) { "Simulando atualização da" } else { "Atualizando a" }
	_ui_step $"($action_title) Suíte de Editores no Windows..."
	mut found = false

	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let emacs_paths = [
		(if ($env.HOME? | is-not-empty) { [$env.HOME, ".emacs.d"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".emacs.d"] | path join } else { "" }),
		(if ($env.APPDATA? | is-not-empty) { [$env.APPDATA, ".emacs.d"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".config", "emacs"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".emacs.d"] | path join } else { "" })
	]
	let emacs_dir = ($emacs_paths | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | _first_or_null)
	if ($emacs_dir | is-not-empty) {
		$found = true
		if ($is_status) {
			_ui_sub $"Status de Emacs em ($emacs_dir)..."
			^git -C $emacs_dir status -s -b
		} else if ($is_dry) {
			_ui_sub $"[DRY-RUN] Atualização de Emacs em ($emacs_dir)..."
			_ui_sub $"git -C ($emacs_dir) pull --ff-only"
		} else {
			_ui_sub $"Atualizando Emacs em ($emacs_dir)..."
			_git_pull_resilient $emacs_dir --clean-prod | ignore
			if ([$emacs_dir, ".gitmodules"] | path join | path exists) {
				_ui_sub "Sincronizando submódulos Elisp..."
				^git -C $emacs_dir submodule update --init --recursive --remote --merge
			}
			_ui_ok "Emacs atualizado com sucesso!"
		}
	}

	let helix_paths = [
		(if ($env.APPDATA? | is-not-empty) { [$env.APPDATA, "helix"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, "AppData", "Roaming", "helix"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".config", "helix"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".config", "helix"] | path join } else { "" })
	]
	let helix_dir = ($helix_paths | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | _first_or_null)
	if ($helix_dir | is-not-empty) {
		$found = true
		if ($is_status) {
			_ui_sub $"Status de Helix em ($helix_dir)..."
			^git -C $helix_dir status -s -b
		} else if ($is_dry) {
			_ui_sub $"[DRY-RUN] Atualização de Helix em ($helix_dir)..."
			_ui_sub $"git -C ($helix_dir) pull --ff-only"
		} else {
			_ui_sub $"Atualizando Helix em ($helix_dir)..."
			_git_pull_resilient $helix_dir --clean-prod | ignore
			_ui_ok "Helix atualizado com sucesso!"
		}
	}

	let nvim_paths = [
		(if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "nvim"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, "AppData", "Local", "nvim"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".config", "nvim"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".config", "nvim"] | path join } else { "" })
	]
	let nvim_dir = ($nvim_paths | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | _first_or_null)
	if ($nvim_dir | is-not-empty) {
		$found = true
		if ($is_status) {
			_ui_sub $"Status de NeoVim em ($nvim_dir)..."
			^git -C $nvim_dir status -s -b
		} else if ($is_dry) {
			_ui_sub $"[DRY-RUN] Atualização de NeoVim em ($nvim_dir)..."
			_ui_sub $"git -C ($nvim_dir) pull --ff-only"
		} else {
			_ui_sub $"Atualizando NeoVim em ($nvim_dir)..."
			_git_pull_resilient $nvim_dir --clean-prod | ignore
			_ui_ok "NeoVim atualizado com sucesso!"
		}
	}

	let vim_paths = [
		(if ($env.HOME? | is-not-empty) { [$env.HOME, "vimfiles"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, "vimfiles"] | path join } else { "" }),
		(if ($env.HOME? | is-not-empty) { [$env.HOME, ".vim"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".vim"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".vim"] | path join } else { "" })
	]
	let vim_dir = ($vim_paths | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | _first_or_null)
	if ($vim_dir | is-not-empty) {
		$found = true
		if ($is_status) {
			_ui_sub $"Status de Vim em ($vim_dir)..."
			^git -C $vim_dir status -s -b
		} else if ($is_dry) {
			_ui_sub $"[DRY-RUN] Atualização de Vim em ($vim_dir)..."
			_ui_sub $"git -C ($vim_dir) pull --ff-only"
		} else {
			_ui_sub $"Atualizando Vim em ($vim_dir)..."
			_git_pull_resilient $vim_dir --clean-prod | ignore
			_ui_ok "Vim atualizado com sucesso!"
		}
	}

	let vimfiles_paths = [
		(if ($env.HOME? | is-not-empty) { [$env.HOME, "vimfiles"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, "vimfiles"] | path join } else { "" })
	]
	let vimfiles_dir = ($vimfiles_paths | where { |p|
		if ($p | is-empty) or not ($p | path exists) {
			false
		} else {
			(try { ($p | path expand | path type) == "dir" } catch { false })
		}
	} | _first_or_null)
	if ($vimfiles_dir | is-not-empty) {
		$found = true
		ensure-vim-junction $vimfiles_dir $is_status $is_dry
	}

	if (not $found) {
		_ui_info "Nenhum repositório de editor encontrado nos caminhos canônicos (~/.emacs.d, helix, nvim, vimfiles)."
	} else {
		_ui_ok "Suíte de Editores sincronizada com sucesso!"
	}

	if ($is_ext) {
		sync-extensions ...$args
	}
}

def uprc [
	--status (-s)        # Audita o status do Profile e compara divergências
	--dry-run (-n)       # Simula a sincronização sem alterar arquivos
	--backup (-b)        # Cria backup (.bak) antes de substituir arquivos
	--extensions (-e)    # Sincroniza extensões declarativas de IDE
	--pull               # Reconcilia alterações do sistema de volta ao Git
	...args: string
] {
	let msys_home = ($env._MSYS_HOME? | default "")
	let is_query = $status
	let is_dry = $dry_run
	let is_backup = $backup
	let is_ext = $extensions
	let is_pull = $pull

	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let candidates = [
		($env.PROFILE_DIR? | default ""),
		(if ($user_home | is-not-empty) { [$user_home, ".local", "share", "profile"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".config", "profile"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".profile"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, "OneDrive", "Documentos", "Profile"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, "Documents", "Profile"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "profile"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".config", "profile"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".profile"] | path join } else { "" })
	]
	let target = ($candidates | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | _first_or_null)

	if ($target | is-not-empty) {
		if (not $is_query) and (not $is_pull) and (not $is_dry) {
			_ui_step $"Atualizando Universal Profile em: ($target)..."
			_git_pull_resilient $target --clean-prod | ignore
		}
		let sh_sync = ([$target, "profile.sh"] | path join)
		if ($sh_sync | path exists) {
			_ui_sub "Sincronizando dotfiles via profile.sh (MSYS2 / POSIX)..."
			let sh = (get-msys-shell)
			if ($sh | is-not-empty) {
				let sync_flags = [
					(if $is_query { "--status" } else { null }),
					(if $is_dry { "--dry-run" } else { null }),
					(if $is_backup { "--backup" } else { null }),
					(if $is_ext { "--extensions" } else { null }),
					(if $is_pull { "--pull" } else { null })
				] | compact
				let sub_args = ($sync_flags | append $args | str join " ")

				let target_fwd = ($target | str replace -a '\' '/')
				let target_posix = if ($target_fwd =~ '^[A-Za-z]:') {
					$"/($target_fwd | str substring 0..<1 | str lowercase)($target_fwd | str substring 2..)"
				} else {
					$target_fwd
				}
				^$sh -c $"MSYS=winsymlinks:nativestrict '($target_posix)/profile.sh' sync ($sub_args)"
			} else {
				_ui_warn "Ambiente MSYS2/POSIX shell não detectado no PATH (excluído WSL em System32)."
			}
		}
		_ui_ok "Universal Profile atualizado e sincronizado com sucesso!"
	} else {
		_ui_info "Repositório do Profile não encontrado."
	}
}

def _resolve_vault_root [] {
	let msys_home = ($env._MSYS_HOME? | default "")
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default "~"))
	let candidates = [
		($env.VAULT_DIR? | default ""),
		([$user_home, ".local", "share", "vault"] | path join),
		([$user_home, ".config", "vault"] | path join),
		([$user_home, ".vault"] | path join),
		(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "vault"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".config", "vault"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".vault"] | path join } else { "" })
	]
	$candidates | where { |p| ($p | is-not-empty) and ($p | path exists) } | _first_or_null
}

def _get_vault_ssh_dir [vault_root: string] {
	let sub = ([$vault_root, "keys", "ssh"] | path join)
	if ($sub | path exists) { $sub } else { ([$vault_root, "keys"] | path join) }
}

def vault-ssh-config [--quiet (-q)] {
	let target = (_resolve_vault_root)
	if ($target | is-empty) {
		if not $quiet { _ui_err "Diretório do Vault não encontrado." }
		return
	}
	if ($nu.os-info.name != "windows") {
		let vault_sh = ([$target, "vault.sh"] | path join)
		if ($vault_sh | path exists) {
			if $quiet { ^$vault_sh ssh-config --quiet } else { ^$vault_sh ssh-config }
			return
		}
	}
	let ssh_dir = (_get_vault_ssh_dir $target)
	if not ($ssh_dir | path exists) { return }
	let home = ($env.USERPROFILE? | default ($env.HOME? | default "~") | path expand)
	let conf_d = ($home | path join ".ssh" "config.d")
	let vault_conf = ($conf_d | path join "vault.conf")
	let main_conf = ($home | path join ".ssh" "config")
	mkdir $conf_d

	mut blocks = [
		"# ----------------------------------------------------------------",
		"# Managed by Universal Vault (vault-ssh-config)",
		"# ----------------------------------------------------------------",
		""
	]
	let pat = ($"($ssh_dir)/*.key" | str replace -a '\' '/')
	let manifest_path = ([$target, "config", "ssh-hosts.conf"] | path join)
	let manifest_lines = if ($manifest_path | path exists) {
		(open --raw $manifest_path | decode utf-8 | lines | each { |l| $l | str trim } | where { |l| ($l | is-not-empty) and (not ($l | str starts-with '#')) })
	} else {
		[]
	}
	for k in (glob $pat) {
		let name = ($k | path basename)
		if ($name == "vault.key") or ($name == "age.key") or ($name | str contains ".age") { continue }
		if (_is_gitcrypt_locked $k) { continue }
		let k_posix = ($k | str replace -a '\' '/')
		mut h_alias = ""
		mut h_name = ""
		mut h_user = "git"
		if ($manifest_lines | is-not-empty) {
			for ml in $manifest_lines {
				let cols = ($ml | split row '|')
				if ($cols | length) < 6 or (($cols | get 0) != $name) { continue }
				$h_alias = ($cols | get 1)
				let env_host = ($cols | get 4)
				$h_name = if ($env_host | is-not-empty) { (try { $env | get $env_host } catch { "" }) } else { ($cols | get 2) }
				if ($h_name | is-empty) { $h_alias = ""; break }
				let def_user = if (($cols | get 3) | is-not-empty) { ($cols | get 3) } else { "git" }
				let env_user_var = ($cols | get 5)
				let env_user = if ($env_user_var | is-not-empty) { (try { $env | get $env_user_var } catch { "" }) } else { "" }
				$h_user = if ($env_user | is-not-empty) { $env_user } else { $def_user }
				break
			}
		} else if $name == "github.key" {
			$h_alias = "github.com"
			$h_name = "github.com"
		} else if $name == "gitlab.key" {
			$h_alias = "gitlab.com"
			$h_name = "gitlab.com"
		} else if $name == "codeberg.key" {
			$h_alias = "codeberg.org"
			$h_name = "codeberg.org"
		} else if $name == "bitbucket.key" {
			$h_alias = "bitbucket.org"
			$h_name = "bitbucket.org"
		} else if $name == "srht.key" {
			$h_alias = "git.sr.ht"
			$h_name = "git.sr.ht"
		} else if $name == "personal-server.key" and ($env.PERSONAL_SERVER_IP? | is-not-empty) {
			$h_alias = "personal-server"
			$h_name = $env.PERSONAL_SERVER_IP
			$h_user = ($env.PERSONAL_SERVER_USER? | default "ubuntu")
		} else if $name == "venture-server.key" and ($env.VENTURE_SERVER_IP? | is-not-empty) {
			$h_alias = "venture-server"
			$h_name = $env.VENTURE_SERVER_IP
			$h_user = ($env.VENTURE_SERVER_USER? | default "ubuntu")
		}
		if ($h_alias | is-not-empty) {
			$blocks = ($blocks | append [
				$"Host ($h_alias)",
				$"    HostName ($h_name)",
				$"    User ($h_user)",
				$"    IdentityFile \"($k_posix)\"",
				"    IdentitiesOnly yes",
				"    AddKeysToAgent yes",
				""
			])
		}
	}
	let content = ($blocks | str join "\n")
	let existing = if ($vault_conf | path exists) { (open --raw $vault_conf | decode utf-8) } else { "" }
	if $existing != $content { $content | save -f $vault_conf }

	if not ($main_conf | path exists) {
		"Include config.d/vault.conf\n" | save -f $main_conf
	} else {
		let main_txt = (open --raw $main_conf | decode utf-8)
		if not ($main_txt =~ '(?m)^\s*Include\s+(config\.d/\*\.conf|config\.d/vault\.conf)(\s|$)') {
			$"Include config.d/vault.conf\n\n($main_txt)" | save -f $main_conf
		}
	}
	if ($nu.os-info.name == "windows") {
		let win_user = ($env.USERNAME? | default ($env.USER? | default ""))
		if ($win_user | is-not-empty) {
			for cfg in [$vault_conf, $main_conf] {
				if ($cfg | path exists) {
					let wcfg = ($cfg | str replace --all "/" "\\")
					try { ^icacls $wcfg /inheritance:r /grant:r $"($win_user):F" "*S-1-5-18:F" "*S-1-5-32-544:F" /c /q o+e>| ignore }
				}
			}
		}
	}
	if not $quiet {
		_ui_ok $"Configuração OpenSSH sincronizada em ($vault_conf)."
	}
}

def vault-keys [--quiet (-q), --no-config] {
	let target = (_resolve_vault_root)
	if ($target | is-empty) {
		if not $quiet { _ui_err "Diretório do Vault não encontrado." }
		return
	}
	if ($nu.os-info.name != "windows") {
		let vault_sh = ([$target, "vault.sh"] | path join)
		if ($vault_sh | path exists) {
			mut vargs = ["keys"]
			if $quiet { $vargs = ($vargs | append "--quiet") }
			if $no_config { $vargs = ($vargs | append "--no-config") }
			^$vault_sh ...$vargs
			return
		}
	}
	if not $no_config { vault-ssh-config --quiet }
	if (which ssh-add | is-empty) {
		if not $quiet { _ui_warn "ssh-add não encontrado no PATH." }
		return
	}
	let loaded = (try { do { ^ssh-add -l } | complete | get stdout | default "" } catch { "" })
	let ssh_dir = (_get_vault_ssh_dir $target)
	mut added = 0
	mut skipped = 0
	mut total = 0
	if ($ssh_dir | path exists) {
		let pat = ($"($ssh_dir)/*.key" | str replace -a '\' '/')
		for k in (glob $pat) {
			let name = ($k | path basename)
			if ($name == "vault.key") or ($name == "age.key") or ($name | str contains ".age") { continue }
			if (_is_gitcrypt_locked $k) { continue }
			$total += 1
			let pub1 = $"($k).pub"
			let pub2 = ($k | str replace -r '\.key$' '.pub')
			let probe = if ($pub1 | path exists) { $pub1 } else if ($pub2 | path exists) { $pub2 } else { $k }
			let fp_out = (try { do { ^ssh-keygen -lf $probe } | complete | get stdout | str trim } catch { "" })
			let fp = if ($fp_out | is-not-empty) { ($fp_out | split row -r '\s+' | _nth_or_empty 1) } else { "" }
			if ($fp | is-not-empty) and ($loaded | str contains $fp) {
				$skipped += 1
				continue
			}
			let res = if $quiet {
				with-env { SSH_ASKPASS_REQUIRE: "never" } { try { do { ^ssh-add $k } | complete } catch { { exit_code: 1 } } }
			} else {
				try { do { ^ssh-add $k } | complete } catch { { exit_code: 1 } }
			}
			if $res.exit_code == 0 { $added += 1 }
		}
	}
	if not $quiet {
		if $total > 0 {
			_ui_ok $"SSH agent sincronizado \(($added) adicionada\(s\), ($skipped) já ativa\(s\)\)."
		} else {
			_ui_info $"Nenhuma chave SSH \(.key\) encontrada em ($ssh_dir)."
		}
	}
}

def vault-status [] {
	let target = (_resolve_vault_root)
	if ($target | is-empty) { return }
	if (which git-crypt | is-not-empty) {
		do { cd $target; ^git-crypt status }
	} else {
		^git -C $target status -s -b
	}
}

def vault-lock [key_path?: string, --force (-f)] {
	let target = (_resolve_vault_root)
	if ($target | is-empty) { return }
	if (which git-crypt | is-empty) { return }
	if not $force {
		let kp = if ($key_path | is-not-empty) { $key_path } else { ([$target, "keys", "vault.key"] | path join) }
		if not ($kp | path exists) {
			_ui_err $"Chave mestra não encontrada: ($kp). Use --force para bloquear mesmo assim."
			return
		}
	}
	do { cd $target; ^git-crypt lock }
}

def vault-unlock [key_path?: string] {
	let target = (_resolve_vault_root)
	if ($target | is-empty) { return }
	let kp = if ($key_path | is-not-empty) { $key_path } else { ([$target, "keys", "vault.key"] | path join) }
	if ($kp | path exists) and (which git-crypt | is-not-empty) {
		do { cd $target; ^git-crypt unlock $kp }
	}
}

def vault-audit [] {
	let target = (_resolve_vault_root)
	if ($target | is-empty) { return }
	let vault_sh = ([$target, "vault.sh"] | path join)
	if (which sh | is-not-empty) and ($vault_sh | path exists) {
		^sh $vault_sh audit $target
	} else {
		vault-status
	}
}

if ($_active_vault | is-not-empty) {
	let _ssh_dir = (_get_vault_ssh_dir $_active_vault)
	if ($_ssh_dir | path exists) {
		let _cache_root = (if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "shell"] | path join } else { [$env.HOME, ".cache", "shell"] | path join })
		let _sig_file = ([$_cache_root, "ssh_keys_sig"] | path join)
		let _sig = (ls $_ssh_dir | where type == file | sort-by name | each { |r| $"($r.name | path basename)|($r.size)" } | str join ";")
		let _prev = (try { (open --raw $_sig_file | decode utf-8 | str trim) } catch { "" })
		if $_sig != $_prev {
			try { vault-keys --quiet }
			mkdir $_cache_root
			$_sig | save -f $_sig_file
		}
	}
}

def vault-perms [path?: string] {
	let msys_home = ($env._MSYS_HOME? | default "")
	let user = ($env.USERNAME? | default ($env.USER? | default "user"))
	let home = ($env.USERPROFILE? | default ($env.HOME? | default "~"))
	let target = if ($path | is-not-empty) { $path } else {
		let candidates = [
			($env.VAULT_DIR? | default ""),
			$"($home)/.local/share/vault",
			$"($home)/.config/vault",
			$"($home)/.vault",
			(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "vault"] | path join } else { "" }),
			(if ($msys_home | is-not-empty) { [$msys_home, ".config", "vault"] | path join } else { "" }),
			(if ($msys_home | is-not-empty) { [$msys_home, ".vault"] | path join } else { "" })
		]
		$candidates | where { |p| ($p | is-not-empty) and ($p | path exists) } | _first_or_null
	}
	if ($target | is-empty) or (not ($target | path exists)) {
		_ui_err $"Diretório do Vault não encontrado: ($target)"
		return
	}
	_ui_step $"Ajustando permissões de segurança em ($target)..."
	if (_is_windows) {
		let win_target = ($target | path expand | str replace -a '/' '\')
		^icacls $win_target /inheritance:r /grant:r $"($user):\(OI\)\(CI\)F" /c /q
		^icacls $"($win_target)\\*" /reset /t /c /q
		if ([$win_target, ".git"] | path join | path exists) {
			^git -C $win_target config core.hooksPath .githooks
		}
	} else {
		^chmod -R go-rwx $target
		if ([$target, ".git"] | path join | path exists) {
			^git -C $target config core.hooksPath .githooks
		}
	}
	_ui_ok $"Permissões ajustadas com sucesso [acesso restrito a '($user)']."
}

def upvt [
	--status (-s)      # Audita o status do repositório do cofre
	--keys (-k)        # Sincroniza chaves SSH do cofre
	--perms (-p)       # Auto-cura permissões restritas do cofre
	--dry-run (-n)     # Simula o pull sem aplicar alterações
	...args: string
] {
	let msys_home = ($env._MSYS_HOME? | default "")
	let is_status = $status
	let is_keys = $keys
	let is_perms = $perms
	let is_dry = $dry_run
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))

	let candidates = [
		($env.VAULT_DIR? | default ""),
		(if ($user_home | is-not-empty) { [$user_home, ".local", "share", "vault"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".config", "vault"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".vault"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "vault"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".config", "vault"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".vault"] | path join } else { "" })
	]
	let target = ($candidates | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | _first_or_null)

	if ($target | is-not-empty) {
		let git_bin = (get-git-cmd)
		let gh_bin = (get-gh-cmd)
		if ($is_status) {
			_ui_step $"Status do Universal Vault em: ($target)..."
			^$git_bin -C $target status -s -b
			return
		}
		if ($is_keys) {
			_ui_step "Sincronizando chaves SSH do Vault..."
			vault-keys
			return
		}
		if ($is_perms) {
			_ui_step "Auto-curando permissões do Vault..."
			vault-perms $target
			return
		}
		if ($is_dry) {
			_ui_step $"[DRY-RUN] Atualização do Universal Vault em: ($target)..."
			_ui_sub $"git -C ($target) pull --ff-only"
			return
		}
		_ui_step $"Atualizando Universal Vault em: ($target)..."
		let _sig_file = (if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "shell", "ssh_keys_sig"] | path join } else { [$env.HOME, ".cache", "shell", "ssh_keys_sig"] | path join })
		if ($_sig_file | path exists) { try { rm -f $_sig_file } }

		let numstat = ((do { ^$git_bin -C $target diff --numstat } | complete).stdout | lines)
		for line in $numstat {
			let cols = ($line | split row "\t")
			if ($cols | length) >= 3 and ($cols | get 0) == "0" and ($cols | get 1) == "0" and (($cols | get 2) | is-not-empty) {
				do { ^$git_bin -C $target checkout -- ($cols | get 2) } | complete | ignore
			}
		}
		let st = ((do { ^$git_bin -C $target status --porcelain --ignore-submodules=all } | complete).stdout | str trim)
		if ($st | is-not-empty) {
			let stash_before = ((do { ^$git_bin -C $target rev-parse -q --verify refs/stash } | complete).stdout | str trim)
			_ui_warn $"Alterações locais ou arquivos novos detectados em ($target)."
			_ui_sub "Criando auto-stash defensivo antes da sincronização..."
			let ts = (date now | format date "%s")
			do { ^$git_bin -C $target stash push -u -m $"autostash-before-update-($ts)" } | complete | ignore
			let stash_after = ((do { ^$git_bin -C $target rev-parse -q --verify refs/stash } | complete).stdout | str trim)
			if ($stash_after | is-not-empty) and ($stash_before != $stash_after) {
				_ui_warn "Alterações anômalas em produção isoladas em 'git stash list' (Zero-Dirty preservado)."
			}
		}
		if ([$target, ".gitmodules"] | path join | path exists) {
			let stale_subs = (
				(do { ^$git_bin -C $target diff --raw --ignore-submodules=dirty } | complete).stdout
				| lines
				| where ($it | str starts-with ":160000 160000 ")
				| each { |line| let parts = ($line | split row "\t"); if ($parts | length) >= 2 { $parts | get 1 } else { "" } }
				| where ($it | is-not-empty)
			)
			if ($stale_subs | is-not-empty) {
				let joined = ($stale_subs | str join ", ")
				_ui_warn $"Ponteiros de submódulo desatualizados em ($target) \(($joined)\): faça commit/push no superprojeto."
			}
		}

		let pull_res = (do { ^$git_bin -C $target pull --ff-only } | complete)
		if $pull_res.exit_code == 0 {
			if ($pull_res.stdout | str trim | is-not-empty) { print ($pull_res.stdout | str trim) }
			vault-perms $target
			vault-keys --quiet
			_ui_ok "Universal Vault atualizado com sucesso!"
			return
		}

		let token = if ($gh_bin | is-not-empty) {
			(try { do { ^$gh_bin auth token } | complete | get stdout | str trim } catch { "" })
		} else {
			(try { do { ^gh auth token } | complete | get stdout | str trim } catch { "" })
		}

		if ($token | is-not-empty) {
			let header_arg = $"http.https://github.com/.extraheader=AUTHORIZATION: bearer ($token)"
			let token_res = (do { ^$git_bin -C $target -c $header_arg pull --ff-only } | complete)
			if $token_res.exit_code == 0 {
				if ($token_res.stdout | str trim | is-not-empty) { print ($token_res.stdout | str trim) }
				vault-perms $target
				vault-keys --quiet
				_ui_ok "Universal Vault atualizado com sucesso via GitHub CLI Token!"
				return
			}
		}

		if ($gh_bin | is-not-empty) {
			let gh_posix = ($gh_bin | str replace -a '\' '/')
			let helper_arg = $"credential.https://github.com.helper=!\"($gh_posix)\" auth git-credential"
			let helper_res = (do { ^$git_bin -C $target -c $helper_arg pull --ff-only } | complete)
			if $helper_res.exit_code == 0 {
				if ($helper_res.stdout | str trim | is-not-empty) { print ($helper_res.stdout | str trim) }
				vault-perms $target
				vault-keys --quiet
				_ui_ok "Universal Vault atualizado com sucesso!"
				return
			}
		}

		if ($pull_res.stderr | str trim | is-not-empty) { print ($pull_res.stderr | str trim) }
		_ui_err $"Falha ao atualizar o Universal Vault em: ($target)"
	} else {
		_ui_info "Repositório do Vault não encontrado."
	}
}

def upsh [
	--status (-s)      # Audita o status do repositório Git local sem puxar
	--dry-run (-n)     # Simula a sincronização sem efetuar pull
	...args: string
] {
	let msys_home = ($env._MSYS_HOME? | default "")
	let is_status = $status
	let is_dry = $dry_run

	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let candidates = [
		($env.SHELL_REPO_DIR? | default ""),
		(if ($user_home | is-not-empty) { [$user_home, ".local", "share", "shell"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".config", "shell"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".shell"] | path join } else { "" }),
		"/usr/local/share/shell",
		"C:\\Program Files\\Shell",
		(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "shell"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".config", "shell"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".shell"] | path join } else { "" })
	]
	let target = ($candidates | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | _first_or_null)

	if ($target | is-not-empty) {
		let git_bin = (get-git-cmd)
		if ($is_status) {
			_ui_step $"Status do Universal Shell em: ($target)..."
			^$git_bin -C $target status -s -b
			return
		}
		if ($is_dry) {
			_ui_step $"[DRY-RUN] Atualização do Universal Shell em: ($target)..."
			_ui_sub $"git -C ($target) pull --ff-only"
			return
		}
		_ui_step $"Atualizando Universal Shell em: ($target)..."
		_git_pull_resilient $target --clean-prod | ignore
		let nu_dir = ([$target, "target", "common", "nushell"] | path join)
		let app_nu = if ($env.APPDATA? | is-not-empty) {
			([$env.APPDATA, "nushell"] | path join)
		} else if ($env.XDG_CONFIG_HOME? | is-not-empty) {
			([$env.XDG_CONFIG_HOME, "nushell"] | path join)
		} else if ($env.HOME? | is-not-empty) {
			([$env.HOME, ".config", "nushell"] | path join)
		} else { "" }
		if ($nu_dir | path exists) and ($app_nu | is-not-empty) {
			if ($app_nu | path exists) {
				mut nu_synced = false
				let nu_pairs = if ($nu.os-info.name == "windows") {
					[{ src: "config.nu", dst: "config.nu" }, { src: "env.nu", dst: "env.nu" }]
				} else if ([$nu_dir, "config.unix.nu"] | path join | path exists) {
					[{ src: "config.unix.nu", dst: "config.nu" }]
				} else {
					[{ src: "config.nu", dst: "config.nu" }, { src: "env.nu", dst: "env.nu" }]
				}
				for pair in $nu_pairs {
					let src = ([$nu_dir, $pair.src] | path join)
					let dst = ([$app_nu, $pair.dst] | path join)
					if ($src | path exists) {
						let is_same = if ($dst | path exists) {
							try { ($dst | path expand) == ($src | path expand) } catch { false }
						} else {
							false
						}
						if not $is_same {
							try { cp -f $src $dst }
							$nu_synced = true
						}
					}
				}
				if ($nu.os-info.name != "windows") and ([$nu_dir, "config.unix.nu"] | path join | path exists) {
					let stale_env = ([$app_nu, "env.nu"] | path join)
					if ($stale_env | path exists) { try { rm -f $stale_env } }
				}
				if $nu_synced {
					_ui_sub $"Sincronizados perfis físicos NuShell em: ($app_nu)"
				}
			}
		}
		let pwsh_dir = ([$target, "target", "windows", "powershell"] | path join)
		let docs_cands = if ($user_home | is-not-empty) {
			[
				([$user_home, "OneDrive", "Documentos", "PowerShell"] | path join),
				([$user_home, "OneDrive", "Documents", "PowerShell"] | path join),
				([$user_home, "Documentos", "PowerShell"] | path join),
				([$user_home, "Documents", "PowerShell"] | path join)
			]
		} else { [] }
		for d in $docs_cands {
			if ($d | path exists) and ($pwsh_dir | path exists) {
				mut pwsh_synced = false
				let pwsh_lib_src = ([$pwsh_dir, "lib"] | path join)
				if ($pwsh_lib_src | path exists) {
					let pwsh_lib_dst = ([$d, "lib"] | path join)
					mkdir $pwsh_lib_dst
					for lf in (ls $pwsh_lib_src | where name =~ '\.ps1$' | get name) {
						let ldst = ([$pwsh_lib_dst, ($lf | path basename)] | path join)
						try { cp -f $lf $ldst }
					}
				}
				for f in ["profile.ps1", "Microsoft.PowerShell_profile.ps1"] {
					let src = ([$pwsh_dir, $f] | path join)
					let dst = ([$d, $f] | path join)
					if ($src | path exists) {
						let is_same = if ($dst | path exists) {
							try { ($dst | path expand) == ($src | path expand) } catch { false }
						} else {
							false
						}
						if not $is_same {
							try { cp -f $src $dst }
							$pwsh_synced = true
						}
					}
				}
				if $pwsh_synced {
					_ui_sub $"Sincronizados perfis físicos PowerShell em: ($d)"
				}
			}
		}
		let pwsh_unblock_exe = if ((which pwsh | length) > 0) { "pwsh" } else { "" }
		if ($pwsh_unblock_exe | is-not-empty) {
			let esc_ps_dir = ($pwsh_dir | str replace -a "'" "''")
			let esc_home = ($user_home | str replace -a "'" "''")
			let ps_unblock_cmd = (
				"try { if ((Get-ExecutionPolicy -Scope CurrentUser -EA SilentlyContinue) -ne 'Bypass') { Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy Bypass -Force -EA SilentlyContinue } } catch {}; "
				+ "foreach ($p in @('" + $esc_ps_dir + "', "
				+ "(Join-Path '" + $esc_home + "' 'OneDrive\\Documentos\\PowerShell'), "
				+ "(Join-Path '" + $esc_home + "' 'OneDrive\\Documents\\PowerShell'), "
				+ "(Join-Path '" + $esc_home + "' 'Documentos\\PowerShell'), "
				+ "(Join-Path '" + $esc_home + "' 'Documents\\PowerShell'))) "
				+ "{ if ($p -and (Test-Path -LiteralPath $p)) { Get-ChildItem -LiteralPath $p -Filter '*.ps1' -EA SilentlyContinue | Unblock-File -EA SilentlyContinue } }"
			)
			try { ^$pwsh_unblock_exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $ps_unblock_cmd | ignore }
		}
		let cmd_dir = ([$target, "target", "windows", "cmd"] | path join)
		if ($cmd_dir | path exists) and ($env.LOCALAPPDATA? | is-not-empty) {
			let app_clink = ([$env.LOCALAPPDATA, "clink"] | path join)
			if ($app_clink | path exists) {
				mut clink_synced = false
				for f in ["profile.lua", "profile.cmd"] {
					let src = ([$cmd_dir, $f] | path join)
					let dst = ([$app_clink, $f] | path join)
					if ($src | path exists) {
						let is_same = if ($dst | path exists) {
							try { ($dst | path expand) == ($src | path expand) } catch { false }
						} else {
							false
						}
						if not $is_same {
							try { cp -f $src $dst }
							$clink_synced = true
						}
					}
				}
				if $clink_synced {
					_ui_sub $"Sincronizados perfis físicos Clink em: ($app_clink)"
				}
			}
		}
		if ($cmd_dir | path exists) and ($user_home | is-not-empty) {
			for f in ["profile.cmd", "autorun.cmd"] {
				let src = ([$cmd_dir, $f] | path join)
				let dst = ([$user_home, $f] | path join)
				if ($src | path exists) {
					let is_same = if ($dst | path exists) {
						try { ($dst | path expand) == ($src | path expand) } catch { false }
					} else {
						false
					}
					if not $is_same { try { cp -f $src $dst } }
				}
			}
		}
		_ui_ok "Universal Shell atualizado com sucesso!"
	} else {
		_ui_info "Repositório do Shell não encontrado."
	}
}

def upagy [
	--status (-s)      # Exibe a versão atual e o caminho do binário
	--dry-run (-n)     # Simula o comando de atualização sem executá-lo
	...args: string
] {
	let agy_cmd = (which agy | where type == external | _first_or_null)
	if ($agy_cmd | is-empty) {
		_ui_err "Antigravity CLI (agy) não encontrado no sistema."
		return
	}
	let agy_bin = $agy_cmd.path
	if ($status) {
		let ver = (try { do { ^$agy_bin --version } | complete | get stdout | str trim } catch { "" })
		_ui_ok $"Antigravity CLI \(agy\): (if ($ver | is-empty) { 'versão desconhecida' } else { $ver }) \(($agy_bin)\)"
		return
	}
	if ($dry_run) {
		_ui_sub $"[DRY-RUN] ($agy_bin) update"
		return
	}
	_ui_step $"Atualizando Antigravity CLI \(($agy_bin)\)..."
	let agy_res = (do { ^$agy_bin update } | complete)
	if ($agy_res.stdout | str trim | is-not-empty) { print ($agy_res.stdout | str trim) }
	if ($agy_res.stderr | str trim | is-not-empty) { print -e ($agy_res.stderr | str trim) }
	if $agy_res.exit_code == 0 {
		_ui_ok "Antigravity CLI (agy) atualizado com sucesso!"
	} else {
		_ui_err "Falha ao atualizar Antigravity CLI."
	}
}

def upwsl [
	--status (-s)
	--dry-run (-n)
	...args: string
] {
	let wsl_cmd = (which wsl.exe | where type == external | _first_or_null)
	if ($wsl_cmd | is-empty) {
		_ui_err "WSL (wsl.exe) não encontrado no sistema."
		return
	}
	let wsl_bin = $wsl_cmd.path
	if ($status) {
		_ui_step $"Status do WSL \(($wsl_bin)\)..."
		^$wsl_bin --version
		^$wsl_bin -l -v
		return
	}
	if ($dry_run) {
		_ui_sub $"[DRY-RUN] ($wsl_bin) --update"
		return
	}
	_ui_step $"Atualizando WSL \(($wsl_bin) --update\)..."
	let wsl_res = (do { ^$wsl_bin --update } | complete)
	let wsl_out = (if (($wsl_res.stdout | describe) == "binary") { $wsl_res.stdout | decode utf-16le } else { $wsl_res.stdout | into string } | str replace -a "\u{0}" "" | str trim)
	let wsl_err = (if (($wsl_res.stderr | describe) == "binary") { $wsl_res.stderr | decode utf-16le } else { $wsl_res.stderr | into string } | str replace -a "\u{0}" "" | str trim)
	if ($wsl_out | is-not-empty) { print $wsl_out }
	if ($wsl_err | is-not-empty) { print -e $wsl_err }
	let wsl_all = $"($wsl_out)
($wsl_err)"
	if $wsl_res.exit_code == 0 {
		_ui_ok "WSL atualizado com sucesso!"
	} else if ($wsl_all =~ 'HTTP_E_STATUS_FORBIDDEN|\(403\)|Forbidden') {
		_ui_warn "Rate limit anônimo da API do GitHub - 60 req/h por IP - atingido pelo wsl.exe - HTTP 403."
		let wg_cmd = (which winget | where type == external | _first_or_null)
		if ($wg_cmd | is-not-empty) {
			_ui_sub "Acionando fallback via Winget - Microsoft.WSL..."
			let wg_res = (do { ^$wg_cmd.path upgrade --id Microsoft.WSL -e --accept-source-agreements --accept-package-agreements } | complete)
			if ($wg_res.stdout | str trim | is-not-empty) { print ($wg_res.stdout | str trim) }
			if ($wg_res.exit_code == 0 or $wg_res.exit_code == -1978335189) {
				_ui_ok "WSL verificado/atualizado via Winget!"
			} else {
				_ui_warn $"Fallback via Winget não concluiu atualização - código ($wg_res.exit_code)."
			}
		} else {
			_ui_info "Tente novamente mais tarde ou atualize via Microsoft Store / winget upgrade Microsoft.WSL."
		}
	} else if ($wsl_all =~ 'INTERNET_NAME_NOT_RESOLVED|TIMEOUT|CANNOT_CONNECT|HTTP_E_STATUS_SERVICE_UNAVAIL') {
		_ui_warn "Não foi possível contatar o servidor de atualizações do WSL - sem rede ou indisponível."
	} else {
		_ui_err $"Falha ao atualizar WSL - código ($wsl_res.exit_code)."
	}
}

def upstp [
	--status (-s)      # Audita o status do repositório do Setup
	--doctor (-d)      # Executa diagnóstico setup.sh doctor
	--dry-run (-n)     # Simula o pull sem aplicar alterações
	--install          # Clona o Setup em /usr/local/share/setup (ou ~/.local/share/setup) caso ausente
	...args: string
] {
	let msys_home = ($env._MSYS_HOME? | default "")
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let candidates = [
		($env.SETUP_DIR? | default ""),
		(if ($user_home | is-not-empty) { [$user_home, ".local", "share", "setup"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".config", "setup"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".setup"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "setup"] | path join } else { "" })
	]
	let target = ($candidates | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | _first_or_null)
	let git_bin = (get-git-cmd)
	let gh_bin = (get-gh-cmd)

	if ($target | is-empty) {
		if $install {
			let dest = ([$user_home, ".local", "share", "setup"] | path join)
			mkdir ([$user_home, ".local", "share"] | path join)
			_ui_step $"Clonando Universal Setup em ($dest)..."
			if ($gh_bin | is-not-empty) {
				^$gh_bin repo clone "GabrielFrigo4/setup" $dest
			} else {
				^$git_bin clone "https://github.com/GabrielFrigo4/setup.git" $dest
			}
			_ui_ok $"Universal Setup clonado em ($dest)!"
			return
		}
		_ui_info "Repositório do Setup não encontrado."
		return
	}
	if $status {
		_ui_step $"Status do Universal Setup em: ($target)..."
		^$git_bin -C $target status -s -b
		return
	}
	if $dry_run {
		_ui_sub $"[DRY-RUN] git -C ($target) pull --ff-only"
		return
	}
	if $doctor {
		let sh = (get-msys-shell)
		if ($sh | is-not-empty) {
			let target_fwd = ($target | str replace -a '\' '/')
			let target_posix = if ($target_fwd =~ '^[A-Za-z]:') {
				$"/($target_fwd | str substring 0..<1 | str lowercase)($target_fwd | str substring 2..)"
			} else {
				$target_fwd
			}
			^$sh -c $"SETUP_DIR='($target_posix)' sh '($target_posix)/setup.sh' doctor"
		} else {
			_ui_warn "Ambiente MSYS2/POSIX não encontrado."
		}
		return
	}
	_ui_step $"Atualizando Universal Setup em: ($target)..."
	_git_pull_resilient $target --clean-prod | ignore
	_ui_ok "Universal Setup atualizado com sucesso!"
}

def setup [...args: string] {
	let msys_home = ($env._MSYS_HOME? | default "")
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let candidates = [
		($env.SETUP_DIR? | default ""),
		(if ($user_home | is-not-empty) { [$user_home, ".local", "share", "setup"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".config", "setup"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".setup"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "setup"] | path join } else { "" })
	]
	let found = ($candidates | where { |p| ($p | is-not-empty) and ([$p, "setup.sh"] | path join | path exists) } | _first_or_null)
	if ($found | is-empty) {
		upstp --install
	}
	let target = (if ($found | is-not-empty) { $found } else { [$user_home, ".local", "share", "setup"] | path join })
	let sh = (get-msys-shell)
	if ($sh | is-not-empty) {
		let target_fwd = ($target | str replace -a '\' '/')
		let target_posix = if ($target_fwd =~ '^[A-Za-z]:') {
			$"/($target_fwd | str substring 0..<1 | str lowercase)($target_fwd | str substring 2..)"
		} else {
			$target_fwd
		}
		let arg_str = ($args | each { |a| "'" + ($a | str replace -a "'" "'\\''") + "'" } | str join " ")
		^$sh -c $"SETUP_DIR='($target_posix)' sh '($target_posix)/setup.sh' ($arg_str)"
	} else {
		_ui_warn "Ambiente MSYS2/POSIX não detectado."
	}
}

def upnpm [
	--status (-s)
	--dry-run (-n)
	--yes (-y)
] {
	if ((which npm | where type == external | length) == 0) {
		_ui_err "npm não encontrado no sistema."
		return
	}
	if ($status) {
		let npm_ver = (try { ^npm --version | str trim } catch { "?" })
		_ui_ok $"npm ($npm_ver)"
		^npm outdated -g
		return
	}
	if ($dry_run) {
		_ui_sub "[DRY-RUN] npm update -g"
		return
	}
	_ui_step "Atualizando pacotes globais via npm..."
	let outdated = (do { ^npm outdated -g --parseable --loglevel=error } | complete)
	if $outdated.exit_code == 0 and ($outdated.stdout | str trim | is-empty) {
		_ui_ok "Pacotes globais do npm já estão atualizados!"
		return
	}
	^npm update -g --ignore-scripts --loglevel=error --no-audit --no-fund
	_ui_ok "Pacotes globais do npm atualizados!"
}
alias update-npm = upnpm;

def uptls [
	--status (-s)
	--dry-run (-n)
	--yes (-y)
] {
	_ui_step "Atualizando ferramentas globais de linguagem e CLIs..."
	if ((which npm | where type == external | length) > 0) {
		if ($status) { upnpm --status } else if ($dry_run) { upnpm --dry-run } else { upnpm }
	}
	if ((which uv | where type == external | length) > 0) {
		if ($status) { _ui_ok (^uv --version) } else if ($dry_run) { _ui_sub "[DRY-RUN] uv tool upgrade --all" } else { ^uv tool upgrade --all }
	}
	if ((which rustup | where type == external | length) > 0) {
		if ($status) { _ui_ok (^rustup --version | lines | first) } else if ($dry_run) { _ui_sub "[DRY-RUN] rustup update" } else { ^rustup update }
	}
	if ((which agy | where type == external | length) > 0) {
		if ($status) { upagy --status } else if ($dry_run) { upagy --dry-run } else { upagy }
	}
	if ((which wsl.exe | where type == external | length) > 0) {
		if ($status) { upwsl --status } else if ($dry_run) { upwsl --dry-run } else { upwsl }
	}
	_ui_ok "Ferramentas globais processadas!"
}
alias update-tools = uptls;

def uppm [
	--status (-s)
	--dry-run (-n)
	--yes (-y)
] {
	_ui_step "Atualizando pacotes de gerenciadores extras..."
	_ui_info "Gerenciadores extras verificados."
}
alias update-packages = uppm;

def upenv [
	--status (-s)
	--dry-run (-n)
] {
	let msys_home = ($env._MSYS_HOME? | default "")
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let has_setup = (([($env.SETUP_DIR? | default ""), (if ($user_home | is-not-empty) { [$user_home, ".local", "share", "setup"] | path join } else { "" }), (if ($user_home | is-not-empty) { [$user_home, ".config", "setup"] | path join } else { "" }), (if ($user_home | is-not-empty) { [$user_home, ".setup"] | path join } else { "" }), (if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "setup"] | path join } else { "" })] | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | length) > 0)
	if ($status) {
		if ($has_setup) { upstp --status }
		uprc --status
		upvt --status
		upsh --status
		uped --status
	} else if ($dry_run) {
		if ($has_setup) { upstp --dry-run }
		uprc --dry-run
		upvt --dry-run
		upsh --dry-run
		uped --dry-run
	} else {
		if ($has_setup) { upstp }
		uprc
		upvt
		upsh
		uped
	}
}
alias update-environment = upenv;

def upall [
	--status (-s)      # Executa auditoria e diagnóstico geral sem atualizar
	--dry-run (-n)     # Simula a atualização de todos os componentes
	...args: string
] {
	let is_status = $status
	let is_dry = $dry_run
	let has_agy = ((which agy | where type == external | length) > 0)
	let has_wsl = ((which wsl.exe | where type == external | length) > 0)
	let msys_home = ($env._MSYS_HOME? | default "")
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let has_setup = (([($env.SETUP_DIR? | default ""), (if ($user_home | is-not-empty) { [$user_home, ".local", "share", "setup"] | path join } else { "" }), (if ($user_home | is-not-empty) { [$user_home, ".config", "setup"] | path join } else { "" }), (if ($user_home | is-not-empty) { [$user_home, ".setup"] | path join } else { "" }), (if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "setup"] | path join } else { "" })] | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | length) > 0)

	if ($is_status) {
		_ui_banner "Status Global do Ecossistema"
		if ($has_setup) { upstp --status }
		uprc --status
		upvt --status
		upsh --status
		uped --status
		uptls --status
		_ui_banner "Verificação de Status Concluída"
		return
	}
	if ($is_dry) {
		_ui_banner "Simulação Global do Ecossistema (Dry-Run)"
		if ($has_setup) { upstp --dry-run }
		uprc --dry-run
		upvt --dry-run
		upsh --dry-run
		uped --dry-run
		uptls --dry-run
		_ui_banner "Simulação Concluída"
		return
	}
	_ui_banner "Atualização Global do Ecossistema e Sistema"
	upsys
	if ($has_setup) { upstp }
	uprc
	upvt
	upsh
	uped
	uptls
	if ($has_agy) { upagy }
	if ($has_wsl) { upwsl }
	clean-system
	_ui_banner "Atualização Global Concluída com Sucesso"
}

alias upprofile = uprc;
alias sync-profile = uprc;
alias update-extensions = sync-extensions;
alias upext = sync-extensions;
alias update-git = upgit;
alias plgit = upgit;
alias pull-git = upgit;
alias push-git = psgit;
alias update-editors = uped;
alias update-profile = uprc;
alias update-vault = upvt;
alias update-setup = upstp;
alias upsetup = upstp;
alias update-shell = upsh;
alias update-agy = upagy;
alias update-wsl = upwsl;
alias update-system = upsys;
alias update-all = upall;
alias u = upall;
alias cleansys = clean-system;
alias clearsys = clean-system;
alias sysclean = clean-system;
alias syscls = clean-system;
alias clear-system = clean-system;

def update-emacs-modes [] {
	let msys_home = ($env._MSYS_HOME? | default "")
	let user_home = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let emacs_paths = [
		(if ($env.HOME? | is-not-empty) { [$env.HOME, ".emacs.d"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".emacs.d"] | path join } else { "" }),
		(if ($env.APPDATA? | is-not-empty) { [$env.APPDATA, ".emacs.d"] | path join } else { "" }),
		(if ($user_home | is-not-empty) { [$user_home, ".config", "emacs"] | path join } else { "" }),
		(if ($msys_home | is-not-empty) { [$msys_home, ".emacs.d"] | path join } else { "" })
	]
	let emacs_dir = ($emacs_paths | where { |p| ($p | is-not-empty) and ([$p, ".git"] | path join | path exists) } | _first_or_null)
	if ($emacs_dir | is-empty) {
		_ui_warn "Diretório do GNU Emacs não encontrado em ~/.emacs.d ou ~/.config/emacs."
		return
	}
	_ui_step $"Atualizando submódulos Elisp locais em ($emacs_dir)..."
	^git -C $emacs_dir submodule update --init --recursive --remote --merge
	_ui_ok "Submódulos Elisp atualizados com sucesso!"
}
alias upmodes = update-emacs-modes;

def reinstall-shell [] {
	clean-cache
	_ui_step "Recarregando ambiente do NuShell..."
	let nu_config = ($env.NU_CONFIG_DIR? | default $nu.default-config-dir)
	let env_file = if ($env.NU_CONFIG_DIR? | is-not-empty) { [$nu_config, "env.nu"] | path join } else { $nu.env-path }
	let config_file = if ($env.NU_CONFIG_DIR? | is-not-empty) { [$nu_config, "config.nu"] | path join } else { $nu.config-path }
	_ui_ok "NuShell recarregado com sucesso!"
	if ($env_file | path exists) and ($config_file | path exists) {
		exec $nu.current-exe --env-config $env_file --config $config_file
	} else if ($config_file | path exists) {
		exec $nu.current-exe --config $config_file
	} else {
		exec $nu.current-exe
	}
}
alias resh = reinstall-shell;

def --wrapped bench-shell [...rest] {
	let is_win = (_is_windows)
	let is_msys = ($env.MSYSTEM? | default "" | is-not-empty)
	if (not $is_win) or $is_msys {
		let home_dir = ($env.HOME? | default ($env.USERPROFILE? | default ""))
		let msys_home = ($env._MSYS_HOME? | default "")
		let candidates = [
			($env.SHELL_REPO_DIR? | default ""),
			"/usr/local/share/shell",
			(if ($home_dir | is-not-empty) { [$home_dir, ".local", "share", "shell"] | path join } else { "" }),
			(if ($home_dir | is-not-empty) { [$home_dir, ".config", "shell"] | path join } else { "" }),
			(if ($home_dir | is-not-empty) { [$home_dir, ".shell"] | path join } else { "" }),
			(if ($msys_home | is-not-empty) { [$msys_home, ".local", "share", "shell"] | path join } else { "" })
		]
		let bench_hits = ($candidates | where { |d| ($d | is-not-empty) and ([$d, "benchmark.sh"] | path join | path exists) })
		if ($bench_hits | is-not-empty) and ((which sh | is-not-empty)) {
			let bench_sh = ([$bench_hits.0, "benchmark.sh"] | path join)
			^sh $bench_sh ...$rest
			return
		}
	}
	mut raw_iters = 8
	mut gate = false
	mut expect_iters = false
	for arg in $rest {
		if $expect_iters {
			let parsed = (try { $arg | into int } catch { 8 })
			$raw_iters = $parsed
			$expect_iters = false
		} else if ($arg == "-i") or ($arg == "--iterations") {
			$expect_iters = true
		} else if ($arg == "-g") or ($arg == "--gate") {
			$gate = true
		} else if ($arg =~ '^[0-9]+$') {
			$raw_iters = ($arg | into int)
		}
	}
	mut iters = 1
	while $iters < (if $raw_iters < 1 { 8 } else { $raw_iters }) { $iters = $iters * 2 }
	let env_file = ($nu.env-path)
	let cfg_file = ($nu.config-path)
	_ui_step $"Medindo latencia do Nushell: ($iters) iteracoes, 2 warmups, standard: 2^n..."
	for _ in 1..2 {
		^$nu.current-exe -n -c "exit"
		if (($env_file | path exists) and ($cfg_file | path exists)) {
			^$nu.current-exe --env-config $env_file --config $cfg_file -i -c "exit"
		} else {
			^$nu.current-exe -i -c "exit"
		}
	}
	let clean_ms = (1..$iters | each { |_|
		let t0 = (date now)
		^$nu.current-exe -n -c "exit"
		(((date now) - $t0) / 1ms)
	})
	let full_ms = (1..$iters | each { |_|
		let t0 = (date now)
		if (($env_file | path exists) and ($cfg_file | path exists)) {
			^$nu.current-exe --env-config $env_file --config $cfg_file -i -c "exit"
		} else if ($cfg_file | path exists) {
			^$nu.current-exe --config $cfg_file -i -c "exit"
		} else {
			^$nu.current-exe -i -c "exit"
		}
		(((date now) - $t0) / 1ms)
	})
	let c_med = ($clean_ms | math median | math round --precision 1)
	let c_min = ($clean_ms | math min | math round --precision 1)
	let c_max = ($clean_ms | math max | math round --precision 1)
	let f_med = ($full_ms | math median | math round --precision 1)
	let f_min = ($full_ms | math min | math round --precision 1)
	let f_max = ($full_ms | math max | math round --precision 1)
	let overhead = ([0.0, ($f_med - $c_med)] | math max | math round --precision 1)
	let is_ci = ($env.CI? | default "" | is-not-empty)
	let u_lim = if $is_win { 128.0 } else if $is_ci { 64.0 } else { 32.0 }
	let p_lim = if $is_win { 256.0 } else if $is_ci { 128.0 } else { 64.0 }
	let w_lim = if $is_win { 512.0 } else if $is_ci { 256.0 } else { 128.0 }
	let status = if $f_med < $u_lim { "ULTRA" } else if $f_med < $p_lim { "PASS" } else if $f_med <= $w_lim { "WARN" } else { "FAIL" }
	print ""
	print "MODE                 MEDIAN     MIN        MAX        STATUS"
	print "----------------------------------------------------------------"
	print $"nu limpo             ($c_med)ms    ($c_min)ms    ($c_max)ms"
	print $"nu + perfil          ($f_med)ms    ($f_min)ms    ($f_max)ms    ($status)"
	print $"Overhead do perfil   ($overhead)ms   [target: < ($p_lim)ms, U < ($u_lim)ms, W <= ($w_lim)ms]"
	print ""
	if $status == "FAIL" {
		_ui_err $"Benchmark Nushell FALHOU - mediana com perfil: ($f_med) ms > ($w_lim) ms"
		if $gate {
			error make { msg: $"Nushell benchmark gate failed: ($f_med)ms > ($w_lim)ms" }
		}
	} else {
		_ui_ok $"Benchmark Nushell concluido [($status)] - mediana com perfil: ($f_med) ms, delta: +($overhead) ms"
	}
}
alias bsh = bench-shell;
alias shell-bench = bench-shell;

def clean-cache [] {
	_ui_step "Limpando caches temporários do Shell..."
	let home_dir = ($env.USERPROFILE? | default ($env.HOME? | default ""))
	let cache_roots = [
		(if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "shell"] | path join } else { "" }),
		(if ($env.XDG_CACHE_HOME? | is-not-empty) { [$env.XDG_CACHE_HOME, "shell"] | path join } else { "" }),
		(if ($home_dir | is-not-empty) { [$home_dir, ".cache", "shell"] | path join } else { "" })
	] | where { |p| ($p | is-not-empty) and ($p | path exists) } | uniq
	for root in $cache_roots {
		let pat = ($"($root)/*" | str replace -a '\' '/')
		for item in (try { glob $pat } catch { [] }) {
			try { rm -rf $item }
		}
	}
	_ui_ok "Cache do Universal Shell limpo com sucesso!"
}
alias ccache = clean-cache;
alias cleancache = clean-cache;

def update-wifi [] {
	_ui_step "Auditando interfaces e perfis de rede sem fio..."
	^netsh wlan show interfaces
	_ui_ok "Status de WiFi verificado com sucesso!"
}
alias upwf = update-wifi;

def update-network [] {
	_ui_step "Auditando configurações e adaptadores de rede..."
	let pw = (_win_pwsh)
	^$pw -NoProfile -Command "Get-NetAdapter | Format-Table -AutoSize"
	_ui_ok "Rede verificada com sucesso!"
}
alias upnet = update-network;

def --wrapped net-switch [...args: string] {
	let mode = (if ($args | is-empty) { "status" } else { ($args | first | str lowercase) })
	let pw = (_win_pwsh)
	if $mode in ["status", "list", "-h", "--help"] {
		^$pw -NoProfile -Command "Get-NetAdapter | Select-Object Name,InterfaceDescription,Status,LinkSpeed | Format-Table -AutoSize"
		return
	}
	let pat = (match $mode {
		"wifi" => "*Wi-Fi*|*Wireless*|*WLAN*",
		"eth"  => "*Ethernet*",
		"usb"  => "*RNDIS*|*USB*|*Android*|*Apple Mobile*",
		"auto" => "*",
		_      => $"*($mode)*"
	})
	^$pw -NoProfile -Command $"Get-NetAdapter | Where-Object { \$_.Name -like '($pat)' -or \$_.InterfaceDescription -like '($pat)' } | Enable-NetAdapter -Confirm:\$false -ErrorAction SilentlyContinue; Get-NetAdapter | Select-Object Name,Status,LinkSpeed | Format-Table -AutoSize"
}
alias net-use = net-switch;
alias nsw = net-switch;
alias netsw = net-switch;
alias nuse = net-switch;
alias use-usb = net-switch usb;
alias sw-usb = net-switch usb;
alias use-eth = net-switch eth;
alias sw-eth = net-switch eth;
alias use-wifi = net-switch wifi;
alias sw-wifi = net-switch wifi;
alias use-auto = net-switch auto;
alias sw-auto = net-switch auto;

def _resolve_unix_vm_ctx [] {
	let home_dir = ($nu.home-dir? | default ($env.HOME? | default ""))
	let user_prof = ($env.USERPROFILE? | default $home_dir)
	let msys_root = ($env.MSYS2_ROOT? | default "C:\\msys64")
	let user_name = ($env.USERNAME? | default ($env.USER? | default ""))
	let sh_exe = if $nu.os-info.name == "windows" {
		let sh_cands = [
			([$msys_root, "usr", "bin", "sh.exe"] | path join),
			(if (which sh.exe | is-not-empty) { (which sh.exe | get 0.path) } else { "" }),
			(if (which sh | is-not-empty) { (which sh | get 0.path) } else { "" }),
			"C:\\Program Files\\Git\\usr\\bin\\sh.exe"
		]
		($sh_cands | where { |p| ($p | is-not-empty) and ($p | path exists) } | first | default "")
	} else {
		if (which sh | is-not-empty) { (which sh | get 0.path) } else { "" }
	}
	if ($sh_exe | is-empty) { return null }
	let candidates = [
		($env.SHELL_REPO_DIR? | default ""),
		($env.PWD? | default ""),
		([$env.PWD? | default "", ".."] | path join),
		"/usr/local/share/shell",
		([$home_dir, ".local", "share", "shell"] | path join),
		([$user_prof, ".local", "share", "shell"] | path join),
		(if ($user_name | is-not-empty) { ([$msys_root, "home", $user_name, ".local", "share", "shell"] | path join) } else { "" }),
		([$home_dir, "Workspace", "Environment", "Shell"] | path join)
	]
	let repo = ($candidates | where { |d| ($d | is-not-empty) and ([$d, "library", "hypervisor.sh"] | path join | path exists) } | first | default "")
	if ($repo | is-empty) { return null }
	{ sh: $sh_exe, repo: $repo }
}

def --wrapped _unix_vm_dispatch [entry: string, ...args: string] {
	let ctx = (_resolve_unix_vm_ctx)
	if $ctx == null {
		_ui_err "Repositório Shell ou 'sh' POSIX não encontrado para executar hypervisor."
		return
	}
	with-env { PYTHONUTF8: "1", PYTHONIOENCODING: "utf-8" } {
		^$ctx.sh -c '
			_repo="$1"; _fn="$2"; shift 2
			if command -v cygpath > "/dev/null" 2>&1; then
				_repo="$(cygpath -u "${_repo}" 2> "/dev/null" || printf "%s" "${_repo}")"
			fi
			[ -d "/usr/bin" ] && PATH="/usr/bin:${PATH}"
			export PATH SHELL_REPO_DIR="${_repo}"
			[ -f "${_repo}/core/detect.sh" ] && . "${_repo}/core/detect.sh" 2> "/dev/null" || true
			[ -f "${_repo}/core/ui.sh" ] && . "${_repo}/core/ui.sh" 2> "/dev/null" || true
			[ -f "${_repo}/core/elevate.sh" ] && . "${_repo}/core/elevate.sh" 2> "/dev/null" || true
			[ -f "${_repo}/core/cmd-info.sh" ] && . "${_repo}/core/cmd-info.sh" 2> "/dev/null" || true
			[ -f "${_repo}/target/freebsd/bhyve.sh" ] && [ "$(uname -s 2> "/dev/null")" = "FreeBSD" ] && . "${_repo}/target/freebsd/bhyve.sh" 2> "/dev/null" || true
			. "${_repo}/library/hypervisor.sh"
			"${_fn}" "$@"
		' _ $ctx.repo $entry ...$args
	}
}

def --wrapped _win_vm_dispatch [guest: string, ...args: string] {
	if $guest == "mx" {
		_ui_err "mx (macOS VM) é exclusivo do macOS (Virtualization.framework / IPSW automático; SO atual: 'windows')."
		return
	}
	let pw = (_win_pwsh)
	let linux_distros = ["debian", "devuan", "rocky", "alpine", "arch", "artix"]
	let vm_name = (match $guest {
		"lx" => ($env.LINUX_VM_NAME? | default "debian"),
		"fb" => ($env.FREEBSD_VM_NAME? | default "freebsd"),
		"ob" => ($env.OPENBSD_VM_NAME? | default "openbsd"),
		"nb" => ($env.NETBSD_VM_NAME? | default "netbsd"),
		"ix" => ($env.ILLUMOS_VM_NAME? | default "omnios"),
		"wn" => ($env.WINDOWS_VM_NAME? | default "windows"),
		_    => $guest
	})
	let vm_user = (match $guest {
		"lx" => ($env.LINUX_HOST_USER? | default "debian"),
		"fb" => ($env.FREEBSD_HOST_USER? | default "freebsd"),
		"ob" => ($env.OPENBSD_HOST_USER? | default "openbsd"),
		"nb" => ($env.NETBSD_HOST_USER? | default "netbsd"),
		"ix" => ($env.ILLUMOS_HOST_USER? | default "omnios"),
		"wn" => ($env.WINDOWS_HOST_USER? | default "Administrator"),
		_    => "root"
	})
	let action = (if ($args | is-empty) { "" } else { ($args | first) })
	let rest = (if ($args | length) > 1 { ($args | skip 1) } else { [] })
	if $action in ["-h", "--help", "help"] {
		return $"Uso: ($guest) [create|bootstrap|destroy|start|stop|restart|status|console|ip|snapshot|ssh] \(Windows QEMU+WHPX; Linux distros: ($linux_distros | str join ', ')\)"
	}
	if $action in ["-i", "--info"] {
		return $"($vm_name) \(($guest)\)"
	}
	let sh_candidates = [
		(if (which sh | is-not-empty) { (which sh | get 0.path) } else { "" }),
		([$env.MSYS2_ROOT? | default "C:\\msys64", "usr", "bin", "sh.exe"] | path join)
	]
	let sh_exe = ($sh_candidates | where { |p| ($p | is-not-empty) and ($p | path exists) } | first | default "")
	if ($sh_exe | is-empty) {
		_ui_err $"MSYS2/POSIX sh necessário para ($action)."
		return
	}
	let home_dir = ($nu.home-dir? | default ($env.HOME? | default ($env.USERPROFILE? | default "")))
	let setup_candidates = [
		($env.SETUP_DIR? | default ""),
		([$home_dir, ".local", "share", "setup"] | path join),
		(if ($env._MSYS_HOME? | is-not-empty) { [$env._MSYS_HOME, ".local", "share", "setup"] | path join } else { "" }),
		([$home_dir, "Workspace", "Environment", "Setup"] | path join)
	]
	let setup_dir = ($setup_candidates | where { |d| ($d | is-not-empty) and ([$d, "common", "vm", "backend-qemu.sh"] | path join | path exists) } | first | default "")
	if ($setup_dir | is-empty) {
		_ui_err "Backend QEMU 'common/vm/backend-qemu.sh' não encontrado no Setup."
		return
	}
	let hv_script = ([$setup_dir, "common", "vm", "backend-qemu.sh"] | path join)
	let hv_fwd = ($hv_script | str replace -a "\\" "/")
	let hv_posix = (if ($hv_fwd | str contains ":") {
		let drive = ($hv_fwd | str substring 0..0 | str downcase)
		$"/($drive)($hv_fwd | str substring 2..)"
	} else {
		$hv_fwd
	})
	if $action in ["create", "init", "bootstrap"] {
		if $action == "bootstrap" {
			let ip_val = (^$sh_exe $hv_posix "ip" $vm_name | str trim)
			let boot_fwd = (([$setup_dir, "common", "vm", "bootstrap.sh"] | path join) | str replace -a "\\" "/")
			let boot_posix = (if ($boot_fwd | str contains ":") {
				let drive = ($boot_fwd | str substring 0..0 | str downcase)
				$"/($drive)($boot_fwd | str substring 2..)"
			} else {
				$boot_fwd
			})
			^$sh_exe $boot_posix $guest $vm_user $ip_val ...$rest
		} else {
			let create_fwd = (([$setup_dir, "common", "vm", "vm-create.sh"] | path join) | str replace -a "\\" "/")
			let create_posix = (if ($create_fwd | str contains ":") {
				let drive = ($create_fwd | str substring 0..0 | str downcase)
				$"/($drive)($create_fwd | str substring 2..)"
			} else {
				$create_fwd
			})
			^$sh_exe $create_posix $guest --name $vm_name ...$rest
		}
		return
	}
	if $action in ["start", "--start", "-s", "up", "stop", "--stop", "-c", "down", "restart", "--restart", "-r", "status", "--status", "info", "console", "--console", "destroy", "rm", "snapshot", "snap", "ip"] {
		let norm = (match $action {
			"start" | "--start" | "-s" | "up"       => "start",
			"stop" | "--stop" | "-c" | "down"       => "stop",
			"restart" | "--restart" | "-r"          => "restart",
			"status" | "--status" | "info"          => "status",
			"console" | "--console"                 => "console",
			"destroy" | "rm"                        => "destroy",
			"snapshot" | "snap"                     => "snapshot",
			_                                       => "ip"
		})
		^$sh_exe $hv_posix $norm $vm_name ...$rest
		return
	}
	if $action in ["ps", "-ps", "--list", "-l", "list"] {
		^$sh_exe $hv_posix "status" $vm_name
		return
	}
	^$sh_exe $hv_posix "ensure" $vm_name | ignore
	let ip = (^$sh_exe $hv_posix "ip" $vm_name | str trim)
	if ($ip | is-empty) {
		_ui_err $"IP da VM '($vm_name)' não resolvido no QEMU."
		return
	}
	let raw_port = (^$sh_exe $hv_posix "port" $vm_name | str trim)
	let vm_port = (if ($raw_port | is-empty) { "2222" } else { $raw_port })
	let known_hosts = (if (_is_windows) { "NUL" } else { "/dev/null" })
	if ($action | is-empty) {
		^ssh -p $vm_port -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no -o $"UserKnownHostsFile=($known_hosts)" -o $"GlobalKnownHostsFile=($known_hosts)" -o LogLevel=ERROR -t $"($vm_user)@($ip)"
	} else if $action == "ssh" {
		^ssh -p $vm_port -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no -o $"UserKnownHostsFile=($known_hosts)" -o $"GlobalKnownHostsFile=($known_hosts)" -o LogLevel=ERROR $"($vm_user)@($ip)" ...$rest
	} else {
		^ssh -p $vm_port -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=no -o $"UserKnownHostsFile=($known_hosts)" -o $"GlobalKnownHostsFile=($known_hosts)" -o LogLevel=ERROR $"($vm_user)@($ip)" $action ...$rest
	}
}

def --wrapped _vm_dispatch [guest: string, ...args: string] {
	let ctx = (_resolve_unix_vm_ctx)
	if $ctx != null {
		_unix_vm_dispatch $guest ...$args
	} else if $nu.os-info.name == "windows" {
		_win_vm_dispatch $guest ...$args
	} else {
		_ui_err "Repositório Shell ou 'sh' POSIX não encontrado para executar hypervisor."
	}
}

def _native_virt_guest [] {
	match $nu.os-info.name {
		"windows" => "wn",
		"macos"   => "mx",
		"freebsd" => "fb",
		"openbsd" => "ob",
		"netbsd"  => "nb",
		"linux"   => "lx",
		"illumos" | "solaris" => "ix",
		_         => "lx"
	}
}

def --wrapped linux [...args: string] { _vm_dispatch "lx" ...$args }
def --wrapped lx [...args: string] { _vm_dispatch "lx" ...$args }
def --wrapped virt [...args: string] { _vm_dispatch (_native_virt_guest) ...$args }
def --wrapped freebsd [...args: string] { _vm_dispatch "fb" ...$args }
def --wrapped fb [...args: string] { _vm_dispatch "fb" ...$args }
def --wrapped openbsd [...args: string] { _vm_dispatch "ob" ...$args }
def --wrapped ob [...args: string] { _vm_dispatch "ob" ...$args }
def --wrapped netbsd [...args: string] { _vm_dispatch "nb" ...$args }
def --wrapped nb [...args: string] { _vm_dispatch "nb" ...$args }
def --wrapped illumos [...args: string] { _vm_dispatch "ix" ...$args }
def --wrapped ix [...args: string] { _vm_dispatch "ix" ...$args }
def --wrapped windows-vm [...args: string] { _vm_dispatch "wn" ...$args }
def --wrapped wn [...args: string] { _vm_dispatch "wn" ...$args }
def --wrapped macos-vm [...args: string] { _vm_dispatch "mx" ...$args }
def --wrapped mx [...args: string] { _vm_dispatch "mx" ...$args }
def --wrapped android [...args: string] { _unix_vm_dispatch "android" ...$args }
def --wrapped ad [...args: string] { _unix_vm_dispatch "ad" ...$args }
def --wrapped freebsd-container [...args: string] { _unix_vm_dispatch "freebsd-container" ...$args }
def --wrapped fbc [...args: string] { _unix_vm_dispatch "fbc" ...$args }
def --wrapped linux-container [...args: string] { _unix_vm_dispatch "linux-container" ...$args }
def --wrapped lxc [...args: string] { _unix_vm_dispatch "lxc" ...$args }
def --wrapped illumos-container [...args: string] { _unix_vm_dispatch "ixc" ...$args }
def --wrapped ixc [...args: string] { _unix_vm_dispatch "ixc" ...$args }
def --wrapped container [...args: string] { _unix_vm_dispatch "container" ...$args }
def --wrapped cntr [...args: string] { _unix_vm_dispatch "cntr" ...$args }
def --wrapped vms [...args: string] { _unix_vm_dispatch "vms" ...$args }


def ushell-complete-vm [] { ["create", "bootstrap", "destroy", "start", "stop", "restart", "list", "status", "console", "shell", "exec", "ssh", "snapshot", "--pwd", "-C", "--root", "-u", "--user", "--virgin", "--shell", "--env", "--server", "--dev", "--icpc", "--contest", "--distro", "--setup", "--with", "--vault", "--no-bootstrap", "--share", "--share-ro", "--no-share", "--version", "--fs", "--name", "-n", "--force", "--help"] }
def ushell-complete-linux-distros [] { ["debian", "devuan", "rocky", "alpine", "arch", "artix"] }
def ushell-complete-rp [] { ["manual", "system", "agent", "save", "status", "list", "restore", "clean", "backend", "stage", "next", "promote", "confirm", "rename", "activate", "-a", "--all", "-h", "--help", "-i", "--info"] }
def _rp_win_is_admin [] {
	let ov = ($env.RESTORE_WIN_ADMIN_OVERRIDE? | default "")
	if ($ov | is-not-empty) { return ($ov == "1") }
	if (which net.exe | is-not-empty) {
		return ((^net.exe session | complete).exit_code == 0)
	}
	false
}
def --wrapped restore-point [...args: string@ushell-complete-rp] {
	if not (_is_windows) {
		_unix_vm_dispatch "restore-point" ...$args
		return
	}
	let pw = (_win_pwsh)
	let sub = if ($args | is-empty) { "list" } else { $args | get 0 }
	match $sub {
		"-h" | "--help" | "help" => {
			print "Uso: restore-point [comando|slot] (aliases: rp, checkpoint)\nComandos: status, list, manual, save [nome], system, agent, restore <id>, clean, backend"
		}
		"backend" => { "ntfs-vss" }
		"status" | "list" => {
			if not (_rp_win_is_admin) {
				_ui_warn "Listar pontos de restauração [ntfs-vss] requer shell elevado (Administrador)."
				return
			}
			^$pw -NoProfile -Command "Get-ComputerRestorePoint | Format-Table SequenceNumber, CreationTime, Description -AutoSize"
		}
		"restore" | "activate" => {
			let id = ($args | _nth_or_empty 1)
			if ($id | is-empty) {
				print "Uso: rp restore <SequenceNumber>"
				return
			}
			if not (_rp_win_is_admin) {
				_ui_err "Restaurar ponto [ntfs-vss] requer shell elevado (Administrador)."
				return
			}
			^$pw -NoProfile -Command $"Restore-Computer -RestorePoint ($id)"
		}
		"clean" => {
			if not (_rp_win_is_admin) {
				_ui_warn "Limpar pontos de restauração [ntfs-vss] requer shell elevado (Administrador)."
				return
			}
			if (which vssadmin.exe | is-not-empty) {
				^vssadmin.exe delete shadows /for=C: /oldest /quiet | ignore
			}
			_ui_ok "Limpeza concluída [ntfs-vss]!"
		}
		_ => {
			let slot = if ($sub in ["save", "checkpoint"]) {
				let next = ($args | _nth_or_empty 1)
				if ($next | is-empty) { "manual" } else { $next }
			} else { $sub }
			if ($slot !~ '^[a-zA-Z0-9._-]+$') or ($slot | str starts-with "-") {
				_ui_err $"Slot inválido '($slot)'."
				return
			}
			if not (_rp_win_is_admin) {
				if ($slot in ["system", "agent"]) {
					_ui_info "Ponto de restauração [ntfs-vss] ignorado (requer shell elevado como Administrador)."
				} else {
					_ui_warn "Ponto de restauração [ntfs-vss] requer shell elevado (Administrador)."
				}
				return
			}
			let ts = (date now | format date "%Y%m%d-%H%M%S")
			^$pw -NoProfile -Command $"Checkpoint-Computer -Description 'env-auto-($slot)-($ts)' -RestorePointType MODIFY_SETTINGS"
		}
	}
}
def --wrapped rp [...args: string@ushell-complete-rp] { restore-point ...$args }
def --wrapped checkpoint [...args: string@ushell-complete-rp] {
	if ($args | is-empty) { restore-point "manual" } else { restore-point ...$args }
}

### ================================
### PARIDADE POSIX
### ================================
def --wrapped agy-export [...args: string] {
	let py = if (which python3 | is-not-empty) { "python3" } else if (which python | is-not-empty) { "python" } else { "" }
	if ($py | is-empty) {
		_ui_err "python3/python não encontrado no PATH para executar agy-export."
		return
	}
	let cands = [
		($env.SHELL_REPO_DIR? | default ""),
		(if ($env._MSYS_HOME? | default "" | is-not-empty) { [$env._MSYS_HOME, ".local", "share", "shell"] | path join } else { "" }),
		([$env.HOME? | default ($env.USERPROFILE? | default ""), ".local", "share", "shell"] | path join),
		"/usr/local/share/shell"
	] | where { |c| ($c | is-not-empty) and ([$c, ".scripts", "agy-export.py"] | path join | path exists) }
	if ($cands | is-empty) {
		_ui_err "Script .scripts/agy-export.py não encontrado no runtime do Shell."
		return
	}
	let script = ([$cands.0, ".scripts", "agy-export.py"] | path join)
	with-env { PYTHONDONTWRITEBYTECODE: "1", PYTHONUTF8: "1" } {
		^$py -B $script ...$args
	}
}
alias agy-exp = agy-export
alias agye = agy-export

def --wrapped net-heal [...args: string] {
	if $nu.os-info.name == "windows" {
		if (which ipconfig.exe | is-not-empty) { ^ipconfig.exe /flushdns | ignore }
		let pw = if (which pwsh | is-not-empty) { "pwsh" } else { "powershell" }
		^$pw -NoProfile -Command "Get-NetAdapter | Where-Object Status -eq 'Up' | Format-Table Name, InterfaceDescription, LinkSpeed -AutoSize"
	} else {
		let sh_bin = if (which sh | is-not-empty) { "sh" } else { "bash" }
		let repo = ($env.SHELL_REPO_DIR? | default ([$env.HOME, ".local", "share", "shell"] | path join))
		^$sh_bin -c $'export SHELL_REPO_DIR="($repo)"; . "$SHELL_REPO_DIR/shell.sh" 2>/dev/null; net-heal "$@"' -- ...$args
	}
}
alias nheal = net-heal
alias wifi-heal = net-heal


### ================================
### PARIDADE MULTI-PLATAFORMA
### ================================
def --wrapped agy-kvm [...args: string] { _unix_vm_dispatch "agy-kvm" ...$args }
def --wrapped agy-vz [...args: string] { _unix_vm_dispatch "agy-vz" ...$args }
def --wrapped userland [...args: string] { _unix_vm_dispatch "userland" ...$args }
def --wrapped gnu [...args: string] { _unix_vm_dispatch "gnu" ...$args }
def --wrapped bsd [...args: string] { _unix_vm_dispatch "bsd" ...$args }
def --wrapped profile-run [...args: string] { _unix_vm_dispatch "profile-run" ...$args }
alias profile = profile-run;
alias prfl = profile-run;
def --wrapped setup-run [...args: string] { _unix_vm_dispatch "setup-run" ...$args }
alias stp = setup-run;
def --wrapped vault-run [...args: string] { _unix_vm_dispatch "vault-run" ...$args }
alias vault = vault-run;
alias vlt = vault-run;
def --wrapped vault-backup [...args: string] { _unix_vm_dispatch "vault-backup" ...$args }
def --wrapped vault-age-keygen [...args: string] { _unix_vm_dispatch "vault-age-keygen" ...$args }
def --wrapped vault-age-encrypt [...args: string] { _unix_vm_dispatch "vault-age-encrypt" ...$args }
def --wrapped vault-age-decrypt [...args: string] { _unix_vm_dispatch "vault-age-decrypt" ...$args }
def --wrapped vcs-commit [...args: string] { ^git commit ...$args }
def --wrapped vcs-pull [...args: string] { ^git pull ...$args }
def --wrapped vcs-push [...args: string] { ^git push ...$args }
def --wrapped vcs-switch [...args: string] { ^git switch ...$args }
def --wrapped vcs-branch [...args: string] { ^git branch ...$args }
alias gbr = vcs-branch;
def --wrapped vcs-add [...args: string] { ^git add ...$args }
def --wrapped vcs-revert [...args: string] { ^git revert ...$args }
alias grev = vcs-revert;
def --wrapped vcs-log [...args: string] { ^git log --oneline --graph --decorate ...$args }
def hist-search [query?: string] {
	if ($query | is-not-empty) { history | where command =~ $query } else { history }
}
def update-pnpm [] { if (which pnpm | is-not-empty) { ^pnpm update -g } else { _ui_info "pnpm nao instalado." } }
alias uppnpm = update-pnpm;
def update-bun [] { if (which bun | is-not-empty) { ^bun upgrade } else { _ui_info "bun nao instalado." } }
alias upbun = update-bun;
def update-deno [] { if (which deno | is-not-empty) { ^deno upgrade } else { _ui_info "deno nao instalado." } }
alias updeno = update-deno;
def update-uv [] { if (which uv | is-not-empty) { ^uv tool upgrade --all } else { _ui_info "uv nao instalado." } }
alias upuv = update-uv;
def update-pipx [] { if (which pipx | is-not-empty) { ^pipx upgrade-all } else { _ui_info "pipx nao instalado." } }
alias uppipx = update-pipx;
def update-rustup [] { if (which rustup | is-not-empty) { ^rustup update } else { _ui_info "rustup nao instalado." } }
alias uprust = update-rustup;
alias uprustup = update-rustup;
def update-cargo [] { if (which cargo-install-update | is-not-empty) { ^cargo install-update -a } else { _ui_info "cargo-install-update nao instalado." } }
alias upcargo = update-cargo;
def update-go [] { if (which go | is-not-empty) { ^go version } else { _ui_info "go nao instalado." } }
alias upgo = update-go;
def update-zig [] { if (which zig | is-not-empty) { ^zig version } else { _ui_info "zig nao instalado." } }
alias upzig = update-zig;
def update-gem [] { if (which gem | is-not-empty) { ^gem update --user-install } else { _ui_info "gem nao instalado." } }
alias upgem = update-gem;
def update-composer [] { if (which composer | is-not-empty) { ^composer global update } else { _ui_info "composer nao instalado." } }
alias upcomposer = update-composer;
def update-mise [] { if (which mise | is-not-empty) { ^mise upgrade } else { _ui_info "mise nao instalado." } }
alias upmise = update-mise;

# EOF
