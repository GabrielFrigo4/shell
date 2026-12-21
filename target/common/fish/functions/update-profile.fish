function update-profile -d "Atualiza Universal Profile e sincroniza dotfiles"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-profile [opções] (alias: uprc, upprofile, sync-profile)"
                echo ""
                echo "Atualiza o repositório Universal Profile e sincroniza dotfiles."
                return 0
        end
    end

    set -l target ""
    set -l candidates "$PROFILE_DIR" "$HOME/.local/share/profile" "$HOME/.config/profile" "$HOME/.profile.d"
    for cand in $candidates
        if test -n "$cand"; and test -d "$cand/.git"
            set target "$cand"
            break
        end
    end

    if test -z "$target"
        _ui_info "Repositório do Universal Profile não encontrado."
        return 1
    end

    for arg in $argv
        switch $arg
            case '-s' '--status'
                _ui_step "Status do Universal Profile em: $target..."
                git -C "$target" status -s -b
                return 0
            case '-n' '--dry-run'
                _ui_step "[DRY-RUN] Atualização do Universal Profile em: $target..."
                _ui_sub "git -C $target pull --ff-only"
                return 0
        end
    end

    _ui_step "Atualizando Universal Profile em: $target..."
    _git_pull_resilient "$target" --clean-prod
    if test -f "$target/profile.sh"
        _ui_sub "Sincronizando dotfiles via profile.sh..."
        sh "$target/profile.sh" sync $argv
    end
    _ui_ok "Universal Profile atualizado e sincronizado com sucesso!"
end
