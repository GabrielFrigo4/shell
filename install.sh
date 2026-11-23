#!/usr/bin/env sh
# ----------------------------------------------------------------
# Utility: Universal Shell Installer
# ----------------------------------------------------------------

SHELL_REPO_DIR="$(cd "$(dirname "${0}")" && pwd)"
_shell_ifs="$(printf ' \t\n_')" && IFS="${_shell_ifs%_}" && unset _shell_ifs
[ -n "${ZSH_VERSION:-}" ] && setopt SH_WORD_SPLIT 2> "/dev/null" || true

### --------------------------------
### ACTIVE SHELL ELEVATION GUARD
### --------------------------------
if [ -z "${ZSH_VERSION:-}" ]; then
	_esc_ok=0
	_kebab_ok=0
	(eval '_t=$'\''\e'\''; [ "${#_t}" -eq 1 ]') 2> "/dev/null" && _esc_ok=1
	(eval 'f-f() { :; }') 2> "/dev/null" && _kebab_ok=1
	if [ "${_esc_ok}" -eq 0 ] || [ "${_kebab_ok}" -eq 0 ]; then
		if command -v zsh > "/dev/null" 2>&1; then
			exec zsh "$0" "$@"
		elif command -v bash > "/dev/null" 2>&1; then
			exec bash "$0" "$@"
		elif [ "${_kebab_ok}" -eq 0 ] || [ -z "${KSH_VERSION:-}" ]; then
			printf '%s\n' "❌ Current shell lacks required syntax support and neither zsh nor bash is installed." >&2
			exit 1
		fi
	fi
	unset _esc_ok _kebab_ok
fi

[ -f "${SHELL_REPO_DIR}/core/ui.sh" ] && . "${SHELL_REPO_DIR}/core/ui.sh"


### --------------------------------
### HELP DOCUMENTATION
### --------------------------------
_show_help() {
	cat <<- EOF
		Universal Shell Installer

		Usage:
		  install.sh [OPTIONS]

		Options:
		  -c, --context <CTX>      Context profile: desktop, server, container (default: desktop)
		  -s, --shell <SHELL>      Target shell: all, zsh, bash, sh, ksh, fish, pwsh, nu, cmd (default: all)
		  -u, --userland <MODE>    Userland mode: default, gnu, bsd (default: default)
		  -r, --runtime <MODE>     Runtime tier/tech: auto, native, compat, container, vm |
		                           linuxulator, bhyve, jail, incus, podman, kvm, vz, rosetta,
		                           msys2, wsl, hyperv, vmm, nvmm, zone (default: auto)
		      --pure               Native standalone templates, zero overhead (default)
		      --no-framework       Alias for --pure
		      --framework          Enable external frameworks (Oh-My-Zsh, Oh-My-Bash)
		      --with-framework     Alias for --framework
		      --oh-my-shell        Alias for --framework
		  -h, --help               Show this help message and exit

		Defaults:
		  By default, install.sh runs in pure mode (--pure), desktop context (-c desktop),
		  default userland (-u default), auto runtime (-r auto), and configures all detected shells (-s all).

		Examples:
		  install.sh                         # Default pure install for all detected shells
		  install.sh -c server               # Pure install configured for server environment
		  install.sh -r compat               # Prefer compat runtime (e.g. Linuxulator on FreeBSD)
		  install.sh -r bhyve                # Prefer Bhyve Linux VM dispatch on FreeBSD
		  install.sh -r container            # Prefer container isolation (Jail / Incus / Podman)
		  install.sh -s zsh                  # Configure only Zsh
		  install.sh -s fish                 # Configure only Fish
		  install.sh --framework             # Install with Oh-My-Zsh and Oh-My-Bash enabled
		  install.sh -c container -s bash    # Minimal container setup for Bash
	EOF
}

### --------------------------------
### PARSE ARGUMENTS
### --------------------------------
SHELL_CONTEXT="${SHELL_CONTEXT:-desktop}"
SHELL_TARGET="${SHELL_TARGET:-all}"
SHELL_FRAMEWORK="${SHELL_FRAMEWORK:-0}"
SHELL_USERLAND="${SHELL_USERLAND:-default}"
SHELL_RUNTIME="${SHELL_RUNTIME:-auto}"

for arg in "$@"; do
	case "${arg}" in
		--help|-h)
			_show_help
			exit 0
			;;
		--context=*)  SHELL_CONTEXT="${arg#*=}" ;;
		-c=*)         SHELL_CONTEXT="${arg#*=}" ;;
		--shell=*)    SHELL_TARGET="${arg#*=}" ;;
		-s=*)         SHELL_TARGET="${arg#*=}" ;;
		--userland=*) SHELL_USERLAND="${arg#*=}" ;;
		-u=*)         SHELL_USERLAND="${arg#*=}" ;;
		--runtime=*)  SHELL_RUNTIME="${arg#*=}" ;;
		-r=*)         SHELL_RUNTIME="${arg#*=}" ;;
		--framework|--with-framework|--oh-my-shell|--ohmysh|--omz|--omb) SHELL_FRAMEWORK=1 ;;
		--pure|--no-framework) SHELL_FRAMEWORK=0 ;;
	esac
