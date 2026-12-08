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

if ($vaultDir) {
	. ([System.IO.Path]::Combine($vaultDir, 'vault.ps1'))
	$sshKeysDir = [System.IO.Path]::Combine($vaultDir, 'keys\ssh')
	if (-not [System.IO.Directory]::Exists($sshKeysDir)) {
		$sshKeysDir = [System.IO.Path]::Combine($vaultDir, 'keys')
	}
	if ([System.IO.Directory]::Exists($sshKeysDir) -and (Get-Command "vault-keys" -ErrorAction SilentlyContinue)) {
		$cacheRoot = if ($env:LOCALAPPDATA) { [System.IO.Path]::Combine($env:LOCALAPPDATA, 'shell') } else { [System.IO.Path]::Combine($HOME, '.cache', 'shell') }
		$sigFile = [System.IO.Path]::Combine($cacheRoot, 'ssh_keys_sig')
		$sigParts = Get-ChildItem -Path $sshKeysDir -File -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { "$($_.Name)|$($_.Length)" }
		$sshSig = ($sigParts -join ';')
		$prevSig = if ([System.IO.File]::Exists($sigFile)) { [System.IO.File]::ReadAllText($sigFile).Trim() } else { "" }
		if ($sshSig -ne $prevSig) {
			vault-keys -Quiet *>$null
			if (-not [System.IO.Directory]::Exists($cacheRoot)) {
				$null = [System.IO.Directory]::CreateDirectory($cacheRoot)
			}
			$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
			[System.IO.File]::WriteAllText($sigFile, $sshSig, $utf8NoBom)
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

function Edit-Profile-Logic {
	$target = if ($PROFILE) {
		[System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($PROFILE), 'profile.ps1')
	} else {
		"${Home}\OneDrive\Documentos\PowerShell\profile.ps1"
	}
	notepad++ $target
}
function Edit-Profile-Visual {
	$target = if ($PROFILE) {
		[System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($PROFILE), 'Microsoft.PowerShell_profile.ps1')
	} else {
		"${Home}\OneDrive\Documentos\PowerShell\Microsoft.PowerShell_profile.ps1"
	}
	notepad++ $target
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

	$elevated = Test-IsAdmin
	if ($NoNewWindow -and $elevated) {
		$process = Start-Process -FilePath $Name -ArgumentList $Args -NoNewWindow:$NoNewWindow -PassThru:$PassThru
	}
	elseif ($elevated) {
		$process = Start-Process -FilePath $Name -ArgumentList $Args -WindowStyle $WindowStyle -PassThru:$PassThru
	}
	else {
		$process = Start-Process -FilePath $Name -ArgumentList $Args -Verb runAs -WindowStyle $WindowStyle -PassThru:$PassThru
	}
	return $process
}

function Start-Windows-Terminal-Admin {
	param([parameter(Mandatory=$true, Position=0)][string] $Name, [parameter(ValueFromRemainingArguments=$true)][string[]] $Args)
	$Args = $Name + " " + $Args
	Start-Admin -Name "wt.exe" -Args $Args
}

function Start-Console-Host-Admin {
	param([parameter(Mandatory=$true, Position=0)][string] $Name, [parameter(ValueFromRemainingArguments=$true)][string[]] $Args)
	$Args = $Name + " " + $Args
	Start-Admin -Name "conhost.exe" -Args $Args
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

function _ui_step([string]$msg) { Write-Host "$([char]27)[1;36m==>$([char]27)[0m $msg" }
function _ui_sub([string]$msg)  { Write-Host "$([char]27)[1;34m  ↳$([char]27)[0m $msg" }
function _ui_ok([string]$msg)   { Write-Host "$([char]27)[1;32m  ✅$([char]27)[0m $msg" }
function _ui_warn([string]$msg) { Write-Host "$([char]27)[1;33m  ⚠️ $([char]27)[0m $msg" }
function _ui_err([string]$msg)  { [Console]::Error.WriteLine("$([char]27)[1;31m  ❌$([char]27)[0m $msg") }
function _ui_info([string]$msg) { Write-Host "$([char]27)[1;35m  ℹ️ $([char]27)[0m $msg" }

function _ui_banner([string]$title) {$sep = "=" * 64
	Write-Host "`n$([char]27)[1;36m$sep$([char]27)[0m"
	Write-Host "$([char]27)[1m  $title$([char]27)[0m"
	Write-Host "$([char]27)[1;36m$sep$([char]27)[0m`n"
}

### ================================
### ATUALIZACAO
### ================================

function Update-Winget {
	if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
		_ui_info "Winget não encontrado no sistema."
		return
	}
	_ui_step "Atualizando pacotes via Winget..."
	winget upgrade --all
	if ($LASTEXITCODE -eq 0) { _ui_ok "Winget atualizado com sucesso!" }
}

function Update-Scoop {
	if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
		_ui_info "Scoop não encontrado no sistema."
		return
	}
	_ui_step "Atualizando pacotes via Scoop..."
	scoop update
	scoop update --all
	_ui_ok "Scoop atualizado com sucesso!"
}

function Update-Choco {
	if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
		_ui_info "Chocolatey não encontrado no sistema."
		return
	}
	_ui_step "Atualizando pacotes via Chocolatey..."
	$process = Start-Process -FilePath "choco" -ArgumentList "upgrade all -y" -Verb RunAs -PassThru -WindowStyle Normal
	Wait-Process -InputObject $process
	_ui_ok "Chocolatey atualizado com sucesso!"
}

function Update-Windows {
	_ui_step "Executando Windows Update com reinicialização automática se necessário..."
	$cmd = "Get-WindowsUpdate -AcceptAll -Install -AutoReboot"
	$pw = if (Get-Command pwsh -ErrorAction SilentlyContinue) { "pwsh" } else { "powershell" }
	$process = Start-Process -FilePath $pw -ArgumentList "-Command $cmd" -Verb RunAs -PassThru -WindowStyle Normal
	Wait-Process -InputObject $process
	_ui_ok "Windows Update finalizado!"
}

function _Test-ProdRepo([string]$RepoPath) {
	if (-not $RepoPath -or -not (Test-Path -LiteralPath $RepoPath)) { return $false }
	try {
		$fullRepo = [System.IO.Path]::GetFullPath($RepoPath).TrimEnd('\', '/')
	} catch {
		return $false
	}
	if ([string]::Equals($fullRepo, "C:\Program Files\Shell", [System.StringComparison]::OrdinalIgnoreCase)) {
		return $true
	}
	$bases = [System.Collections.Generic.List[string]]::new()
	foreach ($b in @($HOME, $env:USERPROFILE, $MsysHome)) {
		if ($b -and (Test-Path -LiteralPath $b)) {
			try {
				$fb = [System.IO.Path]::GetFullPath($b).TrimEnd('\', '/')
				if (-not $bases.Contains($fb)) { $bases.Add($fb) }
			} catch {}
		}
	}
	$rels = @(
		".local\share\profile", ".local\share\shell", ".local\share\setup", ".local\share\vault",
		".config\profile", ".config\shell", ".config\setup", ".config\vault",
		".config\nvim", ".config\helix", ".config\emacs",
		".profile", ".shell", ".setup", ".vault", ".emacs.d", ".vim", "vimfiles",
		"AppData\Roaming\helix", "AppData\Roaming\.emacs.d", "AppData\Local\nvim"
	)
	foreach ($base in $bases) {
		foreach ($rel in $rels) {
			if ([string]::Equals($fullRepo, [System.IO.Path]::Combine($base, $rel), [System.StringComparison]::OrdinalIgnoreCase)) {
				return $true
			}
		}
	}
	return $false
}

function _Invoke-GitPullResilient {
	param(
		[Parameter(Mandatory = $true)][string]$RepoPath,
		[switch]$CleanProd
	)
	if (-not $RepoPath -or (-not (Test-Path (Join-Path $RepoPath ".git")))) { return $false }
	$numstat = git -C $RepoPath diff --numstat 2>$null
	foreach ($line in $numstat) {
		if ($line -match '^0\t0\t(.+)$') {
			git -C $RepoPath checkout -- $Matches[1] *>$null
		}
	}
	$hasStash = $false
	$st = git -C $RepoPath status --porcelain 2>$null
	if ($st) {
		$stashBefore = git -C $RepoPath rev-parse -q --verify refs/stash 2>$null
		_ui_warn "Alterações locais ou arquivos novos detectados em $RepoPath."
		_ui_sub "Criando auto-stash defensivo antes da sincronização..."
		$ts = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
		git -C $RepoPath stash push -u -m "autostash-before-update-$ts" *>$null
		$stashAfter = git -C $RepoPath rev-parse -q --verify refs/stash 2>$null
		if ($stashAfter -and ($stashBefore -ne $stashAfter)) {
			$hasStash = $true
		}
	}
	$pullOk = $false
	$gitErr = ""
	$hadPromptEnv = Test-Path Env:GIT_TERMINAL_PROMPT
	$prevPromptEnv = $env:GIT_TERMINAL_PROMPT
	try {
		$env:GIT_TERMINAL_PROMPT = "0"
		$currentBranch = (git -C $RepoPath branch --show-current 2>$null | Out-String).Trim()
		$gitErr = (git -C $RepoPath fetch 2>&1 | ForEach-Object { $_.ToString() }) -join "`n"
		if ($LASTEXITCODE -eq 0) {
			$gitErr = ""
			if ($currentBranch) {
				$upstream = (git -C $RepoPath rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null | Out-String).Trim()
				if ($upstream) {
					$gitErr = (git -C $RepoPath merge --ff-only $upstream 2>&1 | ForEach-Object { $_.ToString() }) -join "`n"
					if ($LASTEXITCODE -eq 0) {
						$pullOk = $true
					} else {
						$gitErr = (git -C $RepoPath rebase $upstream 2>&1 | ForEach-Object { $_.ToString() }) -join "`n"
						if ($LASTEXITCODE -eq 0) {
							$pullOk = $true
						} else {
							git -C $RepoPath rebase --abort *>$null
							$gitErr = (git -C $RepoPath merge --no-edit $upstream 2>&1 | ForEach-Object { $_.ToString() }) -join "`n"
							if ($LASTEXITCODE -eq 0) {
								$pullOk = $true
							} else {
								git -C $RepoPath merge --abort *>$null
							}
						}
					}
				} else {
					$gitErr = "Branch '$currentBranch' sem upstream configurado."
				}
			} else {
				$pullOk = $true
			}
		}
	} finally {
		if ($hadPromptEnv) {
			$env:GIT_TERMINAL_PROMPT = $prevPromptEnv
		} else {
			Remove-Item Env:GIT_TERMINAL_PROMPT -ErrorAction SilentlyContinue
		}
	}
	if ($pullOk) {
		if ($hasStash) {
			if ($CleanProd) {
				_ui_warn "Alterações anômalas em produção isoladas em 'git stash list' (Zero-Dirty preservado)."
			} else {
				git -C $RepoPath stash pop *>$null
				if ($LASTEXITCODE -ne 0) {
					git -C $RepoPath reset --merge *>$null
					_ui_warn "Conflito detectado ao restaurar alterações locais em $RepoPath."
					_ui_info "Sua versão local foi preservada com segurança em 'git stash list'."
				}
			}
		}
		return $true
	}
	_ui_err "Falha na sincronização Git de $RepoPath."
	if ($gitErr) {
		$gitErr -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" } | Select-Object -First 6 | ForEach-Object {
			_ui_warn $_
		}
	}
	return $false
}

function Update-Git {
	param(
		[parameter(Position=0, Mandatory=$false)][string] $Path = ".",
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Update-Git [[-Path] <caminho>] [-Status] [-DryRun] [-Help] (alias: upgit, plgit, pull-git)

Localiza e atualiza repositórios Git recursivamente com proteção contra divergências.

Parâmetros:
  -Path <caminho>    Diretório raiz da busca (padrão: '.')
  -Status, -s        Audita status de branches, commits divergentes e arquivos locais
  -DryRun, -n        Simula a sincronização sem efetuar git pull
  -Help, -h          Exibe esta ajuda
"@
		return
	}
	$targetPath = if ($Path) { (Resolve-Path $Path).Path } else { (Get-Location).Path }
	if (-not (Test-Path $targetPath)) {
		_ui_err "Diretório não encontrado: $targetPath"
		return
	}

	$actionName = if ($Status) { "Auditando status de" } elseif ($DryRun) { "Simulando atualização de" } else { "Buscando e atualizando" }
	_ui_step "$actionName repositórios Git em: $targetPath"
	Write-Host ""

	$gitDirs = Get-ChildItem -Path $targetPath -Directory -Recurse -Depth 3 -Force -Filter ".git" -ErrorAction SilentlyContinue |
		Sort-Object { $_.FullName.Split([IO.Path]::DirectorySeparatorChar).Count }
	if (-not $gitDirs) {
		_ui_info "Nenhum repositório Git encontrado em $targetPath (profundidade máxima: 3)."
		return
	}

	foreach ($gitDir in $gitDirs) {
		$repoDir = $gitDir.Parent.FullName
		$branch = git -C $repoDir branch --show-current 2>$null
		if (-not $branch) { $branch = "detached" }

		if ($Status) {
			$st = git -C $repoDir status -s 2>$null
			$unpushed = git -C $repoDir cherry -v 2>$null
			if ($st -or $unpushed) {
				_ui_warn "$repoDir [$branch]: divergências detectadas"
				if ($unpushed) { Write-Host "  ↳ Commits pendentes de push" -ForegroundColor DarkYellow }
				if ($st) { $st | Select-Object -First 5 | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkGray } }
			} else {
				_ui_ok "$repoDir [$branch]: sincronizado e limpo"
			}
		} elseif ($DryRun) {
			_ui_sub "[DRY-RUN PULL] $repoDir [$branch]"
		} else {
			_ui_sub "Atualizando $repoDir..."
			_Invoke-GitPullResilient $repoDir -CleanProd:(_Test-ProdRepo $repoDir) | Out-Null
		}
	}
	Write-Host ""
	_ui_ok "Operação Git concluída!"
}

function Push-Git {
	param(
		[parameter(Position=0, Mandatory=$false)][string] $Path = ".",
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Push-Git [[-Path] <caminho>] [-Status] [-DryRun] [-Help] (alias: psgit)

Localiza repositórios Git recursivamente e envia commits pendentes upstream.

Parâmetros:
  -Path <caminho>    Diretório raiz da busca (padrão: '.')
  -Status, -s        Audita commits locais pendentes de envio (cherry -v)
  -DryRun, -n        Simula o envio de commits sem executar git push
  -Help, -h          Exibe esta ajuda
"@
		return
	}
	$targetPath = if ($Path) { (Resolve-Path $Path).Path } else { (Get-Location).Path }
	if (-not (Test-Path $targetPath)) {
		_ui_err "Diretório não encontrado: $targetPath"
		return
	}

	$actionName = if ($Status) { "Auditando commits pendentes em" } elseif ($DryRun) { "Simulando push de" } else { "Buscando e enviando" }
	_ui_step "$actionName repositórios Git em: $targetPath"
	Write-Host ""

	$gitDirs = Get-ChildItem -Path $targetPath -Directory -Recurse -Depth 3 -Force -Filter ".git" -ErrorAction SilentlyContinue |
		Sort-Object { $_.FullName.Split([IO.Path]::DirectorySeparatorChar).Count } -Descending
	if (-not $gitDirs) {
		_ui_info "Nenhum repositório Git encontrado em $targetPath (profundidade máxima: 3)."
		return
	}

	foreach ($gitDir in $gitDirs) {
		$repoDir = $gitDir.Parent.FullName
		$unpushed = git -C $repoDir cherry -v 2>$null
		$branch = git -C $repoDir branch --show-current 2>$null
		if (-not $branch) { $branch = "detached" }

		if ($unpushed) {
			if ($Status) {
				_ui_warn "$repoDir [$branch]: commits pendentes de envio"
				$unpushed | ForEach-Object { Write-Host "  ↳ $_" -ForegroundColor DarkYellow }
			} elseif ($DryRun) {
				_ui_sub "[DRY-RUN PUSH] $repoDir [$branch]"
			} else {
				_ui_sub "Enviando $repoDir ($branch)..."
				git -C $repoDir push
				if ($LASTEXITCODE -eq 0) {
					_ui_ok "${repoDir}: push concluído com sucesso!"
				} else {
					_ui_err "${repoDir}: falha no push."
				}
			}
		} else {
			if ($Status) {
				_ui_ok "$repoDir [$branch]: nada a enviar"
			} else {
				_ui_ok "${repoDir}: já atualizado com o remote."
			}
		}
	}
	Write-Host ""
	_ui_ok "Operação Push Git concluída!"
}

function Sync-WindowsVimJunction {
	param(
		[Parameter(Mandatory = $true)][string]$VimFilesPath,
		[switch]$Status,
		[switch]$DryRun
	)

	$fullVimFiles = [System.IO.Path]::GetFullPath($VimFilesPath).TrimEnd('\', '/')
	if (-not [System.IO.Directory]::Exists($fullVimFiles)) { return }

	$rawDestinations = @()
	if ($HOME) { $rawDestinations += [System.IO.Path]::Combine($HOME, '.vim') }
	if ($env:USERPROFILE) { $rawDestinations += [System.IO.Path]::Combine($env:USERPROFILE, '.vim') }
	if ($MsysHome -and (Test-Path -LiteralPath $MsysHome)) {
		$rawDestinations += [System.IO.Path]::Combine($MsysHome, '.vim')
	}

	$seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	$destinations = @()
	foreach ($dest in $rawDestinations) {
		if (-not $dest) { continue }
		$parentDir = [System.IO.Path]::GetDirectoryName($dest)
		if (-not $parentDir -or -not [System.IO.Directory]::Exists($parentDir)) { continue }
		$fullParent = [System.IO.Path]::GetFullPath($parentDir).TrimEnd('\', '/')
		$fullDest = [System.IO.Path]::Combine($fullParent, '.vim')
		if ($seen.Add($fullDest)) {
			$destinations += $fullDest
		}
	}

	foreach ($linkPath in $destinations) {
		$item = Get-Item -LiteralPath $linkPath -Force -ErrorAction SilentlyContinue
		$isReparse = $false
		$isDirReparse = $false
		if ($null -ne $item) {
			$isReparse = ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
			$isDirReparse = $item.PSIsContainer -or (($item.Attributes -band [System.IO.FileAttributes]::Directory) -ne 0)
		} else {
			try {
				$attrs = [System.IO.File]::GetAttributes($linkPath)
				if (($attrs -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
					$isReparse = $true
					$isDirReparse = ($attrs -band [System.IO.FileAttributes]::Directory) -ne 0
				}
			} catch {
				$isReparse = $false
			}
		}

		if ($isReparse) {
			$rawTarget = $null
			if ($null -ne $item) {
				if ($item.PSObject.Properties['Target'] -and $item.Target) {
					$rawTarget = @($item.Target)[0]
				} elseif ($item.PSObject.Properties['LinkTarget'] -and $item.LinkTarget) {
					$rawTarget = $item.LinkTarget
				}
			}

			$matchesTarget = $false
			if ($rawTarget) {
				if ($rawTarget.StartsWith('\\?\') -or $rawTarget.StartsWith('\??\')) {
					$rawTarget = $rawTarget.Substring(4)
				}
				if (-not [System.IO.Path]::IsPathRooted($rawTarget)) {
					$rawTarget = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($linkPath), $rawTarget)
				}
				try {
					$resolvedTarget = [System.IO.Path]::GetFullPath($rawTarget).TrimEnd('\', '/')
					if ([string]::Equals($resolvedTarget, $fullVimFiles, [System.StringComparison]::OrdinalIgnoreCase) -and [System.IO.Directory]::Exists($linkPath)) {
						$matchesTarget = $true
					}
				} catch {
					$matchesTarget = $false
				}
			}

			if ($matchesTarget) {
				if ($Status) {
					_ui_ok "Junction Vim sincronizada: $linkPath -> $fullVimFiles"
				} elseif ($DryRun) {
					_ui_sub "[IN-SYNC] Junction Vim: $linkPath -> $fullVimFiles"
				}
				continue
			}

			$isBroken = -not [System.IO.Directory]::Exists($linkPath)
			if ($Status) {
				$label = if ($isBroken) { "quebrada" } else { "divergente" }
				_ui_warn "Junction Vim ${label}: $linkPath (esperado: $fullVimFiles)"
			} elseif ($DryRun) {
				_ui_sub "[DRY-RUN JUNCTION] Recriar $linkPath -> $fullVimFiles"
			} else {
				try {
					if ($isDirReparse) {
						[System.IO.Directory]::Delete($linkPath, $false)
					} else {
						[System.IO.File]::Delete($linkPath)
					}
					New-Item -ItemType Junction -Path $linkPath -Target $fullVimFiles -ErrorAction Stop | Out-Null
					_ui_ok "Junction Vim atualizada: $linkPath -> $fullVimFiles"
				} catch {
					_ui_warn "Falha ao atualizar junction Vim em ${linkPath}: $($_.Exception.Message)"
				}
			}
			continue
		}

		if ($null -eq $item) {
			if ($Status) {
				_ui_warn "Junction Vim ausente: $linkPath -> $fullVimFiles"
			} elseif ($DryRun) {
				_ui_sub "[DRY-RUN JUNCTION] $linkPath -> $fullVimFiles"
			} else {
				try {
					New-Item -ItemType Junction -Path $linkPath -Target $fullVimFiles -ErrorAction Stop | Out-Null
					_ui_ok "Junction Vim criada: $linkPath -> $fullVimFiles"
				} catch {
					_ui_warn "Falha ao criar junction Vim em ${linkPath}: $($_.Exception.Message)"
				}
			}
			continue
		}

		if ($item.PSIsContainer) {
			$hasEntries = $true
			try {
				$hasEntries = @([System.IO.Directory]::GetFileSystemEntries($linkPath)).Count -gt 0
			} catch {
				$hasEntries = $true
			}
			if ($hasEntries) {
				_ui_warn "Diretório real não-vazio encontrado em $linkPath; preservando dados do usuário sem criar junction."
			} elseif ($Status) {
				_ui_warn "Diretório vazio em $linkPath bloqueia junction para $fullVimFiles"
			} elseif ($DryRun) {
				_ui_sub "[DRY-RUN JUNCTION] Remover diretório vazio e criar $linkPath -> $fullVimFiles"
			} else {
				try {
					[System.IO.Directory]::Delete($linkPath, $false)
					New-Item -ItemType Junction -Path $linkPath -Target $fullVimFiles -ErrorAction Stop | Out-Null
					_ui_ok "Junction Vim criada: $linkPath -> $fullVimFiles"
				} catch {
					_ui_warn "Falha ao substituir diretório vazio em ${linkPath}: $($_.Exception.Message)"
				}
			}
		} else {
			_ui_warn "Arquivo existente em $linkPath impede criação da junction para $fullVimFiles."
		}
	}
}

function Update-Editors {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("e")][switch]$Extensions,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Update-Editors [-Status] [-DryRun] [-Extensions] [-Help] (alias: uped)

Atualiza os repositórios da Suíte de Editores (Emacs, Helix, NeoVim, Vim).

Parâmetros:
  -Status, -s        Audita o status Git de cada editor instalado
  -DryRun, -n        Simula a sincronização sem puxar alterações
  -Extensions, -e    Sincroniza também as extensões declarativas de IDE
  -Help, -h          Exibe esta ajuda
"@
		return
	}
	$action = if ($Status) { "Auditando status da" } elseif ($DryRun) { "Simulando atualização da" } else { "Atualizando a" }
	_ui_step "$action Suíte de Editores no Windows..."
	$found = 0

	$emacsCandidates = @(
		(Join-Path $HOME ".emacs.d"),
		$(if ($env:USERPROFILE) { Join-Path $env:USERPROFILE ".emacs.d" }),
		$(if ($env:APPDATA) { Join-Path $env:APPDATA ".emacs.d" }),
		(Join-Path $HOME ".config\emacs"),
		$(if ($MsysHome) { Join-Path $MsysHome ".emacs.d" }),
		$(if ($MsysHome) { Join-Path $MsysHome ".config\emacs" })
	) | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -Unique
	$emacsPath = $emacsCandidates | Select-Object -First 1

	if ($emacsPath) {
		$found = 1
		if ($Status) {
			_ui_sub "Status de Emacs em $emacsPath..."
			git -C $emacsPath status -s -b
		} elseif ($DryRun) {
			_ui_sub "[DRY-RUN] Atualização de Emacs em $emacsPath..."
			_ui_sub "git -C $emacsPath pull --ff-only"
		} else {
			_ui_sub "Atualizando Emacs em $emacsPath..."
			_Invoke-GitPullResilient $emacsPath -CleanProd | Out-Null
			if (Test-Path (Join-Path $emacsPath ".gitmodules")) {
				_ui_sub "Sincronizando submódulos Elisp..."
				git -C $emacsPath submodule update --init --recursive --remote --merge
			}
			_ui_ok "Emacs atualizado com sucesso!"
		}
	}

	$helixCandidates = @(
		$(if ($env:APPDATA) { Join-Path $env:APPDATA "helix" }),
		(Join-Path $HOME "AppData\Roaming\helix"),
		(Join-Path $HOME ".config\helix")
	) | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -Unique
	$helixPath = $helixCandidates | Select-Object -First 1

	if ($helixPath) {
		$found = 1
		if ($Status) {
			_ui_sub "Status de Helix em $helixPath..."
			git -C $helixPath status -s -b
		} elseif ($DryRun) {
			_ui_sub "[DRY-RUN] Atualização de Helix em $helixPath..."
			_ui_sub "git -C $helixPath pull --ff-only"
		} else {
			_ui_sub "Atualizando Helix em $helixPath..."
			_Invoke-GitPullResilient $helixPath -CleanProd | Out-Null
			_ui_ok "Helix atualizado com sucesso!"
		}
	}

	$nvimCandidates = @(
		$(if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA "nvim" }),
		(Join-Path $HOME "AppData\Local\nvim"),
		(Join-Path $HOME ".config\nvim")
	) | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -Unique
	$nvimPath = $nvimCandidates | Select-Object -First 1

	if ($nvimPath) {
		$found = 1
		if ($Status) {
			_ui_sub "Status de NeoVim em $nvimPath..."
			git -C $nvimPath status -s -b
		} elseif ($DryRun) {
			_ui_sub "[DRY-RUN] Atualização de NeoVim em $nvimPath..."
			_ui_sub "git -C $nvimPath pull --ff-only"
		} else {
			_ui_sub "Atualizando NeoVim em $nvimPath..."
			_Invoke-GitPullResilient $nvimPath -CleanProd | Out-Null
			_ui_ok "NeoVim atualizado com sucesso!"
		}
	}

	$vimCandidates = @(
		(Join-Path $HOME "vimfiles"),
		$(if ($env:USERPROFILE) { Join-Path $env:USERPROFILE "vimfiles" }),
		(Join-Path $HOME ".vim"),
		$(if ($env:USERPROFILE) { Join-Path $env:USERPROFILE ".vim" })
	) | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -Unique
	$vimPath = $vimCandidates | Select-Object -First 1

	if ($vimPath) {
		$found = 1
		if ($Status) {
			_ui_sub "Status de Vim em $vimPath..."
			git -C $vimPath status -s -b
		} elseif ($DryRun) {
			_ui_sub "[DRY-RUN] Atualização de Vim em $vimPath..."
			_ui_sub "git -C $vimPath pull --ff-only"
		} else {
			_ui_sub "Atualizando Vim em $vimPath..."
			_Invoke-GitPullResilient $vimPath -CleanProd | Out-Null
			_ui_ok "Vim atualizado com sucesso!"
		}
	}

	$vimFilesDir = @(
		$(if ($HOME) { Join-Path $HOME "vimfiles" }),
		$(if ($env:USERPROFILE) { Join-Path $env:USERPROFILE "vimfiles" })
	) | Where-Object { $_ -and [System.IO.Directory]::Exists($_) } | Select-Object -First 1

	if ($vimFilesDir) {
		$found = 1
		Sync-WindowsVimJunction -VimFilesPath $vimFilesDir -Status:$Status -DryRun:$DryRun
	}

	if ($found -eq 0) {
		_ui_info "Nenhum repositório de editor encontrado nos caminhos canônicos (~/.emacs.d, helix, nvim, vimfiles)."
	} else {
		_ui_ok "Suíte de Editores sincronizada com sucesso!"
	}

	if ($Extensions) {
		Sync-Extensions -Status:$Status -DryRun:$DryRun
	}
}

function Sync-Extensions {
	param(
		[string]$Target = "auto",
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[switch]$Export,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Sync-Extensions [[-Target] <editor>] [-Status] [-DryRun] [-Export] [-Help] (alias: upext, update-extensions)

Sincroniza extensões declarativas de IDE (VS Code, VSCodium, Antigravity).

Parâmetros:
  -Target <editor>   Editor alvo: auto (padrão), vscode, vscodium, antigravity
  -Status, -s        Audita e lista extensões declaradas
  -DryRun, -n        Simula a instalação sem modificar o ambiente
  -Export            Exporta extensões instaladas para o manifesto
  -Help, -h          Exibe esta ajuda
"@
		return
	}
	_ui_step "Sincronizando extensões de IDE declarativas..."
	$candidates = @(
		$env:PROFILE_DIR,
		(Join-Path $HOME ".local\share\profile"),
		(Join-Path $HOME ".config\profile"),
		(Join-Path $HOME ".profile"),
		(Join-Path $HOME "OneDrive\Documentos\Profile"),
		(Join-Path $HOME "Documents\Profile")
	)
	if ($MsysHome) {
		$candidates += @(
			(Join-Path $MsysHome ".local\share\profile"),
			(Join-Path $MsysHome ".config\profile"),
			(Join-Path $MsysHome ".profile")
		)
	}
	$targetRepo = $candidates | Where-Object { $_ -and (Test-Path (Join-Path $_ "profile.sh")) } | Select-Object -First 1

	$sh = Get-Msys2Shell
	if ($targetRepo -and $sh) {
		$argsList = @("extensions")
		if ($Export) { $argsList += "export" }
		elseif ($Status) { $argsList += "status" }
		else { $argsList += "install" }
		if ($DryRun) { $argsList += "--dry-run" }
		if ($Target -ne "auto") { $argsList += $Target }

		$argStr = $argsList -join " "
		$targetPosix = ($targetRepo -replace '\\', '/')
		if ($targetPosix -match '^[A-Za-z]:') {
			$drive = $targetPosix.Substring(0, 1).ToLower()
			$rest = $targetPosix.Substring(2)
			$targetPosix = "/$drive$rest"
		}
		& $sh -c "MSYS=winsymlinks:nativestrict '$targetPosix/profile.sh' $argStr"
	} else {
		$ideCli = if (Get-Command "antigravity" -ErrorAction SilentlyContinue) { "antigravity" }
			elseif (Get-Command "code" -ErrorAction SilentlyContinue) { "code" }
			elseif (Get-Command "codium" -ErrorAction SilentlyContinue) { "codium" }
			else { $null }

		if (-not $ideCli) {
			_ui_warn "Nenhuma CLI de editor encontrada (antigravity, code, codium)."
			return
		}

		$ideFolder = if ($ideCli -eq "codium") { "vscodium" } elseif ($ideCli -eq "antigravity") { "antigravity" } else { "vscode" }
		$extFile = if ($targetRepo) { Join-Path $targetRepo "editors\$ideFolder\extensions.txt" } else { $null }

		if (-not $extFile -or -not (Test-Path $extFile)) {
			_ui_info "Manifesto de extensões não encontrado ($ideFolder)."
			return
		}

		Get-Content $extFile | ForEach-Object {
			$line = $_.Trim()
			if ($line -and -not $line.StartsWith("#")) {
				if ($Status) {
					_ui_sub "[DECLARADA] $line"
				} elseif ($DryRun) {
					_ui_sub "[DRY-RUN EXT] $ideCli --install-extension $line"
				} else {
					& $ideCli --install-extension $line --force *>$null
					_ui_ok "[EXT] $line"
				}
			}
		}
		_ui_ok "Sincronização de extensões concluída!"
	}
}

function Update-EmacsModes {
	$emacsCandidates = @(
		(Join-Path $HOME ".emacs.d"),
		$(if ($env:USERPROFILE) { Join-Path $env:USERPROFILE ".emacs.d" }),
		$(if ($env:APPDATA) { Join-Path $env:APPDATA ".emacs.d" }),
		(Join-Path $HOME ".config\emacs"),
		$(if ($MsysHome) { Join-Path $MsysHome ".emacs.d" }),
		$(if ($MsysHome) { Join-Path $MsysHome ".config\emacs" })
	) | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -Unique
	$emacsPath = $emacsCandidates | Select-Object -First 1

	if (-not $emacsPath) {
		_ui_warn "Diretório do GNU Emacs não encontrado em ~/.emacs.d ou ~/.config/emacs."
		return
	}
	_ui_step "Atualizando submódulos Elisp locais em $emacsPath..."
	git -C $emacsPath submodule update --init --recursive --remote --merge
	if ($LASTEXITCODE -eq 0) {
		_ui_ok "Submódulos Elisp atualizados com sucesso!"
	} else {
		_ui_err "Falha na sincronização dos submódulos Elisp."
	}
}

function Update-Profile {
	param(
		[alias("s")][switch]$Status,
		[switch]$Pull,
		[alias("n")][switch]$DryRun,
		[alias("b")][switch]$Backup,
		[alias("e")][switch]$Extensions,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Update-Profile [-Status] [-DryRun] [-Backup] [-Extensions] [-Pull] [-Help] (alias: uprc, upprofile, sync-profile)

Atualiza o repositório Universal Profile e sincroniza dotfiles via profile.sh.

Parâmetros:
  -Status, -s        Audita o status do Profile e compara divergências
  -DryRun, -n        Simula a sincronização sem alterar arquivos
  -Backup, -b        Cria backup (.bak) antes de substituir arquivos
  -Extensions, -e    Sincroniza extensões declarativas de IDE
  -Pull              Reconcilia alterações do sistema de volta ao Git
  -Help, -h          Exibe esta ajuda
"@
		return
	}
	$candidates = @(
		$env:PROFILE_DIR,
		(Join-Path $HOME ".local\share\profile"),
		(Join-Path $HOME ".config\profile"),
		(Join-Path $HOME ".profile"),
		(Join-Path $HOME "OneDrive\Documentos\Profile"),
		(Join-Path $HOME "Documents\Profile")
	)
	if ($MsysHome) {
		$candidates += @(
			(Join-Path $MsysHome ".local\share\profile"),
			(Join-Path $MsysHome ".config\profile"),
			(Join-Path $MsysHome ".profile")
		)
	}
	$target = $candidates | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -First 1

	if ($target) {
		if ($Status) {
			_ui_step "Status do Universal Profile em: $target..."
			git -C $target status -s -b
		} elseif ($DryRun) {
			_ui_step "[DRY-RUN] Atualização do Universal Profile em: $target..."
			_ui_sub "git -C $target pull --ff-only"
		} elseif (-not $Pull) {
			_ui_step "Atualizando Universal Profile em: $target..."
			_Invoke-GitPullResilient $target -CleanProd | Out-Null
		}

		$shSync = Join-Path $target "profile.sh"
		if (Test-Path $shSync) {
			_ui_sub "Sincronizando dotfiles via profile.sh (MSYS2 / POSIX)..."
			$syncArgs = @("sync")
			if ($Status)     { $syncArgs += "--status" }
			if ($Pull)       { $syncArgs += "--pull" }
			if ($DryRun)     { $syncArgs += "--dry-run" }
			if ($Backup)     { $syncArgs += "--backup" }
			if ($Extensions) { $syncArgs += "--extensions" }
			$argStr = $syncArgs -join " "
			$sh = Get-Msys2Shell
			if ($sh) {
				$targetPosix = ($target -replace '\\', '/')
				if ($targetPosix -match '^[A-Za-z]:') {
					$drive = $targetPosix.Substring(0, 1).ToLower()
					$rest = $targetPosix.Substring(2)
					$targetPosix = "/$drive$rest"
				}
				& $sh -c "MSYS=winsymlinks:nativestrict '$targetPosix/profile.sh' $argStr"
			} else {
				_ui_warn "Ambiente MSYS2/POSIX shell não detectado no PATH (excluído WSL em System32)."
			}
		}
		_ui_ok "Universal Profile atualizado e sincronizado com sucesso!"
	} else {
		_ui_info "Repositório do Profile não encontrado."
	}
}

function Update-Vault {
	param(
		[alias("s")][switch]$Status,
		[alias("k")][switch]$Keys,
		[alias("p")][switch]$Perms,
		[alias("n")][switch]$DryRun,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Update-Vault [-Status] [-Keys] [-Perms] [-DryRun] [-Help] (alias: upvt)

Atualiza o repositório Universal Vault e recarrega variáveis e chaves de segurança.

Parâmetros:
  -Status, -s        Audita o status do repositório do cofre
  -Keys, -k          Recarrega variáveis e chaves SSH do cofre
  -Perms, -p         Auto-cura permissões restritas do cofre
  -DryRun, -n        Simula o pull sem aplicar alterações
  -Help, -h          Exibe esta ajuda
"@
		return
	}
	$candidates = @(
		$env:VAULT_DIR,
		(Join-Path $HOME ".local\share\vault"),
		(Join-Path $HOME ".config\vault"),
		(Join-Path $HOME ".vault")
	)
	if ($MsysHome) {
		$candidates += @(
			(Join-Path $MsysHome ".local\share\vault"),
			(Join-Path $MsysHome ".config\vault"),
			(Join-Path $MsysHome ".vault")
		)
	}
	$target = $candidates | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -First 1

	if ($target) {
		if ($Status) {
			_ui_step "Status do Universal Vault em: $target..."
			git -C $target status -s -b
			return
		}
		if ($Keys) {
			_ui_step "Sincronizando chaves SSH do Vault..."
			if (Get-Command "vault-keys" -ErrorAction SilentlyContinue) { vault-keys }
			else { _ui_warn "vault-keys indisponível" }
			return
		}
		if ($Perms) {
			_ui_step "Auto-curando permissões do Vault..."
			if (Get-Command "vault-perms" -ErrorAction SilentlyContinue) { vault-perms $target }
			else { _ui_warn "vault-perms indisponível" }
			return
		}
		if ($DryRun) {
			_ui_step "[DRY-RUN] Atualização do Universal Vault em: $target..."
			_ui_sub "git -C $target pull --ff-only"
			return
		}
		_ui_step "Atualizando Universal Vault em: $target..."
		_Invoke-GitPullResilient $target -CleanProd | Out-Null
		$vaultScript = Join-Path $target "vault.ps1"
		if (Test-Path $vaultScript) {
			_ui_sub "Recarregando variáveis e chaves de segurança..."
			. $vaultScript
		}
		if ($env:LOCALAPPDATA) {
			Remove-Item ([System.IO.Path]::Combine($env:LOCALAPPDATA, 'shell\ssh_keys_sig')) -Force -ErrorAction SilentlyContinue
		}
		if (Get-Command "vault-perms" -ErrorAction SilentlyContinue) { vault-perms $target *>$null }
		if (Get-Command "vault-keys" -ErrorAction SilentlyContinue) { vault-keys *>$null }
		_ui_ok "Universal Vault atualizado com sucesso!"
	} else {
		_ui_info "Repositório do Vault não encontrado."
	}
}

function _Unblock-PowerShellScript([string]$PathValue) {
	if (-not $PathValue -or -not (Test-Path -LiteralPath $PathValue)) { return }
	if ($PathValue -match '\.ps(1|m1|d1)$') {
		Unblock-File -LiteralPath $PathValue -ErrorAction SilentlyContinue
	}
}

function _Ensure-PowerShellExecutionPolicy {
	try {
		$current = Get-ExecutionPolicy -Scope CurrentUser -ErrorAction SilentlyContinue
		if ($current -ne "Bypass") {
			Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy Bypass -Force -ErrorAction SilentlyContinue
		}
	} catch {
	}
}

function _Sync-PhysicalFile([string]$Src, [string]$Dst) {
	if (-not (Test-Path $Src)) { return $false }
	_Unblock-PowerShellScript $Src
	if (Test-Path $Dst) {
		$item = Get-Item $Dst -Force -ErrorAction SilentlyContinue
		if ($item -and ($item.LinkType -or ($item.FullName -eq (Get-Item $Src -Force).FullName))) {
			_Unblock-PowerShellScript $Dst
			return $false
		}
	}
	$parent = Split-Path $Dst
	if ($parent -and -not (Test-Path $parent)) {
		New-Item -ItemType Directory -Path $parent -Force -ErrorAction SilentlyContinue | Out-Null
	}
	Copy-Item $Src $Dst -Force -ErrorAction SilentlyContinue
	_Unblock-PowerShellScript $Dst
	return $true
}

function Update-Shell {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Update-Shell [-Status] [-DryRun] [-Help] (alias: upsh)

Atualiza o repositório Universal Shell via git pull.

Parâmetros:
  -Status, -s        Audita o status do repositório Git local sem puxar
  -DryRun, -n        Simula a sincronização sem efetuar pull
  -Help, -h          Exibe esta ajuda
"@
		return
	}
	$candidates = @(
		$env:SHELL_REPO_DIR,
		(Join-Path $HOME ".local\share\shell"),
		(Join-Path $HOME ".config\shell"),
		(Join-Path $HOME ".shell"),
		"C:\Program Files\Shell"
	)
	if ($MsysHome) {
		$candidates += @(
			(Join-Path $MsysHome ".local\share\shell"),
			(Join-Path $MsysHome ".config\shell"),
			(Join-Path $MsysHome ".shell")
		)
	}
	$target = $candidates | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -First 1

	if ($target) {
		if ($Status) {
			_ui_step "Status do Universal Shell em: $target..."
			git -C $target status -s -b
			return
		}
		if ($DryRun) {
			_ui_step "[DRY-RUN] Atualização do Universal Shell em: $target..."
			_ui_sub "git -C $target pull --ff-only"
			return
		}
		_ui_step "Atualizando Universal Shell em: $target..."
		_Invoke-GitPullResilient $target -CleanProd | Out-Null
		$pwshDir = Join-Path $target "target\windows\powershell"
		$pwshScript = Join-Path $pwshDir "profile.ps1"
		$pwshVisual = Join-Path $pwshDir "Microsoft.PowerShell_profile.ps1"
		_Ensure-PowerShellExecutionPolicy
		if (Test-Path $pwshScript) {
			_Unblock-PowerShellScript $pwshScript
			_Unblock-PowerShellScript $pwshVisual
			_ui_sub "Recarregando perfis e funções do Universal Shell..."
			. $pwshScript
			if (Test-Path $pwshVisual) { . $pwshVisual }

			$pwshDirs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
			if ($PROFILE) {
				$profDir = Split-Path $PROFILE
				if ($profDir -and (Test-Path $profDir)) { $null = $pwshDirs.Add($profDir) }
			}
			foreach ($baseDoc in @(
				(Join-Path $HOME "OneDrive\Documentos"),
				(Join-Path $HOME "OneDrive\Documents"),
				(Join-Path $HOME "Documentos"),
				(Join-Path $HOME "Documents")
			)) {
				foreach ($sub in @("PowerShell", "WindowsPowerShell")) {
					$candDir = Join-Path $baseDoc $sub
					if (Test-Path $candDir) { $null = $pwshDirs.Add($candDir) }
				}
			}
			foreach ($pDir in $pwshDirs) {
				$synced = $false
				if (_Sync-PhysicalFile $pwshScript (Join-Path $pDir "profile.ps1")) { $synced = $true }
				if (_Sync-PhysicalFile $pwshVisual (Join-Path $pDir "Microsoft.PowerShell_profile.ps1")) { $synced = $true }
				if ($synced) {
					_ui_sub "Sincronizados perfis físicos PowerShell em: $pDir"
				}
			}

			if ($env:APPDATA) {
				$appNu = Join-Path $env:APPDATA "nushell"
				$nuSrc = Join-Path $target "target\windows\nushell"
				if ((Test-Path $appNu) -and (Test-Path $nuSrc)) {
					$nuSynced = $false
					foreach ($f in @("config.nu", "env.nu")) {
						if (_Sync-PhysicalFile (Join-Path $nuSrc $f) (Join-Path $appNu $f)) { $nuSynced = $true }
					}
					if ($nuSynced) {
						_ui_sub "Sincronizados perfis físicos NuShell em: $appNu"
					}
				}
			}
			if ($env:LOCALAPPDATA) {
				$appClink = Join-Path $env:LOCALAPPDATA "clink"
				$cmdSrc = Join-Path $target "target\windows\cmd"
				if ((Test-Path $appClink) -and (Test-Path $cmdSrc)) {
					$clinkSynced = $false
					foreach ($f in @("profile.lua", "profile.cmd")) {
						if (_Sync-PhysicalFile (Join-Path $cmdSrc $f) (Join-Path $appClink $f)) { $clinkSynced = $true }
					}
					if ($clinkSynced) {
						_ui_sub "Sincronizados perfis físicos Clink em: $appClink"
					}
				}
				$winUserHome = if ($env:USERPROFILE) { $env:USERPROFILE } else { $HOME }
				if ((Test-Path $cmdSrc) -and $winUserHome) {
					foreach ($f in @("profile.cmd", "autorun.cmd")) {
						$null = _Sync-PhysicalFile (Join-Path $cmdSrc $f) (Join-Path $winUserHome $f)
					}
				}
			}
		}
		_ui_ok "Universal Shell atualizado com sucesso!"
	} else {
		_ui_info "Repositório do Shell não encontrado."
	}
}

function Reinstall-Shell {
	_ui_step "Recarregando ambiente do PowerShell..."
	_Ensure-PowerShellExecutionPolicy
	if ($PROFILE) {
		_Unblock-PowerShellScript $PROFILE
		if ($PROFILE.CurrentUserAllHosts) { _Unblock-PowerShellScript $PROFILE.CurrentUserAllHosts }
	}
	if ($env:SHELL_REPO_DIR) {
		_Unblock-PowerShellScript (Join-Path $env:SHELL_REPO_DIR "target\windows\powershell\profile.ps1")
		_Unblock-PowerShellScript (Join-Path $env:SHELL_REPO_DIR "target\windows\powershell\Microsoft.PowerShell_profile.ps1")
	}
	$global:_ShellCoreLoaded = $false
	if ($PROFILE -and (Test-Path $PROFILE)) {
		. $PROFILE
	} elseif ($env:SHELL_REPO_DIR -and (Test-Path (Join-Path $env:SHELL_REPO_DIR "target\windows\powershell\profile.ps1"))) {
		. (Join-Path $env:SHELL_REPO_DIR "target\windows\powershell\profile.ps1")
	}
	_ui_ok "PowerShell recarregado com sucesso!"
}

function Bench-Shell {
	_ui_step "Medindo tempo de inicialização do PowerShell..."
	$pwshExe = if (Get-Command pwsh -ErrorAction SilentlyContinue) { "pwsh" } else { "powershell" }
	$sw = [System.Diagnostics.Stopwatch]::StartNew()
	& $pwshExe -NoProfile -Command "exit"
	$sw.Stop()
	_ui_ok "Latência de boot limpo: $($sw.ElapsedMilliseconds) ms"
}

function Clean-Cache {
	_ui_step "Limpando caches temporários do Shell..."
	if ($env:LOCALAPPDATA) {
		$tempDir = [System.IO.Path]::Combine($env:LOCALAPPDATA, 'Temp')
		if ([System.IO.Directory]::Exists($tempDir)) {
			Get-ChildItem -Path $tempDir -Filter "*shell*" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
		}
		$shellCacheDir = [System.IO.Path]::Combine($env:LOCALAPPDATA, 'shell')
		if ([System.IO.Directory]::Exists($shellCacheDir)) {
			Get-ChildItem -Path $shellCacheDir -Filter "zoxide_init.ps1*" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
		}
	}
	_ui_ok "Cache do Universal Shell limpo com sucesso!"
}

function Update-Wifi {
	_ui_step "Auditando interfaces e perfis de rede sem fio..."
	netsh wlan show interfaces
	_ui_ok "Status de WiFi verificado com sucesso!"
}

function Update-Network {
	_ui_step "Auditando configurações e adaptadores de rede..."
	Get-NetAdapter | Format-Table -AutoSize
	_ui_ok "Rede verificada com sucesso!"
}

function Switch-Network {
	param(
		[Parameter(Position = 0)]
		[string]$Target = "status",
		[Parameter(Position = 1)]
		[string]$Index = "",
		[alias("f")][switch]$Force
	)
	if ($Target -in @("-h", "--help") -or $Index -in @("-h", "--help")) {
		Write-Host "Uso: net-switch [opções] <alvo|auto|status> [índice]"
		Write-Host "Aliases: net-use, nsw, netsw, nuse, use-{auto,eth,wifi,usb}, sw-{auto,eth,wifi,usb}"
		Write-Host ""
		Write-Host "Alvos Universais (auto-detecção por categoria):"
		Write-Host "  status           Exibe rotas default IPv4/IPv6, adaptadores ativos e DNS"
		Write-Host "  auto             Restaura AutomaticMetric nativo do Windows em todos os adaptadores"
		Write-Host "  eth [N]          Prioriza Ethernet cabeada (InterfaceMetric 5)"
		Write-Host "  wifi [N]         Prioriza adaptador Wi-Fi disponível (InterfaceMetric 5)"
		Write-Host "  usb [N]          Prioriza tethering USB / celular (InterfaceMetric 5)"
		Write-Host ""
		Write-Host "Alvos Específicos:"
		Write-Host "  wlan [N]         Força adaptador Wi-Fi nativo"
		Write-Host "  <interface> [N]  Nome ou descrição parcial do adaptador (com índice 0-based opcional)"
		Write-Host ""
		Write-Host "Opções:"
		Write-Host "  -f, --force      Reservado para compatibilidade multi-SO"
		Write-Host "  -h, --help       Exibe esta ajuda"
		return
	}
	if ($Target -eq "-f" -or $Target -eq "--force") {
		$Target = if ($Index) { $Index } else { "status" }
		$Index = ""
	}
	$upAdapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq "Up" })
	if ([string]::IsNullOrWhiteSpace($Target) -or $Target -eq "status") {
		_ui_step "Estado atual das interfaces e rotas (Windows)..."
		Get-NetRoute -DestinationPrefix "0.0.0.0/0", "::/0" -ErrorAction SilentlyContinue |
			Select-Object AddressFamily, InterfaceAlias, NextHop, RouteMetric |
			Format-Table -AutoSize
		$upAdapters |
			Select-Object Name, InterfaceDescription, ifIndex, LinkSpeed |
			Format-Table -AutoSize
		Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
			Where-Object { $_.ServerAddresses } |
			Select-Object InterfaceAlias, ServerAddresses |
			Format-Table -AutoSize
		return
	}
	if ($Target.ToLowerInvariant() -eq "wifibox") {
		_ui_err "'wifibox' é exclusivo do FreeBSD; use 'wifi' neste sistema."
		return
	}
	$idx = 0
	if (-not [string]::IsNullOrWhiteSpace($Index) -and $Index -match '^\d+$') {
		$idx = [int]$Index
	}
	try {
		if ($Target -eq "auto") {
			_ui_step "Restaurando métrica automática nas interfaces ativas..."
			foreach ($adapter in $upAdapters) {
				Set-NetIPInterface -InterfaceIndex $adapter.ifIndex -AutomaticMetric Enabled -ErrorAction Stop
			}
			Clear-DnsClientCache
			_ui_ok "Métricas automáticas restauradas com sucesso!"
			return
		}
		$candidates = @()
		switch ($Target.ToLowerInvariant()) {
			"usb" {
				$candidates = @($upAdapters | Where-Object {
					($_.InterfaceDescription -match "USB|RNDIS|Apple|Android|Remote NDIS|CDC") -or
					($_.Name -match "USB|Celular|Tether")
				})
			}
			"eth" {
				$candidates = @($upAdapters | Where-Object {
					($_.InterfaceDescription -notmatch "Wi-Fi|Wireless|802\.11|USB|RNDIS|Virtual|Bluetooth|Loopback|Hyper-V|TAP|VPN|WAN Miniport") -and
					($_.Name -notmatch "Wi-Fi|WLAN|Bluetooth|Loopback|vEthernet")
				})
			}
			{ $_ -in @("wifi", "wlan") } {
				$candidates = @($upAdapters | Where-Object {
					($_.InterfaceDescription -match "Wi-Fi|Wireless|802\.11|WLAN") -or
					($_.Name -match "Wi-Fi|WLAN")
				})
			}
			default {
				$pattern = if ($Index -and $Index -notmatch '^\d+$') { "*$Target*$Index*" } else { "*$Target*" }
				$candidates = @($upAdapters | Where-Object {
					($_.Name -like $pattern) -or ($_.InterfaceDescription -like $pattern)
				})
			}
		}
		$chosen = if ($idx -lt $candidates.Count) { $candidates[$idx] } else { $null }
		if (-not $chosen) {
			_ui_err "Interface correspondente a '$Target' não encontrada entre adaptadores ativos."
			return
		}
		_ui_step "Priorizando adaptador '$($chosen.Name)' (InterfaceMetric 5)..."
		foreach ($adapter in $upAdapters) {
			$metric = if ($adapter.ifIndex -eq $chosen.ifIndex) { 5 } else { 500 }
			Set-NetIPInterface -InterfaceIndex $adapter.ifIndex -AutomaticMetric Disabled -InterfaceMetric $metric -ErrorAction Stop
		}
		Clear-DnsClientCache
		_ui_ok "Adaptador '$($chosen.Name)' definido como saída prioritária!"
	} catch [System.UnauthorizedAccessException], [Microsoft.Management.Infrastructure.CimException] {
		_ui_warn "Requer privilégios de Administrador para alterar métricas de rede (execute via 'admin')."
	} catch {
		_ui_err "Falha ao alternar adaptador de rede: $($_.Exception.Message)"
	}
}

