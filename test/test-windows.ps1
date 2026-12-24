$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).ProviderPath
$env:SHELL_REPO_DIR = $repoRoot

$profilePath = Join-Path $repoRoot "target\windows\powershell\profile.ps1"
$msProfilePath = Join-Path $repoRoot "target\windows\powershell\Microsoft.PowerShell_profile.ps1"
$archiveLibPath = Join-Path $repoRoot "target\windows\powershell\lib\archive.ps1"

foreach ($f in @($profilePath, $msProfilePath, $archiveLibPath)) {
	$tokens = $null
	$parseErrors = $null
	[System.Management.Automation.Language.Parser]::ParseFile($f, [ref]$tokens, [ref]$parseErrors) | Out-Null
	if ($parseErrors -and $parseErrors.Count -gt 0) {
		$parseErrors | ForEach-Object { [Console]::Error.WriteLine($_.Message) }
		exit 1
	}
}

. $profilePath
. $msProfilePath

function Assert-True([bool]$Cond, [string]$Msg) {
	if (-not $Cond) {
		throw "PowerShell assertion failed: $Msg"
	}
}

foreach ($selfAlias in @("update-npm", "update-tools", "update-packages", "update-environment")) {
	Assert-True (-not (Get-Alias -Name $selfAlias -ErrorAction SilentlyContinue)) "self-referencing alias '$selfAlias' must not exist"
}
foreach ($cmdName in @("Update-Tools", "Update-Npm", "Update-Packages", "Update-Environment", "uptls")) {
	& $cmdName -Help | Out-Null
}

$oldRpAdmin = $env:RESTORE_WIN_ADMIN_OVERRIDE
try {
	$env:RESTORE_WIN_ADMIN_OVERRIDE = "0"
	Assert-True ((restore-point backend) -eq "ntfs-vss") "restore-point backend must return ntfs-vss"
	restore-point -h | Out-Null
	restore-point system | Out-Null
	restore-point status | Out-Null
	restore-point clean | Out-Null
	restore-point --bad | Out-Null
	checkpoint | Out-Null
} finally {
	$env:RESTORE_WIN_ADMIN_OVERRIDE = $oldRpAdmin
}

ad --help | Out-Null
ad --info | Out-Null
upnpm --dry-run | Out-Null
uptls --dry-run | Out-Null
upall --dry-run | Out-Null
upsys --help | Out-Null
upall --info | Out-Null
Assert-True (((ob --help) -join "`n") -match 'Orquestrador multiplataforma') "ob --help must use unified hypervisor help"
Assert-True (((ob --info) -join "`n") -match 'OpenBSD') "ob --info must return OpenBSD info"
Assert-True (((virt --info) -join "`n") -match 'Native Host Virtual Machine|Windows') "virt --info must return host VM info"

$tmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("shell_ps_test_" + [System.Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tmpRoot -Force | Out-Null

try {
	$msysDirect = Join-Path $tmpRoot "msys_direct"
	New-Item -ItemType Directory -Path (Join-Path $msysDirect ".local") -Force | Out-Null
	$oldMsys2Home = $env:MSYS2_HOME
	$oldMsysUser = $env:MSYS2_USER
	try {
		$env:MSYS2_HOME = $msysDirect
		Assert-True ((Get-Msys2UserHome) -eq $msysDirect) "MSYS2_HOME with .local should resolve directly"

		$msysParent = Join-Path $tmpRoot "msys_parent"
		$msysSubUser = Join-Path $msysParent "testuser"
		New-Item -ItemType Directory -Path $msysSubUser -Force | Out-Null
		$env:MSYS2_HOME = $msysParent
		$env:MSYS2_USER = "testuser"
		Assert-True ((Get-Msys2UserHome) -eq $msysSubUser) "MSYS2_HOME parent dir should resolve user subdir"
	} finally {
		$env:MSYS2_HOME = $oldMsys2Home
		$env:MSYS2_USER = $oldMsysUser
	}

	$oldStyle = $env:PROMPT_STYLE
	try {
		foreach ($st in @("multi", "multi-mini", "single", "single-mini")) {
			$env:PROMPT_STYLE = $st
			$p = prompt
			Assert-True (-not [string]::IsNullOrWhiteSpace($p)) "prompt for style $st must not be empty"
		}
		Push-Location "C:\"
		try {
			$env:PROMPT_STYLE = "single-mini"
			$rootPrompt = prompt
			Assert-True ($rootPrompt -match 'C:\\') "drive root C:\ must not collapse to empty basename"
		} finally {
			Pop-Location
		}
	} finally {
		$env:PROMPT_STYLE = $oldStyle
	}

	$gitRepo = Join-Path $tmpRoot "git_detached"
	New-Item -ItemType Directory -Path $gitRepo -Force | Out-Null
	git -C $gitRepo init -q
	git -C $gitRepo config user.name "Test"
	git -C $gitRepo config user.email "test@example.com"
	Set-Content -Path (Join-Path $gitRepo "a.txt") -Value "hi" -Encoding UTF8
	git -C $gitRepo add a.txt
	git -C $gitRepo commit -q -m "init"
	git -C $gitRepo checkout -q --detach HEAD
	Push-Location $gitRepo
	try {
		$detachedPrompt = prompt
		Assert-True ($detachedPrompt -match 'HEAD@') "detached HEAD must render HEAD@<sha> in prompt"
	} finally {
		Pop-Location
	}

	$plain = Join-Path $tmpRoot "plain_proj"
	New-Item -ItemType Directory -Path (Join-Path $plain "src"), (Join-Path $plain "node_modules/pkg"), (Join-Path $plain "pasta com espaco") -Force | Out-Null
	Set-Content -Path (Join-Path $plain "src\main.ps1") -Value "Write-Output ok" -Encoding UTF8
	Set-Content -Path (Join-Path $plain "pasta com espaco\acao.txt") -Value "acao" -Encoding UTF8
	Set-Content -Path (Join-Path $plain "node_modules\pkg\index.js") -Value "junk" -Encoding UTF8

	$zipOut = Join-Path $plain "self.zip"
	mkzip -q -o $zipOut $plain
	Assert-True ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $zipOut)) "mkzip must succeed"

	$extDir = Join-Path $tmpRoot "out_zip"
	extract -q -C $extDir $zipOut
	Assert-True ($LASTEXITCODE -eq 0) "extract must succeed"
	Assert-True (Test-Path -LiteralPath (Join-Path $extDir "plain_proj\pasta com espaco\acao.txt")) "extracted spaced file must exist"
	Assert-True (-not (Test-Path -LiteralPath (Join-Path $extDir "plain_proj\node_modules"))) "node_modules must be excluded"

	Set-Content -Path (Join-Path $gitRepo ".gitignore") -Value "ignored.tmp" -Encoding UTF8
	Set-Content -Path (Join-Path $gitRepo "ignored.tmp") -Value "skip" -Encoding UTF8
	$gitZipOut = Join-Path $tmpRoot "git_repo.zip"
	mkzip -q -o $gitZipOut $gitRepo
	Assert-True ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $gitZipOut)) "mkzip inside git repo must succeed without scalar unwrapping error"
	$gitExtDir = Join-Path $tmpRoot "out_git_zip"
	extract -q -C $gitExtDir $gitZipOut
	Assert-True ($LASTEXITCODE -eq 0) "extract git zip must succeed"
	Assert-True (Test-Path -LiteralPath (Join-Path $gitExtDir "git_detached\a.txt")) "tracked git file must be archived"
	Assert-True (-not (Test-Path -LiteralPath (Join-Path $gitExtDir "git_detached\ignored.tmp"))) "gitignored file must be excluded"
	$gitTarOut = Join-Path $tmpRoot "git_repo.tar"
	mktar -q -o $gitTarOut $gitRepo
	Assert-True ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $gitTarOut)) "mktar inside git repo must succeed"

	$vaultMock = Join-Path $tmpRoot "vault_mock"
	New-Item -ItemType Directory -Path $vaultMock -Force | Out-Null
	Set-Content -Path (Join-Path $vaultMock "secrets.env") -Value "export VAULT_TEST_TOKEN='ok-token'`nPERSONAL_SERVER_IP=192.0.2.10`nVENTURE_SERVER_IP=192.0.2.20`nVAULT_REF=`${VAULT_DIR}/keys" -Encoding UTF8
	Set-Content -Path (Join-Path $vaultMock "template.env") -Value "VAULT_TEMPLATE_LEAK=bad" -Encoding UTF8
	$vaultScript = @'
$script:VaultScriptWasLoaded = $true
$env:VAULT_LAZY_LOADED = "1"
function global:vault-status { "status-ok" }
function global:vault-keys { "keys-ok" }
function global:vault-lock { "lock-ok" }
function global:vault-unlock { "unlock-ok" }
function global:vault-perms { "perms-ok" }
function global:vault-ssh-config { "ssh-config-ok" }
function global:vault-audit { "audit-ok" }
function global:vault-backup { "backup-ok" }
'@
	Set-Content -Path (Join-Path $vaultMock "vault.ps1") -Value $vaultScript -Encoding UTF8

	$vaultProbe = Join-Path $tmpRoot "vault_probe.ps1"
	$probeScript = @"
