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
