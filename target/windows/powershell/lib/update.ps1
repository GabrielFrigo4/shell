# ----------------------------------------------------------------
# Module: PowerShell Ecosystem & System Updaters (Lazy-Loaded)
# ----------------------------------------------------------------

### ================================
### ATUALIZACAO
### ================================

function Update-Winget {
	if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
		_ui_info "Winget não encontrado no sistema."
		return
	}
	_ui_step "Atualizando pacotes via Winget..."
	winget upgrade --all --accept-package-agreements --accept-source-agreements --silent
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
	try {
		$process = Start-Process -FilePath "choco" -ArgumentList "upgrade","all","-y" -Verb RunAs -PassThru -WindowStyle Normal -ErrorAction Stop
		if ($null -eq $process) { _ui_warn "Atualização Chocolatey cancelada."; return }
		Wait-Process -InputObject $process
		if ($process.ExitCode -eq 0) { _ui_ok "Chocolatey atualizado com sucesso!" } else { _ui_err "Chocolatey retornou codigo $($process.ExitCode)." }
	} catch {
		_ui_warn "Elevação UAC cancelada ou falhou no Chocolatey: $($_.Exception.Message)"
	}
}

function Update-Windows {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[switch]$AutoReboot,
		[alias("h")][switch]$Help,
		[alias("i")][switch]$Info,
		[Parameter(ValueFromRemainingArguments=$true)][string[]]$ExtraArgs
	)
	foreach ($a in $ExtraArgs) {
		switch ($a) {
			{ $_ -in @("--help", "-h") } { $Help = $true }
			{ $_ -in @("--info", "-i") } { $Info = $true }
			{ $_ -in @("--dry-run", "-n") } { $DryRun = $true }
			{ $_ -in @("--status", "-s") } { $Status = $true }
			"--auto-reboot" { $AutoReboot = $true }
		}
	}
	if ($Info) { _Show-UpdateCmdInfo 'upwin'; return }
	if ($Help) {
		Write-Host "Uso: Update-Windows [-Status] [-DryRun] [-AutoReboot] [-Help] (alias: upwin, update-windows)"
		return
	}
	if (-not (Get-Module -ListAvailable -Name PSWindowsUpdate -ErrorAction SilentlyContinue)) {
		_ui_warn "Modulo PSWindowsUpdate nao encontrado. Instale com: Install-Module PSWindowsUpdate -Scope CurrentUser"
		return
	}
	$pw = Join-Path $PSHOME "pwsh.exe"
	if (-not (Test-Path -LiteralPath $pw)) { $pw = "pwsh" }
	if ($Status) {
		_ui_step "Verificando atualizacoes pendentes do Windows..."
		& $pw -NoProfile -Command "Get-WindowsUpdate"
		return
	}
	$rebootFlag = if ($AutoReboot) { " -AutoReboot" } else { " -IgnoreReboot" }
	$cmd = "Get-WindowsUpdate -AcceptAll -Install$rebootFlag"
	if ($DryRun) {
		_ui_sub "[DRY-RUN] $pw -Command $cmd"
		return
	}
	_ui_step "Executando Windows Update..."
	try {
		$process = Start-Process -FilePath $pw -ArgumentList "-NoProfile -Command $cmd" -Verb RunAs -PassThru -WindowStyle Normal -ErrorAction Stop
		if ($null -eq $process) { _ui_warn "Windows Update cancelado."; return }
		Wait-Process -InputObject $process
		if ($process.ExitCode -eq 0) { _ui_ok "Windows Update finalizado!" } else { _ui_err "Windows Update retornou codigo $($process.ExitCode)." }
	} catch {
		_ui_warn "Elevação UAC cancelada ou falhou no Windows Update: $($_.Exception.Message)"
	}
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
	$st = git -C $RepoPath status --porcelain --ignore-submodules=all 2>$null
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
	$hasStaleSubs = $false
	if (Test-Path (Join-Path $RepoPath ".gitmodules")) {
		$staleSubs = @()
		$rawDiff = git -C $RepoPath diff --raw --ignore-submodules=dirty 2>$null
		foreach ($line in $rawDiff) {
			if ($line -match '^:160000 160000 \S+ \S+ \S+\t(.+)$') {
				$staleSubs += $Matches[1]
			}
		}
		if ($staleSubs.Count -gt 0) {
			$hasStaleSubs = $true
			$joined = $staleSubs -join ", "
			_ui_warn "Ponteiros de submódulo desatualizados em $RepoPath ($joined): faça commit/push no superprojeto."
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
		if ((Test-Path (Join-Path $RepoPath ".gitmodules")) -and -not $hasStaleSubs) {
			git -C $RepoPath submodule update --init --recursive *>$null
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

function _Find-GitRepos {
	param(
		[Parameter(Mandatory = $true)][string]$RootPath,
		[switch]$Descending
	)
	$seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	$repos = @(Get-ChildItem -Path $RootPath -Recurse -Depth 3 -Force -Filter ".git" -ErrorAction SilentlyContinue |
		Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' } |
		ForEach-Object { [System.IO.Path]::GetDirectoryName($_.FullName) } |
		Where-Object { $_ -and $seen.Add($_) })
	if ($Descending) {
		return @($repos | Sort-Object { $_.Split([IO.Path]::DirectorySeparatorChar).Count } -Descending)
	}
	return @($repos | Sort-Object { $_.Split([IO.Path]::DirectorySeparatorChar).Count })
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

	$repos = _Find-GitRepos -RootPath $targetPath
	if (-not $repos) {
		_ui_info "Nenhum repositório Git encontrado em $targetPath (profundidade máxima: 3)."
		return
	}

	$gitFails = 0
	foreach ($repoDir in $repos) {
		$branch = git -C $repoDir branch --show-current 2>$null
		if (-not $branch) { $branch = "detached" }

		if ($Status) {
			$st = git -C $repoDir status -s 2>$null
			$unpushed = git -C $repoDir cherry -v 2>$null
			if ($st -or $unpushed) {
				_ui_warn "$repoDir [$branch]: divergências detectadas"
				if ($unpushed) { _ui_sub "Commits pendentes de push" }
				if ($st) { $st | Select-Object -First 5 | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkGray } }
			} else {
				_ui_ok "$repoDir [$branch]: sincronizado e limpo"
			}
		} elseif ($DryRun) {
			_ui_sub "[DRY-RUN PULL] $repoDir [$branch]"
		} else {
			_ui_sub "Atualizando $repoDir..."
			if (-not (_Invoke-GitPullResilient $repoDir -CleanProd:(_Test-ProdRepo $repoDir))) { $gitFails++ }
		}
	}
	Write-Host ""
	if ($gitFails -gt 0) { _ui_err "Operação Git concluída com $gitFails falha(s)!"; $global:LASTEXITCODE = 1 } else { _ui_ok "Operação Git concluída!" }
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

	$repos = _Find-GitRepos -RootPath $targetPath -Descending
	if (-not $repos) {
		_ui_info "Nenhum repositório Git encontrado em $targetPath (profundidade máxima: 3)."
		return
	}

	foreach ($repoDir in $repos) {
		$unpushed = git -C $repoDir cherry -v 2>$null
		$branch = git -C $repoDir branch --show-current 2>$null
		if (-not $branch) { $branch = "detached" }

		if ($unpushed) {
			if ($Status) {
				_ui_warn "$repoDir [$branch]: commits pendentes de envio"
				$unpushed | ForEach-Object { _ui_sub "$_" }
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
				foreach ($sub in @("PowerShell")) {
					$candDir = Join-Path $baseDoc $sub
					if (Test-Path $candDir) { $null = $pwshDirs.Add($candDir) }
				}
			}
			foreach ($pDir in $pwshDirs) {
				$synced = $false
				if (_Sync-PhysicalFile $pwshScript (Join-Path $pDir "profile.ps1")) { $synced = $true }
				if (_Sync-PhysicalFile $pwshVisual (Join-Path $pDir "Microsoft.PowerShell_profile.ps1")) { $synced = $true }
				$pwshLibSrc = Join-Path $target "target\windows\powershell\lib"
				if (Test-Path -LiteralPath $pwshLibSrc) {
					$pwshLibDst = Join-Path $pDir "lib"
					if (-not (Test-Path -LiteralPath $pwshLibDst)) { New-Item -ItemType Directory -Path $pwshLibDst -Force | Out-Null }
					foreach ($lf in (Get-ChildItem -LiteralPath $pwshLibSrc -Filter "*.ps1" -File -ErrorAction SilentlyContinue)) {
						if (_Sync-PhysicalFile $lf.FullName (Join-Path $pwshLibDst $lf.Name)) { $synced = $true }
					}
				}
				if ($synced) {
					_ui_sub "Sincronizados perfis físicos PowerShell em: $pDir"
				}
			}

			if ($env:APPDATA) {
				$appNu = Join-Path $env:APPDATA "nushell"
				$nuSrc = Join-Path $target "target\common\nushell"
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
					$clinkLibSrc = Join-Path $cmdSrc "lib"
					if (Test-Path -LiteralPath $clinkLibSrc) {
						$clinkLibDst = Join-Path $appClink "lib"
						if (-not (Test-Path -LiteralPath $clinkLibDst)) { New-Item -ItemType Directory -Path $clinkLibDst -Force | Out-Null }
						foreach ($lf in (Get-ChildItem -LiteralPath $clinkLibSrc -Filter "*.lua" -File -ErrorAction SilentlyContinue)) {
							if (_Sync-PhysicalFile $lf.FullName (Join-Path $clinkLibDst $lf.Name)) { $clinkSynced = $true }
						}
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
		Clean-Cache
		_ui_ok "Universal Shell atualizado com sucesso!"
	} else {
		_ui_info "Repositório do Shell não encontrado."
	}
}

function Reinstall-Shell {
	Clean-Cache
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
	$iters = 8
	$gateMode = $false
	$expectIter = $false
	foreach ($a in $args) {
		if ($expectIter) {
			if ($a -match '^\d+$') { $iters = [int]$a }
			$expectIter = $false
			continue
		}
		switch -Regex ($a) {
			'^(--help|-h)$' {
				Write-Host "Uso: bench-shell [ITERACOES] [-i N|--iterations N] [--gate] [--info] [-h] (aliases: bsh, shell-bench)"
				return
			}
			'^(--info)$' { _Show-UpdateCmdInfo 'bsh'; return }
			'^(--gate|-g)$' { $gateMode = $true }
			'^(--iterations|--iters|-i)$' { $expectIter = $true }
			'^(--iterations=|--iters=|-i=)(\d+)$' { $iters = [int]$Matches[2] }
			'^(\d+)$' { $iters = [int]$Matches[1] }
		}
	}
	if ($iters -lt 1) { $iters = 8 }
	$p2 = 1
	while ($p2 -lt $iters) { $p2 *= 2 }
	$iters = $p2

	$pwshExe = Join-Path $PSHOME "pwsh.exe"
	if (-not (Test-Path -LiteralPath $pwshExe)) {
		$cmdObj = Get-Command "pwsh" -CommandType Application -ErrorAction SilentlyContinue
		$pwshExe = if ($cmdObj) { $cmdObj.Source } else { "pwsh" }
	}

	function _Get-Median([double[]]$Values) {
		$sorted = $Values | Sort-Object
		$n = $sorted.Count
		if ($n -eq 0) { return 0.0 }
		if ($n % 2 -eq 1) { return [double]$sorted[[int]($n / 2)] }
		return ([double]$sorted[($n / 2) - 1] + [double]$sorted[$n / 2]) / 2.0
	}

	_ui_step "Medindo latencia do PowerShell ($iters iteracoes, 2 warmups, standard: 2^n)..."
	for ($w = 0; $w -lt 2; $w++) {
		& $pwshExe -NoLogo -NoProfile -Command "exit" | Out-Null
		& $pwshExe -NoLogo -Command "exit" | Out-Null
	}
	$cleanTimes = @()
	$fullTimes = @()
	for ($i = 0; $i -lt $iters; $i++) {
		$sw = [System.Diagnostics.Stopwatch]::StartNew()
		& $pwshExe -NoLogo -NoProfile -Command "exit" | Out-Null
		$sw.Stop()
		$cleanTimes += $sw.Elapsed.TotalMilliseconds
	}
	for ($i = 0; $i -lt $iters; $i++) {
		$sw = [System.Diagnostics.Stopwatch]::StartNew()
		& $pwshExe -NoLogo -Command "exit" | Out-Null
		$sw.Stop()
		$fullTimes += $sw.Elapsed.TotalMilliseconds
	}

	$cleanMed = _Get-Median $cleanTimes
	$fullMed  = _Get-Median $fullTimes
	$cleanStats = $cleanTimes | Measure-Object -Minimum -Maximum
	$fullStats  = $fullTimes  | Measure-Object -Minimum -Maximum
	$overhead = [Math]::Max(0.0, $fullMed - $cleanMed)

	$isCi = [bool]$env:CI
	$ultraLimit = if ($isCi) { 256.0 } else { 128.0 }
	$passLimit  = if ($isCi) { 512.0 } else { 256.0 }
	$warnLimit  = if ($isCi) { 1024.0 } else { 512.0 }
	$status = if ($overhead -lt $ultraLimit) { "ULTRA" }
		elseif ($overhead -lt $passLimit) { "PASS" }
		elseif ($overhead -le $warnLimit) { "WARN" }
		else { "FAIL" }

	Write-Host ""
	Write-Host "MODE                 MEDIAN     MIN        MAX        STATUS"
	Write-Host "----------------------------------------------------------------"
	Write-Host ("{0,-20} {1,6:F1}ms   {2,6:F1}ms   {3,6:F1}ms" -f "pwsh limpo", $cleanMed, $cleanStats.Minimum, $cleanStats.Maximum)
	Write-Host ("{0,-20} {1,6:F1}ms   {2,6:F1}ms   {3,6:F1}ms" -f "pwsh + perfil", $fullMed, $fullStats.Minimum, $fullStats.Maximum)
	Write-Host ("{0,-20} {1,6:F1}ms   {2,-10} (delta target: < {3:F0}ms, U < {4:F0}ms, W <= {5:F0}ms)" -f "Overhead do perfil", $overhead, $status, $passLimit, $ultraLimit, $warnLimit)
	Write-Host ""
	if ($status -eq "FAIL") {
		_ui_err ("Benchmark PowerShell FALHOU (delta do perfil: +{0:F1} ms > {1:F0} ms)" -f $overhead, $warnLimit)
		if ($gateMode) { $global:LASTEXITCODE = 1 }
	} else {
		_ui_ok ("Benchmark PowerShell concluido [{0}] (mediana: {1:F1} ms, delta: +{2:F1} ms)" -f $status, $fullMed, $overhead)
		$global:LASTEXITCODE = 0
	}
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
			foreach ($pat in @("zoxide_init.ps1*", "carapace_init.ps1*", "ssh_keys_sig")) {
				Get-ChildItem -Path $shellCacheDir -Filter $pat -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
			}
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

function _Show-UpdateCmdInfo([string]$CmdName) {
	$cmdInfoLib = _Resolve-PwshLib 'cmd-info.ps1'
	if ($cmdInfoLib) { . $cmdInfoLib; Show-ShellCmdInfo $CmdName }
}

function Update-System {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("h")][switch]$Help,
		[alias("i")][switch]$Info,
		[Parameter(ValueFromRemainingArguments=$true)][string[]]$ExtraArgs
	)
	foreach ($a in $ExtraArgs) {
		switch ($a) {
			{ $_ -in @("--help", "-h") } { $Help = $true }
			{ $_ -in @("--info", "-i") } { $Info = $true }
			{ $_ -in @("--dry-run", "-n") } { $DryRun = $true }
			{ $_ -in @("--status", "-s") } { $Status = $true }
		}
	}
	if ($Info) { _Show-UpdateCmdInfo 'upsys'; return }
	if ($Help) {
		Write-Host "Uso: Update-System [-Status] [-DryRun] [-Help] (alias: upsys)"
		return
	}
	if ($Status) {
		_ui_step "Status dos gerenciadores de pacotes do sistema..."
		if (Get-Command winget -ErrorAction SilentlyContinue) { _ui_ok "winget: $(& winget --version)" }
		if (Get-Command scoop -ErrorAction SilentlyContinue)  { _ui_ok "scoop disponível" }
		if (Get-Command choco -ErrorAction SilentlyContinue)  { _ui_ok "choco: $(& choco --version)" }
		return
	}
	if ($DryRun) {
		_ui_sub "[DRY-RUN] winget upgrade --all / scoop update * / choco upgrade all"
		return
	}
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
		pwsh -NoProfile -Command "Start-Process choco -ArgumentList 'cache remove' -Verb RunAs -Wait" 2>$null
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
		$prevWslUtf8 = $env:WSL_UTF8
		$env:WSL_UTF8 = "1"
		try {
			& $wslBin --version 2>$null
			& $wslBin -l -v 2>$null
		} finally {
			$env:WSL_UTF8 = $prevWslUtf8
		}
		return
	}
	if ($DryRun) {
		_ui_sub "[DRY-RUN] $wslBin --update"
		return
	}
	_ui_step "Atualizando WSL ($wslBin --update)..."
	$prevEnc = [Console]::OutputEncoding
	try {
		[Console]::OutputEncoding = [System.Text.Encoding]::Unicode
		$wslLines = & $wslBin --update 2>&1
		$wslExit = $LASTEXITCODE
	} finally {
		[Console]::OutputEncoding = $prevEnc
	}
	$wslText = (($wslLines | ForEach-Object { $_.ToString() }) -join "`n").Replace("`0", "").Trim()
	if ($wslText) { Write-Host $wslText }
	if ($wslExit -eq 0) {
		_ui_ok "WSL atualizado com sucesso!"
		return
	}
	if ($wslText -match 'HTTP_E_STATUS_FORBIDDEN|\(403\)|Forbidden') {
		_ui_warn "Rate limit anônimo da API do GitHub (60 req/h por IP) atingido pelo wsl.exe (HTTP 403)."
		$wgCmd = Get-Command winget -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
		if ($wgCmd) {
			_ui_sub "Acionando fallback via Winget (Microsoft.WSL)..."
			& $wgCmd.Source upgrade --id Microsoft.WSL -e --accept-source-agreements --accept-package-agreements
			if ($LASTEXITCODE -eq 0 -or $LASTEXITCODE -eq -1978335189) {
				_ui_ok "WSL verificado/atualizado via Winget!"
			} else {
				_ui_warn "Fallback via Winget não concluiu atualização (código $LASTEXITCODE). Tente mais tarde ou pela Microsoft Store."
			}
		} else {
			_ui_info "Tente novamente mais tarde ou atualize via Microsoft Store / winget upgrade Microsoft.WSL."
		}
		return
	}
	if ($wslText -match 'INTERNET_NAME_NOT_RESOLVED|TIMEOUT|CANNOT_CONNECT|HTTP_E_STATUS_SERVICE_UNAVAIL') {
		_ui_warn "Não foi possível contatar o servidor de atualizações do WSL (sem rede ou indisponível)."
		return
	}
	_ui_err "Falha ao atualizar WSL (código $wslExit)."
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

function Update-Npm {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("y")][switch]$Yes,
		[alias("h")][switch]$Help,
		[alias("i")][switch]$Info,
		[Parameter(ValueFromRemainingArguments=$true)][string[]]$ExtraArgs
	)
	foreach ($a in $ExtraArgs) {
		switch ($a) {
			{ $_ -in @("--help", "-h") } { $Help = $true }
			{ $_ -in @("--info", "-i") } { $Info = $true }
			{ $_ -in @("--dry-run", "-n") } { $DryRun = $true }
			{ $_ -in @("--status", "-s") } { $Status = $true }
			{ $_ -in @("--yes", "-y") } { $Yes = $true }
		}
	}
	if ($Info) { _Show-UpdateCmdInfo 'upnpm'; return }
	if ($Help) {
		Write-Host "Uso: Update-Npm [-Status] [-DryRun] [-Yes] [-Help] (alias: upnpm, update-npm)"
		return
	}
	if (-not (Get-Command npm -CommandType Application -ErrorAction SilentlyContinue)) {
		_ui_err "npm não encontrado no sistema."
		return
	}
	if ($Status) {
		$ver = (& npm --version 2>$null)
		$pfx = (& npm prefix -g 2>$null)
		_ui_ok "npm $ver (prefixo: $pfx)"
		& npm outdated -g 2>$null
		return
	}
	if ($DryRun) {
		_ui_sub "[DRY-RUN] npm update -g"
		return
	}
	_ui_step "Atualizando pacotes globais via npm..."
	$outdated = (& npm outdated -g --parseable --loglevel=error 2>$null)
        if ($LASTEXITCODE -eq 0 -and -not $outdated) {
            _ui_ok 'Pacotes globais do npm ja estao atualizados!'
            return
        }
        & npm update -g --ignore-scripts --loglevel=error --no-audit --no-fund
	if ($LASTEXITCODE -eq 0) { _ui_ok "Pacotes globais do npm atualizados!" }
}

function _Invoke-ToolUpdate {
	param(
		[string]$Name,
		[string]$Bin,
		[string[]]$StatusArgs,
		[string[]]$UpdateArgs,
		[switch]$Status,
		[switch]$DryRun,
		[switch]$Help,
		[switch]$Info,
		[string]$AliasName
	)
	if ($Info) { _Show-UpdateCmdInfo $AliasName; return }
	if ($Help) { Write-Host "Uso: update-$Name [-Status] [-DryRun] [-Help] (alias: $AliasName)"; return }
	if (-not (Get-Command $Bin -CommandType Application -ErrorAction SilentlyContinue)) {
		_ui_info "$Name ($Bin) nao instalado."
		return
	}
	if ($Status) {
		$ver = (& $Bin @StatusArgs 2>$null | Select-Object -First 1)
		_ui_ok "${Name}: $ver"
	} elseif ($DryRun) {
		_ui_sub "[DRY-RUN] $Bin $($UpdateArgs -join ' ')"
	} else {
		_ui_step "Atualizando $Name..."
		& $Bin @UpdateArgs
		if ($LASTEXITCODE -eq 0) { _ui_ok "$Name atualizado!" } else { _ui_warn "$Name retornou codigo $LASTEXITCODE." }
	}
}

function update-pnpm     { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ToolUpdate -Name pnpm -Bin pnpm -StatusArgs @("--version") -UpdateArgs @("update","-g") -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info -AliasName uppnpm }
function update-bun      { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ToolUpdate -Name bun -Bin bun -StatusArgs @("--version") -UpdateArgs @("upgrade") -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info -AliasName upbun }
function update-deno     { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ToolUpdate -Name deno -Bin deno -StatusArgs @("--version") -UpdateArgs @("upgrade") -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info -AliasName updeno }
function update-uv       { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ToolUpdate -Name uv -Bin uv -StatusArgs @("--version") -UpdateArgs @("tool","upgrade","--all") -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info -AliasName upuv }
function update-pipx     { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ToolUpdate -Name pipx -Bin pipx -StatusArgs @("--version") -UpdateArgs @("upgrade-all") -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info -AliasName uppipx }
function update-rustup   { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ToolUpdate -Name rustup -Bin rustup -StatusArgs @("--version") -UpdateArgs @("update") -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info -AliasName uprust }
function update-cargo    { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ToolUpdate -Name cargo -Bin cargo -StatusArgs @("--version") -UpdateArgs @("install-update","-a") -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info -AliasName upcargo }
function _Invoke-ManagedLangUpdate {
	param([string]$Name, [string]$Bin, [string]$WingetId, [string]$ScoopPkg, [string]$AliasName, [switch]$Status, [switch]$DryRun, [switch]$Help, [switch]$Info)
	if ($Info) { _Show-UpdateCmdInfo $AliasName; return }
	if ($Help) { Write-Host "Uso: $AliasName [-Status] [-DryRun] [-Help]"; return }
	if (-not (Get-Command $Bin -CommandType Application -ErrorAction SilentlyContinue)) { _ui_info "$Name não instalado."; return }
	if ($Status) { & $Bin version; return }
	if (Get-Command scoop -CommandType Application -ErrorAction SilentlyContinue) {
		$hasScoop = (& scoop list $ScoopPkg 2>$null | Out-String) -match $ScoopPkg
		if ($hasScoop) {
			if ($DryRun) { _ui_sub "[DRY-RUN] scoop update $ScoopPkg" } else { & scoop update $ScoopPkg }
			return
		}
	}
	if (Get-Command winget -CommandType Application -ErrorAction SilentlyContinue) {
		if ($DryRun) { _ui_sub "[DRY-RUN] winget upgrade --id $WingetId --exact --accept-source-agreements --accept-package-agreements" }
		else { & winget upgrade --id $WingetId --exact --accept-source-agreements --accept-package-agreements }
		return
	}
	_ui_info "Atualize $Name via gerenciador de pacotes do sistema."
}
function update-go       { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ManagedLangUpdate -Name go -Bin go -WingetId GoLang.Go -ScoopPkg go -AliasName upgo -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info }
function update-zig      { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ManagedLangUpdate -Name zig -Bin zig -WingetId zig.zig -ScoopPkg zig -AliasName upzig -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info }
function update-gem      { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ToolUpdate -Name gem -Bin gem -StatusArgs @("--version") -UpdateArgs @("update","--user-install") -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info -AliasName upgem }
function update-composer { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ToolUpdate -Name composer -Bin composer -StatusArgs @("--version") -UpdateArgs @("global","update") -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info -AliasName upcomposer }
function update-mise     { param([alias("s")][switch]$Status,[alias("n")][switch]$DryRun,[alias("h")][switch]$Help,[alias("i")][switch]$Info) _Invoke-ToolUpdate -Name mise -Bin mise -StatusArgs @("--version") -UpdateArgs @("upgrade") -Status:$Status -DryRun:$DryRun -Help:$Help -Info:$Info -AliasName upmise }

Set-Alias "uppnpm" "update-pnpm" -Force -Option AllScope
Set-Alias "upbun" "update-bun" -Force -Option AllScope
Set-Alias "updeno" "update-deno" -Force -Option AllScope
Set-Alias "upuv" "update-uv" -Force -Option AllScope
Set-Alias "uppipx" "update-pipx" -Force -Option AllScope
Set-Alias "uprust" "update-rustup" -Force -Option AllScope
Set-Alias "uprustup" "update-rustup" -Force -Option AllScope
Set-Alias "upcargo" "update-cargo" -Force -Option AllScope
Set-Alias "upgo" "update-go" -Force -Option AllScope
Set-Alias "upzig" "update-zig" -Force -Option AllScope
Set-Alias "upgem" "update-gem" -Force -Option AllScope
Set-Alias "upcomposer" "update-composer" -Force -Option AllScope
Set-Alias "upmise" "update-mise" -Force -Option AllScope

function Update-Tools {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("y")][switch]$Yes,
		[alias("h")][switch]$Help,
		[alias("i")][switch]$Info,
		[Parameter(ValueFromRemainingArguments=$true)][string[]]$ExtraArgs
	)
	foreach ($a in $ExtraArgs) {
		switch ($a) {
			{ $_ -in @("--help", "-h") } { $Help = $true }
			{ $_ -in @("--info", "-i") } { $Info = $true }
			{ $_ -in @("--dry-run", "-n") } { $DryRun = $true }
			{ $_ -in @("--status", "-s") } { $Status = $true }
			{ $_ -in @("--yes", "-y") } { $Yes = $true }
		}
	}
	if ($Info) { _Show-UpdateCmdInfo 'uptls'; return }
	if ($Help) {
		Write-Host "Uso: Update-Tools [-Status] [-DryRun] [-Yes] [-Help] (alias: uptls, update-tools)"
		return
	}
	_ui_step "Atualizando ferramentas globais de linguagem e CLIs..."
	if (Get-Command npm -CommandType Application -ErrorAction SilentlyContinue) { Update-Npm -Status:$Status -DryRun:$DryRun -Yes:$Yes }
	if (Get-Command pnpm -CommandType Application -ErrorAction SilentlyContinue) { update-pnpm -Status:$Status -DryRun:$DryRun }
	if (Get-Command bun -CommandType Application -ErrorAction SilentlyContinue) { update-bun -Status:$Status -DryRun:$DryRun }
	if (Get-Command deno -CommandType Application -ErrorAction SilentlyContinue) { update-deno -Status:$Status -DryRun:$DryRun }
	if (Get-Command uv -CommandType Application -ErrorAction SilentlyContinue) { update-uv -Status:$Status -DryRun:$DryRun }
	if (Get-Command pipx -CommandType Application -ErrorAction SilentlyContinue) { update-pipx -Status:$Status -DryRun:$DryRun }
	if (Get-Command rustup -CommandType Application -ErrorAction SilentlyContinue) { update-rustup -Status:$Status -DryRun:$DryRun }
	if (Get-Command cargo-install-update -CommandType Application -ErrorAction SilentlyContinue) { update-cargo -Status:$Status -DryRun:$DryRun }
	if (Get-Command gem -CommandType Application -ErrorAction SilentlyContinue) { update-gem -Status:$Status -DryRun:$DryRun }
	if (Get-Command composer -CommandType Application -ErrorAction SilentlyContinue) { update-composer -Status:$Status -DryRun:$DryRun }
	if (Get-Command mise -CommandType Application -ErrorAction SilentlyContinue) { update-mise -Status:$Status -DryRun:$DryRun }
	if (Get-Command agy -CommandType Application -ErrorAction SilentlyContinue) { Update-Agy -Status:$Status -DryRun:$DryRun }
	if (Get-Command wsl.exe -CommandType Application -ErrorAction SilentlyContinue) { Update-Wsl -Status:$Status -DryRun:$DryRun }
	_ui_ok "Ferramentas globais processadas!"
}

