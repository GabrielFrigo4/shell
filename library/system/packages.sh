# ----------------------------------------------------------------
# Library: Cross-Platform System Package Updaters
# ----------------------------------------------------------------

### --------------------------------
### SYSTEM BRIDGE GUARD
### --------------------------------
if ! command -v _sys_py > "/dev/null" 2>&1; then
	for _sys_common_cand in \
		"${SHELL_REPO_DIR:+${SHELL_REPO_DIR}/library/system/common.sh}" \
		"${_repo:+${_repo}/library/system/common.sh}" \
		"/usr/local/share/shell/library/system/common.sh" \
		"${HOME:+${HOME}/.local/share/shell/library/system/common.sh}" \
		"${HOME:+${HOME}/.config/shell/library/system/common.sh}" \
		"${HOME:+${HOME}/.shell/library/system/common.sh}" \
		"./library/system/common.sh"; do
		if [ -n "${_sys_common_cand}" ] && [ -f "${_sys_common_cand}" ]; then
			_SYS_DIR="$(cd "${_sys_common_cand%/common.sh}" 2> "/dev/null" && pwd || printf '%s' "${_sys_common_cand%/common.sh}")"
			. "${_sys_common_cand}"
			break
		fi
	done
	unset _sys_common_cand
fi

### --------------------------------
### PACKAGE MANAGERS
### --------------------------------
update-pacman() {
	if ! command -v pacman > "/dev/null" 2>&1; then
		_ui_err "pacman não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via pacman..."
	if [ "$(_sys_get_os)" = "windows" ]; then
		command pacman --noconfirm -Syu "$@" || return $?
		_sys_pacman_remove_orphans 1 || true
	else
		_as_root pacman --noconfirm -Syu "$@" || return $?
		_sys_pacman_remove_orphans 1 || true
		if command -v paccache > "/dev/null" 2>&1; then
			_as_root paccache -r > "/dev/null" 2>&1 || true
		fi
	fi
}

update-apt() {
	if ! command -v apt > "/dev/null" 2>&1; then
		_ui_err "apt não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via apt..."
	_as_root apt update && _as_root apt full-upgrade --yes "$@" || return $?
	_as_root apt autoremove --yes > "/dev/null" 2>&1 || true
	_as_root apt clean > "/dev/null" 2>&1 || true
}

update-dnf() {
	if ! command -v dnf > "/dev/null" 2>&1; then
		_ui_err "dnf não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via dnf..."
	_as_root dnf upgrade --assumeyes "$@" || return $?
	_as_root dnf autoremove --assumeyes > "/dev/null" 2>&1 || true
	_as_root dnf clean packages > "/dev/null" 2>&1 || true
}

update-zypper() {
	if ! command -v zypper > "/dev/null" 2>&1; then
		_ui_err "zypper não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via zypper..."
	_as_root zypper --non-interactive update "$@"
}

update-xbps() {
	if ! command -v xbps-install > "/dev/null" 2>&1; then
		_ui_err "xbps-install não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via xbps..."
	_as_root xbps-install --yes -Su "$@" || return $?
	_as_root xbps-remove --yes --remove-orphans --clean-cache > "/dev/null" 2>&1 || true
}

update-apk() {
	if ! command -v apk > "/dev/null" 2>&1; then
		_ui_err "apk não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via apk..."
	_as_root apk update && _as_root apk upgrade "$@" || return $?
	_as_root apk cache clean > "/dev/null" 2>&1 || true
}

update-pkg() {
	if ! command -v pkg > "/dev/null" 2>&1; then
		_ui_err "pkg não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via pkg (FreeBSD)..."
	_as_root pkg update && _as_root pkg upgrade -U --yes "$@" || return $?
	_as_root pkg autoremove --yes > "/dev/null" 2>&1 || true
	_as_root pkg clean --yes > "/dev/null" 2>&1 || true
}

update-aur() {
	if command -v paru > "/dev/null" 2>&1; then
		_ui_step "Executando atualização de pacotes AUR via paru..."
		command paru --noconfirm -Syu "$@"
	elif command -v yay > "/dev/null" 2>&1; then
		_ui_step "Executando atualização de pacotes AUR via yay..."
		command yay --noconfirm -Syu "$@"
	else
		_ui_err "Nenhum helper AUR ('paru' ou 'yay') encontrado no sistema."
		return 127
	fi
}

_flatpak_has_refs() {
	command flatpak list "$1" --columns=ref 2> "/dev/null" | grep -q .
}

