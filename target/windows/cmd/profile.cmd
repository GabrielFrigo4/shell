@echo off
rem ----------------------------------------------------------------
rem Config: Windows CMD Profile
rem ----------------------------------------------------------------

if defined _SHELL_CMD_PROFILE_ACTIVE exit /b 0
set "_SHELL_CMD_PROFILE_ACTIVE=1"

rem ================================
rem SETUP
rem ================================
if defined VAULT_DIR if exist "%VAULT_DIR%\vault.cmd" (
	call "%VAULT_DIR%\vault.cmd"
) else if exist "%USERPROFILE%\.local\share\vault\vault.cmd" (
	call "%USERPROFILE%\.local\share\vault\vault.cmd"
) else if exist "%USERPROFILE%\.config\vault\vault.cmd" (
	call "%USERPROFILE%\.config\vault\vault.cmd"
) else if exist "%USERPROFILE%\.vault\vault.cmd" (
	call "%USERPROFILE%\.vault\vault.cmd"
) else if defined MSYS2_HOME if exist "%MSYS2_HOME%\.local\share\vault\vault.cmd" (
	call "%MSYS2_HOME%\.local\share\vault\vault.cmd"
) else if defined MSYS2_HOME if exist "%MSYS2_HOME%\%USERNAME%\.local\share\vault\vault.cmd" (
	call "%MSYS2_HOME%\%USERNAME%\.local\share\vault\vault.cmd"
) else if defined MSYS_HOME if exist "%MSYS_HOME%\.local\share\vault\vault.cmd" (
	call "%MSYS_HOME%\.local\share\vault\vault.cmd"
) else if defined MSYS_HOME if exist "%MSYS_HOME%\%USERNAME%\.local\share\vault\vault.cmd" (
	call "%MSYS_HOME%\%USERNAME%\.local\share\vault\vault.cmd"
) else if exist "C:\msys64\home\%USERNAME%\.local\share\vault\vault.cmd" (
	call "C:\msys64\home\%USERNAME%\.local\share\vault\vault.cmd"
)

rem ================================
rem VARS
rem ================================
set "HOME=%USERPROFILE%"
if not defined EMACS_SERVER_FILE set "EMACS_SERVER_FILE=%USERPROFILE%\.emacs.d\var\server\auth\server"
set "SYSTEM32=%SystemRoot%\System32"
if not defined ONEDRIVE set "ONEDRIVE=%HOME%\OneDrive"
call :__resolve_known_folder DESKTOP "Desktop" "%HOME%\Desktop"
call :__resolve_known_folder DOCUMENTS "Personal" "%HOME%\Documents"
call :__resolve_known_folder IMAGES "My Pictures" "%HOME%\Pictures"
set "WORKSPACE=%HOME%\Workspace"
call :__resolve_known_folder DOWNLOADS "{374DE290-123F-4565-9164-39C4925E467B}" "%HOME%\Downloads"
if exist "%LOCALAPPDATA%\clink" (
	set "CLINK_PATH=%LOCALAPPDATA%\clink"
) else if defined CLINK_DIR (
	set "CLINK_PATH=%CLINK_DIR%"
) else (
	set "CLINK_PATH=%LOCALAPPDATA%\clink"
)
set "CMD_PROFILE=%HOME%\profile.cmd"
set "LUA_PROFILE=%CLINK_PATH%\profile.lua"
set "PWSH_PROFILE=%ProgramFiles%\PowerShell\7\profile.ps1"
set "VIRTUAL_STORE=%LOCALAPPDATA%\VirtualStore"
set "FASM_STORE=%VIRTUAL_STORE%\Program Files\FASM"
set "FASM2_STORE=%VIRTUAL_STORE%\Program Files\FASM2"
set "FASMG_STORE=%VIRTUAL_STORE%\Program Files\FASMG"
set "FASMARM_STORE=%VIRTUAL_STORE%\Program Files\FASMARM"

if defined XDG_CACHE_HOME (
	set "PYTHONPYCACHEPREFIX=%XDG_CACHE_HOME%\pycache"
) else (
	set "PYTHONPYCACHEPREFIX=%USERPROFILE%\.cache\pycache"
)

