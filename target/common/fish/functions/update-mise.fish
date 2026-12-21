function update-mise -d "Atualiza ferramentas via mise"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-mise [opções] (alias: upmise)"; return 0
            case '-s' '--status'
                type -q mise; or return 127
                _ui_ok (command mise --version 2>/dev/null)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] mise upgrade"; return 0
        end
    end
    type -q mise; or begin; _ui_err "mise não encontrado."; return 127; end
    _ui_step "Atualizando ferramentas via mise..."
    command mise upgrade; and _ui_ok "Ferramentas mise atualizadas!"
end
