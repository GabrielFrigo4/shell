function open-kate -d "Abre o editor Kate"
    if type -q kate; kate $argv >/dev/null 2>&1 &; disown 2>/dev/null; else; _ui_err "kate não encontrado."; return 127; end
end