_flatpak_system_exec() {
	_fpks_xdg="$(_sys_append_colon_path "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" "/var/lib/flatpak/exports/share")"
	_fpks_lang="${LC_ALL:-${LC_CTYPE:-${LANG:-C.UTF-8}}}"
	_fpks_rc=0
	_as_root env "XDG_DATA_DIRS=${_fpks_xdg}" "LANG=${_fpks_lang}" "LC_CTYPE=${_fpks_lang}" sh -c 'exec flatpak "$@" < "/dev/null"' _ "$@" || _fpks_rc=$?
	unset _fpks_xdg _fpks_lang
	return "${_fpks_rc}"
}

_flatpak_prune_scope() {
	_fpkp_scope="$1"
	if ! _flatpak_has_refs "${_fpkp_scope}"; then
		unset _fpkp_scope
		return 0
	fi
	if [ "${_fpkp_scope}" = "--system" ]; then
		_flatpak_system_exec --system uninstall --unused --assumeyes --noninteractive > "/dev/null" 2>&1 || true
	else
		command flatpak --user uninstall --unused --assumeyes --noninteractive > "/dev/null" 2>&1 || true
	fi
	unset _fpkp_scope
}

_flatpak_prune_unused() {
	if ! command -v flatpak > "/dev/null" 2>&1; then
		return 0
	fi
	_flatpak_prune_scope --system
	_flatpak_prune_scope --user
}

update-flatpak() {
	if ! command -v flatpak > "/dev/null" 2>&1; then
		_ui_err "flatpak não encontrado no sistema."
		return 127
	fi
	_fpku_arg=""
	_fpku_scope=""
	_fpku_has_ni=0
	_fpku_rc=0
	for _fpku_arg in "$@"; do
		case "${_fpku_arg}" in
			--user) _fpku_scope="user" ;;
			--system) _fpku_scope="system" ;;
			--noninteractive) _fpku_has_ni=1 ;;
		esac
	done
	if [ "${_fpku_has_ni}" -eq 0 ] && { [ ! -t 0 ] || [ ! -t 1 ]; }; then
		set -- "$@" --noninteractive
	fi
	unset _fpku_arg _fpku_has_ni
	if [ "${_fpku_scope}" = "user" ]; then
		unset _fpku_scope _fpku_rc
		_ui_step "Executando atualização de pacotes via Flatpak (--user)..."
		command flatpak update --assumeyes "$@" < "/dev/null" || return $?
		_flatpak_prune_scope --user
		return 0
	fi
	if [ "${_fpku_scope}" = "system" ]; then
		unset _fpku_scope _fpku_rc
		_ui_step "Executando atualização de pacotes via Flatpak (--system)..."
		_flatpak_system_exec update --assumeyes "$@" || return $?
		_flatpak_prune_scope --system
		return 0
	fi
	unset _fpku_scope
	_ui_step "Executando atualização de pacotes via Flatpak..."
	if _flatpak_has_refs --system; then
		_flatpak_system_exec --system update --assumeyes "$@" || _fpku_rc=$?
		_flatpak_prune_scope --system
	fi
	if _flatpak_has_refs --user; then
		command flatpak --user update --assumeyes "$@" < "/dev/null" || _fpku_rc=$?
		_flatpak_prune_scope --user
	fi
	return "${_fpku_rc}"
}

update-snap() {
	if ! command -v snap > "/dev/null" 2>&1; then
		_ui_err "snap não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via Snap..."
	_as_root snap refresh "$@"
}

update-pkg-add() {
	if ! command -v pkg_add > "/dev/null" 2>&1; then
		_ui_err "pkg_add não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via pkg_add (OpenBSD)..."
	if command -v syspatch > "/dev/null" 2>&1; then
		_as_root syspatch || return $?
	fi
	_as_root pkg_add -u "$@" || return $?
	if command -v pkg_delete > "/dev/null" 2>&1; then
		_as_root pkg_delete -a > "/dev/null" 2>&1 || true
	fi
}

update-pkgin() {
	if ! command -v pkgin > "/dev/null" 2>&1; then
		_ui_err "pkgin não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via pkgin..."
	_as_root pkgin -y update && _as_root pkgin -y upgrade "$@" || return $?
	_as_root pkgin -y autoremove > "/dev/null" 2>&1 || true
	_as_root pkgin -y clean > "/dev/null" 2>&1 || true
}

