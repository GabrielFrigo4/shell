### ================================
### FREEBSD COMPAT RUNTIME
### ================================

### --------------------------------
### COMPAT INTERNAL HELPERS
### --------------------------------
_compat_resolve_bin() {
	local _target="${1:-}"
	[ -z "${_target}" ] && return 1
	case "${_target}" in
		*/*)
			[ -x "${_target}" ] && printf '%s\n' "${_target}" && return 0
			return 1
			;;
	esac
	if command -v _resolve_bin > "/dev/null" 2>&1; then
		local _found=""
		_found="$(_resolve_bin "${_target}" 2> "/dev/null" || true)"
		if [ -n "${_found}" ] && [ -x "${_found}" ]; then
			printf '%s\n' "${_found}"
			return 0
		fi
	fi
	local _cand=""
	for _cand in \
		"/usr/local/bin/${_target}" \
		"${HOME}/.gemini/antigravity-cli/bin/${_target}" \
		"${HOME}/.local/bin/${_target}"; do
		if [ -x "${_cand}" ]; then
			printf '%s\n' "${_cand}"
			return 0
		fi
	done
	return 1
}

_compat_select_cpus() {
	if [ -n "${COMPAT_CPUS:-}" ]; then
		printf '%s\n' "${COMPAT_CPUS}"
		return 0
	fi
	[ -n "${ZSH_VERSION:-}" ] && setopt LOCAL_OPTIONS SH_WORD_SPLIT 2> "/dev/null" || true

	local _proc_name="${1:-agy}"
	local _pool=""
	_pool="$(sysctl -n kern.sched.topology_spec 2> "/dev/null" | awk '
		BEGIN { depth = 0; is_smt = 0; has_any_smt = 0; cpus = ""; ecores = "" }
		/<group level="2"/ {
			depth = 1; is_smt = 0; cpus = ""
			next
		}
		depth > 0 {
			if ($0 ~ /<group[[:space:]]/) depth++
			if (cpus == "" && $0 ~ /<cpu[^>]*>.*<\/cpu>/) {
				c = $0
				sub(/^.*<cpu[^>]*>/, "", c)
				sub(/<\/cpu>.*$/, "", c)
				gsub(/,/, " ", c)
				gsub(/[[:space:]]+/, " ", c)
				gsub(/^[[:space:]]+|[[:space:]]+$/, "", c)
				cpus = c
			}
			if ($0 ~ /name="SMT"/ || $0 ~ />SMT group</) {
				is_smt = 1
				has_any_smt = 1
			}
			if ($0 ~ /<\/group>/) {
				depth--
				if (depth == 0 && !is_smt && cpus != "") {
					ecores = (ecores == "" ? cpus : ecores " " cpus)
				}
			}
		}
		END {
			if (has_any_smt && ecores != "") print ecores
		}
	' 2> "/dev/null" || true)"

	if [ -z "${_pool}" ]; then
		local _ncpu="" _start=0 _idx=0
		_ncpu="$(sysctl -n hw.ncpu 2> "/dev/null" || echo 4)"
		case "${_ncpu}" in
			''|*[!0-9]*|0) _ncpu=4 ;;
		esac
		if [ "${_ncpu}" -ge 4 ]; then
			_start=$(( _ncpu / 2 ))
		fi
		_idx="${_start}"
		while [ "${_idx}" -lt "${_ncpu}" ]; do
			_pool="${_pool:+${_pool} }${_idx}"
			_idx=$(( _idx + 1 ))
		done
	fi

	set -- ${_pool}
	local _pool_count="$#"
	[ "${_pool_count}" -eq 0 ] && printf '%s\n' "0" && return 0

	local _cores_mode="${COMPAT_CORES:-2}"
	local _cpu_list="" _running=0 _offset=0 _pick=0 _pos=0 _val=""
	case "${_cores_mode}" in
		all|ecores)
			for _val in "$@"; do
				_cpu_list="${_cpu_list:+${_cpu_list},}${_val}"
			done
			printf '%s\n' "${_cpu_list}"
			return 0
			;;
		''|*[!0-9]*|0)
			_cores_mode=2
			;;
	esac

	[ "${_cores_mode}" -gt "${_pool_count}" ] && _cores_mode="${_pool_count}"
	_running="$(pgrep -x "${_proc_name}" 2> "/dev/null" | wc -l | tr -d ' ')"
	case "${_running}" in
		''|*[!0-9]*) _running=0 ;;
	esac

	_offset=$(( (_running * _cores_mode) % _pool_count ))
	_pick=0
	while [ "${_pick}" -lt "${_cores_mode}" ]; do
		_pos=$(( ((_offset + _pick) % _pool_count) + 1 ))
		eval "_val=\"\${${_pos}}\""
		_cpu_list="${_cpu_list:+${_cpu_list},}${_val}"
		_pick=$(( _pick + 1 ))
	done
	printf '%s\n' "${_cpu_list}"
}

### --------------------------------
### GENERIC LINUX COMPAT WRAPPER
### --------------------------------
linux-compat() {
	if [ "$#" -lt 1 ] || [ -z "${1:-}" ]; then
		if command -v _ui_err > "/dev/null" 2>&1; then
			_ui_err "Uso: linux-compat <binário> [argumentos...]"
		else
			printf '%s\n' "Uso: linux-compat <binário> [argumentos...]" >&2
		fi
		return 1
	fi

	local _target_arg="$1"
	[ "$#" -ge 1 ] && shift 1

	local _bin=""
	_bin="$(_compat_resolve_bin "${_target_arg}" || true)"
	if [ -z "${_bin}" ] || [ ! -x "${_bin}" ]; then
		if command -v _ui_err > "/dev/null" 2>&1; then
			_ui_err "Binário compat '${_target_arg}' não encontrado ou sem permissão de execução."
		else
			printf '%s\n' "Binário compat '${_target_arg}' não encontrado ou sem permissão de execução." >&2
		fi
		return 127
	fi

	local _compat_godebug="${COMPAT_GODEBUG:-netdns=go,http2client=0,asyncpreemptoff=1}"
	local _compat_gomaxprocs="${COMPAT_GOMAXPROCS:-2}"
	local _compat_gogc="${COMPAT_GOGC:-50}"
	local _compat_gomemlimit="${COMPAT_GOMEMLIMIT:-2GiB}"
	local _compat_nice="${COMPAT_NICE:-10}"
	local _compat_mem_limit="${COMPAT_MEM_LIMIT:-8g}"
	local _cpu_list=""
	_cpu_list="$(_compat_select_cpus "${_bin##*/}")"

	set -- "${_bin}" "$@"
	if command -v nice > "/dev/null" 2>&1; then
		set -- nice -n "${_compat_nice}" "$@"
	fi
	if [ -n "${_cpu_list}" ] && command -v cpuset > "/dev/null" 2>&1; then
		set -- cpuset -l "${_cpu_list}" "$@"
	fi
	set -- env \
		"GODEBUG=${_compat_godebug}" \
		"GOMAXPROCS=${_compat_gomaxprocs}" \
		"GOGC=${_compat_gogc}" \
		"GOMEMLIMIT=${_compat_gomemlimit}" \
		"$@"
	if [ -n "${_compat_mem_limit}" ] && command -v limits > "/dev/null" 2>&1; then
		set -- limits -m "${_compat_mem_limit}" "$@"
	fi

	command "$@"
	return $?
}

