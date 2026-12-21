function vcs-status; if _is_got_worktree; got status $argv; else; git status --short $argv; end; end
