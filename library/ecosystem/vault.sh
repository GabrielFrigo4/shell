# ----------------------------------------------------------------
# Library: Universal Vault Self-Healing Dispatcher
# ----------------------------------------------------------------

### --------------------------------
### VAULT RUN & DISPATCHER
### --------------------------------
_vault_find_repo() {
	local _cand
	for _cand in \
		"${VAULT_DIR:-}" \
		"${XDG_DATA_HOME:-${HOME}/.local/share}/vault" \
		"${HOME}/.local/share/vault" \
		"${HOME}/.vault" \
		"/usr/local/share/vault"; do
		[ -n "${_cand}" ] || continue
		if [ -e "${_cand}/.git" ] || [ -f "${_cand}/vault.sh" ]; then
			printf '%s\n' "${_cand}"
			return 0
		fi
	done
	return 1
}

_vault_clone_repo() {
	local _dest="${1:-${XDG_DATA_HOME:-${HOME}/.local/share}/vault}"
	mkdir -p "$(dirname "${_dest}")" 2> "/dev/null" || true
	if command -v gh > "/dev/null" 2>&1 && gh repo clone "GabrielFrigo4/vault" "${_dest}" 2> "/dev/null"; then
		chmod 0700 "${_dest}" "${_dest}/vault.sh" 2> "/dev/null" || true
		return 0
	fi
	if git clone "git@github.com:GabrielFrigo4/vault.git" "${_dest}"; then
		chmod 0700 "${_dest}" "${_dest}/vault.sh" 2> "/dev/null" || true
		return 0
	fi
	return 1
}

vault-run() {
	case "${1:-}" in
		-h|--help|help)
			cat <<- 'EOF'
			Uso: vault [subcomando] [argumentos...] (alias: vlt)

			Despachante autocurável do Universal Vault (clona se ausente e executa vault.sh).
			EOF
			return 0
			;;
		-i|--info) _shell_cmd_info "vault"; return 0 ;;
	esac
	local _target _exec_sh
	_target="$(_vault_find_repo || true)"
	if [ -z "${_target}" ]; then
		_target="${XDG_DATA_HOME:-${HOME}/.local/share}/vault"
		_ui_step "Vault não localizado; clonando repositório privado em ${_target}..."
		_vault_clone_repo "${_target}" || { _ui_err "Falha ao clonar Universal Vault (verifique chave SSH/gh auth)."; return 1; }
	fi
	_exec_sh="$(command -v sh 2> "/dev/null" || echo "sh")"
	VAULT_DIR="${_target}" "${_exec_sh}" "${_target}/vault.sh" "$@"
}

alias vault="vault-run"
alias vlt="vault-run"