function Use-NetworkUsb { Switch-Network "usb" @args }
function Use-NetworkEth { Switch-Network "eth" @args }
function Use-NetworkWifi { Switch-Network "wifi" @args }
function Use-NetworkAuto { Switch-Network "auto" @args }

function Update-System {
	_ui_step "Atualizando gerenciadores de pacotes do sistema..."
	$found = $false
	if (Get-Command winget -ErrorAction SilentlyContinue) { Update-Winget; $found = $true }
	if (Get-Command scoop -ErrorAction SilentlyContinue)  { Update-Scoop; $found = $true }
	if (Get-Command choco -ErrorAction SilentlyContinue)  { Update-Choco; $found = $true }
	if (-not $found) {
		_ui_warn "Nenhum gerenciador de pacotes suportado (winget, scoop, choco) encontrado no sistema."
		return
	}
	_ui_ok "Atualização de pacotes do sistema concluída!"
}

function Clean-System {
	param(
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Clean-System [-Help] (alias: cleansys, sysclean, syscls, clean-system, clear-system, clearsys)

Limpeza de caches de pacotes e dependências obsoletas no Windows.
"@
		return
	}
	_ui_step "Executando limpeza de pacotes e caches do sistema..."
	if (Get-Command scoop -ErrorAction SilentlyContinue) {
		_ui_sub "Limpando cache de instaladores do Scoop..."
		scoop cache rm * 2>$null
		scoop cleanup * 2>$null
	}
	if (Get-Command choco -ErrorAction SilentlyContinue) {
		_ui_sub "Limpando cache temporário do Chocolatey..."
		powershell -NoProfile -Command "Start-Process choco -ArgumentList 'cache remove' -Verb RunAs -Wait" 2>$null
	}
	_ui_ok "Limpeza do sistema concluída!"
}

