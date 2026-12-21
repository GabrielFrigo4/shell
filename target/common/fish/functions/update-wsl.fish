function update-wsl -d "Atualiza o WSL (wsl.exe --update)"
    if not set -q MSYSTEM
        _ui_err "update-wsl está disponível apenas no MSYS2/Windows."
        return 1
    end
    set -l mode "update"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-wsl [opções] (alias: upwsl)"
                echo ""
                echo "Atualiza o kernel e runtime do Windows Subsystem for Linux (wsl --update)."
                echo ""
                echo "Opções:"
                echo "  -s, --status    Exibe a versão do WSL e as distros instaladas"
                echo "  -n, --dry-run   Simula o comando sem executar a atualização"
                echo "  -h, --help      Exibe esta ajuda"
                return 0
            case '-s' '--status'
                set mode "status"
            case '-n' '--dry-run'
                set mode "dry-run"
        end
    end

    set -l wsl_bin (command -s wsl.exe 2>/dev/null)
    if test -z "$wsl_bin"
        _ui_err "WSL (wsl.exe) não encontrado no sistema."
        return 127
    end

    if test "$mode" = "status"
        _ui_step "Status do WSL ($wsl_bin)..."
        "$wsl_bin" --version 2>/dev/null; or true
        "$wsl_bin" -l -v 2>/dev/null; or true
        return 0
    else if test "$mode" = "dry-run"
        _ui_sub "[DRY-RUN] $wsl_bin --update"
        return 0
    end

    _ui_step "Atualizando WSL ($wsl_bin --update)..."
    set -l wsl_out ("$wsl_bin" --update 2>&1 | tr -d '\000' | string collect)
    set -l ret $pipestatus[1]
    if test -n "$wsl_out"
        printf '%s\n' "$wsl_out"
    end
    if test $ret -eq 0
        _ui_ok "WSL atualizado com sucesso!"
        return 0
    end
    if string match -rq 'HTTP_E_STATUS_FORBIDDEN|\(403\)|Forbidden' -- "$wsl_out"
        _ui_warn "Rate limit anônimo da API do GitHub (60 req/h por IP) atingido pelo wsl.exe (HTTP 403)."
        set -l wg_bin (command -s winget.exe 2>/dev/null; or command -s winget 2>/dev/null)
        if test -n "$wg_bin"
            _ui_sub "Acionando fallback via Winget (Microsoft.WSL)..."
            "$wg_bin" upgrade --id Microsoft.WSL -e --accept-source-agreements --accept-package-agreements
            set -l wg_ret $status
            if test $wg_ret -eq 0; or test $wg_ret -eq 43
                _ui_ok "WSL verificado/atualizado via Winget!"
            else
                _ui_warn "Fallback via Winget não concluiu atualização (código $wg_ret). Tente mais tarde ou pela Microsoft Store."
            end
        else
            _ui_info "Tente novamente mais tarde ou atualize via Microsoft Store / winget upgrade Microsoft.WSL."
        end
        return 0
    else if string match -rq 'INTERNET_NAME_NOT_RESOLVED|TIMEOUT|CANNOT_CONNECT|HTTP_E_STATUS_SERVICE_UNAVAIL' -- "$wsl_out"
        _ui_warn "Não foi possível contatar o servidor de atualizações do WSL (sem rede ou indisponível)."
        return $ret
    end
    _ui_err "Falha ao atualizar WSL (código $ret)."
    return $ret
end
