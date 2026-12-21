function update-pipx -d "Atualiza aplicativos Python via pipx"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-pipx [opções] (alias: uppipx)"; return 0
            case '-s' '--status'
                type -q pipx; or return 127
                _ui_ok "pipx "(command pipx --version 2>/dev/null; or echo "?")
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] pipx upgrade-all"; return 0
        end
    end
    type -q pipx; or begin; _ui_err "pipx não encontrado."; return 127; end
    _ui_step "Atualizando aplicativos via pipx..."
    command pipx upgrade-all; and _ui_ok "Aplicativos pipx atualizados!"
end
