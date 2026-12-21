function _ui_banner
    set -l sep "================================================================"
    echo ""
    if _ui_has_color
        set_color -o cyan
        echo $sep
        echo "  $argv[1]"
        echo $sep
        set_color normal
    else
        echo $sep
        echo "  $argv[1]"
        echo $sep
    end
    echo ""
end