if not defined SHELL_REPO_DIR (
	if exist "%~dp0..\..\..\shell.sh" (
		for %%I in ("%~dp0..\..\..") do set "SHELL_REPO_DIR=%%~fI"
	) else if exist "%USERPROFILE%\.local\share\shell\shell.sh" (
		set "SHELL_REPO_DIR=%USERPROFILE%\.local\share\shell"
	) else if exist "%USERPROFILE%\.config\shell\shell.sh" (
		set "SHELL_REPO_DIR=%USERPROFILE%\.config\shell"
	) else if defined MSYS2_HOME if exist "%MSYS2_HOME%\.local\share\shell\shell.sh" (
		set "SHELL_REPO_DIR=%MSYS2_HOME%\.local\share\shell"
	) else if defined MSYS2_HOME if exist "%MSYS2_HOME%\%USERNAME%\.local\share\shell\shell.sh" (
		set "SHELL_REPO_DIR=%MSYS2_HOME%\%USERNAME%\.local\share\shell"
	) else if defined MSYS_HOME if exist "%MSYS_HOME%\.local\share\shell\shell.sh" (
		set "SHELL_REPO_DIR=%MSYS_HOME%\.local\share\shell"
	) else if defined MSYS_HOME if exist "%MSYS_HOME%\%USERNAME%\.local\share\shell\shell.sh" (
		set "SHELL_REPO_DIR=%MSYS_HOME%\%USERNAME%\.local\share\shell"
	) else if exist "C:\msys64\home\%USERNAME%\.local\share\shell\shell.sh" (
		set "SHELL_REPO_DIR=C:\msys64\home\%USERNAME%\.local\share\shell"
	) else if exist "%PROGRAMFILES%\Shell\shell.sh" (
		set "SHELL_REPO_DIR=%PROGRAMFILES%\Shell"
	)
)

set "_skip_doskey=0"
if defined CLINK_DIR set "_skip_doskey=1"
if defined CLINK_ACTIVE set "_skip_doskey=1"
if "%_skip_doskey%"=="0" (
	setlocal EnableDelayedExpansion
	set "_cmd_line=!CMDCMDLINE!"
	set "_cmd_clean= !_cmd_line:"= ! "
	if not "!_cmd_clean: /c =!"=="!_cmd_clean!" (
		endlocal
		set "_skip_doskey=1"
	) else (
		endlocal
		chcp 65001 >nul 2>&1
	)
) else (
	chcp 65001 >nul 2>&1
)
if not defined PWSH_EXE (
	if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" (
		set "PWSH_EXE=pwsh"
	) else if exist "%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe" (
		set "PWSH_EXE=pwsh"
	) else (
		set "PWSH_EXE=powershell"
	)
)

set "PWSH_BOOT=if ($PROFILE.CurrentUserAllHosts -and (Test-Path -LiteralPath $PROFILE.CurrentUserAllHosts)) { . $PROFILE.CurrentUserAllHosts }; if ($PROFILE -and (Test-Path -LiteralPath $PROFILE)) { . $PROFILE }; if (-not (Get-Command Update-All -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath '%SHELL_REPO_DIR%\target\windows\powershell\profile.ps1')) { . '%SHELL_REPO_DIR%\target\windows\powershell\profile.ps1' }"

doskey agy-export=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; agy-export $*"
doskey agy-exp=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; agy-export $*"
doskey agye=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; agy-export $*"
doskey net-heal=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; net-heal $*"
doskey nheal=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; net-heal $*"
doskey wifi-heal=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; net-heal $*"
doskey vm=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm vm $*"
doskey vms=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vms $*"
doskey cntr=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; cntr $*"
doskey fbc=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; fbc $*"
doskey lxc=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; lxc $*"
doskey ixc=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; ixc $*"
doskey container=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; container $*"
doskey freebsd-container=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; freebsd-container $*"
doskey linux-container=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; linux-container $*"
doskey illumos-container=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; illumos-container $*"
doskey vault=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault $*"
doskey vlt=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault $*"
doskey agy=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; agy $*"
doskey vault-backup=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-backup $*"
doskey vault-age-encrypt=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-age-encrypt $*"
doskey vault-age-decrypt=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-age-decrypt $*"
doskey vault-age-keygen=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-age-keygen $*"

