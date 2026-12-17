# ----------------------------------------------------------------
# Library: Remote Servers & Mobile Device Mounting
# ----------------------------------------------------------------

### --------------------------------
### DESKTOP BRIDGE GUARD
### --------------------------------
if [ -z "${_SHELL_DESKTOP_COMMON_LOADED:-}" ] || ! command -v _dsk_py > "/dev/null" 2>&1; then
	for _dsk_common_cand in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/desktop/common.sh}" \
		"${_repo:+${_repo}/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.local/share/shell/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.config/shell/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.shell/library/desktop/common.sh}" \
		"/usr/local/share/shell/library/desktop/common.sh" \
		"./library/desktop/common.sh"; do
		if [ -n "${_dsk_common_cand}" ] && [ -f "${_dsk_common_cand}" ]; then
			# shellcheck disable=SC2034
			_DSK_DIR="$(cd "${_dsk_common_cand%/common.sh}" 2> "/dev/null" && pwd || printf '%s' "${_dsk_common_cand%/common.sh}")"
			. "${_dsk_common_cand}"
			break
		fi
	done
	unset _dsk_common_cand
fi

### --------------------------------
### INTERNAL DEVICE HELPERS
### --------------------------------
_dskv_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$@"
	else
		printf 'ERRO: %s\n' "$*" >&2
	fi
}

_dskv_info() {
	if command -v _ui_info > "/dev/null" 2>&1; then
		_ui_info "$@"
	else
		printf '%s\n' "$*"
	fi
}

_dskv_ok() {
	if command -v _ui_ok > "/dev/null" 2>&1; then
		_ui_ok "$@"
	else
		printf '%s\n' "$*"
	fi
}

_dskv_step() {
	if command -v _ui_step > "/dev/null" 2>&1; then
		_ui_step "$@"
	else
		printf '%s\n' "$*"
	fi
}

_dskv_as_root() {
	if command -v _as_root > "/dev/null" 2>&1; then
		_as_root "$@"
	else
		return 1
	fi
}

_dskv_is_mounted() {
	{
		printf '%s\n' "$1"
		command mount 2> "/dev/null" || true
	} | _dsk_py device is-mounted
}

_dskv_adb_connected() {
	{
		command adb devices 2> "/dev/null" || true
	} | _dsk_py device adb-connected
}

_dskv_ssh_connect() {
	_dskv_sc_ip_var="$1"
	_dskv_sc_ip="$2"
	_dskv_sc_user="$3"
	_dskv_sc_key_var="$4"
	_dskv_sc_explicit="$5"
	_dskv_sc_key_name="$6"
	shift 6

	if [ -z "${_dskv_sc_ip}" ]; then
		_dskv_err "${_dskv_sc_ip_var} não definida (configure no Vault ou variável de ambiente)."
		unset _dskv_sc_ip_var _dskv_sc_ip _dskv_sc_user _dskv_sc_key_var _dskv_sc_explicit _dskv_sc_key_name
		return 1
	fi

	_dskv_sc_key="$(_resolve_vault_ssh_key "${_dskv_sc_explicit}" "${_dskv_sc_key_name}" || true)"
	_dskv_sc_raw=0
	if command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty; then
		_dskv_sc_raw=1
	fi

	if [ -n "${_dskv_sc_key}" ]; then
		case "${_dskv_sc_key_var}" in
			PERSONAL_SERVER_KEY) export PERSONAL_SERVER_KEY="${_dskv_sc_key}" ;;
			VENTURE_SERVER_KEY)  export VENTURE_SERVER_KEY="${_dskv_sc_key}" ;;
		esac
	fi

	_dskv_sc_rc=0
	if [ "${_dskv_sc_raw}" -eq 1 ] && [ -n "${_dskv_sc_key}" ]; then
		command ssh -o SendEnv=LC_RAW_TTY -o SetEnv=LC_RAW_TTY=1 -i "${_dskv_sc_key}" "${_dskv_sc_user}@${_dskv_sc_ip}" "$@" || _dskv_sc_rc=$?
	elif [ "${_dskv_sc_raw}" -eq 1 ]; then
		command ssh -o SendEnv=LC_RAW_TTY -o SetEnv=LC_RAW_TTY=1 "${_dskv_sc_user}@${_dskv_sc_ip}" "$@" || _dskv_sc_rc=$?
	elif [ -n "${_dskv_sc_key}" ]; then
		command ssh -i "${_dskv_sc_key}" "${_dskv_sc_user}@${_dskv_sc_ip}" "$@" || _dskv_sc_rc=$?
	else
		command ssh "${_dskv_sc_user}@${_dskv_sc_ip}" "$@" || _dskv_sc_rc=$?
	fi

	unset _dskv_sc_ip_var _dskv_sc_ip _dskv_sc_user _dskv_sc_key_var _dskv_sc_explicit _dskv_sc_key_name _dskv_sc_key _dskv_sc_raw
	return "${_dskv_sc_rc}"
}

