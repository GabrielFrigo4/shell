function update-editors -d "Atualiza os repositórios da Suíte de Editores"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-editors [opções] (alias: uped)"
                echo ""
                echo "Inspeciona e atualiza ~/.emacs.d, ~/.config/nvim, helix e vim."
                return 0
        end
    end

    set -l is_status 0
    set -l is_dry 0
    for arg in $argv
        switch $arg
            case '-s' '--status'
                set is_status 1
            case '-n' '--dry-run'
                set is_dry 1
        end
    end

    set -l is_windows 0
    set -l win_home ""
    set -l win_appdata ""
    set -l win_localappdata ""
    if string match -rq '^(MINGW|MSYS|CYGWIN|.*_NT)' -- (uname -s 2>/dev/null)
        set is_windows 1
        if set -q USERPROFILE; and test -n "$USERPROFILE"
            if type -q cygpath
                set win_home (cygpath -u "$USERPROFILE" 2>/dev/null; or echo "$USERPROFILE")
            else
                set win_home (string replace -a '\\' '/' -- "$USERPROFILE")
            end
        end
        if set -q APPDATA; and test -n "$APPDATA"
            if type -q cygpath
                set win_appdata (cygpath -u "$APPDATA" 2>/dev/null; or echo "$APPDATA")
            else
                set win_appdata (string replace -a '\\' '/' -- "$APPDATA")
            end
        else if test -n "$win_home"
            set win_appdata "$win_home/AppData/Roaming"
        end
        if set -q LOCALAPPDATA; and test -n "$LOCALAPPDATA"
            if type -q cygpath
                set win_localappdata (cygpath -u "$LOCALAPPDATA" 2>/dev/null; or echo "$LOCALAPPDATA")
            else
                set win_localappdata (string replace -a '\\' '/' -- "$LOCALAPPDATA")
            end
        else if test -n "$win_home"
            set win_localappdata "$win_home/AppData/Local"
        end
    end

    set -l editor_dirs "$HOME/.emacs.d" "$HOME/.config/nvim" "$HOME/.config/helix" "$HOME/vimfiles" "$HOME/.vim"
    if test $is_windows -eq 1
        test -n "$win_home"; and set editor_dirs $editor_dirs "$win_home/.emacs.d" "$win_home/vimfiles" "$win_home/.vim"
        test -n "$win_appdata"; and set editor_dirs $editor_dirs "$win_appdata/.emacs.d" "$win_appdata/helix"
        test -n "$win_localappdata"; and set editor_dirs $editor_dirs "$win_localappdata/nvim"
    end

    set -l processed_targets
    set -l found 0
    if test $is_status -eq 1
        _ui_step "Auditando Suíte de Editores..."
    else if test $is_dry -eq 1
        _ui_step "Simulando atualização da Suíte de Editores..."
    else
        _ui_step "Atualizando a Suíte de Editores..."
    end
    for ed in $editor_dirs
        test -n "$ed"; or continue
        if test -d "$ed/.git"; or test -f "$ed/.git"
            set -l real_ed (realpath "$ed" 2>/dev/null; or command sh -c 'CDPATH="" cd -P "$1" 2>/dev/null && pwd -P' _ "$ed"; or echo "$ed")
            if contains -- "$real_ed" $processed_targets
                continue
            end
            set processed_targets $processed_targets "$real_ed"
            set found (math $found + 1)
            set -l ed_name (basename "$ed")
            if test $is_status -eq 1
                _ui_sub "Status de $ed_name em $ed..."
                git -C "$ed" status -s -b
            else if test $is_dry -eq 1
                _ui_sub "[DRY-RUN] Atualização de $ed_name em $ed"
            else
                _ui_sub "Atualizando $ed_name em $ed..."
                _git_pull_resilient "$ed" --clean-prod
            end
        end
    end

    if test $is_windows -eq 1
        set -l vimfiles_dir ""
        for cand in "$HOME/vimfiles" "$win_home/vimfiles"
            if test -n "$cand"; and test -d "$cand"
                set vimfiles_dir "$cand"
                break
            end
        end
        if test -n "$vimfiles_dir"
            set found (math $found + 1)
            _ensure_windows_vim_junction "$vimfiles_dir" "$win_home" $is_status $is_dry
        end
    end

    if test $found -eq 0
        _ui_info "Nenhum repositório de editor encontrado nos caminhos padrão."
    else
        _ui_ok "Suíte de Editores sincronizada com sucesso!"
    end
end
