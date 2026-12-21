function open-code -d "Abre o Visual Studio Code"
    set -l bin ""
    for cand in vscode code
        if type -q $cand; set bin $cand; break; end
    end
    if test -n "$bin"; $bin $argv; else; _ui_err "VS Code não encontrado."; return 127; end
end
