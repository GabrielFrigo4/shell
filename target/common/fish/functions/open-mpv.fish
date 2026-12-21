function open-mpv -d "Abre o MPV media player"
    if type -q mpv
        mpv $argv
    else
        _ui_err "mpv não encontrado."
        return 127
    end
end