update-ips() {
	if ! command -v pkg > "/dev/null" 2>&1; then
		_ui_err "pkg (IPS) não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via pkg IPS (illumos/Solaris)..."
	_as_root pkg refresh && _as_root pkg update "$@"
}

update-brew() {
	if ! command -v brew > "/dev/null" 2>&1; then
		_ui_err "brew não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via Homebrew..."
	brew update && brew upgrade "$@" || return $?
	brew cleanup --prune=all > "/dev/null" 2>&1 || true
}

update-mas() {
	if ! command -v mas > "/dev/null" 2>&1; then
		_ui_err "mas não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via Mac App Store (mas)..."
	mas upgrade "$@"
}

update-tdnf() {
	if ! command -v tdnf > "/dev/null" 2>&1; then
		_ui_err "tdnf não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via tdnf (Azure Linux / Photon)..."
	_as_root tdnf upgrade --refresh -y "$@"
}

update-guix() {
	if ! command -v guix > "/dev/null" 2>&1; then
		_ui_err "guix não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via GNU Guix..."
	guix pull && guix package -u "$@"
}

update-opkg() {
	if ! command -v opkg > "/dev/null" 2>&1; then
		_ui_err "opkg não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via opkg (OpenWrt)..."
	_as_root opkg update && _as_root opkg upgrade "$@"
}

update-emerge() {
	if ! command -v emerge > "/dev/null" 2>&1; then
		_ui_err "emerge não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via Portage emerge (Gentoo)..."
	_as_root emerge --sync && _as_root emerge -uDN @world "$@"
}

update-nix() {
	if command -v nixos-rebuild > "/dev/null" 2>&1; then
		_ui_step "Executando atualização de pacotes via nixos-rebuild (NixOS)..."
		_as_root nixos-rebuild switch --upgrade "$@"
	elif command -v nix-channel > "/dev/null" 2>&1; then
		_ui_step "Executando atualização de pacotes via Nix..."
		nix-channel --update && nix-env -u "$@"
	else
		_ui_err "nixos-rebuild ou nix-channel não encontrado no sistema."
		return 127
	fi
}

update-eopkg() {
	if ! command -v eopkg > "/dev/null" 2>&1; then
		_ui_err "eopkg não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via eopkg (Solus)..."
	_as_root eopkg upgrade "$@"
}

update-slackpkg() {
	if ! command -v slackpkg > "/dev/null" 2>&1; then
		_ui_err "slackpkg não encontrado no sistema."
		return 127
	fi
	_ui_step "Executando atualização de pacotes via slackpkg (Slackware)..."
	_as_root slackpkg update && _as_root slackpkg upgrade-all "$@"
}

