# ----------------------------------------------------------------
# Core: OS, Shell, Distro & Terminal Environment Detection
# ----------------------------------------------------------------

### ================================
### CACHE ENGINE
### ================================

### --------------------------------
### CACHE DIRECTORY & ENVIRONMENT
### --------------------------------
_SHELL_CACHE_DIR="${XDG_RUNTIME_DIR:-/tmp}/.universal_shell_cache_${USER:-${USERNAME:-${LOGNAME:-$(id -un 2> "/dev/null" || echo "user")}}}"
_SHELL_CACHE_FILE="${_SHELL_CACHE_DIR}/cache.env"
_SHELL_CACHE_SCHEMA="3"

[ -f "${_SHELL_CACHE_FILE}" ] && . "${_SHELL_CACHE_FILE}" 2> "/dev/null"
if [ -d "${_SHELL_CACHE_DIR}" ] && [ "${_DETECTED_CACHE_SCHEMA:-}" != "${_SHELL_CACHE_SCHEMA}" ]; then
	command rm -rf "${_SHELL_CACHE_DIR}" 2> "/dev/null" || true
	unset _DETECTED_OS _DETECTED_DISTRO _DETECTED_DISTRO_FAMILY \
		_DETECTED_DISTRO_ICON _DETECTED_DISTRO_VERSION _DETECTED_NT_VERSION \
		_DETECTED_DESKTOP_ENV _DETECTED_COLOR_SCHEME _DETECTED_GTK_THEME \
		_DETECTED_QT_THEME _DETECTED_QT_PLATFORM_THEME _DETECTED_EZA \
		_DETECTED_BAT _DETECTED_RG _DETECTED_FD _DETECTED_DUST \
		_DETECTED_PROCS _DETECTED_BOTTOM _DETECTED_ZOXIDE \
		_DETECTED_CURSOR_THEME _DETECTED_CURSOR_SIZE _DETECTED_ESCALATOR \
		_DETECTED_KERNEL_RELEASE _DETECTED_VIRT_ENV _DETECTED_CACHE_SCHEMA 2> "/dev/null" || true
fi

if [ -z "${_DETECTED_SHELL:-}" ]; then
	if [ -n "${ZSH_VERSION:-}" ]; then _DETECTED_SHELL="zsh"
	elif [ -n "${BASH_VERSION:-}" ]; then _DETECTED_SHELL="bash"
	elif [ -n "${KSH_VERSION:-}" ]; then _DETECTED_SHELL="ksh"
	elif [ -n "${FISH_VERSION:-}" ]; then _DETECTED_SHELL="fish"
	elif [ -n "${NU_VERSION:-}" ]; then _DETECTED_SHELL="nu"
	fi
fi

### --------------------------------
### CACHE READ
### --------------------------------
_cache_read() {
	local _file="${_SHELL_CACHE_DIR}/${1}"
	if [ -f "${_file}" ]; then
		local _value
		IFS= read -r _value < "${_file}" 2> "/dev/null"
		echo "${_value}"
		return 0
	fi
	return 1
}

### --------------------------------
### CACHE WRITE
### --------------------------------
_cache_write() {
	[ -d "${_SHELL_CACHE_DIR}" ] || command mkdir -p "${_SHELL_CACHE_DIR}" 2> "/dev/null" || return 1
	printf '%s\n' "${2}" >| "${_SHELL_CACHE_DIR}/${1}" 2> "/dev/null"
	local _var_name=""
	case "${1}" in
		os)                _var_name="_DETECTED_OS" ;;
		distro)            _var_name="_DETECTED_DISTRO" ;;
		distro_family)     _var_name="_DETECTED_DISTRO_FAMILY" ;;
		distro_icon)       _var_name="_DETECTED_DISTRO_ICON" ;;
		distro_version)    _var_name="_DETECTED_DISTRO_VERSION" ;;
		nt_version)        _var_name="_DETECTED_NT_VERSION" ;;
		kernel_release)    _var_name="_DETECTED_KERNEL_RELEASE" ;;
		virt_env)          _var_name="_DETECTED_VIRT_ENV" ;;
		escalator)         _var_name="_DETECTED_ESCALATOR" ;;
		desktop_env)       _var_name="_DETECTED_DESKTOP_ENV" ;;
		color_scheme)      _var_name="_DETECTED_COLOR_SCHEME" ;;
		gtk_theme)         _var_name="_DETECTED_GTK_THEME" ;;
		qt_theme)          _var_name="_DETECTED_QT_THEME" ;;
		qt_platform_theme) _var_name="_DETECTED_QT_PLATFORM_THEME" ;;
		eza)               _var_name="_DETECTED_EZA" ;;
		bat)               _var_name="_DETECTED_BAT" ;;
		rg)                _var_name="_DETECTED_RG" ;;
		fd)                _var_name="_DETECTED_FD" ;;
		dust)              _var_name="_DETECTED_DUST" ;;
		procs)             _var_name="_DETECTED_PROCS" ;;
		bottom)            _var_name="_DETECTED_BOTTOM" ;;
		zoxide)            _var_name="_DETECTED_ZOXIDE" ;;
		cursor_theme)      _var_name="_DETECTED_CURSOR_THEME" ;;
		cursor_size)       _var_name="_DETECTED_CURSOR_SIZE" ;;
		*)                 _var_name="_DETECTED_$(printf '%s' "${1}" | tr '[:lower:]' '[:upper:]')" ;;
	esac
	if [ -f "${_SHELL_CACHE_FILE}" ]; then
		local _found=0
		local _tmp_cache="${_SHELL_CACHE_FILE}.tmp.$$"
		local _line
		: >| "${_tmp_cache}" 2> "/dev/null" || true
		while IFS= read -r _line || [ -n "${_line}" ]; do
			case "${_line}" in
				"${_var_name}="*)
					if [ "${_found}" -eq 0 ]; then
						printf '%s="%s"\n' "${_var_name}" "${2}" >> "${_tmp_cache}" 2> "/dev/null"
						_found=1
					fi
					;;
				*)
					printf '%s\n' "${_line}" >> "${_tmp_cache}" 2> "/dev/null"
					;;
			esac
		done < "${_SHELL_CACHE_FILE}"
		if [ "${_found}" -eq 0 ]; then
			printf '%s="%s"\n' "${_var_name}" "${2}" >> "${_tmp_cache}" 2> "/dev/null"
		fi
		command mv -f "${_tmp_cache}" "${_SHELL_CACHE_FILE}" 2> "/dev/null" || command rm -f "${_tmp_cache}" 2> "/dev/null" || true
	else
		printf '_DETECTED_CACHE_SCHEMA="%s"\n%s="%s"\n' "${_SHELL_CACHE_SCHEMA}" "${_var_name}" "${2}" >| "${_SHELL_CACHE_FILE}" 2> "/dev/null" || true
		_DETECTED_CACHE_SCHEMA="${_SHELL_CACHE_SCHEMA}"
	fi
	eval "${_var_name}=\"\${2}\"" 2> "/dev/null" || true
}

