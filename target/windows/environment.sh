### ================================
### SHELL ENVIRONMENT
### ================================

### --------------------------------
### PATH
### --------------------------------
path-front "/usr/bin"
[ -n "${MINGW_PREFIX:-}" ] && path-front "${MINGW_PREFIX}/bin"
path-front "${HOME}/.local/bin"
if [ -n "${LOCALAPPDATA:-}" ]; then
	_win_lad="${LOCALAPPDATA}"
	case "${_win_lad}" in
		[A-Za-z]:\*|[A-Za-z]:/*)
			_win_drv="${_win_lad%%:*}"
			case "${_win_drv}" in
				A) _win_drv="a" ;; B) _win_drv="b" ;; C) _win_drv="c" ;; D) _win_drv="d" ;;
				E) _win_drv="e" ;; F) _win_drv="f" ;; G) _win_drv="g" ;; H) _win_drv="h" ;;
				I) _win_drv="i" ;; J) _win_drv="j" ;; K) _win_drv="k" ;; L) _win_drv="l" ;;
				M) _win_drv="m" ;; N) _win_drv="n" ;; O) _win_drv="o" ;; P) _win_drv="p" ;;
				Q) _win_drv="q" ;; R) _win_drv="r" ;; S) _win_drv="s" ;; T) _win_drv="t" ;;
				U) _win_drv="u" ;; V) _win_drv="v" ;; W) _win_drv="w" ;; X) _win_drv="x" ;;
				Y) _win_drv="y" ;; Z) _win_drv="z" ;;
			esac
			_win_rest="${_win_lad#?:}"
			_win_posix="/${_win_drv}"
			_win_bs='\'
			while :; do
				case "${_win_rest}" in
					*"${_win_bs}"*)
						_win_posix="${_win_posix}${_win_rest%%"${_win_bs}"*}/"
						_win_rest="${_win_rest#*"${_win_bs}"}"
						;;
					*)
						_win_posix="${_win_posix}${_win_rest}"
						break
						;;
				esac
			done
			;;
		*) _win_posix="${_win_lad}" ;;
	esac
	path-back "${_win_posix}/Coursier/data/bin"
	unset _win_lad _win_drv _win_rest _win_posix _win_bs
fi
path-dedup

### --------------------------------
### VARIABLES
### --------------------------------
export CYG_SYS_BASHRC="1"
if [ -n "${_DETECTED_WIN_LOCAL_INC:-}" ]; then
	_win_inc="${_DETECTED_WIN_LOCAL_INC}"
else
	_win_inc="$(cygpath -m /usr/local/include 2> "/dev/null" || printf '%s' "/usr/local/include")"
	command -v _cache_write > "/dev/null" 2>&1 && _cache_write "win_local_inc" "${_win_inc}"
fi
export C_INCLUDE_PATH="${_win_inc}"
export CPLUS_INCLUDE_PATH="${_win_inc}"
unset -v _win_inc
if [ -n "${_DETECTED_WIN_LOCAL_LIB:-}" ]; then
	export LIBRARY_PATH="${_DETECTED_WIN_LOCAL_LIB}"
else
	_win_lib="$(cygpath -m /usr/local/lib 2> "/dev/null" || printf '%s' "/usr/local/lib")"
	command -v _cache_write > "/dev/null" 2>&1 && _cache_write "win_local_lib" "${_win_lib}"
	export LIBRARY_PATH="${_win_lib}"
	unset -v _win_lib
fi
export PKG_CONFIG_PATH="${PKG_CONFIG_PATH:+${PKG_CONFIG_PATH}:}/usr/local/lib/pkgconfig"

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
