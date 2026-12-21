function _hypervisor_posix_dispatch
    set -l entry_func $argv[1]
    set -l forward_args $argv[2..-1]
    set -l repo ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/library/hypervisor.sh"
            set repo "$cand"
            break
        end
    end
    if test -z "$repo"
        _ui_err "Módulo library/hypervisor.sh não encontrado."
        return 1
    end

    set -l runner ""
    for candidate_shell in zsh bash sh
        if type -q $candidate_shell
            set runner $candidate_shell
            break
        end
    end
    if test -z "$runner"
        _ui_err "Nenhum shell POSIX (zsh/bash/sh) disponível para executar $entry_func."
        return 1
    end

    command $runner -c '
        _repo="$1"
        _fn="$2"
        shift 2
        export SHELL_REPO_DIR="${_repo}"
        [ -f "${_repo}/core/detect.sh" ] && . "${_repo}/core/detect.sh" 2> "/dev/null" || true
        [ -f "${_repo}/core/ui.sh" ] && . "${_repo}/core/ui.sh" 2> "/dev/null" || true
        [ -f "${_repo}/core/elevate.sh" ] && . "${_repo}/core/elevate.sh" 2> "/dev/null" || true
        [ -f "${_repo}/core/cmd-info.sh" ] && . "${_repo}/core/cmd-info.sh" 2> "/dev/null" || true
        [ -f "${_repo}/target/freebsd/bhyve.sh" ] && [ "$(uname -s 2> "/dev/null")" = "FreeBSD" ] && . "${_repo}/target/freebsd/bhyve.sh" 2> "/dev/null" || true
        . "${_repo}/library/hypervisor.sh"
        "${_fn}" "$@"
    ' _ "$repo" "$entry_func" $forward_args
end
