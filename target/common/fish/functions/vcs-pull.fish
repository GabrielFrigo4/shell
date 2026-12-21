function vcs-pull; if _is_got_worktree; got fetch; and got update $argv; else; git pull $argv; end; end
