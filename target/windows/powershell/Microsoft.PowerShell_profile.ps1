<#
# ----------------------------------------------------------------
# Module: PowerShell Visual Appearance Configuration
# ----------------------------------------------------------------
#>

if (-not $global:_ShellCoreLoaded) {
	$scriptDir = if ($PSCommandPath) { [System.IO.Path]::GetDirectoryName($PSCommandPath) } else { "" }
	$allHostsProfile = if ($scriptDir) { [System.IO.Path]::Combine($scriptDir, "profile.ps1") } else { "" }
	if ($allHostsProfile -and [System.IO.File]::Exists($allHostsProfile)) {
		. $allHostsProfile
	}
}

### ================================
### PROMPT THEME
### ================================

$script:winIcon = $null
$script:winName = $null
$script:winNt = $null

function _Initialize-PromptOsMetadata {
	$script:winIcon = ""
	$script:winName = "Windows"
	$script:winNt = ""
	try {
		$regPath = "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion"
		$regMajor = [Microsoft.Win32.Registry]::GetValue($regPath, "CurrentMajorVersionNumber", $null)
		$regMinor = [Microsoft.Win32.Registry]::GetValue($regPath, "CurrentMinorVersionNumber", $null)
		$regCurVer = [Microsoft.Win32.Registry]::GetValue($regPath, "CurrentVersion", $null)
		$regBuild = [Microsoft.Win32.Registry]::GetValue($regPath, "CurrentBuildNumber", $null)
		if (-not $regBuild) {
			$regBuild = [Microsoft.Win32.Registry]::GetValue($regPath, "CurrentBuild", $null)
		}
		$displayVersion = [Microsoft.Win32.Registry]::GetValue($regPath, "DisplayVersion", $null)
		if (-not $displayVersion) {
			$displayVersion = [Microsoft.Win32.Registry]::GetValue($regPath, "ReleaseId", $null)
		}
		$productName = [Microsoft.Win32.Registry]::GetValue($regPath, "ProductName", $null)

		$osVer = [System.Environment]::OSVersion.Version
		$major = 0
		$minor = 0
		if ($null -ne $regMajor) {
			$major = [int]$regMajor
			$minor = if ($null -ne $regMinor) { [int]$regMinor } else { 0 }
		} elseif ($regCurVer -and "$regCurVer" -match '^(\d+)\.(\d+)') {
			$major = [int]$matches[1]
			$minor = [int]$matches[2]
		} elseif ($osVer.Major -gt 0) {
			$major = [int]$osVer.Major
			$minor = [int]$osVer.Minor
		}
		$build = if ($regBuild -and "$regBuild" -match '^\d+$') { [int]$regBuild } elseif ($osVer.Build -gt 0) { [int]$osVer.Build } else { 0 }

		if ($major -gt 0 -and $build -gt 0) {
			$script:winNt = "NT $major.$minor.$build"
		} elseif ($major -gt 0) {
			$script:winNt = "NT $major.$minor"
		}

		$winVer = ""
		if ($productName -and "$productName" -match 'Windows Server\s+(\S+)') {
			$winVer = "Server $($matches[1])"
		} elseif ($productName -and "$productName" -match 'Windows\s+(\d+)') {
			$winVer = $matches[1]
		}
		if ($major -eq 10 -and $build -ge 22000) {
			if (-not ($winVer -match '^(Server|1[1-9]|[2-9]\d)')) {
				$winVer = "11"
			}
		} elseif (-not $winVer -and $major -eq 10 -and $build -ge 10240) {
			$winVer = "10"
		}

		if ($winVer) {
			$script:winName = if ($displayVersion) { "$winVer $displayVersion" } else { "$winVer" }
		} elseif ($script:winNt) {
			$script:winName = $script:winNt
		} else {
			$script:winName = "Windows"
		}

		if ($major -gt 10 -or ($major -eq 10 -and $build -ge 22000) -or $major -eq 0) {
			$script:winIcon = ""
		} else {
			$script:winIcon = ""
		}
	} catch { }
}

