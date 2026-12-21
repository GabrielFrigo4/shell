function update-npm -d "Atualiza pacotes globais via npm"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-npm [opções] (alias: upnpm)"
                return 0
            case '-s' '--status'
                type -q npm; or begin; _ui_err "npm não encontrado."; return 127; end
                _ui_ok "npm "(command npm --version 2>/dev/null; or echo "?")" (prefixo: "(command npm prefix -g 2>/dev/null; or echo "?")")"
                command npm outdated -g 2>/dev/null; or true
                return 0
            case '-n' '--dry-run'
                type -q npm; or begin; _ui_err "npm não encontrado."; return 127; end
                set -l prefix (command npm prefix -g 2>/dev/null)
                if _ut_needs_root "$prefix"
                    _ui_sub "[DRY-RUN] doas/sudo npm update -g"
                else
                    _ui_sub "[DRY-RUN] npm update -g"
                end
                return 0
        end
    end
    type -q npm; or begin; _ui_err "npm não encontrado no sistema."; return 127; end
    set -l prefix (command npm prefix -g 2>/dev/null)
    _ui_step "Atualizando pacotes globais via npm ($prefix)..."
    if _ut_needs_root "$prefix"
        _as_root npm update -g --ignore-scripts --loglevel=error --no-audit --no-fund
    else
        command npm update -g --ignore-scripts --loglevel=error --no-audit --no-fund
    end
    and _ui_ok "Pacotes globais do npm atualizados!"
end