done

_skip_next=0
for arg in "$@"; do
	if [ "${_skip_next}" -eq 1 ]; then
		SHELL_CONTEXT="${arg}"
		_skip_next=0
		continue
	fi
	if [ "${_skip_next}" -eq 2 ]; then
		SHELL_TARGET="${arg}"
		_skip_next=0
		continue
	fi
	if [ "${_skip_next}" -eq 3 ]; then
		SHELL_USERLAND="${arg}"
		_skip_next=0
		continue
	fi
	if [ "${_skip_next}" -eq 4 ]; then
		SHELL_RUNTIME="${arg}"
		_skip_next=0
		continue
	fi
	case "${arg}" in
		--context|-c)  _skip_next=1 ;;
		--shell|-s)    _skip_next=2 ;;
		--userland|-u) _skip_next=3 ;;
		--runtime|-r)  _skip_next=4 ;;
	esac
done
unset _skip_next

case "${SHELL_CONTEXT}" in
	desktop|server|container) ;;
	*)
		_ui_err "Invalid context '${SHELL_CONTEXT}'. Use 'desktop', 'server' or 'container'."
		_ui_info "Run '$0 --help' for usage instructions."
		exit 1
		;;
esac

case "${SHELL_TARGET}" in
	all|zsh|bash|sh|ksh|fish|pwsh|powershell|nu|nushell|cmd) ;;
	*)
		_ui_err "Invalid shell '${SHELL_TARGET}'. Use 'all', 'zsh', 'bash', 'sh', 'ksh', 'fish', 'pwsh', 'nu' or 'cmd'."
		_ui_info "Run '$0 --help' for usage instructions."
		exit 1
		;;
esac

case "${SHELL_USERLAND}" in
	default|gnu|bsd) ;;
	*)
		_ui_err "Invalid userland '${SHELL_USERLAND}'. Use 'default', 'gnu' or 'bsd'."
		_ui_info "Run '$0 --help' for usage instructions."
		exit 1
		;;
esac

_runtime_lower="$(printf '%s' "${SHELL_RUNTIME}" | tr '[:upper:]' '[:lower:]')"
case "${_runtime_lower}" in
	auto|default)                   SHELL_RUNTIME="auto" ;;
	native|compat|container|vm)     SHELL_RUNTIME="${_runtime_lower}" ;;
	linuxulator|bhyve|podman|rosetta|vmm|nvmm|hyperv) SHELL_RUNTIME="${_runtime_lower}" ;;
	hyper-v)                        SHELL_RUNTIME="hyperv" ;;
	jail|jails|bastille)            SHELL_RUNTIME="jail" ;;
	incus|lxc)                      SHELL_RUNTIME="incus" ;;
	kvm|qemu)                       SHELL_RUNTIME="kvm" ;;
	vz|hvf|lima|orb|orbstack|colima) SHELL_RUNTIME="vz" ;;
	msys2|msys)                     SHELL_RUNTIME="msys2" ;;
	wsl|wsl2)                       SHELL_RUNTIME="wsl" ;;
	zone|zones)                     SHELL_RUNTIME="zone" ;;
	*)
		_ui_err "Invalid runtime '${SHELL_RUNTIME}'. Use 'auto', 'native', 'compat', 'container', 'vm' or an OS backend."
		_ui_info "Run '$0 --help' for usage instructions."
		exit 1
		;;