### --------------------------------
### CACHE CLEAN
### --------------------------------
_cache_clean() {
	[ -d "${_SHELL_CACHE_DIR}" ] && command rm -rf "${_SHELL_CACHE_DIR}" 2> "/dev/null" || true
	command rm -rf "${XDG_CACHE_HOME:-${HOME}/.cache}/shell" 2> "/dev/null" || true
	unset _DETECTED_OS _DETECTED_SHELL _DETECTED_DISTRO _DETECTED_DISTRO_FAMILY \
		_DETECTED_DISTRO_ICON _DETECTED_DISTRO_VERSION _DETECTED_NT_VERSION \
		_DETECTED_DESKTOP_ENV _DETECTED_COLOR_SCHEME _DETECTED_GTK_THEME \
		_DETECTED_QT_THEME _DETECTED_QT_PLATFORM_THEME _DETECTED_EZA \
		_DETECTED_BAT _DETECTED_RG _DETECTED_FD _DETECTED_DUST \
		_DETECTED_PROCS _DETECTED_BOTTOM _DETECTED_ZOXIDE \
		_DETECTED_CURSOR_THEME _DETECTED_CURSOR_SIZE _DETECTED_ESCALATOR \
		_DETECTED_KERNEL_RELEASE _DETECTED_VIRT_ENV _DETECTED_CACHE_SCHEMA _IS_RAW_TTY_CACHED \
		_SHELL_TARGET_ENV_LOADED _SHELL_CONTEXT_LOADED 		_SHELL_DESKTOP_DEVICE_LOADED _SHELL_DESKTOP_KIOSK_LOADED _SHELL_DESKTOP_SESSION_LOADED 2> "/dev/null" || true
}

### ================================
### SHELL DETECTION
### ================================

### --------------------------------
### DETECT OS
### --------------------------------
_detect_os() {
	[ -n "${_DETECTED_OS+x}" ] && echo "${_DETECTED_OS}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/os" ]; then
		_DETECTED_OS="$(_cache_read "os")"
		echo "${_DETECTED_OS}"
		return 0
	fi

	case "$(uname -s)" in
		Linux*)                        _DETECTED_OS="linux" ;;
		FreeBSD*)                      _DETECTED_OS="freebsd" ;;
		OpenBSD*)                      _DETECTED_OS="openbsd" ;;
		NetBSD*)                       _DETECTED_OS="netbsd" ;;
		SunOS*)                        _DETECTED_OS="illumos" ;;
		Darwin*)                       _DETECTED_OS="macos" ;;
		MINGW*|CYGWIN*|MSYS*|Windows*) _DETECTED_OS="windows" ;;
		*)                             _DETECTED_OS="unknown" ;;
	esac
	_cache_write "os" "${_DETECTED_OS}"
	echo "${_DETECTED_OS}"
}

### --------------------------------
### DETECT WSL
### --------------------------------
_is_wsl() {
	[ -n "${WSL_DISTRO_NAME:-}" ] || [ -n "${WSL_INTEROP:-}" ] && return 0
	if [ -r "/proc/version" ]; then
		local _proc_version
		read -r _proc_version < "/proc/version" 2> "/dev/null"
		case "${_proc_version}" in
			*[Mm]icrosoft*|*WSL*) return 0 ;;
		esac
	fi
	return 1
}

### --------------------------------
### VIRTUALIZATION & CONTAINERS
### --------------------------------
_is_container() {
	[ "${SHELL_CONTEXT:-}" = "container" ] && return 0
	if [ -f "/.dockerenv" ] || [ -f "/run/.containerenv" ] || [ -f "/run/host/container-manager" ] || [ -n "${container:-}" ]; then
		return 0
	fi
	case "$(_detect_os)" in
		freebsd)
			[ "$(command sysctl -n security.jail.jailed 2> "/dev/null" || echo 0)" = "1" ] && return 0
			;;
		linux)
			if [ -r "/proc/1/cgroup" ] && command grep -Eq '(docker|kubepods|lxc|podman|containerd|libpod)' "/proc/1/cgroup" 2> "/dev/null"; then
				return 0
			fi
			if command -v systemd-detect-virt > "/dev/null" 2>&1 && command systemd-detect-virt -c > "/dev/null" 2>&1; then
				return 0
			fi
			;;
		illumos)
			if command -v zonename > "/dev/null" 2>&1 && [ "$(command zonename 2> "/dev/null" || echo global)" != "global" ]; then
				return 0
			fi
			;;
	esac
	return 1
}

_is_vm() {
	local _os="$(_detect_os)"
	local _dmi="" _f="" _v=""
	case "${_os}" in
		freebsd)
			case "$(command sysctl -n kern.vm_guest 2> "/dev/null" || echo none)" in
				""|none) return 1 ;;
				*) return 0 ;;
			esac
			;;
		macos)
			[ "$(command sysctl -n kern.hv_vmm_present 2> "/dev/null" || echo 0)" = "1" ] && return 0
			return 1
			;;
		linux)
			if command -v systemd-detect-virt > "/dev/null" 2>&1 && command systemd-detect-virt -v > "/dev/null" 2>&1; then
				return 0
			fi
			for _f in /sys/class/dmi/id/product_name /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/bios_vendor; do
				[ -r "${_f}" ] || continue
				read -r _v < "${_f}" 2> "/dev/null" || _v=""
				_dmi="${_dmi} ${_v}"
			done
			case "${_dmi}" in
				*BHYVE*|*bhyve*|*QEMU*|*KVM*|*VirtualBox*|*VMware*|*Hyper-V*|*"Virtual Machine"*|*OpenBSD*|*VMM*|*Xen*|*Bochs*|*Parallels*)
					return 0
					;;
			esac
			if [ -r "/proc/cpuinfo" ] && command grep -qw "hypervisor" "/proc/cpuinfo" 2> "/dev/null"; then
				return 0
			fi
			;;
		openbsd)
			_dmi="$(command sysctl -n hw.vendor hw.product 2> "/dev/null" || true)"
			case "${_dmi}" in
				*QEMU*|*BHYVE*|*bhyve*|*KVM*|*VMware*|*VirtualBox*|*Hyper-V*|*OpenBSD*|*VMM*|*Xen*|*Bochs*) return 0 ;;
			esac
			;;
		netbsd)
			_dmi="$(command sysctl -n machdep.hypervisor machdep.dmi.system-vendor machdep.dmi.system-product 2> "/dev/null" || true)"
			case "${_dmi}" in
				*QEMU*|*BHYVE*|*bhyve*|*KVM*|*NVMM*|*VMware*|*VirtualBox*|*Hyper-V*|*Xen*|*Bochs*) return 0 ;;
			esac
			;;
		windows)
			_v="$(command tr -cd '[:print:]' < "/proc/registry/HKEY_LOCAL_MACHINE/HARDWARE/DESCRIPTION/System/BIOS/SystemProductName" 2> "/dev/null" || true)"
			_dmi="${_dmi} ${_v}"
			_v="$(command tr -cd '[:print:]' < "/proc/registry/HKEY_LOCAL_MACHINE/HARDWARE/DESCRIPTION/System/BIOS/SystemManufacturer" 2> "/dev/null" || true)"
			_dmi="${_dmi} ${_v}"
			case "${_dmi}" in
				*QEMU*|*BHYVE*|*bhyve*|*KVM*|*VMware*|*VirtualBox*|*"Virtual Machine"*|*Xen*|*Bochs*) return 0 ;;
			esac
			;;
	esac
	return 1
}

_detect_virt_env() {
	if [ -n "${SHELL_VIRT_ENV_OVERRIDE:-}" ]; then
		echo "${SHELL_VIRT_ENV_OVERRIDE}"
		return 0
	fi
	[ -n "${_DETECTED_VIRT_ENV+x}" ] && echo "${_DETECTED_VIRT_ENV}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/virt_env" ]; then
		_DETECTED_VIRT_ENV="$(_cache_read "virt_env")"
		echo "${_DETECTED_VIRT_ENV}"
		return 0
	fi
	if _is_wsl; then
		_DETECTED_VIRT_ENV="wsl"
	elif _is_container; then
		_DETECTED_VIRT_ENV="container"
	elif _is_vm; then
		_DETECTED_VIRT_ENV="vm"
	else
		_DETECTED_VIRT_ENV="bare-metal"
	fi
	_cache_write "virt_env" "${_DETECTED_VIRT_ENV}"
	echo "${_DETECTED_VIRT_ENV}"
}

