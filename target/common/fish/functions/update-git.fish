function update-git -d "Varre e atualiza recursivamente repositórios Git"
    set -l root_dir "."
    if test (count $argv) -gt 0; and not string match -r '^-' -- $argv[1]
        set root_dir $argv[1]
    end

    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-git [diretório] [opções] (alias: upgit)"
                echo ""
                echo "Varre e atualiza repositórios Git recursivamente."
                return 0
        end
    end

    _ui_step "Buscando repositórios Git/Got em: $root_dir"
    for vcs_dir in (find "$root_dir" -maxdepth 3 '(' -type d -name ".git" -print -prune ')' -o '(' -type d -name ".got" -print -prune ')' 2>/dev/null)
        set -l repo (dirname "$vcs_dir")
        if test (basename "$vcs_dir") = ".got"
            _ui_sub "Atualizando worktree Got $repo..."
            if type -q got
                command sh -c 'cd "$1" && got fetch > "/dev/null" 2>&1 || true; got update' _ "$repo"
            end
        else
            set -l branch (git -C "$repo" branch --show-current 2>/dev/null; or echo "detached")
            _ui_sub "Atualizando $repo [$branch]..."
            if _git_is_prod_clone "$repo"
                _git_pull_resilient "$repo" --clean-prod
            else
                _git_pull_resilient "$repo"
            end
        end
    end
    _ui_ok "Operação Git/Got concluída!"
end
