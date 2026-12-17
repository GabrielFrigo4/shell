# ----------------------------------------------------------------
# Library: GNU Emacs Daemon & Client Management
# ----------------------------------------------------------------

### --------------------------------
### STANDALONE GUARDS & HELPERS
### --------------------------------
if [ -n "${XDG_RUNTIME_DIR+x}" ] && [ -z "${XDG_RUNTIME_DIR}" ]; then
	unset XDG_RUNTIME_DIR
fi
export EMACS_SOCKET_NAME="${EMACS_SOCKET_NAME:-${HOME}/.emacs.d/var/server/auth/server}"

_dske_has_bin() {
	if command -v _has_bin > "/dev/null" 2>&1; then
		_has_bin "$1"
		return "$?"
	fi
	_dske_hb_t="${1:-}"
	if [ -z "${_dske_hb_t}" ]; then
		unset _dske_hb_t
		return 1
	fi
	case "${_dske_hb_t}" in
		*/*)
			if [ -f "${_dske_hb_t}" ] && [ -x "${_dske_hb_t}" ]; then
				unset _dske_hb_t
				return 0
			fi
			unset _dske_hb_t
			return 1
			;;
	esac
	if [ -z "${PATH:-}" ]; then
		unset _dske_hb_t
		return 1
	fi
	_dske_hb_rem="${PATH}:"
	while [ -n "${_dske_hb_rem}" ]; do
		_dske_hb_dir="${_dske_hb_rem%%:*}"
		_dske_hb_rem="${_dske_hb_rem#*:}"
		[ -n "${_dske_hb_dir}" ] || _dske_hb_dir="."
		if [ -f "${_dske_hb_dir}/${_dske_hb_t}" ] && [ -x "${_dske_hb_dir}/${_dske_hb_t}" ]; then
			unset _dske_hb_t _dske_hb_rem _dske_hb_dir
			return 0
		fi
	done
	unset _dske_hb_t _dske_hb_rem _dske_hb_dir
	return 1
}

_dske_warn() {
	if command -v _ui_warn > "/dev/null" 2>&1; then
		_ui_warn "$@"
	else
		printf 'WARN: %s\n' "$*" >&2
	fi
}

_dske_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$@"
	else
		printf 'ERRO: %s\n' "$*" >&2
	fi
}

_dske_restore_cursor() {
	if command -v _restore_tty_cursor > "/dev/null" 2>&1; then
		_restore_tty_cursor || true
	fi
}

_dske_uid() {
	if [ -n "${EUID:-}" ]; then
		printf '%s\n' "${EUID}"
	else
		command id -u 2> "/dev/null" || printf '1000\n'
	fi
}

_dske_default_sockets() {
	_dske_ds_uid="$(_dske_uid)"
	_dske_ds_tmp="${TMPDIR:-/tmp}"
	_dske_ds_tmp="${_dske_ds_tmp%/}"
	[ -n "${_dske_ds_tmp}" ] || _dske_ds_tmp="/tmp"
	_dske_ds_std="$(_emacs_std_socket_dir)/server"
	_dske_ds_auth="${HOME%/}/.emacs.d/var/server/auth/server"
	_dske_ds_var="${HOME%/}/.emacs.d/var/server/server"
	_dske_ds_tsock="${_dske_ds_tmp}/emacs${_dske_ds_uid}/server"
	_dske_ds_fsock="/tmp/emacs${_dske_ds_uid}/server"
	_dske_ds_nl='
'
	_dske_ds_seen="${_dske_ds_nl}"
	for _dske_ds_c in "${_dske_ds_std}" "${_dske_ds_auth}" "${_dske_ds_var}" "${_dske_ds_tsock}" "${_dske_ds_fsock}"; do
		case "${_dske_ds_seen}" in
			*"${_dske_ds_nl}${_dske_ds_c}${_dske_ds_nl}"*) ;;
			*)
				printf '%s\n' "${_dske_ds_c}"
				_dske_ds_seen="${_dske_ds_seen}${_dske_ds_c}${_dske_ds_nl}"
				;;
		esac
	done
	unset _dske_ds_uid _dske_ds_tmp _dske_ds_std _dske_ds_auth _dske_ds_var _dske_ds_tsock _dske_ds_fsock _dske_ds_nl _dske_ds_seen _dske_ds_c
}

_dske_replace_char_into() {
	_dske_rc_in="$1"
	_dske_rc_ch="$2"
	_dske_rc_rep="$3"
	_dske_rc_out=""
	while [ -n "${_dske_rc_in}" ]; do
		case "${_dske_rc_in}" in
			*"${_dske_rc_ch}"*)
				_dske_rc_head="${_dske_rc_in%%"${_dske_rc_ch}"*}"
				_dske_rc_in="${_dske_rc_in#*"${_dske_rc_ch}"}"
				_dske_rc_out="${_dske_rc_out}${_dske_rc_head}${_dske_rc_rep}"
				;;
			*)
				_dske_rc_out="${_dske_rc_out}${_dske_rc_in}"
				_dske_rc_in=""
				;;
		esac
	done
	unset _dske_rc_in _dske_rc_ch _dske_rc_rep _dske_rc_head
}

_dske_elisp_escape_into() {
	_dske_ee_raw="${1:-}"
	_dske_ee_nl='
'
	_dske_ee_cr="$(printf '\r')"
	case "${_dske_ee_raw}" in
		*\\*|*\"*|*"${_dske_ee_cr}"*|*"${_dske_ee_nl}"*)
			_dske_replace_char_into "${_dske_ee_raw}" '\' '\\'
			_dske_replace_char_into "${_dske_rc_out}" '"' '\"'
			_dske_replace_char_into "${_dske_rc_out}" "${_dske_ee_cr}" '\r'
			_dske_replace_char_into "${_dske_rc_out}" "${_dske_ee_nl}" '\n'
			_dske_ee_out="${_dske_rc_out}"
			unset _dske_rc_out
			;;
		*)
			_dske_ee_out="${_dske_ee_raw}"
			;;
	esac
	unset _dske_ee_raw _dske_ee_nl _dske_ee_cr
}

_dske_timeout_eval_out() {
	_dske_teo_sec="${1:-2}"
	_dske_teo_expr="${2:-t}"
	_dske_teo_sock="${3:-$(_emacs_socket_path)}"
	if ! _dske_has_bin "emacsclient"; then
		unset _dske_teo_sec _dske_teo_expr _dske_teo_sock
		return 127
	fi
	if command -v timeout > "/dev/null" 2>&1; then
		_dske_teo_rc=0
		command timeout "${_dske_teo_sec}" emacsclient -s "${_dske_teo_sock}" -e "${_dske_teo_expr}" < "/dev/null" 2> "/dev/null" || _dske_teo_rc=$?
		unset _dske_teo_sec _dske_teo_expr _dske_teo_sock
		return "${_dske_teo_rc}"
	fi
	_dske_teo_rc=0
	(
		command emacsclient -s "${_dske_teo_sock}" -e "${_dske_teo_expr}" < "/dev/null" 2> "/dev/null" &
		_dske_teo_pid=$!
		(
			sleep "${_dske_teo_sec}" 2> "/dev/null" || true
			if kill -0 "${_dske_teo_pid}" 2> "/dev/null"; then
				kill -TERM "${_dske_teo_pid}" 2> "/dev/null" || true
				sleep 1 2> "/dev/null" || true
				kill -0 "${_dske_teo_pid}" 2> "/dev/null" && kill -KILL "${_dske_teo_pid}" 2> "/dev/null" || true
			fi
		) < "/dev/null" > "/dev/null" 2>&1 &
		_dske_teo_wd=$!
		_dske_teo_st=0
		wait "${_dske_teo_pid}" 2> "/dev/null" || _dske_teo_st=$?
		kill -TERM "${_dske_teo_wd}" 2> "/dev/null" || true
		wait "${_dske_teo_wd}" 2> "/dev/null" || true
		exit "${_dske_teo_st}"
	) || _dske_teo_rc=$?
	unset _dske_teo_sec _dske_teo_expr _dske_teo_sock
	return "${_dske_teo_rc}"
}

_dske_open_gui_frame() {
	_dske_ogf_sock="$1"
	_dske_ogf_disp="$2"
	shift 2
	_dske_ogf_rc=0
	if [ -n "${_dske_ogf_disp}" ]; then
		if [ "$#" -eq 0 ]; then
			_emacs_with_gui_env emacsclient -s "${_dske_ogf_sock}" --display "${_dske_ogf_disp}" --create-frame -n || _dske_ogf_rc=$?
		else
			_emacs_with_gui_env emacsclient -s "${_dske_ogf_sock}" --display "${_dske_ogf_disp}" --create-frame "$@" || _dske_ogf_rc=$?
		fi
	else
		if [ "$#" -eq 0 ]; then
			_emacs_with_gui_env emacsclient -s "${_dske_ogf_sock}" --create-frame -n || _dske_ogf_rc=$?
		else
			_emacs_with_gui_env emacsclient -s "${_dske_ogf_sock}" --create-frame "$@" || _dske_ogf_rc=$?
		fi
	fi
	unset _dske_ogf_sock _dske_ogf_disp
	return "${_dske_ogf_rc}"
}

### --------------------------------
### ENVIRONMENT & TTY HELPERS
### --------------------------------
_emacs_current_user() {
	case "$(command uname -s 2> "/dev/null" || true)" in
		MINGW*|MSYS*|CYGWIN*) command id -un 2> "/dev/null" || printf '%s\n' "${USER:-}" ;;
		*) command id -u 2> "/dev/null" || command id -un 2> "/dev/null" || printf '%s\n' "${USER:-}" ;;
	esac
}

_emacs_is_raw_vt() {
	case "${FORCE_RAW_TTY:-}" in
		1|true|yes) return 0 ;;
	esac
	if command -v _is_raw_tty > "/dev/null" 2>&1; then
		_is_raw_tty
		return "$?"
	fi
	case "${RAW_TTY:-}${LC_RAW_TTY:-}${UNIVERSAL_RAW_TTY:-}" in
		*0*|*false*|*no*) return 1 ;;
	esac
	_dske_irv_tty=""
	if [ -t 0 ]; then
		_dske_irv_tty="$(command tty 2> "/dev/null" || true)"
	fi
	if [ -z "${_dske_irv_tty}" ] && [ -t 1 ]; then
		_dske_irv_tty="$(command tty <&1 2> "/dev/null" || true)"
	fi
	case "${_dske_irv_tty}" in
		/dev/pts/*|/dev/ttyp*|/dev/ttys*|/dev/pty*)
			unset _dske_irv_tty
			return 1
			;;
		/dev/tty[0-9]*|/dev/ttyv*|/dev/ttyC*|/dev/ttyE*|/dev/console)
			unset _dske_irv_tty
			return 0
			;;
	esac
	unset _dske_irv_tty
	if [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${TERM_PROGRAM:-}" ] || [ -n "${KONSOLE_VERSION:-}" ] || [ -n "${WT_SESSION:-}" ]; then
		return 1
	fi
	case "${TERM:-}" in
		linux|cons25*|wvt25*) return 0 ;;
	esac
	case "${RAW_TTY:-}${LC_RAW_TTY:-}${UNIVERSAL_RAW_TTY:-}" in
		*1*|*true*|*yes*) return 0 ;;
	esac
	return 1
}

_emacs_with_gui_env() {
	_dske_wge_term="${TERM:-xterm-256color}"
	[ "${_dske_wge_term}" = "dumb" ] && _dske_wge_term="xterm-256color"
	_dske_wge_rc=0
	command env \
		-u RAW_TTY \
		-u LC_RAW_TTY \
		-u UNIVERSAL_RAW_TTY \
		-u FORCE_RAW_TTY \
		-u NVIM_NOTTYFAST \
		"TERM=${_dske_wge_term}" \
		"COLORTERM=truecolor" \
		"MICRO_TRUECOLOR=1" \
		"$@" || _dske_wge_rc=$?
	unset _dske_wge_term
	return "${_dske_wge_rc}"
}

_emacs_with_tty_env() {
	if _emacs_is_raw_vt; then
		command env \
			-u DISPLAY \
			-u WAYLAND_DISPLAY \
			-u COLORTERM \
			-u MICRO_TRUECOLOR \
			-u TERM_PROGRAM \
			-u KONSOLE_VERSION \
			-u WT_SESSION \
			"RAW_TTY=1" \
			"LC_RAW_TTY=1" \
			"UNIVERSAL_RAW_TTY=1" \
			"FORCE_RAW_TTY=1" \
			"$@"
	else
		command env \
			-u RAW_TTY \
			-u LC_RAW_TTY \
			-u UNIVERSAL_RAW_TTY \
			-u FORCE_RAW_TTY \
			-u NVIM_NOTTYFAST \
			"COLORTERM=truecolor" \
			"MICRO_TRUECOLOR=1" \
			"$@"
	fi
}

### --------------------------------
### SOCKET DISCOVERY & CLEANUP
### --------------------------------
_emacs_std_socket_dir() {
	_dske_ssd_uid="$(_dske_uid)"
	_dske_ssd_tmp="${TMPDIR:-/tmp}"
	_dske_ssd_tmp="${_dske_ssd_tmp%/}"
	[ -n "${_dske_ssd_tmp}" ] || _dske_ssd_tmp="/tmp"
	if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
		_dske_ssd_xdg="${XDG_RUNTIME_DIR%/}"
		[ -n "${_dske_ssd_xdg}" ] || _dske_ssd_xdg="/"
		printf '%s\n' "${_dske_ssd_xdg}/emacs"
	else
		printf '%s\n' "${_dske_ssd_tmp}/emacs${_dske_ssd_uid}"
	fi
	unset _dske_ssd_uid _dske_ssd_tmp _dske_ssd_xdg
}

_emacs_socket_path() {
	_dske_sp_name="${1:-${EMACS_SOCKET_NAME:-${HOME}/.emacs.d/var/server/auth/server}}"
	case "${_dske_sp_name}" in
		*/*) printf '%s\n' "${_dske_sp_name}" ;;
		*) printf '%s\n' "$(_emacs_std_socket_dir)/${_dske_sp_name}" ;;
	esac
	unset _dske_sp_name
}

