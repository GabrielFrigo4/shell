function vcs-commit; if _is_got_worktree; got commit $argv; else; git commit $argv; end; end
