function setup -d "Executa o orquestrador Universal Setup (setup.sh)"
    set -l target ""
    for cand in "$SETUP_DIR" "/usr/local/share/setup" "$HOME/.local/share/setup" "$HOME/.config/setup" "$HOME/.setup"
        if test -n "$cand"; and test -f "$cand/setup.sh"
            set target "$cand"
            break
        end
    end
    if test -z "$target"
        update-setup --install; or return 1
        set target "$HOME/.local/share/setup"
    end
    env SETUP_DIR="$target" sh "$target/setup.sh" $argv
end
