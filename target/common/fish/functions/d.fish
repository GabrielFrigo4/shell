function d
    if type -q dust
        if isatty stdout
            command dust $argv
        else
            NO_COLOR=1 command dust $argv
        end
    else
        command du -h $argv
    end
end
