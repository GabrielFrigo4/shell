function _ui_info
    if _ui_has_icons
        set_color -o cyan
        echo -n "  • "
        set_color normal
    else if _ui_has_color
        set_color -o cyan
        echo -n "  INFO "
        set_color normal
    else
        printf "  INFO "
    end
    echo $argv
end
