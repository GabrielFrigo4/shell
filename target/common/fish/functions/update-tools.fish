function update-tools -d "Orquestrador oportunista de ferramentas globais e CLIs"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-tools [opções] (alias: uptls)"
                echo ""
                echo "Atualiza oportunisticamente ferramentas globais instaladas (npm, pnpm, bun, deno, uv, pipx, rustup, cargo, go, zig, gem, composer, mise, agy, wsl)."
                return 0
        end
    end
    _ui_step "Atualizando ferramentas globais de linguagem e CLIs..."
    set -l count 0
    set -l fails 0
    if type -q npm; set count (math $count + 1); update-npm $argv; or set fails (math $fails + 1); end
    if _ut_is_real_pnpm; set count (math $count + 1); update-pnpm $argv; or set fails (math $fails + 1); end
    if type -q bun; set count (math $count + 1); update-bun $argv; or set fails (math $fails + 1); end
    if type -q deno; set count (math $count + 1); update-deno $argv; or set fails (math $fails + 1); end
    if type -q uv; set count (math $count + 1); update-uv $argv; or set fails (math $fails + 1); end
    if type -q pipx; set count (math $count + 1); update-pipx $argv; or set fails (math $fails + 1); end
    if type -q rustup; set count (math $count + 1); update-rustup $argv; or set fails (math $fails + 1); end
    if type -q cargo; and type -q cargo-install-update; set count (math $count + 1); update-cargo $argv; or set fails (math $fails + 1); end
    if type -q go; and type -q gup; set count (math $count + 1); update-go $argv; or set fails (math $fails + 1); end
    if type -q zvm; or type -q zigup; set count (math $count + 1); update-zig $argv; or set fails (math $fails + 1); end
    if type -q gem; set count (math $count + 1); update-gem $argv; or set fails (math $fails + 1); end
    if type -q composer; set count (math $count + 1); update-composer $argv; or set fails (math $fails + 1); end
    if type -q mise; set count (math $count + 1); update-mise $argv; or set fails (math $fails + 1); end
    if type -q agy; or test -x "/usr/local/bin/agy"; or test -x "$HOME/.gemini/antigravity-cli/bin/agy"; or test -x "$HOME/.local/bin/agy"
        set count (math $count + 1); update-agy $argv; or set fails (math $fails + 1)
    end
    if set -q MSYSTEM; and functions -q update-wsl; and type -q wsl.exe
        set count (math $count + 1); update-wsl $argv; or set fails (math $fails + 1)
    end
    if test $count -eq 0
        _ui_info "Nenhuma ferramenta global elegível detectada."
    else if test $fails -gt 0
        _ui_warn "update-tools concluído com $fails falha(s) em $count ferramenta(s)."
        return 1
    else
        _ui_ok "Ferramentas globais ($count) processadas com sucesso!"
    end
end
