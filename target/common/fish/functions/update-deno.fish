function update-deno -d "Atualiza o runtime Deno"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-deno [opções] (alias: updeno)"; return 0
            case '-s' '--status'
                type -q deno; or return 127
                _ui_ok (command deno --version 2>/dev/null | head -n 1)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] deno upgrade"; return 0
        end
    end
    type -q deno; or begin; _ui_err "deno não encontrado."; return 127; end
    _ui_step "Atualizando runtime Deno..."
    command deno upgrade; and _ui_ok "Deno atualizado!"
end
