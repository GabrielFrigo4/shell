# ----------------------------------------------------------------
# Module: Fish Shell Universal Runtime Configuration
# ----------------------------------------------------------------

### --------------------------------
### ENVIRONMENT & PATH
### --------------------------------
if set -q SHELL_REPO_DIR; and string match -q '*\\*' -- "$SHELL_REPO_DIR"
    if type -q cygpath
        set -l _posix_repo (cygpath -u -- "$SHELL_REPO_DIR" 2>/dev/null)
        if test -n "$_posix_repo"; and test -f "$_posix_repo/shell.sh"
            set -gx SHELL_REPO_DIR "$_posix_repo"
        end
    end
end
if not set -q SHELL_REPO_DIR; or not test -f "$SHELL_REPO_DIR/shell.sh"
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

set -l _cache_base "$HOME/.cache"
if set -q XDG_CACHE_HOME; and test -n "$XDG_CACHE_HOME"
    set _cache_base "$XDG_CACHE_HOME"
end
set -gx PYTHONPYCACHEPREFIX "$_cache_base/pycache"
if not test -d "$PYTHONPYCACHEPREFIX"
    mkdir -p "$PYTHONPYCACHEPREFIX" 2>/dev/null
    and chmod 0700 "$PYTHONPYCACHEPREFIX" 2>/dev/null
end

if not set -q JAVA_HOME; or test -z "$JAVA_HOME"
    set -l _java_cache "$_cache_base/shell/java_home"
    if test -r "$_java_cache"
        read -l _java_cached < "$_java_cache" 2>/dev/null
        if test -n "$_java_cached"; and test -x "$_java_cached/bin/javac"
            set -gx JAVA_HOME "$_java_cached"
        end
    else
        set -l _java_best ""
        for _java_cand in /usr/local/openjdk* /usr/lib/jvm/java-*-openjdk-* /usr/lib/jvm/java-*-openjdk /usr/lib/jvm/openjdk* /usr/local/jdk-* /usr/pkg/java/openjdk* /opt/homebrew/opt/openjdk*/libexec/openjdk.jdk/Contents/Home /usr/local/opt/openjdk*/libexec/openjdk.jdk/Contents/Home
            if test -x "$_java_cand/bin/javac"
                set _java_best "$_java_cand"
            end
        end
        mkdir -p "$_cache_base/shell" 2>/dev/null
        printf '%s\n' "$_java_best" > "$_java_cache" 2>/dev/null
        test -n "$_java_best"; and set -gx JAVA_HOME "$_java_best"
    end
end
if set -q JAVA_HOME; and test -d "$JAVA_HOME/bin"; and not contains "$JAVA_HOME/bin" $PATH
    set -gx PATH "$JAVA_HOME/bin" $PATH
end

### --------------------------------
### MODULAR AUTOLOAD SUBSYSTEMS
### --------------------------------
set -l fish_dir ""
if set -q SHELL_REPO_DIR; and test -d "$SHELL_REPO_DIR/target/common/fish/functions"
    set fish_dir "$SHELL_REPO_DIR/target/common/fish"
else
    set -l current_script (status current-filename 2>/dev/null)
    set -l resolved_script (path resolve -- "$current_script" 2>/dev/null)
    test -z "$resolved_script"; and set resolved_script "$current_script"
    set fish_dir (path dirname -- "$resolved_script" 2>/dev/null)
end

if test -n "$fish_dir"; and test -d "$fish_dir/functions"
    if not contains -- "$fish_dir/functions" $fish_function_path
        set -gp fish_function_path "$fish_dir/functions"
    end
else if test -n "$fish_dir"
    test -f "$fish_dir/ui.fish"; and source "$fish_dir/ui.fish"
    test -f "$fish_dir/prompt.fish"; and source "$fish_dir/prompt.fish"
    test -f "$fish_dir/aliases.fish"; and source "$fish_dir/aliases.fish"
end

# Case-sensitive archive aliases kept inline to prevent NTFS/APFS filename collision
function mktZ -d "Cria arquivo .tar.Z limpo do diretório alvo"; _mkar_dispatch -f tZ $argv; end
function mktz -d "Cria arquivo .tar.Z limpo do diretório alvo"; _mkar_dispatch -f tZ $argv; end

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
    if status is-interactive
        set -g __ushell_vault_root "$_vault_root"
        function __ushell_vault_ssh_sync --on-event fish_prompt
            functions -e __ushell_vault_ssh_sync
            set -l _vr "$__ushell_vault_root"
            set -e __ushell_vault_root
            set -l _ssh_dir "$_vr/keys/ssh"
            test -d "$_ssh_dir"; or set _ssh_dir "$_vr/keys"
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
    end
end
