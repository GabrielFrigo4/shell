# ----------------------------------------------------------------
# Module: PowerShell Archive & Extract Wrapper (Standalone/Lazy)
# ----------------------------------------------------------------
if (-not (Get-Command _ui_err -ErrorAction SilentlyContinue)) {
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
			$line = "${esc}[${Ansi}${GlyphPrefix}${esc}[0m $Msg"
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
	function _ui_warn([string]$msg) { _ui_emit "1;33m" ("  " + [char]0xF071) "  WARN" $msg $true }
	function _ui_err([string]$msg)  { _ui_emit "1;31m" ("  " + [char]0x2718) "  FAIL" $msg $true }
	function _ui_info([string]$msg) { _ui_emit "1;35m" ("  " + [char]0xF05A) "  INFO" $msg $false }
}

function _Mkar-Fail([string]$message) {
	_ui_err $message
	$global:LASTEXITCODE = 1
}

function _Mkar-FormatExtension([string]$format) {
	switch -CaseSensitive ($format) {
		"zip" { return ".zip" }
		"tar" { return ".tar" }
		"tgz" { return ".tar.gz" }
		"txz" { return ".tar.xz" }
		"tbz2" { return ".tar.bz2" }
		"tzst" { return ".tar.zst" }
		"tlz4" { return ".tar.lz4" }
		"tbr" { return ".tar.br" }
		"tlz" { return ".tar.lz" }
		"tlzma" { return ".tar.lzma" }
		"tlzo" { return ".tar.lzo" }
		"tZ" { return ".tar.Z" }
		default { return $null }
	}
}

function _Mkar-ResolvePyDir {
	$userHome = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
	$repoFromScript = $null
	if ($PSScriptRoot) {
		$resolved = Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..\..\..\..") -ErrorAction SilentlyContinue
		if ($resolved) { $repoFromScript = $resolved.ProviderPath }
	}
	$candidates = @(
		$(if ($env:SHELL_REPO_DIR) { Join-Path $env:SHELL_REPO_DIR "library\functions" }),
		$(if ($repoFromScript) { Join-Path $repoFromScript "library\functions" }),
		$(if ($env:XDG_DATA_HOME) { Join-Path $env:XDG_DATA_HOME "shell\library\functions" }),
		$(if ($userHome) { Join-Path $userHome ".local\share\shell\library\functions" }),
		$(if ($userHome) { Join-Path $userHome ".config\shell\library\functions" }),
		$(if ($userHome) { Join-Path $userHome ".shell\library\functions" }),
		'C:\Program Files\Shell\library\functions'
	)
	foreach ($cand in $candidates) {
		if ($cand -and [System.IO.Directory]::Exists((Join-Path $cand "_archive"))) {
			return $cand
		}
	}
	return $null
}

function _Mkar-TestPython([string]$exe, [string[]]$prefix) {
	try {
		$saved = $ErrorActionPreference
		$ErrorActionPreference = "Continue"
		try {
			& $exe @prefix -B -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" > $null 2>&1
			return ($LASTEXITCODE -eq 0)
		} finally {
			$ErrorActionPreference = $saved
		}
	} catch {
		return $false
	}
}

function _Mkar-GetPythonVersion([string]$exe, [string[]]$prefix) {
	try {
		$saved = $ErrorActionPreference
		$ErrorActionPreference = "Continue"
		try {
			$out = & $exe @prefix -B -c "import sys; print('.'.join(map(str, sys.version_info[:3])))" 2>$null
			if ($LASTEXITCODE -eq 0 -and $out) {
				return ([string]($out | Select-Object -First 1)).Trim()
			}
		} finally {
			$ErrorActionPreference = $saved
		}
	} catch {
	}
	return $null
}

function _Mkar-FindPython {
	$foundVer = $null
	$specs = @(
		@{ Name = "python3"; Prefix = @() },
		@{ Name = "python"; Prefix = @() },
		@{ Name = "py"; Prefix = @("-3") }
	)
	foreach ($spec in $specs) {
		$cmds = @(Get-Command -Name $spec.Name -CommandType Application -All -ErrorAction SilentlyContinue)
		foreach ($cmd in $cmds) {
			if (-not $cmd.Source) { continue }
			if (_Mkar-TestPython $cmd.Source $spec.Prefix) {
				return @{ Exe = $cmd.Source; Prefix = $spec.Prefix; Found = $null }
			}
			if (-not $foundVer) {
				$foundVer = _Mkar-GetPythonVersion $cmd.Source $spec.Prefix
			}
		}
	}
	if ($IsMacOS) {
		foreach ($brewPy in @("/opt/homebrew/bin/python3", "/opt/homebrew/opt/python/libexec/bin/python3", "/usr/local/bin/python3", "/usr/local/opt/python/libexec/bin/python3")) {
			if ([System.IO.File]::Exists($brewPy) -and (_Mkar-TestPython $brewPy @())) {
				return @{ Exe = $brewPy; Prefix = @(); Found = $null }
			}
		}
	}
	return @{ Exe = $null; Prefix = @(); Found = $foundVer }
}

