function update-bun -d "Atualiza pacotes globais via Bun"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-bun [opções] (alias: upbun)"; return 0
            case '-s' '--status'
                type -q bun; or return 127
                _ui_ok "bun "(command bun --version 2>/dev/null; or echo "?")
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] bun update -g"; return 0
        end
    end
    type -q bun; or begin; _ui_err "bun não encontrado."; return 127; end
    _ui_step "Atualizando pacotes globais via Bun..."
    command bun update -g; and _ui_ok "Pacotes globais do Bun atualizados!"
end