function prompt {
	if (-not $script:winName) {
		_Initialize-PromptOsMetadata
	}

	$esc = [char]27
	$reset = "$esc[0m"
	$gray = "$esc[90m"
	$blue = "$esc[94m"
	$green = "$esc[92m"
	$yellow = "$esc[93m"
	$magenta = "$esc[95m"
	$cyan = "$esc[96m"
	$red = "$esc[91m"

	$osIcon = $script:winIcon
	$osName = $script:winName
	$shellName = if ($IsCoreCLR) { "pwsh" } else { "powershell" }

	$time = (Get-Date).ToString("HH:mm:ss")
	$date = (Get-Date).ToString("dd/MM/yy")
	$loc = (Get-Location).Path
	$pwd = Split-Path -Leaf $loc
	if ($loc -eq $HOME -or $loc -eq $env:USERPROFILE) { $pwd = "~" }
	$user = $env:USERNAME

	$gitInfo = ""
	try {
		$b = (git symbolic-ref --short HEAD 2>$null)
		if ($b) {
			$dirty = ""
			$status = (git status --porcelain=v1 -uno --ignore-submodules=dirty 2>$null)
			if ($status) { $dirty = "$yellow*" }
			$gitInfo = " $gray$red󰊢 $magenta$b$dirty$gray"
		}
	} catch { }

	$isUserAdmin = if ($null -ne $global:IsAdmin) {
		$global:IsAdmin
	} elseif (Test-Path Function:\Test-IsAdmin) {
		Test-IsAdmin
	} else {
		$false
	}
	$userColor = if ($isUserAdmin) { $red } else { $green }
	$ntSegment = if ($script:winNt) { " $blue󰣆 $magenta$($script:winNt)" } else { "" }
	$l1 = "$gray$blue$osIcon $magenta$osName$ntSegment $blue $magenta$shellName$gray"
	$l2 = "$gray┌──$blue $green$time$gray─$blue $green$date$gray─$yellow $cyan$pwd$gray─ $blue $userColor$user$gray$gitInfo"
	$l3 = "$gray└─$blue$reset "

	return "`n$l1`n$l2`n$l3"
}

### ================================
### INTERACTIVE HOST & MODULES
### ================================

function _Test-ModuleInPath([string]$ModuleName) {
	foreach ($moduleDir in ($env:PSModulePath -split ';')) {
		if ($moduleDir -and [System.IO.Directory]::Exists([System.IO.Path]::Combine($moduleDir, $ModuleName))) {
			return $true
		}
	}
	return $false
}

if ($Host.Name -eq 'ConsoleHost' -and -not [Console]::IsOutputRedirected) {
	try {
		if (_Test-ModuleInPath 'Terminal-Icons') {
			Import-Module Terminal-Icons -ErrorAction Stop
		}
	} catch {
		Write-Verbose ""
	}
	try {
		if (_Test-ModuleInPath 'PSReadLine') {
			Set-PSReadLineOption -PredictionSource History -ErrorAction Stop
			Set-PSReadLineOption -PredictionViewStyle InlineView -ErrorAction Stop
			Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete -ErrorAction Stop
		}
	} catch {
		Write-Verbose ""
	}
}

### ================================
### CHOCOLATEY INTEGRATION
### ================================

if ($env:ChocolateyInstall) {
	$script:chocoProfilePath = [System.IO.Path]::Combine($env:ChocolateyInstall, 'helpers', 'chocolateyProfile.psm1')
	if ([System.IO.File]::Exists($script:chocoProfilePath)) {
		function Update-SessionEnvironment {
			Remove-Item Function:\Update-SessionEnvironment -Force -ErrorAction SilentlyContinue
			Remove-Item Alias:\refreshenv -Force -ErrorAction SilentlyContinue
			Import-Module $script:chocoProfilePath -Global -ErrorAction SilentlyContinue
			if (Get-Command Update-SessionEnvironment -CommandType Cmdlet -ErrorAction SilentlyContinue) {
				Update-SessionEnvironment @args
			}
		}
		Set-Alias -Name 'refreshenv' -Value 'Update-SessionEnvironment' -Force
	}
}
