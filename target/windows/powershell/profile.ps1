<#
# ----------------------------------------------------------------
# Module: PowerShell Interactive Environment Profile
# ----------------------------------------------------------------
#>

### ================================
### CONFIGURACOES GERAIS
### ================================

$PSDefaultParameterValues['*:Encoding'] = 'utf8'

$env:HOME = $env:USERPROFILE
$SYSTEM32 = 'C:\Windows\System32'
$env:PYTHONPYCACHEPREFIX = if ($env:XDG_CACHE_HOME) { [System.IO.Path]::Combine($env:XDG_CACHE_HOME, 'pycache') } else { [System.IO.Path]::Combine($env:HOME, '.cache', 'pycache') }

function Get-Msys2UserHome {
	$root     = if ($env:MSYS2_ROOT) { $env:MSYS2_ROOT } else { 'C:\msys64' }
	$homeBase = if ($env:MSYS2_HOME) { $env:MSYS2_HOME } elseif ($env:MSYS_HOME) { $env:MSYS_HOME } else { [System.IO.Path]::Combine($root, 'home') }
	$user     = if ($env:MSYS2_USER) { $env:MSYS2_USER } else { $env:USERNAME }

	if ([System.IO.Directory]::Exists($homeBase)) {
		if ([System.IO.Directory]::Exists([System.IO.Path]::Combine($homeBase, '.local')) -or
		    [System.IO.Directory]::Exists([System.IO.Path]::Combine($homeBase, '.emacs.d'))) {
			return $homeBase
		}
		$target = [System.IO.Path]::Combine($homeBase, $user)
		if ([System.IO.Directory]::Exists($target)) { return $target }
		$lowerTarget = [System.IO.Path]::Combine($homeBase, $user.ToLower())
		if ([System.IO.Directory]::Exists($lowerTarget)) { return $lowerTarget }
	}
	return $null
}

function Get-Msys2Shell {
	$roots = @(
		$env:MSYS2_ROOT,
		'C:\msys64',
		'D:\msys64',
		'E:\msys64',
		$(if ($env:LOCALAPPDATA) { [System.IO.Path]::Combine($env:LOCALAPPDATA, 'Programs', 'msys64') }),
		'C:\Program Files\Git'
	)
	$candidateShells = @('zsh.exe', 'bash.exe', 'sh.exe', 'ksh.exe')
	foreach ($shName in $candidateShells) {
		foreach ($r in $roots) {
			if ($r) {
				$bin = [System.IO.Path]::Combine($r, 'usr\bin', $shName)
				if ([System.IO.File]::Exists($bin)) { return $bin }
				$bin = [System.IO.Path]::Combine($r, 'bin', $shName)
				if ([System.IO.File]::Exists($bin)) { return $bin }
			}
		}
	}
	foreach ($shName in @('zsh', 'bash', 'sh', 'ksh')) {
		$cmds = Get-Command "$shName.exe", $shName -ErrorAction SilentlyContinue
		foreach ($c in $cmds) {
			if ($c.Source -and ($c.Source -notmatch '(?i)[\\/]system32[\\/]')) {
				return $c.Source
			}
		}
	}
	return $null
}

$MsysHome = Get-Msys2UserHome

$vaultCandidates = @(
	$env:VAULT_DIR,
	[System.IO.Path]::Combine($HOME, '.local\share\vault'),
	[System.IO.Path]::Combine($HOME, '.config\vault'),
	[System.IO.Path]::Combine($HOME, '.vault')
)
if ($MsysHome) {
	$vaultCandidates += @(
		[System.IO.Path]::Combine($MsysHome, '.local\share\vault'),
		[System.IO.Path]::Combine($MsysHome, '.config\vault'),
		[System.IO.Path]::Combine($MsysHome, '.vault')
	)
}

$vaultDir = $null
foreach ($candidate in $vaultCandidates) {
	if ($candidate -and [System.IO.File]::Exists([System.IO.Path]::Combine($candidate, 'vault.ps1'))) {
		$vaultDir = $candidate
		break
	}
}

$script:_VaultDir = $vaultDir
$script:_VaultLoaded = $false
$script:_VaultEnvLoaded = $false
function _Load-VaultEnv([string]$Root) {
	if (-not $Root -or -not [System.IO.Directory]::Exists($Root)) { return $false }
	$env:VAULT_DIR = $Root
	$homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } elseif ($env:HOME) { $env:HOME } else { "~" }
	$files = try {
		[System.IO.Directory]::EnumerateFiles($Root, '*.env', [System.IO.SearchOption]::AllDirectories)
	} catch {
		return $false
	}
	foreach ($file in $files) {
		$name = [System.IO.Path]::GetFileName($file)
		if ($name -match '(?i)template|example') { continue }
		$isCrypt = $false
		try {
			$fs = [System.IO.File]::OpenRead($file)
			try {
				$buf = New-Object byte[] 10
				$read = $fs.Read($buf, 0, 10)
				if ($read -ge 8) {
					$header = [System.Text.Encoding]::ASCII.GetString($buf, 0, $read)
					if ($header.Contains('GITCRYPT')) { $isCrypt = $true }
				}
			} finally {
				$fs.Dispose()
			}
		} catch {
			continue
		}
		if ($isCrypt) { continue }
		foreach ($rawLine in [System.IO.File]::ReadLines($file)) {
			$line = $rawLine.Trim()
			if (-not $line -or $line.StartsWith('#') -or -not $line.Contains('=')) { continue }
			$parts = $line.Split('=', 2)
			$key = ($parts[0].Trim() -replace '^export\s+', '').Trim()
			if (-not $key) { continue }
			$val = $parts[1].Trim()
			if (($val.Length -ge 2) -and (($val.StartsWith('"') -and $val.EndsWith('"')) -or ($val.StartsWith("'") -and $val.EndsWith("'")))) {
				$val = $val.Substring(1, $val.Length - 2)
			}
			if ($val.Contains('$')) {
				$val = $val.Replace('${HOME}', $homeDir).Replace('$HOME', $homeDir)
				$val = [System.Text.RegularExpressions.Regex]::Replace($val, '\$\{VAULT_DIR:-[^\}]+\}', $Root)
				$val = $val.Replace('${VAULT_DIR}', $Root).Replace('$VAULT_DIR', $Root)
			}
			[System.Environment]::SetEnvironmentVariable($key, $val, [System.EnvironmentVariableTarget]::Process)
		}
	}
	$script:_VaultEnvLoaded = $true
	return $true
}
function _Ensure-VaultLoaded {
	if ($script:_VaultLoaded -or -not $script:_VaultDir) { return $script:_VaultLoaded }
	$vScript = [System.IO.Path]::Combine($script:_VaultDir, 'vault.ps1')
	if (-not [System.IO.File]::Exists($vScript)) { return $false }
	$script:_VaultLoaded = $true
	$before = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
	foreach ($fn in (Get-ChildItem -Path 'Function:\')) {
		$before[$fn.Name] = $fn.ScriptBlock
	}
	. $vScript
	foreach ($fn in (Get-ChildItem -Path 'Function:\')) {
		if (-not $before.ContainsKey($fn.Name) -or -not [object]::ReferenceEquals($before[$fn.Name], $fn.ScriptBlock)) {
			Set-Item -Path "Function:\global:$($fn.Name)" -Value $fn.ScriptBlock
		}
	}
	return $true
}
if ($vaultDir) {
	[void](_Load-VaultEnv $vaultDir)
	$vaultLazyCommands = @(
		'vault-status',
		'vault-keys',
		'vault-lock',
		'vault-unlock',
		'vault-perms',
		'vault-ssh-config',
		'vault-audit',
		'vault-backup',
		'vault-age-keygen',
		'vault-age-encrypt',
		'vault-age-decrypt'
	)
	foreach ($vFn in $vaultLazyCommands) {
		if (-not (Test-Path -LiteralPath "Function:\$vFn")) {
			Set-Item -Path "Function:\global:$vFn" -Value ([scriptblock]::Create("if (_Ensure-VaultLoaded) { `$cmd = Get-Command -Name '$vFn' -CommandType Function -ErrorAction SilentlyContinue; if (`$cmd -and `$cmd.ScriptBlock.ToString() -notmatch '_Ensure-VaultLoaded') { & `$cmd @args } }"))
		}
	}
}

$shellCandidates = @(
	$env:SHELL_REPO_DIR,
	[System.IO.Path]::Combine($PSScriptRoot, '..\..\..'),
	[System.IO.Path]::Combine($HOME, '.local\share\shell'),
	[System.IO.Path]::Combine($HOME, '.config\shell'),
	[System.IO.Path]::Combine($HOME, '.shell'),
	'C:\Program Files\Shell'
)
if ($MsysHome) {
	$shellCandidates += @(
		[System.IO.Path]::Combine($MsysHome, '.local\share\shell'),
		[System.IO.Path]::Combine($MsysHome, '.config\shell'),
		[System.IO.Path]::Combine($MsysHome, '.shell')
	)
}

$shellDir = $null
foreach ($candidate in $shellCandidates) {
	if ($candidate -and [System.IO.File]::Exists([System.IO.Path]::Combine($candidate, 'shell.sh'))) {
		$shellDir = $candidate
		break
	}
}
if ($shellDir -and -not $env:SHELL_REPO_DIR) {
	$env:SHELL_REPO_DIR = [System.IO.Path]::GetFullPath($shellDir)
}

function _Resolve-KnownFolder {
	param(
		[string]$RegValueName,
		[string]$SpecialFolderName,
		[string]$Fallback
	)
	if ($SpecialFolderName) {
		try {
			$sf = [Enum]::Parse([Environment+SpecialFolder], $SpecialFolderName)
			$resolved = [Environment]::GetFolderPath($sf)
			if ($resolved) { return $resolved }
		} catch {}
	}
	if ($RegValueName) {
		try {
			$usf = Get-ItemProperty -Path 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction SilentlyContinue
			$raw = $usf.$RegValueName
			if ($raw) { return [Environment]::ExpandEnvironmentVariables($raw) }
		} catch {}
	}
	return $Fallback
}

$OneDrive  = if ($env:OneDrive) { $env:OneDrive } else { "${Home}\OneDrive" }
$Desktop   = _Resolve-KnownFolder -RegValueName 'Desktop' -SpecialFolderName 'Desktop' -Fallback "${Home}\Desktop"
$Documents = _Resolve-KnownFolder -RegValueName 'Personal' -SpecialFolderName 'MyDocuments' -Fallback "${Home}\Documents"
$Images    = _Resolve-KnownFolder -RegValueName 'My Pictures' -SpecialFolderName 'MyPictures' -Fallback "${Home}\Pictures"
$Workspace = "${Home}\Workspace"
$Downloads = _Resolve-KnownFolder -RegValueName '{374DE290-123F-4565-9164-39C4925E467B}' -SpecialFolderName '' -Fallback "${Home}\Downloads"

$VIRTUAL_STORE = "$($env:LOCALAPPDATA)\VirtualStore"
$FASM_STORE    = "${VIRTUAL_STORE}\Program Files\FASM"
$FASM2_STORE   = "${VIRTUAL_STORE}\Program Files\FASM2"
$FASMG_STORE   = "${VIRTUAL_STORE}\Program Files\FASMG"
$FASMARM_STORE = "${VIRTUAL_STORE}\Program Files\FASMARM"

function Test-IsAdmin {
	if ($null -eq $global:IsAdmin) {
		$identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
		$principal = [System.Security.Principal.WindowsPrincipal]::new($identity)
		$global:IsAdmin = $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
	}
	return $global:IsAdmin
}

### ================================
### NAVEGACAO E EDICAO
### ================================

function _Open-ProfileEditor([string]$TargetPath) {
	foreach ($ed in @("notepad++", "hx", "nvim", "code", "notepad.exe")) {
		if (Get-Command $ed -ErrorAction SilentlyContinue) { & $ed $TargetPath; return }
	}
}
function Edit-Profile-Logic {
	$target = if ($PROFILE) {
		[System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($PROFILE), 'profile.ps1')
	} else {
		$cands = @("${Home}\Documents\PowerShell\profile.ps1", "${Home}\OneDrive\Documents\PowerShell\profile.ps1", "${Home}\OneDrive\Documentos\PowerShell\profile.ps1")
		$found = $cands | Where-Object { Test-Path $_ } | Select-Object -First 1
		if ($found) { $found } else { $cands[0] }
	}
	_Open-ProfileEditor $target
}
function Edit-Profile-Visual {
	$target = if ($PROFILE) {
		[System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($PROFILE), 'Microsoft.PowerShell_profile.ps1')
	} else {
		$cands = @("${Home}\Documents\PowerShell\Microsoft.PowerShell_profile.ps1", "${Home}\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1", "${Home}\OneDrive\Documentos\PowerShell\Microsoft.PowerShell_profile.ps1")
		$found = $cands | Where-Object { Test-Path $_ } | Select-Object -First 1
		if ($found) { $found } else { $cands[0] }
	}
	_Open-ProfileEditor $target
}

function Goto-User { Set-Location -Path "${Home}" }
function Goto-OneDrive { Set-Location -Path "${OneDrive}" }
function Goto-Desktop { Set-Location -Path "${Desktop}" }
function Goto-Documents { Set-Location -Path "${Documents}" }
function Goto-Workspace { Set-Location -Path "${Workspace}" }
function Goto-Images { Set-Location -Path "${Images}" }
function Goto-Downloads { Set-Location -Path "${Downloads}" }
function Goto-Virtual-Store { Set-Location -Path "${VIRTUAL_STORE}" }
function Goto-FASM-Store { Set-Location -Path "${FASM_STORE}" }
function Goto-Machine { Set-Location -Path "$SYSTEM32" }
function Goto-Msys { Set-Location -Path $(if ($MsysHome) { $MsysHome } else { 'C:\msys64' }) }

function Show-Explorer { explorer.exe . }
function Show-User { explorer.exe "${Home}" }
function Show-OneDrive { explorer.exe "${OneDrive}" }
function Show-Desktop { explorer.exe "${Desktop}" }
function Show-Documents { explorer.exe "${Documents}" }
function Show-Workspace { explorer.exe "${Workspace}" }
function Show-Images { explorer.exe "${Images}" }
function Show-Downloads { explorer.exe "${Downloads}" }
function Show-Virtual-Store { explorer.exe "${VIRTUAL_STORE}" }
function Show-FASM-Store { explorer.exe "${FASM_STORE}" }
function Show-Machine { explorer.exe "$SYSTEM32" }
function Show-Msys { explorer.exe $(if ($MsysHome) { $MsysHome } else { 'C:\msys64' }) }

### ================================
### SISTEMA E ADMINISTRACAO
### ================================

function Start-Admin {
	param(
		[parameter(Mandatory=$true, Position=0)][string] $Name,
		[parameter(Mandatory=$false, ValueFromRemainingArguments=$true)][string[]] $Args,
		[parameter(Mandatory=$false)][string] $WindowStyle = "Normal",
		[parameter(Mandatory=$false)][switch] $NoNewWindow,
		[parameter(Mandatory=$false)][switch] $PassThru
	)

	$sp = @{ FilePath = $Name; PassThru = [bool]$PassThru; ErrorAction = "Stop" }
	if ($Args -and $Args.Count -gt 0) { $sp.ArgumentList = $Args }
	$elevated = Test-IsAdmin
	if ($NoNewWindow -and $elevated) {
		$sp.NoNewWindow = $true
	} elseif ($elevated) {
		$sp.WindowStyle = $WindowStyle
	} else {
		$sp.Verb = "RunAs"
		$sp.WindowStyle = $WindowStyle
	}
	try {
		return (Start-Process @sp)
	} catch {
		Write-Warning "Elevação UAC cancelada ou falhou para '$Name': $($_.Exception.Message)"
		return $null
	}
}

function _Quote-AdminArg([string]$Val) {
	if ($Val -match '[\s"]') { return '"' + ($Val -replace '"', '\"') + '"' }
	return $Val
}

function Start-Windows-Terminal-Admin {
	param([parameter(Mandatory=$true, Position=0)][string] $Name, [parameter(ValueFromRemainingArguments=$true)][string[]] $Args)
	$quoted = @(_Quote-AdminArg $Name) + @($Args | ForEach-Object { _Quote-AdminArg $_ })
	Start-Admin -Name "wt.exe" -Args ($quoted -join " ")
}

function Start-Console-Host-Admin {
	param([parameter(Mandatory=$true, Position=0)][string] $Name, [parameter(ValueFromRemainingArguments=$true)][string[]] $Args)
	$quoted = @(_Quote-AdminArg $Name) + @($Args | ForEach-Object { _Quote-AdminArg $_ })
	Start-Admin -Name "conhost.exe" -Args ($quoted -join " ")
}

### ================================
### AMBIENTE E VARIAVEIS
### ================================

function Setx-User {
	param(
		[Parameter(Mandatory=$true)] [string]$Name,
		[Parameter(Mandatory=$true)] [string]$Value
	)
	[Environment]::SetEnvironmentVariable($Name, $Value, [System.EnvironmentVariableTarget]::User)
	Set-Item -Path "env:$Name" -Value $Value

	Write-Host "Variável '$Name' definida como '$Value' (User Scope)" -ForegroundColor Cyan
}

function Setx-Machine {
	param(
		[Parameter(Mandatory=$true)] [string]$Name,
		[Parameter(Mandatory=$true)] [string]$Value
	)
	if (Test-IsAdmin) {
		[Environment]::SetEnvironmentVariable($Name, $Value, [System.EnvironmentVariableTarget]::Machine)
		Set-Item -Path "env:$Name" -Value $Value

		Write-Host "Variável '$Name' definida como '$Value' (Machine Scope)" -ForegroundColor Red
	} else {
		Write-Warning "Você precisa executar como Administrador para definir variáveis de sistema (Machine)."
	}
}

function Getx-User {
	param([string]$Name)
	$val = Get-Content "env:$Name" -ErrorAction SilentlyContinue
	if (-not $val) {
		$val = [Environment]::GetEnvironmentVariable($Name, [System.EnvironmentVariableTarget]::User)
	}
	return $val
}

function Getx-Machine {
	param([string]$Name)
	[Environment]::GetEnvironmentVariable($Name, [System.EnvironmentVariableTarget]::Machine)
}

function Get-VM-IPs {
	Get-VM | Where-Object {$_.State -eq "Running"} | ForEach-Object {
		$vm = $_
		$vm.NetworkAdapters | Select-Object @{N='VMName';E={$vm.VMName}}, MacAddress, SwitchName, IPAddresses
	}
}

function Get-IP {
	param([switch]$all)
	if ($all) {
		Get-NetIPConfiguration -Detailed
	} else {
		Get-NetIPConfiguration | Select-Object InterfaceAlias, IPv4Address, IPv6LinkLocalAddress, DNSServer
	}
}

### ================================
### FERRAMENTAS
### ================================

function Browser-Search {
	param([parameter(ValueFromRemainingArguments=$true)][string[]] $Args)
	lynx -use_mouse=on -nobrowse=on -nopause=on -show_cursor=off $Args
}

### ================================
### EMISSAO E UI SEMANTICA
### ================================

function _ui_has_color([bool]$Stderr = $false) {
	if ($env:NO_COLOR) { return $false }
	if ($env:CLICOLOR -eq "0") { return $false }
	if ($env:TERM -eq "dumb") { return $false }
	try {
		$redirected = if ($Stderr) { [Console]::IsErrorRedirected } else { [Console]::IsOutputRedirected }
		if ($redirected) { return $false }
	} catch {
		return $false
	}
	return $true
}

function _ui_has_icons([bool]$Stderr = $false) {
	if (-not (_ui_has_color $Stderr)) { return $false }
	if ($env:NO_ICONS) { return $false }
	if ($env:FORCE_RAW_TTY -cin @("1", "true", "yes")) { return $false }
	$flags = @($env:RAW_TTY, $env:LC_RAW_TTY, $env:UNIVERSAL_RAW_TTY)
	foreach ($flag in $flags) {
		if ($flag -cin @("0", "false", "no")) { return $true }
	}
	foreach ($flag in $flags) {
		if ($flag -cin @("1", "true", "yes")) { return $false }
	}
	if ($env:TERM -and ($env:TERM -cmatch '^(linux$|cons25|wvt25|wsvt|vt[0-9])')) { return $false }
	return $true
}

function _ui_emit([string]$Ansi, [string]$GlyphPrefix, [string]$PlainPrefix, [string]$Msg, [bool]$Stderr = $false) {
	$esc = [char]27
	if (_ui_has_icons $Stderr) {
		$line = "${esc}[${Ansi}${GlyphPrefix} ${esc}[0m$Msg"
	} elseif (_ui_has_color $Stderr) {
		$line = "${esc}[${Ansi}${PlainPrefix}${esc}[0m $Msg"
	} else {
		$line = "$PlainPrefix $Msg"
	}
	if ($Stderr) {
		[Console]::Error.WriteLine($line)
	} else {
		Write-Host $line
	}
}

function _ui_step([string]$msg) { _ui_emit "1;36m" "==>" "==>" $msg $false }
function _ui_sub([string]$msg)  { _ui_emit "1;34m" ("  " + [char]0x21B3) "  ->" $msg $false }
function _ui_ok([string]$msg)   { _ui_emit "1;32m" ("  " + [char]0x2714) "  OK" $msg $false }
function _ui_warn([string]$msg) { _ui_emit "1;33m" ("  " + [char]0x25B2) "  WARN" $msg $true }
function _ui_err([string]$msg)  { _ui_emit "1;31m" ("  " + [char]0x2718) "  FAIL" $msg $true }
function _ui_info([string]$msg) { _ui_emit "1;36m" ("  " + [char]0x2022) "  INFO" $msg $false }

function _ui_banner([string]$title) {
	$sep = "=" * 64
	if (_ui_has_color $false) {
		$esc = [char]27
		Write-Host "`n${esc}[1;36m$sep${esc}[0m"
		Write-Host "${esc}[1m  $title${esc}[0m"
		Write-Host "${esc}[1;36m$sep${esc}[0m`n"
	} else {
		Write-Host "`n$sep"
		Write-Host "  $title"
		Write-Host "$sep`n"
	}
}

### ================================
### LAZY MODULE LOADER
### ================================
function _Resolve-PwshLib([string]$Name) {
	$cands = @(
		(Join-Path $PSScriptRoot "lib\$Name"),
		$(if ($env:SHELL_REPO_DIR) { Join-Path $env:SHELL_REPO_DIR "target\windows\powershell\lib\$Name" }),
		(Join-Path $HOME ".local\share\shell\target\windows\powershell\lib\$Name")
	)
	foreach ($c in $cands) {
		if ($c -and [System.IO.File]::Exists($c)) { return $c }
	}
	return $null
}

function Update-Winget { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Winget @args } }
function Update-Scoop { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Scoop @args } }
function Update-Choco { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Choco @args } }
function Update-Windows { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Windows @args } }
function Update-Git { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Git @args } }
function Push-Git { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Push-Git @args } }
function Sync-WindowsVimJunction { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Sync-WindowsVimJunction @args } }
function Update-Editors { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Editors @args } }
function Sync-Extensions { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Sync-Extensions @args } }
function Update-EmacsModes { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-EmacsModes @args } }
function Update-Profile { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Profile @args } }
function Update-Vault { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Vault @args } }
function Update-Shell { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Shell @args } }
function Reinstall-Shell { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Reinstall-Shell @args } }
function Bench-Shell { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Bench-Shell @args } }
function Clean-Cache { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Clean-Cache @args } }
function Update-Wifi { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Wifi @args } }
function Update-Network { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Network @args } }
function Switch-Network { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Switch-Network @args } }
function Use-NetworkUsb { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Use-NetworkUsb @args } }
function Use-NetworkEth { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Use-NetworkEth @args } }
function Use-NetworkWifi { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Use-NetworkWifi @args } }
function Use-NetworkAuto { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Use-NetworkAuto @args } }
function Update-System { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-System @args } }
function Clean-System { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Clean-System @args } }
function Update-Agy { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Agy @args } }
function Update-Npm { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Npm @args } }
function Update-Tools { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Tools @args } }
function Update-Packages { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Packages @args } }
function Update-Environment { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Environment @args } }
function Update-Wsl { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Wsl @args } }
function Update-Setup { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-Setup @args } }
function Invoke-Setup { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Invoke-Setup @args } }
function Update-All { $p = _Resolve-PwshLib 'update.ps1'; if ($p) { . $p; Update-All @args } }

