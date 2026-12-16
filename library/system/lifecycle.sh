# ----------------------------------------------------------------
# Library: System Lifecycle, Cleanup & Global Orchestration
# ----------------------------------------------------------------

### --------------------------------
### CLEAN SYSTEM
### --------------------------------
clean-system() {
	for _arg in "$@"; do
		case "${_arg}" in
			--dry-run|-n)
				_ui_info "Simulação: pacotes órfãos e caches de sistema seriam limpos."
				return 0
				;;
			--info|-i) _shell_cmd_info "cleansys"; return 0 ;;
			--help|-h)
				cat <<- 'EOF'
				Uso: clean-system [opções] (alias: cleansys, sysclean, syscls, clear-system, clearsys)

				Limpeza de pacotes órfãos, dependências obsoletas e caches do sistema operacional.

				Ações por plataforma:
				  - Debian / Ubuntu:     apt autoremove --yes && apt clean
				  - Fedora / RHEL:       dnf autoremove --assumeyes && dnf clean packages
				  - Azure Linux:         tdnf clean all
				  - Arch Linux:          pacman -Rns (órfãos) && paccache -r
				  - Void Linux:          xbps-remove -o && xbps-remove -O
				  - Alpine Linux:        apk cache clean
				  - openSUSE:            zypper clean --all
				  - Gentoo:              emerge --depclean
				  - NixOS:               nix-collect-garbage -d
				  - Solus:               eopkg delete-cache
				  - Guix:                guix gc
				  - OpenWrt:             limpeza de listas do opkg
				  - FreeBSD:             pkg autoremove --yes && pkg clean --yes
				  - OpenBSD:             pkg_delete -a
				  - NetBSD / illumos:    pkgin autoremove && pkgin clean
				  - macOS:               brew cleanup --prune=all
				  - Flatpak:             flatpak uninstall --unused --assumeyes

				Opções:
				  -n, --dry-run        Simula a limpeza sem remover pacotes
				  -h, --help           Exibe esta ajuda
				EOF
				return 0
				;;
		esac
	done

	_ui_step "Executando limpeza de pacotes órfãos e caches do sistema..."

	case "$(_detect_distro_family)" in
		arch)
			if command -v pacman > "/dev/null" 2>&1; then
				_orphans="$(pacman -Qtdq 2> "/dev/null" || true)"
				if [ -n "${_orphans}" ]; then
					_ui_sub "Removendo pacotes órfãos via pacman..."
					if [ "$(_detect_os)" = "windows" ]; then
						# shellcheck disable=SC2086
						command pacman -Rns --noconfirm ${_orphans}
					else
						# shellcheck disable=SC2086
						_as_root pacman -Rns --noconfirm ${_orphans}
					fi
				fi
				if command -v paccache > "/dev/null" 2>&1; then
					_ui_sub "Limpando cache de pacotes antigos via paccache..."
					_as_root paccache -r > "/dev/null" 2>&1 || true
				fi
			fi
			;;
		debian)
			if command -v apt > "/dev/null" 2>&1; then
				_ui_sub "Removendo pacotes órfãos via apt autoremove..."
				_as_root apt autoremove --yes
				_ui_sub "Limpando cache de pacotes baixados pelo apt..."
				_as_root apt clean > "/dev/null" 2>&1 || true
			fi
			;;
		fedora)
			if command -v dnf > "/dev/null" 2>&1; then
				_ui_sub "Removendo pacotes órfãos via dnf autoremove..."
				_as_root dnf autoremove --assumeyes
				_ui_sub "Limpando cache de pacotes baixados pelo dnf..."
				_as_root dnf clean packages > "/dev/null" 2>&1 || true
			elif command -v tdnf > "/dev/null" 2>&1; then
				_ui_sub "Limpando cache de pacotes do tdnf..."
				_as_root tdnf clean all > "/dev/null" 2>&1 || true
			fi
			;;
		suse)
			if command -v zypper > "/dev/null" 2>&1; then
				_ui_sub "Limpando cache de pacotes via zypper..."
				_as_root zypper clean --all > "/dev/null" 2>&1 || true
			fi
			;;
		void)
			if command -v xbps-remove > "/dev/null" 2>&1; then
				_ui_sub "Removendo pacotes órfãos via xbps-remove..."
				_as_root xbps-remove --yes --remove-orphans > "/dev/null" 2>&1 || true
				_ui_sub "Limpando cache de pacotes do xbps..."
				_as_root xbps-remove --yes --clean-cache > "/dev/null" 2>&1 || true
			fi
			;;
		alpine)
			if command -v apk > "/dev/null" 2>&1; then
				_ui_sub "Limpando cache de pacotes do apk..."
				_as_root apk cache clean > "/dev/null" 2>&1 || true
			fi
			;;
		gentoo)
			if command -v emerge > "/dev/null" 2>&1; then
				_ui_sub "Removendo dependências órfãs via emerge --depclean..."
				_as_root emerge --depclean -q > "/dev/null" 2>&1 || true
			fi
			;;
		nixos)
			if command -v nix-collect-garbage > "/dev/null" 2>&1; then
				_ui_sub "Coletando lixo do Nix store..."
				_as_root nix-collect-garbage -d > "/dev/null" 2>&1 || true
			fi
			;;
		solus)
			if command -v eopkg > "/dev/null" 2>&1; then
				_ui_sub "Limpando cache de pacotes via eopkg..."
				_as_root eopkg delete-cache > "/dev/null" 2>&1 || true
			fi
			;;
		guix)
			if command -v guix > "/dev/null" 2>&1; then
				_ui_sub "Coletando lixo do Guix store..."
				guix gc > "/dev/null" 2>&1 || true
			fi
			;;
		embedded)
			if command -v opkg > "/dev/null" 2>&1; then
				_ui_sub "Limpando caches de listas do opkg..."
				_as_root rm -rf /var/opkg-lists/* > "/dev/null" 2>&1 || true
			fi
			;;
		bsd|illumos|*)
			case "$(_detect_os)" in
				freebsd)
					if command -v pkg > "/dev/null" 2>&1; then
						_ui_sub "Removendo pacotes órfãos via pkg autoremove..."
						_as_root pkg autoremove --yes
						_ui_sub "Limpando cache de pacotes via pkg clean..."
						_as_root pkg clean --yes > "/dev/null" 2>&1 || true
					fi
					;;
				openbsd)
					if command -v pkg_delete > "/dev/null" 2>&1; then
						_ui_sub "Removendo dependências órfãs via pkg_delete..."
						_as_root pkg_delete -a > "/dev/null" 2>&1 || true
					fi
					;;
				netbsd|illumos)
					if command -v pkgin > "/dev/null" 2>&1; then
						_ui_sub "Removendo pacotes órfãos via pkgin autoremove..."
						_as_root pkgin -y autoremove > "/dev/null" 2>&1 || true
						_as_root pkgin -y clean > "/dev/null" 2>&1 || true
					fi
					;;
				macos)
					if command -v brew > "/dev/null" 2>&1; then
						_ui_sub "Executando limpeza de dependências obsoletas via Homebrew..."
						brew cleanup --prune=all
					fi
					;;
				windows)
					if command -v pacman > "/dev/null" 2>&1; then
						_orphans="$(pacman -Qtdq 2> "/dev/null" || true)"
						if [ -n "${_orphans}" ]; then
							# shellcheck disable=SC2086
							command pacman -Rns --noconfirm ${_orphans}
						fi
					fi
					;;
			esac
			;;
	esac

	if [ "$(_detect_os)" != "macos" ] && command -v brew > "/dev/null" 2>&1; then
		_ui_sub "Executando limpeza de dependências obsoletas via Linuxbrew..."
		brew cleanup --prune=all > "/dev/null" 2>&1 || true
	fi

	if command -v flatpak > "/dev/null" 2>&1; then
		_ui_sub "Removendo runtimes órfãos do Flatpak..."
		if ! command -v _flatpak_prune_unused > "/dev/null" 2>&1 \
			&& command -v _shell_load_system_packages > "/dev/null" 2>&1; then
			_shell_load_system_packages || true
		fi
		if command -v _flatpak_prune_unused > "/dev/null" 2>&1; then
			_flatpak_prune_unused
		else
			if command flatpak list --system --columns=ref 2> "/dev/null" | grep -q .; then
				_as_root env "XDG_DATA_DIRS=${XDG_DATA_DIRS:-/usr/local/share:/usr/share}:/var/lib/flatpak/exports/share" flatpak --system uninstall --unused --assumeyes --noninteractive > "/dev/null" 2>&1 || true
			fi
			if command flatpak list --user --columns=ref 2> "/dev/null" | grep -q .; then
				command flatpak --user uninstall --unused --assumeyes --noninteractive > "/dev/null" 2>&1 || true
			fi
		fi
	fi

	_ui_ok "Limpeza do sistema concluída com sucesso!"
}

alias cleansys="clean-system"
alias clearsys="clean-system"
alias sysclean="clean-system"
alias syscls="clean-system"
alias clear-system="clean-system"

### --------------------------------
### UPDATE PACKAGES & ENVIRONMENT
### --------------------------------
update-packages() {
	local _arg="" _mode="update" _count=0 _fails=0
	for _arg in "$@"; do
		case "${_arg}" in
			--info|-i) _shell_cmd_info "uppm"; return 0 ;;
			--help|-h)
				cat <<- 'EOF'
				Uso: update-packages [opções] (alias: uppm)

				Atualiza gerenciadores de pacotes extras não pertencentes ao sistema base
				(AUR, Linuxbrew, Flatpak, Snap, Mac App Store e AppImage/zap).

				Opções:
				  -s, --status    Audita gerenciadores extras disponíveis sem atualizar
				  -n, --dry-run   Simula a atualização sem modificar pacotes
				  -y, --yes       Confirma automaticamente
				  -h, --help      Exibe esta ajuda
				EOF
				return 0
				;;
			--status|-s)  _mode="status" ;;
			--dry-run|-n) _mode="dry-run" ;;
		esac
	done

	_ui_step "Atualizando pacotes de gerenciadores extras..."

	if command -v paru > "/dev/null" 2>&1 || command -v yay > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		if [ "${_mode}" = "update" ]; then
			update-aur "$@" || _fails=$((_fails + 1))
		else
			_ui_sub "[${_mode}] AUR (paru/yay)"
		fi
	fi

	if [ "$(_detect_os)" != "macos" ] && command -v brew > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		if [ "${_mode}" = "update" ]; then
			update-brew "$@" || _fails=$((_fails + 1))
		else
			_ui_sub "[${_mode}] Linuxbrew (brew upgrade)"
		fi
	fi

	if command -v flatpak > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		if [ "${_mode}" = "update" ]; then
			update-flatpak "$@" || _fails=$((_fails + 1))
		else
			_ui_sub "[${_mode}] Flatpak (flatpak update)"
		fi
	fi

	if command -v snap > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		if [ "${_mode}" = "update" ]; then
			update-snap "$@" || _fails=$((_fails + 1))
		else
			_ui_sub "[${_mode}] Snap (snap refresh)"
		fi
	fi

	if command -v mas > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		if [ "${_mode}" = "update" ]; then
			update-mas "$@" || _fails=$((_fails + 1))
		else
			_ui_sub "[${_mode}] Mac App Store (mas upgrade)"
		fi
	fi

	if command -v zap > "/dev/null" 2>&1; then
		_count=$((_count + 1))
		if [ "${_mode}" = "update" ]; then
			command zap update || _fails=$((_fails + 1))
		else
			_ui_sub "[${_mode}] AppImage (zap update)"
		fi
	fi

	if [ "${_count}" -eq 0 ]; then
		_ui_info "Nenhum gerenciador de pacotes extra detectado."
	elif [ "${_fails}" -gt 0 ]; then
		_ui_warn "update-packages concluído com ${_fails} falha(s) em ${_count} gerenciador(es)."
		return 1
	else
		_ui_ok "Gerenciadores extras (${_count}) processados com sucesso!"
	fi
	return 0
}

update-environment() {
	local _arg="" _count=0 _fails=0
	for _arg in "$@"; do
		case "${_arg}" in
			--info|-i) _shell_cmd_info "upenv"; return 0 ;;
			--help|-h)
				cat <<- 'EOF'
				Uso: update-environment [opções] (alias: upenv)

				Sincroniza os repositórios residentes do Universal Environment
				(Setup, Shell, Vault, Editores e Profile).

				Opções:
				  -s, --status    Audita o status Git de cada componente
				  -n, --dry-run   Simula a sincronização sem alterar arquivos
				  -h, --help      Exibe esta ajuda
				EOF
				return 0
				;;
		esac
	done

	_ui_step "Sincronizando componentes do Universal Environment..."

	if [ -e "${HOME}/.local/share/setup/.git" ] || [ -e "${HOME}/.config/setup/.git" ] || [ -e "${HOME}/.setup/.git" ] || [ -e "/usr/local/share/setup/.git" ]; then
		_count=$((_count + 1))
		update-setup "$@" || _fails=$((_fails + 1))
	fi

	if [ -e "${HOME}/.local/share/shell/.git" ] || [ -e "${HOME}/.config/shell/.git" ] || [ -e "/usr/local/share/shell/.git" ] || [ -e "${HOME}/.shell/.git" ]; then
		_count=$((_count + 1))
		update-shell "$@" || _fails=$((_fails + 1))
	fi

	if [ -e "${HOME}/.local/share/vault/.git" ] || [ -e "${HOME}/.config/vault/.git" ] || [ -e "${HOME}/.vault/.git" ]; then
		_count=$((_count + 1))
		update-vault "$@" || _fails=$((_fails + 1))
	fi

	if [ -e "${HOME}/.emacs.d/.git" ] || [ -e "${XDG_CONFIG_HOME:-${HOME}/.config}/emacs/.git" ] || [ -e "${XDG_CONFIG_HOME:-${HOME}/.config}/nvim/.git" ] || [ -e "${XDG_CONFIG_HOME:-${HOME}/.config}/helix/.git" ] || [ -e "${HOME}/vimfiles/.git" ] || [ -e "${HOME}/.vim/.git" ]; then
		_count=$((_count + 1))
		update-editors "$@" || _fails=$((_fails + 1))
	fi

	if [ -e "${HOME}/.local/share/profile/.git" ] || [ -e "${HOME}/.config/profile/.git" ]; then
		_count=$((_count + 1))
		update-profile "$@" || _fails=$((_fails + 1))
	fi

	if [ "${_count}" -eq 0 ]; then
		_ui_info "Nenhum componente residente do Universal Environment detectado."
	elif [ "${_fails}" -gt 0 ]; then
		_ui_warn "update-environment concluído com ${_fails} falha(s) em ${_count} componente(s)."
		return 1
	else
		_ui_ok "Componentes do ecossistema (${_count}) sincronizados com sucesso!"
	fi
	return 0
}

### --------------------------------
### UPDATE ALL PACKAGES
### --------------------------------
update-all() {
	local _arg="" _is_query=0 _ZFS_CP_DONE_SYSTEM=0
	for _arg in "$@"; do
		case "${_arg}" in
			--info|-i) _shell_cmd_info "upall"; return 0 ;;
			--help|-h)
				cat <<- 'EOF'
				Uso: update-all [opções] (alias: upall, u)

				Árvore de atualização coordenada do sistema operacional e ecossistema:
				  1. update-system      (upsys) — Pacotes nativos do SO (+ Ports no FreeBSD)
				  2. update-packages    (uppm)  — Extras (AUR, Linuxbrew, Flatpak, Snap, MAS, AppImage)
				  3. update-tools       (uptls) — Ferramentas globais (npm, uv, rustup, cargo, go, agy...)
				  4. update-environment (upenv) — Repositórios residentes (Setup, Shell, Vault, Editores, Profile)

				Opções:
				  -s, --status        Executa auditoria e diagnóstico geral sem atualizar
				  -n, --dry-run       Simula a atualização de todos os componentes
				  -y, --yes           Confirma automaticamente
				  -h, --help          Exibe esta ajuda
				EOF
				return 0
				;;
			--status|-s|--dry-run|-n) _is_query=1 ;;
		esac
	done

	if [ "${_is_query}" -eq 1 ]; then
		_ui_banner "Diagnóstico & Auditoria Global do Ecossistema"
	else
		_ui_banner "Iniciando Atualização Geral do Ecossistema"
		if command -v zfs-checkpoint > "/dev/null" 2>&1 && zfs-checkpoint system; then
			_ZFS_CP_DONE_SYSTEM=1
		fi
		update-system "$@"
	fi

	echo ""
	update-packages "$@"

	echo ""
	update-tools "$@"

	echo ""
	update-environment "$@"

	if [ "${_is_query}" -eq 0 ]; then
		echo ""
		clean-system
		_ui_banner "Atualização Geral Concluída com Sucesso!"
	else
		_ui_banner "Diagnóstico & Auditoria Global Concluídos!"
	fi
}

### --------------------------------
### POWEROFF & REBOOT SYSTEM
### --------------------------------
poweroff() {
	local _os="${_DETECTED_OS:-$(_detect_os)}"
	local _flag="-h"
	case "${_os}" in
		windows)                shutdown.exe /s /t 0 "$@"; return $? ;;
		illumos|sunos)          _as_root command poweroff "$@"; return $? ;;
		freebsd|openbsd|netbsd) _flag="-p" ;;
	esac
	_as_root shutdown "${_flag}" now "$@"
}

reboot() {
	local _os="${_DETECTED_OS:-$(_detect_os)}"
	case "${_os}" in
		windows) shutdown.exe /r /t 0 "$@"; return $? ;;
		*)       _as_root shutdown -r now "$@" ;;
	esac
}
