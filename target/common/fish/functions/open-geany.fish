function open-geany -d "Abre o editor Geany"
    if type -q geany; geany $argv >/dev/null 2>&1 &; disown 2>/dev/null; else; _ui_err "geany não encontrado."; return 127; end
end
