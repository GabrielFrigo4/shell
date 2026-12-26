# ----------------------------------------------------------------
# Module: NuShell Unix Fast Interactive Configuration (Tier B)
# ----------------------------------------------------------------

def _u_first [] { if ($in | is-empty) { null } else { $in | first } }

### ================================
### ENVIRONMENT & PATH
### ================================

$env.ENV_CONVERSIONS = {
	"PATH": {
		from_string: { |s| $s | split row (char esep) }
		to_string: { |v| $v | str join (char esep) }
	}
}

$env.HOME = ($env.HOME? | default "~")

let _raw_path = ($env.PATH? | default [])
let _initial_path = if ($_raw_path | describe | str starts-with "list") { $_raw_path } else { $_raw_path | split row (char esep) }
let _valid_extra = ([
	($env.HOME | path join .local bin)
	($env.HOME | path join .cargo bin)
	($env.HOME | path join .platformio penv bin)
	"/opt/homebrew/bin"
	"/usr/pkg/bin"
	"/usr/local/bin"
] | where { |p| $p | path exists })
$env.PATH = ($_valid_extra | append ($_initial_path | where { |p| $p | is-not-empty }) | uniq)

$env.EMACS_SOCKET_NAME = ($env.HOME | path join ".emacs.d" "var" "server" "auth" "server")
$env.EMACS_SERVER_FILE = ($env.EMACS_SERVER_FILE? | default $env.EMACS_SOCKET_NAME)
$env.MICRO_TRUECOLOR = 1
$env.PYTHONPYCACHEPREFIX = (if ($env.XDG_CACHE_HOME? | is-not-empty) { [$env.XDG_CACHE_HOME, "pycache"] | path join } else { [$env.HOME, ".cache", "pycache"] | path join })

if not ($env.ENV? | default "" | is-not-empty) {
	let _os_lc = ($nu.os-info.name | str lowercase)
	if $_os_lc == "openbsd" and ([$env.HOME, ".kshrc"] | path join | path exists) {
		$env.ENV = ([$env.HOME, ".kshrc"] | path join)
	} else if $_os_lc == "freebsd" and ([$env.HOME, ".shrc"] | path join | path exists) {
		$env.ENV = ([$env.HOME, ".shrc"] | path join)
	}
}

if not ($env.SHELL_REPO_DIR? | default "" | is-not-empty) {
	let _active_shell = ([
		($env.HOME | path join ".local" "share" "shell")
		($env.HOME | path join ".config" "shell")
		($env.HOME | path join ".shell")
		"/usr/local/share/shell"
	] | where { |p| [$p, "shell.sh"] | path join | path exists } | _u_first)
	if ($_active_shell | is-not-empty) { $env.SHELL_REPO_DIR = $_active_shell }
}

### ================================
### PROMPT THEME
### ================================

let _os_id = ($nu.os-info.name | str lowercase)
let _sys_host = (try { sys host } catch { {} })
let _host_os_ver = (try { $_sys_host.os_version? | default "" | into string } catch { "" })
let _host_kver = (try { $_sys_host.kernel_version? | default "" | into string | split row '-' | get 0 } catch { "" })
mut _os_icon = ""
mut _os_color = "blue"
mut _os_label = ""
mut _os_kernel = ""
mut _os_kernel_icon = ""