`$ErrorActionPreference = 'Stop'
`$env:VAULT_DIR = '$($vaultMock.Replace("'", "''"))'
Remove-Item Env:VAULT_TEST_TOKEN, Env:PERSONAL_SERVER_IP, Env:VENTURE_SERVER_IP, Env:VAULT_TEMPLATE_LEAK, Env:VAULT_LAZY_LOADED, Env:VAULT_REF -ErrorAction SilentlyContinue
. '$($profilePath.Replace("'", "''"))'
if (`$env:VAULT_TEST_TOKEN -ne 'ok-token') { throw 'VAULT_TEST_TOKEN not eager-loaded' }
if (`$env:PERSONAL_SERVER_IP -ne '192.0.2.10') { throw 'PERSONAL_SERVER_IP not eager-loaded' }
if (`$env:VENTURE_SERVER_IP -ne '192.0.2.20') { throw 'VENTURE_SERVER_IP not eager-loaded' }
if (`$env:VAULT_REF -ne ('{0}/keys' -f `$env:VAULT_DIR)) { throw 'VAULT_DIR expansion failed' }
if (`$env:VAULT_TEMPLATE_LEAK) { throw 'template.env must be skipped' }
if (`$env:VAULT_LAZY_LOADED) { throw 'vault.ps1 must stay lazy-loaded at startup' }
if ((vault-status) -ne 'status-ok') { throw 'vault-status lazy-load failed' }
if (`$env:VAULT_LAZY_LOADED -ne '1') { throw 'vault.ps1 must load on first vault-* call' }
foreach (`$pair in @(
	@('vault-keys', 'keys-ok'),
	@('vault-lock', 'lock-ok'),
	@('vault-unlock', 'unlock-ok'),
	@('vault-perms', 'perms-ok'),
	@('vault-ssh-config', 'ssh-config-ok'),
	@('vault-audit', 'audit-ok'),
	@('vault-backup', 'backup-ok')
)) {
	if ((& `$pair[0]) -ne `$pair[1]) { throw ("{0} dispatch failed" -f `$pair[0]) }
}
if ((vault status) -ne 'status-ok') { throw 'vault status failed' }
if ((vault perms) -ne 'perms-ok') { throw 'vault perms failed' }
if ((vault ssh-config) -ne 'ssh-config-ok') { throw 'vault ssh-config failed' }
if ((vault audit) -ne 'audit-ok') { throw 'vault audit failed' }
if ((vault backup) -ne 'backup-ok') { throw 'vault backup failed' }
vault-age-keygen
vault-age-encrypt
vault-age-decrypt
function global:ssh { `$args -join ' ' }
Remove-Item Env:PERSONAL_SERVER_IP, Env:VENTURE_SERVER_IP -ErrorAction SilentlyContinue
`$script:_VaultLoaded = `$false
Set-Content -Path (Join-Path `$env:VAULT_DIR 'vault.ps1') -Value ('`$env:PERSONAL_SERVER_IP = "192.0.2.30"; `$env:VENTURE_SERVER_IP = "192.0.2.40"') -Encoding UTF8
if ((personal-server) -notmatch '192\.0\.2\.30') { throw 'personal-server must call _Ensure-VaultLoaded' }
`$script:_VaultLoaded = `$false
if ((venture-server) -notmatch '192\.0\.2\.40') { throw 'venture-server must call _Ensure-VaultLoaded' }
"@
	Set-Content -Path $vaultProbe -Value $probeScript -Encoding UTF8
	$pwshBin = (Get-Process -Id $PID).Path
	& $pwshBin -NoProfile -ExecutionPolicy Bypass -File $vaultProbe
	Assert-True ($LASTEXITCODE -eq 0) "vault eager/lazy regression probe must succeed"

	$ErrorActionPreference = "Continue"
	mkzip -f formato_invalido -q $plain 2>$null
	Assert-True ($LASTEXITCODE -ne 0) "invalid format must fail non-zero"
	extract -q (Join-Path $tmpRoot "missing.zip") 2>$null
	Assert-True ($LASTEXITCODE -ne 0) "missing archive must fail non-zero"
	$global:LASTEXITCODE = 0
} finally {
	Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
}

$savedUiEnv = @{}
foreach ($k in @("NO_COLOR", "CLICOLOR", "NO_ICONS", "FORCE_RAW_TTY", "RAW_TTY", "LC_RAW_TTY", "UNIVERSAL_RAW_TTY", "TERM")) {
	$savedUiEnv[$k] = [Environment]::GetEnvironmentVariable($k)
}
try {
	$env:NO_COLOR = "1"
	Assert-True (-not (_ui_has_color)) "_ui_has_color must be false when NO_COLOR is set"
	Assert-True (-not (_ui_has_icons)) "_ui_has_icons must be false when NO_COLOR is set"
	$env:NO_COLOR = $null
	$env:CLICOLOR = "0"
	Assert-True (-not (_ui_has_color)) "_ui_has_color must be false when CLICOLOR=0"
	$env:CLICOLOR = $null
	$env:NO_ICONS = "1"
	Assert-True (-not (_ui_has_icons)) "_ui_has_icons must be false when NO_ICONS is set"
	$env:NO_ICONS = $null
	$env:RAW_TTY = "1"
	Assert-True (-not (_ui_has_icons)) "_ui_has_icons must be false when RAW_TTY=1"
	$env:NO_COLOR = "1"
	_ui_ok "probe"
	_ui_warn "probe" 2>$null
	Assert-True (((Get-Item function:_ui_ok).Definition) -match "0x2714") "_ui_ok must use U+2714 glyph"
} finally {
	foreach ($k in $savedUiEnv.Keys) {
		[Environment]::SetEnvironmentVariable($k, $savedUiEnv[$k])
	}
}

Write-Output "OK: test-windows.ps1"
exit 0
