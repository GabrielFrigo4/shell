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
