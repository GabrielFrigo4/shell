function f
    if type -q fd
        if isatty stdout
            command fd $argv
        else
            command fd --color=never $argv
        end
    else
        command find $argv
    end
end
