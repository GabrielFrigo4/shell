# ----------------------------------------------------------------
# Library: Native System Container Orchestrators
# ----------------------------------------------------------------

### ================================
### FREEBSD CONTAINER BASTILLE
### ================================
freebsd-container() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				cat <<- 'EOF'
				Uso: fbc [subcomando] [argumentos...] (alias: freebsd-container)

				Orquestrador nativo de FreeBSD Jails via BastilleBSD (exclusivo FreeBSD):

				Subcomandos:
				  create [nome] [release] [ip]  Cria Jail FreeBSD configurada
				  bootstrap [nome]              Instala Universal Shell/Profile na Jail
				  destroy [nome]                Remove a Jail Bastille
				  --start, -s, start, up        Inicia a Jail
				  --stop, -c, stop, down        Para a Jail
				  --restart, -r, restart        Reinicia a Jail
				  --status, -l, status, list    Lista Jails
				  --console, console            Abre console da Jail
				  ssh [...]                     Conecta via SSH na Jail
				  [cmd...]                      Sem argumentos abre console; com args executa
				EOF
				return 0
				;;
		esac
	fi

	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" != "freebsd" ]; then
		_ui_err "fbc (BastilleBSD) é exclusivo do FreeBSD (SO atual: '${_host_os}')."
		return 1
	fi
	_hyp_require_not_container "fbc" || return 1

	if ! command -v bastille > "/dev/null" 2>&1; then
		_ui_err "BastilleBSD não encontrado. Instale com 'pkg install bastille' ou via Setup."
		return 1
	fi

	local _jail_name="${FREEBSD_JAIL_NAME:-freebsd}"
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1

	case "${_action}" in
		create|init)
			local _target_jail="${1:-${_jail_name}}"
			local _rel="${2:-$(freebsd-version -u 2> "/dev/null" | cut -d- -f1,2 || echo "15.1-RELEASE")}"
			local _jip="${3:-192.168.10.10}"
			local _no_boot=0 _arg=""
			for _arg in "$@"; do [ "${_arg}" = "--no-bootstrap" ] && _no_boot=1; done
			_ui_step "Provisionando Jail FreeBSD '${_target_jail}' (${_rel}, ${_jip})..."
			if [ -f "/usr/local/etc/bastille/bastille.conf" ] && [ "$(sysrc -qn zfs_enable 2> "/dev/null" || true)" = "YES" ]; then
				if [ "$(sysrc -f /usr/local/etc/bastille/bastille.conf -qn bastille_zfs_enable 2> "/dev/null" || true)" != "YES" ]; then
					local _zpool="$(zpool list -H -o name 2> "/dev/null" | head -n 1 || true)"
					[ -n "${_zpool}" ] && _as_root sysrc -f /usr/local/etc/bastille/bastille.conf bastille_zfs_enable="YES" bastille_zfs_zpool="${_zpool}" > "/dev/null" 2>&1 || true
				fi
			fi
			if [ ! -f "/usr/local/bastille/releases/${_rel}/COPYRIGHT" ]; then
				_as_root bastille bootstrap "${_rel}" < "/dev/null" || return 1
			fi
			_as_root bastille create "${_target_jail}" "${_rel}" "${_jip}" || return 1
			_as_root bastille start "${_target_jail}" || return 1
			if [ "${_no_boot}" -eq 0 ]; then
				freebsd-container bootstrap "${_target_jail}" || return 1
			fi
			_ui_ok "Jail '${_target_jail}' pronta!"
			;;
		bootstrap)
			local _target_jail="${1:-${_jail_name}}"
			_hyp_bastille_ensure_up "${_target_jail}"
			_ui_step "Instalando Universal Shell/Profile na Jail '${_target_jail}'..."
			_as_root bastille cmd "${_target_jail}" /bin/sh -c '
				set -eu
				env ASSUME_ALWAYS_YES=yes pkg bootstrap -f || true
				env ASSUME_ALWAYS_YES=yes pkg install -y git curl zsh
				_z="$(command -v zsh 2> "/dev/null" || true)"
				if [ -n "${_z}" ]; then
					grep -qx "${_z}" /etc/shells 2> "/dev/null" || echo "${_z}" >> /etc/shells
					pw usermod root -s "${_z}" > "/dev/null" 2>&1 || true
				fi
				if [ -d /usr/local/share/shell/.git ]; then
					git -C /usr/local/share/shell pull --ff-only
				else
					git clone https://github.com/GabrielFrigo4/shell.git /usr/local/share/shell
				fi
				mkdir -p /root/.local/share
				for _r in setup profile; do
					_d="/root/.local/share/${_r}"
					if [ -d "${_d}/.git" ]; then git -C "${_d}" pull --ff-only; else git clone "https://github.com/GabrielFrigo4/${_r}.git" "${_d}"; fi
				done
				SHELL_CONTEXT=container sh /usr/local/share/shell/install.sh
				if [ -f /root/.local/share/profile/profile.sh ]; then
					sh /root/.local/share/profile/profile.sh sync
				fi
				pkg clean -ay > "/dev/null" 2>&1 || true
			'
			;;
		destroy|rm|delete)
			local _target_jail="${1:-${_jail_name}}"
			_ui_step "Removendo Jail FreeBSD '${_target_jail}'..."
			_as_root bastille stop "${_target_jail}" > "/dev/null" 2>&1 || true
			_as_root bastille destroy -ayf "${_target_jail}" 2> "/dev/null" || _as_root bastille destroy -y "${_target_jail}"
			if [ -n "${FREEBSD_JAIL_IP:-}" ] && [ -f "${HOME}/.ssh/known_hosts" ] && command -v ssh-keygen > "/dev/null" 2>&1; then
				ssh-keygen -R "${FREEBSD_JAIL_IP}" > "/dev/null" 2>&1 || true
			fi
			;;
		--start|-s|start|up)
			_ui_step "Iniciando Jail FreeBSD (${_jail_name})..."
			_as_root bastille start "${_jail_name}"
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_ui_step "Parando Jail FreeBSD (${_jail_name})..."
			_as_root bastille stop "${_jail_name}"
			;;
		--restart|-r|restart|reboot)
			_ui_step "Reiniciando Jail FreeBSD (${_jail_name})..."
			_as_root bastille restart "${_jail_name}"
			;;
		--status|--list|-l|status|list|info)
			_as_root bastille list
			;;
		--console|console)
			_hyp_bastille_ensure_up "${_jail_name}"
			_as_root bastille console "${_jail_name}"
			;;
		ssh)
			local _fb_ip="${FREEBSD_JAIL_IP:-${FREEBSD_HOST_IP:-}}"
			[ -n "${_fb_ip}" ] || { _ui_err "FREEBSD_JAIL_IP/FREEBSD_HOST_IP não configurado."; return 1; }
			_hyp_ssh_connect "${FREEBSD_HOST_USER:-${USER:-freebsd}}" "${_fb_ip}" "$@"
			;;
		"")
			_hyp_bastille_ensure_up "${_jail_name}"
			_as_root bastille console "${_jail_name}"
			;;
		*)
			_hyp_bastille_ensure_up "${_jail_name}"
			_as_root bastille cmd "${_jail_name}" "${_action}" "$@"
			;;
	esac
}
unalias fbc > "/dev/null" 2>&1 || true
fbc() { freebsd-container "$@"; }

