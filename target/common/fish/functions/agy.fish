function agy -d "Despachante universal do Antigravity CLI"
    set -l host_os (command uname -s 2>/dev/null)
    set -l cur_rt "auto"
    if set -q SHELL_RUNTIME
        set cur_rt "$SHELL_RUNTIME"
    end
    if test "$host_os" != "FreeBSD"; and contains -- "$cur_rt" auto native ""
        command agy $argv
        return $status
    end
    command sh -c '
        . "${SHELL_REPO_DIR}/core/detect.sh" 2> "/dev/null" || true
        . "${SHELL_REPO_DIR}/core/ui.sh" 2> "/dev/null" || true
        . "${SHELL_REPO_DIR}/core/elevate.sh" 2> "/dev/null" || true
        . "${SHELL_REPO_DIR}/core/path.sh" 2> "/dev/null" || true
        [ -f "${SHELL_REPO_DIR}/library/hypervisor.sh" ] && . "${SHELL_REPO_DIR}/library/hypervisor.sh" 2> "/dev/null" || true
        if [ "$(uname -s 2> "/dev/null")" = "FreeBSD" ]; then
            [ -f "${SHELL_REPO_DIR}/target/freebsd/compat.sh" ] && . "${SHELL_REPO_DIR}/target/freebsd/compat.sh" 2> "/dev/null" || true
            [ -f "${SHELL_REPO_DIR}/target/freebsd/bhyve.sh" ] && . "${SHELL_REPO_DIR}/target/freebsd/bhyve.sh" 2> "/dev/null" || true
        fi
        . "${SHELL_REPO_DIR}/core/runtime.sh"
        agy "$@"
    ' _ $argv
end