function Update-Agy {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Update-Agy [-Status] [-DryRun] [-Help] (alias: upagy)

Atualiza o binário do Antigravity CLI (agy update).

Parâmetros:
  -Status, -s        Exibe a versão atual e o caminho do binário
  -DryRun, -n        Simula o comando de atualização sem executá-lo
  -Help, -h          Exibe esta ajuda
"@
		return
	}
	$agyCmd = Get-Command agy -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
	if (-not $agyCmd) {
		_ui_err "Antigravity CLI (agy) não encontrado no sistema."
		return
	}
	$agyBin = $agyCmd.Source
	if ($Status) {
		$ver = (& $agyBin --version 2>$null | Select-Object -First 1)
		if (-not $ver) { $ver = "versão desconhecida" }
		_ui_ok "Antigravity CLI (agy): $ver ($agyBin)"
		return
	}
	if ($DryRun) {
		_ui_sub "[DRY-RUN] $agyBin update"
		return
	}
	_ui_step "Atualizando Antigravity CLI ($agyBin)..."
	& $agyBin update
	if ($LASTEXITCODE -eq 0) {
		_ui_ok "Antigravity CLI (agy) atualizado com sucesso!"
	} else {
		_ui_err "Falha ao atualizar Antigravity CLI (código $LASTEXITCODE)."
	}
}

