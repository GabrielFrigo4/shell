# ----------------------------------------------------------------
# Module: Fish Shell Universal Runtime Configuration
# ----------------------------------------------------------------

### --------------------------------
### ENVIRONMENT & PATH
### --------------------------------
if not set -q SHELL_REPO_DIR
    set -l script_dir ""
    set -l current_file (status filename 2>/dev/null)
    if test -n "$current_file"
        set -l resolved_file (path resolve -- "$current_file" 2>/dev/null)
        test -z "$resolved_file"; and set resolved_file "$current_file"
        set -l f_dir (path dirname -- "$resolved_file" 2>/dev/null)
        set script_dir (path dirname (path dirname (path dirname "$f_dir" 2>/dev/null) 2>/dev/null) 2>/dev/null)
    end
    set -l repo_candidates "$HOME/.local/share/shell" "/usr/local/share/shell" "$HOME/.config/shell" "$HOME/.shell" "$script_dir"
    for cand in $repo_candidates
        if test -n "$cand" -a -f "$cand/shell.sh"
            set -gx SHELL_REPO_DIR "$cand"
            break
        end
    end
end

for p in "$HOME/.local/bin" "$HOME/.cargo/bin"
    if test -d "$p"; and not contains "$p" $PATH
        set -gx PATH "$p" $PATH
    end
end

if set -q XDG_CACHE_HOME
    set -gx PYTHONPYCACHEPREFIX "$XDG_CACHE_HOME/pycache"
else
    set -gx PYTHONPYCACHEPREFIX "$HOME/.cache/pycache"
end
if not test -d "$PYTHONPYCACHEPREFIX"
    mkdir -p "$PYTHONPYCACHEPREFIX" 2>/dev/null
    and chmod 0700 "$PYTHONPYCACHEPREFIX" 2>/dev/null
end

### --------------------------------
### MODULAR SUBSYSTEMS
### --------------------------------
set -l current_script (status filename 2>/dev/null)
set -l resolved_script (path resolve -- "$current_script" 2>/dev/null)
test -z "$resolved_script"; and set resolved_script "$current_script"
set -l fish_dir (path dirname -- "$resolved_script" 2>/dev/null)
if not test -f "$fish_dir/ui.fish"; and set -q SHELL_REPO_DIR; and test -n "$SHELL_REPO_DIR"
    set fish_dir "$SHELL_REPO_DIR/target/common/fish"
end

if test -n "$fish_dir"
    test -f "$fish_dir/ui.fish"; and source "$fish_dir/ui.fish"
    test -f "$fish_dir/prompt.fish"; and source "$fish_dir/prompt.fish"
    test -f "$fish_dir/aliases.fish"; and source "$fish_dir/aliases.fish"
end
