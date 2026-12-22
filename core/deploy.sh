# ----------------------------------------------------------------
# Core: Shell Declarative Deployment Engine
# ----------------------------------------------------------------

### ================================
### PATH RESOLUTION
### ================================
_deploy_win_paths() {
	_cfg="${XDG_CONFIG_HOME:-${HOME}/.config}"
	_is_win=0
	_win_home="${USERPROFILE:-${HOME}}"
	_win_app="${APPDATA:-${_win_home}/AppData/Roaming}"
	_win_local="${LOCALAPPDATA:-${_win_home}/AppData/Local}"

	case "$(uname -s 2> "/dev/null" || echo "unknown")" in
		MINGW*|MSYS*|CYGWIN*|*_NT*)
			_is_win=1
			if command -v cygpath > "/dev/null" 2>&1; then
				_win_home="$(cygpath -u "${USERPROFILE:-/c/Users/${USER:-${USERNAME:-user}}}")"
				_win_app="$(cygpath -u "${APPDATA:-${_win_home}/AppData/Roaming}")"
				_win_local="$(cygpath -u "${LOCALAPPDATA:-${_win_home}/AppData/Local}")"
				_od_win="${OneDriveConsumer:-${OneDrive:-${USERPROFILE}\\OneDrive}}"
				_win_onedrive="$(cygpath -u "${_od_win}")"
			else
				_win_onedrive="${_win_home}/OneDrive"
			fi

			_win_docs=""
			if [ -n "${_win_onedrive}" ] && [ -d "${_win_onedrive}" ]; then
				for _cand in "${_win_onedrive}/Documentos" "${_win_onedrive}/Documents"; do
					[ -d "${_cand}" ] && _win_docs="${_cand}" && break
				done
			fi

			if [ -z "${_win_docs}" ]; then
				for _cand in "${_win_home}/Documentos" "${_win_home}/Documents"; do
					[ -d "${_cand}" ] && _win_docs="${_cand}" && break
				done
			fi

			if [ -z "${_win_docs}" ]; then
				if [ -n "${_win_onedrive}" ] && [ -d "${_win_onedrive}" ]; then
					_win_docs="${_win_onedrive}/Documentos"
				else
					_win_docs="${_win_home}/Documents"
				fi
			fi
			;;
	esac
}

### ================================
### DECLARATIVE LINK ENGINE
### ================================
_deploy_item() {
	_src="$1"
	_dst="$2"

	if [ ! -e "${_src}" ]; then
		command -v _ui_warn > "/dev/null" 2>&1 && _ui_warn "[SKIP] Source not found: ${_src}"
		return 0
	fi

	mkdir -p "$(dirname "${_dst}")"

	if [ -L "${_dst}" ] && [ "$(readlink "${_dst}" 2> "/dev/null" || true)" = "${_src}" ]; then
		_ui_sub "[IN-SYNC] ${_dst}"
		return 0
	fi
	if [ -f "${_dst}" ] && cmp -s "${_src}" "${_dst}" 2> "/dev/null"; then
		_ui_sub "[IN-SYNC] ${_dst}"
		return 0
	fi

	unlink "${_dst}" 2> "/dev/null" || true
	rm -rf "${_dst}" 2> "/dev/null" || true

	_had_msys="${MSYS+x}"
	_old_msys="${MSYS:-}"
	export MSYS="winsymlinks:nativestrict"
	if ln -sf "${_src}" "${_dst}" 2> "/dev/null"; then
		_ui_ok "[LINK] ${_dst}"
	else
		cp -rf "${_src}" "${_dst}"
		_ui_warn "[COPY] ${_dst}"
	fi
	if [ -n "${_had_msys}" ]; then
		export MSYS="${_old_msys}"
	else
		unset MSYS
	fi
	[ -L "${_dst}" ] || chmod 0644 "${_dst}" 2> "/dev/null" || true
	unset _had_msys _old_msys
}

_deploy_unblock_pwsh() {
	_src_dir="$1"
	_docs_dir="$2"
	_pwsh_bin=""
	if command -v pwsh > "/dev/null" 2>&1; then
		_pwsh_bin="pwsh"

	else
		return 0
	fi
	if command -v cygpath > "/dev/null" 2>&1; then
		_src_win="$(cygpath -w "${_src_dir}" 2> "/dev/null" || printf '%s' "${_src_dir}")"
		_docs_win="$(cygpath -w "${_docs_dir}" 2> "/dev/null" || printf '%s' "${_docs_dir}")"
	else
		_src_win="${_src_dir}"
		_docs_win="${_docs_dir}"
	fi
	_src_esc="$(printf '%s' "${_src_win}" | sed "s/'/''/g")"
	_docs_esc="$(printf '%s' "${_docs_win}" | sed "s/'/''/g")"
	"${_pwsh_bin}" -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "try { if ((Get-ExecutionPolicy -Scope CurrentUser -EA SilentlyContinue) -ne 'Bypass') { Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy Bypass -Force -EA SilentlyContinue } } catch {}; foreach (\$d in @('${_src_esc}', (Join-Path '${_docs_esc}' 'PowerShell'))) { if (\$d -and (Test-Path -LiteralPath \$d)) { Get-ChildItem -LiteralPath \$d -Filter '*.ps1' -EA SilentlyContinue | Unblock-File -EA SilentlyContinue } }" > "/dev/null" 2>&1 || true
	unset _src_dir _docs_dir _pwsh_bin _src_win _docs_win _src_esc _docs_esc
}