if $_os_id == "linux" {
	$_os_icon = ""
	mut _did = ""
	mut _vid = ""
	if ("/etc/os-release" | path exists) {
		let _rel = (try { open --raw /etc/os-release } catch { "" })
		$_did = (try { $_rel | parse -r '(?m)^ID="?([^"\r\n]+)"?' | each { |it| $it.capture0 } | _u_first | default "" | str lowercase } catch { "" })
		$_vid = (try { $_rel | parse -r '(?m)^VERSION_ID="?([^"\r\n]+)"?' | each { |it| $it.capture0 } | _u_first | default "" } catch { "" })
	}
	$_os_icon = match $_did {
		"fedora" => "", "arch" => "", "manjaro" => "", "endeavouros" => "",
		"garuda" => "󰛓", "cachyos" => "", "artix" => "", "debian" => "",
		"devuan" => "", "ubuntu" => "", "linuxmint" | "mint" => "", "pop" => "",
		"kali" => "", "alpine" => "", "void" => "", "gentoo" => "",
		"nixos" => "", "rocky" => "", "alma" | "almalinux" => "",
		"centos" => "", "rhel" => "", "ol" | "oracle" | "oraclelinux" => "󰌷",
		"azurelinux" | "mariner" => "󰠅", "amzn" | "amazon" | "amazonlinux" => "",
		"flatcar" => "", "talos" => "󱃾", "omnios" | "illumos" => "",
		"opensuse-tumbleweed" | "opensuse-leap" | "opensuse" | "sles" => "",
		_ => ""
	}
	if ($_did in ["debian", "raspbian"]) and ("/etc/debian_version" | path exists) {
		let _dv = (try { open --raw /etc/debian_version | lines | first | str trim } catch { "" })
		if ($_dv =~ '^[0-9]') { $_os_label = $_dv }
	} else if $_did == "alpine" and ("/etc/alpine-release" | path exists) {
		$_os_label = (try { open --raw /etc/alpine-release | lines | first | str trim } catch { "" })
	} else if $_did == "devuan" and ($_vid | is-empty) and ("/etc/devuan_version" | path exists) {
		$_os_label = (try { open --raw /etc/devuan_version | lines | first | str trim } catch { "" })
	}
	if ($_os_label | is-empty) {
		$_os_label = if ($_vid | is-not-empty) { $_vid } else if ($_did in ["arch", "artix", "cachyos", "endeavouros", "garuda", "void", "gentoo"]) { "rolling" } else if ($_host_kver | is-not-empty) { $_host_kver } else { "linux" }
	}
	if ($_host_kver | is-not-empty) { $_os_kernel = $_host_kver; $_os_kernel_icon = "" }
} else if $_os_id == "freebsd" {
	$_os_icon = ""; $_os_color = "red"
	$_os_label = if ($_host_os_ver | is-not-empty) { $_host_os_ver | split row '-' | get 0 } else { "FreeBSD" }
} else if $_os_id == "openbsd" {
	$_os_icon = ""; $_os_color = "yellow"
	$_os_label = if ($_host_os_ver | is-not-empty) { $_host_os_ver | split row '-' | get 0 } else { "OpenBSD" }
} else if $_os_id == "netbsd" {
	$_os_icon = ""; $_os_color = "yellow"
	$_os_label = if ($_host_os_ver | is-not-empty) { $_host_os_ver | split row '-' | get 0 } else { "NetBSD" }
} else if $_os_id == "macos" {
	$_os_icon = ""; $_os_color = "cyan"
	$_os_label = if ($_host_os_ver | is-not-empty) { $_host_os_ver } else { "macOS" }
} else if ($_os_id in ["solaris", "illumos"]) {
	$_os_icon = if $_os_id == "solaris" { "󰖨" } else { "" }; $_os_color = "yellow"
	$_os_label = if ($_host_os_ver | is-not-empty) { $_host_os_ver } else { $_os_id }
} else {
	$_os_label = if ($_host_os_ver | is-not-empty) { $_host_os_ver | split row '-' | get 0 } else { $_os_id }
}

$env.PROMPT_OS_NAME = $_os_label
$env.PROMPT_OS_ICON = $_os_icon
$env.PROMPT_OS_COLOR = $_os_color
$env.PROMPT_OS_KERNEL = $_os_kernel
$env.PROMPT_OS_KERNEL_ICON = $_os_kernel_icon
$env.PROMPT_IS_ADMIN = (if ($env.PROMPT_IS_ADMIN? | is-not-empty) {
	($env.PROMPT_IS_ADMIN | into string | str lowercase) in ["1", "true", "yes"]
} else {
	(($env.USER? | default "") == "root")
})