### --------------------------------
### ANTIGRAVITY CLI
### --------------------------------
update-agy() {
	_agy_mode="$(_sys_parse_mode "$@")"
	if [ "${_agy_mode}" = "info" ]; then
		_shell_cmd_info "upagy"
		unset _agy_mode
		return 0
	fi
	if [ "${_agy_mode}" = "help" ]; then
		_sys_py packages help -- agy
		unset _agy_mode
		return 0
	fi

	_agy_bin=""
	if command -v _compat_resolve_bin > "/dev/null" 2>&1; then
		_agy_bin="$(_compat_resolve_bin "agy" 2> "/dev/null" || true)"
	fi
	if [ -z "${_agy_bin}" ] && command -v _resolve_bin > "/dev/null" 2>&1; then
		_agy_bin="$(_resolve_bin "agy" 2> "/dev/null" || true)"
	fi
	if [ -z "${_agy_bin}" ]; then
		if [ -n "${_SYS_PY:-}" ] || command -v python3 > "/dev/null" 2>&1; then
			_agy_bin="$(_sys_py packages resolve-agy -- "" "${HOME:-}" 2> "/dev/null" || true)"
		else
			for _agy_cand in "/usr/local/bin/agy" "${HOME:-}/.gemini/antigravity-cli/bin/agy" "${HOME:-}/.local/bin/agy"; do
				if [ -f "${_agy_cand}" ] && [ -x "${_agy_cand}" ]; then
					_agy_bin="${_agy_cand}"
					break
				fi
			done
			unset _agy_cand
		fi
	fi

	if [ -z "${_agy_bin}" ] || [ ! -x "${_agy_bin}" ]; then
		_ui_err "Antigravity CLI (agy) não encontrado no sistema."
		unset _agy_mode _agy_bin
		return 127
	fi

	_agy_os="$(_sys_get_os)"
	_agy_dir="${_agy_bin%/*}"
	if [ -z "${_agy_dir}" ]; then
		_agy_dir="/"
	fi
	_agy_need_root=0
	if _sys_needs_root "${_agy_bin}" "${_agy_dir}"; then
		_agy_need_root=1
	fi
	unset _agy_dir
	_agy_godebug="${COMPAT_GODEBUG:-netdns=go,asyncpreemptoff=1}"

	if [ "${_agy_mode}" = "status" ]; then
		if [ "${_agy_os}" = "freebsd" ]; then
			_agy_ver="$(env "GODEBUG=${_agy_godebug}" "${_agy_bin}" --version 2> "/dev/null" | head -n 1 || true)"
		else
			_agy_ver="$("${_agy_bin}" --version 2> "/dev/null" | head -n 1 || true)"
		fi
		_ui_ok "Antigravity CLI (agy): ${_agy_ver:-versão desconhecida} (${_agy_bin})"
		unset _agy_mode _agy_bin _agy_os _agy_need_root _agy_godebug _agy_ver
		return 0
	fi
	if [ "${_agy_mode}" = "dry-run" ]; then
		if [ "${_agy_need_root}" -eq 1 ]; then
			_ui_sub "[DRY-RUN] $(_sys_get_escalator) ${_agy_bin} update"
		else
			_ui_sub "[DRY-RUN] ${_agy_bin} update"
		fi
		unset _agy_mode _agy_bin _agy_os _agy_need_root _agy_godebug
		return 0
	fi

	_ui_step "Atualizando Antigravity CLI (${_agy_bin})..."
	_agy_rc=0
	if [ "${_agy_os}" = "freebsd" ]; then
		if [ "${_agy_need_root}" -eq 1 ]; then
			_as_root env "GODEBUG=${_agy_godebug}" "${_agy_bin}" update || _agy_rc=$?
		else
			env "GODEBUG=${_agy_godebug}" "${_agy_bin}" update || _agy_rc=$?
		fi
	else
		if [ "${_agy_need_root}" -eq 1 ]; then
			_as_root "${_agy_bin}" update || _agy_rc=$?
		else
			"${_agy_bin}" update || _agy_rc=$?
		fi
	fi
	unset _agy_mode _agy_bin _agy_os _agy_need_root _agy_godebug

	if [ "${_agy_rc}" -ne 0 ]; then
		_ui_err "Falha ao atualizar Antigravity CLI (código ${_agy_rc})."
		return "${_agy_rc}"
	fi
	_ui_ok "Antigravity CLI (agy) atualizado com sucesso!"
}

### --------------------------------
### UPDATE SYSTEM
### --------------------------------
_usys_run_status() {
	_usys_sub="[status] $1"
	_ui_sub "${_usys_sub}"
	unset _usys_sub
	case "$1" in
		pacman)   command pacman -Qu 2> "/dev/null" || true ;;
		apt)      command apt list --upgradable 2> "/dev/null" || true ;;
		dnf)      command dnf check-upgrade 2> "/dev/null" || true ;;
		tdnf)     command tdnf check-update 2> "/dev/null" || true ;;
		zypper)   command zypper --non-interactive list-updates 2> "/dev/null" || true ;;
		xbps)     command xbps-install -Sun 2> "/dev/null" || true ;;
		apk)      command apk version -l "<" 2> "/dev/null" || true ;;
		pkg)      command pkg upgrade -n 2> "/dev/null" || true ;;
		pkg-add)  command pkg_add -un 2> "/dev/null" || true ;;
		pkgin)    command pkgin -n upgrade 2> "/dev/null" || true ;;
		ips)      command pkg update -n 2> "/dev/null" || true ;;
		brew)     command brew outdated 2> "/dev/null" || true ;;
		emerge)   command emerge -puDN @world 2> "/dev/null" || true ;;
		*)        ;;
	esac
}

