function update-environment -d "Sincroniza repositórios residentes do Universal Environment"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-environment [opções] (alias: upenv)"
                return 0
        end
    end
    _ui_step "Sincronizando componentes do Universal Environment..."
    for cand in "$SETUP_DIR" "/usr/local/share/setup" "$HOME/.local/share/setup" "$HOME/.config/setup" "$HOME/.setup"
        if test -n "$cand"; and test -e "$cand/.git"
            update-setup $argv
            break
        end
    end
    update-shell $argv
    update-profile $argv
    update-vault $argv
    update-editors $argv
    _ui_ok "Componentes do ecossistema sincronizados!"
end
