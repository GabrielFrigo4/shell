# ----------------------------------------------------------------
# Module: NuShell Environment Setup
# ----------------------------------------------------------------

def _env_first_or_null [] { if ($in | is-empty) { null } else { $in | first } }

let _is_win = ($nu.os-info.name == "windows")

$env.ENV_CONVERSIONS = {
	"PATH": {
		from_string: { |s| $s | split row (char esep) }
		to_string: { |v| $v | str join (char esep) }
	}
	"Path": {
		from_string: { |s| $s | split row (char esep) }
		to_string: { |v| $v | str join (char esep) }
	}
}

$env.HOME = if $_is_win {
	($env.USERPROFILE? | default ($env.HOME? | default "~"))
} else {
	($env.HOME? | default "~")
}

let _raw_path = if $_is_win {
	($env.Path? | default ($env.PATH? | default []))
} else {
	($env.PATH? | default ($env.Path? | default []))
}
let _initial_path = if ($_raw_path | describe | str starts-with "list") {
	$_raw_path
} else {
	($_raw_path | split row (char esep))
}

let _extra_paths = if $_is_win {
	[
		($env.HOME | path join .local bin)
		($env.HOME | path join .cargo bin)
		($env.HOME | path join .platformio penv bin)
		($env.HOME | path join "scoop" "shims")
		"C:\\Program Files\\GitHub CLI"
		"C:\\Program Files\\Git\\cmd"
		"C:\\Program Files (x86)\\Git\\cmd"
		(if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Programs", "Git", "cmd"] | path join } else { "" })
		(if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Programs", "GitHub CLI"] | path join } else { "" })
	]
} else {
	[
		($env.HOME | path join .local bin)
		($env.HOME | path join .cargo bin)
		($env.HOME | path join .platformio penv bin)
		"/opt/homebrew/bin"
		"/usr/pkg/bin"
		"/usr/local/bin"
	]
}

let _valid_extra = ($_extra_paths | where { |p| ($p | is-not-empty) and ($p | path exists) })
let _cleaned_path = (
	$_valid_extra
	| append ($_initial_path | each { |p| $p | str trim | str trim -c '"' } | where { |p| $p | is-not-empty })
	| uniq
)

if $_is_win {
	$env.Path = $_cleaned_path
}
$env.PATH = $_cleaned_path

$env.EMACS_SOCKET_NAME = ($env.HOME | path join ".emacs.d" "var" "server" "auth" "server")
$env.EMACS_SERVER_FILE = ($env.EMACS_SERVER_FILE? | default $env.EMACS_SOCKET_NAME)
$env.MICRO_TRUECOLOR = 1
$env.PYTHONPYCACHEPREFIX = (if ($env.XDG_CACHE_HOME? | is-not-empty) { [$env.XDG_CACHE_HOME, "pycache"] | path join } else { [$env.HOME, ".cache", "pycache"] | path join })

if not $_is_win and not ($env.ENV? | default "" | is-not-empty) {
	let _os_lc = ($nu.os-info.name | str lowercase)
	if $_os_lc == "openbsd" and ([$env.HOME, ".kshrc"] | path join | path exists) {
		$env.ENV = ([$env.HOME, ".kshrc"] | path join)
	} else if $_os_lc == "freebsd" and ([$env.HOME, ".shrc"] | path join | path exists) {
		$env.ENV = ([$env.HOME, ".shrc"] | path join)
	}
}

let _resolved_msys = if $_is_win {
	let _msys_root = ($env.MSYS2_ROOT? | default "C:\\msys64")
	let _msys_home_base = ($env.MSYS2_HOME? | default ($env.MSYS_HOME? | default ([$_msys_root, "home"] | path join)))
	let _msys_user = ($env.MSYS2_USER? | default ($env.USERNAME? | default ""))
	let _msys_home = if ($_msys_user | is-not-empty) { [$_msys_home_base, $_msys_user] | path join } else { "" }
	let _msys_home_lower = if ($_msys_user | is-not-empty) { [$_msys_home_base, ($_msys_user | str lowercase)] | path join } else { "" }
	if ([$_msys_home_base, ".local"] | path join | path exists) or ([$_msys_home_base, ".emacs.d"] | path join | path exists) { $_msys_home_base } else if ($_msys_home | is-not-empty) and ($_msys_home | path exists) { $_msys_home } else if ($_msys_home_lower | is-not-empty) and ($_msys_home_lower | path exists) { $_msys_home_lower } else { "" }
} else {
	""
}
if ($_resolved_msys | is-not-empty) {
	$env._MSYS_HOME = $_resolved_msys
}

let _shell_candidates = [
	($env.SHELL_REPO_DIR? | default ""),
	($env.HOME | path join ".local" "share" "shell"),
	($env.HOME | path join ".config" "shell"),
	($env.HOME | path join ".shell"),
	(if $_is_win and ($_resolved_msys | is-not-empty) { [$_resolved_msys, ".local", "share", "shell"] | path join } else { "" }),
	(if $_is_win and ($_resolved_msys | is-not-empty) { [$_resolved_msys, ".config", "shell"] | path join } else { "" }),
	(if $_is_win { "C:\\Program Files\\Shell" } else { "/usr/local/share/shell" })
]
let _active_shell = ($_shell_candidates | where { |p| ($p | is-not-empty) and ([$p, "shell.sh"] | path join | path exists) } | _env_first_or_null)
if ($_active_shell | is-not-empty) and not ($env.SHELL_REPO_DIR? | default "" | is-not-empty) {
	$env.SHELL_REPO_DIR = $_active_shell
}

### ================================
### PROMPT THEME
### ================================

if $_is_win {
	let _win_reg = (try { registry query --hklm 'SOFTWARE\Microsoft\Windows NT\CurrentVersion' } catch { [] })
	let _win_ver = if ($_win_reg | is-not-empty) {
		let maj = (try { $_win_reg | where name == "CurrentMajorVersionNumber" | each { |it| $it.value } | _env_first_or_null | into int } catch { 0 })
		let min = (try { $_win_reg | where name == "CurrentMinorVersionNumber" | each { |it| $it.value } | _env_first_or_null | into int } catch { 0 })
		let cur = ($_win_reg | where name == "CurrentVersion" | each { |it| $it.value } | _env_first_or_null | default "" | into string)
		let bld = ($_win_reg | where name == "CurrentBuildNumber" | each { |it| $it.value } | _env_first_or_null | default ($_win_reg | where name == "CurrentBuild" | each { |it| $it.value } | _env_first_or_null | default "0"))
		let dv = ($_win_reg | where name == "DisplayVersion" | each { |it| $it.value } | _env_first_or_null | default ($_win_reg | where name == "ReleaseId" | each { |it| $it.value } | _env_first_or_null | default "") | into string)
		let prod = ($_win_reg | where name == "ProductName" | each { |it| $it.value } | _env_first_or_null | default "" | into string)
		{
			major: (if $maj > 0 { $maj } else { try { ($cur | split row '.' | get 0 | into int) } catch { 0 } }),
			minor: (if $maj > 0 { $min } else { try { ($cur | split row '.' | get 1 | into int) } catch { 0 } }),
			build: (try { $bld | into int } catch { 0 }),
			dv: $dv,
			product: $prod
		}
	} else {
		let reg_out = (try { do { ^reg.exe query 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion' } | complete | get stdout } catch { "" })
		let maj = (try { $reg_out | parse -r 'CurrentMajorVersionNumber\s+REG_DWORD\s+(?<v>0x[0-9a-fA-F]+|\d+)' | each { |it| $it.v } | _env_first_or_null | into int } catch { 0 })
		let min = (try { $reg_out | parse -r 'CurrentMinorVersionNumber\s+REG_DWORD\s+(?<v>0x[0-9a-fA-F]+|\d+)' | each { |it| $it.v } | _env_first_or_null | into int } catch { 0 })
		let cur = (try { $reg_out | parse -r 'CurrentVersion\s+REG_SZ\s+(?<v>\S+)' | each { |it| $it.v } | _env_first_or_null | default "" } catch { "" })
		let bld = (try { $reg_out | parse -r '(?:CurrentBuildNumber|CurrentBuild)\s+REG_SZ\s+(?<bld>\d+)' | each { |it| $it.bld } | _env_first_or_null | default "0" | into int } catch { 0 })
		let dv = (try { $reg_out | parse -r '(?:DisplayVersion|ReleaseId)\s+REG_SZ\s+(?<dv>\S+)' | each { |it| $it.dv } | _env_first_or_null | default "" } catch { "" })
		let prod = (try { $reg_out | parse -r 'ProductName\s+REG_SZ\s+(?<p>[^\r\n]+)' | each { |it| $it.p } | _env_first_or_null | default "" | str trim } catch { "" })
		{
			major: (if $maj > 0 { $maj } else { try { ($cur | split row '.' | get 0 | into int) } catch { 0 } }),
			minor: (if $maj > 0 { $min } else { try { ($cur | split row '.' | get 1 | into int) } catch { 0 } }),
			build: $bld,
			dv: $dv,
			product: $prod
		}
	}
	let _host_parts = if $_win_ver.major == 0 or $_win_ver.build == 0 {
		let _host_ver = (try { (sys host).os_version | default "" | into string } catch { "" })
		(try { $_host_ver | parse -r '(?<maj>\d+)\.(?<min>\d+)(?:\.(?<bld>\d+))?' | _env_first_or_null } catch { null })
	} else {
		null
	}
	let _win_major = (if $_win_ver.major > 0 { $_win_ver.major } else if ($_host_parts != null) { try { $_host_parts.maj | into int } catch { 0 } } else { 0 })
	let _win_minor = (if $_win_ver.major > 0 { $_win_ver.minor } else if ($_host_parts != null) { try { $_host_parts.min | into int } catch { 0 } } else { 0 })
	let _win_build = (if $_win_ver.build > 0 { $_win_ver.build } else if ($_host_parts != null) { try { $_host_parts.bld | into int } catch { 0 } } else { 0 })
	let _win_nt = (if $_win_major > 0 and $_win_build > 0 {
		$"NT ($_win_major).($_win_minor).($_win_build)"
	} else if $_win_major > 0 {
		$"NT ($_win_major).($_win_minor)"
	} else {
		""
	})
	let _win_dv = $_win_ver.dv
	let _win_prod = $_win_ver.product
	let _srv_match = (try { $_win_prod | parse -r 'Windows Server\s+(?<v>\S+)' | each { |it| $it.v } | _env_first_or_null | default "" } catch { "" })
	let _cli_match = (try { $_win_prod | parse -r 'Windows\s+(?<v>\d+)' | each { |it| $it.v } | _env_first_or_null | default "" } catch { "" })
	mut _win_base = (if ($_srv_match | is-not-empty) {
		$"Server ($_srv_match)"
	} else if ($_cli_match | is-not-empty) {
		$_cli_match
	} else {
		""
	})
	if $_win_major == 10 and $_win_build >= 22000 {
		if not ($_win_base =~ '^(Server|1[1-9]|[2-9]\d)') {
			$_win_base = "11"
		}
	} else if ($_win_base | is-empty) and $_win_major == 10 and $_win_build >= 10240 {
		$_win_base = "10"
	}
	let _win_name = (if ($_win_base | is-not-empty) {
		if ($_win_dv | is-not-empty) { $"($_win_base) ($_win_dv)" } else { $_win_base }
	} else if ($_win_nt | is-not-empty) {
		$_win_nt
	} else {
		"Windows"
	})
	let _win_icon = (if $_win_major > 10 or ($_win_major == 10 and $_win_build >= 22000) or $_win_major == 0 { "" } else { "" })
	$env.PROMPT_OS_NAME = $_win_name
	$env.PROMPT_OS_ICON = $_win_icon
	$env.PROMPT_OS_COLOR = "blue"
	$env.PROMPT_OS_KERNEL = $_win_nt
	$env.PROMPT_OS_KERNEL_ICON = "󰣆"
} else {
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
		$_os_color = "blue"
		mut _did = ""
		mut _vid = ""
		if ("/etc/os-release" | path exists) {
			let _rel = (try { open --raw /etc/os-release } catch { "" })
			$_did = (try { $_rel | parse -r '(?m)^ID="?([^"\r\n]+)"?' | each { |it| $it.capture0 } | _env_first_or_null | default "" | str lowercase } catch { "" })
			$_vid = (try { $_rel | parse -r '(?m)^VERSION_ID="?([^"\r\n]+)"?' | each { |it| $it.capture0 } | _env_first_or_null | default "" } catch { "" })
		}
		$_os_icon = match $_did {
			"fedora" => ""
			"arch" => ""
			"manjaro" => ""
			"endeavouros" => ""
			"garuda" => "󰛓"
			"cachyos" => ""
			"artix" => ""
			"debian" => ""
			"devuan" => ""
			"ubuntu" => ""
			"linuxmint" | "mint" => ""
			"pop" => ""
			"kali" => ""
			"alpine" => ""
			"void" => ""
			"gentoo" => ""
			"nixos" => ""
			"rocky" => ""
			"alma" | "almalinux" => ""
			"centos" => ""
			"rhel" => ""
			"ol" | "oracle" | "oraclelinux" => "󰌷"
			"azurelinux" | "mariner" => "󰠅"
			"amzn" | "amazon" | "amazonlinux" => ""
			"flatcar" => ""
			"talos" => "󱃾"
			"omnios" | "illumos" => ""
			"opensuse-tumbleweed" | "opensuse-leap" | "opensuse" | "sles" => ""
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
		if ($_host_kver | is-not-empty) {
			$_os_kernel = $_host_kver
			$_os_kernel_icon = ""
		}
	} else if $_os_id == "freebsd" {
		$_os_icon = ""
		$_os_color = "red"
		$_os_label = if ($_host_os_ver | is-not-empty) { ($_host_os_ver | split row '-' | get 0) } else { "FreeBSD" }
	} else if $_os_id == "openbsd" {
		$_os_icon = ""
		$_os_color = "yellow"
		$_os_label = if ($_host_os_ver | is-not-empty) { ($_host_os_ver | split row '-' | get 0) } else { "OpenBSD" }
	} else if $_os_id == "netbsd" {
		$_os_icon = ""
		$_os_color = "yellow"
		$_os_label = if ($_host_os_ver | is-not-empty) { ($_host_os_ver | split row '-' | get 0) } else { "NetBSD" }
	} else if $_os_id == "macos" {
		$_os_icon = ""
		$_os_color = "cyan"
		$_os_label = if ($_host_os_ver | is-not-empty) { $_host_os_ver } else { "macOS" }
	} else if ($_os_id in ["solaris", "illumos"]) {
		$_os_icon = if $_os_id == "solaris" { "󰖨" } else { "" }
		$_os_color = "yellow"
		$_os_label = if ($_host_os_ver | is-not-empty) { $_host_os_ver } else { $_os_id }
	} else {
		$_os_label = if ($_host_os_ver | is-not-empty) { ($_host_os_ver | split row '-' | get 0) } else { $_os_id }
	}

	$env.PROMPT_OS_NAME = $_os_label
	$env.PROMPT_OS_ICON = $_os_icon
	$env.PROMPT_OS_COLOR = $_os_color
	$env.PROMPT_OS_KERNEL = $_os_kernel
	$env.PROMPT_OS_KERNEL_ICON = $_os_kernel_icon
}

$env.PROMPT_IS_ADMIN = (if ($env.PROMPT_IS_ADMIN? | is-not-empty) {
	($env.PROMPT_IS_ADMIN | into string | str lowercase) in ["1", "true", "yes"]
} else if $_is_win {
	try { ((^fltmc | complete).exit_code == 0) } catch { false }
} else {
	(($env.USER? | default "") == "root")
})

def create_left_prompt [] {
	let gray = (ansi -e '90m')
	let blue = (ansi -e '94m')
	let green = (ansi -e '92m')
	let yellow = (ansi -e '93m')
	let magenta = (ansi -e '95m')
	let cyan = (ansi -e '96m')
	let red = (ansi -e '91m')
	let white = (ansi -e '97m')
	let reset = (ansi reset)

	let time = (date now | format date "%H:%M:%S")
	let date = (date now | format date "%d/%m/%y")
	let home_dir = ($env.HOME? | default ($env.USERPROFILE? | default "~"))
	let leaf = ($env.PWD | path basename)
	let dir = (if ($env.PWD == $home_dir) { "~" } else if ($leaf | is-empty) { $env.PWD } else { $leaf })
	let is_admin = ($env.PROMPT_IS_ADMIN? | default false)
	let user = if $is_admin and ($nu.os-info.name != "windows") {
		"root"
	} else {
		($env.USER? | default ($env.USERNAME? | default "user"))
	}

	mut style = ($env.PROMPT_STYLE? | default "multi")
	if not ($style in ["multi", "multi-mini", "single", "single-mini"]) {
		$style = "single"
	}

	mut branch_name = ""
	mut is_dirty = false
	let git_stat = (do { ^git status --porcelain=v2 --branch -uno --ignore-submodules=dirty } | complete)
	if $git_stat.exit_code == 0 {
		mut oid = ""
		for line in ($git_stat.stdout | lines) {
			if ($line | str starts-with "# branch.oid ") {
				$oid = ($line | str substring 13.. | str trim)
			} else if ($line | str starts-with "# branch.head ") {
				$branch_name = ($line | str substring 14.. | str trim)
			} else if not ($line | str starts-with "#") and ($line | str trim | is-not-empty) {
				$is_dirty = true
			}
		}
		if $branch_name == "(detached)" and ($oid | is-not-empty) and $oid != "(initial)" {
			let short_oid = ($oid | str substring 0..6)
			$branch_name = $"HEAD@($short_oid)"
		} else if $branch_name == "(detached)" {
			$branch_name = ""
		}
	}
	let indicator = (if $is_dirty { $"($yellow)*" } else { "" })

	let user_color = (if $is_admin { $magenta } else { $green })
	let user_icon_color = (if $is_admin { $red } else { $blue })
	let arrow_color = (if $is_admin { $red } else { $blue })

	let os_icon = ($env.PROMPT_OS_ICON? | default "")
	let os_name = ($env.PROMPT_OS_NAME? | default "unix")
	let os_color = match ($env.PROMPT_OS_COLOR? | default "blue") {
		"red" => $red
		"green" => $green
		"yellow" => $yellow
		"magenta" => $magenta
		"cyan" => $cyan
		"white" => $white
		_ => $blue
	}
	let os_kernel = ($env.PROMPT_OS_KERNEL? | default "")
	let os_kernel_icon = ($env.PROMPT_OS_KERNEL_ICON? | default "󰣆")
	let k_seg = (if ($os_kernel | is-not-empty) { $" ($blue)($os_kernel_icon) ($magenta)($os_kernel)" } else { "" })

	if $style == "single-mini" {
		let git_single = (if ($branch_name | is-not-empty) { $" ($red)󰊢 ($magenta)($branch_name)($indicator)" } else { "" })
		return $"($blue) ($magenta)nu ($yellow) ($cyan)($dir)($git_single) ($arrow_color)($reset) "
	}
	if $style == "single" {
		let git_single = (if ($branch_name | is-not-empty) { $" ($red)󰊢 ($magenta)($branch_name)($indicator)" } else { "" })
		return $"($gray)($os_color)($os_icon) ($magenta)($os_name)($k_seg) ($blue) ($magenta)nu($gray) ($yellow) ($cyan)($dir)($git_single) ($arrow_color)($reset) "
	}
	if $style == "multi-mini" {
		let root_info = (if $is_admin { $"─($gray)($user_icon_color) ($user_color)($user)($gray)" } else { "" })
		let git_mini = (if ($branch_name | is-not-empty) { $"─($gray)($red)󰊢 ($magenta)($branch_name)($indicator)($gray)" } else { "" })
		return $"\n($gray)┌─($os_color)($os_icon) ($magenta)($os_name) ($blue) ($magenta)nu($gray)─($yellow) ($cyan)($dir)($gray)($root_info)($git_mini)\n($gray)└─($arrow_color)($reset) "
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