### ================================
### LINUX CONTAINER INCUS
### ================================
linux-container() {
	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				cat <<- 'EOF'
				Uso: lxc [subcomando] [argumentos...] (alias: linux-container)

				Orquestrador nativo de containers de sistema Linux via Incus (exclusivo Linux):

				Subcomandos:
				  create [nome] [imagem]      Cria container Incus (padrão: images:debian/13)
				  bootstrap [nome]            Instala Universal Shell/Profile no container
				  destroy [nome]              Remove container Incus
				  --start, -s, start, up      Inicia o container Incus
				  --stop, -c, stop, down      Para o container Incus
				  --restart, -r, restart      Reinicia o container Incus
				  --status, -l, status, list  Lista containers Incus
				  --console, console          Abre console interativo do container
				  ssh [...]                   Conecta via SSH no container
				  [cmd...]                    Sem argumentos abre shell; com args executa
				EOF
				return 0
				;;
		esac
	fi

	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" != "linux" ]; then
		_ui_err "lxc (Incus) é exclusivo do Linux (SO atual: '${_host_os}')."
		return 1
	fi
	_hyp_require_not_container "lxc" || return 1

	if ! command -v incus > "/dev/null" 2>&1; then
		_ui_err "Incus não encontrado. Instale o Incus ou execute Setup linux/container/incus.sh."
		return 1
	fi

	local _container_name="${LINUX_CONTAINER_NAME:-debian}"
	local _action="${1:-}"
	[ "$#" -ge 1 ] && shift 1

	case "${_action}" in
		create|init)
			local _target_ct="${1:-${_container_name}}"
			local _image="${2:-images:debian/13}"
			local _no_boot=0 _arg=""
			for _arg in "$@"; do [ "${_arg}" = "--no-bootstrap" ] && _no_boot=1; done
			_ui_step "Provisionando container Incus '${_target_ct}' (${_image})..."
			incus launch "${_image}" "${_target_ct}" || return 1
			if [ "${_no_boot}" -eq 0 ]; then
				linux-container bootstrap "${_target_ct}" || return 1
			fi
			_ui_ok "Container '${_target_ct}' pronto!"
			;;
		bootstrap)
			local _target_ct="${1:-${_container_name}}"
			_hyp_incus_ensure_up "${_target_ct}"
			_ui_step "Instalando Universal Shell/Profile no container '${_target_ct}'..."
			incus exec "${_target_ct}" -- /usr/bin/env sh -c '
				set -eu
				if command -v apt > "/dev/null" 2>&1; then
					apt update && apt install -y git curl zsh sudo
				elif command -v dnf > "/dev/null" 2>&1; then
					dnf install -y git curl zsh sudo && dnf clean all > "/dev/null" 2>&1 || true
				elif command -v pacman > "/dev/null" 2>&1; then
					pacman -Sy --noconfirm git curl zsh sudo && pacman -Scc --noconfirm > "/dev/null" 2>&1 || true
				fi
				_z="$(command -v zsh 2> "/dev/null" || true)"
				if [ -n "${_z}" ]; then
					grep -qx "${_z}" /etc/shells 2> "/dev/null" || echo "${_z}" >> /etc/shells
					chsh -s "${_z}" "$(id -un)" > "/dev/null" 2>&1 || usermod -s "${_z}" "$(id -un)" > "/dev/null" 2>&1 || true
				fi
				mkdir -p "${HOME}/.local/share"
				for _r in setup shell profile; do
					_d="${HOME}/.local/share/${_r}"
					if [ -d "${_d}/.git" ]; then git -C "${_d}" pull --ff-only; else git clone "https://github.com/GabrielFrigo4/${_r}.git" "${_d}"; fi
				done
				SHELL_CONTEXT=container sh "${HOME}/.local/share/shell/install.sh"
				[ -f "${HOME}/.local/share/profile/profile.sh" ] && sh "${HOME}/.local/share/profile/profile.sh" sync
				if command -v apt-get > "/dev/null" 2>&1; then
					apt-get clean > "/dev/null" 2>&1 || true
					rm -f /var/cache/apt/archives/*.deb /var/cache/apt/archives/partial/* > "/dev/null" 2>&1 || true
					rm -rf /var/lib/apt/lists/* > "/dev/null" 2>&1 || true
				fi
			'
			;;
		destroy|rm|delete)
			local _target_ct="${1:-${_container_name}}"
			local _ct_ip=""
			_ct_ip="$(incus list "${_target_ct}" -c 4 --format csv 2> "/dev/null" | awk '{print $1; exit}' || true)"
			_ui_step "Removendo container Incus '${_target_ct}'..."
			incus delete --force "${_target_ct}"
			if [ -n "${_ct_ip}" ] && [ -f "${HOME}/.ssh/known_hosts" ] && command -v ssh-keygen > "/dev/null" 2>&1; then
				ssh-keygen -R "${_ct_ip}" > "/dev/null" 2>&1 || true
			fi
			;;
		--start|-s|start|up)
			_ui_step "Iniciando container Linux Incus (${_container_name})..."
			incus start "${_container_name}"
			;;
		--stop|--close|-c|-k|stop|down|poweroff)
			_ui_step "Parando container Linux Incus (${_container_name})..."
			incus stop "${_container_name}"
			;;
		--restart|-r|restart|reboot)
			_ui_step "Reiniciando container Linux Incus (${_container_name})..."
			incus restart "${_container_name}"
			;;
		--status|--list|-l|status|list|info)
			incus list
			;;
		--console|console)
			_hyp_incus_ensure_up "${_container_name}"
			if [ "$#" -gt 0 ]; then
				incus exec "${_container_name}" -- "$@"
			else
				_hyp_incus_login_shell "${_container_name}"
			fi
			;;
		ssh)
			local _ct_ip="${LINUX_CONTAINER_IP:-${LINUX_HOST_IP:-}}"
			[ -n "${_ct_ip}" ] || _ct_ip="$(incus list "${_container_name}" -c 4 --format csv 2> "/dev/null" | awk '{print $1; exit}' || true)"
			[ -n "${_ct_ip}" ] || { _ui_err "IP do container '${_container_name}' não resolvido."; return 1; }
			_hyp_ssh_connect "${LINUX_HOST_USER:-${USER:-debian}}" "${_ct_ip}" "$@"
			;;
		"")
			_hyp_incus_ensure_up "${_container_name}"
			_hyp_incus_login_shell "${_container_name}"
			;;
		*)
			_hyp_incus_ensure_up "${_container_name}"
			incus exec "${_container_name}" -- "${_action}" "$@"
			;;
	esac
}
unalias lxc > "/dev/null" 2>&1 || true
lxc() { linux-container "$@"; }

### ================================
### UNIVERSAL CONTAINER DISPATCHER
### ================================
unalias container cntr > "/dev/null" 2>&1 || true
container() {
	local _host_os="$(_hyp_get_os)"
	if [ "${_host_os}" = "macos" ]; then
		if [ -x "/usr/local/bin/container" ] || [ -x "/opt/homebrew/bin/container" ] || [ -x "/usr/bin/container" ]; then
			command container "$@"
			return $?
		fi
	fi

	if [ "$#" -gt 0 ]; then
		case "$1" in
			-h|--help|help)
				cat <<- 'EOF'
				Uso: container [subcomando] [argumentos...] (alias: cntr)

				Despachante unificado de containers de sistema:
				  • No Linux:   Incus (lxc)
				  • No FreeBSD: BastilleBSD (fbc)
				  • No macOS:   Apple container CLI (quando presente)

				Execute 'lxc --help' ou 'fbc --help' para opções detalhadas.
				EOF
				return 0
				;;
		esac
	fi

	case "${_host_os}" in
		linux)   linux-container "$@" ;;
		freebsd) freebsd-container "$@" ;;
		*)
			_ui_err "Containers de sistema (fbc/lxc) estão disponíveis no FreeBSD (Bastille) e Linux (Incus)."
			return 1
			;;
	esac
}
cntr() { container "$@"; }