### --------------------------------
### REMOTE SERVERS
### --------------------------------
_resolve_vault_ssh_key() {
	_dskv_key="$(_dsk_py device resolve-key -- "${1:-}" "${2:-}")" || {
		unset _dskv_key
		return 1
	}
	if [ -n "${_dskv_key}" ] && [ -f "${_dskv_key}" ]; then
		command chmod 0600 "${_dskv_key}" 2> "/dev/null" || true
		printf '%s\n' "${_dskv_key}"
		unset _dskv_key
		return 0
	fi
	unset _dskv_key
	return 1
}

personal-server() {
	_dskv_ssh_connect \
		"PERSONAL_SERVER_IP" \
		"${PERSONAL_SERVER_IP:-}" \
		"${PERSONAL_SERVER_USER:-ubuntu}" \
		"PERSONAL_SERVER_KEY" \
		"${PERSONAL_SERVER_KEY:-}" \
		"personal-server.key" \
		"$@"
}

venture-server() {
	_dskv_ssh_connect \
		"VENTURE_SERVER_IP" \
		"${VENTURE_SERVER_IP:-}" \
		"${VENTURE_SERVER_USER:-ubuntu}" \
		"VENTURE_SERVER_KEY" \
		"${VENTURE_SERVER_KEY:-}" \
		"venture-server.key" \
		"$@"
}

### --------------------------------
### MOBILE DEVICE MANAGEMENT
### --------------------------------
_find_desktop_device() {
	_dskv_fd_uid="$(_dsk_get_uid)"
	_dsk_py device find-desktop -- "${_dskv_fd_uid}" || true
	unset _dskv_fd_uid
	return 0
}

_find_kdeconnect_device() {
	command -v kdeconnect-cli > "/dev/null" 2>&1 || return 0

	_dskv_kc_s1="$(command kdeconnect-cli -a --id-only 2> "/dev/null" || true)"
	_dskv_kc_s2=""
	_dskv_kc_s3=""
	if [ -z "${_dskv_kc_s1}" ]; then
		_dskv_kc_s2="$(command kdeconnect-cli --list-available --id-only 2> "/dev/null" || true)"
	fi
	if [ -z "${_dskv_kc_s1}" ] && [ -z "${_dskv_kc_s2}" ]; then
		_dskv_kc_s3="$(command kdeconnect-cli -a 2> "/dev/null" || true)"
	fi
	_dskv_kc_dev="$(_dsk_py device parse-kde-id -- "${_dskv_kc_s1}" "${_dskv_kc_s2}" "${_dskv_kc_s3}" || true)"
	unset _dskv_kc_s1 _dskv_kc_s2 _dskv_kc_s3
	if [ -z "${_dskv_kc_dev}" ]; then
		unset _dskv_kc_dev
		return 0
	fi

	command kdeconnect-cli -d "${_dskv_kc_dev}" --mount > "/dev/null" 2>&1 || true

	_dskv_kc_mounts="$( { command mount 2> "/dev/null" || true; } | _dsk_py device kde-mounts || true )"
	_dskv_kc_nl='
'
	_dskv_kc_rest="${_dskv_kc_mounts}"
	_dskv_kc_mp=""
	while [ -n "${_dskv_kc_rest}" ]; do
		case "${_dskv_kc_rest}" in
			*"${_dskv_kc_nl}"*)
				_dskv_kc_mp="${_dskv_kc_rest%%"${_dskv_kc_nl}"*}"
				_dskv_kc_rest="${_dskv_kc_rest#*"${_dskv_kc_nl}"}"
				;;
			*)
				_dskv_kc_mp="${_dskv_kc_rest}"
				_dskv_kc_rest=""
				;;
		esac
		if [ -n "${_dskv_kc_mp}" ] && [ -d "${_dskv_kc_mp}" ]; then
			printf '%s\n' "${_dskv_kc_mp}"
			unset _dskv_kc_dev _dskv_kc_mounts _dskv_kc_nl _dskv_kc_rest _dskv_kc_mp
			return 0
		fi
	done
	unset _dskv_kc_mounts _dskv_kc_nl _dskv_kc_rest _dskv_kc_mp

	_dskv_kc_uid="$(_dsk_get_uid)"
	_dsk_py device find-kde-dir -- "${_dskv_kc_uid}" "${_dskv_kc_dev}" || true
	unset _dskv_kc_uid _dskv_kc_dev
	return 0
}

