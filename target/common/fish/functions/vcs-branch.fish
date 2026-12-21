function vcs-branch; if _is_got_worktree; got branch $argv; else; git branch $argv; end; end