if "%_skip_doskey%"=="1" (
	set "_skip_doskey="
	set "_SHELL_CMD_PROFILE_ACTIVE="
	exit /b 0
)
set "_skip_doskey="

rem ================================
rem DOSKEY FALLBACK
rem ================================

doskey upget=winget upgrade --all
doskey upscp=scoop update ^&^& scoop update --all
doskey upcho=choco upgrade all -y
doskey upsys=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-System $*"
doskey update-system=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-System $*"
doskey upwin=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Windows"
doskey update-windows=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Windows"
doskey upgit=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Git $*"
doskey plgit=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Git $*"
doskey pull-git=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Git $*"
doskey update-git=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Git $*"
doskey psgit=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Push-Git $*"
doskey push-git=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Push-Git $*"
doskey uped=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Editors $*"
doskey update-editors=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Editors $*"
doskey upmodes=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-EmacsModes"
doskey update-emacs-modes=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-EmacsModes"
doskey uprc=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Profile $*"
doskey upprofile=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Profile $*"
doskey update-profile=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Profile $*"
doskey sync-profile=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Profile $*"
doskey upext=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Sync-Extensions $*"
doskey update-extensions=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Sync-Extensions $*"
doskey sync-extensions=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Sync-Extensions $*"
doskey upvt=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Vault $*"
doskey update-vault=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Vault $*"
doskey vault-perms=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-perms $*"
doskey vault-keys=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-keys $*"
doskey vault-ssh-config=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-ssh-config $*"
doskey vault-status=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-status"
doskey vault-audit=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-audit"
doskey vault-lock=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-lock"
doskey vault-unlock=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; vault-unlock $*"
doskey upsh=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Shell $*"
doskey update-shell=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Shell $*"
doskey upstp=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Setup $*"
doskey upsetup=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Setup $*"
doskey update-setup=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Setup $*"
doskey setup=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-Setup $*"
doskey upagy=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Agy $*"
doskey update-agy=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Agy $*"
doskey upnpm=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Npm $*"
doskey update-npm=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Npm $*"
doskey uptls=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Tools $*"
doskey update-tools=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Tools $*"
doskey uppm=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Packages $*"
doskey update-packages=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Packages $*"
doskey upenv=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Environment $*"
doskey update-environment=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Environment $*"
doskey upwsl=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Wsl $*"
doskey update-wsl=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Wsl $*"
doskey upall=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-All $*"
doskey update-all=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-All $*"
doskey u=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-All $*"
doskey cleansys=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Clean-System $*"
doskey clearsys=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Clean-System $*"
doskey sysclean=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Clean-System $*"
doskey syscls=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Clean-System $*"
doskey clean-system=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Clean-System $*"
doskey clear-system=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Clean-System $*"
doskey reinstall-shell=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Reinstall-Shell $*"
doskey resh=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Reinstall-Shell $*"
doskey bench-shell=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Bench-Shell $*"
doskey bsh=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Bench-Shell $*"
doskey shell-bench=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Bench-Shell $*"
doskey clean-cache=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Clean-Cache $*"
doskey ccache=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Clean-Cache $*"
doskey cleancache=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Clean-Cache $*"
doskey update-wifi=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Wifi $*"
doskey upwf=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Wifi $*"
doskey update-network=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Network $*"
doskey upnet=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Update-Network $*"
doskey net-switch=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network $*"
doskey net-use=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network $*"
doskey nsw=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network $*"
doskey netsw=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network $*"
doskey nuse=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network $*"
doskey use-usb=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network usb $*"
doskey sw-usb=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network usb $*"
doskey use-eth=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network eth $*"
doskey sw-eth=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network eth $*"
doskey use-wifi=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network wifi $*"
doskey sw-wifi=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network wifi $*"
doskey use-auto=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network auto $*"
doskey sw-auto=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Switch-Network auto $*"
doskey personal-server=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; personal-server $*"
doskey venture-server=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; venture-server $*"

