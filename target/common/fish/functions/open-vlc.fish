function open-vlc -d "Abre o VLC media player"
    if type -q vlc
        vlc $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "vlc não encontrado."
        return 127
    end
end