### ================================
### EXTENDED SHELL INSTALLER
### ================================
_install_extended_shell() {
	_target_shell="$1"
	if ! command -v _ui_step > "/dev/null" 2>&1; then
		[ -f "${SHELL_REPO_DIR:-}/core/ui.sh" ] && . "${SHELL_REPO_DIR:-}/core/ui.sh"
	fi
	_deploy_win_paths

	case "${_target_shell}" in
		fish)
			_ui_step "Implantando perfil Fish Shell..."
			_fish_src="${SHELL_REPO_DIR}/target/common/fish/config.fish"
			_fish_dst="${_cfg}/fish/config.fish"
			_deploy_item "${_fish_src}" "${_fish_dst}"
			if [ "${_is_win}" -eq 1 ] && [ -n "${_win_home:-}" ] && [ "${_win_home}" != "${HOME}" ]; then
				_deploy_item "${_fish_src}" "${_win_home}/.config/fish/config.fish"
			fi
			;;
		pwsh|powershell)
			_ui_step "Implantando perfil PowerShell..."
			_pwsh_dir="${SHELL_REPO_DIR}/target/windows/powershell"
			if [ "${_is_win}" -eq 1 ]; then
				_deploy_item "${_pwsh_dir}/profile.ps1" "${_win_docs}/PowerShell/profile.ps1"
				_deploy_item "${_pwsh_dir}/Microsoft.PowerShell_profile.ps1" "${_win_docs}/PowerShell/Microsoft.PowerShell_profile.ps1"
				if [ -d "${_pwsh_dir}/lib" ]; then
					for _pl in "${_pwsh_dir}/lib/"*.ps1; do
						[ -f "${_pl}" ] && _deploy_item "${_pl}" "${_win_docs}/PowerShell/lib/$(basename "${_pl}")"
					done
				fi
				_deploy_unblock_pwsh "${_pwsh_dir}" "${_win_docs}"

				if [ -n "${_win_onedrive}" ] && [ "${_win_docs}" != "${_win_home}/Documents" ] && [ "${_win_docs}" != "${_win_home}/Documentos" ]; then
					for _legacy_doc in "${_win_home}/Documents" "${_win_home}/Documentos" "${HOME}/Documents" "${HOME}/Documentos"; do
						if [ -d "${_legacy_doc}" ] && [ "${_legacy_doc}" != "${_win_docs}" ]; then
							rm -f "${_legacy_doc}/PowerShell/profile.ps1" "${_legacy_doc}/PowerShell/Microsoft.PowerShell_profile.ps1" 2> "/dev/null" || true
							rm -f "${_legacy_doc}/WindowsPowerShell/profile.ps1" "${_legacy_doc}/WindowsPowerShell/Microsoft.PowerShell_profile.ps1" 2> "/dev/null" || true
							rmdir "${_legacy_doc}/PowerShell" 2> "/dev/null" || true
							rmdir "${_legacy_doc}/WindowsPowerShell" 2> "/dev/null" || true
						fi
					done
				fi
			else
				_deploy_item "${_pwsh_dir}/profile.ps1" "${_cfg}/powershell/profile.ps1"
				_deploy_item "${_pwsh_dir}/Microsoft.PowerShell_profile.ps1" "${_cfg}/powershell/Microsoft.PowerShell_profile.ps1"
			fi
			;;
		nu|nushell)
			_ui_step "Implantando perfil NuShell..."
			_nu_dir="${SHELL_REPO_DIR}/target/common/nushell"
			if [ "${_is_win}" -eq 1 ]; then
				_deploy_item "${_nu_dir}/config.nu" "${_win_app}/nushell/config.nu"
				_deploy_item "${_nu_dir}/env.nu" "${_win_app}/nushell/env.nu"
			else
				if [ -f "${_nu_dir}/config.unix.nu" ]; then
					_deploy_item "${_nu_dir}/config.unix.nu" "${_cfg}/nushell/config.nu"
					rm -f "${_cfg}/nushell/env.nu" 2> "/dev/null" || true
				else
					_deploy_item "${_nu_dir}/config.nu" "${_cfg}/nushell/config.nu"
					_deploy_item "${_nu_dir}/env.nu" "${_cfg}/nushell/env.nu"
				fi
			fi
			;;
		cmd)
			_ui_step "Implantando perfis CMD e Clink..."
			_cmd_dir="${SHELL_REPO_DIR}/target/windows/cmd"
			if [ "${_is_win}" -eq 1 ]; then
				_deploy_item "${_cmd_dir}/profile.lua" "${_win_local}/clink/profile.lua"
				_deploy_item "${_cmd_dir}/profile.cmd" "${_win_local}/clink/profile.cmd"
				_deploy_item "${_cmd_dir}/profile.cmd" "${_win_home}/profile.cmd"
				_deploy_item "${_cmd_dir}/autorun.cmd" "${_win_home}/autorun.cmd"
			else
				_ui_info "CMD (Clink) é exclusivo para ambientes Windows."
			fi
			;;
	esac
}
