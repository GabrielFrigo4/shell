#!/usr/bin/env sh
# ----------------------------------------------------------------
# Interface: Universal Shell Component & Runtime Entrypoint
# ----------------------------------------------------------------

case "${TERM:-}" in
	dumb|tramp)
		PS1='$ '
		return 0 2> "/dev/null" || exit 0
		;;
esac

if [ -n "${SHELL_REPO_DIR:-}" ] && [ -d "${SHELL_REPO_DIR}" ]; then
	_SHELL_ROOT="${SHELL_REPO_DIR}"
else
	if [ -n "${ZSH_VERSION:-}" ]; then
		case "${ZSH_EVAL_CONTEXT:-}" in
			*:file*) eval '_script_src="${(%):-%x}"' 2> "/dev/null" || _script_src="${0}" ;;
			*)       _script_src="${0}" ;;
		esac
	elif [ -n "${BASH_VERSION:-}" ]; then
		eval '_script_src="${BASH_SOURCE[0]:-${0}}"' 2> "/dev/null" || _script_src="${0}"
	else
		_script_src="${0}"
	fi
	case "${_script_src}" in
		-*|"") _script_dir="" ;;
		*/*)  _script_dir="${_script_src%/*}" ;;
		*)    _script_dir="" ;;
	esac
	if [ -n "${_script_dir}" ] && [ -d "${_script_dir}" ]; then
		case "${_script_dir}" in
			/*) _SHELL_ROOT="${_script_dir}" ;;
			*)  _SHELL_ROOT="$(cd "${_script_dir}" && pwd)" ;;
		esac
	elif [ -f "${PWD}/shell.sh" ] && [ -d "${PWD}/core" ]; then
		_SHELL_ROOT="${PWD}"
	elif [ -d "/usr/local/share/shell" ]; then
		_SHELL_ROOT="/usr/local/share/shell"
	elif [ -d "${HOME}/.local/share/shell" ]; then
		_SHELL_ROOT="${HOME}/.local/share/shell"
	elif [ -d "${HOME}/.config/shell" ]; then
		_SHELL_ROOT="${HOME}/.config/shell"
	elif [ -d "${HOME}/.shell" ]; then
		_SHELL_ROOT="${HOME}/.shell"
	else
		_SHELL_ROOT="${PWD}"
	fi
	unset _script_src _script_dir
fi
export SHELL_REPO_DIR="${_SHELL_ROOT}"

### ================================
### DETECCAO DE INVOCACAO
### ================================
_shell_is_sourced() {
	if [ -n "${ZSH_VERSION:-}" ]; then
		case "${ZSH_EVAL_CONTEXT:-}" in
			*:file*) return 0 ;;
			*) return 1 ;;
		esac
	fi
	if [ -n "${BASH_VERSION:-}" ]; then
		eval '_bash_src="${BASH_SOURCE[0]:-}"'
		if [ -n "${_bash_src}" ] && [ "${_bash_src}" != "${0}" ]; then
			unset _bash_src
			return 0
		fi
		unset _bash_src
		return 1
	fi
	case "${0##*/}" in
		shell.sh|init.sh) return 1 ;;
		*) return 0 ;;
	esac
}