esac
unset _runtime_lower

### --------------------------------
### DETECT ENVIRONMENT
### --------------------------------
for _core in detect.sh ui.sh elevate.sh perms.sh path.sh deploy.sh; do
	[ -f "${SHELL_REPO_DIR}/core/${_core}" ] && . "${SHELL_REPO_DIR}/core/${_core}"
done
unset _core
_cache_clean
OS_NAME="$(_detect_os)"
SHELL_NAME="$(_detect_shell)"

### --------------------------------
### DETERMINE TARGET SHELLS
### --------------------------------
if [ "${SHELL_TARGET}" != "all" ]; then
	TARGET_SHELLS="${SHELL_TARGET}"
else
	TARGET_SHELLS=""
	case "${OS_NAME}" in
		freebsd)
			command -v zsh > "/dev/null" 2>&1 && TARGET_SHELLS="${TARGET_SHELLS} zsh"
			command -v bash > "/dev/null" 2>&1 && TARGET_SHELLS="${TARGET_SHELLS} bash"
			TARGET_SHELLS="${TARGET_SHELLS} sh"
			;;
		openbsd)
			command -v zsh > "/dev/null" 2>&1 && TARGET_SHELLS="${TARGET_SHELLS} zsh"
			command -v bash > "/dev/null" 2>&1 && TARGET_SHELLS="${TARGET_SHELLS} bash"
			command -v ksh > "/dev/null" 2>&1 && TARGET_SHELLS="${TARGET_SHELLS} ksh"
			;;
		linux|macos|windows|netbsd|illumos)
			command -v zsh > "/dev/null" 2>&1 && TARGET_SHELLS="${TARGET_SHELLS} zsh"
			command -v bash > "/dev/null" 2>&1 && TARGET_SHELLS="${TARGET_SHELLS} bash"
			;;
		*)
			TARGET_SHELLS="${SHELL_NAME}"
			;;
	esac

	command -v fish > "/dev/null" 2>&1 && TARGET_SHELLS="${TARGET_SHELLS} fish"
	if command -v pwsh > "/dev/null" 2>&1 || command -v powershell > "/dev/null" 2>&1; then
		TARGET_SHELLS="${TARGET_SHELLS} pwsh"
	fi
	if [ "${OS_NAME}" = "windows" ]; then
		TARGET_SHELLS="${TARGET_SHELLS} nu cmd"
	else
		command -v nu > "/dev/null" 2>&1 && TARGET_SHELLS="${TARGET_SHELLS} nu"
	fi

	if [ -z "${TARGET_SHELLS}" ]; then
		TARGET_SHELLS="${SHELL_NAME}"
	fi
	TARGET_SHELLS="$(echo "${TARGET_SHELLS}" | sed 's/^[ ]*//')"
fi

_ui_banner "Shell Installer"
_ui_info "Detected repo:   ${SHELL_REPO_DIR}"
_ui_info "Detected OS:     ${OS_NAME}"
_ui_info "Current shell:   ${SHELL_NAME}"
_ui_info "Target shell(s): ${TARGET_SHELLS}"
_ui_info "Context:         ${SHELL_CONTEXT}"
_ui_info "Userland:        ${SHELL_USERLAND}"
_ui_info "Runtime:         ${SHELL_RUNTIME}"
if [ "${SHELL_FRAMEWORK}" -eq 1 ]; then
	_ui_info "Mode:            framework (Oh-My-Bash / Oh-My-Zsh enabled)"
else
	_ui_info "Mode:            pure (standalone native templates, zero overhead)"
fi

### --------------------------------
### REPOSITORY PERMISSIONS
### --------------------------------
_install_repo_perms "${SHELL_REPO_DIR}" "${OS_NAME}"

