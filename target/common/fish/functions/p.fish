function p
    if type -q procs
        if isatty stdout
            command procs $argv
        else
            NO_COLOR=1 command procs --color disable $argv
        end
    else
        command ps aux $argv
    end
end
