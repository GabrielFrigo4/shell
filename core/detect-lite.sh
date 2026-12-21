# ----------------------------------------------------------------
# Core: Warm-Cache Fast-Path & Lazy Detection Loader
# ----------------------------------------------------------------

: "${_SHELL_CACHE_DIR:=${XDG_RUNTIME_DIR:-/tmp}/.universal_shell_cache_${USER:-${USERNAME:-${LOGNAME:-${EUID:-${UID:-$(id -un 2> "/dev/null" || echo "user")}}}}}}"
_SHELL_CACHE_FILE="${_SHELL_CACHE_DIR}/cache.env"
_SHELL_CACHE_SCHEMA="7"

[ -f "${_SHELL_CACHE_FILE}" ] && . "${_SHELL_CACHE_FILE}" 2> "/dev/null"
_SHELL_CACHE_LOADED=1

if [ -z "${_DETECTED_SHELL:-}" ]; then
	if [ -n "${ZSH_VERSION:-}" ]; then _DETECTED_SHELL="zsh"
	elif [ -n "${BASH_VERSION:-}" ]; then _DETECTED_SHELL="bash"
	elif [ -n "${KSH_VERSION:-}" ]; then _DETECTED_SHELL="ksh"
	elif [ -n "${FISH_VERSION:-}" ]; then _DETECTED_SHELL="fish"
	elif [ -n "${NU_VERSION:-}" ]; then _DETECTED_SHELL="nu"
	fi
fi

if [ "${_DETECTED_CACHE_SCHEMA:-}" != "${_SHELL_CACHE_SCHEMA}" ] || [ -z "${_DETECTED_OS:-}" ]; then
	if [ -f "${_SHELL_ROOT:-${SHELL_REPO_DIR:-/usr/local/share/shell}}/core/detect.sh" ]; then
		. "${_SHELL_ROOT:-${SHELL_REPO_DIR:-/usr/local/share/shell}}/core/detect.sh"
	fi
