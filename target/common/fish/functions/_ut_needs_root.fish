function _ut_needs_root --argument-names dir
    set -l os_name (uname -s 2>/dev/null | string lower)
    if test "$os_name" != "windows"; and test (id -u 2>/dev/null; or echo 1000) -ne 0
        if test -n "$dir"; and not test -w "$dir"
            return 0
        end
    end
    return 1
end