function _Mkar-WantsInfo([string]$mode, [object[]]$rawArgs) {
	$makeValueFlags = @("-f", "--format", "-o", "--output", "-p", "--profile", "-S", "--max-size", "-B", "--max-total", "-x", "--exclude", "-I", "--include", "--only")
	$i = 0
	while ($i -lt $rawArgs.Count) {
		$tok = [string]$rawArgs[$i]
		if ($tok -eq "--" -or $tok -eq "-h" -or $tok -eq "--help") { return $false }
		if ($tok -eq "-i" -or $tok -eq "--info") { return $true }
		if ($mode -eq "make" -and ($makeValueFlags -contains $tok)) {
			$i += 2
			continue
		}
		if ($mode -eq "extract" -and ($tok -eq "-C" -or $tok -eq "--directory")) {
			$i += 2
			continue
		}
		$i += 1
	}
	return $false
}

function _Mkar-ShowInfo([string]$cmdName) {
	if (-not (Get-Command Show-ShellCmdInfo -ErrorAction SilentlyContinue)) {
		$ci = $null
		if (Get-Command _Resolve-PwshLib -ErrorAction SilentlyContinue) {
			$ci = _Resolve-PwshLib "cmd-info.ps1"
		} elseif ($PSScriptRoot) {
			$ci = Join-Path $PSScriptRoot "cmd-info.ps1"
		}
		if ($ci -and [System.IO.File]::Exists($ci)) { . $ci }
	}
	if (Get-Command Show-ShellCmdInfo -ErrorAction SilentlyContinue) {
		Show-ShellCmdInfo $cmdName
		$global:LASTEXITCODE = 0
		return
	}
	_Mkar-Fail "Módulo cmd-info.ps1 não encontrado."
}

function _Mkar-Invoke([string]$sub, [string]$cmdName, [object[]]$rawArgs = @()) {
	if (_Mkar-WantsInfo $sub $rawArgs) {
		_Mkar-ShowInfo $cmdName
		return
	}
	$pyDir = _Mkar-ResolvePyDir
	if (-not $pyDir) {
		_Mkar-Fail "Módulo interno '_archive' não encontrado em library/functions."
		return
	}
	$py = _Mkar-FindPython
	if (-not $py.Exe) {
		if ($py.Found) {
			_Mkar-Fail "python3 >= 3.11 requerido; encontrado $($py.Found)."
		} else {
			_Mkar-Fail "python3 >= 3.11 não encontrado no PATH."
		}
		return
	}
	$pyArgs = [System.Collections.Generic.List[string]]::new()
	foreach ($p in $py.Prefix) { $pyArgs.Add([string]$p) }
	$pyArgs.Add("-B")
	$pyArgs.Add("-m")
	$pyArgs.Add("_archive.cli")
	$pyArgs.Add($sub)
	$pyArgs.Add("--")
	foreach ($item in $rawArgs) { $pyArgs.Add([string]$item) }

	$oldPyPath = $env:PYTHONPATH
	$oldNoByte = $env:PYTHONDONTWRITEBYTECODE
	$oldUtf8 = $env:PYTHONUTF8
	$oldIoEnc = $env:PYTHONIOENCODING
	$oldLazy = $env:PYTHON_LAZY_IMPORTS
	try {
		$env:PYTHONPATH = $pyDir
		$env:PYTHONDONTWRITEBYTECODE = "1"
		$env:PYTHONUTF8 = "1"
		$env:PYTHONIOENCODING = "utf-8"
		$env:PYTHON_LAZY_IMPORTS = "all"
		& $py.Exe @pyArgs
		$global:LASTEXITCODE = $LASTEXITCODE
	} finally {
		$env:PYTHONPATH = $oldPyPath
		$env:PYTHONDONTWRITEBYTECODE = $oldNoByte
		$env:PYTHONUTF8 = $oldUtf8
		$env:PYTHONIOENCODING = $oldIoEnc
		$env:PYTHON_LAZY_IMPORTS = $oldLazy
	}
}

function Invoke-MakeArchive {
	_Mkar-Invoke "make" "make-archive" $args
}

function Invoke-ExtractArchive {
	_Mkar-Invoke "extract" "extract-archive" $args
}