### --------------------------------
### ANTIGRAVITY LINUX COMPAT
### --------------------------------
agy-compat() {
	local _agy_bin=""
	_agy_bin="$(_compat_resolve_bin "agy" || true)"
	if [ -z "${_agy_bin}" ] || [ ! -x "${_agy_bin}" ]; then
		if command -v _ui_err > "/dev/null" 2>&1; then
			_ui_err "Binário compat 'agy' não encontrado ou sem permissão de execução."
		else
			printf '%s\n' "Binário compat 'agy' não encontrado ou sem permissão de execução." >&2
		fi
		return 127
	fi

	local _log_target="${COMPAT_LOG_FILE-/dev/null}"
	local _has_log_flag=0 _arg=""
	for _arg in "$@"; do
		case "${_arg}" in
			*--log-file*) _has_log_flag=1; break ;;
		esac
	done

	case "${1:-}" in
		-h|--help|-v|--version|help|changelog) _has_log_flag=1 ;;
	esac

	if [ "${_has_log_flag}" -eq 0 ] && [ -n "${_log_target}" ]; then
		set -- --log-file "${_log_target}" "$@"
	fi

	if [ -t 1 ] && command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty; then
		COLORTERM="" TERM="${TERM:-linux}" linux-compat "${_agy_bin}" "$@"
	else
		linux-compat "${_agy_bin}" "$@"
	fi
	return $?
}

### --------------------------------
### ALIASES
### --------------------------------
alias compat-run="linux-compat"
alias agy-cp="agy-compat"
