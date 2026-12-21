# ----------------------------------------------------------------
# Library: Desktop Editors, Applications & Smart File Opener
# ----------------------------------------------------------------

### --------------------------------
### INTERNAL APPS HELPERS
### --------------------------------
_dska_has_bin() {
	if command -v _has_bin > "/dev/null" 2>&1; then
		_has_bin "$1"
	else
		command -v "$1" > "/dev/null" 2>&1
	fi
}

_dska_err() {
	if command -v _ui_err > "/dev/null" 2>&1; then
		_ui_err "$@"
	else
		printf 'ERRO: %s\n' "$*" >&2
	fi
}

_dska_warn() {
	if command -v _ui_warn > "/dev/null" 2>&1; then
		_ui_warn "$@"
	else
		printf '%s\n' "$*" >&2
	fi
}

_dska_get_os() {
	if [ -n "${_DETECTED_OS:-}" ]; then
		printf '%s\n' "${_DETECTED_OS}"
		return 0
	fi
	if command -v _dsk_get_os > "/dev/null" 2>&1; then
		_dsk_get_os
		return 0
	fi
	if command -v _detect_os > "/dev/null" 2>&1; then
		_detect_os
		return 0
	fi
	case "$(command uname -s 2> "/dev/null" || printf 'unknown')" in
		Linux*)                     printf 'linux\n' ;;
		FreeBSD*)                   printf 'freebsd\n' ;;
		OpenBSD*)                   printf 'openbsd\n' ;;
		NetBSD*)                    printf 'netbsd\n' ;;
		Darwin*)                    printf 'macos\n' ;;
		SunOS*)                     printf 'illumos\n' ;;
		MINGW*|MSYS*|CYGWIN*|*_NT*) printf 'windows\n' ;;
		*)                          printf 'unknown\n' ;;
	esac
}

_dska_is_headless_raw_tty() {
	[ -t 0 ] && [ -t 1 ] && command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty && [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]
}

_dska_ensure_bridge() {
	if [ -n "${_SHELL_DESKTOP_COMMON_LOADED:-}" ] && command -v _dsk_py > "/dev/null" 2>&1; then
		return 0
	fi
	if command -v _shell_load_desktop_module > "/dev/null" 2>&1; then
		if _shell_load_desktop_module "common.sh"; then
			return 0
		fi
	fi
	for _dska_bc in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/desktop/common.sh}" \
		"${_repo:+${_repo}/library/desktop/common.sh}" \
		"/usr/local/share/shell/library/desktop/common.sh" \
		"${HOME:+${HOME}/.local/share/shell/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.config/shell/library/desktop/common.sh}" \
		"${HOME:+${HOME}/.shell/library/desktop/common.sh}" \
		"./library/desktop/common.sh"; do
		if [ -n "${_dska_bc}" ] && [ -f "${_dska_bc}" ]; then
			# shellcheck disable=SC2034
			_DSK_DIR="$(cd "${_dska_bc%/common.sh}" 2> "/dev/null" && pwd || printf '%s' "${_dska_bc%/common.sh}")"
			. "${_dska_bc}"
			unset _dska_bc
			return 0
		fi
	done
	unset _dska_bc
	_dska_err "Ponte 'library/desktop/common.sh' não encontrada."
	return 1
}

### --------------------------------
### TERMINAL EDITORS
### --------------------------------
_restore_tty_cursor() {
	[ -n "${INSIDE_EMACS:-}" ] && return 0
	if [ -t 0 ]; then
		if command -v python3 > "/dev/null" 2>&1; then
			python3 -B -c 'import sys, termios; termios.tcflush(sys.stdin.fileno(), termios.TCIFLUSH)' 2> "/dev/null" || true
		fi
		command -v stty > "/dev/null" 2>&1 && stty sane 2> "/dev/null" || true
	fi
	if [ -t 1 ]; then
		case "${TERM:-}" in
			""|dumb|unknown) return 0 ;;
		esac
		# shellcheck disable=SC3003
		_dska_esc=$'\e'
		if [ "${#_dska_esc}" -ne 1 ]; then
			_dska_esc="$(printf '\x1b')"
		fi
		if [ "${#_dska_esc}" -ne 1 ]; then
			_dska_esc="$(command awk 'BEGIN { printf "%c", 27 }' 2> "/dev/null" || true)"
		fi
		if command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty; then
			if [ "${TERM:-}" = "linux" ] && [ "$(_dska_get_os)" = "linux" ]; then
				printf '%s%%G%s[?16;238;0c' "${_dska_esc}" "${_dska_esc}"
			fi
		else
			printf '%s[1 q%s]112\a%s]112%s\\' "${_dska_esc}" "${_dska_esc}" "${_dska_esc}" "${_dska_esc}"
		fi
		unset _dska_esc
	fi
}

