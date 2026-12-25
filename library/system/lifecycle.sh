# ----------------------------------------------------------------
# Library: System Lifecycle, Cleanup & Global Orchestration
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
### CLEAN SYSTEM
### --------------------------------
clean-system() {
	_csys_mode="$(_sys_parse_mode "$@")"
	if [ "${_csys_mode}" = "info" ]; then
		_shell_cmd_info "cleansys"
		unset _csys_mode
		return 0
	fi
	if [ "${_csys_mode}" = "help" ]; then
		_sys_py lifecycle help -- clean-system
		unset _csys_mode
		return 0
	fi

	_csys_family="$(_sys_get_distro_family)"
	_csys_os="$(_sys_get_os)"
	_csys_bins="$(_sys_collect_bins pacman apt dnf tdnf zypper xbps-remove apk emerge nix-collect-garbage eopkg guix opkg pkg pkg_delete pkgin brew flatpak)"
	_csys_plan="$(_sys_py lifecycle clean-plan -- "${_csys_family}" "${_csys_os}" "${_csys_bins}" 2> "/dev/null" || true)"
	unset _csys_family _csys_os _csys_bins

	if [ "${_csys_mode}" = "dry-run" ]; then
		_ui_info "Simulação: pacotes órfãos e caches de sistema seriam limpos."
		if [ -n "${_csys_plan}" ]; then
			while IFS="$(printf '\t')" read -r _csys_key _csys_desc <&3; do
				if [ -n "${_csys_desc}" ]; then
					_ui_sub "[DRY-RUN] ${_csys_desc}"
				fi
			done 3<< EOF
${_csys_plan}
EOF
		fi
		unset _csys_mode _csys_plan _csys_key _csys_desc
		return 0
	fi
	unset _csys_mode

	_ui_step "Executando limpeza de pacotes órfãos e caches do sistema..."

	_csys_rc=0
	if [ -n "${_csys_plan}" ]; then
		while IFS="$(printf '\t')" read -r _csys_key _csys_desc <&3; do
			case "${_csys_key}" in
				pacman)
					_sys_pacman_remove_orphans 0 "Removendo pacotes órfãos via pacman..." || _csys_rc=$?
					if command -v paccache > "/dev/null" 2>&1; then
						_ui_sub "Limpando cache de pacotes antigos via paccache..."
						_as_root paccache -r > "/dev/null" 2>&1 || true
					fi
					;;
				pacman-win)
					_sys_pacman_remove_orphans 0 || _csys_rc=$?
					;;
				apt)
					_ui_sub "Removendo pacotes órfãos via apt autoremove..."
					_as_root apt autoremove --yes || _csys_rc=$?
					_ui_sub "Limpando cache de pacotes baixados pelo apt..."
					_as_root apt clean > "/dev/null" 2>&1 || true
					;;
				dnf)
					_ui_sub "Removendo pacotes órfãos via dnf autoremove..."
					_as_root dnf autoremove --assumeyes || _csys_rc=$?
					_ui_sub "Limpando cache de pacotes baixados pelo dnf..."
					_as_root dnf clean packages > "/dev/null" 2>&1 || true
					;;
				tdnf)
					_ui_sub "Limpando cache de pacotes do tdnf..."
					_as_root tdnf clean all > "/dev/null" 2>&1 || true
					;;
				zypper)
					_ui_sub "Limpando cache de pacotes via zypper..."
					_as_root zypper clean --all > "/dev/null" 2>&1 || true
					;;
				xbps)
					_ui_sub "Removendo pacotes órfãos via xbps-remove..."
					_as_root xbps-remove --yes --remove-orphans > "/dev/null" 2>&1 || true
					_ui_sub "Limpando cache de pacotes do xbps..."
					_as_root xbps-remove --yes --clean-cache > "/dev/null" 2>&1 || true
					;;
				apk)
					_ui_sub "Limpando cache de pacotes do apk..."
					_as_root apk cache clean > "/dev/null" 2>&1 || true
					;;
				emerge)
					_ui_sub "Removendo dependências órfãs via emerge --depclean..."
					_as_root emerge --depclean -q > "/dev/null" 2>&1 || true
					;;
				nixos)
					_ui_sub "Coletando lixo do Nix store..."
					_as_root nix-collect-garbage -d > "/dev/null" 2>&1 || true
					;;
				eopkg)
					_ui_sub "Limpando cache de pacotes via eopkg..."
					_as_root eopkg delete-cache > "/dev/null" 2>&1 || true
					;;
				guix)
					_ui_sub "Coletando lixo do Guix store..."
					guix gc > "/dev/null" 2>&1 || true
					;;
				opkg)
					_ui_sub "Limpando caches de listas do opkg..."
					_as_root rm -rf /var/opkg-lists/* > "/dev/null" 2>&1 || true
					;;
				pkg)
					_ui_sub "Removendo pacotes órfãos via pkg autoremove..."
					_as_root pkg autoremove --yes || _csys_rc=$?
					_ui_sub "Limpando cache de pacotes via pkg clean..."
					_as_root pkg clean --yes > "/dev/null" 2>&1 || true
					;;
				pkg_delete)
					_ui_sub "Removendo dependências órfãs via pkg_delete..."
					_as_root pkg_delete -a > "/dev/null" 2>&1 || true
					;;
				pkgin)
					_ui_sub "Removendo pacotes órfãos via pkgin autoremove..."
					_as_root pkgin -y autoremove > "/dev/null" 2>&1 || true
					_as_root pkgin -y clean > "/dev/null" 2>&1 || true
					;;
				brew)
					_ui_sub "Executando limpeza de dependências obsoletas via Homebrew..."
					brew cleanup --prune=all || _csys_rc=$?
					;;
				linuxbrew)
					_ui_sub "Executando limpeza de dependências obsoletas via Linuxbrew..."
					brew cleanup --prune=all > "/dev/null" 2>&1 || true
					;;
				flatpak)
					_ui_sub "Removendo runtimes órfãos do Flatpak..."
					if ! command -v _flatpak_prune_unused > "/dev/null" 2>&1 \
						&& command -v _shell_load_system_packages > "/dev/null" 2>&1; then
						_shell_load_system_packages || true
					fi
					if command -v _flatpak_prune_unused > "/dev/null" 2>&1; then
						_flatpak_prune_unused
					else
						if command flatpak list --system --columns=ref 2> "/dev/null" | grep -q .; then
							_csys_xdg="$(_sys_append_colon_path "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" "/var/lib/flatpak/exports/share")"
							_as_root env "XDG_DATA_DIRS=${_csys_xdg}" flatpak --system uninstall --unused --assumeyes --noninteractive < "/dev/null" > "/dev/null" 2>&1 || true
							unset _csys_xdg
						fi
						if command flatpak list --user --columns=ref 2> "/dev/null" | grep -q .; then
							command flatpak --user uninstall --unused --assumeyes --noninteractive < "/dev/null" > "/dev/null" 2>&1 || true
						fi
					fi
					;;
			esac
		done 3<< EOF
${_csys_plan}
EOF
	fi
	unset _csys_plan _csys_key _csys_desc

	if [ "${_csys_rc}" -ne 0 ]; then
		_ui_warn "Limpeza do sistema concluída com erro (código ${_csys_rc})."
		return "${_csys_rc}"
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
	_upkg_mode="update"
	_upkg_pbranch=""
	_upkg_extra=""
	if [ "$#" -gt 0 ]; then
		_sys_py_eval packages filter-args -- _upkg "$@" || {
			unset _upkg_mode _upkg_pbranch _upkg_extra
			return 1
		}
	fi
	unset _upkg_pbranch
	if [ "${_upkg_mode}" = "info" ]; then
		_shell_cmd_info "uppm"
		unset _upkg_mode _upkg_extra
		return 0
	fi
	if [ "${_upkg_mode}" = "help" ]; then
		_sys_py lifecycle help -- update-packages
		unset _upkg_mode _upkg_extra
		return 0
	fi

	_ui_step "Atualizando pacotes de gerenciadores extras..."
	_upkg_os="$(_sys_get_os)"
	_upkg_bins="$(_sys_collect_bins paru yay brew flatpak snap mas zap)"
	_upkg_list="$(_sys_py lifecycle extra-managers -- "${_upkg_os}" "${_upkg_bins}" 2> "/dev/null" || true)"
	unset _upkg_os _upkg_bins

	eval "set -- ${_upkg_extra}"
	unset _upkg_extra

	_upkg_count=0
	_upkg_fails=0
	if [ -n "${_upkg_list}" ]; then
		while IFS="$(printf '\t')" read -r _upkg_key _upkg_label _upkg_cmd <&3; do
			[ -n "${_upkg_key}" ] || continue
			_upkg_count=$((_upkg_count + 1))
			if [ "${_upkg_mode}" != "update" ]; then
				_ui_sub "[${_upkg_mode}] ${_upkg_label}"
			elif [ "${_upkg_cmd}" = "zap" ]; then
				command zap update || _upkg_fails=$((_upkg_fails + 1))
			else
				if ! command -v "${_upkg_cmd}" > "/dev/null" 2>&1 \
					&& command -v _shell_load_system_packages > "/dev/null" 2>&1; then
					_shell_load_system_packages || true
				fi
				if command -v "${_upkg_cmd}" > "/dev/null" 2>&1; then
					"${_upkg_cmd}" "$@" || _upkg_fails=$((_upkg_fails + 1))
				else
					_ui_warn "Comando '${_upkg_cmd}' indisponível."
					_upkg_fails=$((_upkg_fails + 1))
				fi
			fi
		done 3<< EOF
${_upkg_list}
EOF
	fi
	unset _upkg_mode _upkg_list _upkg_key _upkg_label _upkg_cmd

	if [ "${_upkg_count}" -eq 0 ]; then
		_ui_info "Nenhum gerenciador de pacotes extra detectado."
	elif [ "${_upkg_fails}" -gt 0 ]; then
		_ui_warn "update-packages concluído com ${_upkg_fails} falha(s) em ${_upkg_count} gerenciador(es)."
		unset _upkg_count _upkg_fails
		return 1
	else
		_ui_ok "Gerenciadores extras (${_upkg_count}) processados com sucesso!"
	fi
	unset _upkg_count _upkg_fails
	return 0
}

update-environment() {
	_uenv_mode="$(_sys_parse_mode "$@")"
	if [ "${_uenv_mode}" = "info" ]; then
		_shell_cmd_info "upenv"
		unset _uenv_mode
		return 0
	fi
	if [ "${_uenv_mode}" = "help" ]; then
		_sys_py lifecycle help -- update-environment
		unset _uenv_mode
		return 0
	fi
	unset _uenv_mode

	_ui_step "Sincronizando componentes do Universal Environment..."
	_uenv_list="$(_sys_py lifecycle env-components -- "${HOME:-}" "${XDG_CONFIG_HOME:-}" "1" 2> "/dev/null" || true)"
	_uenv_count=0
	_uenv_fails=0
	_uenv_prev_defer="${_SHELL_DEFER_RELOAD:-0}"
	_SHELL_DEFER_RELOAD=1
	_SHELL_RELOAD_PENDING=0
	if [ -n "${_uenv_list}" ]; then
		_uenv_nl="$(printf '\n_')"
		_uenv_nl="${_uenv_nl%_}"
		_uenv_rest="${_uenv_list}"
		while [ -n "${_uenv_rest}" ]; do
			case "${_uenv_rest}" in
				*"${_uenv_nl}"*)
					_uenv_comp="${_uenv_rest%%"${_uenv_nl}"*}"
					_uenv_rest="${_uenv_rest#*"${_uenv_nl}"}"
					;;
				*)
					_uenv_comp="${_uenv_rest}"
					_uenv_rest=""
					;;
			esac
			[ -n "${_uenv_comp}" ] || continue
			_uenv_count=$((_uenv_count + 1))
			if command -v "update-${_uenv_comp}" > "/dev/null" 2>&1; then
				"update-${_uenv_comp}" "$@" || _uenv_fails=$((_uenv_fails + 1))
			else
				_ui_warn "Comando 'update-${_uenv_comp}' indisponível."
				_uenv_fails=$((_uenv_fails + 1))
			fi
		done
		unset _uenv_nl _uenv_rest
	fi
	unset _uenv_list _uenv_comp

	if [ "${_uenv_count}" -eq 0 ]; then
		_ui_info "Nenhum componente residente do Universal Environment detectado."
	elif [ "${_uenv_fails}" -gt 0 ]; then
		_ui_warn "update-environment concluído com ${_uenv_fails} falha(s) em ${_uenv_count} componente(s)."
	else
		_ui_ok "Componentes do ecossistema (${_uenv_count}) sincronizados com sucesso!"
	fi

	_SHELL_DEFER_RELOAD="${_uenv_prev_defer}"
	if [ "${_SHELL_RELOAD_PENDING:-0}" = "1" ] && [ "${_SHELL_DEFER_RELOAD:-0}" != "1" ]; then
		unset _SHELL_RELOAD_PENDING
		_ui_info "Recarregando ambiente do shell..."
		_uenv_rc=""
		if [ -n "${ZSH_VERSION:-}" ]; then
			_uenv_rc="zsh"
		elif [ -n "${BASH_VERSION:-}" ]; then
			_uenv_rc="bash"
		elif [ -n "${KSH_VERSION:-}" ]; then
			_uenv_rc="ksh"
		else
			_uenv_rc="$(_detect_shell 2> "/dev/null" || echo "sh")"
		fi
		[ -f "${HOME}/.${_uenv_rc}rc" ] && . "${HOME}/.${_uenv_rc}rc" 2> "/dev/null" || true
		unset _uenv_rc
	elif [ "${_SHELL_DEFER_RELOAD:-0}" != "1" ]; then
		unset _SHELL_RELOAD_PENDING
	fi

	if [ "${_uenv_fails}" -gt 0 ]; then
		unset _uenv_count _uenv_fails _uenv_prev_defer
		return 1
	fi
	unset _uenv_count _uenv_fails _uenv_prev_defer
	return 0
}

### --------------------------------
### UPDATE ALL PACKAGES
### --------------------------------
update-all() {
	_uall_mode="$(_sys_parse_mode "$@")"
	if [ "${_uall_mode}" = "info" ]; then
		_shell_cmd_info "upall"
		unset _uall_mode
		return 0
	fi
	if [ "${_uall_mode}" = "help" ]; then
		_sys_py lifecycle help -- update-all
		unset _uall_mode
		return 0
	fi

	_uall_is_query=0
	if [ "${_uall_mode}" = "status" ] || [ "${_uall_mode}" = "dry-run" ]; then
		_uall_is_query=1
	fi
	unset _uall_mode

	_uall_had_cp=0
	_uall_prev_cp=""
	if [ -n "${_ZFS_CP_DONE_SYSTEM+x}" ]; then
		_uall_had_cp=1
		_uall_prev_cp="${_ZFS_CP_DONE_SYSTEM}"
	fi
	_ZFS_CP_DONE_SYSTEM=0
	_uall_fails=0

	if [ "${_uall_is_query}" -eq 1 ]; then
		_ui_banner "Diagnóstico & Auditoria Global do Ecossistema"
		update-system "$@" || _uall_fails=$((_uall_fails + 1))
	else
		_ui_banner "Iniciando Atualização Geral do Ecossistema"
		if command -v zfs-checkpoint > "/dev/null" 2>&1 && zfs-checkpoint system; then
			_ZFS_CP_DONE_SYSTEM=1
		fi
		update-system "$@" || _uall_fails=$((_uall_fails + 1))
	fi

	printf '\n'
	update-packages "$@" || _uall_fails=$((_uall_fails + 1))

	printf '\n'
	update-tools "$@" || _uall_fails=$((_uall_fails + 1))

	printf '\n'
	update-environment "$@" || _uall_fails=$((_uall_fails + 1))

	if [ "${_uall_is_query}" -eq 0 ]; then
		printf '\n'
		clean-system || _uall_fails=$((_uall_fails + 1))
		if [ "${_uall_fails}" -gt 0 ]; then
			_ui_warn "Atualização Geral concluída com ${_uall_fails} etapa(s) com falha!"
		else
			_ui_banner "Atualização Geral Concluída com Sucesso!"
		fi
	else
		if [ "${_uall_fails}" -gt 0 ]; then
			_ui_warn "Diagnóstico & Auditoria Global concluídos com ${_uall_fails} etapa(s) com falha!"
		else
			_ui_banner "Diagnóstico & Auditoria Global Concluídos!"
		fi
	fi

	if [ "${_uall_had_cp}" -eq 1 ]; then
		_ZFS_CP_DONE_SYSTEM="${_uall_prev_cp}"
	else
		unset _ZFS_CP_DONE_SYSTEM
	fi
	_uall_rc=0
	if [ "${_uall_fails}" -gt 0 ]; then
		_uall_rc=1
	fi
	if [ -t 0 ]; then
		if [ -n "${ZSH_VERSION:-}" ]; then
			while IFS= read -r -t 0 -k 1 _ 2> "/dev/null"; do :; done
		elif [ -n "${BASH_VERSION:-}" ]; then
			while IFS= read -r -t 0 -n 1 _ 2> "/dev/null"; do :; done
		fi
	fi
	unset _uall_is_query _uall_had_cp _uall_prev_cp _uall_fails
	return "${_uall_rc}"
}

### --------------------------------
### POWEROFF & REBOOT SYSTEM
### --------------------------------
poweroff() {
	_pwr_os="$(_sys_get_os)"
	_pwr_flag="-h"
	_pwr_rc=0
	case "${_pwr_os}" in
		windows)
			unset _pwr_os _pwr_flag
			shutdown.exe /s /t 0 "$@"
			return $?
			;;
		illumos|sunos)
			unset _pwr_os _pwr_flag
			_as_root command poweroff "$@"
			return $?
			;;
		freebsd|openbsd|netbsd)
			_pwr_flag="-p"
			;;
	esac
	_as_root shutdown "${_pwr_flag}" now "$@" || _pwr_rc=$?
	unset _pwr_os _pwr_flag
	return "${_pwr_rc}"
}

reboot() {
	_pwr_os="$(_sys_get_os)"
	case "${_pwr_os}" in
		windows)
			unset _pwr_os
			shutdown.exe /r /t 0 "$@"
			return $?
			;;
		*)
			unset _pwr_os
			_as_root shutdown -r now "$@"
			return $?
			;;
	esac
}
