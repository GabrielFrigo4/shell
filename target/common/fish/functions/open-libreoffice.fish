function open-libreoffice -d "Abre a suíte LibreOffice"
    set -l bin ""
    for cand in libreoffice soffice
        if type -q $cand
            set bin $cand
            break
        end
    end
    if test -n "$bin"
        $bin $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "LibreOffice não encontrado."
        return 127
    end
end