### --------------------------------
### STANDALONE BASE TEMPLATE
### --------------------------------
_generate_rc_pure() {
	local _target="${1:-}"
	cat <<- 'EOF'
		### ================================
		### INTERACTIVE GUARD
		### ================================
		case "$-" in
		    *i*) ;;
		    *) return ;;
		esac
	EOF

	if [ "${_target}" = "sh" ]; then
		cat <<- 'EOF'

			### ================================
			### SHELL COMPATIBILITY GUARD
			### ================================
			[ -n "${ZSH_VERSION:-}" ] && return 0
			[ -n "${BASH_VERSION:-}" ] && return 0
			[ -n "${KSH_VERSION:-}" ] && return 0
			[ -n "${NETBSD_SHELL:-}" ] && return 0
			[ -n "${YASH_VERSION:-}" ] && return 0

			case "${0##*/}" in
			    *zsh*|*bash*|*dash*|*busybox*|*ash*|*hush*|*ksh*|*mksh*|*pdksh*|*oksh*|*yash*|*posh*) return 0 ;;
			esac

			builtin : 2> "/dev/null" || return 0
		EOF
	elif [ "${_target}" = "ksh" ]; then
		cat <<- 'EOF'

			### ================================
			### SHELL COMPATIBILITY GUARD
			### ================================
			[ -n "${ZSH_VERSION:-}" ] && return 0
			[ -n "${BASH_VERSION:-}" ] && return 0
			[ -n "${NETBSD_SHELL:-}" ] && return 0
			[ -n "${YASH_VERSION:-}" ] && return 0

			case "${0##*/}" in
			    *zsh*|*bash*|*dash*|*busybox*|*ash*|*hush*|*yash*|*posh*) return 0 ;;
			esac
		EOF
	fi
}

### --------------------------------
### TARGET SHELL INSTALLER
### --------------------------------
_set_profile_var() {
	local _pf_file="$1" _pf_var="$2" _pf_val="$3" _pf_root="${4:-0}"
	local _pf_line="export ${_pf_var}=\"${_pf_val}\""
	if [ "${_pf_root}" -eq 1 ]; then
		if _as_root test -f "${_pf_file}" 2> "/dev/null"; then
			if _as_root grep -qF "export ${_pf_var}=" "${_pf_file}" 2> "/dev/null"; then
				local _tmp_pf="${TMPDIR:-/tmp}/shell_pf.$$"
				if _as_root cat "${_pf_file}" 2> "/dev/null" | sed "s|^export ${_pf_var}=.*|${_pf_line}|" >| "${_tmp_pf}"; then
					_as_root tee "${_pf_file}" < "${_tmp_pf}" > "/dev/null" 2>&1 || true
				fi
				rm -f "${_tmp_pf}"
			else
				printf '%s\n' "${_pf_line}" | _as_root tee -a "${_pf_file}" > "/dev/null" 2>&1 || true
			fi
		else
			printf '%s\n' "${_pf_line}" | _as_root tee "${_pf_file}" > "/dev/null" 2>&1 || true
		fi
		return 0
	fi
	if [ -f "${_pf_file}" ]; then
		if grep -qF "export ${_pf_var}=" "${_pf_file}" 2> "/dev/null"; then
			if sed "s|^export ${_pf_var}=.*|${_pf_line}|" "${_pf_file}" >| "${_pf_file}.tmp"; then
				mv -f "${_pf_file}.tmp" "${_pf_file}"
			else
				rm -f "${_pf_file}.tmp"
			fi
		else
			printf '%s\n' "${_pf_line}" >> "${_pf_file}"
		fi
	else
		printf '%s\n' "${_pf_line}" >| "${_pf_file}"
	fi
}

