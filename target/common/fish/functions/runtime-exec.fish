function runtime-exec -d "Executa comando no backend configurado por SHELL_RUNTIME"
    set -l script '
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
        runtime-exec "$@"
    '
    command sh -c "$script" _ $argv
end
