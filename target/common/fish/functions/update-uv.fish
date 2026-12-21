function update-uv -d "Atualiza ferramentas Python via uv"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-uv [opções] (alias: upuv)"; return 0
            case '-s' '--status'
                type -q uv; or return 127
                _ui_ok (command uv --version 2>/dev/null)
                command uv tool list 2>/dev/null; or true
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] uv tool upgrade --all"; return 0
        end
    end
    type -q uv; or begin; _ui_err "uv não encontrado."; return 127; end
    _ui_step "Atualizando ferramentas Python via uv..."
    command uv tool upgrade --all; and _ui_ok "Ferramentas uv atualizadas!"
end