_emacs_canonical_socket() {
	_dske_cs_target="${1:-}"
	if [ -z "${_dske_cs_target}" ]; then
		unset _dske_cs_target
		return 1
	fi
	if command -v readlink > "/dev/null" 2>&1; then
		_dske_cs_res="$(command readlink -f "${_dske_cs_target}" 2> "/dev/null" || true)"
		if [ -n "${_dske_cs_res}" ]; then
			printf '%s\n' "${_dske_cs_res}"
			unset _dske_cs_target _dske_cs_res
			return 0
		fi
	fi
	if command -v realpath > "/dev/null" 2>&1; then
		_dske_cs_res="$(command realpath "${_dske_cs_target}" 2> "/dev/null" || true)"
		if [ -n "${_dske_cs_res}" ]; then
			printf '%s\n' "${_dske_cs_res}"
			unset _dske_cs_target _dske_cs_res
			return 0
		fi
	fi
	printf '%s\n' "${_dske_cs_target}"
	unset _dske_cs_target _dske_cs_res
	return 0
}

_emacs_is_default_socket() {
	_dske_ids_target="$(_emacs_socket_path "${1:-}")"
	_dske_ids_nl='
'
	_dske_ids_rest="$(_dske_default_sockets)"
	while [ -n "${_dske_ids_rest}" ]; do
		case "${_dske_ids_rest}" in
			*"${_dske_ids_nl}"*)
				_dske_ids_c="${_dske_ids_rest%%"${_dske_ids_nl}"*}"
				_dske_ids_rest="${_dske_ids_rest#*"${_dske_ids_nl}"}"
				;;
			*)
				_dske_ids_c="${_dske_ids_rest}"
				_dske_ids_rest=""
				;;
		esac
		if [ "${_dske_ids_target}" = "${_dske_ids_c}" ]; then
			unset _dske_ids_target _dske_ids_nl _dske_ids_rest _dske_ids_c
			return 0
		fi
	done
	unset _dske_ids_target _dske_ids_nl _dske_ids_rest _dske_ids_c
	return 1
}

