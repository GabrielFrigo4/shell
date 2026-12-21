function open-onlyoffice -d "Abre o OnlyOffice Desktop Editors"
    set -l bin ""
    for cand in onlyoffice-desktopeditors desktopeditors
        if type -q $cand
            set bin $cand
            break
        end
    end
    if test -n "$bin"
        $bin $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "OnlyOffice não encontrado."
        return 127
    end
end
