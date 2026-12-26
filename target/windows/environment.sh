### ================================
### SHELL ENVIRONMENT
### ================================

### --------------------------------
### PATH
### --------------------------------
path-front "/usr/bin"
[ -n "${MINGW_PREFIX:-}" ] && path-front "${MINGW_PREFIX}/bin"
path-front "${HOME}/.cargo/bin"
path-front "${HOME}/.local/bin"
case ":${PATH}:" in
	*":/c/msys64:"*|*":/c/msys64/:"*)
		_clean_path="" _rem_p="${PATH}"
		while [ -n "${_rem_p}" ]; do
			case "${_rem_p}" in
				*:*) _seg_p="${_rem_p%%:*}"; _rem_p="${_rem_p#*:}" ;;
				*)   _seg_p="${_rem_p}"; _rem_p="" ;;
			esac
			case "${_seg_p}" in
				/c/msys64|/c/msys64/|C:\\msys64|C:\\msys64\\|"") continue ;;
			esac
			_clean_path="${_clean_path:+${_clean_path}:}${_seg_p}"
		done
		export PATH="${_clean_path}"
		unset _clean_path _rem_p _seg_p
		;;
esac
_win_posix=""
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
fi
[ -n "${_win_posix}" ] && path-back "${_win_posix}/Microsoft/WindowsApps"
path-back "/c/Program Files/PowerShell/7"
[ -n "${_win_posix}" ] && path-back "${_win_posix}/Programs/nu/bin"
path-back "/c/Program Files/nu/bin"
path-back "/c/Program Files/qemu"
[ -n "${_win_posix}" ] && path-back "${_win_posix}/Coursier/data/bin"
unset _win_lad _win_drv _win_rest _win_posix _win_bs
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
		WSL_UTF8=1 "${_wsl_bin}" --version 2> "/dev/null" | tr -d '\000\r' || true
		WSL_UTF8=1 "${_wsl_bin}" -l -v 2> "/dev/null" | tr -d '\000\r' || true
		return 0
	elif [ "${_mode}" = "dry-run" ]; then
		_ui_sub "[DRY-RUN] ${_wsl_bin} --update"
		return 0
	fi

	_ui_step "Atualizando WSL (${_wsl_bin} --update)..."
	local _wsl_out="" _wsl_tmp_base="${TMPDIR:-${TEMP:-${TMP:-/tmp}}}" _wsl_tmp="" _winget_bin="" _wg_ret=0
	[ -d "${_wsl_tmp_base}" ] || _wsl_tmp_base="/tmp"
	_wsl_tmp="$(command mktemp "${_wsl_tmp_base%/}/.upwsl.XXXXXX" 2> "/dev/null" || command mktemp 2> "/dev/null" || printf '%s/.upwsl_%s.log' "${_wsl_tmp_base%/}" "$$")"
	WSL_UTF8=1 "${_wsl_bin}" --update >| "${_wsl_tmp}" 2>&1 || _ret=$?
	_wsl_out="$(tr -d '\000\r' < "${_wsl_tmp}" 2> "/dev/null" || true)"
	rm -f -- "${_wsl_tmp}" 2> "/dev/null" || true
	[ -n "${_wsl_out}" ] && printf '%s\n' "${_wsl_out}"
	if [ "${_ret}" -eq 0 ]; then
		_ui_ok "WSL atualizado com sucesso!"
		return 0
	fi
	case "${_wsl_out}" in
		*HTTP_E_STATUS_FORBIDDEN*|*"(403)"*|*" 403"*)
			_ui_warn "Rate limit anônimo da API do GitHub (60 req/h por IP) atingido pelo wsl.exe (HTTP 403)."
			_winget_bin="$(command -v winget.exe 2> "/dev/null" || command -v winget 2> "/dev/null" || true)"
			if [ -n "${_winget_bin}" ]; then
				_ui_sub "Acionando fallback via Winget (Microsoft.WSL)..."
				"${_winget_bin}" upgrade --id Microsoft.WSL -e --accept-source-agreements --accept-package-agreements || _wg_ret=$?
				if [ "${_wg_ret}" -eq 0 ] || [ "${_wg_ret}" -eq 43 ]; then
					_ui_ok "WSL verificado/atualizado via Winget!"
					return 0
				fi
				_ui_warn "Fallback via Winget não concluiu atualização (código ${_wg_ret}). Tente mais tarde ou pela Microsoft Store."
				return 0
			fi
			_ui_info "Tente novamente mais tarde ou atualize via Microsoft Store / winget upgrade Microsoft.WSL."
			return 0
			;;
		*INTERNET_NAME_NOT_RESOLVED*|*TIMEOUT*|*CANNOT_CONNECT*|*HTTP_E_STATUS_SERVICE_UNAVAIL*)
			_ui_warn "Não foi possível contatar o servidor de atualizações do WSL (sem rede ou indisponível)."
			return "${_ret}"
			;;
	esac
	_ui_err "Falha ao atualizar WSL (código ${_ret})."
	return "${_ret}"
}
alias upwsl="update-wsl"

_SHELL_TARGET_ENV_LOADED=1