_is_bare_metal() {
	[ "$(_detect_virt_env)" = "bare-metal" ]
}

### --------------------------------
### DETECT SSH / REMOTE SESSION
### --------------------------------
_is_ssh() {
	[ -n "${SSH_CLIENT:-}" ] || [ -n "${SSH_TTY:-}" ] || [ -n "${SSH_CONNECTION:-}" ]
}

### --------------------------------
### DETECT SHELL
### --------------------------------
_detect_shell() {
	[ -n "${_DETECTED_SHELL:-}" ] && echo "${_DETECTED_SHELL}" && return 0

	local _name=""
	local _pid="$$"
	local _os="$(_detect_os)"

	if [ -r "/proc/${_pid}/comm" ]; then
		read -r _name < "/proc/${_pid}/comm" 2> "/dev/null"
		_name="${_name#-}"
	fi

	if [ -z "${_name}" ]; then
		if [ -n "${ZSH_VERSION:-}" ]; then _name="zsh"
		elif [ -n "${BASH_VERSION:-}" ]; then _name="bash"
		elif [ -n "${KSH_VERSION:-}" ]; then _name="ksh"
		elif [ -n "${FISH_VERSION:-}" ]; then _name="fish"
		elif [ -n "${NU_VERSION:-}" ]; then _name="nu"
		elif [ -n "${YASH_VERSION:-}" ]; then _name="yash"
		elif [ -n "${NETBSD_SHELL:-}" ]; then _name="sh"
		fi
	fi

	if [ -z "${_name}" ]; then
		local _invoked_name="${0##*/}"
		_invoked_name="${_invoked_name#-}"
		case "${_invoked_name}" in
			*zsh*)                       _name="zsh" ;;
			*bash*)                      _name="bash" ;;
			*dash*)                      _name="dash" ;;
			*busybox*|*ash*|*hush*)      _name="busybox" ;;
			*ksh*|*mksh*|*pdksh*|*oksh*) _name="ksh" ;;
			*fish*)                      _name="fish" ;;
			*tcsh*)                      _name="tcsh" ;;
			*csh*)                       _name="csh" ;;
			*yash*)                      _name="yash" ;;
			*nu*)                        _name="nu" ;;
			*sh*)                        _name="sh" ;;
		esac
	fi

	if [ -z "${_name}" ]; then
		if [ "${_os}" = "windows" ]; then
			_name="$(command ps 2> "/dev/null" | command awk -v pid="${_pid}" '$1 == pid { cmd=$NF; sub(/.*\//, "", cmd); sub(/.*\\/, "", cmd); sub(/^-/, "", cmd); sub(/\.exe$/, "", cmd); print cmd; exit }')"
		else
			_name="$(command ps -p "${_pid}" -o comm= 2> "/dev/null" | command sed 's/^-//')"
			[ -z "${_name}" ] && _name="$(command ps -o pid,comm 2> "/dev/null" | command awk -v pid="${_pid}" '$1 == pid { cmd=$2; sub(/.*\//, "", cmd); sub(/^-/, "", cmd); sub(/\.exe$/, "", cmd); print cmd; exit }')"
		fi
	fi

	if [ "${_name}" = "sudo" ] || [ "${_name}" = "doas" ] || [ "${_name}" = "su" ]; then
		local _parent_pid="$(command ps -p "${_pid}" -o ppid= 2> "/dev/null" | command tr -d ' ')"
		if [ -z "${_parent_pid}" ]; then
			_parent_pid="$(command ps -o pid,ppid 2> "/dev/null" | command awk -v pid="${_pid}" '$1 == pid {print $2}')"
		fi
		if [ -n "${_parent_pid}" ] && [ -r "/proc/${_parent_pid}/comm" ]; then
			read -r _name < "/proc/${_parent_pid}/comm" 2> "/dev/null"
			_name="${_name#-}"
		fi
		[ -z "${_name}" ] && _name="$(command ps -p "${_parent_pid}" -o comm= 2> "/dev/null" | command sed 's/^-//')"
	fi

	if [ -z "${_name}" ]; then
		_name="${SHELL:-sh}"
		_name="${_name##*/}"
	fi

	case "${_name}" in
		zsh*|*zsh)         _DETECTED_SHELL="zsh" ;;
		bash*|*bash)       _DETECTED_SHELL="bash" ;;
		dash*|*dash)       _DETECTED_SHELL="dash" ;;
		busybox*|*busybox) _DETECTED_SHELL="busybox" ;;
		ksh*|*ksh)         _DETECTED_SHELL="ksh" ;;
		fish*|*fish)       _DETECTED_SHELL="fish" ;;
		sh*|*sh)           _DETECTED_SHELL="sh" ;;
		ash*|*ash)         _DETECTED_SHELL="ash" ;;
		tcsh*|*tcsh)       _DETECTED_SHELL="tcsh" ;;
		csh*|*csh)         _DETECTED_SHELL="csh" ;;
		yash*|*yash)       _DETECTED_SHELL="yash" ;;
		nu*|*nu)           _DETECTED_SHELL="nu" ;;
		*)                 _DETECTED_SHELL="${_name:-sh}" ;;
	esac

	_DETECTED_SHELL="${_DETECTED_SHELL##*/}"
	echo "${_DETECTED_SHELL}"
}

### --------------------------------
### DETECT ENABLED SHELL
### --------------------------------
_detect_enabled_shell() {
	local _target="${1:-path}"
	local _shell_binary=""
	local _chsh_shell=""
	local _user="${USER:-${USERNAME:-$(id -un 2> "/dev/null" || true)}}"

	if [ -n "${_user}" ] && command -v getent > "/dev/null" 2>&1; then
		_chsh_shell="$(getent passwd "${_user}" 2> "/dev/null" | cut -d: -f7)"
	fi
	[ -z "${_chsh_shell}" ] && [ -n "${SHELL:-}" ] && _chsh_shell="${SHELL}"

	if [ -n "${_chsh_shell}" ] && [ -x "${_chsh_shell}" ]; then
		case "${_chsh_shell##*/}" in
			dash|fish|csh|tcsh|nu|nologin|false) ;;
			sh)
				case "$(_detect_os 2> "/dev/null" || uname -s 2> "/dev/null" || true)" in
					freebsd|FreeBSD) _shell_binary="${_chsh_shell}" ;;
				esac
				;;
			zsh|bash|ksh) _shell_binary="${_chsh_shell}" ;;
		esac
	fi

	[ -z "${_shell_binary}" ] && _shell_binary="$(command -v zsh 2> "/dev/null" || true)"
	[ -z "${_shell_binary}" ] && _shell_binary="$(command -v bash 2> "/dev/null" || true)"
	[ -z "${_shell_binary}" ] && _shell_binary="$(command -v ksh 2> "/dev/null" || true)"
	if [ -z "${_shell_binary}" ]; then
		local _sh_bin="$(command -v sh 2> "/dev/null" || true)"
		if [ -n "${_sh_bin}" ]; then
			local _real_sh="${_sh_bin}"
			[ -L "${_sh_bin}" ] && _real_sh="$(readlink -f "${_sh_bin}" 2> "/dev/null" || echo "${_sh_bin}")"
			case "${_real_sh##*/}" in
				dash) ;;
				*)    _shell_binary="${_sh_bin}" ;;
			esac
		fi
	fi
	[ -z "${_shell_binary}" ] && _shell_binary="${SHELL:-$(command -v sh 2> "/dev/null" || echo sh)}"

	case "${_target}" in
		--name|-n|name) echo "${_shell_binary##*/}" ;;
		*)              echo "${_shell_binary}" ;;
	esac
}