### ================================
### MANUAIS E DOCUMENTACAO
### ================================

function Windows-Manual {
	param([string]$term)
	Start-Process "https://learn.microsoft.com/en-us/search/?terms=$term"
}

function Unix-Manual {
	param([string] $section, [string] $command)
	$number = $section
	if (-not [char]::IsDigit($section[-1])) { $number = $section -replace ".$" }
	wsl w3m "https://www.man7.org/linux/man-pages/man$number/$command.$section.html"
}

function Wsl-Manual {
	param([parameter(ValueFromRemainingArguments=$true)][string[]] $Args)
	wsl man $Args
}

### ================================
### ALIASES
### ================================

Set-Alias "show" "Show-Explorer" -Force -Option AllScope
Set-Alias "clr" "clear" -Force -Option AllScope
Set-Alias "ip" "Get-IP" -Force -Option AllScope

Set-Alias "admin" "Start-Admin" -Force -Option AllScope
Set-Alias "admin-wt" "Start-Windows-Terminal-Admin" -Force -Option AllScope
Set-Alias "admin-ch" "Start-Console-Host-Admin" -Force -Option AllScope

Set-Alias "upget" "Update-Winget" -Force -Option AllScope
Set-Alias "upscp" "Update-Scoop" -Force -Option AllScope
Set-Alias "upcho" "Update-Choco" -Force -Option AllScope
Set-Alias "upsys" "Update-System" -Force -Option AllScope
Set-Alias "upnpm" "Update-Npm" -Force -Option AllScope
Set-Alias "uptls" "Update-Tools" -Force -Option AllScope
Set-Alias "uppm" "Update-Packages" -Force -Option AllScope
Set-Alias "upenv" "Update-Environment" -Force -Option AllScope
Set-Alias "upagy" "Update-Agy" -Force -Option AllScope
Set-Alias "upwsl" "Update-Wsl" -Force -Option AllScope
Set-Alias "upsh" "Update-Shell" -Force -Option AllScope
# upmod bound below to Update-PsModules (Update-PSResource / Update-Module)
Set-Alias "upwin" "Update-Windows" -Force -Option AllScope
Set-Alias "upgit" "Update-Git" -Force -Option AllScope
Set-Alias "plgit" "Update-Git" -Force -Option AllScope
Set-Alias "pull-git" "Update-Git" -Force -Option AllScope
Set-Alias "psgit" "Push-Git" -Force -Option AllScope
Set-Alias "uped" "Update-Editors" -Force -Option AllScope
Set-Alias "update-extensions" "Sync-Extensions" -Force -Option AllScope
Set-Alias "upext" "Sync-Extensions" -Force -Option AllScope
Set-Alias "uprc" "Update-Profile" -Force -Option AllScope
Set-Alias "upprofile" "Update-Profile" -Force -Option AllScope
Set-Alias "sync-profile" "Update-Profile" -Force -Option AllScope
Set-Alias "upvt" "Update-Vault" -Force -Option AllScope
function vault {
	param(
		[Parameter(Position = 0)]
		[string]$Action = "status",
		[Parameter(ValueFromRemainingArguments = $true)]
		[object[]]$Rest
	)
	switch ($Action.ToLowerInvariant()) {
		{ $_ -in @("-h", "--help", "help") } {
			Write-Output "Uso: vault [status|lock|unlock|perms|keys|ssh-config|audit|backup|update] (alias: vlt)"
			return
		}
		{ $_ -in @("-i", "--info") } {
			if (Get-Command Show-ShellCmdInfo -ErrorAction SilentlyContinue) { Show-ShellCmdInfo "vault" }
			return
		}
		"status"     { [void](_Ensure-VaultLoaded); vault-status @Rest; return }
		"lock"       { [void](_Ensure-VaultLoaded); vault-lock @Rest; return }
		"unlock"     { [void](_Ensure-VaultLoaded); vault-unlock @Rest; return }
		"perms"      { [void](_Ensure-VaultLoaded); vault-perms @Rest; return }
		"keys"       { [void](_Ensure-VaultLoaded); vault-keys @Rest; return }
		"ssh-config" { [void](_Ensure-VaultLoaded); vault-ssh-config @Rest; return }
		"audit"      { [void](_Ensure-VaultLoaded); vault-audit @Rest; return }
		"backup"     { [void](_Ensure-VaultLoaded); vault-backup @Rest; return }
		"update"     { Update-Vault @Rest; return }
		default      { [void](_Ensure-VaultLoaded); vault-status $Action @Rest; return }
	}
}
Set-Alias "vlt" "vault" -Force -Option AllScope
Set-Alias "upstp" "Update-Setup" -Force -Option AllScope
Set-Alias "upsetup" "Update-Setup" -Force -Option AllScope
Set-Alias "setup" "Invoke-Setup" -Force -Option AllScope
Set-Alias "u" "Update-All" -Force -Option AllScope
Set-Alias "upall" "Update-All" -Force -Option AllScope
Set-Alias "update-emacs-modes" "Update-EmacsModes" -Force -Option AllScope
Set-Alias "upmodes" "Update-EmacsModes" -Force -Option AllScope
Set-Alias "resh" "Reinstall-Shell" -Force -Option AllScope
Set-Alias "bsh" "Bench-Shell" -Force -Option AllScope
Set-Alias "shell-bench" "Bench-Shell" -Force -Option AllScope
Set-Alias "ccache" "Clean-Cache" -Force -Option AllScope
Set-Alias "cleancache" "Clean-Cache" -Force -Option AllScope
Set-Alias "upwf" "Update-Wifi" -Force -Option AllScope
Set-Alias "upnet" "Update-Network" -Force -Option AllScope
Set-Alias "net-switch" "Switch-Network" -Force -Option AllScope
Set-Alias "net-use" "Switch-Network" -Force -Option AllScope
Set-Alias "nsw" "Switch-Network" -Force -Option AllScope
Set-Alias "netsw" "Switch-Network" -Force -Option AllScope
Set-Alias "nuse" "Switch-Network" -Force -Option AllScope
Set-Alias "use-usb" "Use-NetworkUsb" -Force -Option AllScope
Set-Alias "sw-usb" "Use-NetworkUsb" -Force -Option AllScope
Set-Alias "use-eth" "Use-NetworkEth" -Force -Option AllScope
Set-Alias "sw-eth" "Use-NetworkEth" -Force -Option AllScope
Set-Alias "use-wifi" "Use-NetworkWifi" -Force -Option AllScope
Set-Alias "sw-wifi" "Use-NetworkWifi" -Force -Option AllScope
Set-Alias "use-auto" "Use-NetworkAuto" -Force -Option AllScope
Set-Alias "sw-auto" "Use-NetworkAuto" -Force -Option AllScope
Set-Alias "cleansys" "Clean-System" -Force -Option AllScope
Set-Alias "clearsys" "Clean-System" -Force -Option AllScope
Set-Alias "sysclean" "Clean-System" -Force -Option AllScope
Set-Alias "syscls" "Clean-System" -Force -Option AllScope
Set-Alias "clear-system" "Clean-System" -Force -Option AllScope