_emacs_sanitize_path() {
	_dske_san_target="${1:-}"
	case "${_dske_san_target}" in
		/*) _dske_san_parent="${_dske_san_target%/*}" ;;
		*)
			unset _dske_san_target
			return 0
			;;
	esac
	[ -n "${_dske_san_parent}" ] || _dske_san_parent="/"
	_dske_san_rem="${_dske_san_parent#/}"
	_dske_san_cur=""
	while [ -n "${_dske_san_rem}" ]; do
		_dske_san_part="${_dske_san_rem%%/*}"
		if [ "${_dske_san_rem}" = "${_dske_san_part}" ]; then
			_dske_san_rem=""
		else
			_dske_san_rem="${_dske_san_rem#*/}"
		fi
		[ -n "${_dske_san_part}" ] || continue
		_dske_san_cur="${_dske_san_cur}/${_dske_san_part}"
		if [ -L "${_dske_san_cur}" ] && [ ! -e "${_dske_san_cur}" ]; then
			command rm -f "${_dske_san_cur}" 2> "/dev/null" || true
		elif [ -e "${_dske_san_cur}" ] && [ ! -d "${_dske_san_cur}" ]; then
			command rm -f "${_dske_san_cur}" 2> "/dev/null" || true
		fi
	done
	if [ -L "${_dske_san_target}" ] && [ ! -e "${_dske_san_target}" ]; then
		command rm -f "${_dske_san_target}" 2> "/dev/null" || true
	elif [ -e "${_dske_san_target}" ] && [ ! -S "${_dske_san_target}" ]; then
		command rm -rf "${_dske_san_target}" 2> "/dev/null" || true
	fi
	unset _dske_san_target _dske_san_parent _dske_san_rem _dske_san_cur _dske_san_part
	return 0
}

