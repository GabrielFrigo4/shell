function _ui_err
    if _ui_has_icons 2
        set_color -o red >&2
        echo -n "  ✘ " >&2
        set_color normal >&2
    else if _ui_has_color 2
        set_color -o red >&2
        echo -n "  FAIL " >&2
        set_color normal >&2
    else
        printf "  FAIL " >&2
    end
    echo $argv >&2
end
