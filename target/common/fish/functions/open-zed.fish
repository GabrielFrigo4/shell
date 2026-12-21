function open-zed -d "Abre o editor Zed"
    if type -q zed; zed $argv; else; _ui_err "zed não encontrado."; return 127; end
end