Remove-Item -Path @("alias:gl", "alias:gp", "alias:gcm") -Force -ErrorAction Ignore

function Invoke-GitStatusSb { git status -sb @args }
Set-Alias "gs" "Invoke-GitStatusSb" -Force -Option AllScope
Set-Alias "vcs-status" "Invoke-GitStatusSb" -Force -Option AllScope
function Invoke-GitDiff { git diff @args }
Set-Alias "gd" "Invoke-GitDiff" -Force -Option AllScope
Set-Alias "vcs-diff" "Invoke-GitDiff" -Force -Option AllScope
function Invoke-GitStatus { git status @args }
Set-Alias "gst" "Invoke-GitStatus" -Force -Option AllScope
function Invoke-GitCheckout { git checkout @args }
Set-Alias "gco" "Invoke-GitCheckout" -Force -Option AllScope
function Invoke-GitCheckoutBranch { git checkout -b @args }
Set-Alias "gcb" "Invoke-GitCheckoutBranch" -Force -Option AllScope
function Invoke-GitSwitch { git switch @args }
Set-Alias "gsw" "Invoke-GitSwitch" -Force -Option AllScope
function Invoke-GitSwitchCreate { git switch -c @args }
Set-Alias "gswc" "Invoke-GitSwitchCreate" -Force -Option AllScope
function Invoke-GitCommitMsg { git commit -m @args }
Set-Alias "gcm" "Invoke-GitCommitMsg" -Force -Option AllScope
function Invoke-GitAddAll { git add --all @args }
Set-Alias "gaa" "Invoke-GitAddAll" -Force -Option AllScope
function Invoke-GitPull { git pull @args }
Set-Alias "gl" "Invoke-GitPull" -Force -Option AllScope
function Invoke-GitPush { git push @args }
Set-Alias "gp" "Invoke-GitPush" -Force -Option AllScope
function Invoke-GitLogGraph { git log --oneline --decorate --graph -n 20 @args }
Set-Alias "glog" "Invoke-GitLogGraph" -Force -Option AllScope

Set-Alias "brw" "Browser-Search" -Force -Option AllScope
Set-Alias "win-man" "Windows-Manual" -Force -Option AllScope
Set-Alias "wman" "Windows-Manual" -Force -Option AllScope
Set-Alias "unix-man" "Unix-Manual" -Force -Option AllScope
Set-Alias "uman" "Unix-Manual" -Force -Option AllScope
Set-Alias "mandoc" "Unix-Manual" -Force -Option AllScope
Set-Alias "wsl-man" "Wsl-Manual" -Force -Option AllScope

### ================================
### SERVER ALIASES
### ================================

function Resolve-VaultSshKey([string]$explicitKey, [string]$keyName) {
	if ($explicitKey -and (Test-Path $explicitKey)) { return $explicitKey }
	$homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } elseif ($env:HOME) { $env:HOME } else { "~" }

	$candidates = @(
		$(if ($env:VAULT_DIR) { Join-Path $env:VAULT_DIR "keys\ssh\$keyName" }),
		$(if ($env:VAULT_DIR) { Join-Path $env:VAULT_DIR "keys\$keyName" }),
		(Join-Path $homeDir ".local\share\vault\keys\ssh\$keyName"),
		(Join-Path $homeDir ".local\share\vault\keys\$keyName"),
		(Join-Path $homeDir ".config\vault\keys\ssh\$keyName"),
		(Join-Path $homeDir ".config\vault\keys\$keyName"),
		(Join-Path $homeDir ".vault\keys\ssh\$keyName"),
		(Join-Path $homeDir ".vault\keys\$keyName")
	)

	if ($MsysHome) {
		$candidates += @(
			(Join-Path $MsysHome ".local\share\vault\keys\ssh\$keyName"),
			(Join-Path $MsysHome ".local\share\vault\keys\$keyName"),
			(Join-Path $MsysHome ".config\vault\keys\ssh\$keyName"),
			(Join-Path $MsysHome ".config\vault\keys\$keyName"),
			(Join-Path $MsysHome ".vault\keys\ssh\$keyName"),
			(Join-Path $MsysHome ".vault\keys\$keyName")
		)
	}

	return ($candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1)
}

function personal-server {
	$ip = $env:PERSONAL_SERVER_IP
	if (-not $ip -and (_Ensure-VaultLoaded)) {
		$ip = $env:PERSONAL_SERVER_IP
	}
	if (-not $ip) {
		_ui_err "PERSONAL_SERVER_IP não definida (configure no Vault ou variável de ambiente)."
		return
	}
	$user = if ($env:PERSONAL_SERVER_USER) { $env:PERSONAL_SERVER_USER } else { "ubuntu" }
	$key = Resolve-VaultSshKey $env:PERSONAL_SERVER_KEY "personal-server.key"
	if ($key) {
		$env:PERSONAL_SERVER_KEY = $key
		ssh -i $key "${user}@${ip}" $args
	} else {
		ssh "${user}@${ip}" $args
	}
}

function venture-server {
	$ip = $env:VENTURE_SERVER_IP
	if (-not $ip -and (_Ensure-VaultLoaded)) {
		$ip = $env:VENTURE_SERVER_IP
	}
	if (-not $ip) {
		_ui_err "VENTURE_SERVER_IP não definida (configure no Vault ou variável de ambiente)."
		return
	}
	$user = if ($env:VENTURE_SERVER_USER) { $env:VENTURE_SERVER_USER } else { "ubuntu" }
	$key = Resolve-VaultSshKey $env:VENTURE_SERVER_KEY "venture-server.key"
	if ($key) {
		$env:VENTURE_SERVER_KEY = $key
		ssh -i $key "${user}@${ip}" $args
	} else {
		ssh "${user}@${ip}" $args
	}
}

### ================================
### EMACS ALIASES
### ================================

function _restore_tty_cursor {
	[Console]::Write("$([char]27)[1 q$([char]27)]112`a$([char]27)]112$([char]27)\")
}

function _Get-EmacsServerFile {
	if ($env:EMACS_SERVER_FILE) { return $env:EMACS_SERVER_FILE }
	$baseHome = if ($env:HOME) { $env:HOME } else { $env:USERPROFILE }
	$authFile = Join-Path $baseHome ".emacs.d\var\server\auth\server"
	if (Test-Path -LiteralPath $authFile) { return $authFile }
	return (Join-Path $baseHome ".emacs.d\server\server")
}

function _Test-EmacsServerFile([string]$Path) {
	if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $false }
	$firstLine = Get-Content -LiteralPath $Path -TotalCount 1 -ErrorAction SilentlyContinue
	if (-not $firstLine -or $firstLine -notmatch '^([^:\s]+):(\d+)\s+(\d+)') {
		Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
		return $false
	}
	$port = [int]$Matches[2]
	$srvPid = [int]$Matches[3]
	$proc = Get-Process -Id $srvPid -ErrorAction SilentlyContinue
	if (-not $proc -or $proc.ProcessName -notmatch '^emacs') {
		Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
		return $false
	}
	$tcp = $null
	$alive = $false
	try {
		$tcp = [System.Net.Sockets.TcpClient]::new()
		$ar = $tcp.BeginConnect("127.0.0.1", $port, $null, $null)
		if ($ar.AsyncWaitHandle.WaitOne(150)) {
			$tcp.EndConnect($ar)
			$alive = $true
		}
	} catch {
		$alive = $false
	} finally {
		if ($tcp) { $tcp.Dispose() }
	}
	if (-not $alive) {
		Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
		return $false
	}
	return $true
}

function _Resolve-EmacsClientCli {
	return (Get-Command emacsclient -ErrorAction SilentlyContinue | Select-Object -First 1)
}

function _Ensure-EmacsDaemon {
	$srvFile = _Get-EmacsServerFile
	$cli = _Resolve-EmacsClientCli
	if (_Test-EmacsServerFile $srvFile) {
		if ($cli) {
			& $cli.Source --server-file $srvFile --eval "t" *> $null
			if ($LASTEXITCODE -eq 0) { return $srvFile }
		} else {
			return $srvFile
		}
	}
	if (-not (Get-Command runemacs -ErrorAction SilentlyContinue)) {
		return $null
	}
	$baseHome = if ($env:HOME) { $env:HOME } else { $env:USERPROFILE }
	$initDir = Join-Path $baseHome ".emacs.d"
	Start-Process -FilePath "runemacs" -ArgumentList @("--no-site-file", "--fg-daemon", "--init-directory", $initDir) -WindowStyle Hidden
	for ($i = 0; $i -lt 80; $i++) {
		Start-Sleep -Milliseconds 250
		$checkFile = _Get-EmacsServerFile
		if (_Test-EmacsServerFile $checkFile) {
			if ($cli) {
				& $cli.Source --server-file $checkFile --eval "t" *> $null
				if ($LASTEXITCODE -eq 0) { return $checkFile }
			} else {
				return $checkFile
			}
		}
	}
	return $null
}

function ek {
	$srvFile = _Get-EmacsServerFile
	$cli = _Resolve-EmacsClientCli
	$graceful = $false
	if ($srvFile -and (_Test-EmacsServerFile $srvFile) -and $cli) {
		& $cli.Source --server-file $srvFile --eval "(kill-emacs)" *> $null
		if ($LASTEXITCODE -eq 0) {
			$graceful = $true
			for ($i = 0; $i -lt 20; $i++) {
				if (-not (Get-Process -Name "emacs" -ErrorAction SilentlyContinue)) { break }
				Start-Sleep -Milliseconds 100
			}
		}
	}
	if (-not $graceful -or (Get-Process -Name "emacs" -ErrorAction SilentlyContinue)) {
		taskkill /IM emacs.exe /F 2> $null
	}
	if ($srvFile -and (Test-Path -LiteralPath $srvFile)) {
		Remove-Item -LiteralPath $srvFile -Force -ErrorAction SilentlyContinue
	}
	_restore_tty_cursor
}
function es {
	$null = _Test-EmacsServerFile (_Get-EmacsServerFile)
	$baseHome = if ($env:HOME) { $env:HOME } else { $env:USERPROFILE }
	$initDir = Join-Path $baseHome ".emacs.d"
	Start-Process -FilePath "runemacs" -ArgumentList @("--no-site-file", "--fg-daemon", "--init-directory", $initDir) -WindowStyle Hidden
	_restore_tty_cursor
}
function er {
	ek
	es
	_restore_tty_cursor
}
function ec {
	$srvFile = _Ensure-EmacsDaemon
	$baseHome = if ($env:HOME) { $env:HOME } else { $env:USERPROFILE }
	$initDir = Join-Path $baseHome ".emacs.d"
	if ($srvFile -and (Get-Command emacsclientw -ErrorAction SilentlyContinue)) {
		$cliArgs = @("--create-frame", "--server-file", $srvFile)
		if ($args) { $cliArgs += $args } else { $cliArgs += "--no-wait" }
		& emacsclientw @cliArgs
		if ($LASTEXITCODE -ne 0 -and (Get-Command runemacs -ErrorAction SilentlyContinue)) {
			Start-Process -FilePath "runemacs" -ArgumentList (@("--no-site-file", "--init-directory", $initDir) + $args)
		}
	} elseif (Get-Command runemacs -ErrorAction SilentlyContinue) {
		Start-Process -FilePath "runemacs" -ArgumentList (@("--no-site-file", "--init-directory", $initDir) + $args)
	} else {
		_ui_err "emacs not found."
	}
	_restore_tty_cursor
}
function emacs-nw {
	if (Get-Command emacs -ErrorAction SilentlyContinue) {
		emacs --no-site-file -nw @args
	} elseif (Get-Command emacs.exe -ErrorAction SilentlyContinue) {
		emacs.exe --no-site-file -nw @args
	} else {
		_ui_err "emacs not found."
	}
	_restore_tty_cursor
}
Set-Alias "en" "emacs-nw" -Force -Option AllScope
Set-Alias "enw" "emacs-nw" -Force -Option AllScope