function Update-Packages {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("y")][switch]$Yes,
		[alias("h")][switch]$Help,
		[alias("i")][switch]$Info,
		[Parameter(ValueFromRemainingArguments=$true)][string[]]$ExtraArgs
	)
	foreach ($a in $ExtraArgs) {
		switch ($a) {
			{ $_ -in @("--help", "-h") } { $Help = $true }
			{ $_ -in @("--info", "-i") } { $Info = $true }
			{ $_ -in @("--dry-run", "-n") } { $DryRun = $true }
			{ $_ -in @("--status", "-s") } { $Status = $true }
			{ $_ -in @("--yes", "-y") } { $Yes = $true }
		}
	}
	if ($Info) { _Show-UpdateCmdInfo 'uppm'; return }
	if ($Help) {
		Write-Host "Uso: Update-Packages [-Status] [-DryRun] [-Yes] [-Help] (alias: uppm, update-packages)"
		return
	}
	_ui_step "Atualizando pacotes via gerenciadores Windows (winget / scoop / choco)..."
	$ran = $false
	if (Get-Command winget -CommandType Application -ErrorAction SilentlyContinue) {
		$ran = $true
		if ($Status) { & winget upgrade }
		elseif ($DryRun) { _ui_sub "[DRY-RUN] winget upgrade --all --accept-source-agreements --accept-package-agreements" }
		else { & winget upgrade --all --accept-source-agreements --accept-package-agreements }
	}
	if (Get-Command scoop -CommandType Application -ErrorAction SilentlyContinue) {
		$ran = $true
		if ($Status) { & scoop status }
		elseif ($DryRun) { _ui_sub "[DRY-RUN] scoop update *" }
		else { & scoop update; & scoop update * }
	}
	if (Get-Command choco -CommandType Application -ErrorAction SilentlyContinue) {
		$ran = $true
		if ($Status) { & choco outdated }
		elseif ($DryRun) { _ui_sub "[DRY-RUN] choco upgrade all -y" }
		else { Update-Choco }
	}
	if ($ran) { _ui_ok "Gerenciadores de pacotes Windows processados!" } else { _ui_info "Nenhum gerenciador extra encontrado (winget/scoop/choco)." }
}