_emacs_ensure_socket_dir() {
	_dske_esd_sock="${1:-}"
	case "${_dske_esd_sock}" in
		*/*) _dske_esd_parent="${_dske_esd_sock%/*}" ;;
		*)
			unset _dske_esd_sock
			return 0
			;;
	esac
	[ -n "${_dske_esd_parent}" ] || _dske_esd_parent="/"
	_emacs_sanitize_path "${_dske_esd_sock}"
	if [ ! -d "${_dske_esd_parent}" ]; then
		command mkdir -p "${_dske_esd_parent}" 2> "/dev/null" || true
	fi
	if [ -d "${_dske_esd_parent}" ] && [ -O "${_dske_esd_parent}" ] 2> "/dev/null"; then
		command chmod 0700 "${_dske_esd_parent}" 2> "/dev/null" || true
	fi
	unset _dske_esd_sock _dske_esd_parent
	return 0
}

_emacs_sync_auth_symlink() {
	_dske_sas_live="${1:-}"
	_dske_sas_auth="${HOME%/}/.emacs.d/var/server/auth/server"
	if [ -z "${_dske_sas_live}" ] || [ ! -S "${_dske_sas_live}" ]; then
		unset _dske_sas_live _dske_sas_auth
		return 0
	fi
	_dske_sas_live="$(_emacs_canonical_socket "${_dske_sas_live}" || printf '%s\n' "${_dske_sas_live}")"
	if [ "${_dske_sas_live}" != "${_dske_sas_auth}" ]; then
		_emacs_ensure_socket_dir "${_dske_sas_auth}"
		command ln -sfn "${_dske_sas_live}" "${_dske_sas_auth}" 2> "/dev/null" || true
	fi
	unset _dske_sas_live _dske_sas_auth
	return 0
}

### --------------------------------
### PROCESS & DAEMON LIFECYCLE
### --------------------------------
_emacs_pgrep() {
	command -v pgrep > "/dev/null" 2>&1 || return 1
	_dske_pg_user="$(_emacs_current_user)"
	_dske_pg_rc=0
	if [ -n "${_dske_pg_user}" ]; then
		command pgrep -u "${_dske_pg_user}" "$@" || _dske_pg_rc=$?
	else
		command pgrep "$@" || _dske_pg_rc=$?
	fi
	unset _dske_pg_user
	return "${_dske_pg_rc}"
}

_emacs_list_pids() {
	_dske_lp_mode="${1:-all}"
	_dske_lp_exact=""
	if [ "${_dske_lp_mode}" = "all" ]; then
		_dske_lp_exact="$(_emacs_pgrep -x emacs 2> "/dev/null" || true)"
	fi
	_dske_lp_daemon="$(_emacs_pgrep -f '(^|/)emacs[^/[:space:]]*[[:space:]].*--(fg-|bg-)?daemon' 2> "/dev/null" || true)"
	printf '%s\n%s\n' "${_dske_lp_exact}" "${_dske_lp_daemon}" | \
		command awk -v self_pid="$$" 'NF && $1 ~ /^[0-9]+$/ && $1 != self_pid && !seen[$1]++ { print $1 }'
	unset _dske_lp_mode _dske_lp_exact _dske_lp_daemon
}

_emacs_wait_exit() {
	_dske_we_checks="${1:-10}"
	_dske_we_mode="${2:-daemon}"
	_dske_we_attempt=0
	while [ "${_dske_we_attempt}" -lt "${_dske_we_checks}" ]; do
		if [ -z "$(_emacs_list_pids "${_dske_we_mode}")" ]; then
			unset _dske_we_checks _dske_we_mode _dske_we_attempt
			return 0
		fi
		if sleep 0.2 2> "/dev/null"; then
			_dske_we_attempt=$((_dske_we_attempt + 1))
		else
			sleep 1 2> "/dev/null" || break
			_dske_we_attempt=$((_dske_we_attempt + 5))
		fi
	done
	if [ -z "$(_emacs_list_pids "${_dske_we_mode}")" ]; then
		unset _dske_we_checks _dske_we_mode _dske_we_attempt
		return 0
	fi
	unset _dske_we_checks _dske_we_mode _dske_we_attempt
	return 1
}

_emacs_send_signal() {
	_dske_ss_sig="${1:-TERM}"
	_dske_ss_mode="${2:-all}"
	_dske_ss_user="$(_emacs_current_user)"
	if [ "${_dske_ss_mode}" = "all" ] && command -v pkill > "/dev/null" 2>&1 && [ -n "${_dske_ss_user}" ]; then
		command pkill "-${_dske_ss_sig}" -u "${_dske_ss_user}" -x emacs > "/dev/null" 2>&1 || true
	fi
	_dske_ss_pids="$(_emacs_list_pids "${_dske_ss_mode}")"
	if [ -n "${_dske_ss_pids}" ]; then
		printf '%s\n' "${_dske_ss_pids}" | while IFS= read -r _dske_ss_pid; do
			[ -n "${_dske_ss_pid}" ] || continue
			kill -0 "${_dske_ss_pid}" 2> "/dev/null" && kill "-${_dske_ss_sig}" "${_dske_ss_pid}" 2> "/dev/null" || true
		done
	fi
	unset _dske_ss_sig _dske_ss_mode _dske_ss_user _dske_ss_pids
}

_emacs_timeout_eval() {
	_dske_timeout_eval_out "${1:-2}" "${2:-t}" "${3:-$(_emacs_socket_path)}" > "/dev/null" 2>&1
}

_emacs_elisp_escape() {
	_dske_elisp_escape_into "${1:-}"
	printf '%s' "${_dske_ee_out}"
	unset _dske_ee_out
}

_emacs_sync_xauth() {
	_dske_sx_home="${HOME%/}/.Xauthority"
	if [ -n "${XAUTHORITY:-}" ] && [ -r "${XAUTHORITY}" ] && [ "${XAUTHORITY}" != "${_dske_sx_home}" ] && _dske_has_bin "xauth"; then
		if [ ! -e "${_dske_sx_home}" ]; then
			: > "${_dske_sx_home}" 2> "/dev/null" && command chmod 0600 "${_dske_sx_home}" 2> "/dev/null" || true
		fi
		command xauth -q -f "${_dske_sx_home}" merge "${XAUTHORITY}" 2> "/dev/null" || true
	fi
	unset _dske_sx_home
}

_emacs_target_display() {
	_dske_td_sock="${1:-}"
	_dske_td_kind=""
	if [ -n "${_dske_td_sock}" ] && [ -S "${_dske_td_sock}" ] && _dske_has_bin "emacsclient"; then
		_dske_td_kind="$(_dske_timeout_eval_out 2 '(if (featurep (quote pgtk)) "pgtk" "x11")' "${_dske_td_sock}" || true)"
	fi
	case "${_dske_td_kind}" in
		*pgtk*) printf '%s\n' "${WAYLAND_DISPLAY:-${DISPLAY:-}}" ;;
		*) printf '%s\n' "${DISPLAY:-${WAYLAND_DISPLAY:-}}" ;;
	esac
	unset _dske_td_sock _dske_td_kind
}

_emacs_sync_gui_env() {
	_dske_sge_sock="${1:-}"
	if [ -z "${_dske_sge_sock}" ] || [ ! -S "${_dske_sge_sock}" ] || ! _dske_has_bin "emacsclient"; then
		unset _dske_sge_sock
		return 0
	fi
	_emacs_sync_xauth
	_dske_sge_expr="(progn"
	for _dske_sge_var in \
		WAYLAND_DISPLAY DISPLAY XAUTHORITY XDG_RUNTIME_DIR \
		XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP DESKTOP_SESSION XDG_SESSION_TYPE \
		DBUS_SESSION_BUS_ADDRESS GTK_THEME GTK_APPLICATION_PREFER_DARK_THEME \
		XCURSOR_THEME XCURSOR_SIZE XCURSOR_PATH; do
		case "${_dske_sge_var}" in
			WAYLAND_DISPLAY) _dske_sge_val="${WAYLAND_DISPLAY:-}" ;;
			DISPLAY) _dske_sge_val="${DISPLAY:-}" ;;
			XAUTHORITY) _dske_sge_val="${XAUTHORITY:-}" ;;
			XDG_RUNTIME_DIR) _dske_sge_val="${XDG_RUNTIME_DIR:-}" ;;
			XDG_CURRENT_DESKTOP) _dske_sge_val="${XDG_CURRENT_DESKTOP:-}" ;;
			XDG_SESSION_DESKTOP) _dske_sge_val="${XDG_SESSION_DESKTOP:-}" ;;
			DESKTOP_SESSION) _dske_sge_val="${DESKTOP_SESSION:-}" ;;
			XDG_SESSION_TYPE) _dske_sge_val="${XDG_SESSION_TYPE:-}" ;;
			DBUS_SESSION_BUS_ADDRESS) _dske_sge_val="${DBUS_SESSION_BUS_ADDRESS:-}" ;;
			GTK_THEME) _dske_sge_val="${GTK_THEME:-}" ;;
			GTK_APPLICATION_PREFER_DARK_THEME) _dske_sge_val="${GTK_APPLICATION_PREFER_DARK_THEME:-}" ;;
			XCURSOR_THEME) _dske_sge_val="${XCURSOR_THEME:-}" ;;
			XCURSOR_SIZE) _dske_sge_val="${XCURSOR_SIZE:-}" ;;
			XCURSOR_PATH) _dske_sge_val="${XCURSOR_PATH:-}" ;;
		esac
		if [ -n "${_dske_sge_val}" ]; then
			_dske_elisp_escape_into "${_dske_sge_val}"
			_dske_sge_expr="${_dske_sge_expr} (setenv \"${_dske_sge_var}\" \"${_dske_ee_out}\")"
			unset _dske_ee_out
		else
			_dske_sge_expr="${_dske_sge_expr} (setenv \"${_dske_sge_var}\" nil)"
		fi
	done
	_dske_sge_expr="${_dske_sge_expr} (setenv \"RAW_TTY\" nil) (setenv \"LC_RAW_TTY\" nil) (setenv \"UNIVERSAL_RAW_TTY\" nil) (setenv \"FORCE_RAW_TTY\" nil))"
	_emacs_timeout_eval 2 "${_dske_sge_expr}" "${_dske_sge_sock}" || true
	unset _dske_sge_sock _dske_sge_expr _dske_sge_var _dske_sge_val
	return 0
}

_emacs_try_live_socket() {
	_dske_tls_cand="${1:-}"
	if [ -n "${_dske_tls_cand}" ] && [ -S "${_dske_tls_cand}" ] && _emacs_timeout_eval 2 "(+ 1 1)" "${_dske_tls_cand}"; then
		_emacs_canonical_socket "${_dske_tls_cand}"
		unset _dske_tls_cand
		return 0
	fi
	unset _dske_tls_cand
	return 1
}

_emacs_live_socket() {
	_dske_has_bin "emacsclient" || return 1
	_dske_ls_target="$(_emacs_socket_path "${1:-}")"
	if _emacs_try_live_socket "${_dske_ls_target}"; then
		unset _dske_ls_target
		return 0
	fi
	if ! _emacs_is_default_socket "${_dske_ls_target}"; then
		unset _dske_ls_target
		return 1
	fi
	_dske_ls_nl='
'
	_dske_ls_rest="$(_dske_default_sockets)"
	while [ -n "${_dske_ls_rest}" ]; do
		case "${_dske_ls_rest}" in
			*"${_dske_ls_nl}"*)
				_dske_ls_c="${_dske_ls_rest%%"${_dske_ls_nl}"*}"
				_dske_ls_rest="${_dske_ls_rest#*"${_dske_ls_nl}"}"
				;;
			*)
				_dske_ls_c="${_dske_ls_rest}"
				_dske_ls_rest=""
				;;
		esac
		if [ "${_dske_ls_c}" != "${_dske_ls_target}" ] && _emacs_try_live_socket "${_dske_ls_c}"; then
			unset _dske_ls_target _dske_ls_nl _dske_ls_rest _dske_ls_c
			return 0
		fi
	done
	unset _dske_ls_target _dske_ls_nl _dske_ls_rest _dske_ls_c
	return 1
}

_emacs_remove_one_socket() {
	_dske_ros_sock="${1:-}"
	if [ -z "${_dske_ros_sock}" ]; then
		unset _dske_ros_sock
		return 0
	fi
	_emacs_sanitize_path "${_dske_ros_sock}"
	if [ -e "${_dske_ros_sock}" ] || [ -S "${_dske_ros_sock}" ] || [ -L "${_dske_ros_sock}" ]; then
		case "${_dske_ros_sock}" in
			*/*) _dske_ros_parent="${_dske_ros_sock%/*}" ;;
			*) _dske_ros_parent="." ;;
		esac
		[ -n "${_dske_ros_parent}" ] || _dske_ros_parent="/"
		if [ -O "${_dske_ros_sock}" ] 2> "/dev/null" || { [ -L "${_dske_ros_sock}" ] && [ -O "${_dske_ros_parent}" ] 2> "/dev/null"; }; then
			command rm -f "${_dske_ros_sock}" 2> "/dev/null" || true
		else
			_dske_warn "Refusing to remove Emacs socket not owned by current user: ${_dske_ros_sock}"
			unset _dske_ros_sock _dske_ros_parent
			return 1
		fi
	fi
	unset _dske_ros_sock _dske_ros_parent
	return 0
}

