function _system_posix_dispatch
    set -l entry_func $argv[1]
    set -l forward_args $argv[2..-1]
    set -l repo ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/library/system.sh"
            set repo "$cand"
            break
        end
    end
    if test -z "$repo"
        _ui_err "Repositório Shell não localizado para executar $entry_func."
        return 1
    end
    env SHELL_REPO_DIR="$repo" sh -c '. "$1/core/detect.sh"; . "$1/core/ui.sh"; . "$1/core/elevate.sh"; . "$1/library/system.sh"; fn="$2"; shift 2; "$fn" "$@"' _ "$repo" "$entry_func" $forward_args
end