_open_file_manager() {
	[ -n "${1:-}" ] || return 0
	if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
		return 0
	fi

	_dskv_info "Abrindo gerenciador de arquivos..."
	if [ -n "${FILEMANAGER:-}" ] && command -v "${FILEMANAGER}" > "/dev/null" 2>&1; then
		(command nohup "${FILEMANAGER}" "$1" < "/dev/null" > "/dev/null" 2>&1 &)
		return 0
	fi

	for _dskv_opener in xdg-open gio nautilus dolphin thunar nemo caja pcmanfm-qt pcmanfm; do
		if command -v "${_dskv_opener}" > "/dev/null" 2>&1; then
			if [ "${_dskv_opener}" = "gio" ]; then
				(command nohup gio open "$1" < "/dev/null" > "/dev/null" 2>&1 &)
			else
				(command nohup "${_dskv_opener}" "$1" < "/dev/null" > "/dev/null" 2>&1 &)
			fi
			unset _dskv_opener
			return 0
		fi
	done
	unset _dskv_opener
}

mount-device() {
	_dskv_md_target="${HOME}/Device"
	if [ -L "${_dskv_md_target}" ]; then
		_dskv_md_link="$(command readlink "${_dskv_md_target}" 2> "/dev/null" || true)"
		_dskv_info "Dispositivo já está acessível em ~/Device (vinculado a ${_dskv_md_link})."
		_open_file_manager "${_dskv_md_target}"
		unset _dskv_md_target _dskv_md_link
		return 0
	fi
	if _dskv_is_mounted "${_dskv_md_target}"; then
		_dskv_info "Dispositivo já está montado em ~/Device."
		_open_file_manager "${_dskv_md_target}"
		unset _dskv_md_target
		return 0
	fi

	_dskv_md_dir="$(_find_desktop_device || true)"
	if [ -z "${_dskv_md_dir}" ]; then
		_dskv_md_dir="$(_find_kdeconnect_device || true)"
	fi

	if [ -n "${_dskv_md_dir}" ]; then
		if [ -d "${_dskv_md_dir}/storage/emulated/0" ]; then
			_dskv_md_dir="${_dskv_md_dir}/storage/emulated/0"
		elif [ -d "${_dskv_md_dir}/sdcard" ]; then
			_dskv_md_dir="${_dskv_md_dir}/sdcard"
		fi
		[ -d "${_dskv_md_target}" ] && [ ! -L "${_dskv_md_target}" ] && command rmdir "${_dskv_md_target}" 2> "/dev/null" || true
		command ln -sfn "${_dskv_md_dir}" "${_dskv_md_target}"
		_dskv_ok "Dispositivo conectado via KDE/GNOME e vinculado a ~/Device!"
		_open_file_manager "${_dskv_md_target}"
		unset _dskv_md_target _dskv_md_dir
		return 0
	fi
	unset _dskv_md_dir

	if command -v adbfs > "/dev/null" 2>&1 && _dskv_adb_connected; then
		command mkdir -p "${_dskv_md_target}"
		_dskv_step "Montando dispositivo Android via ADB em ~/Device..."
		_dskv_md_uid="$(_dsk_get_uid)"
		_dskv_md_gid="$(command id -g 2> "/dev/null" || printf '1000')"
		if adbfs "${_dskv_md_target}" > "/dev/null" 2>&1 || _dskv_as_root adbfs -o "allow_other,uid=${_dskv_md_uid},gid=${_dskv_md_gid}" "${_dskv_md_target}" > "/dev/null" 2>&1; then
			_dskv_ok "Dispositivo Android montado com sucesso em ~/Device via ADB!"
			_open_file_manager "${_dskv_md_target}"
			unset _dskv_md_target _dskv_md_uid _dskv_md_gid
			return 0
		fi
		unset _dskv_md_uid _dskv_md_gid
	fi

	[ -d "${_dskv_md_target}" ] && [ ! -L "${_dskv_md_target}" ] && command rmdir "${_dskv_md_target}" 2> "/dev/null" || true
	_dskv_err "Nenhum dispositivo encontrado via KDE/GNOME (MTP/GSConnect), KDE Connect ou ADB."
	_dskv_info "Conecte via cabo USB (MTP/ADB) ou sem fio (KDE Connect / GSConnect)."
	unset _dskv_md_target
	return 1
}