update-system() {
	_usys_mode="update"
	_usys_pbranch=""
	_usys_extra=""
	if [ "$#" -gt 0 ]; then
		_sys_py_eval packages filter-args -- _usys "$@" || {
			unset _usys_mode _usys_pbranch _usys_extra
			return 1
		}
	fi
	if [ "${_usys_mode}" = "info" ]; then
		_shell_cmd_info "upsys"
		unset _usys_mode _usys_pbranch _usys_extra
		return 0
	fi
	if [ "${_usys_mode}" = "help" ]; then
		_sys_py packages help -- system
		unset _usys_mode _usys_pbranch _usys_extra
		return 0
	fi

	_ui_step "Atualizando pacotes do sistema operacional..."
	_usys_family="$(_sys_get_distro_family)"
	_usys_os="$(_sys_get_os)"
	_usys_bins="$(_sys_collect_bins pacman apt dnf tdnf zypper xbps-install apk emerge nixos-rebuild eopkg slackpkg guix opkg pkg pkg_add pkgin brew)"
	_usys_ips=0
	if [ "${_usys_os}" = "illumos" ] && [ -f "/etc/release" ] && grep -qiE "omnios|openindiana|solaris" "/etc/release" 2> "/dev/null"; then
		_usys_ips=1
	fi
	_usys_mgr="$(_sys_py packages resolve-manager -- "${_usys_family}" "${_usys_os}" "${_usys_bins}" "${_usys_ips}" 2> "/dev/null" || true)"
	unset _usys_family _usys_bins _usys_ips

	if [ -z "${_usys_mgr}" ]; then
		_ui_err "Nenhum gerenciador de pacotes suportado foi detectado para esta plataforma."
		unset _usys_mode _usys_pbranch _usys_extra _usys_os _usys_mgr
		return 127
	fi

	_usys_has_ports=0
	if [ "${_usys_os}" = "freebsd" ]; then
		if [ -e "/usr/ports/.git" ] || [ -e "/usr/local/ports/.git" ] || { [ -n "${PORTSDIR:-}" ] && [ -e "${PORTSDIR:-}/.git" ]; }; then
			_usys_has_ports=1
		fi
	fi

	eval "set -- ${_usys_extra}"
	unset _usys_extra

	if [ "${_usys_mode}" = "status" ]; then
		_usys_run_status "${_usys_mgr}"
		if [ "${_usys_has_ports}" -eq 1 ]; then
			_ui_sub "[status] FreeBSD Ports (update-ports)"
		fi
		unset _usys_mode _usys_pbranch _usys_os _usys_mgr _usys_has_ports
		return 0
	fi
	if [ "${_usys_mode}" = "dry-run" ]; then
		_usys_esc="$(_sys_get_escalator)"
		_usys_dr="$(_sys_py packages dry-run -- "${_usys_mgr}" "${_usys_os}" "${_usys_esc}" "$@")" || {
			unset _usys_mode _usys_pbranch _usys_os _usys_mgr _usys_has_ports _usys_esc _usys_dr
			return 1
		}
		_ui_sub "${_usys_dr}"
		if [ "${_usys_has_ports}" -eq 1 ]; then
			_ui_sub "[DRY-RUN] update-ports${_usys_pbranch:+ ${_usys_pbranch}}"
		fi
		unset _usys_mode _usys_pbranch _usys_os _usys_mgr _usys_has_ports _usys_esc _usys_dr
		return 0
	fi

	_usys_rc=0
	if [ "${_ZFS_CP_DONE_SYSTEM:-0}" -eq 0 ] && command -v restore-point > "/dev/null" 2>&1; then
		if [ -n "$(restore-point backend 2> "/dev/null" | grep -v '^none$' || true)" ]; then
			restore-point system || true
		fi
	elif [ "${_ZFS_CP_DONE_SYSTEM:-0}" -eq 0 ] && command -v zfs-checkpoint > "/dev/null" 2>&1; then
		zfs-checkpoint system || true
	fi

	"update-${_usys_mgr}" "$@" || _usys_rc=$?

	if [ "${_usys_has_ports}" -eq 1 ]; then
		if ! command -v update-ports > "/dev/null" 2>&1 && command -v _shell_load_system_network > "/dev/null" 2>&1; then
			_shell_load_system_network || true
		fi
		if command -v update-ports > "/dev/null" 2>&1; then
			if [ -n "${_usys_pbranch}" ]; then
				update-ports "${_usys_pbranch}" || _usys_rc=$?
			else
				update-ports || _usys_rc=$?
			fi
		fi
	fi
	unset _usys_mode _usys_pbranch _usys_os _usys_mgr _usys_has_ports

	if [ "${_usys_rc}" -ne 0 ]; then
		_ui_err "Falha na atualização dos pacotes do sistema (código ${_usys_rc})."
		return "${_usys_rc}"
	fi
	_ui_ok "Pacotes do sistema operacional atualizados com sucesso!"
}
