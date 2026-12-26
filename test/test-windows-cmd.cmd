@echo off
setlocal EnableExtensions

for %%I in ("%~dp0..") do set "SHELL_REPO_DIR=%%~fI"
set "_SHELL_CMD_PROFILE_ACTIVE="
set "HOME="
set "EMACS_SERVER_FILE="

call "%SHELL_REPO_DIR%\target\windows\cmd\profile.cmd"
if errorlevel 1 (
	echo FAIL: profile.cmd returned non-zero 1>&2
	exit /b 1
)

if not defined EMACS_SERVER_FILE (
	echo FAIL: EMACS_SERVER_FILE was not set by profile.cmd 1>&2
	exit /b 1
)

for %%G in (ob lx fb nb) do (
	findstr /C:"[\"%%G\"] =" "%SHELL_REPO_DIR%\target\windows\cmd\profile.lua" >nul 2>&1
	if errorlevel 1 (
		echo FAIL: profile.lua missing VM rewrite command %%G 1>&2
		exit /b 1
	)
)

where pwsh >nul 2>&1
if %ERRORLEVEL% equ 0 (
	set "_PS_BIN=pwsh"
) else (
	set "_PS_BIN=powershell"
)

"%_PS_BIN%" -NoProfile -ExecutionPolicy Bypass -Command "& { . '%SHELL_REPO_DIR%\target\windows\powershell\profile.ps1'; Invoke-MakeArchive -h > $null; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
if errorlevel 1 (
	echo FAIL: Invoke-MakeArchive -h propagation failed 1>&2
	exit /b 1
)

"%_PS_BIN%" -NoProfile -ExecutionPolicy Bypass -Command "& { . '%SHELL_REPO_DIR%\target\windows\powershell\profile.ps1'; Invoke-MakeArchive -f formato_invalido -q . 2>$null; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
if not errorlevel 1 (
	echo FAIL: negative archive exit code failed to propagate 1>&2
	exit /b 1
)

echo OK: test-windows-cmd.cmd
exit /b 0