function Update-Wsl {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Update-Wsl [-Status] [-DryRun] [-Help] (alias: upwsl, update-wsl)

Atualiza o kernel e runtime do Windows Subsystem for Linux (wsl --update).

Parâmetros:
  -Status, -s        Exibe a versão do WSL e as distros instaladas
  -DryRun, -n        Simula o comando de atualização sem executá-lo
  -Help, -h          Exibe esta ajuda
"@
		return
	}
	$wslCmd = Get-Command wsl.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
	if (-not $wslCmd) {
		_ui_err "WSL (wsl.exe) não encontrado no sistema."
		return
	}
	$wslBin = $wslCmd.Source
	if ($Status) {
		_ui_step "Status do WSL ($wslBin)..."
		& $wslBin --version 2>$null
		& $wslBin -l -v 2>$null
		return
	}
	if ($DryRun) {
		_ui_sub "[DRY-RUN] $wslBin --update"
		return
	}
	_ui_step "Atualizando WSL ($wslBin --update)..."
	& $wslBin --update
	if ($LASTEXITCODE -eq 0) {
		_ui_ok "WSL atualizado com sucesso!"
	} else {
		_ui_err "Falha ao atualizar WSL (código $LASTEXITCODE)."
	}
}

function Update-Setup {
	param(
		[alias("s")][switch]$Status,
		[alias("d")][switch]$Doctor,
		[alias("n")][switch]$DryRun,
		[switch]$Install,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Update-Setup [-Status] [-Doctor] [-DryRun] [-Install] [-Help] (alias: upstp, upsetup)

Atualiza o clone local do Universal Setup via git pull sem executar receitas.
"@
		return
	}
	$candidates = @(
		$env:SETUP_DIR,
		(Join-Path $HOME ".local\share\setup"),
		(Join-Path $HOME ".config\setup"),
		(Join-Path $HOME ".setup")
	)
	if ($MsysHome) {
		$candidates += @(
			(Join-Path $MsysHome ".local\share\setup"),
			(Join-Path $MsysHome ".config\setup"),
			(Join-Path $MsysHome ".setup")
		)
	}
	$target = $candidates | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -First 1

	if (-not $target) {
		if ($Install) {
			$dest = Join-Path $HOME ".local\share\setup"
			New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
			_ui_step "Clonando Universal Setup em $dest..."
			$ghCmd = Get-Command gh -ErrorAction SilentlyContinue
			if ($ghCmd) {
				& $ghCmd.Source repo clone "GabrielFrigo4/setup" $dest
			} else {
				git clone "https://github.com/GabrielFrigo4/setup.git" $dest
			}
			_ui_ok "Universal Setup clonado em $dest!"
			return
		}
		_ui_info "Repositório do Setup não encontrado."
		return
	}
	if ($Status) {
		_ui_step "Status do Universal Setup em: $target..."
		git -C $target status -s -b
		return
	}
	if ($DryRun) {
		_ui_sub "[DRY-RUN] git -C $target pull --ff-only"
		return
	}
	if ($Doctor) {
		$sh = Get-Msys2Shell
		if ($sh) {
			$targetPosix = ($target -replace '\\', '/')
			if ($targetPosix -match '^[A-Za-z]:') {
				$targetPosix = "/" + $targetPosix.Substring(0, 1).ToLower() + $targetPosix.Substring(2)
			}
			& $sh -c "SETUP_DIR='$targetPosix' sh '$targetPosix/setup.sh' doctor"
		} else {
			_ui_warn "Ambiente MSYS2/POSIX não encontrado para setup.sh doctor."
		}
		return
	}
	_ui_step "Atualizando Universal Setup em: $target..."
	_Invoke-GitPullResilient $target -CleanProd | Out-Null
	_ui_ok "Universal Setup atualizado com sucesso!"
}

function Invoke-Setup {
	param([parameter(ValueFromRemainingArguments=$true)][string[]]$Args)
	$candidates = @(
		$env:SETUP_DIR,
		(Join-Path $HOME ".local\share\setup"),
		(Join-Path $HOME ".config\setup"),
		(Join-Path $HOME ".setup")
	)
	if ($MsysHome) {
		$candidates += (Join-Path $MsysHome ".local\share\setup")
	}
	$target = $candidates | Where-Object { $_ -and (Test-Path (Join-Path $_ "setup.sh")) } | Select-Object -First 1
	if (-not $target) {
		Update-Setup -Install
		$target = Join-Path $HOME ".local\share\setup"
	}
	$sh = Get-Msys2Shell
	if ($sh) {
		$argStr = ($Args | ForEach-Object { "'$($_ -replace "'", "'\''")'" }) -join " "
		$targetPosix = ($target -replace '\\', '/')
		if ($targetPosix -match '^[A-Za-z]:') {
			$targetPosix = "/" + $targetPosix.Substring(0, 1).ToLower() + $targetPosix.Substring(2)
		}
		& $sh -c "SETUP_DIR='$targetPosix' sh '$targetPosix/setup.sh' $argStr"
	} else {
		_ui_warn "Ambiente MSYS2/POSIX shell não detectado para setup.sh."
	}
}

function Update-All {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("h")][switch]$Help
	)
	if ($Help) {
		Write-Host @"
Uso: Update-All [-Status] [-DryRun] [-Help] (alias: upall, u)

Atualização geral e coordenada do ecossistema e gerenciadores de pacotes do sistema.

Parâmetros:
  -Status, -s        Executa auditoria e diagnóstico geral sem atualizar
  -DryRun, -n        Simula a atualização de todos os componentes
  -Help, -h          Exibe esta ajuda
"@
		return
	}
	$hasAgy = [bool](Get-Command agy -CommandType Application -ErrorAction SilentlyContinue)
	$hasWsl = [bool](Get-Command wsl.exe -CommandType Application -ErrorAction SilentlyContinue)
	$setupCandidates = @($env:SETUP_DIR, (Join-Path $HOME ".local\share\setup"), (Join-Path $HOME ".config\setup"), (Join-Path $HOME ".setup"))
	if ($MsysHome) { $setupCandidates += (Join-Path $MsysHome ".local\share\setup") }
	$hasSetup = [bool]($setupCandidates | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -First 1)
	if ($Status) {
		_ui_banner "Status Global do Ecossistema"
		if ($hasSetup) { Update-Setup -Status }
		Update-Profile -Status
		Update-Vault -Status
		Update-Shell -Status
		Update-Editors -Status
		if ($hasAgy) { Update-Agy -Status }
		if ($hasWsl) { Update-Wsl -Status }
		_ui_banner "Verificação de Status Concluída"
		return
	}
	if ($DryRun) {
		_ui_banner "Simulação Global do Ecossistema (Dry-Run)"
		if ($hasSetup) { Update-Setup -DryRun }
		Update-Profile -DryRun
		Update-Vault -DryRun
		Update-Shell -DryRun
		Update-Editors -DryRun
		if ($hasAgy) { Update-Agy -DryRun }
		if ($hasWsl) { Update-Wsl -DryRun }
		_ui_banner "Simulação Concluída"
		return
	}
	_ui_banner "Atualização Global do Ecossistema e Sistema"
	Update-System
	if ($hasSetup) { Update-Setup }
	Update-Profile
	Update-Vault
	Update-Shell
	Update-Editors
	if ($hasAgy) { Update-Agy }
	if ($hasWsl) { Update-Wsl }
	Clean-System
	_ui_banner "Atualização Global Concluída com Sucesso"
}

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
Set-Alias "upagy" "Update-Agy" -Force -Option AllScope
Set-Alias "upwsl" "Update-Wsl" -Force -Option AllScope
Set-Alias "upsh" "Update-Shell" -Force -Option AllScope
Set-Alias "upmod" "Update-Module" -Force -Option AllScope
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
		$tcp = New-Object System.Net.Sockets.TcpClient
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
		Start-Process -FilePath "powershell.exe"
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

function _Mkar-Fail([string]$message) {
	_ui_err $message
	$global:LASTEXITCODE = 1
}

function _Extract-PrintHelp {
	Write-Host @"
Uso: extract-archive [opções] <arquivo> [arquivo...]
     extract [opções] <arquivo> [arquivo...]
     x [opções] <arquivo> [arquivo...]

Descompacta arquivos .zip, .tar, .tar.gz/.tgz, .tar.xz/.txz, .tar.bz2/.tbz2,
.tar.zst/.tzst, .tar.lz4/.tlz4, .tar.br/.tbr, .tar.lz/.tlz, .tar.lzma,
.tar.lzo/.tlzo, .tar.Z, streams (.gz, .bz2, .xz, .zst, .lz4, .br, .lz,
.lzma, .lzo, .Z), .7z e .rar com cascata automática de fallbacks.

Opções:
  -C, --directory <dir>  Diretório de destino (padrão: diretório atual)
  -q, --quiet            Reduz saída informativa no sucesso
  -h, --help             Exibe esta ajuda
"@
}