### --------------------------------
### DETECT DISTRO
### --------------------------------
_detect_distro() {
	[ -n "${_DETECTED_DISTRO+x}" ] && echo "${_DETECTED_DISTRO}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/distro" ]; then
		_DETECTED_DISTRO="$(_cache_read "distro")"
		echo "${_DETECTED_DISTRO}"
		return 0
	fi

	if [ -f "/etc/os-release" ]; then
		local _os_id="$(. /etc/os-release && echo "${ID:-}")"
		if [ "${_os_id}" = "ubuntu" ]; then
			case "$(. /etc/os-release && echo "${NAME:-} ${PRETTY_NAME:-}")" in
				*[Kk]ubuntu*) _os_id="kubuntu" ;;
				*[Xx]ubuntu*) _os_id="xubuntu" ;;
				*[Ll]ubuntu*) _os_id="lubuntu" ;;
			esac
		fi
		_DETECTED_DISTRO="${_os_id:-unknown}"
	elif [ -f "/etc/arch-release" ]; then _DETECTED_DISTRO="arch"
	elif [ -f "/etc/devuan_version" ]; then _DETECTED_DISTRO="devuan"
	elif [ -f "/etc/oracle-release" ]; then _DETECTED_DISTRO="ol"
	elif [ -f "/etc/debian_version" ]; then _DETECTED_DISTRO="debian"
	elif [ -f "/etc/ghostbsd-version" ] || [ -f "/usr/local/etc/ghostbsd-version" ]; then _DETECTED_DISTRO="ghostbsd"
	elif [ -f "/etc/nomadbsd-version" ]; then _DETECTED_DISTRO="nomadbsd"
	elif [ -f "/etc/release" ]; then
		case "$(command cat /etc/release 2> "/dev/null")" in
			*OmniOS*)      _DETECTED_DISTRO="omnios" ;;
			*SmartOS*)     _DETECTED_DISTRO="smartos" ;;
			*OpenIndiana*) _DETECTED_DISTRO="openindiana" ;;
			*)             _DETECTED_DISTRO="illumos" ;;
		esac
	else
		case "$(uname -s)" in
			OpenBSD*)                      _DETECTED_DISTRO="openbsd" ;;
			NetBSD*)                       _DETECTED_DISTRO="netbsd" ;;
			FreeBSD*)                      _DETECTED_DISTRO="freebsd" ;;
			SunOS*)                        _DETECTED_DISTRO="illumos" ;;
			Darwin*)                       _DETECTED_DISTRO="macos" ;;
			MINGW*|CYGWIN*|MSYS*|Windows*) _DETECTED_DISTRO="windows" ;;
			*)                             _DETECTED_DISTRO="unknown" ;;
		esac
	fi
	_cache_write "distro" "${_DETECTED_DISTRO}"
	echo "${_DETECTED_DISTRO}"
}

### --------------------------------
### DETECT DISTRO FAMILY
### --------------------------------
_detect_distro_family() {
	[ -n "${_DETECTED_DISTRO_FAMILY+x}" ] && echo "${_DETECTED_DISTRO_FAMILY}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/distro_family" ]; then
		_DETECTED_DISTRO_FAMILY="$(_cache_read "distro_family")"
		echo "${_DETECTED_DISTRO_FAMILY}"
		return 0
	fi

	local _distro_id="$(_detect_distro)"
	local _distro_like=""
	[ -f "/etc/os-release" ] && _distro_like="$(. /etc/os-release && echo "${ID_LIKE:-}")"

	case "${_distro_id}" in
		arch|manjaro|endeavouros|garuda|cachyos|artix)          _DETECTED_DISTRO_FAMILY="arch" ;;
		debian|devuan|ubuntu|kubuntu|xubuntu|lubuntu|linuxmint|pop|raspbian|kali|parrot|tails|mx|zorin|elementary|neon) _DETECTED_DISTRO_FAMILY="debian" ;;
		fedora|rhel|centos|rocky|alma*|nobara|ol|amzn|azurelinux|mariner|qubes) _DETECTED_DISTRO_FAMILY="fedora" ;;
		opensuse*|sles)                       _DETECTED_DISTRO_FAMILY="suse" ;;
		void)                                 _DETECTED_DISTRO_FAMILY="void" ;;
		alpine)                               _DETECTED_DISTRO_FAMILY="alpine" ;;
		gentoo|funtoo|calculate)              _DETECTED_DISTRO_FAMILY="gentoo" ;;
		nixos)                                _DETECTED_DISTRO_FAMILY="nixos" ;;
		solus)                                _DETECTED_DISTRO_FAMILY="solus" ;;
		slackware)                            _DETECTED_DISTRO_FAMILY="slackware" ;;
		guix)                                 _DETECTED_DISTRO_FAMILY="guix" ;;
		openwrt)                                           _DETECTED_DISTRO_FAMILY="embedded" ;;
		freebsd|ghostbsd|nomadbsd|openbsd|netbsd)          _DETECTED_DISTRO_FAMILY="bsd" ;;
		omnios|smartos|openindiana|illumos)                _DETECTED_DISTRO_FAMILY="illumos" ;;
		macos)                                             _DETECTED_DISTRO_FAMILY="darwin" ;;
		windows)                                           _DETECTED_DISTRO_FAMILY="windows" ;;
		*)
			case "${_distro_like}" in
				*arch*)            _DETECTED_DISTRO_FAMILY="arch" ;;
				*debian*|*ubuntu*) _DETECTED_DISTRO_FAMILY="debian" ;;
				*fedora*|*rhel*)   _DETECTED_DISTRO_FAMILY="fedora" ;;
				*suse*)            _DETECTED_DISTRO_FAMILY="suse" ;;
				*gentoo*)          _DETECTED_DISTRO_FAMILY="gentoo" ;;
				*)                 _DETECTED_DISTRO_FAMILY="unknown" ;;
			esac
			;;
	esac
	_cache_write "distro_family" "${_DETECTED_DISTRO_FAMILY}"
	echo "${_DETECTED_DISTRO_FAMILY}"
}

