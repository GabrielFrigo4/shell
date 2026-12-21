function r
    if type -q rg
        if isatty stdout
            command rg --smart-case $argv
        else
            command rg --smart-case --color=never $argv
        end
    else
        command grep -Ei $argv
    end
end
