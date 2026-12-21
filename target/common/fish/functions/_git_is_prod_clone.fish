function _git_is_prod_clone --argument-names dir
    test -n "$dir"; and test -d "$dir"; or return 1
    set -l real (realpath "$dir" 2>/dev/null; or command sh -c 'CDPATH="" cd -P "$1" 2>/dev/null && pwd -P' _ "$dir"; or echo "$dir")
    switch "$real"
        case "/usr/local/share/shell" "/usr/local/share/profile" "/usr/local/share/setup"
            return 0
    end
    set -l home_real (realpath "$HOME" 2>/dev/null; or command sh -c 'CDPATH="" cd -P "$1" 2>/dev/null && pwd -P' _ "$HOME"; or echo "$HOME")
    set -l bases "$home_real"
    if set -q USERPROFILE; and test -n "$USERPROFILE"
        set -l win_home "$USERPROFILE"
        if type -q cygpath
            set win_home (cygpath -u "$USERPROFILE" 2>/dev/null; or echo "$USERPROFILE")
        else
            set win_home (string replace -a '\\' '/' -- "$USERPROFILE")
        end
        set win_home (realpath "$win_home" 2>/dev/null; or echo "$win_home")
        if test -n "$win_home"; and not contains -- "$win_home" $bases
            set bases $bases "$win_home"
        end
    end
    for base in $bases
        for rel in \
            ".local/share/profile" ".local/share/shell" ".local/share/setup" ".local/share/vault" \
            ".config/profile" ".config/shell" ".config/setup" ".config/vault" \
            ".config/nvim" ".config/helix" ".config/emacs" \
            ".profile" ".shell" ".setup" ".vault" ".emacs.d" ".vim" "vimfiles" \
            "AppData/Roaming/helix" "AppData/Roaming/.emacs.d" "AppData/Local/nvim"
            if test "$real" = "$base/$rel"
                return 0
            end
        end
    end
    return 1
end