### --------------------------------
### DETECT DISTRO ICON
### --------------------------------
_detect_distro_icon() {
	[ -n "${_DETECTED_DISTRO_ICON+x}" ] && echo "${_DETECTED_DISTRO_ICON}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/distro_icon" ]; then
		_DETECTED_DISTRO_ICON="$(_cache_read "distro_icon")"
		echo "${_DETECTED_DISTRO_ICON}"
		return 0
	fi

	local _distro="$(_detect_distro)"
	case "${_distro}" in
		fedora)                             _DETECTED_DISTRO_ICON=" " ;;
		arch)                               _DETECTED_DISTRO_ICON=" " ;;
		manjaro)                            _DETECTED_DISTRO_ICON=" " ;;
		endeavouros)                        _DETECTED_DISTRO_ICON=" " ;;
		garuda)                             _DETECTED_DISTRO_ICON="󰛓 " ;;
		cachyos)                            _DETECTED_DISTRO_ICON=" " ;;
		artix)                              _DETECTED_DISTRO_ICON=" " ;;
		debian)                             _DETECTED_DISTRO_ICON=" " ;;
		devuan)                             _DETECTED_DISTRO_ICON=" " ;;
		ubuntu)                             _DETECTED_DISTRO_ICON=" " ;;
		kubuntu)                            _DETECTED_DISTRO_ICON=" " ;;
		xubuntu)                            _DETECTED_DISTRO_ICON=" " ;;
		lubuntu)                            _DETECTED_DISTRO_ICON=" " ;;
		linuxmint|mint)                     _DETECTED_DISTRO_ICON=" " ;;
		pop)                                _DETECTED_DISTRO_ICON=" " ;;
		kali)                               _DETECTED_DISTRO_ICON=" " ;;
		parrot)                             _DETECTED_DISTRO_ICON=" " ;;
		tails)                              _DETECTED_DISTRO_ICON=" " ;;
		mx)                                 _DETECTED_DISTRO_ICON=" " ;;
		zorin)                              _DETECTED_DISTRO_ICON=" " ;;
		elementary)                         _DETECTED_DISTRO_ICON=" " ;;
		neon)                               _DETECTED_DISTRO_ICON=" " ;;
		nobara)                             _DETECTED_DISTRO_ICON=" " ;;
		solus)                              _DETECTED_DISTRO_ICON=" " ;;
		slackware)                          _DETECTED_DISTRO_ICON=" " ;;
		raspbian)                           _DETECTED_DISTRO_ICON=" " ;;
		rocky)                              _DETECTED_DISTRO_ICON=" " ;;
		alma|almalinux)                     _DETECTED_DISTRO_ICON=" " ;;
		centos)                             _DETECTED_DISTRO_ICON=" " ;;
		rhel)                               _DETECTED_DISTRO_ICON=" " ;;
		ol|oracle)                          _DETECTED_DISTRO_ICON="󰌷 " ;;
		azurelinux|mariner)                 _DETECTED_DISTRO_ICON="󰠅 " ;;
		amzn|amazon)                        _DETECTED_DISTRO_ICON=" " ;;
		qubes)                              _DETECTED_DISTRO_ICON=" " ;;
		guix)                               _DETECTED_DISTRO_ICON=" " ;;
		openwrt)                            _DETECTED_DISTRO_ICON=" " ;;
		puppy)                              _DETECTED_DISTRO_ICON=" " ;;
		mageia)                             _DETECTED_DISTRO_ICON=" " ;;
		opensuse*|sles)                     _DETECTED_DISTRO_ICON=" " ;;
		void)                               _DETECTED_DISTRO_ICON=" " ;;
		alpine)                             _DETECTED_DISTRO_ICON=" " ;;
		gentoo)                             _DETECTED_DISTRO_ICON=" " ;;
		nixos)                              _DETECTED_DISTRO_ICON=" " ;;
		freebsd|ghostbsd|nomadbsd)          _DETECTED_DISTRO_ICON=" " ;;
		openbsd)                            _DETECTED_DISTRO_ICON=" " ;;
		netbsd)                             _DETECTED_DISTRO_ICON=" " ;;
		solaris|sunos)                      _DETECTED_DISTRO_ICON="󰖨 " ;;
		omnios|smartos|openindiana|illumos) _DETECTED_DISTRO_ICON=" " ;;
		macos)                              _DETECTED_DISTRO_ICON=" " ;;
		windows)                            _DETECTED_DISTRO_ICON="$(_detect_windows_icon)" ;;
		*)
			case "$(_detect_os)" in
				linux) _DETECTED_DISTRO_ICON=" " ;; freebsd) _DETECTED_DISTRO_ICON=" " ;;
				openbsd) _DETECTED_DISTRO_ICON=" " ;; netbsd) _DETECTED_DISTRO_ICON=" " ;;
				solaris|sunos) _DETECTED_DISTRO_ICON="󰖨 " ;; illumos) _DETECTED_DISTRO_ICON=" " ;;
				macos) _DETECTED_DISTRO_ICON=" " ;; windows) _DETECTED_DISTRO_ICON="$(_detect_windows_icon)" ;;
				*) _DETECTED_DISTRO_ICON=" " ;;
			esac
			;;
	esac
	_cache_write "distro_icon" "${_DETECTED_DISTRO_ICON}"
	echo "${_DETECTED_DISTRO_ICON}"
}

### --------------------------------
### DETECT PRIVILEGE ESCALATOR
### --------------------------------
_detect_privilege_escalator() {
	[ -n "${_DETECTED_ESCALATOR+x}" ] && echo "${_DETECTED_ESCALATOR}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/escalator" ]; then
		_DETECTED_ESCALATOR="$(_cache_read "escalator")"
		echo "${_DETECTED_ESCALATOR}"
		return 0
	fi

	if [ "$(id -u)" -eq 0 ]; then _DETECTED_ESCALATOR="root"
	elif command -v doas > "/dev/null" 2>&1; then _DETECTED_ESCALATOR="doas"
	elif command -v sudo > "/dev/null" 2>&1; then _DETECTED_ESCALATOR="sudo"
	else _DETECTED_ESCALATOR=""; fi
	_cache_write "escalator" "${_DETECTED_ESCALATOR}"
	echo "${_DETECTED_ESCALATOR}"
}