_emacs_cleanup_socket() {
	_dske_cls_target="$(_emacs_socket_path "${1:-}")"
	_dske_cls_rc=0
	_emacs_remove_one_socket "${_dske_cls_target}" || _dske_cls_rc=1
	if _emacs_is_default_socket "${_dske_cls_target}"; then
		_dske_cls_nl='
'
		_dske_cls_rest="$(_dske_default_sockets)"
		while [ -n "${_dske_cls_rest}" ]; do
			case "${_dske_cls_rest}" in
				*"${_dske_cls_nl}"*)
					_dske_cls_c="${_dske_cls_rest%%"${_dske_cls_nl}"*}"
					_dske_cls_rest="${_dske_cls_rest#*"${_dske_cls_nl}"}"
					;;
				*)
					_dske_cls_c="${_dske_cls_rest}"
					_dske_cls_rest=""
					;;
			esac
			if [ "${_dske_cls_c}" != "${_dske_cls_target}" ]; then
				_emacs_remove_one_socket "${_dske_cls_c}" || _dske_cls_rc=1
			fi
		done
		unset _dske_cls_nl _dske_cls_rest _dske_cls_c
	fi
	unset _dske_cls_target
	return "${_dske_cls_rc}"
}

_emacs_stop_daemon() {
	_dske_std_mode="${1:-all}"
	_dske_std_sock="$(_emacs_socket_path)"
	_dske_std_live="$(_emacs_live_socket "${_dske_std_sock}" || true)"
	_dske_std_pids="$(_emacs_list_pids "${_dske_std_mode}")"
	if { [ -n "${_dske_std_live}" ] || [ -S "${_dske_std_sock}" ] || [ -n "${_dske_std_pids}" ]; } && _dske_has_bin "emacsclient"; then
		if [ -n "${_dske_std_live}" ] && _emacs_timeout_eval 2 "(kill-emacs)" "${_dske_std_live}"; then
			if _emacs_wait_exit 10 "${_dske_std_mode}"; then
				unset _dske_std_mode _dske_std_sock _dske_std_live _dske_std_pids
				_emacs_cleanup_socket
				return "$?"
			fi
		fi
	fi
	_dske_std_pids="$(_emacs_list_pids "${_dske_std_mode}")"
	if [ -n "${_dske_std_pids}" ]; then
		_emacs_send_signal TERM "${_dske_std_mode}"
		_emacs_wait_exit 10 "${_dske_std_mode}" || true
	fi
	_dske_std_pids="$(_emacs_list_pids "${_dske_std_mode}")"
	if [ -n "${_dske_std_pids}" ]; then
		_dske_warn "Emacs daemon unresponsive after SIGTERM. Sending SIGKILL..."
		_emacs_send_signal KILL "${_dske_std_mode}"
		_emacs_wait_exit 5 "${_dske_std_mode}" || true
	fi
	if [ -n "$(_emacs_list_pids "${_dske_std_mode}")" ]; then
		_dske_err "Failed to terminate unresponsive Emacs process."
		unset _dske_std_mode _dske_std_sock _dske_std_live _dske_std_pids
		return 1
	fi
	unset _dske_std_mode _dske_std_sock _dske_std_live _dske_std_pids
	_emacs_cleanup_socket
}

