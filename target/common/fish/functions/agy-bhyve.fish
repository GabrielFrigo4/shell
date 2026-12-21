function agy-bhyve -d "Executa agy na VM Linux Bhyve"
    command sh -c '. "${SHELL_REPO_DIR}/core/ui.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/core/elevate.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/target/freebsd/bhyve.sh" && agy-bhyve "$@"' _ $argv
end