### --------------------------------
### DETECT RAW TTY
### --------------------------------
_has_raw_tty_ancestor() {
	ps -ax -o pid= -o ppid= -o tty= -o comm= 2> "/dev/null" | awk -v start_pid="$$" '
		$1 ~ /^[0-9]+$/ && $2 ~ /^[0-9]+$/ {
			p = $1 + 0
			pp = $2 + 0
			t = $3
			sub(/^[ \t]*[0-9]+[ \t]+[0-9]+[ \t]+[^ \t]+[ \t]*/, "", $0)
			sub(/[ \t]+$/, "", $0)
			parent[p] = pp
			tty[p] = t
			comm[p] = $0
		}
		END {
			start = start_pid + 0
			cur = start
			for (depth = 0; depth <= 16; depth++) {
				if (cur <= 1 || !(cur in parent)) {
					exit 1
				}
				if (cur != start) {
					name = comm[cur]
					sub(/^.*\//, "", name)
					sub(/^-+/, "", name)
					if (name ~ /^(Xorg|X|Xwayland|xinit|startx|sway|labwc|Hyprland|hyprland|river|niri|wayfire|dwl|hikari|weston|cage|kwin_wayland(_wrappe(r)?)?|kwin_x11|gnome-shell|plasmashell|xfce4-session|mate-session|cinnamon(-sessio(n)?)?|cosmic-comp|cosmic-session|startplasma-way(land)?|startplasma-x11|foot|footclient|konsole|xterm|alacritty|kitty|wezterm(-gui)?|ghostty|gnome-terminal(-serv(er)?)?|gnome-terminal-|tilix|terminator|urxvt[cd]?|rxvt|st|ptyxis|sshd(-session)?|mosh-server)$/ || name ~ /^sshd:/) {
						exit 1
					}
					tval = tty[cur]
					sub(/^\/dev\//, "", tval)
					if (tval ~ /^(ttyv[0-9a-f]+|tty[0-9]+|v[0-9]+|ttyS[0-9]+|ttyC[0-9]+|ttyE[0-9]+|ttyq[0-9]+|console|vt\/.+)$/) {
						exit 0
					}
				}
				cur = parent[cur]
			}
			exit 1
		}
	'
}

_is_raw_tty() {
	[ -n "${_IS_RAW_TTY_CACHED+x}" ] && return "${_IS_RAW_TTY_CACHED}"

	case "${FORCE_RAW_TTY:-}" in
		1|true|yes) _IS_RAW_TTY_CACHED=0; return 0 ;;
	esac

	local _raw_flag
	for _raw_flag in "${RAW_TTY:-}" "${LC_RAW_TTY:-}" "${UNIVERSAL_RAW_TTY:-}"; do
		case "${_raw_flag}" in
			0|false|no) _IS_RAW_TTY_CACHED=1; return 1 ;;
		esac
	done

	if [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${TERM_PROGRAM:-}" ] || [ -n "${KONSOLE_VERSION:-}" ] || [ -n "${WT_SESSION:-}" ]; then
		_IS_RAW_TTY_CACHED=1
		return 1
	fi

	case "${TERM:-}" in
		linux|cons25*|wvt25*) _IS_RAW_TTY_CACHED=0; return 0 ;;
	esac

	local _dev="${SSH_TTY:-${TTY:-}}"
	if [ -z "${_dev}" ]; then
		if [ -t 0 ]; then
			_dev="$(command tty 2> "/dev/null" || true)"
		elif [ -t 1 ]; then
			_dev="$(command tty <&1 2> "/dev/null" || true)"
		fi
	fi

	case "${_dev}" in
		/dev/tty[0-9]*|/dev/ttyv*|/dev/ttyS*|/dev/ttyC*|/dev/ttyE*|/dev/ttyq*|/dev/term/*|/dev/vt/*|/dev/console)
			_IS_RAW_TTY_CACHED=0
			return 0
			;;
		/dev/pts/*|/dev/ttyp*|/dev/ttys*|/dev/pty*)
			for _raw_flag in "${RAW_TTY:-}" "${LC_RAW_TTY:-}" "${UNIVERSAL_RAW_TTY:-}"; do
				case "${_raw_flag}" in
					1|true|yes) _IS_RAW_TTY_CACHED=0; return 0 ;;
				esac
			done
			if _has_raw_tty_ancestor; then
				_IS_RAW_TTY_CACHED=0
				return 0
			fi
			_IS_RAW_TTY_CACHED=1
			return 1
			;;
	esac

	for _raw_flag in "${RAW_TTY:-}" "${LC_RAW_TTY:-}" "${UNIVERSAL_RAW_TTY:-}"; do
		case "${_raw_flag}" in
			1|true|yes) _IS_RAW_TTY_CACHED=0; return 0 ;;
		esac
	done

	_IS_RAW_TTY_CACHED=1
	return 1
}

### --------------------------------
### DETECT KERNEL & DISTRO VERSION
### --------------------------------
_detect_kernel_release() {
	[ -n "${_DETECTED_KERNEL_RELEASE+x}" ] && echo "${_DETECTED_KERNEL_RELEASE}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/kernel_release" ]; then
		_DETECTED_KERNEL_RELEASE="$(_cache_read "kernel_release")"
		echo "${_DETECTED_KERNEL_RELEASE}"
		return 0
	fi
	[ -r "/proc/sys/kernel/osrelease" ] && read -r _DETECTED_KERNEL_RELEASE < "/proc/sys/kernel/osrelease" 2> "/dev/null"
	[ -z "${_DETECTED_KERNEL_RELEASE:-}" ] && _DETECTED_KERNEL_RELEASE="$(uname -r 2> "/dev/null" || echo "unknown")"
	_cache_write "kernel_release" "${_DETECTED_KERNEL_RELEASE}"
	echo "${_DETECTED_KERNEL_RELEASE}"
}

_detect_read_reg() {
	local _reg_path="/proc/registry/HKEY_LOCAL_MACHINE/SOFTWARE/Microsoft/Windows NT/CurrentVersion/${1}"
	[ -r "${_reg_path}" ] || return 1
	command tr -cd '[:print:]' < "${_reg_path}" 2> "/dev/null"
}

_detect_nt_version() {
	[ -n "${_DETECTED_NT_VERSION+x}" ] && echo "${_DETECTED_NT_VERSION}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/nt_version" ]; then
		_DETECTED_NT_VERSION="$(_cache_read "nt_version")"
		echo "${_DETECTED_NT_VERSION}"
		return 0
	fi
	if [ "$(_detect_os)" != "windows" ]; then
		_DETECTED_NT_VERSION=""
		echo ""
		return 0
	fi

	local _uname_s="$(uname -s 2> "/dev/null" || true)"
	local _nt_tail="" _majmin="" _build=""
	case "${_uname_s}" in
		*_NT-*)
			_nt_tail="${_uname_s#*_NT-}"
			case "${_nt_tail}" in
				*-*)
					_majmin="${_nt_tail%%-*}"
					_build="${_nt_tail#*-}"
					_build="${_build%%-*}"
					;;
				*)
					_majmin="${_nt_tail}"
					;;
			esac
			;;
	esac

	case "${_majmin}" in
		[0-9]*.[0-9]*) ;;
		*) _majmin="$(_detect_read_reg "CurrentVersion" || true)" ;;
	esac
	case "${_majmin}" in
		[0-9]*.[0-9]*) ;;
		*) _majmin="" ;;
	esac

	case "${_build}" in
		*[!0-9]*|"")
			_build="$(_detect_read_reg "CurrentBuildNumber" || _detect_read_reg "CurrentBuild" || true)"
			;;
	esac
	case "${_build}" in
		*[!0-9]*|"") _build="" ;;
	esac

	if [ -n "${_majmin}" ] && [ -n "${_build}" ]; then
		_DETECTED_NT_VERSION="NT ${_majmin}.${_build}"
	elif [ -n "${_majmin}" ]; then
		_DETECTED_NT_VERSION="NT ${_majmin}"
	else
		_DETECTED_NT_VERSION=""
	fi
	_cache_write "nt_version" "${_DETECTED_NT_VERSION}"
	echo "${_DETECTED_NT_VERSION}"
}

_detect_windows_subsystem() {
	if [ -n "${MSYSTEM:-}" ]; then
		echo "${MSYSTEM}"
		return 0
	fi
	local _uname_s="$(uname -s 2> "/dev/null" || true)"
	local _sub="${_uname_s%%_*}"
	[ "${_sub}" = "${_uname_s}" ] && _sub="${_uname_s%%-*}"
	case "${_sub}" in
		""|Windows*) echo "" ;;
		*)           echo "${_sub}" ;;
	esac
}

_detect_windows_icon() {
	local _nt_ver="$(_detect_nt_version 2> "/dev/null" || true)"
	local _nt_nums="${_nt_ver#NT }"
	local _nt_maj="${_nt_nums%%.*}"
	local _nt_rest="${_nt_nums#*.}"
	local _nt_bld=""
	case "${_nt_rest}" in
		*.*) _nt_bld="${_nt_rest#*.}" ;;
	esac
	case "${_nt_maj}" in
		*[!0-9]*|"") echo " "; return 0 ;;
	esac
	if [ "${_nt_maj}" -gt 10 ] 2> "/dev/null"; then
		echo " "
		return 0
	fi
	case "${_nt_bld}" in
		*[!0-9]*|"") echo " " ;;
		*)
			if [ "${_nt_bld}" -ge 22000 ] 2> "/dev/null"; then
				echo " "
			else
				echo " "
			fi
			;;
	esac
}

_detect_distro_version() {
	[ -n "${_DETECTED_DISTRO_VERSION+x}" ] && echo "${_DETECTED_DISTRO_VERSION}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/distro_version" ]; then
		_DETECTED_DISTRO_VERSION="$(_cache_read "distro_version")"
		echo "${_DETECTED_DISTRO_VERSION}"
		return 0
	fi

	local _os="$(_detect_os)"
	local _distro="$(_detect_distro)"
	local _os_id="" _ver_id="" _ver_full="" _build_id="" _img_ver=""
	if [ -r "/etc/os-release" ]; then
		local _k _v
		while IFS='=' read -r _k _v || [ -n "${_k}" ]; do
			case "${_k}" in
				\#*|"") continue ;;
			esac
			_v="${_v#\"}"
			_v="${_v%\"}"
			_v="${_v#\'}"
			_v="${_v%\'}"
			case "${_k}" in
				ID)            _os_id="${_v}" ;;
				VERSION_ID)    _ver_id="${_v}" ;;
				VERSION)       _ver_full="${_v}" ;;
				BUILD_ID)      _build_id="${_v}" ;;
				IMAGE_VERSION) _img_ver="${_v}" ;;
			esac
		done < "/etc/os-release"
	fi

	local _ver=""
	case "${_os}" in
		windows)
			local _nt_ver="$(_detect_nt_version 2> "/dev/null" || true)"
			local _nt_nums="${_nt_ver#NT }"
			local _nt_maj="${_nt_nums%%.*}"
			local _nt_rest="${_nt_nums#*.}"
			local _nt_bld=""
			case "${_nt_rest}" in
				*.*) _nt_bld="${_nt_rest#*.}" ;;
			esac
			local _win_dv="$(_detect_read_reg "DisplayVersion" || _detect_read_reg "ReleaseId" || true)"
			local _win_prod="$(_detect_read_reg "ProductName" || true)"
			local _win_ver=""
			case "${_win_prod}" in
				*"Windows Server "*)
					_win_ver="${_win_prod#*Windows Server }"
					_win_ver="Server ${_win_ver%% *}"
					;;
				*"Windows "*)
					local _prod_num="${_win_prod#*Windows }"
					_prod_num="${_prod_num%% *}"
					case "${_prod_num}" in
						[0-9]*) _win_ver="${_prod_num}" ;;
					esac
					;;
			esac
			case "${_nt_maj}" in
				10)
					case "${_nt_bld}" in
						*[!0-9]*|"") ;;
						*)
							if [ "${_nt_bld}" -ge 22000 ] 2> "/dev/null"; then
								case "${_win_ver}" in
									Server*|1[1-9]*|[2-9][0-9]*) ;;
									*) _win_ver="11" ;;
								esac
							elif [ -z "${_win_ver}" ] && [ "${_nt_bld}" -ge 10240 ] 2> "/dev/null"; then
								_win_ver="10"
							fi
							;;
					esac
					;;
			esac
			if [ -n "${_win_ver}" ]; then
				_ver="${_win_ver}${_win_dv:+ ${_win_dv}}"
			elif [ -n "${_nt_ver}" ]; then
				_ver="${_nt_ver}"
			else
				_ver="Windows"
			fi
			;;
		freebsd)
			case "${_distro}" in
				ghostbsd)
					if [ -r "/etc/ghostbsd-version" ]; then
						read -r _ver < "/etc/ghostbsd-version" 2> "/dev/null" || true
					elif [ -r "/usr/local/etc/ghostbsd-version" ]; then
						read -r _ver < "/usr/local/etc/ghostbsd-version" 2> "/dev/null" || true
					fi
					;;
				nomadbsd)
					[ -r "/etc/nomadbsd-version" ] && read -r _ver < "/etc/nomadbsd-version" 2> "/dev/null" || true
					;;
			esac
			if [ -z "${_ver}" ]; then
				if [ -n "${_ver_id}" ]; then
					_ver="${_ver_id}"
				elif command -v freebsd-version > "/dev/null" 2>&1; then
					_ver="$(freebsd-version -u 2> "/dev/null" || true)"
				fi
			fi
			[ -z "${_ver}" ] && _ver="$(uname -r 2> "/dev/null" || echo "FreeBSD")"
			_ver="${_ver%%[-+~_]*}"
			;;
		openbsd|netbsd)
			_ver="$(uname -r 2> "/dev/null" || echo "${_os}")"
			_ver="${_ver%%[-+~_]*}"
			;;
		macos)
			_ver="$(sw_vers -productVersion 2> "/dev/null" || uname -r 2> "/dev/null" || echo "macOS")"
			;;
		illumos)
			if [ -n "${_ver_id}" ]; then
				_ver="${_ver_id}"
			else
				local _uname_v="$(uname -v 2> "/dev/null" || true)"
				case "${_uname_v}" in
					omnios-r*)
						_ver="${_uname_v#omnios-}"
						_ver="${_ver%%-*}"
						;;
					joyent_*)
						_ver="${_uname_v#joyent_}"
						_ver="${_ver%%T*}"
						;;
					*)
						if [ -r "/etc/release" ]; then
							local _rel_line=""
							read -r _rel_line < "/etc/release" 2> "/dev/null" || true
							case "${_rel_line}" in
								*OpenIndiana*[0-9][0-9][0-9][0-9].[0-9][0-9]*)
									_ver="$(printf '%s\n' "${_rel_line}" | command sed -n 's/.*\([0-9][0-9][0-9][0-9]\.[0-9][0-9][^ ]*\).*/\1/p')"
									;;
							esac
						fi
						;;
				esac
				[ -z "${_ver}" ] && _ver="${_uname_v:-$(uname -r 2> "/dev/null" || echo "illumos")}"
			fi
			;;
		*)
			case "${_distro}" in
				debian|raspbian)
					if [ -r "/etc/debian_version" ]; then
						local _deb_ver=""
						read -r _deb_ver < "/etc/debian_version" 2> "/dev/null" || true
						_deb_ver="${_deb_ver%% *}"
						case "${_deb_ver}" in
							[0-9]*) _ver="${_deb_ver}" ;;
							*)      [ -z "${_ver_id}" ] && [ -n "${_deb_ver}" ] && _ver="${_deb_ver}" ;;
						esac
					fi
					;;
				alpine)
					if [ -r "/etc/alpine-release" ]; then
						read -r _ver < "/etc/alpine-release" 2> "/dev/null" || true
						_ver="${_ver%% *}"
					fi
					;;
				devuan)
					if [ -z "${_ver_id}" ] && [ -r "/etc/devuan_version" ]; then
						read -r _ver < "/etc/devuan_version" 2> "/dev/null" || true
						_ver="${_ver%% *}"
					fi
					;;
				rhel|centos|rocky|almalinux|alma|ol)
					case "${_ver_id}" in
						"") ;;
						*.*) _ver="${_ver_id}" ;;
						*[!0-9]*) ;;
						*)
							local _rf="" _rel_txt=""
							for _rf in "/etc/oracle-release" "/etc/centos-release" "/etc/redhat-release"; do
								if [ -r "${_rf}" ]; then
									read -r _rel_txt < "${_rf}" 2> "/dev/null" || true
									break
								fi
							done
							if [ -n "${_rel_txt}" ]; then
								_ver="$(printf '%s\n' "${_rel_txt}" | command sed -n "s/.* \([0-9][0-9]*\.[0-9][0-9.]*\).*/\1/p")"
								case "${_ver}" in
									"${_ver_id}."*) ;;
									*) _ver="" ;;
								esac
							fi
							;;
					esac
					;;
				slackware)
					if [ -z "${_ver_id}" ] && [ -r "/etc/slackware-version" ]; then
						local _sw_txt=""
						read -r _sw_txt < "/etc/slackware-version" 2> "/dev/null" || true
						_ver="${_sw_txt#Slackware }"
						_ver="${_ver%% *}"
					fi
					;;
			esac
			if [ -z "${_ver}" ] && [ -n "${_ver_id}" ]; then
				_ver="${_ver_id}"
				if [ -n "${_ver_full}" ]; then
					local _ver_tok="${_ver_full%% *}"
					case "${_ver_tok}" in
						"${_ver_id}."[0-9]*) _ver="${_ver_tok}" ;;
					esac
				fi
			fi
			[ -z "${_ver}" ] && _ver="${_build_id:-${_img_ver:-}}"
			if [ -z "${_ver}" ]; then
				case "${_distro}" in
					arch|artix|cachyos|endeavouros|garuda|void|gentoo|funtoo) _ver="rolling" ;;
				esac
			fi
			if [ -z "${_ver}" ]; then
				_ver="$(_detect_kernel_release 2> "/dev/null" || uname -r 2> "/dev/null" || uname -s 2> "/dev/null" || echo "UNIX")"
				_ver="${_ver%%[-+~_]*}"
			fi
			;;
	esac

	_DETECTED_DISTRO_VERSION="${_ver}"
	_cache_write "distro_version" "${_DETECTED_DISTRO_VERSION}"
	echo "${_DETECTED_DISTRO_VERSION}"
}

