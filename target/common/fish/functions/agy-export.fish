function agy-export -d "Exporta sessões do Antigravity CLI com redação de segredos"
    set -l py (command -s python3 2>/dev/null)
    if test -z "$py"
        _ui_err "python3 não encontrado no PATH para executar agy-export."
        return 1
    end
    set -l script ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/.scripts/agy-export.py"
            set script "$cand/.scripts/agy-export.py"
            break
        end
    end
    if test -z "$script"
        _ui_err "Script .scripts/agy-export.py não encontrado no runtime do Shell."
        return 1
    end
    env PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 $py -B "$script" $argv
end
