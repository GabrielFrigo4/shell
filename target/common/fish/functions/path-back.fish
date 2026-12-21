function path-back -d "Adiciona diretório ao final do PATH sem duplicar"
    test -n "$argv[1]"; and test -d "$argv[1]"; or return 0
    if not contains -- "$argv[1]" $PATH
        set -gx PATH $PATH "$argv[1]"
    end
end
