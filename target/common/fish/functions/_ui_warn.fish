function _ui_warn
    if _ui_has_icons 2
        set_color -o yellow >&2
        echo -n "  ▲ " >&2
        set_color normal >&2
    else if _ui_has_color 2
        set_color -o yellow >&2
        echo -n "  WARN " >&2
        set_color normal >&2
    else
        printf "  WARN " >&2
    end
    echo $argv >&2
end
