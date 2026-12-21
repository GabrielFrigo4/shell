function update-agy -d "Atualiza o Antigravity CLI (agy)"
    set -l mode "update"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-agy [opções] (alias: upagy)"
                echo ""
                echo "Atualiza o binário do Antigravity CLI (agy update)."
                echo ""
                echo "Opções:"
                echo "  -s, --status    Exibe a versão atual e o caminho do binário"
                echo "  -n, --dry-run   Simula o comando sem executar a atualização"
                echo "  -h, --help      Exibe esta ajuda"
                return 0
            case '-s' '--status'
                set mode "status"
            case '-n' '--dry-run'
                set mode "dry-run"
        end
    end

    set -l agy_bin (command -s agy 2>/dev/null)
    if test -z "$agy_bin"
        for cand in "/usr/local/bin/agy" "$HOME/.gemini/antigravity-cli/bin/agy" "$HOME/.local/bin/agy"
            if test -f "$cand"; and test -x "$cand"
                set agy_bin "$cand"
                break
            end
        end
    end
    if test -z "$agy_bin"
        _ui_err "Antigravity CLI (agy) não encontrado no sistema."
        return 127
    end

    set -l os_name (uname -s 2>/dev/null)
    set -l need_root 0
    if not string match -rq '^(MINGW|MSYS|CYGWIN|.*_NT)' -- "$os_name"
        set -l agy_dir (dirname "$agy_bin")
        if test (id -u 2>/dev/null) -ne 0
            if not test -w "$agy_bin"; or not test -w "$agy_dir"
                set need_root 1
            end
        end
    end

    if test "$mode" = "status"
        set -l ver ""
        if test "$os_name" = "FreeBSD"
            set ver (env GODEBUG=netdns=go "$agy_bin" --version 2>/dev/null | head -n 1)
        else
            set ver ("$agy_bin" --version 2>/dev/null | head -n 1)
        end
        if test -z "$ver"
            set ver "versão desconhecida"
        end
        _ui_ok "Antigravity CLI (agy): $ver ($agy_bin)"
        return 0
    else if test "$mode" = "dry-run"
        if test $need_root -eq 1
            _ui_sub "[DRY-RUN] doas/sudo $agy_bin update"
        else
            _ui_sub "[DRY-RUN] $agy_bin update"
        end
        return 0
    end

    _ui_step "Atualizando Antigravity CLI ($agy_bin)..."
    if test "$os_name" = "FreeBSD"
        if test $need_root -eq 1
            if type -q doas
                doas env GODEBUG=netdns=go "$agy_bin" update
            else
                sudo env GODEBUG=netdns=go "$agy_bin" update
            end
        else
            env GODEBUG=netdns=go "$agy_bin" update
        end
    else if test $need_root -eq 1
        if type -q doas
            doas "$agy_bin" update
        else
            sudo "$agy_bin" update
        end
    else
        "$agy_bin" update
    end
    set -l ret $status
    if test $ret -ne 0
        _ui_err "Falha ao atualizar Antigravity CLI (código $ret)."
        return $ret
    end
    _ui_ok "Antigravity CLI (agy) atualizado com sucesso!"
end
