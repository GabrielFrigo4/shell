function t -d "Monitor de sistema interativo (btm/btop/htop/top)"
    if command -q btm
        command btm $argv
    else if command -q btop
        command btop $argv
    else if command -q htop
        command htop $argv
    else
        command top $argv
    end
end