function emacs-open-nw {
	$target = if ($args) { $args } else { @(".") }
	emacs-nw @target
	_restore_tty_cursor
}
Set-Alias "oen" "emacs-open-nw" -Force -Option AllScope
Set-Alias "oenw" "emacs-open-nw" -Force -Option AllScope
Set-Alias "open-emacs-nw" "emacs-open-nw" -Force -Option AllScope

function Invoke-EmacsEshell {
	$dir = if ($args) { $args[0] } else { "." }
	if (Test-Path $dir) { $dir = (Resolve-Path $dir).Path }
	$safeDir = ($dir.Replace('\', '/') -replace '"', '\"')
	$baseHome = if ($env:HOME) { $env:HOME } else { $env:USERPROFILE }
	$initDir = Join-Path $baseHome ".emacs.d"
	$srvFile = _Ensure-EmacsDaemon
	if ($srvFile -and (Get-Command emacsclientw -ErrorAction SilentlyContinue)) {
		$cliArgs = @("--create-frame", "--no-wait", "--server-file", $srvFile, "--eval", "(progn (cd `"$safeDir/`") (aweshell/new))")
		& emacsclientw @cliArgs
	} elseif (Get-Command runemacs -ErrorAction SilentlyContinue) {
		Start-Process -FilePath "runemacs" -ArgumentList @("--no-site-file", "--init-directory", $initDir, "--eval", "(progn (cd `"$safeDir/`") (aweshell/new))")
	} else {
		_ui_err "emacs not found."
	}
	_restore_tty_cursor
}
Set-Alias "emacs-eshell" "Invoke-EmacsEshell" -Force -Option AllScope
Set-Alias "open-eshell" "Invoke-EmacsEshell" -Force -Option AllScope
Set-Alias "oes" "Invoke-EmacsEshell" -Force -Option AllScope
Set-Alias "esh" "Invoke-EmacsEshell" -Force -Option AllScope

function oe {
	$target = if ($args) { $args } else { @(".") }
	$baseHome = if ($env:HOME) { $env:HOME } else { $env:USERPROFILE }
	$initDir = Join-Path $baseHome ".emacs.d"
	$srvFile = _Ensure-EmacsDaemon
	if ($srvFile -and (Get-Command emacsclientw -ErrorAction SilentlyContinue)) {
		$argList = @("--create-frame", "--no-wait", "--server-file", $srvFile) + $target
		Start-Process -FilePath "emacsclientw" -ArgumentList $argList -WindowStyle Hidden
	} elseif (Get-Command runemacs -ErrorAction SilentlyContinue) {
		Start-Process -FilePath "runemacs" -ArgumentList (@("--no-site-file", "--init-directory", $initDir) + $target)
	} else {
		_ui_err "emacs not found."
	}
	_restore_tty_cursor
}
Set-Alias "emacs-start" "es" -Force -Option AllScope
Set-Alias "emacs-kill" "ek" -Force -Option AllScope
Set-Alias "emacs-restart" "er" -Force -Option AllScope
Set-Alias "emacs-client" "ec" -Force -Option AllScope
Set-Alias "emacs-open" "oe" -Force -Option AllScope

### ================================
### CODE EDITORS & APPS ALIASES
### ================================

function Invoke-OpenVlc {
	$target = if ($args) { $args } else { @() }
	Start-Process -FilePath "vlc" -ArgumentList $target
}
Set-Alias "open-vlc" "Invoke-OpenVlc" -Force -Option AllScope
Set-Alias "ov" "Invoke-OpenVlc" -Force -Option AllScope

function Invoke-OpenMpv {
	if ($args) {
		& mpv @args
	} else {
		& mpv .
	}
}
Set-Alias "open-mpv" "Invoke-OpenMpv" -Force -Option AllScope
Set-Alias "om" "Invoke-OpenMpv" -Force -Option AllScope

function Invoke-OpenWireshark {
	$target = if ($args) { $args } else { @() }
	Start-Process -FilePath "wireshark" -ArgumentList $target
}
Set-Alias "open-wireshark" "Invoke-OpenWireshark" -Force -Option AllScope
Set-Alias "open-shark" "Invoke-OpenWireshark" -Force -Option AllScope
Set-Alias "os" "Invoke-OpenWireshark" -Force -Option AllScope

function Invoke-OpenFirefox {
	$target = if ($args) { $args } else { @() }
	Start-Process -FilePath "firefox" -ArgumentList $target
}
Set-Alias "open-firefox" "Invoke-OpenFirefox" -Force -Option AllScope
Set-Alias "of" "Invoke-OpenFirefox" -Force -Option AllScope

function Invoke-OpenBrowser {
	$candidates = @(
		"google-chrome", "google-chrome-stable", "chrome",
		"brave-browser", "brave",
		"chromium", "chromium-browser",
		"microsoft-edge", "msedge",
		"firefox"
	)
	$browser = $null
	foreach ($b in $candidates) {
		if (Get-Command $b -ErrorAction SilentlyContinue) {
			$browser = $b
			break
		}
	}
	if (-not $browser) {
		$browserPaths = @(
			"${env:ProgramFiles}\Google\Chrome\Application\chrome.exe",
			"${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
			"${env:LOCALAPPDATA}\Google\Chrome\Application\chrome.exe",
			"${env:ProgramFiles}\BraveSoftware\Brave-Browser\Application\brave.exe",
			"${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
			"${env:ProgramFiles}\Mozilla Firefox\firefox.exe"
		)
		foreach ($bp in $browserPaths) {
			if (Test-Path $bp) { $browser = $bp; break }
		}
	}
	if ($browser) {
		$target = if ($args) { $args } else { @() }
		Start-Process -FilePath $browser -ArgumentList $target
	} else {
		_ui_err "Nenhum navegador suportado encontrado."
	}
}
Set-Alias "open-browser" "Invoke-OpenBrowser" -Force -Option AllScope
Set-Alias "open-web" "Invoke-OpenBrowser" -Force -Option AllScope
Set-Alias "ow" "Invoke-OpenBrowser" -Force -Option AllScope

function Invoke-OpenOnlyOffice {
	$candidates = @("onlyoffice-desktopeditors", "desktopeditors")
	$bin = $candidates | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue } | Select-Object -First 1
	if (-not $bin) {
		$ooPath = "${env:ProgramFiles}\ONLYOFFICE\DesktopEditors\DesktopEditors.exe"
		if (Test-Path $ooPath) { $bin = $ooPath }
	}
	if ($bin) {
		$target = if ($args) { $args } else { @() }
		Start-Process -FilePath $bin -ArgumentList $target
	} else {
		_ui_err "OnlyOffice não encontrado."
	}
}
Set-Alias "open-onlyoffice" "Invoke-OpenOnlyOffice" -Force -Option AllScope
Set-Alias "oo" "Invoke-OpenOnlyOffice" -Force -Option AllScope

function Invoke-OpenLibreOffice {
	$candidates = @("libreoffice", "soffice")
	$bin = $candidates | Where-Object { Get-Command $_ -ErrorAction SilentlyContinue } | Select-Object -First 1
	if (-not $bin) {
		$loPath = "${env:ProgramFiles}\LibreOffice\program\soffice.exe"
		if (Test-Path $loPath) { $bin = $loPath }
	}
	if ($bin) {
		$target = if ($args) { $args } else { @() }
		Start-Process -FilePath $bin -ArgumentList $target
	} else {
		_ui_err "LibreOffice não encontrado."
	}
}
Set-Alias "open-libreoffice" "Invoke-OpenLibreOffice" -Force -Option AllScope
Set-Alias "ol" "Invoke-OpenLibreOffice" -Force -Option AllScope

function Invoke-OpenTerminal {
	$target = if ($args) { $args } else { @() }
	if (Get-Command wt.exe -ErrorAction SilentlyContinue) {
		Start-Process -FilePath "wt.exe" -ArgumentList $target
	} elseif (Get-Command alacritty -ErrorAction SilentlyContinue) {
		Start-Process -FilePath "alacritty" -ArgumentList $target
	} else {
		Start-Process -FilePath "pwsh.exe"
	}
}
Set-Alias "open-terminal" "Invoke-OpenTerminal" -Force -Option AllScope
Set-Alias "ot" "Invoke-OpenTerminal" -Force -Option AllScope

function Invoke-OpenThunderbird {
	$bin = if (Get-Command thunderbird -ErrorAction SilentlyContinue) { "thunderbird" }
		elseif (Test-Path "${env:ProgramFiles}\Mozilla Thunderbird\thunderbird.exe") { "${env:ProgramFiles}\Mozilla Thunderbird\thunderbird.exe" }
		else { $null }
	if ($bin) {
		$target = if ($args) { $args } else { @() }
		Start-Process -FilePath $bin -ArgumentList $target
	} else {
		_ui_err "Thunderbird não encontrado."
	}
}
Set-Alias "open-thunderbird" "Invoke-OpenThunderbird" -Force -Option AllScope
Set-Alias "open-mail" "Invoke-OpenThunderbird" -Force -Option AllScope
Set-Alias "omail" "Invoke-OpenThunderbird" -Force -Option AllScope
Set-Alias "oth" "Invoke-OpenThunderbird" -Force -Option AllScope

function Invoke-OpenKate {
	$target = if ($args) { $args } else { "." }
	Start-Process -FilePath "kate" -ArgumentList $target -WindowStyle Hidden
}
Set-Alias "open-kate" "Invoke-OpenKate" -Force -Option AllScope
Set-Alias "ok" "Invoke-OpenKate" -Force -Option AllScope

function Invoke-OpenGeany {
	$target = if ($args) { $args } else { "." }
	Start-Process -FilePath "geany" -ArgumentList $target -WindowStyle Hidden
}
Set-Alias "open-geany" "Invoke-OpenGeany" -Force -Option AllScope
Set-Alias "og" "Invoke-OpenGeany" -Force -Option AllScope

function Invoke-OpenCode {
	$target = if ($args) { $args } else { "." }
	Start-Process -FilePath "code" -ArgumentList $target -WindowStyle Hidden
}
Set-Alias "open-code" "Invoke-OpenCode" -Force -Option AllScope
Set-Alias "oc" "Invoke-OpenCode" -Force -Option AllScope

function Invoke-OpenCodium {
	$target = if ($args) { $args } else { "." }
	Start-Process -FilePath "codium" -ArgumentList $target -WindowStyle Hidden
}
Set-Alias "open-codium" "Invoke-OpenCodium" -Force -Option AllScope
Set-Alias "ocm" "Invoke-OpenCodium" -Force -Option AllScope

function Invoke-OpenZed {
	$target = if ($args) { $args } else { "." }
	Start-Process -FilePath "zed" -ArgumentList $target -WindowStyle Hidden
}
Set-Alias "open-zed" "Invoke-OpenZed" -Force -Option AllScope
Set-Alias "oz" "Invoke-OpenZed" -Force -Option AllScope

function Invoke-OpenAntigravity {
	$target = if ($args) { $args } else { "." }
	Start-Process -FilePath "antigravity-ide" -ArgumentList $target -WindowStyle Hidden
}
Set-Alias "open-antigravity" "Invoke-OpenAntigravity" -Force -Option AllScope
Set-Alias "open-ant" "Invoke-OpenAntigravity" -Force -Option AllScope
Set-Alias "oa" "Invoke-OpenAntigravity" -Force -Option AllScope
Set-Alias "ant" "Invoke-OpenAntigravity" -Force -Option AllScope
Set-Alias "open-emacs" "oe" -Force -Option AllScope

function Invoke-UniversalEditor {
	$target = if ($args) { $args } else { @(".") }
	if (Get-Command nvim -ErrorAction SilentlyContinue) {
		nvim @target
	} elseif (Get-Command hx -ErrorAction SilentlyContinue) {
		hx @target
	} elseif (Get-Command vim -ErrorAction SilentlyContinue) {
		vim @target
	} elseif (Get-Command emacs -ErrorAction SilentlyContinue) {
		emacs --no-site-file -nw @target
	} elseif (Get-Command emacs.exe -ErrorAction SilentlyContinue) {
		emacs.exe --no-site-file -nw @target
	} else {
		notepad.exe @target
	}
}
Set-Alias "editor" "Invoke-UniversalEditor" -Force -Option AllScope
Set-Alias "e" "Invoke-UniversalEditor" -Force -Option AllScope

function Invoke-OpenHelix {
	$target = if ($args) { $args } else { @(".") }
	hx @target
}
Set-Alias "open-helix" "Invoke-OpenHelix" -Force -Option AllScope
Set-Alias "open-hx" "Invoke-OpenHelix" -Force -Option AllScope
Set-Alias "oh" "Invoke-OpenHelix" -Force -Option AllScope
Set-Alias "h" "Invoke-OpenHelix" -Force -Option AllScope

function Invoke-OpenSmart {
	if (-not $args) {
		_ui_warn "Uso: o <arquivo|diretorio|url>"
		return
	}
	foreach ($target in $args) {
		if ($target -match '^https?://') {
			Start-Process $target
			continue
		}
		if (Test-Path $target -PathType Container) {
			explorer.exe $target
			continue
		}
		$ext = [System.IO.Path]::GetExtension($target).ToLower()
		$docExts = @('.pdf', '.epub', '.djvu', '.sqlite', '.sqlite3', '.db', '.org', '.md', '.txt', '.tex', '.el', '.sh', '.py', '.c', '.h', '.rs', '.go', '.js', '.ts', '.json', '.yaml', '.yml', '.toml', '.xml', '.csv', '.log', '.diff', '.patch', '.zip', '.tar', '.gz', '.xz', '.7z')
		if ($docExts -contains $ext) {
			if ((Get-Command emacsclientw -ErrorAction SilentlyContinue) -or (Get-Command runemacs -ErrorAction SilentlyContinue)) {
				oe $target
				continue
			} elseif (Get-Command emacs -ErrorAction SilentlyContinue) {
				emacs -nw $target
				continue
			}
		}
		Start-Process $target
	}
}
Set-Alias "open-smart" "Invoke-OpenSmart" -Force -Option AllScope
Set-Alias "o" "Invoke-OpenSmart" -Force -Option AllScope
Set-Alias "open" "Invoke-OpenSmart" -Force -Option AllScope

