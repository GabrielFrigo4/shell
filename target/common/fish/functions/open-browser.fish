function open-browser -d "Abre o navegador web universal via cascata de preferência"
    set -l browser ""
    for cand in google-chrome google-chrome-stable brave-browser brave chromium chromium-browser
        if type -q $cand
            set browser $cand
            break
        end
    end
    if test -z "$browser"; and test (uname -s 2>/dev/null) = "FreeBSD"; and type -q chrome
        set browser "chrome"
    end
    if test -z "$browser"
        for cand in microsoft-edge firefox
            if type -q $cand
                set browser $cand
                break
            end
        end
    end
    if test -z "$browser"; and test (uname -s 2>/dev/null) = "Darwin"
        open -a Safari $argv
        return 0
    end
    if test -n "$browser"
        $browser $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "Nenhum navegador web suportado encontrado."
        return 127
    end
end
