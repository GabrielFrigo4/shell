function update-go -d "Atualiza binários Go via gup"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-go [opções] (alias: upgo)"; return 0
            case '-s' '--status'
                type -q go; or return 127
                _ui_ok (command go version 2>/dev/null)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] gup update"; return 0
        end
    end
    type -q go; or begin; _ui_err "go não encontrado."; return 127; end
    type -q gup; or begin; _ui_warn "gup não instalado."; return 0; end
    _ui_step "Atualizando binários Go via gup..."
    command gup update; and _ui_ok "Binários Go atualizados!"
end