doskey ek=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; ek"
doskey emacs-kill=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; ek"
doskey es=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; es"
doskey emacs-start=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; es"
doskey er=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; er"
doskey emacs-restart=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; er"
doskey ec=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; ec $*"
doskey emacs-client=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; ec $*"
doskey oe=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; oe $*"
doskey emacs-open=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; oe $*"
doskey open-emacs=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; oe $*"
doskey en=emacs.exe --no-site-file -nw $*
doskey enw=emacs.exe --no-site-file -nw $*
doskey emacs-nw=emacs.exe --no-site-file -nw $*
doskey oen=emacs.exe --no-site-file -nw .
doskey oenw=emacs.exe --no-site-file -nw .
doskey open-emacs-nw=emacs.exe --no-site-file -nw .
doskey emacs-eshell=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-EmacsEshell $*"
doskey open-eshell=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-EmacsEshell $*"
doskey oes=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-EmacsEshell $*"
doskey esh=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-EmacsEshell $*"

doskey editor=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-UniversalEditor $*"
doskey e=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-UniversalEditor $*"
doskey open-helix=hx $*
doskey open-hx=hx $*
doskey oh=hx $*
doskey h=hx $*
doskey open-vlc=start "" vlc $*
doskey ov=start "" vlc $*
doskey open-mpv=mpv $*
doskey om=mpv $*
doskey open-wireshark=start "" wireshark $*
doskey open-shark=start "" wireshark $*
doskey os=start "" wireshark $*
doskey open-firefox=start "" firefox $*
doskey of=start "" firefox $*
doskey open-browser=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-OpenBrowser $*"
doskey open-web=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-OpenBrowser $*"
doskey ow=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-OpenBrowser $*"
doskey open-onlyoffice=start "" desktopeditors $*
doskey oo=start "" desktopeditors $*
doskey open-libreoffice=start "" soffice $*
doskey ol=start "" soffice $*
doskey open-terminal=start "" wt.exe $*
doskey ot=start "" wt.exe $*
doskey open-thunderbird=start "" thunderbird $*
doskey open-mail=start "" thunderbird $*
doskey omail=start "" thunderbird $*
doskey oth=start "" thunderbird $*
doskey open-kate=start "" kate $*
doskey ok=start "" kate $*
doskey open-geany=start "" geany $*
doskey og=start "" geany $*
doskey open-code=start "" code $*
doskey oc=start "" code $*
doskey open-codium=start "" codium $*
doskey ocm=start "" codium $*
doskey open-zed=start "" zed $*
doskey oz=start "" zed $*
doskey open-antigravity=start "" antigravity-ide $*
doskey open-ant=start "" antigravity-ide $*
doskey oa=start "" antigravity-ide $*
doskey ant=start "" antigravity-ide $*

doskey open-smart=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-OpenSmart $*"
doskey o=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-OpenSmart $*"
doskey open=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-OpenSmart $*"
doskey take=(if not exist "$*" mkdir "$*") ^&^& cd /d "$*"
doskey take-dir=(if not exist "$*" mkdir "$*") ^&^& cd /d "$*"
doskey mkcd=(if not exist "$*" mkdir "$*") ^&^& cd /d "$*"
doskey cdb=for /f "delims=" %i in ('git rev-parse --show-toplevel 2^>nul') do @cd /d "%i"
doskey cd-git-root=for /f "delims=" %i in ('git rev-parse --show-toplevel 2^>nul') do @cd /d "%i"
doskey ..=cd /d ..
doskey ...=cd /d ..\..
doskey ....=cd /d ..\..\..
doskey ~=cd /d "%USERPROFILE%"
doskey poweroff=shutdown /s /t 0
doskey reboot=shutdown /r /t 0
doskey hist=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-HistSearch $*"
doskey hg=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-HistSearch $*"
doskey extract-archive=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-ExtractArchive $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey extract=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-ExtractArchive $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey x=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-ExtractArchive $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey make-archive=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mkar=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mkzip=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f zip $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktar=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tar $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktgz=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tgz $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktxz=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f txz $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktbz2=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tbz2 $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktzst=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tzst $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktlz4=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tlz4 $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktbr=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tbr $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktlz=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tlz $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktlzma=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tlzma $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktlzo=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tlzo $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktZ=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tZ $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey mktz=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "& { %PWSH_BOOT%; Invoke-MakeArchive -f tZ $*; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"
doskey z=zoxide $*