### ================================
### BOOTSTRAP DE RUNTIME
### ================================
_shell_bootstrap() {
	if [ -f "${_SHELL_ROOT}/core/detect-lite.sh" ]; then
		. "${_SHELL_ROOT}/core/detect-lite.sh"
	elif [ -f "${_SHELL_ROOT}/core/detect.sh" ]; then
		. "${_SHELL_ROOT}/core/detect.sh"
	fi
	for _module in ui.sh elevate.sh perms.sh path.sh; do
		[ -f "${_SHELL_ROOT}/core/${_module}" ] && . "${_SHELL_ROOT}/core/${_module}"
	done
	_ctx="${SHELL_CONTEXT:-desktop}"
	for _module in "${_SHELL_ROOT}/library/"*.sh; do
		case "${_module##*/}" in
			desktop.sh) [ "${_ctx}" = "desktop" ] || continue ;;
		esac
		[ -f "${_module}" ] && . "${_module}"
	done
	_ctx_os="${_DETECTED_OS-$(_detect_os 2> "/dev/null" || uname -s 2> "/dev/null" | tr '[:upper:]' '[:lower:]')}"
	[ -f "${_SHELL_ROOT}/target/${_ctx_os}/environment.sh" ] && . "${_SHELL_ROOT}/target/${_ctx_os}/environment.sh"
	for _module in "${_SHELL_ROOT}/core/"*.sh; do
		case "${_module##*/}" in
			deploy.sh|perms.sh|detect.sh|detect-lite.sh|ui.sh|elevate.sh|path.sh|cmd-info.sh|runtime.sh|userland.sh) continue ;;
		esac
		[ -f "${_module}" ] && . "${_module}"
	done
	unset _SHELL_CMD_INFO_LOADED 2> "/dev/null" || true
	_shell_cmd_info() { [ -n "${_SHELL_CMD_INFO_LOADED:-}" ] && return 1; [ -f "${SHELL_REPO_DIR}/core/cmd-info.sh" ] && . "${SHELL_REPO_DIR}/core/cmd-info.sh" && _SHELL_CMD_INFO_LOADED=1 && _shell_cmd_info "$@"; }
	export SHELL_RUNTIME="${SHELL_RUNTIME:-auto}"
	unset _SHELL_CORE_RUNTIME_LOADED _SHELL_CORE_USERLAND_LOADED 2> "/dev/null" || true
	_shell_load_core_runtime() {
		[ -n "${_SHELL_CORE_RUNTIME_LOADED:-}" ] && return 0
		[ -f "${SHELL_REPO_DIR}/core/runtime.sh" ] && . "${SHELL_REPO_DIR}/core/runtime.sh" && _SHELL_CORE_RUNTIME_LOADED=1
	}
	if [ -n "${BASH_VERSION:-}${ZSH_VERSION:-}${KSH_VERSION:-}" ]; then
		eval '
			runtime-exec()  { _shell_load_core_runtime && runtime-exec "$@"; }
			agy-native()    { _shell_load_core_runtime && agy-native "$@"; }
			agy-container() { _shell_load_core_runtime && agy-container "$@"; }
			agy-kvm()       { _shell_load_core_runtime && agy-kvm "$@"; }
			agy-vz()        { _shell_load_core_runtime && agy-vz "$@"; }
			agy-wsl()       { _shell_load_core_runtime && agy-wsl "$@"; }
		'
		alias rt="runtime-exec" agy-ct="agy-container"
	fi
	runtime()       { _shell_load_core_runtime && runtime "$@"; }
	agy()           { _shell_load_core_runtime && agy "$@"; }
	alias a="agy" aa="agy --dangerously-skip-permissions"
	alias agy-continue="agy -c" agyc="agy -c" agy-return="agy -c" agyr="agy -c"
	alias agy-auto="agy --dangerously-skip-permissions" agy-danger="agy --dangerously-skip-permissions"
	alias agya="agy --dangerously-skip-permissions" agyd="agy --dangerously-skip-permissions"
	alias agy-continue-auto="agy -c --dangerously-skip-permissions" agy-continue-danger="agy -c --dangerously-skip-permissions"
	alias agy-return-auto="agy -c --dangerously-skip-permissions" agy-return-danger="agy -c --dangerously-skip-permissions"
	alias agyca="agy -c --dangerously-skip-permissions" agycd="agy -c --dangerously-skip-permissions"
	alias agyra="agy -c --dangerously-skip-permissions" agyrd="agy -c --dangerously-skip-permissions"
	_shell_load_core_userland() {
		[ -n "${_SHELL_CORE_USERLAND_LOADED:-}" ] && return 0
		[ -f "${SHELL_REPO_DIR}/core/userland.sh" ] && . "${SHELL_REPO_DIR}/core/userland.sh" && _SHELL_CORE_USERLAND_LOADED=1
	}
	case "${SHELL_USERLAND:-default}" in
		gnu|GNU|1|bsd|BSD) _shell_load_core_userland ;;
		*)
			userland() { _shell_load_core_userland && userland "$@"; }
			gnu()      { _shell_load_core_userland && gnu "$@"; }
			bsd()      { _shell_load_core_userland && bsd "$@"; }
			default()  { _shell_load_core_userland && default "$@"; }
			;;
	esac
	[ -f "${_SHELL_ROOT}/context/${_ctx}/common.sh" ] && . "${_SHELL_ROOT}/context/${_ctx}/common.sh"
	[ -f "${_SHELL_ROOT}/context/${_ctx}/${_ctx_os}.sh" ] && . "${_SHELL_ROOT}/context/${_ctx}/${_ctx_os}.sh"
	_SHELL_TARGET_ENV_LOADED=1
	_SHELL_CONTEXT_LOADED=1
	unset _module _ctx _ctx_os
}

