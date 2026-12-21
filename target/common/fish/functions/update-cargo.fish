function update-cargo -d "Atualiza binários Cargo via cargo-install-update"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-cargo [opções] (alias: upcargo)"; return 0
            case '-s' '--status'
                type -q cargo; or return 127
                _ui_ok (command cargo --version 2>/dev/null)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] cargo install-update -a"; return 0
        end
    end
    type -q cargo; or begin; _ui_err "cargo não encontrado."; return 127; end
    type -q cargo-install-update; or begin; _ui_warn "cargo-install-update não instalado."; return 0; end
    _ui_step "Atualizando binários Cargo..."
    command cargo install-update -a; and _ui_ok "Binários Cargo atualizados!"
end
