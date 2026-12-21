function update-gem -d "Atualiza Ruby gems"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-gem [opções] (alias: upgem)"; return 0
            case '-s' '--status'
                type -q gem; or return 127
                _ui_ok "gem "(command gem --version 2>/dev/null; or echo "?")
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] gem update"; return 0
        end
    end
    type -q gem; or begin; _ui_err "gem não encontrado."; return 127; end
    set -l gemdir (command gem env gemdir 2>/dev/null)
    _ui_step "Atualizando Ruby gems..."
    if _ut_needs_root "$gemdir"
        _as_root gem update
    else
        command gem update
    end
    and _ui_ok "Ruby gems atualizadas!"
end
