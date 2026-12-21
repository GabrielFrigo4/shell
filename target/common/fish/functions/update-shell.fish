function update-shell -d "Atualiza o repositório Universal Shell via git pull"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-shell [opções] (alias: upsh)"
                echo ""
                echo "Atualiza o repositório Universal Shell via git pull resiliente e recarrega."
                echo ""
                echo "Opções:"
                echo "  -s, --status    Audita o status do repositório Git local sem puxar"
                echo "  -n, --dry-run   Simula a sincronização sem efetuar pull"
                echo "  -h, --help      Exibe esta ajuda"
                return 0
        end
    end

    set -l target ""
    set -l candidates "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
    for cand in $candidates
        if test -n "$cand"; and test -d "$cand/.git"
            set target "$cand"
            break
        end
    end

    if test -z "$target"
        _ui_info "Repositório do Universal Shell não encontrado."
        return 1
    end

    set -l mode "update"
    for arg in $argv
        switch $arg
            case '-s' '--status'
                set mode "status"
            case '-n' '--dry-run'
                set mode "dry-run"
        end
    end

    if test "$mode" = "status"
        _ui_step "Auditando repositório do Universal Shell em $target..."
        git -C "$target" status -s -b
        return 0
    else if test "$mode" = "dry-run"
        _ui_step "[DRY-RUN] Atualização do Universal Shell em $target..."
        _ui_sub "git -C $target pull --ff-only"
        return 0
    end

    _ui_step "Atualizando Universal Shell em $target..."
    _git_pull_resilient "$target" --clean-prod
    _ui_ok "Universal Shell atualizado com sucesso!"
end
