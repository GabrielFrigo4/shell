function open-codium -d "Abre o VSCodium"
    if type -q codium; codium $argv; else; _ui_err "codium não encontrado."; return 127; end
end
