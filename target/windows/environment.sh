### ================================
### SHELL ENVIRONMENT
### ================================

### --------------------------------
### PATH
### --------------------------------
path-front "/usr/bin"
[ -n "${MINGW_PREFIX}" ] && path-front "${MINGW_PREFIX}/bin"
path-front "${HOME}/.local/bin"
path-back "$(cygpath -u "${LOCALAPPDATA}")/Coursier/data/bin"
path-dedup

### --------------------------------
### VARIABLES
### --------------------------------
export CYG_SYS_BASHRC="1"
_win_inc="$(cygpath -m /usr/local/include)"
export C_INCLUDE_PATH="${_win_inc}"
export CPLUS_INCLUDE_PATH="${_win_inc}"
unset -v _win_inc
export LIBRARY_PATH="$(cygpath -m /usr/local/lib)"
export PKG_CONFIG_PATH="${PKG_CONFIG_PATH}:/usr/local/lib/pkgconfig"

### --------------------------------
### WSL UPDATER
### --------------------------------
update-wsl() {
	local _mode="update" _arg _wsl_bin _ret=0
	for _arg in "$@"; do
		case "${_arg}" in
			-h|--help)
				printf "Uso: update-wsl [opções] (alias: upwsl)\n\n"
				printf "Atualiza o kernel e runtime do Windows Subsystem for Linux (wsl --update).\n\n"
				printf "Opções:\n"
				printf "  -s, --status    Exibe a versão do WSL e as distros instaladas\n"
				printf "  -n, --dry-run   Simula o comando sem executar a atualização\n"
				printf "  -h, --help      Exibe esta ajuda\n"
				return 0
				;;
			-s|--status) _mode="status" ;;
			-n|--dry-run) _mode="dry-run" ;;
		esac
	done

	_wsl_bin="$(command -v wsl.exe 2> "/dev/null" || true)"
	if [ -z "${_wsl_bin}" ]; then
		_ui_err "WSL (wsl.exe) não encontrado no sistema."
		return 127
	fi

	if [ "${_mode}" = "status" ]; then
		_ui_step "Status do WSL (${_wsl_bin})..."
		"${_wsl_bin}" --version 2> "/dev/null" || true
		"${_wsl_bin}" -l -v 2> "/dev/null" || true
		return 0
	elif [ "${_mode}" = "dry-run" ]; then
		_ui_sub "[DRY-RUN] ${_wsl_bin} --update"
		return 0
	fi

	_ui_step "Atualizando WSL (${_wsl_bin} --update)..."
	"${_wsl_bin}" --update || _ret=$?
	if [ "${_ret}" -ne 0 ]; then
		_ui_err "Falha ao atualizar WSL (código ${_ret})."
		return "${_ret}"
	fi
	_ui_ok "WSL atualizado com sucesso!"
}
alias upwsl="update-wsl"

_SHELL_TARGET_ENV_LOADED=1
