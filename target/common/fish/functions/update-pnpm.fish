function update-pnpm -d "Atualiza pacotes globais via pnpm"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-pnpm [opções] (alias: uppnpm)"; return 0
            case '-s' '--status'
                _ut_is_real_pnpm; or begin; _ui_warn "pnpm é apenas um shim do Corepack (não instalado); pulando."; return 0; end
                _ui_ok "pnpm "(env COREPACK_ENABLE_DOWNLOAD_PROMPT=0 command pnpm --version 2>/dev/null; or echo "?")
                return 0
            case '-n' '--dry-run'
                _ut_is_real_pnpm; or begin; _ui_warn "pnpm é apenas um shim do Corepack (não instalado); pulando."; return 0; end
                _ui_sub "[DRY-RUN] pnpm update -g"; return 0
        end
    end
    type -q pnpm; or begin; _ui_err "pnpm não encontrado."; return 127; end
    _ut_is_real_pnpm; or begin; _ui_warn "pnpm é apenas um shim do Corepack (não instalado); pulando."; return 0; end
    _ui_step "Atualizando pacotes globais via pnpm..."
    env COREPACK_ENABLE_DOWNLOAD_PROMPT=0 command pnpm update -g; and _ui_ok "Pacotes globais do pnpm atualizados!"
end
