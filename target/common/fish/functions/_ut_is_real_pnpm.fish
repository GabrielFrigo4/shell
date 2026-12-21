function _ut_is_real_pnpm
    set -l pnpm_bin (command -s pnpm 2>/dev/null)
    test -n "$pnpm_bin"; or return 1
    if test -L "$pnpm_bin"
        set -l lnk (command readlink "$pnpm_bin" 2>/dev/null)
        string match -q "*corepack*" -- "$lnk"; and return 1
    end
    if type -q realpath
        set -l real_p (command realpath "$pnpm_bin" 2>/dev/null)
        string match -q "*corepack*" -- "$real_p"; and return 1
    end
    return 0
end
