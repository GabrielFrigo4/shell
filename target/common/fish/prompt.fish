# ----------------------------------------------------------------
# Module: Fish Shell Prompt Configuration
# ----------------------------------------------------------------

function fish_mode_prompt; end

function _fish_prompt_reg_read --argument-names key
    set -l p "/proc/registry/HKEY_LOCAL_MACHINE/SOFTWARE/Microsoft/Windows NT/CurrentVersion/$key"
    if test -r "$p"
        command tr -cd '[:print:]' < "$p" 2>/dev/null
    end
end

function _fish_prompt_init_os
    if set -q _fish_prompt_os_cached
        return
    end

    set -l os_sys (uname -s 2>/dev/null; or echo "UNIX")
    set -l os_name ""
    set -l os_icon ""
    set -l os_color_name "blue"
    set -l kernel_rel ""
    set -l is_win 0

    switch "$os_sys"
        case 'Linux'
            set os_icon ""
            set os_color_name "blue"
            set -l distro_id ""
            set -l distro_name ""
            set -l ver_id ""
            set -l ver_full ""
            set -l build_id ""
            set -l img_ver ""
            if test -r /etc/os-release
                set -l os_rel (cat /etc/os-release 2>/dev/null)
                set -l m (string match -r '^ID="?([^"\n]+)"?' -- $os_rel)
                test (count $m) -ge 2; and set distro_id "$m[2]"
                set m (string match -r '^NAME="?([^"\n]+)"?' -- $os_rel)
                test (count $m) -ge 2; and set distro_name "$m[2]"
                set m (string match -r '^PRETTY_NAME="?([^"\n]+)"?' -- $os_rel)
                test (count $m) -ge 2; and set distro_name "$distro_name $m[2]"
                set m (string match -r '^VERSION_ID="?([^"\n]+)"?' -- $os_rel)
                test (count $m) -ge 2; and set ver_id "$m[2]"
                set m (string match -r '^VERSION="?([^"\n]+)"?' -- $os_rel)
                test (count $m) -ge 2; and set ver_full "$m[2]"
                set m (string match -r '^BUILD_ID="?([^"\n]+)"?' -- $os_rel)
                test (count $m) -ge 2; and set build_id "$m[2]"
                set m (string match -r '^IMAGE_VERSION="?([^"\n]+)"?' -- $os_rel)
                test (count $m) -ge 2; and set img_ver "$m[2]"
                if test "$distro_id" = "ubuntu"
                    switch "$distro_name"
                        case '*Kubuntu*' '*kubuntu*'; set distro_id "kubuntu"
                        case '*Xubuntu*' '*xubuntu*'; set distro_id "xubuntu"
                        case '*Lubuntu*' '*lubuntu*'; set distro_id "lubuntu"
                    end
                end
            end

            switch "$distro_id"
                case 'fedora'; set os_icon ""
                case 'arch'; set os_icon ""
                case 'manjaro'; set os_icon ""
                case 'endeavouros'; set os_icon ""
                case 'garuda'; set os_icon "󰛓"
                case 'cachyos'; set os_icon ""
                case 'artix'; set os_icon ""
                case 'debian'; set os_icon ""
                case 'devuan'; set os_icon ""
                case 'ubuntu'; set os_icon ""
                case 'kubuntu'; set os_icon ""
                case 'xubuntu'; set os_icon ""
                case 'lubuntu'; set os_icon ""
                case 'linuxmint' 'mint'; set os_icon ""
                case 'pop'; set os_icon ""
                case 'kali'; set os_icon ""
                case 'parrot'; set os_icon ""
                case 'tails'; set os_icon ""
                case 'mx'; set os_icon ""
                case 'zorin'; set os_icon ""
                case 'elementary'; set os_icon ""
                case 'neon'; set os_icon ""
                case 'nobara'; set os_icon ""
                case 'solus'; set os_icon ""
                case 'slackware'; set os_icon ""
                case 'raspbian'; set os_icon ""
                case 'rocky'; set os_icon ""
                case 'alma' 'almalinux'; set os_icon ""
                case 'centos'; set os_icon ""
                case 'rhel'; set os_icon ""
                case 'ol' 'oracle' 'oraclelinux'; set os_icon "󰌷"
                case 'azurelinux' 'mariner'; set os_icon "󰠅"
                case 'amzn' 'amazon' 'amazonlinux'; set os_icon ""
                case 'flatcar'; set os_icon ""
                case 'talos'; set os_icon "󱃾"
                case 'qubes'; set os_icon ""
                case 'guix'; set os_icon ""
                case 'openwrt'; set os_icon ""
                case 'puppy'; set os_icon ""
                case 'mageia'; set os_icon ""
                case 'opensuse*' 'sles'; set os_icon ""
                case 'void'; set os_icon ""
                case 'alpine'; set os_icon ""
                case 'gentoo'; set os_icon ""
                case 'nixos'; set os_icon ""
            end

            switch "$distro_id"
                case 'debian' 'raspbian'
                    if test -r /etc/debian_version
                        set -l deb_ver (head -n 1 /etc/debian_version 2>/dev/null | string trim)
                        if string match -rq '^[0-9]' -- "$deb_ver"
                            set os_name "$deb_ver"
                        else if test -z "$ver_id"; and test -n "$deb_ver"
                            set os_name "$deb_ver"
                        end
                    end
                case 'alpine'
                    if test -r /etc/alpine-release
                        set os_name (head -n 1 /etc/alpine-release 2>/dev/null | string trim)
                    end
                case 'devuan'
                    if test -z "$ver_id"; and test -r /etc/devuan_version
                        set os_name (head -n 1 /etc/devuan_version 2>/dev/null | string trim)
                    end
                case 'rhel' 'centos' 'rocky' 'almalinux' 'alma' 'ol' 'oracle' 'oraclelinux'
                    if test -n "$ver_id"; and not string match -q '*.*' -- "$ver_id"; and string match -rq '^[0-9]+$' -- "$ver_id"
                        for rf in /etc/oracle-release /etc/centos-release /etc/redhat-release
                            if test -r "$rf"
                                set -l rtxt (head -n 1 "$rf" 2>/dev/null)
                                set -l rm (string match -r " ($ver_id\\.[0-9][0-9.]*)" -- "$rtxt")
                                if test (count $rm) -ge 2
                                    set os_name "$rm[2]"
                                end
                                break
                            end
                        end
                    end
                case 'slackware'
                    if test -z "$ver_id"; and test -r /etc/slackware-version
                        set -l sw (head -n 1 /etc/slackware-version 2>/dev/null)
                        set os_name (string replace -r '^Slackware[[:space:]]+' '' -- "$sw" | string replace -r '[[:space:]].*' '')
                    end
            end

            if test -z "$os_name"; and test -n "$ver_id"
                set os_name "$ver_id"
                if test -n "$ver_full"
                    set -l vtok (string replace -r '[[:space:]].*' '' -- "$ver_full")
                    if string match -rq "^$ver_id\\.[0-9]" -- "$vtok"
                        set os_name "$vtok"
                    end
                end
            end
            test -z "$os_name"; and set os_name "$build_id"
            test -z "$os_name"; and set os_name "$img_ver"
            if test -z "$os_name"
                switch "$distro_id"
                    case 'arch' 'artix' 'cachyos' 'endeavouros' 'garuda' 'void' 'gentoo' 'funtoo'
                        set os_name "rolling"
                end
            end
            set -l krel (uname -r 2>/dev/null | string replace -r '[-+~_].*' '')
            test -z "$os_name"; and set os_name "$krel"
            test -n "$krel"; and set kernel_rel " "(set_color brblue)" "(set_color brmagenta)"$krel"

        case 'FreeBSD'
            set os_icon ""
            set os_color_name "red"
            if test -r /etc/ghostbsd-version
                set os_name (head -n 1 /etc/ghostbsd-version 2>/dev/null | string trim)
            else if test -r /usr/local/etc/ghostbsd-version
                set os_name (head -n 1 /usr/local/etc/ghostbsd-version 2>/dev/null | string trim)
            else if test -r /etc/nomadbsd-version
                set os_name (head -n 1 /etc/nomadbsd-version 2>/dev/null | string trim)
            else if test -r /etc/os-release
                set -l vm (string match -r '^VERSION_ID="?([^"\n]+)"?' -- (cat /etc/os-release 2>/dev/null))
                test (count $vm) -ge 2; and set os_name "$vm[2]"
            end
            if test -z "$os_name"; and type -q freebsd-version
                set os_name (freebsd-version -u 2>/dev/null)
            end
            test -z "$os_name"; and set os_name (uname -r 2>/dev/null; or echo "FreeBSD")
            set os_name (string replace -r '[-+~_].*' '' -- "$os_name")

        case 'OpenBSD'
            set os_icon ""
            set os_color_name "yellow"
            set os_name (uname -r 2>/dev/null | string replace -r '[-+~_].*' '')

        case 'NetBSD'
            set os_icon ""
            set os_color_name "yellow"
            set os_name (uname -r 2>/dev/null | string replace -r '[-+~_].*' '')

        case 'Darwin'
            set os_icon ""
            set os_color_name "cyan"
            set os_name (sw_vers -productVersion 2>/dev/null; or uname -r)

        case 'SunOS'
            set os_icon ""
            set os_color_name "yellow"
            if test -r /etc/os-release
                set -l os_rel (cat /etc/os-release 2>/dev/null)
                set -l idm (string match -r '^ID="?([^"\n]+)"?' -- $os_rel)
                if test (count $idm) -ge 2; and test "$idm[2]" = "solaris"
                    set os_icon "󰖨"
                end
                set -l vm (string match -r '^VERSION_ID="?([^"\n]+)"?' -- $os_rel)
                test (count $vm) -ge 2; and set os_name "$vm[2]"
            end
            if test -z "$os_name"
                set -l uv (uname -v 2>/dev/null)
                if string match -rq '^omnios-(r[^-]+)' -- "$uv"
                    set -l om (string match -r '^omnios-(r[^-]+)' -- "$uv")
                    set os_name "$om[2]"
                else if string match -rq '^joyent_([0-9]+)' -- "$uv"
                    set -l jm (string match -r '^joyent_([0-9]+)' -- "$uv")
                    set os_name "$jm[2]"
                else if test -r /etc/release
                    set -l rline (head -n 1 /etc/release 2>/dev/null)
                    if string match -q '*Solaris*' -- "$rline"
                        set os_icon "󰖨"
                    end
                    if string match -q '*OpenIndiana*' -- "$rline"
                        set -l oim (string match -r '([0-9]{4}\.[0-9]{2}[^ ]*)' -- "$rline")
                        test (count $oim) -ge 2; and set os_name "$oim[2]"
                    end
                end
                if test -z "$os_name"
                    if test -n "$uv"
                        set os_name "$uv"
                    else
                        set os_name (uname -r 2>/dev/null; or echo "illumos")
                    end
                end
            end

        case 'MINGW*' 'MSYS*' 'CYGWIN*' 'Windows*'
            set is_win 1
            set os_color_name "blue"
            set -l ntm (string match -r '_NT-([0-9]+\.[0-9]+)(?:-([0-9]+))?' -- "$os_sys")
            set -l majmin ""
            set -l bld ""
            test (count $ntm) -ge 2; and set majmin "$ntm[2]"
            test (count $ntm) -ge 3; and set bld "$ntm[3]"
            test -z "$majmin"; and set majmin (_fish_prompt_reg_read "CurrentVersion")
            if not string match -rq '^[0-9]+\.[0-9]+' -- "$majmin"
                set majmin ""
            end
            if test -z "$bld"; or not string match -rq '^[0-9]+$' -- "$bld"
                set bld (_fish_prompt_reg_read "CurrentBuildNumber")
                test -z "$bld"; and set bld (_fish_prompt_reg_read "CurrentBuild")
            end
            string match -rq '^[0-9]+$' -- "$bld"; or set bld ""
            set -l nt_ver ""
            if test -n "$majmin"; and test -n "$bld"
                set nt_ver "NT $majmin.$bld"
            else if test -n "$majmin"
                set nt_ver "NT $majmin"
            end
            set -l maj (string replace -r '\..*' '' -- "$majmin")
            set os_icon ""
            if string match -rq '^[0-9]+$' -- "$maj"
                if test "$maj" -le 10
                    if test -n "$bld"; and test "$bld" -ge 22000
                        set os_icon ""
                    else
                        set os_icon ""
                    end
                end
            end
            set -l dv (_fish_prompt_reg_read "DisplayVersion")
            test -z "$dv"; and set dv (_fish_prompt_reg_read "ReleaseId")
            set -l prod (_fish_prompt_reg_read "ProductName")
            set -l win_ver ""
            if string match -rq 'Windows Server ([0-9]+)' -- "$prod"
                set -l sm (string match -r 'Windows Server ([0-9]+)' -- "$prod")
                set win_ver "Server $sm[2]"
            else if string match -rq 'Windows ([0-9]+)' -- "$prod"
                set -l wm (string match -r 'Windows ([0-9]+)' -- "$prod")
                set win_ver "$wm[2]"
            end
            if test "$maj" = "10"; and test -n "$bld"
                if test "$bld" -ge 22000
                    if not string match -rq '^(Server|1[1-9]|[2-9][0-9])' -- "$win_ver"
                        set win_ver "11"
                    end
                else if test -z "$win_ver"; and test "$bld" -ge 10240
                    set win_ver "10"
                end
            end
            if test -n "$win_ver"
                set os_name "$win_ver"
                test -n "$dv"; and set os_name "$win_ver $dv"
            else if test -n "$nt_ver"
                set os_name "$nt_ver"
            else
                set os_name "Windows"
            end
            test -n "$nt_ver"; and set kernel_rel " "(set_color brblue)"󰣆 "(set_color brmagenta)"$nt_ver"

        case '*'
            set os_name "$os_sys"
    end

    set -g _fish_prompt_os_icon "$os_icon"
    set -g _fish_prompt_os_name "$os_name"
    set -g _fish_prompt_os_color_name "$os_color_name"
    set -g _fish_prompt_kernel_rel "$kernel_rel"
    set -g _fish_prompt_is_win "$is_win"
    set -g _fish_prompt_os_sys "$os_sys"
    set -g _fish_prompt_os_cached 1
end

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
