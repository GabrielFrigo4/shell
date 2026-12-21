function open-thunderbird -d "Abre o cliente de e-mail Mozilla Thunderbird"
    if type -q thunderbird
        thunderbird $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "thunderbird não encontrado."
        return 127
    end
end
