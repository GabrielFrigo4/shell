# ----------------------------------------------------------------
# Module: Fish Shell Universal Runtime Configuration
# ----------------------------------------------------------------

### --------------------------------
### ENVIRONMENT & PATH
### --------------------------------
if not set -q SHELL_REPO_DIR
    set -l script_dir ""
    set -l current_file (status current-filename 2>/dev/null)
    if test -n "$current_file"
        set -l resolved_file (path resolve -- "$current_file" 2>/dev/null)
        test -z "$resolved_file"; and set resolved_file "$current_file"
        set -l f_dir (path dirname -- "$resolved_file" 2>/dev/null)
        set script_dir (path dirname (path dirname (path dirname "$f_dir" 2>/dev/null) 2>/dev/null) 2>/dev/null)
    end
    set -l repo_candidates "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell" "/c/msys64/home/$USER/.local/share/shell" "$USERPROFILE/.local/share/shell" "$script_dir"
    for cand in $repo_candidates
        if test -n "$cand"; and test -f "$cand/shell.sh"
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

if not set -q JAVA_HOME; or test -z "$JAVA_HOME"
    set -l _java_best ""
    set -l _java_cands \
        /usr/local/openjdk* \
        /usr/lib/jvm/java-*-openjdk-* \
        /usr/lib/jvm/java-*-openjdk \
        /usr/lib/jvm/openjdk* \
        /usr/local/jdk-* \
        /usr/pkg/java/openjdk* \
        /opt/homebrew/opt/openjdk*/libexec/openjdk.jdk/Contents/Home \
        /usr/local/opt/openjdk*/libexec/openjdk.jdk/Contents/Home
    for _java_cand in $_java_cands
        if test -x "$_java_cand/bin/javac"
            set _java_best "$_java_cand"
        end
    end
    if test -n "$_java_best"
        set -gx JAVA_HOME "$_java_best"
    end
end
if set -q JAVA_HOME; and test -d "$JAVA_HOME/bin"; and not contains "$JAVA_HOME/bin" $PATH
    set -gx PATH "$JAVA_HOME/bin" $PATH
end

### --------------------------------
### MODULAR SUBSYSTEMS
### --------------------------------
set -l current_script (status current-filename 2>/dev/null)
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
if status is-interactive; and set -q SHELL_REPO_DIR; and test -r "$SHELL_REPO_DIR/completions/fish/universal-shell.fish"
    function __ushell_load_completions --on-event fish_prompt
        functions -e __ushell_load_completions
        source "$SHELL_REPO_DIR/completions/fish/universal-shell.fish"
    end
end

### --------------------------------
### VAULT & SSH AUTO-SYNC
### --------------------------------
set -l _vault_root ""
for _vc in "$VAULT_DIR" "$HOME/.local/share/vault" "$HOME/.config/vault" "$HOME/.vault"
    if test -n "$_vc"; and test -f "$_vc/vault.fish"
        set _vault_root "$_vc"
        break
    end
end
if test -n "$_vault_root"
    source "$_vault_root/vault.fish"
    set -l _ssh_dir "$_vault_root/keys/ssh"
    test -d "$_ssh_dir"; or set _ssh_dir "$_vault_root/keys"
    if test -d "$_ssh_dir"
        set -l _cache_dir "$HOME/.cache/shell"
        if set -q XDG_RUNTIME_DIR; and test -n "$XDG_RUNTIME_DIR"
            set -l _uid "$USER"
            test -z "$_uid"; and set _uid "user"
            set _cache_dir "$XDG_RUNTIME_DIR/.universal_shell_cache_$_uid"
        end
        set -l _sig_file "$_cache_dir/ssh_keys_sig"
        set -l _sock ""
        set -q SSH_AUTH_SOCK; and set _sock "$SSH_AUTH_SOCK"
        set -l _ssh_sig "$_sock|"(path mtime "$_ssh_dir"/* 2> "/dev/null" | string join ';')
        set -l _prev_sig ""
        if test -r "$_sig_file"
            read -l _prev_sig < "$_sig_file" 2> "/dev/null"
        end
        if test "$_ssh_sig" != "$_prev_sig"
            type -q vault-keys; and vault-keys --quiet > "/dev/null" 2>&1
            mkdir -p "$_cache_dir" 2> "/dev/null"
            printf '%s\n' "$_ssh_sig" > "$_sig_file" 2> "/dev/null"
        end
    end
end