function Invoke-TakeDir([string]$dir) {
	if (-not $dir) {
		Write-Error "Uso: take <diretorio>"
		return
	}
	if (-not (Test-Path $dir)) {
		New-Item -ItemType Directory -Path $dir -Force | Out-Null
	}
	Set-Location $dir
}
Set-Alias "take-dir" "Invoke-TakeDir" -Force -Option AllScope
Set-Alias "take" "Invoke-TakeDir" -Force -Option AllScope
Set-Alias "mkcd" "Invoke-TakeDir" -Force -Option AllScope

function Invoke-CdGitRoot {
	$root = git rev-parse --show-toplevel 2>$null
	if ($root) {
		Set-Location $root
	} else {
		_ui_err "Não está dentro de um repositório git."
	}
}
Set-Alias "cd-git-root" "Invoke-CdGitRoot" -Force -Option AllScope
Set-Alias "cdb" "Invoke-CdGitRoot" -Force -Option AllScope

function Invoke-HistSearch([string]$term) {
	if (-not $term) {
		Get-History -Count 30
	} else {
		Get-History | Where-Object { $_.CommandLine -like "*$term*" }
	}
}
Set-Alias "hist" "Invoke-HistSearch" -Force -Option AllScope
Set-Alias "hg" "Invoke-HistSearch" -Force -Option AllScope

### --------------------------------
### ARCHIVE & EXTRACT
### --------------------------------
function Invoke-ExtractArchive { $p = _Resolve-PwshLib 'archive.ps1'; if ($p) { . $p; Invoke-ExtractArchive @args } }
Set-Alias "extract-archive" "Invoke-ExtractArchive" -Force -Option AllScope
Set-Alias "extract" "Invoke-ExtractArchive" -Force -Option AllScope
Set-Alias "x" "Invoke-ExtractArchive" -Force -Option AllScope

function Invoke-MakeArchive { $p = _Resolve-PwshLib 'archive.ps1'; if ($p) { . $p; Invoke-MakeArchive @args } }
Set-Alias "make-archive" "Invoke-MakeArchive" -Force -Option AllScope
Set-Alias "mkar" "Invoke-MakeArchive" -Force -Option AllScope
function mkzip { Invoke-MakeArchive -f zip @args }
function mktar { Invoke-MakeArchive -f tar @args }
function mktgz { Invoke-MakeArchive -f tgz @args }
function mktxz { Invoke-MakeArchive -f txz @args }
function mktbz2 { Invoke-MakeArchive -f tbz2 @args }
function mktzst { Invoke-MakeArchive -f tzst @args }
function mktlz4 { Invoke-MakeArchive -f tlz4 @args }
function mktbr { Invoke-MakeArchive -f tbr @args }
function mktlz { Invoke-MakeArchive -f tlz @args }
function mktlzma { Invoke-MakeArchive -f tlzma @args }
function mktlzo { Invoke-MakeArchive -f tlzo @args }
function mktz { Invoke-MakeArchive -f tZ @args }

function path-front([string]$dir) {
	if ($dir -and (Test-Path $dir)) {
		$parts = $env:PATH -split ';' | Where-Object { $_ -and -not [string]::Equals($_, $dir, [System.StringComparison]::OrdinalIgnoreCase) }
		$env:PATH = (@($dir) + $parts) -join ';'
	}
}
function path-back([string]$dir) {
	if ($dir -and (Test-Path $dir)) {
		$parts = $env:PATH -split ';' | Where-Object { $_ -and -not [string]::Equals($_, $dir, [System.StringComparison]::OrdinalIgnoreCase) }
		$env:PATH = ($parts + @($dir)) -join ';'
	}
}
function path-dedup {
	$parts = $env:PATH -split ';' | Where-Object { $_ -and (Test-Path $_) }
	$unique = @()
	foreach ($p in $parts) {
		if ($unique -notcontains $p) {
			$unique += $p
		}
	}
	$env:PATH = $unique -join ';'
}

function .. { Set-Location .. }
function ... { Set-Location ..\.. }
function .... { Set-Location ..\..\.. }
function ~ { Set-Location $HOME }
function poweroff { shutdown.exe /s /t 0 @args }
function reboot { shutdown.exe /r /t 0 @args }

### ================================
### MODERN RUST TOOLS ALIASES
### ================================

