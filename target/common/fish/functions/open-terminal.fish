function open-terminal -d "Abre novo emulador de terminal"
    set -l term ""
    for cand in konsole kgx gnome-terminal xfce4-terminal foot alacritty kitty wezterm xterm
        if type -q $cand
            set term $cand
            break
        end
    end
    if test -n "$term"
        $term $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "Nenhum emulador de terminal suportado encontrado."
        return 127
    end
end