nvim() {
	_dska_has_bin "nvim" || { _dska_err "nvim not found."; return 127; }
	_dska_rc=0
	command nvim "$@" || _dska_rc=$?
	_restore_tty_cursor
	return "${_dska_rc}"
}

hx() {
	_dska_has_bin "hx" || { _dska_err "hx not found."; return 127; }
	_dska_rc=0
	if [ -t 0 ] && [ -t 1 ] && command -v _is_raw_tty > "/dev/null" 2>&1 && _is_raw_tty; then
		_dska_tty_cfg="${XDG_CONFIG_HOME:-${HOME}/.config}/helix/config-tty.toml"
		if [ -f "${_dska_tty_cfg}" ]; then
			command hx -c "${_dska_tty_cfg}" "$@" || _dska_rc=$?
		else
			command hx "$@" || _dska_rc=$?
		fi
		unset _dska_tty_cfg
	else
		command hx "$@" || _dska_rc=$?
	fi
	_restore_tty_cursor
	return "${_dska_rc}"
}

open-helix() {
	if [ "$#" -eq 0 ]; then
		hx .
	else
		hx "$@"
	fi
}
alias open-hx="open-helix"
alias oh="open-helix"
alias h="open-helix"

micro() {
	_dska_has_bin "micro" || { _dska_err "micro not found."; return 127; }
	_dska_rc=0
	command micro "$@" || _dska_rc=$?
	_restore_tty_cursor
	return "${_dska_rc}"
}

### --------------------------------
### GUI EDITORS
### --------------------------------
open-kate() {
	command -v kate > "/dev/null" 2>&1 || { _dska_err "kate not found."; return 127; }
	if [ "$#" -eq 0 ]; then
		(command nohup kate . < "/dev/null" > "/dev/null" 2>&1 &)
	else
		(command nohup kate "$@" < "/dev/null" > "/dev/null" 2>&1 &)
	fi
}
alias ok="open-kate"

open-geany() {
	command -v geany > "/dev/null" 2>&1 || { _dska_err "geany not found."; return 127; }
	if [ "$#" -eq 0 ]; then
		(command nohup geany . < "/dev/null" > "/dev/null" 2>&1 &)
	else
		(command nohup geany "$@" < "/dev/null" > "/dev/null" 2>&1 &)
	fi
}
alias og="open-geany"

open-code() {
	_dska_bin=""
	if command -v vscode > "/dev/null" 2>&1; then
		_dska_bin="vscode"
	elif command -v code > "/dev/null" 2>&1; then
		_dska_bin="code"
	fi
	if [ -z "${_dska_bin}" ]; then
		unset _dska_bin
		_dska_err "Neither 'vscode' nor 'code' found."
		return 127
	fi
	_dska_rc=0
	if [ "$#" -eq 0 ]; then
		command "${_dska_bin}" . || _dska_rc=$?
	else
		command "${_dska_bin}" "$@" || _dska_rc=$?
	fi
	unset _dska_bin
	return "${_dska_rc}"
}
alias oc="open-code"

open-codium() {
	command -v codium > "/dev/null" 2>&1 || { _dska_err "codium not found."; return 127; }
	if [ "$#" -eq 0 ]; then
		command codium .
	else
		command codium "$@"
	fi
}
alias ocm="open-codium"

open-antigravity() {
	command -v antigravity-ide > "/dev/null" 2>&1 || { _dska_err "antigravity-ide not found."; return 127; }
	if [ "$#" -eq 0 ]; then
		command antigravity-ide .
	else
		command antigravity-ide "$@"
	fi
}
alias open-ant="open-antigravity"
alias oa="open-antigravity"
alias ant="antigravity-ide"

open-zed() {
	command -v zed > "/dev/null" 2>&1 || { _dska_err "zed not found."; return 127; }
	if [ "$#" -eq 0 ]; then
		command zed .
	else
		command zed "$@"
	fi
}
alias oz="open-zed"

