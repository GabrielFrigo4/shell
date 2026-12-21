function delta --wraps='git-delta' -d "Wrapper para delta / git-delta"
    if command -q delta
        command delta $argv
    else if command -q git-delta
        command git-delta $argv
    else
        echo "delta: comando não encontrado" >&2
        return 127
    end
end
