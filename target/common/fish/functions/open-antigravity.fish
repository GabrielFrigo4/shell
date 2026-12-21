function open-antigravity -d "Abre o Google Antigravity IDE"
    if type -q antigravity-ide; antigravity-ide $argv; else; _ui_err "antigravity-ide não encontrado."; return 127; end
end
