function vcs-log; if _is_got_worktree; got log -l 20 $argv; else; git log --oneline --decorate --graph -n 20 $argv; end; end
