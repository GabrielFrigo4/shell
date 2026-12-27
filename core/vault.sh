# ----------------------------------------------------------------
# Core: Universal Vault & SSH Key Loader
# ----------------------------------------------------------------

### ================================
### VAULT LOADER & SSH
### ================================

if [ -z "${VAULT_DIR:-}" ]; then
	if [ -d "${HOME}/.local/share/vault" ]; then
		VAULT_DIR="${HOME}/.local/share/vault"
	elif [ -d "${HOME}/.config/vault" ]; then
		VAULT_DIR="${HOME}/.config/vault"
	elif [ -d "${HOME}/.vault" ]; then
		VAULT_DIR="${HOME}/.vault"
	else
		VAULT_DIR="${HOME}/.local/share/vault"
	fi
fi
export VAULT_DIR

### --------------------------------
### VAULT ENVIRONMENT
### --------------------------------
_vault_load_runtime() {
	[ -n "${_VAULT_RUNTIME_LOADED:-}" ] && return 0
	if [ -f "${VAULT_DIR}/vault.sh" ]; then
		. "${VAULT_DIR}/vault.sh"
		_VAULT_RUNTIME_LOADED=1
		return 0
	fi
	return 1
}

if [ -f "${VAULT_DIR}/core/env.sh" ]; then
	. "${VAULT_DIR}/core/env.sh"
	if [ -z "${_VAULT_RUNTIME_LOADED:-}" ]; then
		vault_keys()        { _vault_load_runtime && vault_keys "$@"; }
		vault_ssh_config()  { _vault_load_runtime && vault_ssh_config "$@"; }
		vault_status()      { _vault_load_runtime && vault_status "$@"; }
		vault_lock()        { _vault_load_runtime && vault_lock "$@"; }
		vault_unlock()      { _vault_load_runtime && vault_unlock "$@"; }
		vault_perms()       { _vault_load_runtime && vault_perms "$@"; }
		vault_audit()       { _vault_load_runtime && vault_audit "$@"; }
		vault_age_keygen()  { _vault_load_runtime && vault_age_keygen "$@"; }
		vault_age_encrypt() { _vault_load_runtime && vault_age_encrypt "$@"; }
		vault_age_decrypt() { _vault_load_runtime && vault_age_decrypt "$@"; }
		vault_backup()      { _vault_load_runtime && vault_backup "$@"; }

		alias vault-keys=vault_keys 2> "/dev/null" || true
		alias vault-ssh-config=vault_ssh_config 2> "/dev/null" || true
		alias vault-status=vault_status 2> "/dev/null" || true
		alias vault-lock=vault_lock 2> "/dev/null" || true
		alias vault-unlock=vault_unlock 2> "/dev/null" || true
		alias vault-perms=vault_perms 2> "/dev/null" || true
		alias vault-audit=vault_audit 2> "/dev/null" || true
		alias vault-age-keygen=vault_age_keygen 2> "/dev/null" || true
		alias vault-age-encrypt=vault_age_encrypt 2> "/dev/null" || true
		alias vault-age-decrypt=vault_age_decrypt 2> "/dev/null" || true
		alias vault-backup=vault_backup 2> "/dev/null" || true
	fi
elif [ -f "${VAULT_DIR}/vault.sh" ]; then
	. "${VAULT_DIR}/vault.sh"
	_VAULT_RUNTIME_LOADED=1
fi

### --------------------------------
### SSH KEYS
### --------------------------------
_ssh_cache_dir="${_SHELL_CACHE_DIR:-${XDG_RUNTIME_DIR:-/tmp}/.universal_shell_cache_${USER:-user}}"
_ssh_sig_file="${_ssh_cache_dir}/ssh_keys_sig"
_ssh_keys_dir="${VAULT_DIR}/keys/ssh"
[ -d "${_ssh_keys_dir}" ] || _ssh_keys_dir="${VAULT_DIR}/keys"
if [ -d "${_ssh_keys_dir}" ]; then
	_ssh_changed=0
	_ssh_sig="${SSH_AUTH_SOCK:-}|"
	if [ ! -r "${_ssh_sig_file}" ] || [ "${_ssh_keys_dir}" -nt "${_ssh_sig_file}" ]; then
		_ssh_changed=1
	fi
	for _ssh_k in "${_ssh_keys_dir}"/*; do
		[ -f "${_ssh_k}" ] || continue
		_ssh_sig="${_ssh_sig}${_ssh_k##*/};"
		if [ "${_ssh_changed}" -eq 0 ] && [ "${_ssh_k}" -nt "${_ssh_sig_file}" ]; then
			_ssh_changed=1
		fi
	done
	_ssh_prev=""
	[ -r "${_ssh_sig_file}" ] && IFS= read -r _ssh_prev < "${_ssh_sig_file}" 2> "/dev/null" || _ssh_prev=""
	if [ "${_ssh_changed}" -ne 0 ] || [ "${_ssh_sig}" != "${_ssh_prev}" ]; then
		command -v vault-keys > "/dev/null" 2>&1 && vault-keys --quiet > "/dev/null" 2>&1 || true
		[ -d "${_ssh_cache_dir}" ] || mkdir -p "${_ssh_cache_dir}" 2> "/dev/null" || true
		printf '%s\n' "${_ssh_sig}" >| "${_ssh_sig_file}" 2> "/dev/null" || true
	fi
