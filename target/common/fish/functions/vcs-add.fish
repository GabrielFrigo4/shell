function vcs-add; if _is_got_worktree; got add $argv; else; git add $argv; end; end