function _Extract-TryDotNetZip([string]$archiveFile, [string]$destDir) {
	try {
		Add-Type -AssemblyName System.IO.Compression -ErrorAction Stop
		Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
		$destFull = [System.IO.Path]::GetFullPath($destDir).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
		$zip = [System.IO.Compression.ZipFile]::OpenRead($archiveFile)
		try {
			foreach ($entry in $zip.Entries) {
				$rel = $entry.FullName.Replace('/', [System.IO.Path]::DirectorySeparatorChar)
				$targetPath = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($destDir, $rel))
				if (-not $targetPath.StartsWith($destFull, [System.StringComparison]::OrdinalIgnoreCase)) {
					return $false
				}
				if ($entry.FullName.EndsWith("/") -or $entry.FullName.EndsWith("\")) {
					[System.IO.Directory]::CreateDirectory($targetPath) | Out-Null
					continue
				}
				$parentDir = [System.IO.Path]::GetDirectoryName($targetPath)
				if ($parentDir -and -not [System.IO.Directory]::Exists($parentDir)) {
					[System.IO.Directory]::CreateDirectory($parentDir) | Out-Null
				}
				$inStream = $entry.Open()
				try {
					$outStream = [System.IO.File]::Create($targetPath)
					try {
						$inStream.CopyTo($outStream)
					} finally {
						$outStream.Dispose()
					}
				} finally {
					$inStream.Dispose()
				}
			}
		} finally {
			$zip.Dispose()
		}
		return $true
	} catch {
		return $false
	}
}

function _Extract-TryDotNetGunzip([string]$inputFile, [string]$outputFile) {
	if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	try {
		$inStream = [System.IO.File]::OpenRead($inputFile)
		try {
			$gzStream = New-Object System.IO.Compression.GZipStream($inStream, [System.IO.Compression.CompressionMode]::Decompress)
			try {
				$outStream = [System.IO.File]::Create($outputFile)
				try {
					$gzStream.CopyTo($outStream)
				} finally {
					$outStream.Dispose()
				}
			} finally {
				$gzStream.Dispose()
			}
		} finally {
			$inStream.Dispose()
		}
		return [System.IO.File]::Exists($outputFile)
	} catch {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		return $false
	}
}

function _Extract-TryTarUnpack([string]$tarFile, [string]$destDir, [string[]]$extraFlags) {
	$tarExe = _Mkar-FindTool @("bsdtar", "tar.exe", "tar")
	if (-not $tarExe) { return $false }
	$argsList = @()
	if ($extraFlags) { $argsList += $extraFlags }
	$argsList += @("-xf", $tarFile, "-C", $destDir)
	& $tarExe @argsList 2>$null
	return ($LASTEXITCODE -eq 0)
}

function _Extract-TrySevenZip([string]$archiveFile, [string]$destDir) {
	$sevenZip = _Mkar-FindTool @("7zz", "7z", "7za")
	if (-not $sevenZip) { return $false }
	& $sevenZip x -y "-o$destDir" $archiveFile >$null 2>&1
	return ($LASTEXITCODE -eq 0)
}

function _Extract-PythonArchive([string]$kind, [string]$srcFile, [string]$destDir, [string]$outName) {
	$py = _Mkar-FindPython
	if (-not $py) { return $false }
	$code = @'
import bz2, gzip, io, lzma, os, re, shutil, sys, tarfile, zipfile
from pathlib import Path, PurePosixPath

kind, src_path, dest_dir, out_name = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

def is_unsafe(member_name):
    norm = member_name.replace("\\", "/")
    if norm.startswith("/") or re.match(r"^[A-Za-z]:", norm):
        return True
    return ".." in PurePosixPath(norm).parts

def decompress_payload(stream_kind, path_str):
    if stream_kind == "gz":
        with gzip.open(path_str, "rb") as fp: return fp.read()
    if stream_kind == "bz2":
        with bz2.open(path_str, "rb") as fp: return fp.read()
    if stream_kind == "xz":
        with lzma.open(path_str, "rb", format=lzma.FORMAT_XZ) as fp: return fp.read()
    if stream_kind == "lzma":
        with lzma.open(path_str, "rb", format=lzma.FORMAT_AUTO) as fp: return fp.read()
    raw = Path(path_str).read_bytes()
    if stream_kind == "br":
        for mod_name in ("brotli", "brotlicffi"):
            try: return __import__(mod_name).decompress(raw)
            except Exception: pass
        raise RuntimeError("brotli unavailable")
    if stream_kind == "zst":
        try:
            from compression import zstd as std_zstd
            return std_zstd.decompress(raw)
        except Exception:
            import zstandard
            return zstandard.ZstdDecompressor().stream_reader(io.BytesIO(raw)).read()
    if stream_kind == "lz4":
        import lz4.frame
        return lz4.frame.decompress(raw)
    raise RuntimeError("unsupported")

def unpack_tar(tf, dest_root):
    for m in tf.getmembers():
        if is_unsafe(m.name): raise RuntimeError(m.name)
    for m in tf.getmembers():
        target = dest_root / PurePosixPath(m.name.replace("\\", "/"))
        if m.isdir():
            target.mkdir(parents=True, exist_ok=True)
        elif m.isfile():
            target.parent.mkdir(parents=True, exist_ok=True)
            ex = tf.extractfile(m)
            if ex is not None:
                with open(target, "wb") as out_fp: shutil.copyfileobj(ex, out_fp)

dest_root = Path(dest_dir).resolve()
dest_root.mkdir(parents=True, exist_ok=True)
if kind == "zip":
    with zipfile.ZipFile(src_path, "r") as zf:
        for info in zf.infolist():
            if is_unsafe(info.filename): raise RuntimeError(info.filename)
            target = dest_root / PurePosixPath(info.filename.replace("\\", "/"))
            if info.is_dir():
                target.mkdir(parents=True, exist_ok=True)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(info, "r") as s, open(target, "wb") as d: shutil.copyfileobj(s, d)
elif kind == "tar":
    with tarfile.open(src_path, "r:") as tf: unpack_tar(tf, dest_root)
elif kind.startswith("tar:"):
    data = decompress_payload(kind.split(":", 1)[1], src_path)
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:") as tf: unpack_tar(tf, dest_root)
elif kind.startswith("stream:"):
    data = decompress_payload(kind.split(":", 1)[1], src_path)
    (dest_root / out_name).write_bytes(data)
else:
    sys.exit(1)
'@
	$allArgs = $py.Prefix + @("-c", $code, $kind, $srcFile, $destDir, $outName)
	& $py.Exe @allArgs 2>$null
	return ($LASTEXITCODE -eq 0)
}

function _Extract-DecompressStream([string]$kind, [string]$srcFile, [string]$outFile) {
	$candidates = switch ($kind) {
		"gz"   { @( @{ Bin = "pigz"; Args = @("-dc") }, @{ Bin = "gzip"; Args = @("-dc") } ) }
		"bz2"  { @( @{ Bin = "pbzip2"; Args = @("-dc") }, @{ Bin = "lbzip2"; Args = @("-dc") }, @{ Bin = "bzip2"; Args = @("-dc") } ) }
		"xz"   { @( @{ Bin = "xz"; Args = @("-dc") } ) }
		"zst"  { @( @{ Bin = "zstd"; Args = @("-dc") }, @{ Bin = "unzstd"; Args = @("-c") } ) }
		"lz4"  { @( @{ Bin = "lz4"; Args = @("-dc") }, @{ Bin = "unlz4"; Args = @("-c") } ) }
		"br"   { @( @{ Bin = "brotli"; Args = @("-dc") } ) }
		"lz"   { @( @{ Bin = "plzip"; Args = @("-dc") }, @{ Bin = "lzip"; Args = @("-dc") } ) }
		"lzma" { @( @{ Bin = "lzma"; Args = @("-dc") }, @{ Bin = "xz"; Args = @("--format=lzma", "-dc") } ) }
		"lzo"  { @( @{ Bin = "lzop"; Args = @("-dc") } ) }
		"Z"    { @( @{ Bin = "uncompress"; Args = @("-c") }, @{ Bin = "gzip"; Args = @("-dc") } ) }
		default { @() }
	}
	foreach ($step in $candidates) {
		$binPath = _Mkar-FindTool @($step.Bin)
		if ($binPath -and (_Mkar-InvokeStreamCompressor $binPath $step.Args $srcFile $outFile)) {
			return $true
		}
	}
	if ($kind -eq "gz" -and (_Extract-TryDotNetGunzip $srcFile $outFile)) {
		return $true
	}
	return $false
}

function _Extract-TarCompressed([string]$kind, [string]$srcFile, [string]$destDir) {
	$nativeFlag = switch ($kind) {
		"gz"  { @("-z") }
		"bz2" { @("-j") }
		"xz"  { @("-J") }
		"Z"   { @("-Z") }
		default { @() }
	}
	if (_Extract-TryTarUnpack $srcFile $destDir $nativeFlag) { return $true }
	if ($nativeFlag.Count -gt 0 -and (_Extract-TryTarUnpack $srcFile $destDir @())) { return $true }

	$workDir = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "extar_" + [System.Guid]::NewGuid().ToString("N"))
	[System.IO.Directory]::CreateDirectory($workDir) | Out-Null
	try {
		$tmpTar = [System.IO.Path]::Combine($workDir, "payload.tar")
		if (_Extract-DecompressStream $kind $srcFile $tmpTar) {
			if (_Extract-TryTarUnpack $tmpTar $destDir @()) { return $true }
			if (_Extract-PythonArchive "tar" $tmpTar $destDir "") { return $true }
		}
	} finally {
		if ([System.IO.Directory]::Exists($workDir)) {
			Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
		}
	}

	if (_Extract-PythonArchive "tar:$kind" $srcFile $destDir "") { return $true }
	return $false
}

function _Extract-SingleFile([string]$file, [string]$destDir, [bool]$quiet) {
	if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
		_Mkar-Fail "Arquivo '$file' não encontrado."
		return $false
	}
	$fullFile = (Resolve-Path -LiteralPath $file).ProviderPath
	$lower = $fullFile.ToLowerInvariant()
	$baseName = [System.IO.Path]::GetFileName($fullFile)
	$ok = $false

	if ($lower.EndsWith(".zip")) {
		if (_Extract-TryDotNetZip $fullFile $destDir) { $ok = $true }
		elseif (_Extract-TryTarUnpack $fullFile $destDir @()) { $ok = $true }
		elseif (_Extract-TrySevenZip $fullFile $destDir) { $ok = $true }
		elseif (_Extract-PythonArchive "zip" $fullFile $destDir "") { $ok = $true }
		else {
			try {
				Expand-Archive -LiteralPath $fullFile -DestinationPath $destDir -Force -ErrorAction Stop
				$ok = $true
			} catch {
			}
		}
	} elseif ($lower.EndsWith(".tar.gz") -or $lower.EndsWith(".tgz")) {
		$ok = _Extract-TarCompressed "gz" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.bz2") -or $lower.EndsWith(".tbz2")) {
		$ok = _Extract-TarCompressed "bz2" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.xz") -or $lower.EndsWith(".txz")) {
		$ok = _Extract-TarCompressed "xz" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.zst") -or $lower.EndsWith(".tzst")) {
		$ok = _Extract-TarCompressed "zst" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.lz4") -or $lower.EndsWith(".tlz4")) {
		$ok = _Extract-TarCompressed "lz4" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.br") -or $lower.EndsWith(".tbr")) {
		$ok = _Extract-TarCompressed "br" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.lz") -or $lower.EndsWith(".tlz")) {
		$ok = _Extract-TarCompressed "lz" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.lzma")) {
		$ok = _Extract-TarCompressed "lzma" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar.lzo") -or $lower.EndsWith(".tlzo")) {
		$ok = _Extract-TarCompressed "lzo" $fullFile $destDir
	} elseif ($fullFile.EndsWith(".tar.Z")) {
		$ok = _Extract-TarCompressed "Z" $fullFile $destDir
	} elseif ($lower.EndsWith(".tar")) {
		if (_Extract-TryTarUnpack $fullFile $destDir @()) { $ok = $true }
		elseif (_Extract-TrySevenZip $fullFile $destDir) { $ok = $true }
		elseif (_Extract-PythonArchive "tar" $fullFile $destDir "") { $ok = $true }
	} elseif ($lower -match '\.(gz|bz2|xz|zst|lz4|br|lz|lzma|lzo)$' -or $fullFile.EndsWith(".Z")) {
		$streamKind = if ($fullFile.EndsWith(".Z")) { "Z" } else { $Matches[1] }
		$stem = [System.IO.Path]::GetFileNameWithoutExtension($baseName)
		$outFile = [System.IO.Path]::Combine($destDir, $stem)
		if (_Extract-DecompressStream $streamKind $fullFile $outFile) { $ok = $true }
		elseif (_Extract-PythonArchive "stream:$streamKind" $fullFile $destDir $stem) { $ok = $true }
	} elseif ($lower.EndsWith(".7z")) {
		if (_Extract-TrySevenZip $fullFile $destDir) { $ok = $true }
		elseif (_Extract-TryTarUnpack $fullFile $destDir @()) { $ok = $true }
	} elseif ($lower.EndsWith(".rar")) {
		$unrar = _Mkar-FindTool @("unrar")
		if ($unrar) {
			& $unrar x -o+ $fullFile "$destDir\" >$null 2>&1
			if ($LASTEXITCODE -eq 0) { $ok = $true }
		}
		if (-not $ok -and (_Extract-TrySevenZip $fullFile $destDir)) { $ok = $true }
		if (-not $ok -and (_Extract-TryTarUnpack $fullFile $destDir @())) { $ok = $true }
	} else {
		_Mkar-Fail "Formato não suportado para extração: '$file'"
		return $false
	}

	if (-not $ok) {
		_Mkar-Fail "Falha ao extrair '$file' (ferramenta compatível indisponível ou arquivo corrompido)."
		return $false
	}
	if (-not $quiet) { _ui_ok "Extraído com sucesso: $file -> $destDir" }
	return $true
}

function Invoke-ExtractArchive {
	$rawArgs = @($args)
	$destDir = "."
	$quiet = $false
	$endOfOptions = $false
	$files = New-Object System.Collections.Generic.List[string]

	$index = 0
	while ($index -lt $rawArgs.Count) {
		$token = [string]$rawArgs[$index]
		if ($endOfOptions) {
			$files.Add($token)
			$index++
			continue
		}
		if ($token -eq "-h" -or $token -eq "--help") {
			_Extract-PrintHelp
			$global:LASTEXITCODE = 0
			return
		} elseif ($token -eq "-C" -or $token -eq "--directory") {
			if ($index + 1 -ge $rawArgs.Count) {
				_Mkar-Fail "A opção '$token' requer um diretório de destino."
				return
			}
			$destDir = [string]$rawArgs[$index + 1]
			$index += 2
		} elseif ($token.StartsWith("--directory=")) {
			$destDir = $token.Substring(12)
			$index++
		} elseif ($token -eq "-q" -or $token -eq "--quiet") {
			$quiet = $true
			$index++
		} elseif ($token -eq "--") {
			$endOfOptions = $true
			$index++
		} elseif ($token.StartsWith("-")) {
			_Mkar-Fail "Opção desconhecida: '$token' (use -h para ajuda)"
			return
		} else {
			$files.Add($token)
			$index++
		}
	}

	if ($files.Count -eq 0) {
		_Mkar-Fail "Uso: extract [-C <dir>] <arquivo> [arquivo...]"
		return
	}

	$invokedPwd = (Get-Location).ProviderPath
	if (-not [System.IO.Path]::IsPathRooted($destDir)) {
		$destDir = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($invokedPwd, $destDir))
	} else {
		$destDir = [System.IO.Path]::GetFullPath($destDir)
	}
	if (-not [System.IO.Directory]::Exists($destDir)) {
		[System.IO.Directory]::CreateDirectory($destDir) | Out-Null
	}

	$allOk = $true
	foreach ($item in $files) {
		if (-not (_Extract-SingleFile $item $destDir $quiet)) {
			$allOk = $false
		}
	}
	if ($allOk) {
		$global:LASTEXITCODE = 0
	} else {
		$global:LASTEXITCODE = 1
	}
}
Set-Alias "extract-archive" "Invoke-ExtractArchive" -Force -Option AllScope
Set-Alias "extract" "Invoke-ExtractArchive" -Force -Option AllScope
Set-Alias "x" "Invoke-ExtractArchive" -Force -Option AllScope

