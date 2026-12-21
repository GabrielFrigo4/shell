function bench-shell -d "Executa benchmark de latência do Universal Shell"
    set -l target ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/benchmark.sh"
            set target "$cand"
            break
        end
    end
    if test -z "$target"
        _ui_err "Script benchmark.sh não encontrado."
        return 1
    end
    sh "$target/benchmark.sh" $argv
end
