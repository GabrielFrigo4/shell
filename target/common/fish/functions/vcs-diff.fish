function vcs-diff; if _is_got_worktree; got diff $argv; else; git diff $argv; end; end
