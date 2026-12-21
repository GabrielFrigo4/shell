function path-front -d "Adiciona diretório ao início do PATH sem duplicar"
    test -n "$argv[1]"; and test -d "$argv[1]"; or return 0
    if not contains -- "$argv[1]" $PATH
        set -gx PATH "$argv[1]" $PATH
    end
end