def create_left_prompt [] {
	let gray = (ansi -e '90m'); let blue = (ansi -e '94m'); let green = (ansi -e '92m')
	let yellow = (ansi -e '93m'); let magenta = (ansi -e '95m'); let cyan = (ansi -e '96m')
	let red = (ansi -e '91m'); let white = (ansi -e '97m'); let reset = (ansi reset)
	let time = (date now | format date "%H:%M:%S")
	let date = (date now | format date "%d/%m/%y")
	let home_dir = ($env.HOME? | default "~")
	let leaf = ($env.PWD | path basename)
	let dir = (if ($env.PWD == $home_dir) { "~" } else if ($leaf | is-empty) { $env.PWD } else { $leaf })
	let is_admin = ($env.PROMPT_IS_ADMIN? | default false)
	let user = if $is_admin { "root" } else { ($env.USER? | default "user") }
	mut style = ($env.PROMPT_STYLE? | default "multi")
	if not ($style in ["multi", "multi-mini", "single", "single-mini"]) { $style = "single" }

	mut branch_name = ""
	mut is_dirty = false
	let branch = (do { ^git symbolic-ref --short HEAD } | complete)
	if $branch.exit_code == 0 and ($branch.stdout | str trim | is-not-empty) {
		$branch_name = ($branch.stdout | str trim)
	} else {
		let sha = (do { ^git rev-parse --short HEAD } | complete)
		if $sha.exit_code == 0 and ($sha.stdout | str trim | is-not-empty) {
			$branch_name = $"HEAD@($sha.stdout | str trim)"
		}
	}
	if ($branch_name | is-not-empty) {
		let dirty_check = (do { ^git status --porcelain=v1 -uno --ignore-submodules=dirty } | complete)
		$is_dirty = ($dirty_check.stdout | str trim | is-not-empty)
	}
	let indicator = (if $is_dirty { $"($yellow)*" } else { "" })
	let user_color = (if $is_admin { $magenta } else { $green })
	let user_icon_color = (if $is_admin { $red } else { $blue })
	let arrow_color = (if $is_admin { $red } else { $blue })
	let os_icon = ($env.PROMPT_OS_ICON? | default "")
	let os_name = ($env.PROMPT_OS_NAME? | default "unix")
	let os_color = match ($env.PROMPT_OS_COLOR? | default "blue") {
		"red" => $red, "green" => $green, "yellow" => $yellow,
		"magenta" => $magenta, "cyan" => $cyan, "white" => $white, _ => $blue
	}
	let os_kernel = ($env.PROMPT_OS_KERNEL? | default "")
	let os_kernel_icon = ($env.PROMPT_OS_KERNEL_ICON? | default "󰣆")
	let k_seg = (if ($os_kernel | is-not-empty) { $" ($blue)($os_kernel_icon) ($magenta)($os_kernel)" } else { "" })

	if $style == "single-mini" {
		let git_s = (if ($branch_name | is-not-empty) { $" ($red)󰊢 ($magenta)($branch_name)($indicator)" } else { "" })
		return $"($blue) ($magenta)nu ($yellow) ($cyan)($dir)($git_s) ($arrow_color)($reset) "
	}
	if $style == "single" {
		let git_s = (if ($branch_name | is-not-empty) { $" ($red)󰊢 ($magenta)($branch_name)($indicator)" } else { "" })
		return $"($gray)($os_color)($os_icon) ($magenta)($os_name)($k_seg) ($blue) ($magenta)nu($gray) ($yellow) ($cyan)($dir)($git_s) ($arrow_color)($reset) "
	}
	if $style == "multi-mini" {
		let root_info = (if $is_admin { $"─($gray)($user_icon_color) ($user_color)($user)($gray)" } else { "" })
		let git_m = (if ($branch_name | is-not-empty) { $"─($gray)($red)󰊢 ($magenta)($branch_name)($indicator)($gray)" } else { "" })
		return $"\n($gray)┌─($os_color)($os_icon) ($magenta)($os_name) ($blue) ($magenta)nu($gray)─($yellow) ($cyan)($dir)($gray)($root_info)($git_m)\n($gray)└─($arrow_color)($reset) "
	}
	let git_info = (if ($branch_name | is-not-empty) { $" ($gray)($red)󰊢 ($magenta)($branch_name)($indicator)($gray)" } else { "" })
	let line1 = $"($gray)($os_color)($os_icon) ($magenta)($os_name)($k_seg) ($blue) ($magenta)nu($gray)"
	let line2 = $"($gray)┌──($blue) ($green)($time)($gray)─($blue) ($green)($date)($gray)─($yellow) ($cyan)($dir)($gray)─ ($user_icon_color) ($user_color)($user)($gray)($git_info)"
	let line3 = $"($gray)└─($arrow_color)($reset) "
	$"\n($line1)\n($line2)\n($line3)"
}

