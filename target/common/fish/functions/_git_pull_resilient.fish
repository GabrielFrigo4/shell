function _git_pull_resilient --argument-names dir mode
    test -n "$dir"; and begin test -d "$dir/.git"; or test -f "$dir/.git"; end; or return 1
    set -lx GIT_TERMINAL_PROMPT 0
    set -l clean_prod 0
    if test "$mode" = "--clean-prod"
        set clean_prod 1
    end

    for line in (command git -C "$dir" diff --numstat 2>/dev/null)
        set -l parts (string split \t -- "$line")
        if test (count $parts) -ge 3; and test "$parts[1]" = "0"; and test "$parts[2]" = "0"; and test -n "$parts[3]"
            command git -C "$dir" checkout -- "$parts[3]" </dev/null >/dev/null 2>&1; or true
        end
    end

    set -l has_stash 0
    set -l st (command git -C "$dir" status --porcelain --ignore-submodules=all 2>/dev/null | string collect)
    if test -n "$st"
        set -l stash_before (command git -C "$dir" rev-parse -q --verify refs/stash 2>/dev/null)
        _ui_warn "Alterações locais ou arquivos novos detectados em $dir."
        _ui_sub "Criando auto-stash defensivo antes da sincronização..."
        command git -C "$dir" stash push -u -m "autostash-before-update-"(date +%s) >/dev/null 2>&1; or true
        set -l stash_after (command git -C "$dir" rev-parse -q --verify refs/stash 2>/dev/null)
        if test -n "$stash_after"; and test "$stash_before" != "$stash_after"
            set has_stash 1
        end
    end
    if test -f "$dir/.gitmodules"
        set -l stale_subs
        for line in (command git -C "$dir" diff --raw --ignore-submodules=dirty 2>/dev/null)
            if string match -qr '^:160000 160000 ' -- "$line"
                set -l parts (string split \t -- "$line")
                if test (count $parts) -ge 2; and test -n "$parts[2]"
                    set -a stale_subs "$parts[2]"
                end
            end
        end
        if test (count $stale_subs) -gt 0
            set -l joined (string join ", " -- $stale_subs)
            _ui_warn "Ponteiros de submódulo desatualizados em $dir ($joined): faça commit/push no superprojeto."
        end
    end

    set -l pull_ok 0
    set -l git_err
    set -l current_branch (command git -C "$dir" branch --show-current 2>/dev/null | string trim)
    set git_err (command git -C "$dir" fetch 2>&1)
    if test $status -eq 0
        set git_err
        if test -n "$current_branch"
            set -l upstream (command git -C "$dir" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null | string trim)
            if test -n "$upstream"
                set git_err (command git -C "$dir" merge --ff-only "$upstream" 2>&1)
                if test $status -eq 0
                    set pull_ok 1
                else
                    set git_err (command git -C "$dir" rebase "$upstream" 2>&1)
                    if test $status -eq 0
                        set pull_ok 1
                    else
                        command git -C "$dir" rebase --abort >/dev/null 2>&1; or true
                        set git_err (command git -C "$dir" merge --no-edit "$upstream" 2>&1)
                        if test $status -eq 0
                            set pull_ok 1
                        else
                            command git -C "$dir" merge --abort >/dev/null 2>&1; or true
                        end
                    end
                end
            else
                set git_err "Branch '$current_branch' sem upstream configurado."
            end
        else
            set pull_ok 1
        end
    end

    if test $pull_ok -eq 1
        if test $has_stash -eq 1
            if test $clean_prod -eq 1
                _ui_warn "Alterações anômalas em produção isoladas em 'git stash list' (Zero-Dirty preservado)."
            else
                if not command git -C "$dir" stash pop >/dev/null 2>&1
                    command git -C "$dir" reset --merge >/dev/null 2>&1; or command git -C "$dir" checkout -f >/dev/null 2>&1; or true
                    _ui_warn "Conflito detectado ao restaurar alterações locais em $dir."
                    _ui_info "Sua versão local foi preservada com segurança em 'git stash list'."
                end
            end
        end
        return 0
    end
    _ui_err "Falha na sincronização Git de $dir."
    set -l err_count 0
    for line in $git_err
        set -l trimmed (string trim -- "$line")
        if test -n "$trimmed"
            set err_count (math $err_count + 1)
            if test $err_count -le 6
                _ui_warn "$trimmed"
            end
        end
    end
    return 1
end