function _Find-PathCommands([string[]]$Names) {
	$remaining = [System.Collections.Generic.HashSet[string]]::new($Names, [System.StringComparer]::OrdinalIgnoreCase)
	$resolved = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	$seenDirs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

	foreach ($rawDir in ($env:PATH -split ';')) {
		if (-not $rawDir) { continue }
		$dir = $rawDir.Trim()
		if ($dir.Length -gt 3) { $dir = $dir.TrimEnd('\', '/') }
		if (-not $dir -or -not $seenDirs.Add($dir)) { continue }
		if (-not [System.IO.Directory]::Exists($dir)) { continue }

		foreach ($cmdName in @($remaining)) {
			$exePath = [System.IO.Path]::Combine($dir, "$cmdName.exe")
			if ([System.IO.File]::Exists($exePath)) {
				$resolved[$cmdName] = $exePath
				$null = $remaining.Remove($cmdName)
				continue
			}
			$cmdPath = [System.IO.Path]::Combine($dir, "$cmdName.cmd")
			if ([System.IO.File]::Exists($cmdPath)) {
				$resolved[$cmdName] = $cmdPath
				$null = $remaining.Remove($cmdName)
				continue
			}
			$batPath = [System.IO.Path]::Combine($dir, "$cmdName.bat")
			if ([System.IO.File]::Exists($batPath)) {
				$resolved[$cmdName] = $batPath
				$null = $remaining.Remove($cmdName)
			}
		}
		if ($remaining.Count -eq 0) { break }
	}
	return $resolved
}

$_toolNames = @('rg', 'eza', 'bat', 'fd', 'dust', 'procs', 'btm', 'delta', 'git-delta', 'zoxide', 'carapace', 'gh', 'winget')
$_toolCacheRoot = if ($env:LOCALAPPDATA) { [System.IO.Path]::Combine($env:LOCALAPPDATA, 'shell') } else { [System.IO.Path]::Combine($HOME, '.cache', 'shell') }
$_toolCacheFile = [System.IO.Path]::Combine($_toolCacheRoot, 'path_tools_cache.txt')
$_sha256 = [System.Security.Cryptography.SHA256]::Create()
$_pathHash = [System.BitConverter]::ToString($_sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes([string]$env:PATH))).Replace('-', '')
$_sha256.Dispose()
$script:ModernToolPaths = $null
if ([System.IO.File]::Exists($_toolCacheFile)) {
	$_lines = [System.IO.File]::ReadAllLines($_toolCacheFile)
	if ($_lines.Count -ge 1 -and $_lines[0] -eq $_pathHash) {
		$_map = @{}
		for ($_i = 1; $_i -lt $_lines.Count; $_i++) {
			$_kv = $_lines[$_i] -split '=', 2
			if ($_kv.Count -eq 2 -and $_kv[0]) { $_map[$_kv[0]] = $_kv[1] }
		}
		$script:ModernToolPaths = $_map
	}
}
if ($null -eq $script:ModernToolPaths) {
	$script:ModernToolPaths = _Find-PathCommands $_toolNames
	try {
		if (-not [System.IO.Directory]::Exists($_toolCacheRoot)) { $null = [System.IO.Directory]::CreateDirectory($_toolCacheRoot) }
		$_out = @($_pathHash) + @($script:ModernToolPaths.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" })
		[System.IO.File]::WriteAllLines($_toolCacheFile, $_out, [System.Text.UTF8Encoding]::new($false))
	} catch {}
}

if ($script:ModernToolPaths.ContainsKey('rg')) {
	function Invoke-RipgrepSmart {
		if (-not [Console]::IsOutputRedirected) { rg --smart-case @args }
		else { rg --smart-case --color=never @args }
	}
	Set-Alias "r" "Invoke-RipgrepSmart" -Force -Option AllScope
	Set-Alias "g" "Invoke-RipgrepSmart" -Force -Option AllScope
} else {
	function Invoke-RipgrepFallback { param([string]$Pattern, [Parameter(ValueFromRemainingArguments=$true)][string[]]$Paths) if ($Paths) { Select-String -Pattern $Pattern -Path $Paths } else { $input | Select-String -Pattern $Pattern } }
	Set-Alias "r" "Invoke-RipgrepFallback" -Force -Option AllScope
	Set-Alias "g" "Invoke-RipgrepFallback" -Force -Option AllScope
}

if ($script:ModernToolPaths.ContainsKey('eza')) {
	function Invoke-EzaHelper {
		param([string[]]$Flags, [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest)
		if (-not [Console]::IsOutputRedirected) {
			eza @Flags --icons=auto --group-directories-first @Rest
		} else {
			eza @Flags --icons=never --color=never --group-directories-first @Rest
		}
	}
	function Invoke-EzaCompact { Invoke-EzaHelper @() @args }
	function Invoke-EzaLong { Invoke-EzaHelper @("-la", "--git") @args }
	function Invoke-EzaAll { Invoke-EzaHelper @("-a") @args }
	function Invoke-EzaTree { Invoke-EzaHelper @("--tree") @args }
	function Invoke-EzaRecurseCompact { Invoke-EzaHelper @("-R") @args }
	function Invoke-EzaRecurseAll { Invoke-EzaHelper @("-aR") @args }
	function Invoke-EzaRecurseLong { Invoke-EzaHelper @("-laR", "--git") @args }
	Set-Alias "l" "Invoke-EzaCompact" -Force -Option AllScope
	Set-Alias "ll" "Invoke-EzaLong" -Force -Option AllScope
	Set-Alias "la" "Invoke-EzaAll" -Force -Option AllScope
	Set-Alias "lt" "Invoke-EzaTree" -Force -Option AllScope
	Set-Alias "lr" "Invoke-EzaRecurseCompact" -Force -Option AllScope
	Set-Alias "lar" "Invoke-EzaRecurseAll" -Force -Option AllScope
	Set-Alias "llr" "Invoke-EzaRecurseLong" -Force -Option AllScope
} else {
	function Invoke-LsCompact { Get-ChildItem @args }
	function Invoke-LsLong { Get-ChildItem -Force @args }
	function Invoke-LsAll { Get-ChildItem -Force @args }
	function Invoke-LsTree { Get-ChildItem -Recurse @args }
	function Invoke-LsRecAll { Get-ChildItem -Force -Recurse @args }
	Set-Alias "l" "Invoke-LsCompact" -Force -Option AllScope
	Set-Alias "ll" "Invoke-LsLong" -Force -Option AllScope
	Set-Alias "la" "Invoke-LsAll" -Force -Option AllScope
	Set-Alias "lt" "Invoke-LsTree" -Force -Option AllScope
	Set-Alias "lr" "Invoke-LsTree" -Force -Option AllScope
	Set-Alias "lar" "Invoke-LsRecAll" -Force -Option AllScope
	Set-Alias "llr" "Invoke-LsRecAll" -Force -Option AllScope
}

if ($script:ModernToolPaths.ContainsKey('bat')) {
	function Invoke-BatPlain {
		if (-not [Console]::IsOutputRedirected) { bat --paging=never @args }
		else { bat --plain --color=never --paging=never @args }
	}
	function Invoke-BatPaged {
		if (-not [Console]::IsOutputRedirected) { bat @args }
		else { bat --plain --color=never --paging=never @args }
	}
	Set-Alias "c" "Invoke-BatPlain" -Force -Option AllScope
	Set-Alias "b" "Invoke-BatPaged" -Force -Option AllScope
} else {
	Set-Alias "c" "Get-Content" -Force -Option AllScope
	Set-Alias "b" "Get-Content" -Force -Option AllScope
}

if ($script:ModernToolPaths.ContainsKey('fd')) {
	function Invoke-FdSmart {
		if (-not [Console]::IsOutputRedirected) { fd @args }
		else { fd --color=never @args }
	}
	function Invoke-FdAllSmart {
		if (-not [Console]::IsOutputRedirected) { fd --hidden --no-ignore @args }
		else { fd --hidden --no-ignore --color=never @args }
	}
	Set-Alias "f" "Invoke-FdSmart" -Force -Option AllScope
	Set-Alias "ff" "Invoke-FdAllSmart" -Force -Option AllScope
} else {
	function Invoke-FdFallback { param([string]$Filter = "*") Get-ChildItem -Recurse -Filter "*$Filter*" -ErrorAction SilentlyContinue }
	function Invoke-FdAllFallback { param([string]$Filter = "*") Get-ChildItem -Force -Recurse -Filter "*$Filter*" -ErrorAction SilentlyContinue }
	Set-Alias "f" "Invoke-FdFallback" -Force -Option AllScope
	Set-Alias "ff" "Invoke-FdAllFallback" -Force -Option AllScope
}

if ($script:ModernToolPaths.ContainsKey('dust')) {
	function Invoke-DustSmart {
		if (-not [Console]::IsOutputRedirected) { dust @args }
		else {
			$prev = $env:NO_COLOR
			$env:NO_COLOR = "1"
			try { dust @args } finally {
				if ($null -eq $prev) { Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue }
				else { $env:NO_COLOR = $prev }
			}
		}
	}
	Set-Alias "d" "Invoke-DustSmart" -Force -Option AllScope
}

if ($script:ModernToolPaths.ContainsKey('procs')) {
	function Invoke-ProcsSmart {
		if (-not [Console]::IsOutputRedirected) { procs @args }
		else {
			$prev = $env:NO_COLOR
			$env:NO_COLOR = "1"
			try { procs --color disable @args } finally {
				if ($null -eq $prev) { Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue }
				else { $env:NO_COLOR = $prev }
			}
		}
	}
	function Invoke-ProcsTreeSmart {
		if (-not [Console]::IsOutputRedirected) { procs --tree @args }
		else {
			$prev = $env:NO_COLOR
			$env:NO_COLOR = "1"
			try { procs --tree --color disable @args } finally {
				if ($null -eq $prev) { Remove-Item Env:NO_COLOR -ErrorAction SilentlyContinue }
				else { $env:NO_COLOR = $prev }
			}
		}
	}
	Set-Alias "p" "Invoke-ProcsSmart" -Force -Option AllScope
	Set-Alias "pst" "Invoke-ProcsTreeSmart" -Force -Option AllScope
}

if ($script:ModernToolPaths.ContainsKey('btm')) {
	Set-Alias "t" "btm" -Force -Option AllScope
}

if (-not $script:ModernToolPaths.ContainsKey('delta') -and $script:ModernToolPaths.ContainsKey('git-delta')) {
	Set-Alias "delta" "git-delta" -Force -Option AllScope
}

if ($script:ModernToolPaths.ContainsKey('zoxide')) {
	$zoxideBin = $script:ModernToolPaths['zoxide']
	$cacheRoot = if ($env:LOCALAPPDATA) { [System.IO.Path]::Combine($env:LOCALAPPDATA, 'shell') } else { [System.IO.Path]::Combine($HOME, '.cache', 'shell') }
	$zoxideCache = [System.IO.Path]::Combine($cacheRoot, 'zoxide_init.ps1')
	$zoxideStamp = "$zoxideCache.stamp"
	$expectedStamp = "{0}|{1}" -f $zoxideBin, [System.IO.File]::GetLastWriteTimeUtc($zoxideBin).Ticks

	$cacheValid = [System.IO.File]::Exists($zoxideCache) -and
		[System.IO.File]::Exists($zoxideStamp) -and
		([System.IO.File]::ReadAllText($zoxideStamp) -eq $expectedStamp)

	if (-not $cacheValid) {
		if (-not [System.IO.Directory]::Exists($cacheRoot)) {
			$null = [System.IO.Directory]::CreateDirectory($cacheRoot)
		}
		$zoxideScript = (& $zoxideBin init powershell | Out-String)
		if ($zoxideScript) {
			$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
			$tmpCache = "$zoxideCache.$PID.tmp"
			$tmpStamp = "$zoxideStamp.$PID.tmp"
			try {
				[System.IO.File]::WriteAllText($tmpCache, $zoxideScript, $utf8NoBom)
				Move-Item -LiteralPath $tmpCache -Destination $zoxideCache -Force -ErrorAction Stop
				[System.IO.File]::WriteAllText($tmpStamp, $expectedStamp, $utf8NoBom)
				Move-Item -LiteralPath $tmpStamp -Destination $zoxideStamp -Force -ErrorAction Stop
			} catch [System.IO.IOException], [System.UnauthorizedAccessException] {
				# Another concurrent pwsh process won the cache update race.
			} finally {
				if ([System.IO.File]::Exists($tmpCache)) { [System.IO.File]::Delete($tmpCache) }
				if ([System.IO.File]::Exists($tmpStamp)) { [System.IO.File]::Delete($tmpStamp) }
			}
		}
	}
	if ([System.IO.File]::Exists($zoxideCache)) {
		. $zoxideCache
	}
} else {
	Set-Alias "z" "Set-Location" -Force -Option AllScope
}

$global:_ShellCoreLoaded = $true

### ================================
### UNIVERSAL RUNTIME & AGY DISPATCH
### ================================

function _Get-ShellRuntimeNormalized {
	param([string]$Mode = $(if ($env:SHELL_RUNTIME) { $env:SHELL_RUNTIME } else { "auto" }))
	switch ($Mode.ToLowerInvariant()) {
		"auto"      { return "native" }
		"native"    { return "native" }
		"compat"    { return "msys2" }
		"container" {
			if (Get-Command "wsl.exe" -CommandType Application -ErrorAction SilentlyContinue) { return "wsl" }
			if (Get-Command "podman" -CommandType Application -ErrorAction SilentlyContinue) { return "podman" }
			if (Get-Command "docker" -CommandType Application -ErrorAction SilentlyContinue) { return "docker" }
			return "wsl"
		}
		"vm" {
			if (Get-Command "wsl.exe" -CommandType Application -ErrorAction SilentlyContinue) { return "wsl" }
			if ($env:HYPERV_HOST_IP) { return "hyperv" }
			return "wsl"
		}
		default { return $null }
	}
}

function agy-native {
	$cmd = Get-Command -Name "agy" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
	if (-not $cmd) { Write-Error "Binário 'agy' não encontrado no PATH."; return 127 }
	& $cmd.Source @args
}

function agy-wsl {
	if (-not (Get-Command "wsl.exe" -CommandType Application -ErrorAction SilentlyContinue)) {
		Write-Error "wsl.exe não encontrado para backend WSL."
		return 1
	}
	& wsl.exe --cd "$PWD" -- agy @args
}

function agy-container {
	runtime-exec -m container -- agy @args
}
Set-Alias "agy-ct" "agy-container" -Force -Option AllScope

function runtime-exec {
	$mode = $null
	$cmdArgs = @($args)
	if ($cmdArgs.Count -gt 0 -and ($cmdArgs[0] -like "-m=*" -or $cmdArgs[0] -like "--mode=*")) {
		$mode = ($cmdArgs[0] -split "=", 2)[1]
		$cmdArgs = if ($cmdArgs.Count -gt 1) { @($cmdArgs[1..($cmdArgs.Count - 1)]) } else { @() }
	} elseif ($cmdArgs.Count -ge 2 -and ($cmdArgs[0] -eq "-m" -or $cmdArgs[0] -eq "--mode")) {
		$mode = $cmdArgs[1]
		$cmdArgs = if ($cmdArgs.Count -gt 2) { @($cmdArgs[2..($cmdArgs.Count - 1)]) } else { @() }
	}
	if ($cmdArgs.Count -gt 0 -and $cmdArgs[0] -eq "--") {
		$cmdArgs = if ($cmdArgs.Count -gt 1) { @($cmdArgs[1..($cmdArgs.Count - 1)]) } else { @() }
	}
	if ($cmdArgs.Count -eq 0) { Write-Error "Uso: runtime-exec [-m <auto|native|compat|container|vm>] <comando> [args...]"; return 1 }
	$effective = if ($mode) { $mode } elseif ($env:SHELL_RUNTIME) { $env:SHELL_RUNTIME } else { "auto" }
	$resolved = _Get-ShellRuntimeNormalized -Mode $effective
	if (-not $resolved) { Write-Error "Modo de runtime inválido '$effective'. Use 'auto', 'native', 'compat', 'container' ou 'vm'."; return 1 }
	$bin = $cmdArgs[0]
	$rest = if ($cmdArgs.Count -gt 1) { @($cmdArgs[1..($cmdArgs.Count - 1)]) } else { @() }
	if ($resolved -eq "wsl") {
		& wsl.exe --cd "$PWD" -- $bin @rest
	} elseif ($resolved -in @("podman", "docker")) {
		$ct = if ($env:RUNTIME_CONTAINER_NAME) { $env:RUNTIME_CONTAINER_NAME } else { "dev" }
		$img = if ($env:RUNTIME_CONTAINER_IMAGE) { $env:RUNTIME_CONTAINER_IMAGE } else { "debian:stable" }
		$running = & $resolved container inspect -f '{{.State.Running}}' $ct 2>$null
		if ($running -eq "true") {
			& $resolved exec -it $ct $bin @rest
		} else {
			& $resolved run --rm -it -v "${PWD}:/work" -w "/work" $img $bin @rest
		}
	} elseif ($resolved -eq "hyperv") {
		if ($env:HYPERV_HOST_IP -and $env:HYPERV_HOST_USER) {
			& ssh "$($env:HYPERV_HOST_USER)@$($env:HYPERV_HOST_IP)" $bin @rest
		} else {
			Write-Error "Backend hyperv sem HYPERV_HOST_IP/HYPERV_HOST_USER configurado."
			return 1
		}
	} elseif ($resolved -eq "msys2") {
		$sh = Get-Msys2Shell
		if ($sh) {
			$escapedArgs = @($bin) + @($rest) | ForEach-Object { "'$($_ -replace "'", "'\''")'" }
			$cmdLine = $escapedArgs -join " "
			& $sh -lc $cmdLine
		} else {
			& $bin @rest
		}
	} else {
		& $bin @rest
	}
}
Set-Alias "rt" "runtime-exec" -Force -Option AllScope

function runtime {
	param([string]$Action = "status")
	$extra = @($args)
	if ($Action -eq "-h" -or $Action -eq "--help" -or $Action -eq "help") {
		Write-Output "Uso: runtime [auto|native|compat|container|vm|status|exec <cmd>...]"
		return
	}
	if ($Action -eq "exec") {
		runtime-exec @extra
		return
	}
	if ($Action -eq "status") {
		$cur = if ($env:SHELL_RUNTIME) { $env:SHELL_RUNTIME } else { "auto" }
		$res = _Get-ShellRuntimeNormalized -Mode $cur
		$tier = switch ($cur.ToLowerInvariant()) { "compat" { "compat" } "container" { "container" } "vm" { "vm" } default { "native" } }
		$agyTarget = if ($res -eq "wsl") { "agy-wsl" } elseif ($res -in @("podman", "docker")) { "runtime-exec -m container agy ($res)" } elseif ($res -eq "hyperv") { "runtime-exec -m vm agy (hyperv)" } else { "agy-native" }
		Write-Output "Runtime configurado: $cur"
		Write-Output "Sistema operacional: windows"
		Write-Output "Modo resolvido:      $tier ($res)"
		Write-Output "Despacho agy():      $agyTarget"
		Write-Output "Cascatas (windows):  auto=native | compat=msys2 | container=wsl>podman>docker | vm=wsl>hyperv"
		Write-Output "Modos válidos:       auto, native, compat, container, vm"
		return
	}
	$norm = _Get-ShellRuntimeNormalized -Mode $Action
	if (-not $norm) {
		Write-Error "Modo de runtime inválido '$Action'. Use 'auto', 'native', 'compat', 'container' ou 'vm'."
		return 1
	}
	$env:SHELL_RUNTIME = $Action.ToLowerInvariant()
	Write-Output "SHELL_RUNTIME alternado para '$($env:SHELL_RUNTIME)' ($norm)"
}

function agy {
	$res = _Get-ShellRuntimeNormalized
	if ($res -eq "wsl") {
		agy-wsl @args
	} elseif ($res -in @("podman", "docker")) {
		runtime-exec -m container -- agy @args
	} elseif ($res -eq "hyperv") {
		runtime-exec -m vm -- agy @args
	} else {
		agy-native @args
	}
}

Set-Alias "a" "agy" -Force -Option AllScope

function agy-continue { agy -c @args }
function agyc { agy -c @args }
function agyr { agy -c @args }
function agy-return { agy -c @args }

function agy-auto { agy --dangerously-skip-permissions @args }
function agy-danger { agy --dangerously-skip-permissions @args }
function agya { agy --dangerously-skip-permissions @args }
function agyd { agy --dangerously-skip-permissions @args }
function aa { agy --dangerously-skip-permissions @args }

function agy-continue-auto { agy -c --dangerously-skip-permissions @args }
function agy-continue-danger { agy -c --dangerously-skip-permissions @args }
function agyca { agy -c --dangerously-skip-permissions @args }
function agycd { agy -c --dangerously-skip-permissions @args }
function agyra { agy -c --dangerously-skip-permissions @args }
function agyrd { agy -c --dangerously-skip-permissions @args }
function agy-return-auto { agy -c --dangerously-skip-permissions @args }
function agy-return-danger { agy -c --dangerously-skip-permissions @args }

### ================================
### HYPERVISOR GUEST ORCHESTRATORS
### ================================

function _Get-VirtEnv {
	if ($env:SHELL_VIRT_ENV_OVERRIDE) { return $env:SHELL_VIRT_ENV_OVERRIDE }
	try {
		$cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
		$mfg = "$($cs.Manufacturer) $($cs.Model)"
		if ($mfg -match 'QEMU|BHYVE|KVM|VMware|VirtualBox|Virtual Machine|Xen|Bochs') {
			return "vm"
		}
	} catch {}
	return "bare-metal"
}

function _Resolve-SetupVmTool([string]$ToolName) {
	$candidates = @(
		$(if ($env:SETUP_DIR) { Join-Path $env:SETUP_DIR "common\vm\$ToolName" }),
		(Join-Path $HOME ".local\share\setup\common\vm\$ToolName"),
		(Join-Path $HOME "Workspace\Environment\Setup\common\vm\$ToolName"),
		(Join-Path $HOME ".config\setup\common\vm\$ToolName")
	)
	if ($MsysHome) {
		$candidates += (Join-Path $MsysHome ".local\share\setup\common\vm\$ToolName")
	}
	return ($candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1)
}

function _Resolve-HyperVScript {
	return (_Resolve-SetupVmTool "backend-qemu.sh")
}

function _Resolve-PosixHypervisor {
	$sh = @(
		"C:\msys64\usr\bin\zsh.exe",
		"C:\msys64\usr\bin\bash.exe",
		"C:\Program Files\Git\bin\bash.exe",
		(Get-Command zsh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
		(Get-Command bash -CommandType Application -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
		(Get-Msys2Shell),
		"C:\msys64\usr\bin\sh.exe",
		(Get-Command sh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)
	) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
	if (-not $sh) { return $null }
	$repoCands = @(
		$env:SHELL_REPO_DIR,
		$(if ($PSScriptRoot) { (Resolve-Path (Join-Path $PSScriptRoot "..\..\..") -ErrorAction SilentlyContinue | Select-Object -ExpandProperty ProviderPath) }),
		(Join-Path $HOME ".local\share\shell")
	)
	if ($MsysHome) { $repoCands += (Join-Path $MsysHome ".local\share\shell") }
	$repo = $repoCands | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ "library\hypervisor.sh")) } | Select-Object -First 1
	if (-not $repo) { return $null }
	return @{ Sh = $sh; Repo = $repo }
}

function _Invoke-PosixHypervisor {
	param(
		[Parameter(Mandatory=$true)][hashtable]$Ctx,
		[Parameter(Mandatory=$true)][string]$EntryFunc,
		[string[]]$ForwardArgs = @()
	)
	$entryScript = Join-Path $Ctx.Repo "library\virtualization\pwsh-entry.sh"
	if (-not (Test-Path -LiteralPath $entryScript)) {
		$shScript = '_repo=$1; _fn=$2; shift 2; SHELL_REPO_DIR=$_repo; export SHELL_REPO_DIR; . $_repo/library/hypervisor.sh; $_fn $@'
		& $Ctx.Sh -c $shScript _ $Ctx.Repo $EntryFunc @ForwardArgs
	} else {
		& $Ctx.Sh $entryScript $Ctx.Repo $EntryFunc @ForwardArgs
	}
	$global:LASTEXITCODE = $LASTEXITCODE
}

function Invoke-GuestVm {
	param(
		[Parameter(Mandatory=$true)][string]$GuestId,
		[Parameter(ValueFromRemainingArguments=$true)][string[]]$Rest
	)
	$hypCtx = _Resolve-PosixHypervisor
	if ($hypCtx) { _Invoke-PosixHypervisor $hypCtx $GuestId $Rest; return }
	$action = if ($Rest -and $Rest.Count -gt 0) { $Rest[0] } else { "" }
	if ($action -in @("-i", "--info")) {
		$cmdInfoLib = _Resolve-PwshLib 'cmd-info.ps1'
		if ($cmdInfoLib) { . $cmdInfoLib; Show-ShellCmdInfo $GuestId }
		return
	}
	if ($action -in @("-h", "--help", "help")) {
		Write-Output "Uso: $GuestId [create|bootstrap|destroy|start|stop|restart|status|console|ip|snapshot|ssh|<cmd...>] (Windows QEMU+WHPX, bare-metal)"
		return
	}
	$virtEnv = _Get-VirtEnv
	if ($virtEnv -ne "bare-metal") {
		_ui_err "Operação '$GuestId' bloqueada: ambiente '$virtEnv' detectado (gerenciamento de VMs exige host bare-metal)."
		$global:LASTEXITCODE = 1
		return
	}
	$vmMap = @{
		"lx" = @{ Name = $(if ($env:LINUX_VM_NAME) { $env:LINUX_VM_NAME } else { "debian" }); User = $(if ($env:LINUX_HOST_USER) { $env:LINUX_HOST_USER } else { "debian" }); Ip = $env:LINUX_HOST_IP; Distros = @("debian", "devuan", "rocky", "alpine", "arch", "artix") }
		"fb" = @{ Name = $(if ($env:FREEBSD_VM_NAME) { $env:FREEBSD_VM_NAME } else { "freebsd" }); User = $(if ($env:FREEBSD_HOST_USER) { $env:FREEBSD_HOST_USER } else { "freebsd" }); Ip = $env:FREEBSD_HOST_IP }
		"ob" = @{ Name = $(if ($env:OPENBSD_VM_NAME) { $env:OPENBSD_VM_NAME } else { "openbsd" }); User = $(if ($env:OPENBSD_HOST_USER) { $env:OPENBSD_HOST_USER } else { "openbsd" }); Ip = $env:OPENBSD_HOST_IP }
		"nb" = @{ Name = $(if ($env:NETBSD_VM_NAME) { $env:NETBSD_VM_NAME } else { "netbsd" }); User = $(if ($env:NETBSD_HOST_USER) { $env:NETBSD_HOST_USER } else { "netbsd" }); Ip = $env:NETBSD_HOST_IP }
		"ix" = @{ Name = $(if ($env:ILLUMOS_VM_NAME) { $env:ILLUMOS_VM_NAME } else { "omnios" }); User = $(if ($env:ILLUMOS_HOST_USER) { $env:ILLUMOS_HOST_USER } else { "omnios" }); Ip = $env:ILLUMOS_HOST_IP }
		"wn" = @{ Name = $(if ($env:WINDOWS_VM_NAME) { $env:WINDOWS_VM_NAME } else { "windows" }); User = $(if ($env:WINDOWS_HOST_USER) { $env:WINDOWS_HOST_USER } else { "Administrator" }); Ip = $env:WINDOWS_HOST_IP }
	}
	if ($GuestId -in @("vms", "cntr", "fbc", "lxc", "ixc")) {
		_Invoke-PosixShellHelper $GuestId $Rest
		return
	}
	$meta = $vmMap[$GuestId]
	if (-not $meta) { _ui_err "Guest desconhecido: $GuestId"; return }
	$extra = if ($Rest -and $Rest.Count -gt 1) { @($Rest[1..($Rest.Count - 1)]) } else { @() }

	if ($action -eq "create" -or $action -eq "init") {
		$vmDir = Split-Path -Path (_Resolve-HyperVScript) -Parent
		$pyExe = (Get-Command python -ErrorAction SilentlyContinue).Source
		if (-not $pyExe) { $pyExe = (Get-Command python3 -ErrorAction SilentlyContinue).Source }
		if (-not $pyExe -or -not $vmDir) { _ui_err "Python 3.11+ ou Setup\common\vm indisponível para $action."; $global:LASTEXITCODE = 1; return }
		$prevPp = $env:PYTHONPATH; $env:PYTHONPATH = $vmDir
		try {
			& $pyExe -B -m _vm.cli create $GuestId --name $meta.Name @extra
			$global:LASTEXITCODE = $LASTEXITCODE
		} finally { $env:PYTHONPATH = $prevPp }
		return
	}
	if ($action -eq "bootstrap") {
		$sh = Get-Msys2Shell
		if (-not $sh) { _ui_err "MSYS2/POSIX shell necessário para $action."; $global:LASTEXITCODE = 1; return }
		$argStr = ($extra | ForEach-Object { "'$($_ -replace "'", "'\''")'" }) -join " "
		$ipVal = if ($meta.Ip) { $meta.Ip } else { "" }
		& $sh -lc "SETUP_DIR='${env:SETUP_DIR}'; [ -z `"`$SETUP_DIR`" ] && SETUP_DIR=`"`$HOME/.local/share/setup`"; sh `"`$SETUP_DIR/common/vm/bootstrap.sh`" '$GuestId' '$($meta.User)' '$ipVal' $argStr"
		return
	}

	$hvScript = _Resolve-HyperVScript
	if (-not $hvScript) { _ui_err "Script Setup\common\vm\backend-qemu.sh não encontrado."; $global:LASTEXITCODE = 1; return }
	$sh = Get-Msys2Shell
	if (-not $sh) { _ui_err "MSYS2/POSIX shell necessário para executar backend-qemu.sh."; $global:LASTEXITCODE = 1; return }
	$hvPosix = $hvScript -replace '\\', '/'
	if ($hvPosix -match '^([A-Za-z]):(.*)$') {
		$hvPosix = "/$($Matches[1].ToLower())$($Matches[2])"
	}
	$resolveVmPort = {
		$pRaw = (& $sh $hvPosix "port" $meta.Name 2>$null | Select-Object -First 1)
		$pStr = if ($null -ne $pRaw) { "$pRaw".Trim() } else { "" }
		if ($pStr -match '^\d+$') { return $pStr }
		$xdgData = if ($env:XDG_DATA_HOME) { $env:XDG_DATA_HOME } else { (Join-Path $HOME ".local\share") }
		foreach ($cfgName in @("vm.conf", "vm.env")) {
			$cfgPath = Join-Path (Join-Path (Join-Path $xdgData "vms") $meta.Name) $cfgName
			if (Test-Path -LiteralPath $cfgPath) {
				$m = Select-String -LiteralPath $cfgPath -Pattern '^(?:ssh_port|VM_SSH_PORT)\s*=\s*"?(\d+)"?' | Select-Object -First 1
				if ($m -and $m.Matches[0].Groups[1].Value) { return $m.Matches[0].Groups[1].Value }
			}
		}
		return "2222"
	}
	$buildSshOpts = {
		param([string]$Port)
		$opts = @(
			"-p", $Port,
			"-o", "ConnectTimeout=5",
			"-o", "StrictHostKeyChecking=no",
			"-o", "UserKnownHostsFile=NUL",
			"-o", "GlobalKnownHostsFile=NUL",
			"-o", "LogLevel=ERROR"
		)
		foreach ($kName in @("id_ed25519", "id_ecdsa", "id_rsa")) {
			$kPath = Join-Path (Join-Path $HOME ".ssh") $kName
			if (Test-Path -LiteralPath $kPath) {
				$opts += @("-i", $kPath, "-o", "IdentitiesOnly=yes")
				break
			}
		}
		return $opts
	}

	switch ($action) {
		{ $_ -in @("--start", "-s", "start", "up") }      { & $sh $hvPosix "start" $meta.Name; $global:LASTEXITCODE = $LASTEXITCODE; return }
		{ $_ -in @("--stop", "--close", "-c", "-k", "stop", "down", "poweroff") } { & $sh $hvPosix "stop" $meta.Name; $global:LASTEXITCODE = $LASTEXITCODE; return }
		{ $_ -in @("--restart", "-r", "restart", "reboot") } { & $sh $hvPosix "restart" $meta.Name; $global:LASTEXITCODE = $LASTEXITCODE; return }
		{ $_ -in @("--status", "--list", "-l", "status", "list", "info") } { & $sh $hvPosix "status" $meta.Name; $global:LASTEXITCODE = $LASTEXITCODE; return }
		{ $_ -in @("--console", "console") }              { & $sh $hvPosix "console" $meta.Name; $global:LASTEXITCODE = $LASTEXITCODE; return }
		{ $_ -in @("destroy", "rm", "delete") }           { & $sh $hvPosix "destroy" $meta.Name @extra; $global:LASTEXITCODE = $LASTEXITCODE; return }
		{ $_ -in @("snapshot", "snap") }                  { & $sh $hvPosix "snapshot" $meta.Name @extra; $global:LASTEXITCODE = $LASTEXITCODE; return }
		"ip"                                              { & $sh $hvPosix "ip" $meta.Name; $global:LASTEXITCODE = $LASTEXITCODE; return }
		"ssh" {
			$null = & $sh $hvPosix "ensure" $meta.Name
			$ipRaw = if ($meta.Ip) { $meta.Ip } else { (& $sh $hvPosix "ip" $meta.Name | Select-Object -First 1) }
			$ip = if ($null -ne $ipRaw) { "$ipRaw".Trim() } else { "" }
			if (-not $ip) { _ui_err "IP não resolvido para $($meta.Name)."; $global:LASTEXITCODE = 1; return }
			$port = & $resolveVmPort
			$sshOpts = & $buildSshOpts $port
			& ssh @sshOpts "$($meta.User)@$ip" @extra
			$global:LASTEXITCODE = $LASTEXITCODE
			return
		}
		"" {
			$null = & $sh $hvPosix "ensure" $meta.Name
			$ipRaw = if ($meta.Ip) { $meta.Ip } else { (& $sh $hvPosix "ip" $meta.Name | Select-Object -First 1) }
			$ip = if ($null -ne $ipRaw) { "$ipRaw".Trim() } else { "" }
			if (-not $ip) { _ui_err "IP não resolvido para $($meta.Name)."; $global:LASTEXITCODE = 1; return }
			$port = & $resolveVmPort
			$sshOpts = & $buildSshOpts $port
			& ssh -t @sshOpts "$($meta.User)@$ip"
			$global:LASTEXITCODE = $LASTEXITCODE
			return
		}
		default {
			$null = & $sh $hvPosix "ensure" $meta.Name
			$ipRaw = if ($meta.Ip) { $meta.Ip } else { (& $sh $hvPosix "ip" $meta.Name | Select-Object -First 1) }
			$ip = if ($null -ne $ipRaw) { "$ipRaw".Trim() } else { "" }
			if (-not $ip) { _ui_err "IP não resolvido para $($meta.Name)."; $global:LASTEXITCODE = 1; return }
			$port = & $resolveVmPort
			$sshOpts = & $buildSshOpts $port
			& ssh @sshOpts "$($meta.User)@$ip" @Rest
			$global:LASTEXITCODE = $LASTEXITCODE
			return
		}
	}
}

function linux { Invoke-GuestVm "lx" @args }
function lx { Invoke-GuestVm "lx" @args }
function freebsd { Invoke-GuestVm "fb" @args }
function fb { Invoke-GuestVm "fb" @args }
function openbsd { Invoke-GuestVm "ob" @args }
function ob { Invoke-GuestVm "ob" @args }
function netbsd { Invoke-GuestVm "nb" @args }
function nb { Invoke-GuestVm "nb" @args }
function illumos { Invoke-GuestVm "ix" @args }
function ix { Invoke-GuestVm "ix" @args }
function windows-vm { Invoke-GuestVm "wn" @args }
function wn { Invoke-GuestVm "wn" @args }
function macos-vm {
	if ($args.Count -gt 0 -and $args[0] -in @("-i", "--info")) {
		$cmdInfoLib = _Resolve-PwshLib 'cmd-info.ps1'
		if ($cmdInfoLib) { . $cmdInfoLib; Show-ShellCmdInfo 'mx' }
		return
	}
	if ($args.Count -gt 0 -and $args[0] -in @("-h", "--help", "help")) {
		Write-Output "Uso: mx [subcomando] [argumentos...] (exclusivo macOS bare-metal via Virtualization.framework)"
		return
	}
	_ui_err "mx (macOS VM) é exclusivo do macOS (Virtualization.framework / IPSW automático; SO atual: 'windows')."
	$global:LASTEXITCODE = 1
}
function mx { macos-vm @args }
function android {
	$hypCtx = _Resolve-PosixHypervisor
	if ($hypCtx) { _Invoke-PosixHypervisor $hypCtx "ad" $args; return }
	if ($args.Count -gt 0 -and $args[0] -in @("-i", "--info")) {
		$cmdInfoLib = _Resolve-PwshLib 'cmd-info.ps1'
		if ($cmdInfoLib) { . $cmdInfoLib; Show-ShellCmdInfo 'ad' }
		return
	}
	if ($args.Count -gt 0 -and $args[0] -in @("-h", "--help", "help")) {
		Write-Output "Uso: ad [create|start|stop|restart|status|console|ip|adb|destroy] [nome] [--engine emulator|x86] [--gui|--cli] [--dry-run] [--force]"
		return
	}
	$tool = _Resolve-SetupVmTool "backend-android.sh"
	if (-not $tool) { _ui_err "Backend Android não encontrado no Setup."; return }
	$sh = Get-Msys2Shell
	if (-not $sh) {
		$sh = @("C:\msys64\usr\bin\sh.exe", (Get-Command sh -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source)) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
	}
	if (-not $sh) { _ui_err "sh (MSYS2) não encontrado para executar backend-android.sh."; return }
	$act = if ($args.Count -gt 0) { $args[0] } else { "status" }
	$rest = if ($args.Count -gt 1) { @($args[1..($args.Count - 1)]) } else { @() }
	$vmName = if ($env:ANDROID_VM_NAME) { $env:ANDROID_VM_NAME } else { "android" }
	if ($rest.Count -gt 0 -and -not $rest[0].StartsWith("-")) {
		$vmName = $rest[0]
		$rest = if ($rest.Count -gt 1) { @($rest[1..($rest.Count - 1)]) } else { @() }
	}
	& $sh $tool $act $vmName @rest
}
function ad { android @args }
function virt {
	$hypCtx = _Resolve-PosixHypervisor
	if ($hypCtx) { _Invoke-PosixHypervisor $hypCtx "virt" $args; return }
	Invoke-GuestVm "wn" @args
}
function _Test-WinAdmin {
	if (-not [string]::IsNullOrEmpty($env:RESTORE_WIN_ADMIN_OVERRIDE)) {
		return ($env:RESTORE_WIN_ADMIN_OVERRIDE -eq "1")
	}
	return ([Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function restore-point {
	param([Parameter(ValueFromRemainingArguments=$true)][string[]]$Rest)
	$sub = if ($Rest -and $Rest.Count -gt 0) { $Rest[0] } else { "list" }
	if ($sub -in @("-h", "--help", "help")) {
		Write-Host @"
Uso: restore-point [comando|slot]
Aliases: rp, checkpoint

Comandos:
  status, list         Lista pontos de restauração existentes (padrão sem argumentos)
  manual / save [nome] Cria checkpoint no slot manual (padrão do 'checkpoint') ou <nome>
  system / agent       Cria checkpoint nos slots automáticos 'system' ou 'agent'
  restore, activate    Restaura um ponto específico (<SequenceNumber>)
  clean                Remove o shadow copy mais antigo (vssadmin)
  backend              Imprime o backend nativo (ntfs-vss)
"@
		return
	}
	if ($sub -in @("-i", "--info")) {
		$cmdInfoLib = _Resolve-PwshLib 'cmd-info.ps1'
		if ($cmdInfoLib) { . $cmdInfoLib; Show-ShellCmdInfo 'rp' }
		return
	}
	switch ($sub) {
		"backend" { Write-Output "ntfs-vss" }
		{ $_ -in @("status", "list") } {
			if (-not (_Test-WinAdmin)) {
				_ui_warn "Listar pontos de restauração [ntfs-vss] requer shell elevado (Administrador)."
				return
			}
			_ui_info "Backend detectado: ntfs-vss"
			Get-ComputerRestorePoint | Format-Table SequenceNumber, CreationTime, Description -AutoSize
		}
		{ $_ -in @("restore", "activate") } {
			if ($Rest.Count -le 1 -or [string]::IsNullOrWhiteSpace($Rest[1])) {
				Write-Warning "Uso: rp restore <SequenceNumber>"
				return
			}
			if (-not (_Test-WinAdmin)) {
				_ui_err "Restaurar ponto [ntfs-vss] requer shell elevado (Administrador)."
				return
			}
			Restore-Computer -RestorePoint $Rest[1]
		}
		"clean" {
			if (-not (_Test-WinAdmin)) {
				_ui_warn "Limpar pontos de restauração [ntfs-vss] requer shell elevado (Administrador)."
				return
			}
			if (Get-Command vssadmin.exe -CommandType Application -ErrorAction SilentlyContinue) {
				& vssadmin.exe delete shadows /for=C: /oldest /quiet | Out-Null
			}
			_ui_ok "Limpeza concluída [ntfs-vss]!"
		}
		default {
			$slot = if ($sub -in @("save", "checkpoint")) {
				if ($Rest.Count -gt 1 -and -not [string]::IsNullOrWhiteSpace($Rest[1])) { $Rest[1] } else { "manual" }
			} else { $sub }
			if ($slot -notmatch '^[a-zA-Z0-9._-]+$' -or $slot.StartsWith('-')) {
				_ui_err "Slot inválido '$slot' (use apenas letras, números, '.', '_' ou '-')."
				return
			}
			if (-not (_Test-WinAdmin)) {
				if ($slot -in @("system", "agent")) {
					_ui_info "Ponto de restauração [ntfs-vss] ignorado (requer shell elevado como Administrador)."
				} else {
					_ui_warn "Ponto de restauração [ntfs-vss] requer shell elevado (Administrador)."
				}
				return
			}
			$ts = Get-Date -Format "yyyyMMdd-HHmmss"
			Checkpoint-Computer -Description "env-auto-$slot-$ts" -RestorePointType MODIFY_SETTINGS
		}
	}
}
Set-Alias -Name rp -Value restore-point -Force -Option AllScope
if (Test-Path Alias:checkpoint) { Remove-Item Alias:checkpoint -Force }
function checkpoint { if ($args.Count -eq 0) { restore-point "manual" } else { restore-point @args } }

$carBin = if ($script:ModernToolPaths.ContainsKey('carapace')) { $script:ModernToolPaths['carapace'] } else { "" }
if ($carBin) {
	$env:CARAPACE_BRIDGES = "zsh,fish,bash,inshellisense"
	$carCacheRoot = if ($env:LOCALAPPDATA) { [System.IO.Path]::Combine($env:LOCALAPPDATA, 'shell') } else { [System.IO.Path]::Combine($HOME, '.cache', 'shell') }
	$carCache = [System.IO.Path]::Combine($carCacheRoot, 'carapace_init.ps1')
	$carStamp = "$carCache.stamp"
	$carExpected = "{0}|{1}" -f $carBin, [System.IO.File]::GetLastWriteTimeUtc($carBin).Ticks
	$carValid = [System.IO.File]::Exists($carCache) -and [System.IO.File]::Exists($carStamp) -and ([System.IO.File]::ReadAllText($carStamp) -eq $carExpected)
	if (-not $carValid) {
		if (-not [System.IO.Directory]::Exists($carCacheRoot)) { $null = [System.IO.Directory]::CreateDirectory($carCacheRoot) }
		$carScript = (& $carBin _carapace powershell | Out-String)
		if ($carScript) {
			$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
			[System.IO.File]::WriteAllText($carCache, $carScript, $utf8NoBom)
			[System.IO.File]::WriteAllText($carStamp, $carExpected, $utf8NoBom)
		}
	}
	if ([System.IO.File]::Exists($carCache)) { . $carCache }
} else {
	$ghBin = if ($script:ModernToolPaths.ContainsKey('gh')) { $script:ModernToolPaths['gh'] } else { "" }
	if ($ghBin) {
		$compCacheDir = Join-Path $(if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { $env:TEMP }) "shell\completions"
		$ghCompFile = Join-Path $compCacheDir "gh.ps1"
		try {
			if (-not [System.IO.File]::Exists($ghCompFile) -or ((Get-Item -LiteralPath $ghCompFile).Length -lt 100)) {
				if (-not [System.IO.Directory]::Exists($compCacheDir)) {
					[System.IO.Directory]::CreateDirectory($compCacheDir) | Out-Null
				}
				$ghScript = (& $ghBin completion -s powershell 2>$null | Out-String)
				if (-not [string]::IsNullOrWhiteSpace($ghScript)) {
					[System.IO.File]::WriteAllText($ghCompFile, $ghScript, [System.Text.UTF8Encoding]::new($false))
				}
			}
			if ([System.IO.File]::Exists($ghCompFile)) {
				. $ghCompFile
			}
		} catch {
		}
	}
	if ($script:ModernToolPaths.ContainsKey('winget')) {
		Register-ArgumentCompleter -Native -CommandName "winget" -ScriptBlock {
			param($wordToComplete, $commandAst, $cursorPosition)
			[Console]::InputEncoding = [Console]::OutputEncoding = $OutputEncoding = [System.Text.UTF8Encoding]::new()
			$Local:word = $wordToComplete.Replace('"', '""')
			$Local:ast = $commandAst.ToString().Replace('"', '""')
			winget complete --word="$Local:word" --commandline "$Local:ast" --position $cursorPosition | ForEach-Object {
				[System.Management.Automation.CompletionResult]::new($_, $_, "ParameterValue", $_)
			}
		}
	}
}
$ushellCompFile = if ($env:SHELL_REPO_DIR) { Join-Path $env:SHELL_REPO_DIR "completions\pwsh\universal-shell.ps1" } else { "" }
if ($ushellCompFile -and [System.IO.File]::Exists($ushellCompFile)) {
	. $ushellCompFile
}

### ================================
### PARIDADE POSIX
### ================================

function agy-export {
	$py = Get-Command "python3" -ErrorAction SilentlyContinue
	if (-not $py) { $py = Get-Command "python" -ErrorAction SilentlyContinue }
	if (-not $py) { Write-Error "python3/python nao encontrado no PATH para executar agy-export."; return 1 }
	$msysHome = Get-Msys2UserHome
	$candidates = @(
		$(if ($env:SHELL_REPO_DIR) { $env:SHELL_REPO_DIR } else { "" }),
		$(if ($msysHome) { Join-Path $msysHome ".local\share\shell" } else { "" }),
		(Join-Path $HOME ".local\share\shell"),
		(Join-Path $HOME ".config\shell")
	) | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ ".scripts\agy-export.py")) }
	$repo = $candidates | Select-Object -First 1
	if (-not $repo) { Write-Error "Script .scripts/agy-export.py nao encontrado no runtime do Shell."; return 1 }
	$script = Join-Path $repo ".scripts\agy-export.py"
	$prevByte = $env:PYTHONDONTWRITEBYTECODE
	$prevUtf8 = $env:PYTHONUTF8
	try {
		$env:PYTHONDONTWRITEBYTECODE = "1"
		$env:PYTHONUTF8 = "1"
		& $py.Source -B $script @args
	} finally {
		$env:PYTHONDONTWRITEBYTECODE = $prevByte
		$env:PYTHONUTF8 = $prevUtf8
	}
}
Set-Alias "agy-exp" "agy-export" -Force -Option AllScope
Set-Alias "agye" "agy-export" -Force -Option AllScope

function net-heal {
	Write-Host "[*] Executando auto-cura de rede Windows (DNS + status de adaptadores)..." -ForegroundColor Cyan
	& ipconfig /flushdns | Out-Null
	Switch-Network status @args
}
Set-Alias "nheal" "net-heal" -Force -Option AllScope
Set-Alias "wifi-heal" "net-heal" -Force -Option AllScope

function vms  { Invoke-GuestVm vms  @args }
function cntr { Invoke-GuestVm cntr @args }
function fbc  { Invoke-GuestVm fbc  @args }
function lxc  { Invoke-GuestVm lxc  @args }
function ixc  { Invoke-GuestVm ixc  @args }

function freebsd-container { Invoke-GuestVm fbc @args }
function linux-container   { Invoke-GuestVm lxc @args }
function illumos-container { Invoke-GuestVm ixc @args }
function container         { Invoke-GuestVm cntr @args }

function _Invoke-PosixShellHelper([string]$CmdName, [string[]]$RestArgs) {
	$shExe = Get-Command "sh" -CommandType Application -ErrorAction SilentlyContinue
	if (-not $shExe -and (Test-Path "C:\msys64\usr\bin\sh.exe")) { $shExe = Get-Item "C:\msys64\usr\bin\sh.exe" }
	if (-not $shExe) { Write-Error "sh nao encontrado no PATH para executar $CmdName."; return 1 }
	$repo = $env:SHELL_REPO_DIR
	if (-not $repo) {
		$mh = Get-Msys2UserHome
		if ($mh) { $repo = Join-Path $mh ".local\share\shell" }
	}
	if (-not $repo -or -not (Test-Path -LiteralPath (Join-Path $repo "shell.sh"))) {
		Write-Error "SHELL_REPO_DIR nao encontrado para executar $CmdName."
		return 1
	}
	$escaped = ($RestArgs | ForEach-Object { "'" + ($_ -replace "'", "'\''") + "'" }) -join " "
	$repoPosix = $repo -replace '\\', '/'
	& $shExe.FullName -c ". '$repoPosix/shell.sh' && $CmdName $escaped"
}

function agy-kvm    { _Invoke-PosixShellHelper "agy-kvm" $args }
function agy-vz     { _Invoke-PosixShellHelper "agy-vz" $args }
function agy-bhyve  { _Invoke-PosixShellHelper "agy-bhyve" $args }
function agy-lx     { _Invoke-PosixShellHelper "agy-lx" $args }
function agy-compat { _Invoke-PosixShellHelper "agy-compat" $args }
function agy-cp     { _Invoke-PosixShellHelper "agy-cp" $args }

function vcs-commit { git commit @args }
function vcs-pull   { git pull @args }
function vcs-push   { git push @args }
function vcs-switch { git switch @args }
function vcs-branch { git branch @args }
function vcs-add    { git add @args }
function vcs-revert { git revert @args }
function vcs-log    { git log --oneline --graph --decorate @args }
Set-Alias "gbr" "vcs-branch" -Force -Option AllScope
Set-Alias "grev" "vcs-revert" -Force -Option AllScope

function hist-search {
	param([Parameter(ValueFromRemainingArguments=$true)][string[]]$Query)
	if (Get-Command Invoke-HistSearch -ErrorAction SilentlyContinue) {
		Invoke-HistSearch @Query
	} else {
		$q = ($Query -join " ")
		if ($q) { Get-History | Where-Object { $_.CommandLine -like "*$q*" } } else { Get-History }
	}
}

function profile-run { _Invoke-PosixShellHelper "profile-run" $args }
Set-Alias "prfl" "profile-run" -Force -Option AllScope
function setup-run   { _Invoke-PosixShellHelper "setup-run" $args }
Set-Alias "stp" "setup-run" -Force -Option AllScope
function vault-run   { _Invoke-PosixShellHelper "vault-run" $args }
if (-not (Get-Command "vault" -ErrorAction SilentlyContinue)) { Set-Alias "vault" "vault-run" -Force -Option AllScope }
if (-not (Get-Command "vlt" -ErrorAction SilentlyContinue))   { Set-Alias "vlt" "vault-run" -Force -Option AllScope }

function Update-PsModules {
	if (Get-Command "Update-PSResource" -ErrorAction SilentlyContinue) {
		Update-PSResource @args
	} elseif (Get-Command "Update-Module" -ErrorAction SilentlyContinue) {
		Update-Module @args
	} else {
		Write-Warning "Nem Update-PSResource nem Update-Module disponivel."
	}
}
Set-Alias "upmod" "Update-PsModules" -Force -Option AllScope