_install_shell_target() {
	local _target_shell="${1}"
	local _prompt_file="${SHELL_REPO_DIR}/target/${OS_NAME}/${_target_shell}/prompt.sh"

	if [ ! -f "${_prompt_file}" ]; then
		_ui_warn "No prompt file found for ${_target_shell} at: ${_prompt_file}"
		_ui_info "Skipping ${_target_shell}."
		return 0
	fi

	local _rc_file
	local _root_rc_file
	case "${_target_shell}" in
		zsh)  _rc_file="${HOME}/.zshrc";  _root_rc_file="/root/.zshrc" ;;
		bash) _rc_file="${HOME}/.bashrc"; _root_rc_file="/root/.bashrc" ;;
		sh)   _rc_file="${HOME}/.shrc";   _root_rc_file="/root/.shrc" ;;
		ksh)  _rc_file="${HOME}/.kshrc";  _root_rc_file="/root/.kshrc" ;;
		*)    _rc_file="${HOME}/.${_target_shell}rc"; _root_rc_file="/root/.${_target_shell}rc" ;;
	esac

	rm -f "${_rc_file}"
	if [ "${OS_NAME}" != "windows" ]; then
		_as_root rm -f "${_root_rc_file}" 2> "/dev/null" || true
	fi

	if [ "${_target_shell}" = "zsh" ]; then
		local _zshenv="${HOME}/.zshenv"
		local _root_zshenv="/root/.zshenv"
		if [ "${OS_NAME}" != "windows" ]; then
			if [ ! -f "${_zshenv}" ] || ! grep -qF "unsetopt GLOBAL_RCS" "${_zshenv}" 2> "/dev/null"; then
				cat <<- 'EOF' >| "${_zshenv}"
					### ================================
					### ZSH ENVIRONMENT
					### ================================
					unsetopt GLOBAL_RCS

					export PATH="${HOME}/.local/bin:${HOME}/.gemini/antigravity-cli/bin:${HOME}/.cargo/bin:${PATH}"
				EOF
			elif ! grep -qF ".local/bin" "${_zshenv}" 2> "/dev/null"; then
				cat <<- 'EOF' >> "${_zshenv}"

					export PATH="${HOME}/.local/bin:${HOME}/.gemini/antigravity-cli/bin:${HOME}/.cargo/bin:${PATH}"
				EOF
			fi
			if ! _as_root test -f "${_root_zshenv}" 2> "/dev/null" || ! _as_root grep -qF "unsetopt GLOBAL_RCS" "${_root_zshenv}" 2> "/dev/null"; then
				cat <<- 'EOF' | _as_root tee "${_root_zshenv}" > "/dev/null" 2>&1 || true
					### ================================
					### ZSH ENVIRONMENT
					### ================================
					unsetopt GLOBAL_RCS
				EOF
			fi
		else
			if [ -f "${_zshenv}" ] && grep -qF "unsetopt GLOBAL_RCS" "${_zshenv}" 2> "/dev/null"; then
				sed '/unsetopt GLOBAL_RCS/s/^/# /' "${_zshenv}" >| "${_zshenv}.tmp" && mv -f "${_zshenv}.tmp" "${_zshenv}"
			fi
		fi
	fi

	if [ "${_target_shell}" = "bash" ] && [ "${OS_NAME}" = "windows" ]; then
		local _bash_profile="${HOME}/.bash_profile"
		if [ -f "${_bash_profile}" ]; then
			if ! grep -qF "CYG_SYS_BASHRC" "${_bash_profile}" 2> "/dev/null"; then
				echo 'export CYG_SYS_BASHRC="1"' >> "${_bash_profile}"
			fi
		fi
	fi

	if [ "${_target_shell}" = "ksh" ] || [ "${_target_shell}" = "sh" ]; then
		local _profile="${HOME}/.profile"
		local _root_profile="/root/.profile"
		local _rc_name=".${_target_shell}rc"
		if [ ! -f "${_profile}" ] || ! grep -qF "export ENV=" "${_profile}" 2> "/dev/null"; then
			printf '%s\n' "export ENV=\"\${HOME}/${_rc_name}\"" >> "${_profile}"
		fi
		_set_profile_var "${_profile}" "SHELL_USERLAND" "${SHELL_USERLAND}" 0
		_set_profile_var "${_profile}" "SHELL_RUNTIME" "${SHELL_RUNTIME}" 0
		if [ "${OS_NAME}" != "windows" ]; then
			if ! _as_root test -f "${_root_profile}" 2> "/dev/null" || ! _as_root grep -qF "export ENV=" "${_root_profile}" 2> "/dev/null"; then
				printf '%s\n' "export ENV=\"/root/${_rc_name}\"" | _as_root tee -a "${_root_profile}" > "/dev/null" 2>&1 || true
			fi
			_set_profile_var "${_root_profile}" "SHELL_USERLAND" "${SHELL_USERLAND}" 1
			_set_profile_var "${_root_profile}" "SHELL_RUNTIME" "${SHELL_RUNTIME}" 1
		fi
	fi

	if [ "${OS_NAME}" = "freebsd" ] && [ -f "${SHELL_REPO_DIR}/target/freebsd/editrc" ]; then
		if [ ! -f "${HOME}/.editrc" ] || grep -qF "rl_complete" "${HOME}/.editrc" 2> "/dev/null" || ! grep -qF "sh-complete" "${HOME}/.editrc" 2> "/dev/null" || ! grep -qF '$<0>' "${HOME}/.editrc" 2> "/dev/null"; then
			cp "${SHELL_REPO_DIR}/target/freebsd/editrc" "${HOME}/.editrc"
			_as_root cp "${SHELL_REPO_DIR}/target/freebsd/editrc" "/root/.editrc" 2> "/dev/null" || true
		fi
	fi

	if [ "${SHELL_FRAMEWORK}" -eq 0 ] || [ "${_target_shell}" = "sh" ] || [ "${_target_shell}" = "ksh" ]; then
		case "${_target_shell}" in
			zsh)
				if [ -d "${HOME}/.oh-my-zsh" ]; then
					_ui_info "Removing existing Oh-My-Zsh (--pure mode)..."
					rm -rf "${HOME}/.oh-my-zsh"
				fi
				if [ "${OS_NAME}" != "windows" ]; then
					_as_root rm -rf "/root/.oh-my-zsh" 2> "/dev/null" || true
				fi
				;;
			bash)
				if [ -d "${HOME}/.oh-my-bash" ]; then
					_ui_info "Removing existing Oh-My-Bash (--pure mode)..."
					rm -rf "${HOME}/.oh-my-bash" "${HOME}/.osh-update"
				fi
				if [ "${OS_NAME}" != "windows" ]; then
					_as_root rm -rf "/root/.oh-my-bash" "/root/.osh-update" 2> "/dev/null" || true
				fi
				;;
		esac

		_generate_rc_pure "${_target_shell}" >| "${_rc_file}"
		if [ "${OS_NAME}" != "windows" ]; then
			_generate_rc_pure "${_target_shell}" | _as_root tee "${_root_rc_file}" > "/dev/null" 2>&1 || true
		fi
	else
		case "${_target_shell}" in
			zsh)
				if command -v zsh > "/dev/null" 2>&1; then
					if [ ! -d "${HOME}/.oh-my-zsh" ]; then
						KEEP_ZSHRC=no OVERWRITE_CONFIRMATION=no curl -fsSL "https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh" | zsh -s -- --unattended
					else
						cp "${HOME}/.oh-my-zsh/templates/zshrc.zsh-template" "${_rc_file}"
					fi
					if [ -f "${_rc_file}" ]; then
						sed "s/^# zstyle ':omz:update' mode disabled/zstyle ':omz:update' mode disabled/" "${_rc_file}" >| "${_rc_file}.tmp" && mv -f "${_rc_file}.tmp" "${_rc_file}"
						if ! grep -qF 'ZSH_DISABLE_COMPFIX' "${_rc_file}" 2> "/dev/null"; then
							awk '/^export ZSH=/ { print "ZSH_DISABLE_COMPFIX=\"true\"" } { print }' "${_rc_file}" >| "${_rc_file}.tmp" && mv -f "${_rc_file}.tmp" "${_rc_file}"
						fi
					fi
					[ -f "${HOME}/.zcompdump" ] && zsh -c 'zcompile "${HOME}/.zcompdump"' 2> "/dev/null" || true
					if [ "${OS_NAME}" != "windows" ]; then
						if ! _as_root test -d "/root/.oh-my-zsh"; then
							_as_root env KEEP_ZSHRC=no OVERWRITE_CONFIRMATION=no sh -c 'curl -fsSL "https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh" | zsh -s -- --unattended'
						else
							_as_root cp "/root/.oh-my-zsh/templates/zshrc.zsh-template" "${_root_rc_file}"
						fi
						if _as_root test -f "${_root_rc_file}"; then
							_as_root sh -c 'sed "s/^# zstyle '\'':omz:update'\'' mode disabled/zstyle '\'':omz:update'\'' mode disabled/" "$1" >| "$1.tmp" && mv -f "$1.tmp" "$1"' _ "${_root_rc_file}"
							if ! _as_root grep -qF 'ZSH_DISABLE_COMPFIX' "${_root_rc_file}" 2> "/dev/null"; then
								_as_root sh -c 'awk '\''/^export ZSH=/ { print "ZSH_DISABLE_COMPFIX=\"true\"" } { print }'\'' "$1" >| "$1.tmp" && mv -f "$1.tmp" "$1"' _ "${_root_rc_file}"
							fi
						fi
					fi
				fi
				;;
			bash)
				if command -v bash > "/dev/null" 2>&1; then
					if [ ! -d "${HOME}/.oh-my-bash" ]; then
						KEEP_BASHRC=no curl -fsSL "https://raw.githubusercontent.com/ohmybash/oh-my-bash/master/tools/install.sh" | bash -s -- --unattended
					else
						cp "${HOME}/.oh-my-bash/templates/bashrc.osh-template" "${_rc_file}"
					fi
					if [ -f "${_rc_file}" ]; then
						sed -e 's/OSH_THEME="[^"]*"/OSH_THEME=""/' -e 's/^# DISABLE_AUTO_UPDATE="true"/DISABLE_AUTO_UPDATE="true"/' "${_rc_file}" >| "${_rc_file}.tmp" && mv -f "${_rc_file}.tmp" "${_rc_file}"
						awk '
							/^completions=\(/ { print "completions=(git ssh)"; skip=1; next }
							/^aliases=\(/     { print "aliases=(general)"; skip=1; next }
							/^plugins=\(/     { print "plugins=(bashmarks)"; skip=1; next }
							skip && /^\)/     { skip=0; next }
							!skip             { print }
						' "${_rc_file}" >| "${_rc_file}.tmp" && mv -f "${_rc_file}.tmp" "${_rc_file}"
					fi
					if [ "${OS_NAME}" != "windows" ]; then
						if ! _as_root test -d "/root/.oh-my-bash"; then
							_as_root env KEEP_BASHRC=no sh -c 'curl -fsSL "https://raw.githubusercontent.com/ohmybash/oh-my-bash/master/tools/install.sh" | bash -s -- --unattended'
						else
							_as_root cp "/root/.oh-my-bash/templates/bashrc.osh-template" "${_root_rc_file}"
						fi
						if _as_root test -f "${_root_rc_file}"; then
							_as_root sh -c 'sed -e '\''s/OSH_THEME="[^"]*"/OSH_THEME=""/'\'' -e '\''s/^# DISABLE_AUTO_UPDATE="true"/DISABLE_AUTO_UPDATE="true"/'\'' "$1" >| "$1.tmp" && mv -f "$1.tmp" "$1"' _ "${_root_rc_file}"
							_as_root sh -c 'awk '\''
								/^completions=\(/ { print "completions=(git ssh)"; skip=1; next }
								/^aliases=\(/     { print "aliases=(general)"; skip=1; next }
								/^plugins=\(/     { print "plugins=(bashmarks)"; skip=1; next }
								skip && /^\)/     { skip=0; next }
								!skip             { print }
							'\'' "$1" >| "$1.tmp" && mv -f "$1.tmp" "$1"' _ "${_root_rc_file}"
						fi
					fi
				fi
				;;
		esac
	fi

	local _source_cmd="."
	local _repo_dir_line="export SHELL_REPO_DIR=\"${SHELL_REPO_DIR}\""
	local _context_line="export SHELL_CONTEXT=\"${SHELL_CONTEXT}\""
	local _userland_line="export SHELL_USERLAND=\"${SHELL_USERLAND}\""
	local _runtime_line="export SHELL_RUNTIME=\"${SHELL_RUNTIME}\""
	local _source_line="${_source_cmd} \"\${SHELL_REPO_DIR}/target/${OS_NAME}/${_target_shell}/prompt.sh\""
	local _setup_block

	_setup_block="$(cat <<- EOF

		### ================================
		### SHELL ENVIRONMENT SETUP
		### ================================
		${_repo_dir_line}
		${_context_line}
		${_userland_line}
		${_runtime_line}
		export SHELL_FRAMEWORK=${SHELL_FRAMEWORK}
		unset _SHELL_TARGET_ENV_LOADED _SHELL_CONTEXT_LOADED

		for _file in detect.sh ui.sh elevate.sh perms.sh path.sh; do
			[ -f "\${SHELL_REPO_DIR}/core/\${_file}" ] && ${_source_cmd} "\${SHELL_REPO_DIR}/core/\${_file}"
		done
		for _file in "\${SHELL_REPO_DIR}/library/"*.sh; do
			case "\${_file##*/}" in
				desktop.sh) [ "\${SHELL_CONTEXT:-desktop}" = "desktop" ] || continue ;;
			esac
			[ -f "\${_file}" ] && ${_source_cmd} "\${_file}"
		done
		[ -f "\${SHELL_REPO_DIR}/target/${OS_NAME}/environment.sh" ] && ${_source_cmd} "\${SHELL_REPO_DIR}/target/${OS_NAME}/environment.sh"
		for _file in "\${SHELL_REPO_DIR}/core/"*.sh; do
			case "\${_file##*/}" in
				deploy.sh|perms.sh|detect.sh|ui.sh|elevate.sh|path.sh) continue ;;
			esac
			[ -f "\${_file}" ] && ${_source_cmd} "\${_file}"
		done
		unset _file

		${_source_line}
	EOF
	)"

	_ui_info "Target RC file: ${_rc_file}"
	if grep -qF "${_source_line}" "${_rc_file}" 2> "/dev/null"; then
		_ui_info "Shell config already installed in ${_rc_file}. Skipping."
	else
		echo "${_setup_block}" | tee -a "${_rc_file}" > "/dev/null"
		_ui_ok "Added source lines to ${_rc_file}"
	fi

	if [ "${OS_NAME}" != "windows" ]; then
		_ui_info "Target RC file: ${_root_rc_file} (root)"
		if _as_root grep -qF "${_source_line}" "${_root_rc_file}" 2> "/dev/null"; then
			_ui_info "Shell config already installed in ${_root_rc_file}. Skipping."
		else
			echo "${_setup_block}" | _as_root tee -a "${_root_rc_file}" > "/dev/null" 2>&1 || true
			_ui_ok "Added source lines to ${_root_rc_file}"
		fi
	fi
}

