function c
    if type -q bat
        if isatty stdout
            command bat --paging=never $argv
        else
            command bat --plain --color=never --paging=never $argv
        end
    else
        command cat $argv
    end
end
