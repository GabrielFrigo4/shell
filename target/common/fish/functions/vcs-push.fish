function vcs-push; if _is_got_worktree; got send $argv; else; git push $argv; end; end
