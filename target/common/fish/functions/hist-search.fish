function hist-search -d "Busca no histórico do Fish"
    if test (count $argv) -gt 0
        history search --contains -- $argv
    else
        history
    end
end
