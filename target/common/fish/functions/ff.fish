function ff
    if type -q fd
        if isatty stdout
            command fd --hidden --no-ignore $argv
        else
            command fd --hidden --no-ignore --color=never $argv
        end
    else
        command find $argv
    end
end