### --------------------------------
### DETECT MODERN CLI BINARIES
### --------------------------------
_detect_eza() {
	[ -n "${_DETECTED_EZA+x}" ] && echo "${_DETECTED_EZA}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/eza" ]; then
		_DETECTED_EZA="$(_cache_read "eza")"
		echo "${_DETECTED_EZA}"
		return 0
	fi
	if command -v eza > "/dev/null" 2>&1; then _DETECTED_EZA="eza"
	elif command -v exa > "/dev/null" 2>&1; then _DETECTED_EZA="exa"
	elif [ -x "${HOME}/.cargo/bin/eza" ]; then _DETECTED_EZA="${HOME}/.cargo/bin/eza"
	elif [ -x "${HOME}/.cargo/bin/exa" ]; then _DETECTED_EZA="${HOME}/.cargo/bin/exa"
	else _DETECTED_EZA=""; fi
	_cache_write "eza" "${_DETECTED_EZA}"
	echo "${_DETECTED_EZA}"
}

_detect_bat() {
	[ -n "${_DETECTED_BAT+x}" ] && echo "${_DETECTED_BAT}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/bat" ]; then
		_DETECTED_BAT="$(_cache_read "bat")"
		echo "${_DETECTED_BAT}"
		return 0
	fi
	if command -v bat > "/dev/null" 2>&1; then _DETECTED_BAT="bat"
	elif command -v batcat > "/dev/null" 2>&1; then _DETECTED_BAT="batcat"
	elif [ -x "${HOME}/.cargo/bin/bat" ]; then _DETECTED_BAT="${HOME}/.cargo/bin/bat"
	else _DETECTED_BAT=""; fi
	_cache_write "bat" "${_DETECTED_BAT}"
	echo "${_DETECTED_BAT}"
}

