function update-zig -d "Atualiza toolchain Zig via zvm ou zigup"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-zig [opções] (alias: upzig)"; return 0
            case '-s' '--status'
                _ui_ok (command zig version 2>/dev/null; or echo "zig")
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] zvm upgrade / zigup master"; return 0
        end
    end
    if type -q zvm
        _ui_step "Atualizando Zig via zvm..."
        command zvm upgrade; and _ui_ok "Zig atualizado!"
    else if type -q zigup
        _ui_step "Atualizando Zig via zigup..."
        command zigup master; and _ui_ok "Zig atualizado!"
    else
        _ui_err "zvm ou zigup não encontrado."; return 127
    end
end
