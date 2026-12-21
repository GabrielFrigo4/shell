function editor -d "Abre o editor preferido do ambiente"
    if set -q EDITOR; and test -n "$EDITOR"
        eval $EDITOR $argv
    else if command -q hx
        command hx $argv
    else if command -q nvim
        command nvim $argv
    else
        command vi $argv
    end
end
