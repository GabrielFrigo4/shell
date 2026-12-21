function agy-compat -d "Executa agy no FreeBSD Linuxulator com tuning"
    command sh -c '. "${SHELL_REPO_DIR}/core/ui.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/core/detect.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/core/path.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/target/freebsd/compat.sh" && agy-compat "$@"' _ $argv
end
