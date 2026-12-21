function update-composer -d "Atualiza pacotes globais do Composer"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-composer [opções] (alias: upcomposer)"; return 0
            case '-s' '--status'
                type -q composer; or return 127
                _ui_ok (command composer --version 2>/dev/null | head -n 1)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] composer global update"; return 0
        end
    end
    type -q composer; or begin; _ui_err "composer não encontrado."; return 127; end
    _ui_step "Atualizando pacotes globais via Composer..."
    command composer global update; and _ui_ok "Composer atualizado!"
end
