function vcs-revert; if _is_got_worktree; got revert $argv; else; git restore $argv; end; end