### ================================
### SUBCOMANDOS DE LINHA DE COMANDO
### ================================
_shell_help() {
	cat <<- EOF
		Universal Shell — Interface Unificada de Componente

		Uso:
		  shell.sh [comando] [opcoes]
		  . shell.sh               Sourceia e injeta runtime completo no shell atual

		Comandos:
		  update    Atualiza o repositorio (git pull --ff-only) e recarrega
		  bench     Mede a latencia de boot e inicializacao dos modulos
		  test      Valida a sintaxe Zsh, Bash, POSIX sh, ksh e Fish em todos os modulos
		  doctor    Audita presenca de ferramentas CLI modernas (eza, bat, fd, etc)
		  install   Executa instalador de configuracao nos shells do sistema
		  help      Exibe esta mensagem de ajuda
	EOF
}

_shell_update() {
	_shell_bootstrap
	update-shell "$@"
}

_shell_bench() {
	if [ -f "${_SHELL_ROOT}/benchmark.sh" ]; then
		sh "${_SHELL_ROOT}/benchmark.sh" "$@"
	else
		echo "❌ Script de benchmark não encontrado em ${_SHELL_ROOT}/benchmark.sh" >&2
		return 1
	fi
}

_shell_test() {
	echo "🧪 [Shell] Validando sintaxe dos scripts de shell..."
	if command -v make > "/dev/null" 2>&1; then
		make -C "${_SHELL_ROOT}" test
	else
		if command -v zsh > "/dev/null" 2>&1; then
			find "${_SHELL_ROOT}" -name "*.sh" -not -path "*/.git/*" -not -path "*/bash/*" -not -name "bash.sh" -not -path "*/ksh/*" -not -name "ksh.sh" -exec sh -c 'for _f in "$@"; do zsh -n "${_f}" || exit 1; done' sh {} + || return 1
		fi
		if command -v bash > "/dev/null" 2>&1; then
			find "${_SHELL_ROOT}" -name "*.sh" -not -path "*/.git/*" -not -path "*/zsh/*" -not -name "zsh.sh" -not -path "*/ksh/*" -not -name "ksh.sh" -exec sh -c 'for _f in "$@"; do bash -n "${_f}" || exit 1; done' sh {} + || return 1
		elif sh -c 'f-f() { :; }' 2> "/dev/null"; then
			find "${_SHELL_ROOT}" -name "*.sh" -not -path "*/.git/*" -not -path "*/zsh/*" -not -name "zsh.sh" -not -path "*/ksh/*" -not -name "ksh.sh" -exec sh -c 'for _f in "$@"; do sh -n "${_f}" || exit 1; done' sh {} + || return 1
		fi
		if command -v ksh > "/dev/null" 2>&1; then
			find "${_SHELL_ROOT}/core" "${_SHELL_ROOT}/library" "${_SHELL_ROOT}/target/openbsd/ksh" "${_SHELL_ROOT}/target/common/ksh" "${_SHELL_ROOT}/theme/ksh.sh" -name "*.sh" -exec sh -c 'for _f in "$@"; do ksh -n "${_f}" || exit 1; done' sh {} + || return 1
		elif command -v oksh > "/dev/null" 2>&1; then
			find "${_SHELL_ROOT}/core" "${_SHELL_ROOT}/library" "${_SHELL_ROOT}/target/openbsd/ksh" "${_SHELL_ROOT}/target/common/ksh" "${_SHELL_ROOT}/theme/ksh.sh" -name "*.sh" -exec sh -c 'for _f in "$@"; do oksh -n "${_f}" || exit 1; done' sh {} + || return 1
		fi
		if command -v fish > "/dev/null" 2>&1; then
			for _fish_file in "${_SHELL_ROOT}/target/common/fish/"*.fish; do
				[ -f "${_fish_file}" ] && { fish -n "${_fish_file}" || { unset _fish_file; return 1; }; }
			done
			unset _fish_file
		fi
		echo "✅ [Shell] Sintaxe validada com sucesso!"
	fi
}

