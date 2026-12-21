function _ui_ok
    if _ui_has_icons
        set_color -o green
        echo -n "  ✔ "
        set_color normal
    else if _ui_has_color
        set_color -o green
        echo -n "  OK "
        set_color normal
    else
        printf "  OK "
    end
    echo $argv
end