_emacs_resolve_runtime_dir() {
	if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -d "${XDG_RUNTIME_DIR}" ]; then
		printf '%s\n' "${XDG_RUNTIME_DIR%/}"
		return 0
	fi
	_dske_rrd_uid="$(_dske_uid)"
	_dske_rrd_user="${USER:-$(command id -un 2> "/dev/null" || true)}"
	for _dske_rrd_c in "/var/run/xdg/${_dske_rrd_user}" "/run/user/${_dske_rrd_uid}" "/var/run/user/${_dske_rrd_uid}"; do
		if [ -n "${_dske_rrd_c}" ] && [ -d "${_dske_rrd_c}" ]; then
			printf '%s\n' "${_dske_rrd_c}"
			unset _dske_rrd_uid _dske_rrd_user _dske_rrd_c
			return 0
		fi
	done
	unset _dske_rrd_uid _dske_rrd_user _dske_rrd_c
	return 1
}

_emacs_start_daemon() {
	if ! _dske_has_bin "emacs"; then
		_dske_err "emacs not found."
		return 127
	fi
	_dske_sd_auth="${HOME%/}/.emacs.d/var/server/auth/server"
	_dske_sd_rdir="$(_emacs_resolve_runtime_dir 2> "/dev/null" || true)"
	_dske_sd_std="$(_emacs_std_socket_dir)/server"
	_dske_sd_target="$(_emacs_socket_path)"
	_dske_sd_xauth="${XAUTHORITY:-${HOME%/}/.Xauthority}"

	_emacs_ensure_socket_dir "${_dske_sd_std}"
	_emacs_ensure_socket_dir "${_dske_sd_auth}"
	if _emacs_is_default_socket "${_dske_sd_target}"; then
		_dske_sd_daemon="${_dske_sd_std}"
	else
		_emacs_ensure_socket_dir "${_dske_sd_target}"
		_dske_sd_daemon="${_dske_sd_target}"
	fi

	set -- \
		-u EMACS_SOCKET_NAME \
		-u RAW_TTY \
		-u LC_RAW_TTY \
		-u UNIVERSAL_RAW_TTY \
		-u FORCE_RAW_TTY \
		-u NVIM_NOTTYFAST \
		-u _IS_RAW_TTY_CACHED \
		-u TERM_PROGRAM \
		-u TERM_PROGRAM_VERSION \
		-u KONSOLE_VERSION \
		-u KONSOLE_DBUS_SERVICE \
		-u KONSOLE_DBUS_SESSION \
		-u KONSOLE_DBUS_WINDOW \
		-u WT_SESSION \
		-u VTE_VERSION \
		-u XTERM_VERSION \
		-u KITTY_PID \
		-u ALACRITTY_LOG \
		-u ALACRITTY_SOCKET \
		-u WEZTERM_PANE \
		-u INSIDE_EMACS \
		-u EAT_SHELL_INTEGRATION_DIR \
		-u EMACS_OS_MODE \
		-u COLORTERM \
		-u DISPLAY \
		-u WAYLAND_DISPLAY \
		-u XDG_CURRENT_DESKTOP \
		-u XDG_SESSION_DESKTOP \
		-u DESKTOP_SESSION \
		-u XDG_SESSION_TYPE \
		-u GTK_THEME \
		-u GTK_APPLICATION_PREFER_DARK_THEME \
		-u XCURSOR_THEME \
		-u XCURSOR_SIZE
	if [ -n "${_dske_sd_rdir}" ]; then
		set -- "$@" "XDG_RUNTIME_DIR=${_dske_sd_rdir}"
	fi
	set -- "$@" "XAUTHORITY=${_dske_sd_xauth}" "TERM=xterm-256color" emacs --no-site-file "--daemon=${_dske_sd_daemon}"

	_dske_sd_rc=0
	command env "$@" || _dske_sd_rc=$?
	if [ "${_dske_sd_rc}" -ne 0 ]; then
		unset _dske_sd_auth _dske_sd_rdir _dske_sd_std _dske_sd_target _dske_sd_xauth _dske_sd_daemon
		return "${_dske_sd_rc}"
	fi

	_dske_sd_attempt=0
	while [ "${_dske_sd_attempt}" -lt 25 ]; do
		_dske_sd_live="$(_emacs_live_socket "${_dske_sd_target}" || true)"
		if [ -n "${_dske_sd_live}" ]; then
			_emacs_sync_auth_symlink "${_dske_sd_live}"
			unset _dske_sd_auth _dske_sd_rdir _dske_sd_std _dske_sd_target _dske_sd_xauth _dske_sd_daemon _dske_sd_attempt _dske_sd_live
			return 0
		fi
		if sleep 0.2 2> "/dev/null"; then
			_dske_sd_attempt=$((_dske_sd_attempt + 1))
		else
			sleep 1 2> "/dev/null" || break
			_dske_sd_attempt=$((_dske_sd_attempt + 5))
		fi
	done

	unset _dske_sd_auth _dske_sd_rdir _dske_sd_std _dske_sd_target _dske_sd_xauth _dske_sd_daemon _dske_sd_attempt _dske_sd_live
	return 1
}

_emacs_ensure_healthy_daemon() {
	_dske_ehd_sock="$(_emacs_socket_path)"
	_dske_ehd_live="$(_emacs_live_socket "${_dske_ehd_sock}" || true)"
	if [ -n "${_dske_ehd_live}" ]; then
		_emacs_sync_auth_symlink "${_dske_ehd_live}"
		unset _dske_ehd_sock _dske_ehd_live
		return 0
	fi
	if _emacs_is_default_socket "${_dske_ehd_sock}" && command -v systemctl > "/dev/null" 2>&1; then
		_dske_ehd_state="$(command systemctl --user show -p ActiveState --value emacs.service 2> "/dev/null" || true)"
		if [ "${_dske_ehd_state}" = "activating" ]; then
			_dske_ehd_attempt=0
			while [ "${_dske_ehd_attempt}" -lt 8 ]; do
				_dske_ehd_live="$(_emacs_live_socket "${_dske_ehd_sock}" || true)"
				if [ -n "${_dske_ehd_live}" ]; then
					_emacs_sync_auth_symlink "${_dske_ehd_live}"
					unset _dske_ehd_sock _dske_ehd_live _dske_ehd_state _dske_ehd_attempt
					return 0
				fi
				if sleep 0.5 2> "/dev/null"; then
					_dske_ehd_attempt=$((_dske_ehd_attempt + 1))
				else
					sleep 1 2> "/dev/null" || break
					_dske_ehd_attempt=$((_dske_ehd_attempt + 2))
				fi
			done
			unset _dske_ehd_attempt
		fi
		unset _dske_ehd_state
	fi
	if [ -n "$(_emacs_list_pids "daemon")" ]; then
		_dske_warn "Emacs daemon unresponsive (deadlock or stale socket detected). Recovering..."
		_emacs_stop_daemon "daemon" || true
	else
		_emacs_cleanup_socket "${_dske_ehd_sock}" || true
	fi
	unset _dske_ehd_sock _dske_ehd_live
	_emacs_start_daemon
}

