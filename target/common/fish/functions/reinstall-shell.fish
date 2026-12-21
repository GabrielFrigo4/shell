function reinstall-shell -d "Atualiza e reinstala o Universal Shell preservando o contexto ativo"
    set -l target ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/install.sh"
            set target "$cand"
            break
        end
    end
    if test -z "$target"
        _ui_err "Repositório do Universal Shell não encontrado."
        return 1
    end
    _ui_step "Atualizando repositório do Universal Shell em $target..."
    _git_pull_resilient "$target" --clean-prod; or return 1
    set -l ctx (test -n "$SHELL_CONTEXT"; and echo "$SHELL_CONTEXT"; or echo "desktop")
    set -l ul (test -n "$SHELL_USERLAND"; and echo "$SHELL_USERLAND"; or echo "default")
    set -l rt (test -n "$SHELL_RUNTIME"; and echo "$SHELL_RUNTIME"; or echo "auto")
    set -l inst_args --context "$ctx" --userland "$ul" --runtime "$rt"
    _ui_sub "Reinstalando via install.sh com contexto '$ctx' (fish)..."
    sh "$target/install.sh" $inst_args $argv; or return 1
    _ui_info "Recarregando ambiente do Fish..."
    if test -f "$HOME/.config/fish/config.fish"
        source "$HOME/.config/fish/config.fish"
    end
    _ui_ok "Universal Shell totalmente reinstalado e recarregado!"
end