$env.PROMPT_COMMAND = { || create_left_prompt }
$env.PROMPT_COMMAND_RIGHT = { || "" }
$env.PROMPT_INDICATOR = { || "" }

### ================================
### INTERACTIVE CONFIG & COMPLETER
### ================================

$env.config.buffer_editor = ($env.EDITOR? | default "vim")
$env.config.show_banner = false
$env.config.completions.external.enable = true
$env.config.completions.external.max_results = 100
$env.config.completions.external.completer = {|place|
	let spans = if (($place | describe) | str starts-with "record") { $place.command } else { $place }
	if ($spans | is-empty) { return null }
	let cmd_name = ($spans.0 | path basename | str lowercase)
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
			let cur = if (($spans | length) > 1) { ($spans | last) } else { "" }
			for g in ($spec.groups | values) {
				if ($cmd_name in $g.commands) {
					let raw_subs = ($g | get -o subcommands | default [])
					let raw_flgs = ($g | get -o flags | default [])
					let subs = ($raw_subs | each {|it| { value: ($it | get 0), description: (if (($it | length) > 1) { $it | get 1 } else { $it | get 0 }) } })
					let flgs = ($raw_flgs | each {|it| { value: ($it | get 0), description: (if (($it | length) > 1) { $it | get 1 } else { $it | get 0 }) } })
					return ($subs | append $flgs | where {|x| $x.value | str starts-with $cur })
				}
			}
		}
	}
	null
}

### ================================
### VAULT SINGLE-PASS .ENV LOADER
### ================================

let _active_vault = ([
	($env.VAULT_DIR? | default "")
	($env.HOME | path join ".local" "share" "vault")
	($env.HOME | path join ".config" "vault")
	($env.HOME | path join ".vault")
] | where { |p| ($p | is-not-empty) and ($p | path exists) } | _u_first)

if ($_active_vault | is-not-empty) {
	$env.VAULT_DIR = $_active_vault
	let _env_files = (glob $"($_active_vault)/*/*.env" | where { |f|
		let b = ($f | path basename)
		(not ($b | str contains "template")) and (not ($b | str contains "example"))
	})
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
			if ($raw_bytes == null) or (try { (($raw_bytes | bytes at 0..15 | bytes index-of 0x[4749544352595054]) >= 0) } catch { true }) { continue }
		}
		let raw_lines = (try {
			$raw_bytes | decode utf-8 | lines | where { |it|
				let t = ($it | str trim)
				($t | is-not-empty) and (not ($t | str starts-with '#')) and ($t | str contains '=')
			}
		} catch { [] })
		for line in $raw_lines {
			let parts = ($line | split row -n 2 '=')
			let key = ($parts | get 0 | str trim | str replace -r '^export\s+' '')
			if ($key | is-empty) { continue }
			mut val = ($parts | get 1 | str trim | str replace -r '^"(.*)"$' '$1' | str replace -r "^'(.*)'$" '$1')
			$val = ($val | str replace -r '\$\{VAULT_DIR:-[^\}]+\}' $_active_vault | str replace -a '${VAULT_DIR}' $_active_vault | str replace -a '$VAULT_DIR' $_active_vault | str replace -a '${HOME}' $env.HOME | str replace -a '$HOME' $env.HOME)
			$_vault_env = ($_vault_env | upsert $key $val)
		}
	}
	if ($_vault_env | is-not-empty) { load-env $_vault_env }
}

### ================================
### HOT NATIVE COMMANDS & DISPATCH
### ================================

def _u_shell_repo [] {
	if ($env.SHELL_REPO_DIR? | is-not-empty) and ([$env.SHELL_REPO_DIR, "shell.sh"] | path join | path exists) {
		return $env.SHELL_REPO_DIR
	}
	for c in [($env.HOME | path join ".local" "share" "shell"), ($env.HOME | path join ".config" "shell"), ($env.HOME | path join ".shell"), "/usr/local/share/shell", ($env.HOME | path join "Workspace" "Environment" "Shell"), $env.PWD] {
		if ([$c, "shell.sh"] | path join | path exists) { return $c }
	}
	""
}

