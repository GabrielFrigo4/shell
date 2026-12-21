function _shell_ls --argument-names mode
    set -l args $argv[2..-1]
    if type -q eza
        set -l opts --group-directories-first
        if isatty stdout
            set -p opts --icons=auto
        else
            set -p opts --icons=never --color=never
        end
        switch $mode
            case l
                command eza $opts $args
            case ll
                command eza -la $opts --git $args
            case la
                command eza -a $opts $args
            case lt
                command eza --tree $opts $args
            case lr
                command eza -R $opts $args
            case lar
                command eza -aR $opts $args
            case llr
                command eza -laR $opts --git $args
        end
    else if type -q exa
        set -l opts --group-directories-first
        if not isatty stdout
            set -p opts --color=never
        end
        switch $mode
            case l
                command exa $opts $args
            case ll
                command exa -la $opts --git $args
            case la
                command exa -a $opts $args
            case lt
                command exa --tree $opts $args
            case lr
                command exa -R $opts $args
            case lar
                command exa -aR $opts $args
            case llr
                command exa -laR $opts --git $args
        end
    else
        switch $mode
            case lt
                if type -q tree
                    if isatty stdout
                        command tree $args
                    else
                        command tree -n $args
                    end
                else
                    command ls -R $args
                end
            case l
                command ls $args
            case ll
                command ls -laF $args
            case la
                command ls -a $args
            case lr
                command ls -R $args
            case lar
                command ls -aR $args
            case llr
                command ls -laR $args
        end
    end
end
