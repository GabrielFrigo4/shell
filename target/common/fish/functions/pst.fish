function pst
    if type -q procs
        if isatty stdout
            command procs --tree $argv
        else
            NO_COLOR=1 command procs --tree --color disable $argv
        end
    else
        command ps aux $argv
    end
end
