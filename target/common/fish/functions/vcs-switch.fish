function vcs-switch; if _is_got_worktree; got update -b $argv; else; git switch $argv; end; end