fi
unset _ssh_cache_dir _ssh_sig_file _ssh_keys_dir _ssh_sig _ssh_prev _ssh_changed _ssh_k


### --------------------------------
### UPDATE VAULT
### --------------------------------
update-vault() {
	local _arg _target _v_mode _v_pull_rc _rc_name
	for _arg in "$@"; do
		case "${_arg}" in
			--help|-h)
				cat <<- 'EOF'
				Uso: update-vault [opções] (alias: upvt)

				Atualiza o repositório Universal Vault e mantém permissões e chaves seguras.

				Opções:
				  -s, --status    Audita o status Git do cofre ou executa vault-status
				  -k, --keys      Recarrega as chaves SSH do Vault no ssh-agent
				  -p, --perms     Auto-cura permissões restritas (0700/0600)
				  -n, --dry-run   Simula o pull sem aplicar alterações
				  -h, --help      Exibe esta ajuda
				EOF
				return 0
				;;
		esac
	done

	_target=""
	if [ -n "${VAULT_DIR:-}" ] && [ -e "${VAULT_DIR}/.git" ]; then
		_target="${VAULT_DIR}"
	elif [ -e "${HOME}/.local/share/vault/.git" ]; then
		_target="${HOME}/.local/share/vault"
	elif [ -e "${HOME}/.config/vault/.git" ]; then
		_target="${HOME}/.config/vault"
	elif [ -e "${HOME}/.vault/.git" ]; then
		_target="${HOME}/.vault"
	fi

	if [ -z "${_target}" ]; then
		_ui_info "Nenhum repositório de Vault encontrado em ~/.local/share/vault, ~/.config/vault ou ~/.vault."
		return 1
	fi

	_v_mode="update"
	for _arg in "$@"; do
		case "${_arg}" in
			--status|-s)  _v_mode="status" ;;
			--keys|-k)    _v_mode="keys" ;;
			--perms|-p)   _v_mode="perms" ;;
			--dry-run|-n) _v_mode="dry-run" ;;
		esac
	done

	if [ "${_v_mode}" = "status" ]; then
		_ui_step "Auditando Universal Vault em ${_target}..."
		command -v vault-status > "/dev/null" 2>&1 && vault-status || git -C "${_target}" status -s
		return 0
	elif [ "${_v_mode}" = "keys" ]; then
		_ui_step "Recarregando chaves SSH do Vault..."
		command -v vault-keys > "/dev/null" 2>&1 && vault-keys || _ui_warn "vault-keys indisponível"
		return 0
	elif [ "${_v_mode}" = "perms" ]; then
		_ui_step "Auto-curando permissões do Vault (0700/0600)..."
		command -v vault-perms > "/dev/null" 2>&1 && vault-perms || _ui_warn "vault-perms indisponível"
		return 0
	elif [ "${_v_mode}" = "dry-run" ]; then
		_ui_sub "[DRY-RUN PULL] ${_target}"
		return 0
	fi

	_ui_step "Atualizando Universal Vault em ${_target}..."
	_ui_sub "Sincronizando com o upstream com autoproteção..."
	_v_pull_rc=0
	if command -v _git_pull_resilient > "/dev/null" 2>&1; then
		_git_pull_resilient "${_target}" --clean-prod || _v_pull_rc=$?
	else
		git -C "${_target}" pull || _v_pull_rc=$?
	fi
	if [ "${_v_pull_rc}" -ne 0 ]; then
		_ui_err "Falha ao sincronizar ${_target} (exit ${_v_pull_rc})"
		return "${_v_pull_rc}"
	fi

	rm -f "${_SHELL_CACHE_DIR:-${XDG_RUNTIME_DIR:-/tmp}/.universal_shell_cache_${USER:-user}}/ssh_keys_sig" 2> "/dev/null" || true
	command -v vault-perms > "/dev/null" 2>&1 && { vault-perms || _ui_warn "vault-perms retornou aviso"; }
	command -v vault-keys > "/dev/null" 2>&1 && { vault-keys || _ui_warn "vault-keys retornou aviso"; }

	_ui_ok "Universal Vault atualizado com sucesso!"
	unset _VAULT_RUNTIME_LOADED
	if [ "${_SHELL_DEFER_RELOAD:-0}" = "1" ]; then
		_SHELL_RELOAD_PENDING=1
	else
		_ui_info "Recarregando ambiente do shell..."
		_rc_name=""
		if [ -n "${ZSH_VERSION:-}" ]; then
			_rc_name="zsh"
		elif [ -n "${BASH_VERSION:-}" ]; then
			_rc_name="bash"
		elif [ -n "${KSH_VERSION:-}" ]; then
			_rc_name="ksh"
		else
			_rc_name="$(_detect_shell 2> "/dev/null" || echo "sh")"
		fi
		[ -f "${HOME}/.${_rc_name}rc" ] && . "${HOME}/.${_rc_name}rc" 2> "/dev/null" || true
	fi
}
alias upvt="update-vault"