### --------------------------------
### CLEAN ARCHIVE BUILDER
### --------------------------------
function _Mkar-PrintHelp {
	Write-Host @"
Uso: make-archive [opções] [diretório]
     mkar [opções] [diretório]
     mkzip | mktar | mktgz | mktxz | mktbz2 | mktzst [opções] [diretório]
     mktlz4 | mktbr | mktlz | mktlzma | mktlzo | mktZ | mktz [opções] [diretório]

Empacota o estado atual de um diretório ignorando metadados .git e lixo de build.
Em repositórios Git respeita .gitignore; fora de Git aplica filtro cirúrgico
que preserva documentos, PDFs, imagens, mídias e diretórios de código.

Opções:
  -f, --format <fmt>     Formato: zip, tar, tgz, txz, tbz2, tzst, tlz4,
                         tbr, tlz, tlzma, tlzo, tZ (padrão interativo: menu;
                         não-interativo: zip)
  -o, --output <caminho> Arquivo ou diretório de saída (padrão: ./<dir><ext>)
  -x, --exclude <glob>   Exclusão extra pontual (pode repetir)
  -i, --include <glob>   Inclusão extra pontual mesmo se ignorado (pode repetir)
  -a, --all              Ignora filtros e inclui tudo exceto .git e auto-inclusão
  -n, --dry-run          Lista arquivos selecionados sem gerar pacote
  -q, --quiet            Reduz saída informativa no sucesso
  -h, --help             Exibe esta ajuda
"@
}

function _Mkar-NormalizeFormat([string]$rawFormat) {
	if ([string]::IsNullOrWhiteSpace($rawFormat)) { return $null }
	switch -CaseSensitive ($rawFormat) {
		"tZ" { return "tZ" }
		"Z" { return "tZ" }
		"tar.Z" { return "tZ" }
		".tar.Z" { return "tZ" }
	}
	switch ($rawFormat.ToLowerInvariant()) {
		"zip" { return "zip" }
		".zip" { return "zip" }
		"tar" { return "tar" }
		".tar" { return "tar" }
		"tgz" { return "tgz" }
		"tar.gz" { return "tgz" }
		".tar.gz" { return "tgz" }
		"gz" { return "tgz" }
		"gzip" { return "tgz" }
		"txz" { return "txz" }
		"tar.xz" { return "txz" }
		".tar.xz" { return "txz" }
		"xz" { return "txz" }
		"tbz2" { return "tbz2" }
		"tar.bz2" { return "tbz2" }
		".tar.bz2" { return "tbz2" }
		"bz2" { return "tbz2" }
		"bzip2" { return "tbz2" }
		"tzst" { return "tzst" }
		"tar.zst" { return "tzst" }
		".tar.zst" { return "tzst" }
		"zst" { return "tzst" }
		"zstd" { return "tzst" }
		"tlz4" { return "tlz4" }
		"tar.lz4" { return "tlz4" }
		".tar.lz4" { return "tlz4" }
		"lz4" { return "tlz4" }
		"tbr" { return "tbr" }
		"tar.br" { return "tbr" }
		".tar.br" { return "tbr" }
		"br" { return "tbr" }
		"brotli" { return "tbr" }
		"tlz" { return "tlz" }
		"tar.lz" { return "tlz" }
		".tar.lz" { return "tlz" }
		"lz" { return "tlz" }
		"lzip" { return "tlz" }
		"tlzma" { return "tlzma" }
		"tar.lzma" { return "tlzma" }
		".tar.lzma" { return "tlzma" }
		"lzma" { return "tlzma" }
		"tlzo" { return "tlzo" }
		"tar.lzo" { return "tlzo" }
		".tar.lzo" { return "tlzo" }
		"lzo" { return "tlzo" }
		"lzop" { return "tlzo" }
		"tz" { return "tZ" }
		"compress" { return "tZ" }
		default { return $null }
	}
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

function _Mkar-InferFormatFromPath([string]$pathValue) {
	if ([string]::IsNullOrWhiteSpace($pathValue)) { return $null }
	if ($pathValue.EndsWith(".tar.Z", [System.StringComparison]::Ordinal)) { return "tZ" }
	$lower = $pathValue.ToLowerInvariant()
	if ($lower.EndsWith(".tar.gz") -or $lower.EndsWith(".tgz")) { return "tgz" }
	if ($lower.EndsWith(".tar.xz") -or $lower.EndsWith(".txz")) { return "txz" }
	if ($lower.EndsWith(".tar.bz2") -or $lower.EndsWith(".tbz2")) { return "tbz2" }
	if ($lower.EndsWith(".tar.zst") -or $lower.EndsWith(".tzst")) { return "tzst" }
	if ($lower.EndsWith(".tar.lz4") -or $lower.EndsWith(".tlz4")) { return "tlz4" }
	if ($lower.EndsWith(".tar.br") -or $lower.EndsWith(".tbr")) { return "tbr" }
	if ($lower.EndsWith(".tar.lz") -or $lower.EndsWith(".tlz")) { return "tlz" }
	if ($lower.EndsWith(".tar.lzma")) { return "tlzma" }
	if ($lower.EndsWith(".tar.lzo") -or $lower.EndsWith(".tlzo")) { return "tlzo" }
	if ($lower.EndsWith(".tar.z")) { return "tZ" }
	if ($lower.EndsWith(".tar")) { return "tar" }
	if ($lower.EndsWith(".zip")) { return "zip" }
	return $null
}

function _Mkar-PromptFormat {
	if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) {
		return "zip"
	}
	_ui_step "Escolha o formato do arquivo (Enter = 0):"
	Write-Host "  [0]  zip (.zip) [padrão]"
	Write-Host "  [1]  tar (.tar)"
	Write-Host "  [2]  tar.gz (.tar.gz)"
	Write-Host "  [3]  tar.xz (.tar.xz)"
	Write-Host "  [4]  tar.bz2 (.tar.bz2)"
	Write-Host "  [5]  tar.zst (.tar.zst)"
	Write-Host "  [6]  tar.lz4 (.tar.lz4)"
	Write-Host "  [7]  tar.br (.tar.br)"
	Write-Host "  [8]  tar.lz (.tar.lz)"
	Write-Host "  [9]  tar.lzma (.tar.lzma)"
	Write-Host "  [10] tar.lzo (.tar.lzo)"
	Write-Host "  [11] tar.Z (.tar.Z)"
	$choice = Read-Host "Formato [0]"
	if ($null -eq $choice) { return $null }
	$trimmed = $choice.Trim()
	switch ($trimmed) {
		"" { return "zip" }
		"0" { return "zip" }
		"1" { return "tar" }
		"2" { return "tgz" }
		"3" { return "txz" }
		"4" { return "tbz2" }
		"5" { return "tzst" }
		"6" { return "tlz4" }
		"7" { return "tbr" }
		"8" { return "tlz" }
		"9" { return "tlzma" }
		"10" { return "tlzo" }
		"11" { return "tZ" }
	}
	$resolved = _Mkar-NormalizeFormat $trimmed
	if ($resolved) { return $resolved }
	_ui_err "Formato inválido: '$trimmed'"
	return $null
}

