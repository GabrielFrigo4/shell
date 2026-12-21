function update-rustup -d "Atualiza toolchains Rust via rustup"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-rustup [opções] (aliases: uprust, uprustup)"; return 0
            case '-s' '--status'
                type -q rustup; or return 127
                _ui_ok (command rustup --version 2>/dev/null | head -n 1)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] rustup update"; return 0
        end
    end
    type -q rustup; or begin; _ui_err "rustup não encontrado."; return 127; end
    _ui_step "Atualizando toolchains Rust via rustup..."
    command rustup update; and _ui_ok "Toolchains Rust atualizados!"
end
