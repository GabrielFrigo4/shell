function open-firefox -d "Abre o navegador Mozilla Firefox"
    if type -q firefox
        firefox $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "firefox não encontrado."
        return 127
    end
end