### --------------------------------
### EXECUTE INSTALLATION
### --------------------------------
for _target in ${TARGET_SHELLS}; do
	echo ""
	_ui_step "Configuring for shell: ${_target}"
	case "${_target}" in
		fish|pwsh|powershell|nu|nushell|cmd)
			_install_extended_shell "${_target}"
			if [ "${_target}" = "fish" ]; then
				_fish_conf_d="${XDG_CONFIG_HOME:-${HOME}/.config}/fish/conf.d"
				mkdir -p "${_fish_conf_d}"
				printf 'set -gx SHELL_USERLAND "%s"\n' "${SHELL_USERLAND}" >| "${_fish_conf_d}/00-shell-userland.fish"
				printf 'set -gx SHELL_RUNTIME "%s"\n' "${SHELL_RUNTIME}" >| "${_fish_conf_d}/00-shell-runtime.fish"
				chmod 0644 "${_fish_conf_d}/00-shell-userland.fish" "${_fish_conf_d}/00-shell-runtime.fish" 2> "/dev/null" || true
				unset _fish_conf_d
			fi
			;;
		*)
			_install_shell_target "${_target}"
			;;
	esac
done

_ui_banner "Installation Completed"
_ui_ok "Installation finished for target shells: ${TARGET_SHELLS}"
_ui_info "Restart your terminal or reload your shell profile."
