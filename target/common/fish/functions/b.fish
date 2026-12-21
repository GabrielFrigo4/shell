function b
    if type -q bat
        if isatty stdout
            command bat $argv
        else
            command bat --plain --color=never --paging=never $argv
        end
    else if isatty stdout
        command less $argv
    else
        command cat $argv
    end
end