def --wrapped _u_posix [cmd: string, ...args] {
	let repo = (_u_shell_repo)
	if ($repo | is-empty) { error make { msg: "SHELL_REPO_DIR não encontrado." } }
	^sh -c '. "$1/shell.sh" && shift && "$@"' _ $repo $cmd ...$args
}

def --wrapped bench-shell [...rest] {
	let repo = (_u_shell_repo)
	let bench = if ($repo | is-not-empty) { [$repo, "benchmark.sh"] | path join } else { "" }
	if ($bench | is-empty) or (not ($bench | path exists)) {
		error make { msg: "benchmark.sh não encontrado em SHELL_REPO_DIR." }
	}
	^sh $bench ...$rest
}
alias bsh = bench-shell
alias shell-bench = bench-shell

def --wrapped update-shell [...rest] {
	_u_posix "update-shell" ...$rest
	let repo = (_u_shell_repo)
	let src = ([$repo, "target", "common", "nushell", "config.unix.nu"] | path join)
	let cfg_dir = ($nu.config-path | path dirname)
	if ($src | path exists) and ($cfg_dir | path exists) {
		let dst = ([$cfg_dir, "config.nu"] | path join)
		let is_same = if ($dst | path exists) { try { ($dst | path expand) == ($src | path expand) } catch { false } } else { false }
		if not $is_same { try { cp -f $src $dst } }
		let stale_env = ([$cfg_dir, "env.nu"] | path join)
		if ($stale_env | path exists) { try { rm -f $stale_env } }
	}
}
alias upsh = update-shell

def reload-shell [] { exec ^nu --config $nu.config-path }
alias resh = reinstall-shell

def --env mkcd [dir: string] { mkdir $dir; cd $dir }
def --env up [n: int = 1] {
	mut target = "."
	for _ in 1..$n { $target = ($target | path join "..") }
	cd $target
}
alias ll = ls -la
alias la = ls -a
alias l = ls
alias cls = clear
alias c = clear

### ================================
### POSIX DISPATCH STUBS
### ================================

