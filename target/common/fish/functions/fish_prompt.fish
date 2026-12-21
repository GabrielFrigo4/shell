function fish_prompt
    set -l last_status $status
    _fish_prompt_init_os

    set -l dt (date "+%H:%M:%S %d/%m/%y" 2>/dev/null | string split " ")
    set -l time "$dt[1]"
    set -l c_date "$dt[2]"

    set -l user "$USER"
    test -z "$user"; and set user "$LOGNAME"
    test -z "$user"; and set user (id -un 2>/dev/null; or echo "user")

    set -l is_root 0
    set -l user_color brgreen
    set -l user_icon_color brblue
    set -l terminal_color brblue
    if fish_is_root_user
        set is_root 1
        set user "root"
        set user_color brmagenta
        set user_icon_color brred
        set terminal_color brred
    end

    set -l pwd_segment ""
    if test "$PWD" = "$HOME"
        set pwd_segment "~"
    else if test "$PWD" = "/"
        set pwd_segment "/"
    else
        set pwd_segment (basename "$PWD")
        test -z "$pwd_segment"; and set pwd_segment "/"
    end

    set -l branch ""
    set -l dirty ""
    set -l b (git symbolic-ref --short HEAD 2>/dev/null)
    if test -n "$b"
        set branch "$b"
    else
        set -l sha (git rev-parse --short HEAD 2>/dev/null)
        test -n "$sha"; and set branch "HEAD@$sha"
    end
    if test -n "$branch"
        set -l st (git status --porcelain=v1 -uno --ignore-submodules=dirty 2>/dev/null)
        test -n "$st"; and set dirty "*"
    else
        set -l got_dir "$PWD"
        set -l got_root ""
        while test -n "$got_dir"
            if test -d "$got_dir/.got"
                set got_root "$got_dir/.got"
                break
            end
            test "$got_dir" = "/"; and break
            set got_dir (dirname "$got_dir")
        end
        if test -n "$got_root"
            set -l got_branch ""
            if test -r "$got_root/head-ref"
                read -l got_ref < "$got_root/head-ref" 2>/dev/null
                set got_branch (string replace -r '^refs/(heads|remotes)/' '' -- "$got_ref")
            end
            if test -z "$got_branch"; and type -q got
                set got_branch (got info 2>/dev/null | awk '/work tree branch( reference)?:/ {sub(/^refs\/heads\//, "", $NF); print $NF; exit}')
            end
            if test -n "$got_branch"
                set branch "$got_branch"
                if type -q got; and got status 2>/dev/null | grep -Eq '^[MADRC!~]'
                    set dirty "*"
                end
            end
        end
    end

    set -l os_icon "$_fish_prompt_os_icon"
    set -l os_name "$_fish_prompt_os_name"
    set -l os_color_name "$_fish_prompt_os_color_name"
    set -l kernel_rel "$_fish_prompt_kernel_rel"
    set -l sub_rel ""
    if test "$_fish_prompt_is_win" = "1"
        set -l win_sub ""
        if set -q MSYSTEM; and test -n "$MSYSTEM"
            set win_sub "$MSYSTEM"
        else
            set win_sub (string replace -r '[_-].*' '' -- "$_fish_prompt_os_sys")
        end
        test -n "$win_sub"; and set sub_rel " "(set_color brblue)" "(set_color brmagenta)"$win_sub"
    end

    if set -q PROMPT_OS_ICON; and test -n "$PROMPT_OS_ICON"
        set os_icon (string trim -r -- "$PROMPT_OS_ICON")
    end
    if set -q PROMPT_OS_NAME; and test -n "$PROMPT_OS_NAME"
        set os_name (string replace -r '[-+~_].*' '' -- "$PROMPT_OS_NAME")
    end
    if set -q PROMPT_OS_COLOR; and test -n "$PROMPT_OS_COLOR"
        set os_color_name "$PROMPT_OS_COLOR"
    end
    if set -q PROMPT_KERNEL_VERSION
        if test -n "$PROMPT_KERNEL_VERSION"
            if test "$_fish_prompt_is_win" = "1"
                set kernel_rel " "(set_color brblue)"󰣆 "(set_color brmagenta)"$PROMPT_KERNEL_VERSION"
            else
                set kernel_rel " "(set_color brblue)" "(set_color brmagenta)"$PROMPT_KERNEL_VERSION"
            end
        else
            set kernel_rel ""
        end
    end

    set -l os_color brblue
    switch "$os_color_name"
        case 'red';     set os_color brred
        case 'green';   set os_color brgreen
        case 'yellow';  set os_color bryellow
        case 'blue';    set os_color brblue
        case 'magenta'; set os_color brmagenta
        case 'cyan';    set os_color brcyan
        case 'white';   set os_color brwhite
    end

    set -l style "multi"
    if set -q PROMPT_STYLE; and test -n "$PROMPT_STYLE"
        set style "$PROMPT_STYLE"
    end
    switch "$style"
        case 'multi' 'multi-mini' 'single' 'single-mini'
        case '*'
            set style "single"
    end

    set -l sep (set_color brblack)
    set -l rst (set_color normal)
    set -l dirty_str ""
    test -n "$dirty"; and set dirty_str (set_color bryellow)"*"

    if test "$style" = "single-mini"
        set -l git_single ""
        test -n "$branch"; and set git_single " "(set_color brred)"󰊢 "(set_color brmagenta)"$branch"$dirty_str
        echo -n (set_color brblue)" "(set_color brmagenta)"fish "(set_color bryellow)" "(set_color brcyan)"$pwd_segment"$git_single" "(set_color $terminal_color)""$rst" "
        return
    end

    if test "$style" = "single"
        set -l git_single ""
        test -n "$branch"; and set git_single " "(set_color brred)"󰊢 "(set_color brmagenta)"$branch"$dirty_str
        echo -n "$sep"(set_color $os_color)"$os_icon "(set_color brmagenta)"$os_name"$kernel_rel$sub_rel" "(set_color brblue)" "(set_color brmagenta)"fish"$sep" "(set_color bryellow)" "(set_color brcyan)"$pwd_segment"$git_single" "(set_color $terminal_color)""$rst" "
        return
    end

    if test "$style" = "multi-mini"
        set -l root_info ""
        test "$is_root" = "1"; and set root_info "─$sep"(set_color $user_icon_color)" "(set_color $user_color)"$user"$sep""
        set -l git_mini ""
        test -n "$branch"; and set git_mini "─$sep"(set_color brred)"󰊢 "(set_color brmagenta)"$branch"$dirty_str$sep""
        echo ""
        echo "$sep┌─"(set_color $os_color)"$os_icon "(set_color brmagenta)"$os_name"$sub_rel" "(set_color brblue)" "(set_color brmagenta)"fish"$sep"─"(set_color bryellow)" "(set_color brcyan)"$pwd_segment"$sep"$root_info$git_mini"
        echo -n "$sep└─"(set_color $terminal_color)""$rst" "
        return
    end

    set -l git_info ""
    test -n "$branch"; and set git_info " $sep"(set_color brred)"󰊢 "(set_color brmagenta)"$branch"$dirty_str$sep""
    set -l l1 "$sep"(set_color $os_color)"$os_icon "(set_color brmagenta)"$os_name"$kernel_rel$sub_rel" "(set_color brblue)" "(set_color brmagenta)"fish"$sep""
    set -l l2 "$sep┌──"(set_color brblue)" "(set_color brgreen)"$time"$sep"─"(set_color brblue)" "(set_color brgreen)"$c_date"$sep"─"(set_color bryellow)" "(set_color brcyan)"$pwd_segment"$sep"─ "(set_color $user_icon_color)" "(set_color $user_color)"$user"$sep"$git_info"
    set -l l3 "$sep└─"(set_color $terminal_color)""$rst" "

    echo ""
    echo $l1
    echo $l2
    echo -n $l3
end
