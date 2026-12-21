function update-setup -d "Atualiza o clone local do Universal Setup via git pull sem executar receitas"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-setup [opções] (aliases: upstp, upsetup)"
                echo ""
                echo "Atualiza o clone local do Universal Setup sem executar receitas."
                echo ""
                echo "Opções:"
                echo "  -s, --status    Audita o status do repositório Git do Setup"
                echo "  -d, --doctor    Executa diagnóstico do Setup (setup.sh doctor)"
                echo "  -n, --dry-run   Simula a atualização sem alterar arquivos"
                echo "  --install       Clona o Setup em ~/.local/share/setup caso ausente"
                echo "  -h, --help      Exibe esta ajuda"
                return 0
        end
    end

    set -l mode "update"
    for arg in $argv
        switch $arg
            case '-s' '--status'
                set mode "status"
            case '-d' '--doctor'
                set mode "doctor"
            case '-n' '--dry-run'
                set mode "dry-run"
            case '--install'
                set mode "install"
        end
    end

    set -l target ""
    set -l candidates "$SETUP_DIR" "/usr/local/share/setup" "$HOME/.local/share/setup" "$HOME/.config/setup" "$HOME/.setup"
    for cand in $candidates
        if test -n "$cand"
            if test -e "$cand/.git"; or test -f "$cand/setup.sh"
                set target "$cand"
                break
            end
        end
    end

    if test -z "$target"
        if test "$mode" = "install"
            set target "$HOME/.local/share/setup"
            _ui_step "Clonando Universal Setup em $target..."
            mkdir -p (dirname "$target") 2>/dev/null
            if type -q gh; and gh repo clone "GabrielFrigo4/setup" "$target" 2>/dev/null
                chmod 0755 "$target/setup.sh" "$target/bootstrap.sh" "$target/.githooks/"* 2>/dev/null
                _ui_ok "Universal Setup clonado em $target!"
                return 0
            else if git clone "https://github.com/GabrielFrigo4/setup.git" "$target"
                chmod 0755 "$target/setup.sh" "$target/bootstrap.sh" "$target/.githooks/"* 2>/dev/null
                _ui_ok "Universal Setup clonado em $target!"
                return 0
            end
            _ui_err "Falha ao clonar Universal Setup."
            return 1
        end
        _ui_info "Nenhum repositório do Setup encontrado."
        return 1
    end

    if test "$mode" = "status"
        _ui_step "Auditando Universal Setup em $target..."
        git -C "$target" status -s -b
        return 0
    else if test "$mode" = "dry-run"
        _ui_sub "[DRY-RUN PULL] $target"
        return 0
    else if test "$mode" = "doctor"
        sh "$target/setup.sh" doctor
        return $status
    end

    _ui_step "Atualizando Universal Setup em $target..."
    _git_pull_resilient "$target" --clean-prod
    chmod 0755 "$target/setup.sh" "$target/bootstrap.sh" "$target/.githooks/"* 2>/dev/null
    _ui_ok "Universal Setup atualizado com sucesso!"
end
