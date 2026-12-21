function update-vault -d "Sincroniza o repositório Universal Vault e recarrega"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-vault [opções] (alias: upvt)"
                echo ""
                echo "Sincroniza segredos do Vault e recarrega chaves SSH."
                return 0
        end
    end

    set -l target ""
    set -l candidates "$VAULT_DIR" "$HOME/.local/share/vault" "$HOME/.config/vault" "$HOME/.vault"
    for cand in $candidates
        if test -n "$cand"; and test -d "$cand/.git"
            set target "$cand"
            break
        end
    end

    if test -z "$target"
        _ui_info "Repositório do Universal Vault não encontrado."
        return 1
    end

    for arg in $argv
        switch $arg
            case '-s' '--status'
                _ui_step "Status do Universal Vault em: $target..."
                git -C "$target" status -s -b
                return 0
            case '-k' '--keys'
                _ui_step "Sincronizando chaves SSH do Vault..."
                if type -q vault-keys
                    vault-keys
                else
                    _ui_warn "vault-keys indisponível"
                end
                return 0
            case '-p' '--perms'
                _ui_step "Auto-curando permissões do Vault..."
                if type -q vault-perms
                    vault-perms "$target"
                else
                    _ui_warn "vault-perms indisponível"
                end
                return 0
            case '-n' '--dry-run'
                _ui_step "[DRY-RUN] Atualização do Universal Vault em: $target..."
                _ui_sub "git -C $target pull --ff-only"
                return 0
        end
    end

    _ui_step "Atualizando Universal Vault em: $target..."
    _git_pull_resilient "$target" --clean-prod
    set -l _cache_dir "$HOME/.cache/shell"
    if set -q XDG_RUNTIME_DIR; and test -n "$XDG_RUNTIME_DIR"
        set -l _uid (id -un 2> "/dev/null")
        test -z "$_uid"; and set _uid "user"
        set _cache_dir "$XDG_RUNTIME_DIR/.universal_shell_cache_$_uid"
    end
    rm -f "$_cache_dir/ssh_keys_sig" 2> "/dev/null"
    type -q vault-perms; and vault-perms > "/dev/null" 2>&1
    type -q vault-keys; and vault-keys --quiet > "/dev/null" 2>&1
    _ui_ok "Universal Vault atualizado com sucesso!"
end