### --------------------------------
### DESKTOP APPLICATIONS
### --------------------------------
open-vlc() {
	command -v vlc > "/dev/null" 2>&1 || { _dska_err "vlc not found."; return 127; }
	if _dska_is_headless_raw_tty && command -v graphical_launcher > "/dev/null" 2>&1; then
		graphical_launcher vlc "$@"
		return $?
	fi
	(command nohup vlc "$@" < "/dev/null" > "/dev/null" 2>&1 &)
}
alias ov="open-vlc"

open-mpv() {
	command -v mpv > "/dev/null" 2>&1 || { _dska_err "mpv not found."; return 127; }
	if _dska_is_headless_raw_tty && command -v graphical_launcher > "/dev/null" 2>&1; then
		graphical_launcher mpv "$@"
		return $?
	fi
	command mpv "$@"
}
alias om="open-mpv"

open-wireshark() {
	command -v wireshark > "/dev/null" 2>&1 || { _dska_err "wireshark not found."; return 127; }
	(command nohup wireshark "$@" < "/dev/null" > "/dev/null" 2>&1 &)
}
alias open-shark="open-wireshark"
alias os="open-wireshark"

open-firefox() {
	command -v firefox > "/dev/null" 2>&1 || { _dska_err "firefox not found."; return 127; }
	(command nohup firefox "$@" < "/dev/null" > "/dev/null" 2>&1 &)
}
alias of="open-firefox"

open-browser() {
	_dska_browser=""
	_dska_os=""
	for _dska_cand in google-chrome google-chrome-stable brave-browser brave chromium chromium-browser; do
		if command -v "${_dska_cand}" > "/dev/null" 2>&1; then
			_dska_browser="${_dska_cand}"
			break
		fi
	done
	unset _dska_cand
	if [ -z "${_dska_browser}" ]; then
		_dska_os="$(_dska_get_os)"
		if [ "${_dska_os}" = "freebsd" ] && command -v chrome > "/dev/null" 2>&1; then
			_dska_browser="chrome"
		elif command -v microsoft-edge > "/dev/null" 2>&1; then
			_dska_browser="microsoft-edge"
		elif command -v firefox > "/dev/null" 2>&1; then
			_dska_browser="firefox"
		elif [ "${_dska_os}" = "macos" ]; then
			unset _dska_browser _dska_os
			if [ "$#" -eq 0 ]; then
				command open -a Safari
			else
				command open -a Safari "$@"
			fi
			return $?
		fi
	fi
	unset _dska_os
	if [ -z "${_dska_browser}" ]; then
		unset _dska_browser
		_dska_err "No supported web browser found."
		return 127
	fi
	(command nohup "${_dska_browser}" "$@" < "/dev/null" > "/dev/null" 2>&1 &)
	unset _dska_browser
}
alias open-web="open-browser"
alias ow="open-browser"

open-onlyoffice() {
	_dska_bin=""
	if command -v onlyoffice-desktopeditors > "/dev/null" 2>&1; then
		_dska_bin="onlyoffice-desktopeditors"
	elif command -v desktopeditors > "/dev/null" 2>&1; then
		_dska_bin="desktopeditors"
	fi
	if [ -z "${_dska_bin}" ]; then
		unset _dska_bin
		_dska_err "OnlyOffice not found."
		return 127
	fi
	(command nohup "${_dska_bin}" "$@" < "/dev/null" > "/dev/null" 2>&1 &)
	unset _dska_bin
}
alias oo="open-onlyoffice"

open-libreoffice() {
	_dska_bin=""
	if command -v libreoffice > "/dev/null" 2>&1; then
		_dska_bin="libreoffice"
	elif command -v soffice > "/dev/null" 2>&1; then
		_dska_bin="soffice"
	fi
	if [ -z "${_dska_bin}" ]; then
		unset _dska_bin
		_dska_err "LibreOffice not found."
		return 127
	fi
	(command env SAL_USE_VCLPLUGIN=gtk3 nohup "${_dska_bin}" "$@" < "/dev/null" > "/dev/null" 2>&1 &)
	unset _dska_bin
}
alias ol="open-libreoffice"

open-terminal() {
	_dska_term=""
	for _dska_cand in konsole kgx gnome-terminal xfce4-terminal foot alacritty kitty wezterm xterm; do
		if command -v "${_dska_cand}" > "/dev/null" 2>&1; then
			_dska_term="${_dska_cand}"
			break
		fi
	done
	unset _dska_cand
	if [ -z "${_dska_term}" ]; then
		unset _dska_term
		_dska_err "No supported terminal found."
		return 127
	fi
	(command nohup "${_dska_term}" "$@" < "/dev/null" > "/dev/null" 2>&1 &)
	unset _dska_term
}
alias ot="open-terminal"

