# ----------------------------------------------------------------
# Library: Cross-Platform System Package Updaters
# ----------------------------------------------------------------

### --------------------------------
### PACKAGE MANAGERS
### --------------------------------
update-pacman() {
	command -v pacman > "/dev/null" 2>&1 || { _ui_err "pacman não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via pacman..."
	if [ "$(_detect_os)" = "windows" ]; then
		command pacman --noconfirm -Syu "$@" || return $?
		local _orphans=""
		_orphans="$(pacman -Qtdq 2> "/dev/null" || true)"
		if [ -n "${_orphans}" ]; then
			# shellcheck disable=SC2086
			command pacman -Rns --noconfirm ${_orphans} > "/dev/null" 2>&1 || true
		fi
	else
		_as_root pacman --noconfirm -Syu "$@" || return $?
		local _orphans=""
		_orphans="$(pacman -Qtdq 2> "/dev/null" || true)"
		if [ -n "${_orphans}" ]; then
			# shellcheck disable=SC2086
			_as_root pacman -Rns --noconfirm ${_orphans} > "/dev/null" 2>&1 || true
		fi
		command -v paccache > "/dev/null" 2>&1 && _as_root paccache -r > "/dev/null" 2>&1 || true
	fi
}

update-apt() {
	command -v apt > "/dev/null" 2>&1 || { _ui_err "apt não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via apt..."
	_as_root apt update && _as_root apt full-upgrade --yes "$@" || return $?
	_as_root apt autoremove --yes > "/dev/null" 2>&1 || true
	_as_root apt clean > "/dev/null" 2>&1 || true
}

update-dnf() {
	command -v dnf > "/dev/null" 2>&1 || { _ui_err "dnf não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via dnf..."
	_as_root dnf upgrade --assumeyes "$@" || return $?
	_as_root dnf autoremove --assumeyes > "/dev/null" 2>&1 || true
	_as_root dnf clean packages > "/dev/null" 2>&1 || true
}

update-zypper() {
	command -v zypper > "/dev/null" 2>&1 || { _ui_err "zypper não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via zypper..."
	_as_root zypper --non-interactive update "$@"
}

update-xbps() {
	command -v xbps-install > "/dev/null" 2>&1 || { _ui_err "xbps-install não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via xbps..."
	_as_root xbps-install --yes -Su "$@" || return $?
	_as_root xbps-remove --yes --remove-orphans --clean-cache > "/dev/null" 2>&1 || true
}

update-apk() {
	command -v apk > "/dev/null" 2>&1 || { _ui_err "apk não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via apk..."
	_as_root apk update && _as_root apk upgrade "$@" || return $?
	_as_root apk cache clean > "/dev/null" 2>&1 || true
}

update-pkg() {
	command -v pkg > "/dev/null" 2>&1 || { _ui_err "pkg não encontrado no sistema."; return 127; }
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
	local _xdg="${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
	case ":${_xdg}:" in
		*:/var/lib/flatpak/exports/share:*) ;;
		*) _xdg="${_xdg}:/var/lib/flatpak/exports/share" ;;
	esac
	_as_root env "XDG_DATA_DIRS=${_xdg}" flatpak "$@"
}

_flatpak_prune_scope() {
	local _scope="$1"
	_flatpak_has_refs "${_scope}" || return 0
	if [ "${_scope}" = "--system" ]; then
		_flatpak_system_exec --system uninstall --unused --assumeyes --noninteractive > "/dev/null" 2>&1 || true
	else
		command flatpak --user uninstall --unused --assumeyes --noninteractive > "/dev/null" 2>&1 || true
	fi
}

_flatpak_prune_unused() {
	command -v flatpak > "/dev/null" 2>&1 || return 0
	_flatpak_prune_scope --system
	_flatpak_prune_scope --user
}

update-flatpak() {
	command -v flatpak > "/dev/null" 2>&1 || { _ui_err "flatpak não encontrado no sistema."; return 127; }
	local _arg="" _scope="" _has_ni=0 _rc=0
	for _arg in "$@"; do
		case "${_arg}" in
			--user) _scope="user" ;;
			--system) _scope="system" ;;
			--noninteractive) _has_ni=1 ;;
		esac
	done
	if [ "${_has_ni}" -eq 0 ] && { [ ! -t 0 ] || [ ! -t 1 ]; }; then
		set -- "$@" --noninteractive
	fi
	if [ "${_scope}" = "user" ]; then
		_ui_step "Executando atualização de pacotes via Flatpak (--user)..."
		command flatpak update --assumeyes "$@" || return $?
		_flatpak_prune_scope --user
		return 0
	fi
	if [ "${_scope}" = "system" ]; then
		_ui_step "Executando atualização de pacotes via Flatpak (--system)..."
		_flatpak_system_exec update --assumeyes "$@" || return $?
		_flatpak_prune_scope --system
		return 0
	fi
	_ui_step "Executando atualização de pacotes via Flatpak..."
	if _flatpak_has_refs --system; then
		_flatpak_system_exec --system update --assumeyes "$@" || _rc=$?
		_flatpak_prune_scope --system
	fi
	if _flatpak_has_refs --user; then
		command flatpak --user update --assumeyes "$@" || _rc=$?
		_flatpak_prune_scope --user
	fi
	return "${_rc}"
}

update-snap() {
	command -v snap > "/dev/null" 2>&1 || { _ui_err "snap não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via Snap..."
	_as_root snap refresh "$@"
}

update-pkg-add() {
	command -v pkg_add > "/dev/null" 2>&1 || { _ui_err "pkg_add não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via pkg_add (OpenBSD)..."
	command -v syspatch > "/dev/null" 2>&1 && _as_root syspatch
	_as_root pkg_add -u "$@" || return $?
	command -v pkg_delete > "/dev/null" 2>&1 && _as_root pkg_delete -a > "/dev/null" 2>&1 || true
}

update-pkgin() {
	command -v pkgin > "/dev/null" 2>&1 || { _ui_err "pkgin não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via pkgin..."
	_as_root pkgin -y update && _as_root pkgin -y upgrade "$@" || return $?
	_as_root pkgin -y autoremove > "/dev/null" 2>&1 || true
	_as_root pkgin -y clean > "/dev/null" 2>&1 || true
}

update-ips() {
	command -v pkg > "/dev/null" 2>&1 || { _ui_err "pkg (IPS) não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via pkg IPS (illumos/Solaris)..."
	_as_root pkg refresh && _as_root pkg update "$@"
}

update-brew() {
	command -v brew > "/dev/null" 2>&1 || { _ui_err "brew não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via Homebrew..."
	brew update && brew upgrade "$@" || return $?
	brew cleanup --prune=all > "/dev/null" 2>&1 || true
}

update-mas() {
	command -v mas > "/dev/null" 2>&1 || { _ui_err "mas não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via Mac App Store (mas)..."
	mas upgrade "$@"
}

update-tdnf() {
	command -v tdnf > "/dev/null" 2>&1 || { _ui_err "tdnf não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via tdnf (Azure Linux / Photon)..."
	_as_root tdnf upgrade --refresh -y "$@"
}

update-guix() {
	command -v guix > "/dev/null" 2>&1 || { _ui_err "guix não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via GNU Guix..."
	guix pull && guix package -u "$@"
}

update-opkg() {
	command -v opkg > "/dev/null" 2>&1 || { _ui_err "opkg não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via opkg (OpenWrt)..."
	_as_root opkg update && _as_root opkg upgrade "$@"
}

update-emerge() {
	command -v emerge > "/dev/null" 2>&1 || { _ui_err "emerge não encontrado no sistema."; return 127; }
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
	command -v eopkg > "/dev/null" 2>&1 || { _ui_err "eopkg não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via eopkg (Solus)..."
	_as_root eopkg upgrade "$@"
}

update-slackpkg() {
	command -v slackpkg > "/dev/null" 2>&1 || { _ui_err "slackpkg não encontrado no sistema."; return 127; }
	_ui_step "Executando atualização de pacotes via slackpkg (Slackware)..."
	_as_root slackpkg update && _as_root slackpkg upgrade-all "$@"
}

### --------------------------------
### ANTIGRAVITY CLI
### --------------------------------
update-agy() {
	local _mode="update" _arg="" _agy_bin="" _cand="" _os="" _need_root=0 _agy_dir="" _agy_ver="" _ret=0 _esc_bin=""
	for _arg in "$@"; do
		case "${_arg}" in
			--info|-i) _shell_cmd_info "upagy"; return 0 ;;
			--help|-h)
				cat <<- 'EOF'
				Uso: update-agy [opções] (alias: upagy)

				Atualiza o binário do Antigravity CLI (agy update), elevando privilégios quando necessário.

				Opções:
				  -s, --status    Exibe a versão atual e o caminho do binário sem atualizar
				  -n, --dry-run   Simula o comando de atualização sem executá-lo
				  -h, --help      Exibe esta ajuda
				EOF
				return 0
				;;
			--status|-s)  _mode="status" ;;
			--dry-run|-n) _mode="dry-run" ;;
		esac
	done

	if command -v _compat_resolve_bin > "/dev/null" 2>&1; then
		_agy_bin="$(_compat_resolve_bin "agy" 2> "/dev/null" || true)"
	fi
	if [ -z "${_agy_bin}" ] && command -v _resolve_bin > "/dev/null" 2>&1; then
		_agy_bin="$(_resolve_bin "agy" 2> "/dev/null" || true)"
	fi
	if [ -z "${_agy_bin}" ]; then
		for _cand in "/usr/local/bin/agy" "${HOME}/.gemini/antigravity-cli/bin/agy" "${HOME}/.local/bin/agy"; do
			if [ -f "${_cand}" ] && [ -x "${_cand}" ]; then
				_agy_bin="${_cand}"
				break
			fi
		done
	fi

	if [ -z "${_agy_bin}" ] || [ ! -x "${_agy_bin}" ]; then
		_ui_err "Antigravity CLI (agy) não encontrado no sistema."
		return 127
	fi

	_os="${_DETECTED_OS:-$(_detect_os 2> "/dev/null" || uname -s 2> "/dev/null" || echo unknown)}"
	if [ "${_os}" != "windows" ] && [ "${EUID:-$(id -u 2> "/dev/null" || echo 1000)}" -ne 0 ]; then
		_agy_dir="${_agy_bin%/*}"
		[ -z "${_agy_dir}" ] && _agy_dir="/"
		if [ ! -w "${_agy_bin}" ] || [ ! -w "${_agy_dir}" ]; then
			_need_root=1
		fi
	fi

	if [ "${_mode}" = "status" ]; then
		if [ "${_os}" = "freebsd" ]; then
			_agy_ver="$(env "GODEBUG=${COMPAT_GODEBUG:-netdns=go,asyncpreemptoff=1}" "${_agy_bin}" --version 2> "/dev/null" | head -n 1 || true)"
		else
			_agy_ver="$("${_agy_bin}" --version 2> "/dev/null" | head -n 1 || true)"
		fi
		_ui_ok "Antigravity CLI (agy): ${_agy_ver:-versão desconhecida} (${_agy_bin})"
		return 0
	elif [ "${_mode}" = "dry-run" ]; then
		if [ "${_need_root}" -eq 1 ]; then
			_esc_bin="$(_detect_privilege_escalator 2> "/dev/null" || echo "doas/sudo")"
			_ui_sub "[DRY-RUN] ${_esc_bin} ${_agy_bin} update"
		else
			_ui_sub "[DRY-RUN] ${_agy_bin} update"
		fi
		return 0
	fi

	_ui_step "Atualizando Antigravity CLI (${_agy_bin})..."
	if [ "${_os}" = "freebsd" ]; then
		if [ "${_need_root}" -eq 1 ]; then
			_as_root env "GODEBUG=${COMPAT_GODEBUG:-netdns=go,asyncpreemptoff=1}" "${_agy_bin}" update || _ret=$?
		else
			env "GODEBUG=${COMPAT_GODEBUG:-netdns=go,asyncpreemptoff=1}" "${_agy_bin}" update || _ret=$?
		fi
	else
		if [ "${_need_root}" -eq 1 ]; then
			_as_root "${_agy_bin}" update || _ret=$?
		else
			"${_agy_bin}" update || _ret=$?
		fi
	fi

	if [ "${_ret}" -ne 0 ]; then
		_ui_err "Falha ao atualizar Antigravity CLI (código ${_ret})."
		return "${_ret}"
	fi
	_ui_ok "Antigravity CLI (agy) atualizado com sucesso!"
}

### --------------------------------
### UPDATE SYSTEM
### --------------------------------
update-system() {
	local _arg=""
	for _arg in "$@"; do
		case "${_arg}" in
			--info|-i) _shell_cmd_info "upsys"; return 0 ;;
			--help|-h)
				cat <<- 'EOF'
				Uso: update-system [opções] (alias: upsys)

				Atualiza pacotes nativos do sistema operacional (dnf, apt, pacman, pkg, brew, etc.).

				Opções:
				  -s, --status        Audita atualizações disponíveis sem instalar
				  -n, --dry-run       Simula a atualização sem aplicar alterações
				  -y, --yes           Confirma automaticamente
				  -h, --help          Exibe esta ajuda
				  -i, --info          Exibe metadados do comando
				EOF
				return 0
				;;
		esac
	done

	_ui_step "Atualizando pacotes do sistema operacional..."
	local _ret=0 _handled=1

	case "$(_detect_distro_family)" in
		arch)
			if command -v pacman > "/dev/null" 2>&1; then update-pacman "$@" || _ret=$?; else _handled=0; fi
			;;
		debian)
			if command -v apt > "/dev/null" 2>&1; then update-apt "$@" || _ret=$?; else _handled=0; fi
			;;
		fedora)
			if command -v dnf > "/dev/null" 2>&1; then
				update-dnf "$@" || _ret=$?
			elif command -v tdnf > "/dev/null" 2>&1; then
				update-tdnf "$@" || _ret=$?
			else
				_handled=0
			fi
			;;
		suse)
			if command -v zypper > "/dev/null" 2>&1; then update-zypper "$@" || _ret=$?; else _handled=0; fi
			;;
		void)
			if command -v xbps-install > "/dev/null" 2>&1; then update-xbps "$@" || _ret=$?; else _handled=0; fi
			;;
		alpine)
			if command -v apk > "/dev/null" 2>&1; then update-apk "$@" || _ret=$?; else _handled=0; fi
			;;
		gentoo)
			if command -v emerge > "/dev/null" 2>&1; then update-emerge "$@" || _ret=$?; else _handled=0; fi
			;;
		nixos)
			if command -v nixos-rebuild > "/dev/null" 2>&1; then update-nix "$@" || _ret=$?; else _handled=0; fi
			;;
		solus)
			if command -v eopkg > "/dev/null" 2>&1; then update-eopkg "$@" || _ret=$?; else _handled=0; fi
			;;
		slackware)
			if command -v slackpkg > "/dev/null" 2>&1; then update-slackpkg "$@" || _ret=$?; else _handled=0; fi
			;;
		guix)
			if command -v guix > "/dev/null" 2>&1; then update-guix "$@" || _ret=$?; else _handled=0; fi
			;;
		embedded)
			if command -v opkg > "/dev/null" 2>&1; then update-opkg "$@" || _ret=$?; else _handled=0; fi
			;;
		*)
			case "$(_detect_os)" in
				freebsd)
					if command -v pkg > "/dev/null" 2>&1; then
						local _cp_need=1 _a=""
						for _a in "$@"; do case "${_a}" in --status|-s|--dry-run|-n) _cp_need=0 ;; esac; done
						[ "${_ZFS_CP_DONE_SYSTEM:-0}" -eq 1 ] && _cp_need=0
						[ "${_cp_need}" -eq 1 ] && command -v zfs-checkpoint > "/dev/null" 2>&1 && zfs-checkpoint system || true
						update-pkg "$@" || _ret=$?
						if [ -d "/usr/ports/.git" ] || [ -d "/usr/local/ports/.git" ] || { [ -n "${PORTSDIR:-}" ] && [ -d "${PORTSDIR:-}/.git" ]; }; then
							update-ports "$@" || _ret=$?
						fi
					else
						_handled=0
					fi
					;;
				openbsd)
					if command -v pkg_add > "/dev/null" 2>&1; then update-pkg-add "$@" || _ret=$?; else _handled=0; fi
					;;
				netbsd)
					if command -v pkgin > "/dev/null" 2>&1; then update-pkgin "$@" || _ret=$?; else _handled=0; fi
					;;
				illumos)
					if [ -f "/etc/release" ] && grep -qiE "omnios|openindiana|solaris" "/etc/release" 2> "/dev/null"; then
						update-ips "$@" || _ret=$?
					elif command -v pkgin > "/dev/null" 2>&1; then
						update-pkgin "$@" || _ret=$?
					elif command -v pkg > "/dev/null" 2>&1; then
						update-ips "$@" || _ret=$?
					else
						_handled=0
					fi
					;;
				macos)
					if command -v brew > "/dev/null" 2>&1; then update-brew "$@" || _ret=$?; else _handled=0; fi
					;;
				windows)
					if command -v pacman > "/dev/null" 2>&1; then update-pacman "$@" || _ret=$?; else _handled=0; fi
					;;
				*)
					_handled=0
					;;
			esac
			;;
	esac

	if [ "${_handled}" -eq 0 ]; then
		_ui_err "Nenhum gerenciador de pacotes suportado foi detectado para esta plataforma."
		return 127
	fi
	if [ "${_ret}" -ne 0 ]; then
		_ui_err "Falha na atualização dos pacotes do sistema (código ${_ret})."
		return "${_ret}"
	fi
	_ui_ok "Pacotes do sistema operacional atualizados com sucesso!"
}