else
	_SHELL_CORE_DETECT_LOADED=""

	_shell_load_core_detect() {
		[ -n "${_SHELL_CORE_DETECT_LOADED:-}" ] && return 0
		_scd_file="${SHELL_REPO_DIR:-${_SHELL_ROOT:-/usr/local/share/shell}}/core/detect.sh"
		if [ -f "${_scd_file}" ]; then
			. "${_scd_file}"
			_SHELL_CORE_DETECT_LOADED=1
			unset _scd_file
			return 0
		fi
		unset _scd_file
		return 1
	}

	_is_wsl() {
		[ -n "${WSL_DISTRO_NAME:-}" ] || [ -n "${WSL_INTEROP:-}" ] && return 0
		if [ -r "/proc/version" ]; then
			local _proc_version=""
			read -r _proc_version < "/proc/version" 2> "/dev/null" || true
			case "${_proc_version}" in
				*[Mm]icrosoft*|*WSL*) return 0 ;;
			esac
		fi
		return 1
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
			linux|cons25*|wvt25*|wsvt*|vt[0-9]*) _IS_RAW_TTY_CACHED=0; return 0 ;;
		esac
		if [ -z "${SSH_TTY:-${TTY:-}}" ] && [ ! -t 0 ] && [ ! -t 1 ]; then
			for _raw_flag in "${RAW_TTY:-}" "${LC_RAW_TTY:-}" "${UNIVERSAL_RAW_TTY:-}"; do
				case "${_raw_flag}" in
					1|true|yes) _IS_RAW_TTY_CACHED=0; return 0 ;;
				esac
			done
			_IS_RAW_TTY_CACHED=1
			return 1
		fi
		_shell_load_core_detect && _is_raw_tty
	}

	_env_build_scan_path() {
		if [ -n "${_SHELL_SCAN_PATH_BUILT:-}" ] && [ "${_SHELL_SCAN_PATH_RAW:-}" = "${PATH:-}" ]; then
			return 0
		fi
		if [ -z "${WSL_DISTRO_NAME:-}" ] && [ -z "${WSL_INTEROP:-}" ] && [ ! -e "/proc/sys/fs/binfmt_misc/WSLInterop" ] && [ -z "${MSYSTEM:-}" ]; then
			_SHELL_SCAN_PATH="${PATH:-}"
			_SHELL_SCAN_PATH_RAW="${PATH:-}"
			_SHELL_SCAN_PATH_BUILT=1
			return 0
		fi
		_ebsp_out=""
		_ebsp_rest="${PATH:-}:"
		while [ -n "${_ebsp_rest}" ]; do
			_ebsp_dir="${_ebsp_rest%%:*}"
			_ebsp_rest="${_ebsp_rest#*:}"
			case "${_ebsp_dir}" in
				""|/mnt/[a-z]|/mnt/[a-z]/*|/c/Windows*|/c/Program*) continue ;;
			esac
			_ebsp_out="${_ebsp_out:+${_ebsp_out}:}${_ebsp_dir}"
		done
		_SHELL_SCAN_PATH="${_ebsp_out:-/usr/local/bin:/usr/bin:/bin}"
		_SHELL_SCAN_PATH_RAW="${PATH:-}"
		_SHELL_SCAN_PATH_BUILT=1
		unset _ebsp_out _ebsp_rest _ebsp_dir
		return 0
	}

	_detect_cmd_cached() {
		if eval '[ -n "${'"${3}"'+x}" ]'; then
			eval "${2}=\"\${${3}}\""
			return 0
		fi
		_shell_load_core_detect && _detect_cmd_cached "$@"
	}

	_cache_read()                { _shell_load_core_detect && _cache_read "$@"; }
	_cache_write()               { _shell_load_core_detect && _cache_write "$@"; }
	_cache_clean()               { _shell_load_core_detect && _cache_clean "$@"; }
	_detect_os()                 { _shell_load_core_detect && _detect_os "$@"; }
	_is_container()              { _shell_load_core_detect && _is_container "$@"; }
	_is_vm()                     { _shell_load_core_detect && _is_vm "$@"; }
	_detect_virt_env()           { _shell_load_core_detect && _detect_virt_env "$@"; }
	_is_bare_metal()             { _shell_load_core_detect && _is_bare_metal "$@"; }
	_is_ssh()                    { _shell_load_core_detect && _is_ssh "$@"; }
	_detect_shell()              { _shell_load_core_detect && _detect_shell "$@"; }
	_detect_enabled_shell()      { _shell_load_core_detect && _detect_enabled_shell "$@"; }
	_detect_distro()             { _shell_load_core_detect && _detect_distro "$@"; }
	_detect_distro_family()      { _shell_load_core_detect && _detect_distro_family "$@"; }
	_detect_distro_icon()        { _shell_load_core_detect && _detect_distro_icon "$@"; }
	_detect_privilege_escalator(){ _shell_load_core_detect && _detect_privilege_escalator "$@"; }
	_has_raw_tty_ancestor()      { _shell_load_core_detect && _has_raw_tty_ancestor "$@"; }
	_detect_kernel_release()     { _shell_load_core_detect && _detect_kernel_release "$@"; }
	_detect_read_reg()           { _shell_load_core_detect && _detect_read_reg "$@"; }
	_detect_nt_version()         { _shell_load_core_detect && _detect_nt_version "$@"; }
	_detect_windows_subsystem()  { _shell_load_core_detect && _detect_windows_subsystem "$@"; }
	_detect_windows_icon()       { _shell_load_core_detect && _detect_windows_icon "$@"; }
	_detect_distro_version()     { _shell_load_core_detect && _detect_distro_version "$@"; }
	_detect_cmd_into()           { _shell_load_core_detect && _detect_cmd_into "$@"; }
	_detect_eza()                { _shell_load_core_detect && _detect_eza "$@"; }
	_detect_bat()                { _shell_load_core_detect && _detect_bat "$@"; }
	_detect_rg()                 { _shell_load_core_detect && _detect_rg "$@"; }
	_detect_fd()                 { _shell_load_core_detect && _detect_fd "$@"; }
	_detect_dust()               { _shell_load_core_detect && _detect_dust "$@"; }
	_detect_procs()              { _shell_load_core_detect && _detect_procs "$@"; }
	_detect_bottom()             { _shell_load_core_detect && _detect_bottom "$@"; }
	_detect_zoxide()             { _shell_load_core_detect && _detect_zoxide "$@"; }
fi
