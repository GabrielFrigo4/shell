function _ui_step
    if _ui_has_color
        set_color -o cyan
        echo -n "==> "
        set_color normal
    else
        printf "==> "
    end
    echo $argv
end