_emacs_run_nw() {
	_dske_has_bin "emacs" || return 127
	if [ -t 0 ] && command -v stty > "/dev/null" 2>&1; then
		command stty sane 2> "/dev/null" || true
	fi
	_dske_rnw_argc=$#
	_dske_rnw_end=0
	while [ "${_dske_rnw_argc}" -gt 0 ]; do
		_dske_rnw_arg="$1"
		shift 1
		if [ "${_dske_rnw_end}" -eq 1 ]; then
			set -- "$@" "${_dske_rnw_arg}"
		else
			case "${_dske_rnw_arg}" in
				--)
					_dske_rnw_end=1
					set -- "$@" "${_dske_rnw_arg}"
					;;
				-t|--tty|-nw|--no-window-system) ;;
				*) set -- "$@" "${_dske_rnw_arg}" ;;
			esac
		fi
		_dske_rnw_argc=$((_dske_rnw_argc - 1))
	done
	unset _dske_rnw_argc _dske_rnw_end _dske_rnw_arg
	_emacs_with_tty_env emacs --no-site-file -nw "$@"
}

### --------------------------------
### PUBLIC COMMANDS & ALIASES
### --------------------------------
emacs-kill() {
	if ! _dske_has_bin "emacs" && ! _dske_has_bin "emacsclient"; then
		_dske_err "emacs not found."
		return 127
	fi
	_dske_ek_rc=0
	_emacs_stop_daemon "all" || _dske_ek_rc=$?
	_dske_restore_cursor
	return "${_dske_ek_rc}"
}

emacs-start() {
	if ! _dske_has_bin "emacs"; then
		_dske_err "emacs not found."
		return 127
	fi
	_dske_es_rc=0
	_emacs_ensure_healthy_daemon || _dske_es_rc=$?
	_dske_restore_cursor
	return "${_dske_es_rc}"
}

emacs-restart() {
	_dske_er_rc=0
	emacs-kill || _dske_er_rc=$?
	if [ "${_dske_er_rc}" -eq 0 ]; then
		emacs-start || _dske_er_rc=$?
	fi
	_dske_restore_cursor
	return "${_dske_er_rc}"
}

emacs-client() {
	if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
		emacs-nw "$@"
		return "$?"
	fi
	for _dske_ec_arg in "$@"; do
		case "${_dske_ec_arg}" in
			--) break ;;
			-t|--tty|-nw|--no-window-system)
				unset _dske_ec_arg
				emacs-nw "$@"
				return "$?"
				;;
		esac
	done
	unset _dske_ec_arg
	if ! _dske_has_bin "emacsclient"; then
		_dske_err "emacsclient not found."
		return 127
	fi
	_dske_ec_rc=0
	_emacs_ensure_healthy_daemon || true
	_dske_ec_live="$(_emacs_live_socket || true)"
	if [ -n "${_dske_ec_live}" ]; then
		_emacs_sync_gui_env "${_dske_ec_live}"
		_dske_ec_disp="$(_emacs_target_display "${_dske_ec_live}")"
		_dske_open_gui_frame "${_dske_ec_live}" "${_dske_ec_disp}" "$@" || _dske_ec_rc=$?
		if [ "${_dske_ec_rc}" -ne 0 ] && [ -n "${_dske_ec_disp}" ]; then
			if _emacs_timeout_eval 2 '(when (seq-some (lambda (b) (and (buffer-file-name b) (buffer-modified-p b))) (buffer-list)) (error "dirty"))' "${_dske_ec_live}"; then
				_emacs_stop_daemon "daemon" > "/dev/null" 2>&1 || true
				if _emacs_start_daemon; then
					_dske_ec_live="$(_emacs_live_socket || true)"
					if [ -n "${_dske_ec_live}" ]; then
						_emacs_sync_gui_env "${_dske_ec_live}"
						_dske_ec_rc=0
						_dske_open_gui_frame "${_dske_ec_live}" "${_dske_ec_disp}" "$@" || _dske_ec_rc=$?
					fi
				fi
			fi
		fi
		unset _dske_ec_disp
	elif _dske_has_bin "emacs"; then
		_emacs_with_gui_env emacs --no-site-file "$@" || _dske_ec_rc=$?
	else
		_dske_err "emacs not found."
		_dske_ec_rc=127
	fi
	unset _dske_ec_live
	_dske_restore_cursor
	return "${_dske_ec_rc}"
}

emacs-nw() {
	_dske_en_rc=0
	if _dske_has_bin "emacsclient"; then
		_emacs_ensure_healthy_daemon > "/dev/null" 2>&1 || true
		_dske_en_live="$(_emacs_live_socket || true)"
		if [ -n "${_dske_en_live}" ]; then
			_emacs_with_tty_env emacsclient -t -s "${_dske_en_live}" "$@" 2> "/dev/null" || _dske_en_rc=$?
			unset _dske_en_live
			if [ "${_dske_en_rc}" -eq 0 ]; then
				_dske_restore_cursor
				return 0
			fi
		else
			unset _dske_en_live
		fi
	fi
	if _dske_has_bin "emacs"; then
		_dske_en_rc=0
		_emacs_run_nw "$@" || _dske_en_rc=$?
	else
		_dske_err "emacs not found."
		return 127
	fi
	_dske_restore_cursor
	return "${_dske_en_rc}"
}

