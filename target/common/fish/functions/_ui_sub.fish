function _ui_sub
    if _ui_has_icons
        set_color -o blue
        echo -n "  ↳ "
        set_color normal
    else if _ui_has_color
        set_color -o blue
        echo -n "  -> "
        set_color normal
    else
        printf "  -> "
    end
    echo $argv
end