function _Mkar-IsGitMetadata([string]$relativePath) {
	$norm = $relativePath.Replace('\', '/')
	if ($norm -eq ".git") { return $true }
	if ($norm.StartsWith(".git/") -or $norm.EndsWith("/.git") -or $norm.Contains("/.git/")) { return $true }
	return $false
}

function _Mkar-MatchesGlob([string]$relativePath, [string]$pattern) {
	$clean = $pattern.Replace('\', '/').Trim()
	while ($clean.StartsWith("./")) { $clean = $clean.Substring(2) }
	$clean = $clean.TrimEnd('/')
	if ([string]::IsNullOrEmpty($clean)) { return $false }
	$norm = $relativePath.Replace('\', '/')
	$baseName = [System.IO.Path]::GetFileName($norm)
	if ($norm -like $clean) { return $true }
	if ($norm -like "$clean/*") { return $true }
	if ($norm -like "*/$clean") { return $true }
	if ($norm -like "*/$clean/*") { return $true }
	if ($baseName -like $clean) { return $true }
	return $false
}

function _Mkar-MatchesAnyPattern([string]$relativePath, [string[]]$patterns) {
	foreach ($pat in $patterns) {
		if (_Mkar-MatchesGlob $relativePath $pat) { return $true }
	}
	return $false
}

function _Mkar-IsDefaultIgnored([string]$relativePath) {
	$norm = $relativePath.Replace('\', '/')
	$wrapped = "/$norm/"
	$ignoredDirs = @(
		"/.git/", "/.svn/", "/.hg/", "/.bzr/", "/_darcs/", "/.fossil-settings/",
		"/__pycache__/", "/.pytest_cache/", "/.mypy_cache/", "/.ruff_cache/",
		"/.tox/", "/.nox/", "/.cache/", "/.parcel-cache/", "/.eslintcache/",
		"/node_modules/", "/.venv/", "/venv/", "/.direnv/",
		"/.build/", "/CMakeFiles/", "/.cmake/", "/.gradle/", "/.next/", "/.nuxt/",
		"/.turbo/", "/.svelte-kit/", "/.angular/", "/.vite/", "/.output/",
		"/zig-cache/", "/.zig-cache/", "/zig-out/", "/DerivedData/", "/.dart_tool/",
		"/.eggs/", "/.vs/"
	)
	foreach ($dirToken in $ignoredDirs) {
		if ($wrapped.IndexOf($dirToken, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
			return $true
		}
	}
	if ($wrapped -like "*.egg-info/*" -or $wrapped -like "*.dSYM/*") {
		return $true
	}
	$baseName = [System.IO.Path]::GetFileName($norm)
	$ignoredFilePatterns = @(
		".git", ".DS_Store", "Thumbs.db", "Desktop.ini",
		"*.swp", "*.swo", "*~", "*.tmp", "*.bak", "*.orig", "*.rej",
		"*.o", "*.obj", "*.a", "*.lib", "*.so", "*.so.*", "*.dylib", "*.dll", "*.exe", "*.pdb", "*.ilk", "*.exp",
		"*.pyc", "*.pyo", "*.pyd", "*.class", "*.beam", "*.elc", "*.hi", "*.cmi", "*.cmo", "*.cmx", "*.rlib", "*.rmeta",
		"*.suo", "*.user", "*.core", "core.*"
	)
	foreach ($filePat in $ignoredFilePatterns) {
		if ($baseName -like $filePat) { return $true }
	}
	return $false
}

function _Mkar-RunGitLines([string]$workingDir, [string[]]$gitArgs) {
	$gitCmd = Get-Command git -ErrorAction SilentlyContinue
	if (-not $gitCmd) { return @() }
	$psi = New-Object System.Diagnostics.ProcessStartInfo
	$psi.FileName = $gitCmd.Source
	$escaped = @("-C", $workingDir, "-c", "core.quotePath=false") + $gitArgs | ForEach-Object {
		'"' + $_.Replace('"', '\"') + '"'
	}
	$psi.Arguments = ($escaped -join ' ')
	$psi.UseShellExecute = $false
	$psi.RedirectStandardOutput = $true
	$psi.RedirectStandardError = $true
	$psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
	$psi.CreateNoWindow = $true
	$proc = [System.Diagnostics.Process]::Start($psi)
	$stderrTask = $proc.StandardError.ReadToEndAsync()
	$stdout = $proc.StandardOutput.ReadToEnd()
	$proc.WaitForExit()
	$null = $stderrTask.GetAwaiter().GetResult()
	if ($proc.ExitCode -ne 0) { return @() }
	$result = New-Object System.Collections.Generic.List[string]
	foreach ($line in ($stdout -split "`r?`n")) {
		if (-not [string]::IsNullOrEmpty($line)) {
			$result.Add($line.Replace('\', '/'))
		}
	}
	return $result.ToArray()
}

function _Mkar-EmitGitTree([string]$directory, [string]$prefix, [System.Collections.Generic.List[string]]$collector) {
	$entries = @(_Mkar-RunGitLines $directory @("ls-files", "--cached", "--others", "--exclude-standard"))
	foreach ($entry in $entries) {
		$fullPath = [System.IO.Path]::Combine($directory, $entry.Replace('/', [System.IO.Path]::DirectorySeparatorChar))
		if ([System.IO.File]::Exists($fullPath)) {
			$collector.Add("$prefix$entry")
		} elseif ([System.IO.Directory]::Exists($fullPath)) {
			$dirInfo = New-Object System.IO.DirectoryInfo($fullPath)
			if (($dirInfo.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
			$subGit = [System.IO.Path]::Combine($fullPath, ".git")
			if ([System.IO.File]::Exists($subGit) -or [System.IO.Directory]::Exists($subGit)) {
				_Mkar-EmitGitTree $fullPath "$prefix$entry/" $collector
			}
		}
	}
}

function _Mkar-WalkDirectory([string]$rootAbs, [string]$currentAbs, [bool]$pruneDefaults, [System.Collections.Generic.List[string]]$collector) {
	$pruneSet = @(
		".git", ".svn", ".hg", ".bzr", "_darcs", ".fossil-settings",
		"__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache",
		".tox", ".nox", ".cache", ".parcel-cache", ".eslintcache",
		"node_modules", ".venv", "venv", ".direnv",
		".build", "CMakeFiles", ".cmake", ".gradle", ".next", ".nuxt",
		".turbo", ".svelte-kit", ".angular", ".vite", ".output",
		"zig-cache", ".zig-cache", "zig-out", "DerivedData", ".dart_tool",
		".eggs", ".vs"
	)
	try {
		foreach ($filePath in [System.IO.Directory]::GetFiles($currentAbs)) {
			$rel = $filePath.Substring($rootAbs.Length).TrimStart('\', '/').Replace('\', '/')
			if (-not (_Mkar-IsGitMetadata $rel)) {
				$collector.Add($rel)
			}
		}
		foreach ($subDir in [System.IO.Directory]::GetDirectories($currentAbs)) {
			$subDirInfo = New-Object System.IO.DirectoryInfo($subDir)
			if (($subDirInfo.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
			$dirName = [System.IO.Path]::GetFileName($subDir)
			if ($dirName -eq ".git") { continue }
			if ($pruneDefaults) {
				$shouldSkip = $false
				foreach ($p in $pruneSet) {
					if ($dirName.Equals($p, [System.StringComparison]::OrdinalIgnoreCase)) {
						$shouldSkip = $true
						break
					}
				}
				if ($shouldSkip -or $dirName -like "*.egg-info" -or $dirName -like "*.dSYM") { continue }
			}
			_Mkar-WalkDirectory $rootAbs $subDir $pruneDefaults $collector
		}
	} catch {
	}
}

function _Mkar-CollectFiles([string]$targetAbs, [string]$targetBase, [string]$selfRelative, [bool]$includeAll, [string[]]$excludePatterns, [string[]]$includePatterns) {
	$raw = New-Object System.Collections.Generic.List[string]
	$isGitRepo = $false
	if (-not $includeAll -and (Get-Command git -ErrorAction SilentlyContinue)) {
		$checkGit = @(_Mkar-RunGitLines $targetAbs @("rev-parse", "--is-inside-work-tree"))
		if ($checkGit.Count -gt 0 -and ([string]$checkGit[0]).Trim() -eq "true") {
			$isGitRepo = $true
		}
	}

	if ($isGitRepo) {
		_Mkar-EmitGitTree $targetAbs "" $raw
		if ($includePatterns.Count -gt 0) {
			$ignoredEntries = @(_Mkar-RunGitLines $targetAbs @("ls-files", "--others", "--ignored", "--exclude-standard"))
			foreach ($ignored in $ignoredEntries) {
				$full = [System.IO.Path]::Combine($targetAbs, $ignored.Replace('/', [System.IO.Path]::DirectorySeparatorChar))
				if ([System.IO.File]::Exists($full) -and (_Mkar-MatchesAnyPattern $ignored $includePatterns)) {
					$raw.Add($ignored)
				}
			}
		}
	} else {
		$pruneDefaults = (-not $includeAll) -and ($includePatterns.Count -eq 0)
		$walked = New-Object System.Collections.Generic.List[string]
		_Mkar-WalkDirectory $targetAbs $targetAbs $pruneDefaults $walked
		foreach ($cand in $walked) {
			if ($includeAll) {
				$raw.Add($cand)
			} elseif ($includePatterns.Count -gt 0 -and (_Mkar-MatchesAnyPattern $cand $includePatterns)) {
				$raw.Add($cand)
			} elseif (-not (_Mkar-IsDefaultIgnored $cand)) {
				$raw.Add($cand)
			}
		}
	}

	$seen = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::Ordinal)
	$final = New-Object System.Collections.Generic.List[string]
	foreach ($item in $raw) {
		$norm = $item.Replace('\', '/')
		if ([string]::IsNullOrEmpty($norm)) { continue }
		if (_Mkar-IsGitMetadata $norm) { continue }
		if (-not [string]::IsNullOrEmpty($selfRelative) -and $norm.Equals($selfRelative, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
		if ($excludePatterns.Count -gt 0 -and (_Mkar-MatchesAnyPattern $norm $excludePatterns)) { continue }
		if ($seen.Add($norm)) {
			$final.Add("$targetBase/$norm")
		}
	}
	$final.Sort([System.StringComparer]::Ordinal)
	return $final.ToArray()
}

function _Mkar-IsNonEmptyFile([string]$pathValue) {
	return ([System.IO.File]::Exists($pathValue) -and ((Get-Item -LiteralPath $pathValue).Length -gt 0))
}

function _Mkar-FindTool([string[]]$candidates) {
	foreach ($candidate in $candidates) {
		$cmd = Get-Command $candidate -ErrorAction SilentlyContinue
		if ($cmd) { return $cmd.Source }
	}
	return $null
}

function _Mkar-FindPython {
	foreach ($candidate in @("python3", "python", "py")) {
		$cmd = Get-Command $candidate -ErrorAction SilentlyContinue
		if ($cmd) {
			if ($candidate -eq "py") {
				return @{ Exe = $cmd.Source; Prefix = @("-3") }
			}
			return @{ Exe = $cmd.Source; Prefix = @() }
		}
	}
	return $null
}

function _Mkar-InvokeStreamCompressor([string]$binaryPath, [string[]]$binaryArgs, [string]$inputFile, [string]$outputFile) {
	if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	try {
		$psi = New-Object System.Diagnostics.ProcessStartInfo
		$psi.FileName = $binaryPath
		$psi.Arguments = ($binaryArgs -join ' ')
		$psi.UseShellExecute = $false
		$psi.RedirectStandardInput = $true
		$psi.RedirectStandardOutput = $true
		$psi.RedirectStandardError = $true
		$psi.CreateNoWindow = $true
		$proc = [System.Diagnostics.Process]::Start($psi)
		$outStream = [System.IO.File]::Create($outputFile)
		try {
			$copyOutTask = $proc.StandardOutput.BaseStream.CopyToAsync($outStream)
			$errTask = $proc.StandardError.ReadToEndAsync()
			$inStream = [System.IO.File]::OpenRead($inputFile)
			try {
				$inStream.CopyTo($proc.StandardInput.BaseStream)
			} finally {
				$inStream.Dispose()
				$proc.StandardInput.Close()
			}
			$copyOutTask.Wait()
			$errTask.Wait()
			$proc.WaitForExit()
		} finally {
			$outStream.Dispose()
		}
		if ($proc.ExitCode -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	} catch {
	}
	if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	return $false
}

function _Mkar-PythonPackZip([string]$targetParent, [string]$listFile, [string]$outputFile) {
	$py = _Mkar-FindPython
	if (-not $py) { return $false }
	$code = 'import os,sys,zipfile;p,l,o=sys.argv[1],sys.argv[2],sys.argv[3];e=[x.rstrip("\r\n") for x in open(l,encoding="utf-8") if x.rstrip("\r\n")];z=zipfile.ZipFile(o,"w",zipfile.ZIP_DEFLATED,allowZip64=True);[z.write(os.path.join(p,r),arcname=r.replace("\\","/")) for r in e];z.close()'
	$allArgs = $py.Prefix + @("-c", $code, $targetParent, $listFile, $outputFile)
	& $py.Exe @allArgs 2>$null
	return ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile))
}

function _Mkar-PythonPackTar([string]$targetParent, [string]$listFile, [string]$outputFile) {
	$py = _Mkar-FindPython
	if (-not $py) { return $false }
	$code = 'import os,sys,tarfile;p,l,o=sys.argv[1],sys.argv[2],sys.argv[3];e=[x.rstrip("\r\n") for x in open(l,encoding="utf-8") if x.rstrip("\r\n")];t=tarfile.open(o,"w",format=tarfile.PAX_FORMAT);[t.add(os.path.join(p,r),arcname=r.replace("\\","/"),recursive=False) for r in e];t.close()'
	$allArgs = $py.Prefix + @("-c", $code, $targetParent, $listFile, $outputFile)
	& $py.Exe @allArgs 2>$null
	return ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile))
}

function _Mkar-PythonCompress([string]$format, [string]$inputTar, [string]$outputFile) {
	$py = _Mkar-FindPython
	if (-not $py) { return $false }
	$code = @'
import bz2, gzip, lzma, shutil, sys
fmt, src, dst = sys.argv[1], sys.argv[2], sys.argv[3]
if fmt == "tgz":
    with open(src, "rb") as s, gzip.open(dst, "wb") as d: shutil.copyfileobj(s, d)
elif fmt == "tbz2":
    with open(src, "rb") as s, bz2.open(dst, "wb") as d: shutil.copyfileobj(s, d)
elif fmt == "txz":
    with open(src, "rb") as s, lzma.open(dst, "wb", format=lzma.FORMAT_XZ) as d: shutil.copyfileobj(s, d)
elif fmt == "tlzma":
    with open(src, "rb") as s, lzma.open(dst, "wb", format=lzma.FORMAT_ALONE) as d: shutil.copyfileobj(s, d)
elif fmt == "tbr":
    raw = open(src, "rb").read()
    for name in ("brotli", "brotlicffi"):
        try:
            open(dst, "wb").write(__import__(name).compress(raw)); sys.exit(0)
        except Exception:
            pass
    sys.exit(1)
elif fmt == "tzst":
    raw = open(src, "rb").read()
    try:
        from compression import zstd as z
        open(dst, "wb").write(z.compress(raw, level=3)); sys.exit(0)
    except Exception:
        pass
    try:
        import zstandard
        open(dst, "wb").write(zstandard.ZstdCompressor(level=3).compress(raw)); sys.exit(0)
    except Exception:
        sys.exit(1)
elif fmt == "tlz4":
    raw = open(src, "rb").read()
    try:
        import lz4.frame
        open(dst, "wb").write(lz4.frame.compress(raw)); sys.exit(0)
    except Exception:
        sys.exit(1)
else:
    sys.exit(1)
'@
	$allArgs = $py.Prefix + @("-c", $code, $format, $inputTar, $outputFile)
	& $py.Exe @allArgs 2>$null
	return ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile))
}

function _Mkar-PackZip([string]$targetParent, [string[]]$relativeEntries, [string]$listFile, [string]$outputFile) {
	try {
		Add-Type -AssemblyName System.IO.Compression -ErrorAction Stop
		Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		$zipStream = [System.IO.File]::Create($outputFile)
		try {
			$addedCount = 0
			$archive = New-Object System.IO.Compression.ZipArchive($zipStream, [System.IO.Compression.ZipArchiveMode]::Create, $false, [System.Text.Encoding]::UTF8)
			try {
				foreach ($entryRel in $relativeEntries) {
					$fullPath = [System.IO.Path]::Combine($targetParent, $entryRel.Replace('/', [System.IO.Path]::DirectorySeparatorChar))
					$entry = $archive.CreateEntry($entryRel.Replace('\', '/'), [System.IO.Compression.CompressionLevel]::Optimal)
					$minZipUtc = New-Object System.DateTime(1980, 1, 1, 0, 0, 0, [System.DateTimeKind]::Utc)
					$writeUtc = [System.IO.File]::GetLastWriteTimeUtc($fullPath)
					if ($writeUtc -lt $minZipUtc) { $writeUtc = $minZipUtc }
					$entry.LastWriteTime = New-Object System.DateTimeOffset($writeUtc, [System.TimeSpan]::Zero)
					$entryStream = $entry.Open()
					try {
						$srcStream = [System.IO.File]::OpenRead($fullPath)
						try {
							$srcStream.CopyTo($entryStream)
						} finally {
							$srcStream.Dispose()
						}
					} finally {
						$entryStream.Dispose()
					}
					$addedCount++
				}
			} finally {
				$archive.Dispose()
			}
		} finally {
			$zipStream.Dispose()
		}
		if ($addedCount -gt 0 -and [System.IO.File]::Exists($outputFile) -and ((Get-Item -LiteralPath $outputFile).Length -gt 22)) { return $true }
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	} catch {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	}

	$tarExe = _Mkar-FindTool @("bsdtar", "tar.exe", "tar")
	if ($tarExe) {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		& $tarExe -a -n -C $targetParent -T $listFile -cf $outputFile 2>$null
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	}

	$sevenZip = _Mkar-FindTool @("7zz", "7z", "7za")
	if ($sevenZip) {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		Push-Location -LiteralPath $targetParent
		try {
			& $sevenZip a -tzip -mcu=on -bb0 -bd $outputFile "@$listFile" >$null 2>&1
		} finally {
			Pop-Location
		}
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	}

	$zipExe = _Mkar-FindTool @("zip")
	if ($zipExe) {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		Push-Location -LiteralPath $targetParent
		try {
			Get-Content -LiteralPath $listFile -Encoding UTF8 | & $zipExe -q -@ $outputFile >$null 2>&1
		} finally {
			Pop-Location
		}
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	}

	if (_Mkar-PythonPackZip $targetParent $listFile $outputFile) { return $true }
	return $false
}

function _Mkar-PackTar([string]$targetParent, [string]$listFile, [string]$outputFile) {
	$tarExe = _Mkar-FindTool @("bsdtar", "tar.exe", "tar")
	if ($tarExe) {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		& $tarExe -n -C $targetParent -T $listFile -cf $outputFile 2>$null
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		& $tarExe -C $targetParent -T $listFile -cf $outputFile 2>$null
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	}

	$sevenZip = _Mkar-FindTool @("7zz", "7z", "7za")
	if ($sevenZip) {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		Push-Location -LiteralPath $targetParent
		try {
			& $sevenZip a -ttar -bb0 -bd $outputFile "@$listFile" >$null 2>&1
		} finally {
			Pop-Location
		}
		if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
	}

	if (_Mkar-PythonPackTar $targetParent $listFile $outputFile) { return $true }
	return $false
}

function _Mkar-TrySevenZipCompress([string]$typeName, [string]$inputTar, [string]$outputFile) {
	$sevenZip = _Mkar-FindTool @("7zz", "7z", "7za")
	if (-not $sevenZip) { return $false }
	if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
	& $sevenZip a "-t$typeName" -bb0 -bd $outputFile $inputTar >$null 2>&1
	return ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile))
}

function _Mkar-TryDotNetGzip([string]$inputTar, [string]$outputFile) {
	try {
		if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
		$inStream = [System.IO.File]::OpenRead($inputTar)
		try {
			$outStream = [System.IO.File]::Create($outputFile)
			try {
				$gzStream = New-Object System.IO.Compression.GZipStream($outStream, [System.IO.Compression.CompressionLevel]::Optimal)
				try {
					$inStream.CopyTo($gzStream)
				} finally {
					$gzStream.Dispose()
				}
			} finally {
				$outStream.Dispose()
			}
		} finally {
			$inStream.Dispose()
		}
		return (_Mkar-IsNonEmptyFile $outputFile)
	} catch {
		return $false
	}
}

function _Mkar-PackTarCompressed([string]$format, [string]$targetParent, [string]$listFile, [string]$workDir, [string]$outputFile) {
	$payloadTar = [System.IO.Path]::Combine($workDir, "payload.tar")
	if (_Mkar-PackTar $targetParent $listFile $payloadTar) {
		$pipeline = switch -CaseSensitive ($format) {
			"tgz" { @( @{ Bin = "pigz"; Args = @("-c") }, @{ Bin = "gzip"; Args = @("-c") } ) }
			"txz" { @( @{ Bin = "xz"; Args = @("-T0", "-c") }, @{ Bin = "xz"; Args = @("-c") } ) }
			"tbz2" { @( @{ Bin = "pbzip2"; Args = @("-c") }, @{ Bin = "lbzip2"; Args = @("-c") }, @{ Bin = "bzip2"; Args = @("-c") } ) }
			"tzst" { @( @{ Bin = "zstd"; Args = @("-T0", "-q", "-c") }, @{ Bin = "zstd"; Args = @("-q", "-c") } ) }
			"tlz4" { @( @{ Bin = "lz4"; Args = @("-q", "-c") }, @{ Bin = "lz4"; Args = @("-c") } ) }
			"tbr" { @( @{ Bin = "brotli"; Args = @("-c") } ) }
			"tlz" { @( @{ Bin = "plzip"; Args = @("-c") }, @{ Bin = "lzip"; Args = @("-c") } ) }
			"tlzma" { @( @{ Bin = "lzma"; Args = @("-c") }, @{ Bin = "xz"; Args = @("--format=lzma", "-c") } ) }
			"tlzo" { @( @{ Bin = "lzop"; Args = @("-c") } ) }
			"tZ" { @( @{ Bin = "compress"; Args = @("-c") }, @{ Bin = "ncompress"; Args = @("-c") } ) }
			default { @() }
		}

		foreach ($step in $pipeline) {
			$binPath = _Mkar-FindTool @($step.Bin)
			if ($binPath -and (_Mkar-InvokeStreamCompressor $binPath $step.Args $payloadTar $outputFile)) {
				return $true
			}
		}

		switch -CaseSensitive ($format) {
			"tgz" {
				if (_Mkar-TrySevenZipCompress "gzip" $payloadTar $outputFile) { return $true }
				if (_Mkar-TryDotNetGzip $payloadTar $outputFile) { return $true }
				if (_Mkar-PythonCompress "tgz" $payloadTar $outputFile) { return $true }
			}
			"txz" {
				if (_Mkar-TrySevenZipCompress "xz" $payloadTar $outputFile) { return $true }
				if (_Mkar-PythonCompress "txz" $payloadTar $outputFile) { return $true }
			}
			"tbz2" {
				if (_Mkar-TrySevenZipCompress "bzip2" $payloadTar $outputFile) { return $true }
				if (_Mkar-PythonCompress "tbz2" $payloadTar $outputFile) { return $true }
			}
			"tzst" {
				if (_Mkar-TrySevenZipCompress "zstd" $payloadTar $outputFile) { return $true }
				if (_Mkar-PythonCompress "tzst" $payloadTar $outputFile) { return $true }
			}
			"tlz4" { if (_Mkar-PythonCompress "tlz4" $payloadTar $outputFile) { return $true } }
			"tbr" { if (_Mkar-PythonCompress "tbr" $payloadTar $outputFile) { return $true } }
			"tlzma" { if (_Mkar-PythonCompress "tlzma" $payloadTar $outputFile) { return $true } }
		}
	}

	$tarExe = _Mkar-FindTool @("bsdtar", "tar.exe", "tar")
	if ($tarExe) {
		$tarFlag = switch -CaseSensitive ($format) {
			"tgz" { "-z" }
			"txz" { "-J" }
			"tbz2" { "-j" }
			"tzst" { "--zstd" }
			"tlz4" { "--lz4" }
			"tlz" { "--lzip" }
			"tlzma" { "--lzma" }
			"tlzo" { "--lzop" }
			"tZ" { "-Z" }
			default { $null }
		}
		if ($tarFlag) {
			if ([System.IO.File]::Exists($outputFile)) { Remove-Item -LiteralPath $outputFile -Force -ErrorAction SilentlyContinue }
			& $tarExe $tarFlag -n -C $targetParent -T $listFile -cf $outputFile 2>$null
			if ($LASTEXITCODE -eq 0 -and (_Mkar-IsNonEmptyFile $outputFile)) { return $true }
		}
	}

	return $false
}

function Invoke-MakeArchive {
	$rawArgs = @($args)
	$format = $null
	$outputArg = $null
	$targetArg = $null
	$includeAll = $false
	$dryRun = $false
	$quiet = $false
	$endOfOptions = $false
	$excludePatterns = New-Object System.Collections.Generic.List[string]
	$includePatterns = New-Object System.Collections.Generic.List[string]

	$index = 0
	while ($index -lt $rawArgs.Count) {
		$token = [string]$rawArgs[$index]
		if ($endOfOptions) {
			if ($targetArg) {
				_Mkar-Fail "Apenas um diretório alvo é suportado por execução."
				return
			}
			$targetArg = $token
			$index++
			continue
		}
		if ($token -eq "-h" -or $token -eq "--help") {
			_Mkar-PrintHelp
			$global:LASTEXITCODE = 0
			return
		} elseif ($token -eq "-f" -or $token -eq "--format") {
			if ($index + 1 -ge $rawArgs.Count) {
				_Mkar-Fail "A opção '$token' requer um argumento de formato."
				return
			}
			$normalized = _Mkar-NormalizeFormat ([string]$rawArgs[$index + 1])
			if (-not $normalized) {
				_Mkar-Fail "Formato não suportado: '$($rawArgs[$index + 1])'"
				return
			}
			$format = $normalized
			$index += 2
		} elseif ($token.StartsWith("--format=")) {
			$val = $token.Substring(9)
			$normalized = _Mkar-NormalizeFormat $val
			if (-not $normalized) {
				_Mkar-Fail "Formato não suportado: '$val'"
				return
			}
			$format = $normalized
			$index++
		} elseif ($token -eq "-o" -or $token -eq "--output") {
			if ($index + 1 -ge $rawArgs.Count) {
				_Mkar-Fail "A opção '$token' requer um caminho de saída."
				return
			}
			$outputArg = [string]$rawArgs[$index + 1]
			$index += 2
		} elseif ($token.StartsWith("--output=")) {
			$outputArg = $token.Substring(9)
			$index++
		} elseif ($token -eq "-x" -or $token -eq "--exclude") {
			if ($index + 1 -ge $rawArgs.Count) {
				_Mkar-Fail "A opção '$token' requer um padrão."
				return
			}
			$excludePatterns.Add([string]$rawArgs[$index + 1])
			$index += 2
		} elseif ($token.StartsWith("--exclude=")) {
			$excludePatterns.Add($token.Substring(10))
			$index++
		} elseif ($token -eq "-i" -or $token -eq "--include") {
			if ($index + 1 -ge $rawArgs.Count) {
				_Mkar-Fail "A opção '$token' requer um padrão."
				return
			}
			$includePatterns.Add([string]$rawArgs[$index + 1])
			$index += 2
		} elseif ($token.StartsWith("--include=")) {
			$includePatterns.Add($token.Substring(10))
			$index++
		} elseif ($token -eq "-a" -or $token -eq "--all") {
			$includeAll = $true
			$index++
		} elseif ($token -eq "-n" -or $token -eq "--dry-run") {
			$dryRun = $true
			$index++
		} elseif ($token -eq "-q" -or $token -eq "--quiet") {
			$quiet = $true
			$index++
		} elseif ($token -eq "--") {
			$endOfOptions = $true
			$index++
		} elseif ($token.StartsWith("-")) {
			_Mkar-Fail "Opção desconhecida: '$token' (use -h para ajuda)"
			return
		} else {
			if ($targetArg) {
				_Mkar-Fail "Apenas um diretório alvo é suportado por execução."
				return
			}
			$targetArg = $token
			$index++
		}
	}

	$invokedPwd = (Get-Location).ProviderPath
	if ([string]::IsNullOrWhiteSpace($targetArg)) { $targetArg = "." }
	if (-not (Test-Path -LiteralPath $targetArg -PathType Container)) {
		_Mkar-Fail "Diretório alvo não encontrado: '$targetArg'"
		return
	}

	$targetAbs = (Resolve-Path -LiteralPath $targetArg).ProviderPath.TrimEnd('\', '/')
	$targetParent = [System.IO.Path]::GetDirectoryName($targetAbs)
	$targetBase = [System.IO.Path]::GetFileName($targetAbs)
	if ([string]::IsNullOrEmpty($targetParent) -or [string]::IsNullOrEmpty($targetBase)) {
		_Mkar-Fail "Recusado empacotar a raiz do volume '$targetAbs'."
		return
	}

	if (-not $format -and $outputArg) {
		$format = _Mkar-InferFormatFromPath $outputArg
	}
	if (-not $format) {
		$format = _Mkar-PromptFormat
		if (-not $format) { $global:LASTEXITCODE = 1; return }
	}

	$extension = _Mkar-FormatExtension $format
	if (-not $extension) {
		_Mkar-Fail "Formato não suportado: '$format'"
		return
	}

	if ([string]::IsNullOrWhiteSpace($outputArg)) {
		$outputPath = [System.IO.Path]::Combine($invokedPwd, "$targetBase$extension")
	} elseif ((Test-Path -LiteralPath $outputArg -PathType Container) -or $outputArg.EndsWith('\') -or $outputArg.EndsWith('/')) {
		$outputPath = [System.IO.Path]::Combine($outputArg.TrimEnd('\', '/'), "$targetBase$extension")
	} elseif (_Mkar-InferFormatFromPath $outputArg) {
		$outputPath = $outputArg
	} else {
		$outputPath = "$outputArg$extension"
	}

	if (-not [System.IO.Path]::IsPathRooted($outputPath)) {
		$outputPath = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($invokedPwd, $outputPath))
	} else {
		$outputPath = [System.IO.Path]::GetFullPath($outputPath)
	}

	$outputDir = [System.IO.Path]::GetDirectoryName($outputPath)
	$outputName = [System.IO.Path]::GetFileName($outputPath)
	if (-not [System.IO.Directory]::Exists($outputDir)) {
		[System.IO.Directory]::CreateDirectory($outputDir) | Out-Null
	}

	$selfRelative = ""
	$targetPrefix = $targetAbs + [System.IO.Path]::DirectorySeparatorChar
	if ($outputPath.StartsWith($targetPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
		$selfRelative = $outputPath.Substring($targetPrefix.Length).Replace('\', '/')
	}

	[string[]]$entries = @(_Mkar-CollectFiles $targetAbs $targetBase $selfRelative $includeAll $excludePatterns.ToArray() $includePatterns.ToArray())
	if ($entries.Count -eq 0) {
		_ui_warn "Nenhum arquivo elegível encontrado em '$targetArg'."
		$global:LASTEXITCODE = 1
		return
	}

	if ($dryRun) {
		if (-not $quiet) { _ui_step "Simulação ($format): $($entries.Count) arquivo(s) -> $outputPath" }
		foreach ($entry in $entries) { Write-Output $entry }
		$global:LASTEXITCODE = 0
		return
	}

	if (-not $quiet) {
		_ui_step "Empacotando $($entries.Count) arquivo(s) de '$targetBase' em '$outputName' ($format)..."
	}

	$workDir = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "mkar_" + [System.Guid]::NewGuid().ToString("N"))
	[System.IO.Directory]::CreateDirectory($workDir) | Out-Null
	try {
		$listFile = [System.IO.Path]::Combine($workDir, "files.list")
		$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
		[System.IO.File]::WriteAllLines($listFile, $entries, $utf8NoBom)

		$tmpArchive = [System.IO.Path]::Combine($workDir, "archive$extension")
		$packed = $false
		if ($format -eq "zip") {
			$packed = _Mkar-PackZip $targetParent $entries $listFile $tmpArchive
		} elseif ($format -eq "tar") {
			$packed = _Mkar-PackTar $targetParent $listFile $tmpArchive
		} else {
			$packed = _Mkar-PackTarCompressed $format $targetParent $listFile $workDir $tmpArchive
		}

		if (-not $packed -or -not (_Mkar-IsNonEmptyFile $tmpArchive)) {
			_Mkar-Fail "Falha ao gerar arquivo '$outputName' (nenhuma ferramenta compatível com '$format' disponível)."
			return
		}

		if ([System.IO.File]::Exists($outputPath)) {
			Remove-Item -LiteralPath $outputPath -Force
		}
		Move-Item -LiteralPath $tmpArchive -Destination $outputPath -Force
		if (-not $quiet) { _ui_ok "Arquivo criado com sucesso: $outputPath" }
		$global:LASTEXITCODE = 0
	} finally {
		if ([System.IO.Directory]::Exists($workDir)) {
			Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
		}
	}
}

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
function mktZ { Invoke-MakeArchive -f tZ @args }
function mktz { Invoke-MakeArchive -f tZ @args }

function path-front([string]$dir) {
	if ($dir -and (Test-Path $dir)) {
		$env:PATH = "$dir;$env:PATH"
	}
}
function path-back([string]$dir) {
	if ($dir -and (Test-Path $dir)) {
		$env:PATH = "$env:PATH;$dir"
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

$script:ModernToolPaths = _Find-PathCommands @('rg', 'eza', 'bat', 'fd', 'dust', 'procs', 'btm', 'delta', 'git-delta', 'zoxide')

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
			[System.IO.File]::WriteAllText($zoxideCache, $zoxideScript, $utf8NoBom)
			[System.IO.File]::WriteAllText($zoxideStamp, $expectedStamp, $utf8NoBom)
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
function ad { agy --dangerously-skip-permissions @args }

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

function _Resolve-HyperVScript {
	$candidates = @(
		$(if ($env:SETUP_DIR) { Join-Path $env:SETUP_DIR "common\vm\backend-hyperv.ps1" }),
		(Join-Path $HOME ".local\share\setup\common\vm\backend-hyperv.ps1"),
		(Join-Path $HOME "Workspace\Environment\Setup\common\vm\backend-hyperv.ps1"),
		(Join-Path $HOME ".config\setup\common\vm\backend-hyperv.ps1")
	)
	if ($MsysHome) {
		$candidates += (Join-Path $MsysHome ".local\share\setup\common\vm\backend-hyperv.ps1")
	}
	return ($candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1)
}

function Invoke-GuestVm {
	param(
		[Parameter(Mandatory=$true)][string]$GuestId,
		[Parameter(ValueFromRemainingArguments=$true)][string[]]$Rest
	)
	$action = if ($Rest -and $Rest.Count -gt 0) { $Rest[0] } else { "" }
	if ($action -in @("-h", "--help", "help")) {
		Write-Output "Uso: $GuestId [create|bootstrap|destroy|start|stop|restart|status|console|ip|snapshot|ssh|<cmd...>] (Windows Hyper-V, bare-metal)"
		return
	}
	$virtEnv = _Get-VirtEnv
	if ($virtEnv -ne "bare-metal") {
		_ui_err "Operação '$GuestId' bloqueada: ambiente '$virtEnv' detectado (gerenciamento de VMs exige host bare-metal)."
		$global:LASTEXITCODE = 1
		return
	}
	$vmMap = @{
		"lx" = @{ Name = $(if ($env:LINUX_VM_NAME) { $env:LINUX_VM_NAME } else { "debian" }); User = $(if ($env:LINUX_HOST_USER) { $env:LINUX_HOST_USER } else { $env:USERNAME }); Ip = $env:LINUX_HOST_IP }
		"fb" = @{ Name = $(if ($env:FREEBSD_VM_NAME) { $env:FREEBSD_VM_NAME } else { "FreeBSD" }); User = $(if ($env:FREEBSD_HOST_USER) { $env:FREEBSD_HOST_USER } else { "freebsd" }); Ip = $env:FREEBSD_HOST_IP }
		"ob" = @{ Name = $(if ($env:OPENBSD_VM_NAME) { $env:OPENBSD_VM_NAME } else { "OpenBSD" }); User = $(if ($env:OPENBSD_HOST_USER) { $env:OPENBSD_HOST_USER } else { "openbsd" }); Ip = $env:OPENBSD_HOST_IP }
		"nb" = @{ Name = $(if ($env:NETBSD_VM_NAME) { $env:NETBSD_VM_NAME } else { "NetBSD" }); User = $(if ($env:NETBSD_HOST_USER) { $env:NETBSD_HOST_USER } else { "netbsd" }); Ip = $env:NETBSD_HOST_IP }
	}
	$meta = $vmMap[$GuestId]
	if (-not $meta) { _ui_err "Guest desconhecido: $GuestId"; return }
	$extra = if ($Rest -and $Rest.Count -gt 1) { @($Rest[1..($Rest.Count - 1)]) } else { @() }

	if ($action -eq "create" -or $action -eq "init" -or $action -eq "bootstrap") {
		$sh = Get-Msys2Shell
		if (-not $sh) { _ui_err "MSYS2/POSIX shell necessário para $action."; $global:LASTEXITCODE = 1; return }
		$setupScript = if ($action -eq "bootstrap") { "bootstrap.sh" } else { "vm-create.sh" }
		$argStr = ($extra | ForEach-Object { "'$($_ -replace "'", "'\''")'" }) -join " "
		if ($action -eq "bootstrap") {
			$ipVal = if ($meta.Ip) { $meta.Ip } else { "" }
			& $sh -lc "SETUP_DIR='${env:SETUP_DIR}'; [ -z `"`$SETUP_DIR`" ] && SETUP_DIR=`"`$HOME/.local/share/setup`"; sh `"`$SETUP_DIR/common/vm/$setupScript`" '$GuestId' '$($meta.User)' '$ipVal' $argStr"
		} else {
			& $sh -lc "SETUP_DIR='${env:SETUP_DIR}'; [ -z `"`$SETUP_DIR`" ] && SETUP_DIR=`"`$HOME/.local/share/setup`"; sh `"`$SETUP_DIR/common/vm/$setupScript`" '$GuestId' --name '$($meta.Name)' $argStr"
		}
		return
	}

	$hvScript = _Resolve-HyperVScript
	if (-not $hvScript) { _ui_err "Script Setup\common\vm\backend-hyperv.ps1 não encontrado."; $global:LASTEXITCODE = 1; return }

	switch ($action) {
		{ $_ -in @("--start", "-s", "start", "up") }      { & $hvScript start $meta.Name; return }
		{ $_ -in @("--stop", "--close", "-c", "-k", "stop", "down", "poweroff") } { & $hvScript stop $meta.Name; return }
		{ $_ -in @("--restart", "-r", "restart", "reboot") } { & $hvScript restart $meta.Name; return }
		{ $_ -in @("--status", "--list", "-l", "status", "list", "info") } { & $hvScript status $meta.Name; return }
		{ $_ -in @("--console", "console") }              { & $hvScript console $meta.Name; return }
		{ $_ -in @("destroy", "rm", "delete") }           { & $hvScript destroy $meta.Name @extra; return }
		{ $_ -in @("snapshot", "snap") }                  { & $hvScript snapshot $meta.Name @extra; return }
		"ip"                                              { & $hvScript ip $meta.Name; return }
		"ssh" {
			$null = & $hvScript ensure $meta.Name
			$ip = if ($meta.Ip) { $meta.Ip } else { (& $hvScript ip $meta.Name | Select-Object -First 1) }
			if (-not $ip) { _ui_err "IP não resolvido para $($meta.Name)."; $global:LASTEXITCODE = 1; return }
			ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new "$($meta.User)@$ip" @extra
			return
		}
		"" {
			$null = & $hvScript ensure $meta.Name
			$ip = if ($meta.Ip) { $meta.Ip } else { (& $hvScript ip $meta.Name | Select-Object -First 1) }
			if (-not $ip) { _ui_err "IP não resolvido para $($meta.Name)."; $global:LASTEXITCODE = 1; return }
			ssh -t -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new "$($meta.User)@$ip"
			return
		}
		default {
			$null = & $hvScript ensure $meta.Name
			$ip = if ($meta.Ip) { $meta.Ip } else { (& $hvScript ip $meta.Name | Select-Object -First 1) }
			if (-not $ip) { _ui_err "IP não resolvido para $($meta.Name)."; $global:LASTEXITCODE = 1; return }
			ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new "$($meta.User)@$ip" @Rest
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

if (Get-Command "carapace" -ErrorAction SilentlyContinue) {
	$env:CARAPACE_BRIDGES = "zsh,fish,bash,inshellisense"
	carapace _carapace powershell | Out-String | Invoke-Expression
} else {
	$ghCmd = Get-Command "gh" -ErrorAction SilentlyContinue
	if ($ghCmd) {
		$compCacheDir = Join-Path $(if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { $env:TEMP }) "shell\completions"
		$ghCompFile = Join-Path $compCacheDir "gh.ps1"
		try {
			if (-not [System.IO.File]::Exists($ghCompFile) -or ((Get-Item -LiteralPath $ghCompFile).Length -lt 100)) {
				if (-not [System.IO.Directory]::Exists($compCacheDir)) {
					[System.IO.Directory]::CreateDirectory($compCacheDir) | Out-Null
				}
				$ghScript = (& $ghCmd.Source completion -s powershell 2>$null | Out-String)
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
	if (Get-Command "winget" -ErrorAction SilentlyContinue) {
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
