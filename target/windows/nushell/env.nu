# ----------------------------------------------------------------
# Module: NuShell Environment Setup
# ----------------------------------------------------------------

$env.ENV_CONVERSIONS = {
	"PATH": {
		from_string: { |s| $s | split row (char esep) | path expand --no-symlink }
		to_string: { |v| $v | path expand --no-symlink | str join (char esep) }
	}
	"Path": {
		from_string: { |s| $s | split row (char esep) | path expand --no-symlink }
		to_string: { |v| $v | path expand --no-symlink | str join (char esep) }
	}
}

$env.HOME = ($env.USERPROFILE? | default ($env.HOME? | default "~"))

let _raw_path = ($env.Path? | default ($env.PATH? | default []))
let _initial_path = if ($_raw_path | describe | str starts-with "list") {
	$_raw_path
} else {
	($_raw_path | split row (char esep))
}

let _cleaned_path = (
	$_initial_path
	| each { |p| $p | str trim | str trim -c '"' }
	| prepend ($env.HOME | path join .local bin)
	| prepend ($env.HOME | path join .cargo bin)
	| prepend ($env.HOME | path join .platformio penv bin)
	| prepend ($env.HOME | path join "scoop" "shims")
	| prepend "C:\\Program Files\\GitHub CLI"
	| prepend "C:\\Program Files\\Git\\cmd"
	| prepend "C:\\Program Files (x86)\\Git\\cmd"
	| prepend (if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Programs", "Git", "cmd"] | path join } else { "" })
	| prepend (if ($env.LOCALAPPDATA? | is-not-empty) { [$env.LOCALAPPDATA, "Programs", "GitHub CLI"] | path join } else { "" })
	| where { |p| ($p | is-not-empty) and ($p | path exists) }
	| uniq
)

$env.Path = $_cleaned_path
$env.PATH = $_cleaned_path

$env.EMACS_SOCKET_NAME = ($env.HOME | path join ".emacs.d" "var" "server" "auth" "server");
$env.MICRO_TRUECOLOR = 1;
$env.PYTHONPYCACHEPREFIX = (if ($env.XDG_CACHE_HOME? | is-not-empty) { [$env.XDG_CACHE_HOME, "pycache"] | path join } else { [$env.HOME, ".cache", "pycache"] | path join })

let _msys_root = ($env.MSYS2_ROOT? | default "C:\\msys64")
let _msys_home_base = ($env.MSYS2_HOME? | default ([$_msys_root, "home"] | path join))
let _msys_user = ($env.MSYS2_USER? | default ($env.USERNAME? | default ""))
let _msys_home = if ($_msys_user | is-not-empty) { [$_msys_home_base, $_msys_user] | path join } else { "" }
let _msys_home_lower = if ($_msys_user | is-not-empty) { [$_msys_home_base, ($_msys_user | str lowercase)] | path join } else { "" }
let _resolved_msys = if ($_msys_home | is-not-empty) and ($_msys_home | path exists) { $_msys_home } else if ($_msys_home_lower | is-not-empty) and ($_msys_home_lower | path exists) { $_msys_home_lower } else { "" }

let _shell_candidates = [
	($env.SHELL_REPO_DIR? | default ""),
	(($env.USERPROFILE? | default ($env.HOME? | default "~")) | path join ".local" "share" "shell"),
	(($env.USERPROFILE? | default ($env.HOME? | default "~")) | path join ".config" "shell"),
	(($env.USERPROFILE? | default ($env.HOME? | default "~")) | path join ".shell"),
	(if ($_resolved_msys | is-not-empty) { [$_resolved_msys, ".local", "share", "shell"] | path join } else { "" }),
	(if ($_resolved_msys | is-not-empty) { [$_resolved_msys, ".config", "shell"] | path join } else { "" }),
	"C:\\Program Files\\Shell"
]
let _active_shell = ($_shell_candidates | where { |p| ($p | is-not-empty) and ([$p, "shell.sh"] | path join | path exists) } | get -o 0)
if ($_active_shell | is-not-empty) and not ($env.SHELL_REPO_DIR? | default "" | is-not-empty) {
	$env.SHELL_REPO_DIR = $_active_shell
}

### ================================
### PROMPT THEME
### ================================

let _win_reg = (try { registry query --hklm 'SOFTWARE\Microsoft\Windows NT\CurrentVersion' } catch { [] })
let _win_ver = if ($_win_reg | is-not-empty) {
	let maj = (try { $_win_reg | where name == "CurrentMajorVersionNumber" | get -o 0.value | into int } catch { 0 })
	let min = (try { $_win_reg | where name == "CurrentMinorVersionNumber" | get -o 0.value | into int } catch { 0 })
	let cur = ($_win_reg | where name == "CurrentVersion" | get -o 0.value | default "" | into string)
	let bld = ($_win_reg | where name == "CurrentBuildNumber" | get -o 0.value | default ($_win_reg | where name == "CurrentBuild" | get -o 0.value | default "0"))
	let dv = ($_win_reg | where name == "DisplayVersion" | get -o 0.value | default ($_win_reg | where name == "ReleaseId" | get -o 0.value | default "") | into string)
	let prod = ($_win_reg | where name == "ProductName" | get -o 0.value | default "" | into string)
	{
		major: (if $maj > 0 { $maj } else { try { ($cur | split row '.' | get 0 | into int) } catch { 0 } }),
		minor: (if $maj > 0 { $min } else { try { ($cur | split row '.' | get 1 | into int) } catch { 0 } }),
		build: (try { $bld | into int } catch { 0 }),
		dv: $dv,
		product: $prod
	}
} else {
	let reg_out = (try { do { ^reg.exe query 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion' } | complete | get stdout } catch { "" })
	let maj = (try { $reg_out | parse -r 'CurrentMajorVersionNumber\s+REG_DWORD\s+(?<v>0x[0-9a-fA-F]+|\d+)' | get -o 0.v | into int } catch { 0 })
	let min = (try { $reg_out | parse -r 'CurrentMinorVersionNumber\s+REG_DWORD\s+(?<v>0x[0-9a-fA-F]+|\d+)' | get -o 0.v | into int } catch { 0 })
	let cur = (try { $reg_out | parse -r 'CurrentVersion\s+REG_SZ\s+(?<v>\S+)' | get -o 0.v | default "" } catch { "" })
	let bld = (try { $reg_out | parse -r '(?:CurrentBuildNumber|CurrentBuild)\s+REG_SZ\s+(?<bld>\d+)' | get -o 0.bld | default "0" | into int } catch { 0 })
	let dv = (try { $reg_out | parse -r '(?:DisplayVersion|ReleaseId)\s+REG_SZ\s+(?<dv>\S+)' | get -o 0.dv | default "" } catch { "" })
	let prod = (try { $reg_out | parse -r 'ProductName\s+REG_SZ\s+(?<p>[^\r\n]+)' | get -o 0.p | default "" | str trim } catch { "" })
	{
		major: (if $maj > 0 { $maj } else { try { ($cur | split row '.' | get 0 | into int) } catch { 0 } }),
		minor: (if $maj > 0 { $min } else { try { ($cur | split row '.' | get 1 | into int) } catch { 0 } }),
		build: $bld,
		dv: $dv,
		product: $prod
	}
}
let _host_ver = (try { (sys host).os_version | default "" | into string } catch { "" })
let _host_parts = (try { $_host_ver | parse -r '(?<maj>\d+)\.(?<min>\d+)(?:\.(?<bld>\d+))?' | get -o 0 } catch { null })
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
let _srv_match = (try { $_win_prod | parse -r 'Windows Server\s+(?<v>\S+)' | get -o 0.v | default "" } catch { "" })
let _cli_match = (try { $_win_prod | parse -r 'Windows\s+(?<v>\d+)' | get -o 0.v | default "" } catch { "" })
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
$env.PROMPT_OS_KERNEL = $_win_nt

def create_left_prompt [] {
	let gray = (ansi -e '90m')
	let blue = (ansi -e '94m')
	let green = (ansi -e '92m')
	let yellow = (ansi -e '93m')
	let magenta = (ansi -e '95m')
	let cyan = (ansi -e '96m')
	let red = (ansi -e '91m')
	let reset = (ansi reset)

	let time = (date now | format date "%H:%M:%S")
	let date = (date now | format date "%d/%m/%y")
	let home_dir = ($env.HOME? | default ($env.USERPROFILE? | default "~"))
	let dir = (if ($env.PWD == $home_dir) { "~" } else { $env.PWD | path basename })
	let user = ($env.USER? | default ($env.USERNAME? | default "user"))

	mut git_info = ""
	let branch = (do { ^git symbolic-ref --short HEAD } | complete)
	if $branch.exit_code == 0 and ($branch.stdout | str trim | is-not-empty) {
		let bname = ($branch.stdout | str trim)
		let dirty_check = (do { ^git status --porcelain=v1 -uno --ignore-submodules=dirty } | complete)
		let indicator = (if ($dirty_check.stdout | str trim | is-not-empty) { $"($yellow)*" } else { "" })
		$git_info = $" ($gray)($red)󰊢 ($magenta)($bname)($indicator)($gray)"
	}

	let os_icon = ($env.PROMPT_OS_ICON? | default "")
	let os_name = ($env.PROMPT_OS_NAME? | default "Windows")
	let os_kernel = ($env.PROMPT_OS_KERNEL? | default "")
	let nt_seg = (if ($os_kernel | is-not-empty) { $" ($blue)󰣆 ($magenta)($os_kernel)" } else { "" })
	let line1 = $"($gray)($blue)($os_icon) ($magenta)($os_name)($nt_seg) ($blue) ($magenta)nu($gray)"
	let line2 = $"($gray)┌──($blue) ($green)($time)($gray)─($blue) ($green)($date)($gray)─($yellow) ($cyan)($dir)($gray)─ ($blue) ($green)($user)($gray)($git_info)"
	let line3 = $"($gray)└─($blue)($reset) "

	$"\n($line1)\n($line2)\n($line3)"
}

$env.PROMPT_COMMAND = { || create_left_prompt }
$env.PROMPT_COMMAND_RIGHT = { || "" }
$env.PROMPT_INDICATOR = { || "" }
