function cd-git-root -d "Vai para a raiz do repositório Git atual"
    set -l root (command git rev-parse --show-toplevel 2>/dev/null)
    if test -n "$root"
        cd -- "$root"
    else
        _ui_err "Não está em um repositório Git."
        return 1
    end
end
