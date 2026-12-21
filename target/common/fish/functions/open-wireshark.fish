function open-wireshark -d "Abre o Wireshark analisador de rede"
    if type -q wireshark
        wireshark $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "wireshark não encontrado."
        return 127
    end
end