_unmount_target() {
	if [ "$(_dsk_get_os)" = "freebsd" ]; then
		command umount "$1" 2> "/dev/null" || _dskv_as_root umount "$1" 2> "/dev/null" || true
	else
		command fusermount3 -u "$1" 2> "/dev/null" || \
			command fusermount -u "$1" 2> "/dev/null" || \
			command umount "$1" 2> "/dev/null" || \
			_dskv_as_root umount "$1" 2> "/dev/null" || true
	fi
}

umount-device() {
	_dskv_ud_target="${HOME}/Device"
	if [ -L "${_dskv_ud_target}" ]; then
		command rm -f "${_dskv_ud_target}"
		_dskv_ok "Vínculo ~/Device removido com sucesso."
		unset _dskv_ud_target
		return 0
	fi

	if ! _dskv_is_mounted "${_dskv_ud_target}"; then
		if [ -d "${_dskv_ud_target}" ]; then
			if command rmdir "${_dskv_ud_target}" 2> "/dev/null"; then
				_dskv_info "Diretório não utilizado ~/Device foi removido."
			fi
		fi
		_dskv_info "O diretório ~/Device não está montado."
		unset _dskv_ud_target
		return 0
	fi

	_dskv_step "Desmontando ~/Device com segurança..."
	if command -v kdeconnect-cli > "/dev/null" 2>&1; then
		_dskv_ud_dev="$(command kdeconnect-cli -a --id-only 2> "/dev/null" | command head -n 1 || true)"
		if [ -n "${_dskv_ud_dev}" ]; then
			command kdeconnect-cli -d "${_dskv_ud_dev}" --unmount > "/dev/null" 2>&1 || true
		fi
		unset _dskv_ud_dev
	fi

	_unmount_target "${_dskv_ud_target}"

	if ! _dskv_is_mounted "${_dskv_ud_target}"; then
		[ -d "${_dskv_ud_target}" ] && command rmdir "${_dskv_ud_target}" 2> "/dev/null" || true
		_dskv_ok "Dispositivo desmontado e pasta ~/Device removida com sucesso."
		unset _dskv_ud_target
		return 0
	fi

	_dskv_err "Não foi possível desmontar ~/Device. Verifique processos abertos no diretório."
	unset _dskv_ud_target
	return 1
}

alias mntdev="mount-device"
alias mdev="mount-device"
alias umntdev="umount-device"
alias umdev="umount-device"
alias unmount-device="umount-device"

if ! command -v udev > "/dev/null" 2>&1; then
	alias udev="umount-device"
fi