_detect_rg() {
	[ -n "${_DETECTED_RG+x}" ] && echo "${_DETECTED_RG}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/rg" ]; then
		_DETECTED_RG="$(_cache_read "rg")"
		echo "${_DETECTED_RG}"
		return 0
	fi
	if command -v rg > "/dev/null" 2>&1; then _DETECTED_RG="rg"
	elif command -v ripgrep > "/dev/null" 2>&1; then _DETECTED_RG="ripgrep"
	elif [ -x "${HOME}/.cargo/bin/rg" ]; then _DETECTED_RG="${HOME}/.cargo/bin/rg"
	else _DETECTED_RG=""; fi
	_cache_write "rg" "${_DETECTED_RG}"
	echo "${_DETECTED_RG}"
}

_detect_fd() {
	[ -n "${_DETECTED_FD+x}" ] && echo "${_DETECTED_FD}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/fd" ]; then
		_DETECTED_FD="$(_cache_read "fd")"
		echo "${_DETECTED_FD}"
		return 0
	fi
	if command -v fd > "/dev/null" 2>&1; then _DETECTED_FD="fd"
	elif command -v fdfind > "/dev/null" 2>&1; then _DETECTED_FD="fdfind"
	elif command -v fd-find > "/dev/null" 2>&1; then _DETECTED_FD="fd-find"
	elif [ -x "${HOME}/.cargo/bin/fd" ]; then _DETECTED_FD="${HOME}/.cargo/bin/fd"
	else _DETECTED_FD=""; fi
	_cache_write "fd" "${_DETECTED_FD}"
	echo "${_DETECTED_FD}"
}

_detect_dust() {
	[ -n "${_DETECTED_DUST+x}" ] && echo "${_DETECTED_DUST}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/dust" ]; then
		_DETECTED_DUST="$(_cache_read "dust")"
		echo "${_DETECTED_DUST}"
		return 0
	fi
	if command -v dust > "/dev/null" 2>&1; then _DETECTED_DUST="dust"
	elif [ -x "${HOME}/.cargo/bin/dust" ]; then _DETECTED_DUST="${HOME}/.cargo/bin/dust"
	else _DETECTED_DUST=""; fi
	_cache_write "dust" "${_DETECTED_DUST}"
	echo "${_DETECTED_DUST}"
}

_detect_procs() {
	[ -n "${_DETECTED_PROCS+x}" ] && echo "${_DETECTED_PROCS}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/procs" ]; then
		_DETECTED_PROCS="$(_cache_read "procs")"
		echo "${_DETECTED_PROCS}"
		return 0
	fi
	if command -v procs > "/dev/null" 2>&1; then _DETECTED_PROCS="procs"
	elif [ -x "${HOME}/.cargo/bin/procs" ]; then _DETECTED_PROCS="${HOME}/.cargo/bin/procs"
	else _DETECTED_PROCS=""; fi
	_cache_write "procs" "${_DETECTED_PROCS}"
	echo "${_DETECTED_PROCS}"
}

_detect_bottom() {
	[ -n "${_DETECTED_BOTTOM+x}" ] && echo "${_DETECTED_BOTTOM}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/bottom" ]; then
		_DETECTED_BOTTOM="$(_cache_read "bottom")"
		echo "${_DETECTED_BOTTOM}"
		return 0
	fi
	if command -v btm > "/dev/null" 2>&1; then _DETECTED_BOTTOM="btm"
	elif command -v bottom > "/dev/null" 2>&1; then _DETECTED_BOTTOM="bottom"
	elif [ -x "${HOME}/.cargo/bin/btm" ]; then _DETECTED_BOTTOM="${HOME}/.cargo/bin/btm"
	else _DETECTED_BOTTOM=""; fi
	_cache_write "bottom" "${_DETECTED_BOTTOM}"
	echo "${_DETECTED_BOTTOM}"
}

_detect_zoxide() {
	[ -n "${_DETECTED_ZOXIDE+x}" ] && echo "${_DETECTED_ZOXIDE}" && return 0
	if [ -f "${_SHELL_CACHE_DIR}/zoxide" ]; then
		_DETECTED_ZOXIDE="$(_cache_read "zoxide")"
		echo "${_DETECTED_ZOXIDE}"
		return 0
	fi
	if command -v zoxide > "/dev/null" 2>&1; then _DETECTED_ZOXIDE="zoxide"
	elif [ -x "${HOME}/.cargo/bin/zoxide" ]; then _DETECTED_ZOXIDE="${HOME}/.cargo/bin/zoxide"
	elif [ -x "/usr/local/bin/zoxide" ]; then _DETECTED_ZOXIDE="/usr/local/bin/zoxide"
	else _DETECTED_ZOXIDE=""; fi
	_cache_write "zoxide" "${_DETECTED_ZOXIDE}"
	echo "${_DETECTED_ZOXIDE}"
}