doskey gs=git status -sb $*
doskey vcs-status=git status -sb $*
doskey gd=git diff $*
doskey vcs-diff=git diff $*
doskey gst=git status $*
doskey gco=git checkout $*
doskey gcb=git checkout -b $*
doskey gsw=git switch $*
doskey gswc=git switch -c $*
doskey gcm=git commit -m $*
doskey gaa=git add --all $*
doskey gl=git pull $*
doskey gp=git push $*
doskey glog=git log --oneline --decorate --graph -n 20 $*

doskey runtime=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; runtime $*"
doskey runtime-exec=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; runtime-exec $*"
doskey rt=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; runtime-exec $*"
doskey agy-native=agy $*
doskey agy-container=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; agy-container $*"
doskey agy-ct=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; agy-container $*"
doskey agy-wsl=wsl.exe --cd "%CD%" -- agy $*
doskey a=agy $*
doskey aa=agy --dangerously-skip-permissions $*
doskey agy-continue=agy -c $*
doskey agyc=agy -c $*
doskey agyr=agy -c $*
doskey agy-return=agy -c $*
doskey agy-auto=agy --dangerously-skip-permissions $*
doskey agy-danger=agy --dangerously-skip-permissions $*
doskey agya=agy --dangerously-skip-permissions $*
doskey agyd=agy --dangerously-skip-permissions $*
doskey agy-continue-auto=agy -c --dangerously-skip-permissions $*
doskey agy-continue-danger=agy -c --dangerously-skip-permissions $*
doskey agyca=agy -c --dangerously-skip-permissions $*
doskey agycd=agy -c --dangerously-skip-permissions $*
doskey agyra=agy -c --dangerously-skip-permissions $*
doskey agyrd=agy -c --dangerously-skip-permissions $*
doskey agy-return-auto=agy -c --dangerously-skip-permissions $*
doskey agy-return-danger=agy -c --dangerously-skip-permissions $*
doskey linux=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm lx $*"
doskey lx=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm lx $*"
doskey freebsd=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm fb $*"
doskey fb=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm fb $*"
doskey openbsd=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm ob $*"
doskey ob=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm ob $*"
doskey netbsd=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm nb $*"
doskey nb=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm nb $*"
doskey illumos=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm ix $*"
doskey ix=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm ix $*"
doskey windows-vm=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm wn $*"
doskey wn=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm wn $*"
doskey macos-vm=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; macos-vm $*"
doskey mx=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; mx $*"
doskey android=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; android $*"
doskey ad=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; ad $*"
doskey virt=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; Invoke-GuestVm wn $*"
doskey restore-point=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; restore-point $*"
doskey rp=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; restore-point $*"
doskey checkpoint=%PWSH_EXE% -NoProfile -ExecutionPolicy Bypass -Command "%PWSH_BOOT%; restore-point $*"

set "_SHELL_CMD_PROFILE_ACTIVE="
exit /b 0

:__resolve_known_folder
set "%~1=%~3"
set "_kf_line="
for /f "delims=" %%L in ('reg query "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" /v "%~2" 2^>nul ^| findstr /I "REG_"') do set "_kf_line=%%L"
if not defined _kf_line exit /b 0
set "_kf_val=%_kf_line:*REG_EXPAND_SZ=%"
if "%_kf_val%"=="%_kf_line%" set "_kf_val=%_kf_line:*REG_SZ=%"
for /f "tokens=*" %%V in ("%_kf_val%") do call set "%~1=%%V"
set "_kf_line="
set "_kf_val="
exit /b 0