emacsclient() {
	_dske_ecl_rc=0
	if [ "$#" -eq 0 ]; then
		emacs-client || _dske_ecl_rc=$?
	else
		if ! _dske_has_bin "emacsclient"; then
			_dske_err "emacsclient not found."
			return 127
		fi
		_dske_ecl_mode="auto"
		_dske_ecl_sock=""
		_dske_ecl_sfile=0
		_dske_ecl_next=""
		for _dske_ecl_arg in "$@"; do
			if [ -n "${_dske_ecl_next}" ]; then
				case "${_dske_ecl_next}" in
					socket) _dske_ecl_sock="${_dske_ecl_arg}" ;;
				esac
				_dske_ecl_next=""
				continue
			fi
			case "${_dske_ecl_arg}" in
				--) break ;;
				-s|--socket-name) _dske_ecl_next="socket" ;;
				--socket-name=*) _dske_ecl_sock="${_dske_ecl_arg#--socket-name=}" ;;
				-f|--server-file)
					_dske_ecl_sfile=1
					_dske_ecl_next="file"
					;;
				--server-file=*) _dske_ecl_sfile=1 ;;
				-e|--eval|-h|-H|--help|-V|--version)
					_dske_ecl_mode="raw"
					break
					;;
				-t|--tty|-nw|--no-window-system) _dske_ecl_mode="tty" ;;
				-c|--create-frame|-r|--reuse-frame)
					[ "${_dske_ecl_mode}" = "auto" ] && _dske_ecl_mode="frame"
					;;
			esac
		done
		case "${_dske_ecl_mode}" in
			raw) command emacsclient "$@" || _dske_ecl_rc=$? ;;
			tty) _emacs_with_tty_env emacsclient "$@" || _dske_ecl_rc=$? ;;
			*)
				if [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
					if [ "${_dske_ecl_sfile}" -eq 0 ]; then
						_dske_ecl_live="$(_emacs_live_socket "${_dske_ecl_sock}" || true)"
						[ -n "${_dske_ecl_live}" ] && _emacs_sync_gui_env "${_dske_ecl_live}"
						unset _dske_ecl_live
					fi
					_emacs_with_gui_env emacsclient "$@" || _dske_ecl_rc=$?
				else
					_emacs_with_tty_env emacsclient "$@" || _dske_ecl_rc=$?
				fi
				;;
		esac
		unset _dske_ecl_mode _dske_ecl_sock _dske_ecl_sfile _dske_ecl_next _dske_ecl_arg
	fi
	_dske_restore_cursor
	return "${_dske_ecl_rc}"
}

emacs() {
	_dske_em_rc=0
	case "${1:-}" in
		client)
			shift 1
			emacs-client "$@" || _dske_em_rc=$?
			;;
		-nw|--no-window-system|-t|--tty)
			shift 1
			emacs-nw "$@" || _dske_em_rc=$?
			;;
		-*)
			if ! _dske_has_bin "emacs"; then
				_dske_err "emacs not found."
				return 127
			fi
			command emacs --no-site-file "$@" || _dske_em_rc=$?
			;;
		*)
			emacs-client "$@" || _dske_em_rc=$?
			;;
	esac
	_dske_restore_cursor
	return "${_dske_em_rc}"
}

emacs-open() {
	_dske_eo_rc=0
	if [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
		if ! _dske_has_bin "emacsclient"; then
			_dske_err "emacsclient not found."
			return 127
		fi
		_emacs_ensure_healthy_daemon || true
		_dske_eo_live="$(_emacs_live_socket || true)"
		if [ -n "${_dske_eo_live}" ]; then
			_emacs_sync_gui_env "${_dske_eo_live}"
			if [ "$#" -eq 0 ]; then
				(_emacs_with_gui_env nohup emacsclient -s "${_dske_eo_live}" --create-frame . < "/dev/null" > "/dev/null" 2>&1 &) || _dske_eo_rc=$?
			else
				(_emacs_with_gui_env nohup emacsclient -s "${_dske_eo_live}" --create-frame "$@" < "/dev/null" > "/dev/null" 2>&1 &) || _dske_eo_rc=$?
			fi
		elif _dske_has_bin "emacs"; then
			(_emacs_with_gui_env nohup emacs --no-site-file "$@" < "/dev/null" > "/dev/null" 2>&1 &) || _dske_eo_rc=$?
		else
			_dske_err "emacs not found."
			_dske_eo_rc=127
		fi
		unset _dske_eo_live
	else
		emacs-open-nw "$@" || _dske_eo_rc=$?
	fi
	_dske_restore_cursor
	return "${_dske_eo_rc}"
}

emacs-open-nw() {
	_dske_eon_rc=0
	if [ "$#" -eq 0 ]; then
		emacs-nw . || _dske_eon_rc=$?
	else
		emacs-nw "$@" || _dske_eon_rc=$?
	fi
	_dske_restore_cursor
	return "${_dske_eon_rc}"
}

emacs-eshell() {
	if ! _dske_has_bin "emacsclient" && ! _dske_has_bin "emacs"; then
		_dske_err "emacs not found."
		return 127
	fi
	_dske_eesh_dir="${1:-.}"
	if [ -d "${_dske_eesh_dir}" ]; then
		_dske_eesh_dir="$(cd "${_dske_eesh_dir}" 2> "/dev/null" && pwd || printf '%s' "${PWD}")"
	else
		_dske_eesh_dir="${PWD}"
	fi
	_dske_elisp_escape_into "${_dske_eesh_dir}"
	_dske_eesh_expr="(progn (cd \"${_dske_ee_out}/\") (aweshell/new))"
	unset _dske_eesh_dir _dske_ee_out

	_dske_eesh_rc=0
	if [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; then
		_dske_eesh_live=""
		if _dske_has_bin "emacsclient"; then
			_emacs_ensure_healthy_daemon || true
			_dske_eesh_live="$(_emacs_live_socket || true)"
		fi
		if [ -n "${_dske_eesh_live}" ]; then
			_emacs_sync_gui_env "${_dske_eesh_live}"
			(_emacs_with_gui_env nohup emacsclient -s "${_dske_eesh_live}" --create-frame --eval "${_dske_eesh_expr}" < "/dev/null" > "/dev/null" 2>&1 &) || _dske_eesh_rc=$?
		elif _dske_has_bin "emacs"; then
			(_emacs_with_gui_env nohup emacs --no-site-file --eval "${_dske_eesh_expr}" < "/dev/null" > "/dev/null" 2>&1 &) || _dske_eesh_rc=$?
		else
			_dske_err "emacs not found."
			_dske_eesh_rc=127
		fi
		unset _dske_eesh_live
	else
		_dske_eesh_rc=1
		if _dske_has_bin "emacsclient"; then
			_emacs_ensure_healthy_daemon > "/dev/null" 2>&1 || true
			_dske_eesh_live="$(_emacs_live_socket || true)"
			if [ -n "${_dske_eesh_live}" ]; then
				_dske_eesh_rc=0
				_emacs_with_tty_env emacsclient -t -s "${_dske_eesh_live}" --eval "${_dske_eesh_expr}" 2> "/dev/null" || _dske_eesh_rc=$?
			fi
			unset _dske_eesh_live
		fi
		if [ "${_dske_eesh_rc}" -ne 0 ]; then
			if _dske_has_bin "emacs"; then
				_dske_eesh_rc=0
				_emacs_run_nw --eval "${_dske_eesh_expr}" || _dske_eesh_rc=$?
			else
				_dske_err "emacs not found."
				_dske_eesh_rc=127
			fi
		fi
	fi
	unset _dske_eesh_expr
	_dske_restore_cursor
	return "${_dske_eesh_rc}"
}

alias ek="emacs-kill"
alias es="emacs-start"
alias er="emacs-restart"
alias ec="emacs-client"
alias en="emacs-nw"
alias enw="emacs-nw"
alias oe="emacs-open"
alias open-emacs="emacs-open"
alias oen="emacs-open-nw"
alias oenw="emacs-open-nw"
alias open-emacs-nw="emacs-open-nw"
alias open-eshell="emacs-eshell"
alias oes="emacs-eshell"
alias esh="emacs-eshell"
