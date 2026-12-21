function runtime -d "Controla e inspeciona SHELL_RUNTIME na sessão Fish"
    set -l sub "status"
    if test (count $argv) -gt 0
        set sub "$argv[1]"
    end
    switch $sub
        case -h --help help status exec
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
                runtime "$@"
            '
            command sh -c "$script" _ $argv
            return $status
    end

    set -l norm (command sh -c '. "${SHELL_REPO_DIR}/core/runtime.sh" && _runtime_normalize "$1" && printf "%s\n" "${_RT_NORM}"' _ "$sub")
    if test -z "$norm"
        _ui_err "Modo de runtime inválido '$sub'. Use 'auto', 'native', 'compat', 'container' ou 'vm'."
        return 1
    end
    set -gx SHELL_RUNTIME "$norm"
    command sh -c '. "${SHELL_REPO_DIR}/core/ui.sh" 2> "/dev/null" || true; [ -f "${SHELL_REPO_DIR}/target/freebsd/compat.sh" ] && . "${SHELL_REPO_DIR}/target/freebsd/compat.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/core/runtime.sh"; runtime "$@"' _ $argv
end
