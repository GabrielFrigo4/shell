function _is_got_worktree
    set -l d "$PWD"
    while test -n "$d"
        if test -d "$d/.got"; or test -f "$d/.got/base-commit"
            return 0
        end
        test "$d" = "/"; and return 1
        set d (dirname "$d")
    end
    return 1
end