_shell_doctor() {
	_shell_bootstrap
	echo "🔍 [Shell] Diagnosticando ferramentas CLI instaladas..."
	for _tool in eza exa bat batcat fd fdfind rg dust procs btm btop htop; do
		if command -v "${_tool}" > "/dev/null" 2>&1; then
			printf "  ✅ %-12s encontrado: %s\n" "${_tool}" "$(command -v "${_tool}")"
		fi
	done
	unset _tool
	case "$(uname -s 2> "/dev/null" || true)" in
		MINGW*|MSYS*|CYGWIN*|Windows_NT)
			echo "🔍 [Shell] Diagnóstico de ambiente Windows:"
			[ -e "/c/Windows/System32/WinHvPlatform.dll" ] && printf "  ✅ %-12s %s\n" "WHPX" "WinHvPlatform.dll presente" || printf "  ⚠ %-12s %s\n" "WHPX" "WinHvPlatform.dll ausente"
			_d_qemu="$(command -v qemu-system-x86_64 2> "/dev/null" || command -v qemu-system-x86_64.exe 2> "/dev/null" || true)"
			[ -n "${_d_qemu}" ] && printf "  ✅ %-12s %s\n" "QEMU" "${_d_qemu}" || printf "  ⚠ %-12s %s\n" "QEMU" "ausente"
			_d_ssh="$(command -v ssh 2> "/dev/null" || true)"
			printf "  ✅ %-12s ativo=%s (nativo=%s)\n" "OpenSSH" "${_d_ssh:-ausente}" "$([ -x "/c/Windows/System32/OpenSSH/ssh.exe" ] && echo "presente" || echo "ausente")"
			printf "  ✅ %-12s MSYSTEM=%s root=%s\n" "MSYS2" "${MSYSTEM:-none}" "${MSYS2_ROOT:-C:\\msys64}"
			_d_py="$(command -v python3 2> "/dev/null" || command -v python 2> "/dev/null" || true)"
			printf "  ✅ %-12s %s\n" "Python" "${_d_py:-ausente}"
			_d_sh=""
			for _ws in pwsh nu zsh bash sh fish; do
				command -v "${_ws}" > "/dev/null" 2>&1 && _d_sh="${_d_sh:+${_d_sh}, }${_ws}"
			done
			_d_clink="sem Clink"
			if command -v clink > "/dev/null" 2>&1 || [ -d "/c/Program Files (x86)/clink" ] || [ -d "/c/Program Files/clink" ] || { [ -n "${LOCALAPPDATA:-}" ] && [ -d "${LOCALAPPDATA}/clink" ]; }; then
				_d_clink="com Clink"
			fi
			command -v cmd.exe > "/dev/null" 2>&1 && _d_sh="${_d_sh:+${_d_sh}, }cmd (${_d_clink})"
			printf "  ✅ %-12s %s\n" "Shells" "${_d_sh:-nenhum}"
			unset _d_qemu _d_ssh _d_py _d_sh _ws _d_clink
			;;
	esac
}

_shell_install() {
	sh "${_SHELL_ROOT}/install.sh" "$@"
}

### ================================
### EXECUCAO PRINCIPAL
### ================================
if _shell_is_sourced; then
	_shell_bootstrap
	return 0 2> "/dev/null" || exit 0
fi

_cmd="${1:-help}"
[ "$#" -ge 1 ] && shift 1

case "${_cmd}" in
	update)  _shell_update "$@" ;;
	bench)   _shell_bench "$@" ;;
	test)    _shell_test ;;
	doctor)  _shell_doctor ;;
	install) _shell_install "$@" ;;
	help|-h|--help) _shell_help ;;
	*)
		echo "❌ Comando desconhecido: ${_cmd}" >&2
		_shell_help >&2
		exit 1
		;;
esac