open-thunderbird() {
	command -v thunderbird > "/dev/null" 2>&1 || { _dska_err "thunderbird not found."; return 127; }
	(command nohup thunderbird "$@" < "/dev/null" > "/dev/null" 2>&1 &)
}
alias open-mail="open-thunderbird"
alias omail="open-thunderbird"
alias oth="open-thunderbird"

### --------------------------------
### FILE OPENER
### --------------------------------
unalias open o > "/dev/null" 2>&1 || true

open-smart() {
	if [ "$#" -eq 0 ]; then
		_dska_warn "Uso: o <arquivo|diretório|url>"
		return 1
	fi
	_dska_ensure_bridge || return 1

	_dska_os_name="$(_dsk_get_os)"
	_dska_avail="$(_dsk_collect_bins cygstart wslview explorer.exe wslpath xdg-open gio)"
	_dska_plan="$(_dsk_py apps plan -- "${_dska_os_name}" "${_dska_avail}" "$@")" || {
		unset _dska_os_name _dska_avail _dska_plan
		return 1
	}
	unset _dska_os_name _dska_avail

	_dska_tokens="$(printf '%s\n' "${_dska_plan}" | command tr -d '\r' | command tr '\n' ' ')"
	unset _dska_plan
	_dska_opener="${_dska_tokens%% *}"
	_dska_tokens="${_dska_tokens#* }"
	_dska_rc=0

	for _dska_target in "$@"; do
		_dska_route="${_dska_tokens%% *}"
		_dska_tokens="${_dska_tokens#* }"
		_dska_try_ec=0
		_dska_try_gui=0
		case "${_dska_route}" in
			emacs-both)   _dska_try_ec=1; _dska_try_gui=1 ;;
			emacs-ext)    _dska_try_ec=1; _dska_try_gui=1 ;;
			emacs-inside) _dska_try_ec=1 ;;
		esac

		if [ "${_dska_try_ec}" -eq 1 ] && _dska_has_bin "emacsclient"; then
			if [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ] || [ -n "${INSIDE_EMACS:-}" ]; then
				if command -v _emacs_ensure_healthy_daemon > "/dev/null" 2>&1; then
					_emacs_ensure_healthy_daemon > "/dev/null" 2>&1 || true
				fi
			fi
			_dska_sock=""
			if command -v _emacs_live_socket > "/dev/null" 2>&1; then
				_dska_sock="$(_emacs_live_socket 2> "/dev/null" || true)"
			fi
			if [ -n "${_dska_sock}" ]; then
				if [ -n "${INSIDE_EMACS:-}" ]; then
					command emacsclient -s "${_dska_sock}" -n "${_dska_target}" || _dska_rc=$?
				else
					command emacsclient -s "${_dska_sock}" --create-frame -n "${_dska_target}" || _dska_rc=$?
				fi
				continue
			fi
		fi

		if [ "${_dska_try_gui}" -eq 1 ] && { [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; } && _dska_has_bin "emacs"; then
			(command nohup emacs "${_dska_target}" < "/dev/null" > "/dev/null" 2>&1 &)
			continue
		fi

		case "${_dska_opener}" in
			open)         (command nohup open "${_dska_target}" < "/dev/null" > "/dev/null" 2>&1 &) ;;
			cygstart)     (command nohup cygstart "${_dska_target}" < "/dev/null" > "/dev/null" 2>&1 &) ;;
			wslview)      (command nohup wslview "${_dska_target}" < "/dev/null" > "/dev/null" 2>&1 &) ;;
			explorer-wsl) (command nohup explorer.exe "$(command wslpath -w "${_dska_target}")" < "/dev/null" > "/dev/null" 2>&1 &) ;;
			explorer)     (command nohup explorer.exe "${_dska_target}" < "/dev/null" > "/dev/null" 2>&1 &) ;;
			xdg-open)     (command nohup xdg-open "${_dska_target}" < "/dev/null" > "/dev/null" 2>&1 &) ;;
			gio)          (command nohup gio open "${_dska_target}" < "/dev/null" > "/dev/null" 2>&1 &) ;;
			*)
				_dska_err "No supported file opener found."
				_dska_rc=127
				;;
		esac
	done

	unset _dska_tokens _dska_opener _dska_target _dska_route _dska_try_ec _dska_try_gui _dska_sock
	return "${_dska_rc}"
}

open() {
	open-smart "$@"
}

o() {
	open-smart "$@"
}