def --wrapped restore-point [...args] { _u_posix "restore-point" ...$args }
def --wrapped rp [...args] { _u_posix "rp" ...$args }
def --wrapped checkpoint [...args] { _u_posix "checkpoint" ...$args }
def --wrapped linux [...args] { _u_posix "linux" ...$args }
def --wrapped lx [...args] { _u_posix "lx" ...$args }
def --wrapped freebsd [...args] { _u_posix "freebsd" ...$args }
def --wrapped fb [...args] { _u_posix "fb" ...$args }
def --wrapped openbsd [...args] { _u_posix "openbsd" ...$args }
def --wrapped ob [...args] { _u_posix "ob" ...$args }
def --wrapped netbsd [...args] { _u_posix "netbsd" ...$args }
def --wrapped nb [...args] { _u_posix "nb" ...$args }
def --wrapped illumos [...args] { _u_posix "illumos" ...$args }
def --wrapped ix [...args] { _u_posix "ix" ...$args }
def --wrapped windows-vm [...args] { _u_posix "windows-vm" ...$args }
def --wrapped wn [...args] { _u_posix "wn" ...$args }
def --wrapped macos-vm [...args] { _u_posix "macos-vm" ...$args }
def --wrapped mx [...args] { _u_posix "mx" ...$args }
def --wrapped android [...args] { _u_posix "android" ...$args }
def --wrapped ad [...args] { _u_posix "ad" ...$args }
def --wrapped virt [...args] { _u_posix "virt" ...$args }
def --wrapped vms [...args] { _u_posix "vms" ...$args }
def --wrapped freebsd-container [...args] { _u_posix "freebsd-container" ...$args }
def --wrapped fbc [...args] { _u_posix "fbc" ...$args }
def --wrapped linux-container [...args] { _u_posix "linux-container" ...$args }
def --wrapped lxc [...args] { _u_posix "lxc" ...$args }
def --wrapped illumos-container [...args] { _u_posix "illumos-container" ...$args }
def --wrapped ixc [...args] { _u_posix "ixc" ...$args }
def --wrapped container [...args] { _u_posix "container" ...$args }
def --wrapped cntr [...args] { _u_posix "cntr" ...$args }
def --wrapped make-archive [...args] { _u_posix "make-archive" ...$args }
def --wrapped mkar [...args] { _u_posix "mkar" ...$args }
def --wrapped mkzip [...args] { _u_posix "mkzip" ...$args }
def --wrapped mktar [...args] { _u_posix "mktar" ...$args }
def --wrapped mktgz [...args] { _u_posix "mktgz" ...$args }
def --wrapped mktxz [...args] { _u_posix "mktxz" ...$args }
def --wrapped mktbz2 [...args] { _u_posix "mktbz2" ...$args }
def --wrapped mktzst [...args] { _u_posix "mktzst" ...$args }
def --wrapped mktlz4 [...args] { _u_posix "mktlz4" ...$args }
def --wrapped mktbr [...args] { _u_posix "mktbr" ...$args }
def --wrapped mktlz [...args] { _u_posix "mktlz" ...$args }
def --wrapped mktlzma [...args] { _u_posix "mktlzma" ...$args }
def --wrapped mktlzo [...args] { _u_posix "mktlzo" ...$args }
def --wrapped mktZ [...args] { _u_posix "mktZ" ...$args }
def --wrapped mktz [...args] { _u_posix "mktz" ...$args }
def --wrapped extract-archive [...args] { _u_posix "extract-archive" ...$args }
def --wrapped extract [...args] { _u_posix "extract" ...$args }
def --wrapped x [...args] { _u_posix "x" ...$args }
def --wrapped userland [...args] { _u_posix "userland" ...$args }
def --wrapped runtime [...args] { _u_posix "runtime" ...$args }
def --wrapped runtime-exec [...args] { _u_posix "runtime-exec" ...$args }
def --wrapped rt [...args] { _u_posix "rt" ...$args }
def --wrapped setup [...args] { _u_posix "setup" ...$args }
def --wrapped update-setup [...args] { _u_posix "update-setup" ...$args }
def --wrapped upstp [...args] { _u_posix "upstp" ...$args }
def --wrapped upsetup [...args] { _u_posix "upsetup" ...$args }
def --wrapped vault-run [...args] { _u_posix "vault-run" ...$args }
alias vault = vault-run
alias vlt = vault-run
def --wrapped update-vault [...args] { _u_posix "update-vault" ...$args }
def --wrapped upvt [...args] { _u_posix "upvt" ...$args }
def --wrapped vault-status [...args] { _u_posix "vault-status" ...$args }
def --wrapped vault-lock [...args] { _u_posix "vault-lock" ...$args }
def --wrapped vault-unlock [...args] { _u_posix "vault-unlock" ...$args }
def --wrapped vault-perms [...args] { _u_posix "vault-perms" ...$args }
def --wrapped vault-keys [...args] { _u_posix "vault-keys" ...$args }
def --wrapped vault-ssh-config [...args] { _u_posix "vault-ssh-config" ...$args }
def --wrapped vault-audit [...args] { _u_posix "vault-audit" ...$args }
def --wrapped personal-server [...args] { _u_posix "personal-server" ...$args }
def --wrapped venture-server [...args] { _u_posix "venture-server" ...$args }
def --wrapped vault-backup [...args] { _u_posix "vault-backup" ...$args }
def --wrapped update-profile [...args] { _u_posix "update-profile" ...$args }
def --wrapped uprc [...args] { _u_posix "uprc" ...$args }
def --wrapped upprofile [...args] { _u_posix "upprofile" ...$args }
def --wrapped sync-profile [...args] { _u_posix "sync-profile" ...$args }
def --wrapped sync-extensions [...args] { _u_posix "sync-extensions" ...$args }
def --wrapped upext [...args] { _u_posix "upext" ...$args }
def --wrapped update-extensions [...args] { _u_posix "update-extensions" ...$args }
def --wrapped update-all [...args] { _u_posix "update-all" ...$args }
def --wrapped upall [...args] { _u_posix "upall" ...$args }
def --wrapped u [...args] { _u_posix "u" ...$args }
def --wrapped update-system [...args] { _u_posix "update-system" ...$args }
def --wrapped upsys [...args] { _u_posix "upsys" ...$args }
def --wrapped update-packages [...args] { _u_posix "update-packages" ...$args }
def --wrapped uppm [...args] { _u_posix "uppm" ...$args }
def --wrapped update-tools [...args] { _u_posix "update-tools" ...$args }
def --wrapped uptls [...args] { _u_posix "uptls" ...$args }
def --wrapped update-environment [...args] { _u_posix "update-environment" ...$args }
def --wrapped upenv [...args] { _u_posix "upenv" ...$args }
def --wrapped update-npm [...args] { _u_posix "update-npm" ...$args }
def --wrapped upnpm [...args] { _u_posix "upnpm" ...$args }
def --wrapped update-pnpm [...args] { _u_posix "update-pnpm" ...$args }
def --wrapped uppnpm [...args] { _u_posix "uppnpm" ...$args }
def --wrapped update-bun [...args] { _u_posix "update-bun" ...$args }
def --wrapped upbun [...args] { _u_posix "upbun" ...$args }
def --wrapped update-deno [...args] { _u_posix "update-deno" ...$args }
def --wrapped updeno [...args] { _u_posix "updeno" ...$args }
def --wrapped update-uv [...args] { _u_posix "update-uv" ...$args }
def --wrapped upuv [...args] { _u_posix "upuv" ...$args }
def --wrapped update-pipx [...args] { _u_posix "update-pipx" ...$args }
def --wrapped uppipx [...args] { _u_posix "uppipx" ...$args }
def --wrapped update-rustup [...args] { _u_posix "update-rustup" ...$args }
def --wrapped uprust [...args] { _u_posix "uprust" ...$args }
def --wrapped uprustup [...args] { _u_posix "uprustup" ...$args }
def --wrapped update-cargo [...args] { _u_posix "update-cargo" ...$args }
def --wrapped upcargo [...args] { _u_posix "upcargo" ...$args }
def --wrapped update-go [...args] { _u_posix "update-go" ...$args }
def --wrapped upgo [...args] { _u_posix "upgo" ...$args }
def --wrapped update-zig [...args] { _u_posix "update-zig" ...$args }
def --wrapped upzig [...args] { _u_posix "upzig" ...$args }
def --wrapped update-gem [...args] { _u_posix "update-gem" ...$args }
def --wrapped upgem [...args] { _u_posix "upgem" ...$args }
def --wrapped update-composer [...args] { _u_posix "update-composer" ...$args }
def --wrapped upcomposer [...args] { _u_posix "upcomposer" ...$args }
def --wrapped update-mise [...args] { _u_posix "update-mise" ...$args }
def --wrapped upmise [...args] { _u_posix "upmise" ...$args }
def --wrapped update-windows [...args] { _u_posix "update-windows" ...$args }
def --wrapped upwin [...args] { _u_posix "upwin" ...$args }
def --wrapped clean-system [...args] { _u_posix "clean-system" ...$args }
def --wrapped cleansys [...args] { _u_posix "cleansys" ...$args }
def --wrapped clearsys [...args] { _u_posix "clearsys" ...$args }
def --wrapped sysclean [...args] { _u_posix "sysclean" ...$args }
def --wrapped syscls [...args] { _u_posix "syscls" ...$args }
def --wrapped clear-system [...args] { _u_posix "clear-system" ...$args }
def --wrapped reinstall-shell [...args] { _u_posix "reinstall-shell" ...$args }
def --wrapped update-editors [...args] { _u_posix "update-editors" ...$args }
def --wrapped uped [...args] { _u_posix "uped" ...$args }
def --wrapped update-emacs-modes [...args] { _u_posix "update-emacs-modes" ...$args }
def --wrapped upmodes [...args] { _u_posix "upmodes" ...$args }
def --wrapped update-agy [...args] { _u_posix "update-agy" ...$args }
def --wrapped upagy [...args] { _u_posix "upagy" ...$args }
def --wrapped update-wifi [...args] { _u_posix "update-wifi" ...$args }
def --wrapped upwf [...args] { _u_posix "upwf" ...$args }
def --wrapped update-network [...args] { _u_posix "update-network" ...$args }
def --wrapped upnet [...args] { _u_posix "upnet" ...$args }
def --wrapped agy-export [...args] { _u_posix "agy-export" ...$args }
def --wrapped agy-exp [...args] { _u_posix "agy-exp" ...$args }
def --wrapped agye [...args] { _u_posix "agye" ...$args }
def --wrapped agy [...args] { _u_posix "agy" ...$args }
def --wrapped agy-native [...args] { _u_posix "agy-native" ...$args }
def --wrapped agy-compat [...args] { _u_posix "agy-compat" ...$args }
def --wrapped agy-cp [...args] { _u_posix "agy-cp" ...$args }
def --wrapped agy-bhyve [...args] { _u_posix "agy-bhyve" ...$args }
def --wrapped agy-lx [...args] { _u_posix "agy-lx" ...$args }
def --wrapped agy-container [...args] { _u_posix "agy-container" ...$args }
def --wrapped agy-ct [...args] { _u_posix "agy-ct" ...$args }
def --wrapped agy-kvm [...args] { _u_posix "agy-kvm" ...$args }
def --wrapped agy-vz [...args] { _u_posix "agy-vz" ...$args }
def --wrapped agy-wsl [...args] { _u_posix "agy-wsl" ...$args }
def --wrapped agy-continue [...args] { _u_posix "agy-continue" ...$args }
def --wrapped agyc [...args] { _u_posix "agyc" ...$args }
def --wrapped agy-auto [...args] { _u_posix "agy-auto" ...$args }
def --wrapped agy-danger [...args] { _u_posix "agy-danger" ...$args }
def --wrapped agya [...args] { _u_posix "agya" ...$args }
def --wrapped agyd [...args] { _u_posix "agyd" ...$args }
def --wrapped agy-continue-auto [...args] { _u_posix "agy-continue-auto" ...$args }
def --wrapped agyca [...args] { _u_posix "agyca" ...$args }
def --wrapped agycd [...args] { _u_posix "agycd" ...$args }
def --wrapped net-switch [...args] { _u_posix "net-switch" ...$args }
def --wrapped net-use [...args] { _u_posix "net-use" ...$args }
def --wrapped nsw [...args] { _u_posix "nsw" ...$args }
def --wrapped netsw [...args] { _u_posix "netsw" ...$args }
def --wrapped net-heal [...args] { _u_posix "net-heal" ...$args }
def --wrapped win-man [...args] { _u_posix "win-man" ...$args }
def --wrapped vcs-status [...args] { _u_posix "vcs-status" ...$args }
def --wrapped gs [...args] { _u_posix "gs" ...$args }
def --wrapped vcs-diff [...args] { _u_posix "vcs-diff" ...$args }
def --wrapped gd [...args] { _u_posix "gd" ...$args }
def --wrapped vcs-commit [...args] { _u_posix "vcs-commit" ...$args }
def --wrapped gcm [...args] { _u_posix "gcm" ...$args }
def --wrapped vcs-pull [...args] { _u_posix "vcs-pull" ...$args }
def --wrapped gl [...args] { _u_posix "gl" ...$args }
def --wrapped vcs-push [...args] { _u_posix "vcs-push" ...$args }
def --wrapped gp [...args] { _u_posix "gp" ...$args }
def --wrapped vcs-switch [...args] { _u_posix "vcs-switch" ...$args }
def --wrapped gsw [...args] { _u_posix "gsw" ...$args }
def --wrapped vcs-branch [...args] { _u_posix "vcs-branch" ...$args }
def --wrapped gbr [...args] { _u_posix "gbr" ...$args }
def --wrapped vcs-add [...args] { _u_posix "vcs-add" ...$args }
def --wrapped vcs-revert [...args] { _u_posix "vcs-revert" ...$args }
def --wrapped grev [...args] { _u_posix "grev" ...$args }
def --wrapped vcs-log [...args] { _u_posix "vcs-log" ...$args }
def --wrapped glog [...args] { _u_posix "glog" ...$args }
def --wrapped update-git [...args] { _u_posix "update-git" ...$args }
def --wrapped upgit [...args] { _u_posix "upgit" ...$args }
def --wrapped plgit [...args] { _u_posix "plgit" ...$args }
def --wrapped pull-git [...args] { _u_posix "pull-git" ...$args }
def --wrapped push-git [...args] { _u_posix "push-git" ...$args }
def --wrapped psgit [...args] { _u_posix "psgit" ...$args }
