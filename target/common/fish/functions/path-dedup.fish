function path-dedup -d "Remove entradas duplicadas do PATH"
    set -l seen
    for p in $PATH
        if not contains -- "$p" $seen
            set -a seen "$p"
        end
    end
    set -gx PATH $seen
end
