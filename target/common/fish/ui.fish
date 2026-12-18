# ----------------------------------------------------------------
# Module: Fish Shell Semantic UI Helpers
# ----------------------------------------------------------------

function _ui_has_color
    set -l fd 1
    if test (count $argv) -ge 1
        set fd "$argv[1]"
    end
    if set -q NO_COLOR; and test -n "$NO_COLOR"
        return 1
    end
    if set -q CLICOLOR; and test "$CLICOLOR" = "0"
        return 1
    end
    test -t "$fd"; or return 1
    switch "$TERM"
        case 'dumb' ''
            return 1
        case '*'
            return 0
    end
end

function _ui_has_icons
    set -l fd 1
    if test (count $argv) -ge 1
        set fd "$argv[1]"
    end
    _ui_has_color "$fd"; or return 1
    if set -q NO_ICONS; and test -n "$NO_ICONS"
        return 1
    end
    switch "$FORCE_RAW_TTY"
        case 1 true yes
            return 1
    end
    for flag in "$RAW_TTY" "$LC_RAW_TTY" "$UNIVERSAL_RAW_TTY"
        switch "$flag"
            case 0 false no
                return 0
        end
    end
    for flag in "$RAW_TTY" "$LC_RAW_TTY" "$UNIVERSAL_RAW_TTY"
        switch "$flag"
            case 1 true yes
                return 1
        end
    end
    switch "$TERM"
        case linux 'cons25*' 'wvt25*' 'wsvt*' 'vt0*' 'vt1*' 'vt2*' 'vt3*' 'vt4*' 'vt5*' 'vt6*' 'vt7*' 'vt8*' 'vt9*'
            return 1
    end
    return 0
end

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

function _ui_warn
    if _ui_has_icons 2
        set_color -o yellow >&2
        echo -n "   " >&2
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

function _ui_info
    if _ui_has_icons
        set_color -o magenta
        echo -n "   "
        set_color normal
    else if _ui_has_color
        set_color -o magenta
        echo -n "  INFO "
        set_color normal
    else
        printf "  INFO "
    end
    echo $argv
end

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