function Update-Environment {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("h")][switch]$Help,
		[alias("i")][switch]$Info,
		[Parameter(ValueFromRemainingArguments=$true)][string[]]$ExtraArgs
	)
	foreach ($a in $ExtraArgs) {
		switch ($a) {
			{ $_ -in @("--help", "-h") } { $Help = $true }
			{ $_ -in @("--info", "-i") } { $Info = $true }
			{ $_ -in @("--dry-run", "-n") } { $DryRun = $true }
			{ $_ -in @("--status", "-s") } { $Status = $true }
		}
	}
	if ($Info) { _Show-UpdateCmdInfo 'upenv'; return }
	if ($Help) {
		Write-Host "Uso: Update-Environment [-Status] [-DryRun] [-Help] (alias: upenv, update-environment)"
		return
	}
	$setupCandidates = @($env:SETUP_DIR, (Join-Path $HOME ".local\share\setup"), (Join-Path $HOME ".config\setup"), (Join-Path $HOME ".setup"))
	if ($MsysHome) { $setupCandidates += (Join-Path $MsysHome ".local\share\setup") }
	$hasSetup = [bool]($setupCandidates | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -First 1)
	$hasProfile = [bool](@($env:PROFILE_DIR, (Join-Path $HOME ".local\share\profile"), (Join-Path $HOME ".config\profile"), (Join-Path $HOME ".profile_repo")) | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -First 1)
	$hasVault = [bool](@($env:VAULT_DIR, (Join-Path $HOME ".local\share\vault"), (Join-Path $HOME ".config\vault"), (Join-Path $HOME ".vault")) | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -First 1)
	$hasEditors = [bool](@((Join-Path $HOME ".config\nvim"), (Join-Path $HOME ".config\emacs"), (Join-Path $env:APPDATA ".emacs.d"), (Join-Path $env:LOCALAPPDATA "nvim")) | Where-Object { $_ -and (Test-Path (Join-Path $_ ".git")) } | Select-Object -First 1)
	if ($hasSetup) { Update-Setup -Status:$Status -DryRun:$DryRun }
	if ($hasProfile) { Update-Profile -Status:$Status -DryRun:$DryRun }
	if ($hasVault) { Update-Vault -Status:$Status -DryRun:$DryRun }
	Update-Shell -Status:$Status -DryRun:$DryRun
	if ($hasEditors) { Update-Editors -Status:$Status -DryRun:$DryRun }
}

function Update-All {
	param(
		[alias("s")][switch]$Status,
		[alias("n")][switch]$DryRun,
		[alias("h")][switch]$Help,
		[alias("i")][switch]$Info,
		[Parameter(ValueFromRemainingArguments=$true)][string[]]$ExtraArgs
	)
	foreach ($a in $ExtraArgs) {
		switch ($a) {
			{ $_ -in @("--help", "-h") } { $Help = $true }
			{ $_ -in @("--info", "-i") } { $Info = $true }
			{ $_ -in @("--dry-run", "-n") } { $DryRun = $true }
			{ $_ -in @("--status", "-s") } { $Status = $true }
		}
	}
	if ($Info) { _Show-UpdateCmdInfo 'upall'; return }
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
		Update-Tools -Status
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
		Update-Tools -DryRun
		_ui_banner "Simulação Concluída"
		return
	}
	_ui_banner "Atualização Global do Ecossistema e Sistema"
	restore-point system
	Update-System
	if ($hasSetup) { Update-Setup }
	Update-Profile
	Update-Vault
	Update-Shell
	Update-Editors
	Update-Tools
	Clean-System
	_ui_banner "Atualização Global Concluída com Sucesso"
}
