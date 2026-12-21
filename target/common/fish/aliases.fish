# ----------------------------------------------------------------
# Module: Fish Shell Ecosystem Orchestration & Update Functions
# ----------------------------------------------------------------

function _as_root
    if test (count $argv) -eq 0
        return 1
    end
    if test (id -u) -eq 0
        command $argv
    else if type -q doas
        command doas $argv
    else if type -q sudo
        command sudo $argv
    else
        _ui_err "Nenhum utilitário de elevação ('doas' ou 'sudo') encontrado."
        return 1
    end
end

function _git_is_prod_clone --argument-names dir
    test -n "$dir"; and test -d "$dir"; or return 1
    set -l real (realpath "$dir" 2>/dev/null; or command sh -c 'CDPATH="" cd -P "$1" 2>/dev/null && pwd -P' _ "$dir"; or echo "$dir")
    switch "$real"
        case "/usr/local/share/shell" "/usr/local/share/profile" "/usr/local/share/setup"
            return 0
    end
    set -l home_real (realpath "$HOME" 2>/dev/null; or command sh -c 'CDPATH="" cd -P "$1" 2>/dev/null && pwd -P' _ "$HOME"; or echo "$HOME")
    set -l bases "$home_real"
    if set -q USERPROFILE; and test -n "$USERPROFILE"
        set -l win_home "$USERPROFILE"
        if type -q cygpath
            set win_home (cygpath -u "$USERPROFILE" 2>/dev/null; or echo "$USERPROFILE")
        else
            set win_home (string replace -a '\\' '/' -- "$USERPROFILE")
        end
        set win_home (realpath "$win_home" 2>/dev/null; or echo "$win_home")
        if test -n "$win_home"; and not contains -- "$win_home" $bases
            set bases $bases "$win_home"
        end
    end
    for base in $bases
        for rel in \
            ".local/share/profile" ".local/share/shell" ".local/share/setup" ".local/share/vault" \
            ".config/profile" ".config/shell" ".config/setup" ".config/vault" \
            ".config/nvim" ".config/helix" ".config/emacs" \
            ".profile" ".shell" ".setup" ".vault" ".emacs.d" ".vim" "vimfiles" \
            "AppData/Roaming/helix" "AppData/Roaming/.emacs.d" "AppData/Local/nvim"
            if test "$real" = "$base/$rel"
                return 0
            end
        end
    end
    return 1
end

function _git_pull_resilient --argument-names dir mode
    test -n "$dir"; and begin test -d "$dir/.git"; or test -f "$dir/.git"; end; or return 1
    set -lx GIT_TERMINAL_PROMPT 0
    set -l clean_prod 0
    if test "$mode" = "--clean-prod"
        set clean_prod 1
    end

    for line in (command git -C "$dir" diff --numstat 2>/dev/null)
        set -l parts (string split \t -- "$line")
        if test (count $parts) -ge 3; and test "$parts[1]" = "0"; and test "$parts[2]" = "0"; and test -n "$parts[3]"
            command git -C "$dir" checkout -- "$parts[3]" </dev/null >/dev/null 2>&1; or true
        end
    end

    set -l has_stash 0
    set -l st (command git -C "$dir" status --porcelain 2>/dev/null | string collect)
    if test -n "$st"
        set -l stash_before (command git -C "$dir" rev-parse -q --verify refs/stash 2>/dev/null)
        _ui_warn "Alterações locais ou arquivos novos detectados em $dir."
        _ui_sub "Criando auto-stash defensivo antes da sincronização..."
        command git -C "$dir" stash push -u -m "autostash-before-update-"(date +%s) >/dev/null 2>&1; or true
        set -l stash_after (command git -C "$dir" rev-parse -q --verify refs/stash 2>/dev/null)
        if test -n "$stash_after"; and test "$stash_before" != "$stash_after"
            set has_stash 1
        end
    end

    set -l pull_ok 0
    set -l git_err
    set -l current_branch (command git -C "$dir" branch --show-current 2>/dev/null | string trim)
    set git_err (command git -C "$dir" fetch 2>&1)
    if test $status -eq 0
        set git_err
        if test -n "$current_branch"
            set -l upstream (command git -C "$dir" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null | string trim)
            if test -n "$upstream"
                set git_err (command git -C "$dir" merge --ff-only "$upstream" 2>&1)
                if test $status -eq 0
                    set pull_ok 1
                else
                    set git_err (command git -C "$dir" rebase "$upstream" 2>&1)
                    if test $status -eq 0
                        set pull_ok 1
                    else
                        command git -C "$dir" rebase --abort >/dev/null 2>&1; or true
                        set git_err (command git -C "$dir" merge --no-edit "$upstream" 2>&1)
                        if test $status -eq 0
                            set pull_ok 1
                        else
                            command git -C "$dir" merge --abort >/dev/null 2>&1; or true
                        end
                    end
                end
            else
                set git_err "Branch '$current_branch' sem upstream configurado."
            end
        else
            set pull_ok 1
        end
    end

    if test $pull_ok -eq 1
        if test $has_stash -eq 1
            if test $clean_prod -eq 1
                _ui_warn "Alterações anômalas em produção isoladas em 'git stash list' (Zero-Dirty preservado)."
            else
                if not command git -C "$dir" stash pop >/dev/null 2>&1
                    command git -C "$dir" reset --merge >/dev/null 2>&1; or command git -C "$dir" checkout -f >/dev/null 2>&1; or true
                    _ui_warn "Conflito detectado ao restaurar alterações locais em $dir."
                    _ui_info "Sua versão local foi preservada com segurança em 'git stash list'."
                end
            end
        end
        return 0
    end
    _ui_err "Falha na sincronização Git de $dir."
    set -l err_count 0
    for line in $git_err
        set -l trimmed (string trim -- "$line")
        if test -n "$trimmed"
            set err_count (math $err_count + 1)
            if test $err_count -le 6
                _ui_warn "$trimmed"
            end
        end
    end
    return 1
end

function update-setup -d "Atualiza o clone local do Universal Setup via git pull sem executar receitas"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-setup [opções] (aliases: upstp, upsetup)"
                echo ""
                echo "Atualiza o clone local do Universal Setup sem executar receitas."
                echo ""
                echo "Opções:"
                echo "  -s, --status    Audita o status do repositório Git do Setup"
                echo "  -d, --doctor    Executa diagnóstico do Setup (setup.sh doctor)"
                echo "  -n, --dry-run   Simula a atualização sem alterar arquivos"
                echo "  --install       Clona o Setup em ~/.local/share/setup caso ausente"
                echo "  -h, --help      Exibe esta ajuda"
                return 0
        end
    end

    set -l mode "update"
    for arg in $argv
        switch $arg
            case '-s' '--status'
                set mode "status"
            case '-d' '--doctor'
                set mode "doctor"
            case '-n' '--dry-run'
                set mode "dry-run"
            case '--install'
                set mode "install"
        end
    end

    set -l target ""
    set -l candidates "$SETUP_DIR" "/usr/local/share/setup" "$HOME/.local/share/setup" "$HOME/.config/setup" "$HOME/.setup"
    for cand in $candidates
        if test -n "$cand"
            if test -e "$cand/.git"; or test -f "$cand/setup.sh"
                set target "$cand"
                break
            end
        end
    end

    if test -z "$target"
        if test "$mode" = "install"
            set target "$HOME/.local/share/setup"
            _ui_step "Clonando Universal Setup em $target..."
            mkdir -p (dirname "$target") 2>/dev/null
            if type -q gh; and gh repo clone "GabrielFrigo4/setup" "$target" 2>/dev/null
                chmod 0755 "$target/setup.sh" "$target/bootstrap.sh" "$target/.githooks/"* 2>/dev/null
                _ui_ok "Universal Setup clonado em $target!"
                return 0
            else if git clone "https://github.com/GabrielFrigo4/setup.git" "$target"
                chmod 0755 "$target/setup.sh" "$target/bootstrap.sh" "$target/.githooks/"* 2>/dev/null
                _ui_ok "Universal Setup clonado em $target!"
                return 0
            end
            _ui_err "Falha ao clonar Universal Setup."
            return 1
        end
        _ui_info "Nenhum repositório do Setup encontrado."
        return 1
    end

    if test "$mode" = "status"
        _ui_step "Auditando Universal Setup em $target..."
        git -C "$target" status -s -b
        return 0
    else if test "$mode" = "dry-run"
        _ui_sub "[DRY-RUN PULL] $target"
        return 0
    else if test "$mode" = "doctor"
        sh "$target/setup.sh" doctor
        return $status
    end

    _ui_step "Atualizando Universal Setup em $target..."
    _git_pull_resilient "$target" --clean-prod
    chmod 0755 "$target/setup.sh" "$target/bootstrap.sh" "$target/.githooks/"* 2>/dev/null
    _ui_ok "Universal Setup atualizado com sucesso!"
end
function upstp --wraps='update-setup'; update-setup $argv; end
function upsetup --wraps='update-setup'; update-setup $argv; end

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

function update-shell -d "Atualiza o repositório Universal Shell via git pull"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-shell [opções] (alias: upsh)"
                echo ""
                echo "Atualiza o repositório Universal Shell via git pull resiliente e recarrega."
                echo ""
                echo "Opções:"
                echo "  -s, --status    Audita o status do repositório Git local sem puxar"
                echo "  -n, --dry-run   Simula a sincronização sem efetuar pull"
                echo "  -h, --help      Exibe esta ajuda"
                return 0
        end
    end

    set -l target ""
    set -l candidates "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
    for cand in $candidates
        if test -n "$cand"; and test -d "$cand/.git"
            set target "$cand"
            break
        end
    end

    if test -z "$target"
        _ui_info "Repositório do Universal Shell não encontrado."
        return 1
    end

    set -l mode "update"
    for arg in $argv
        switch $arg
            case '-s' '--status'
                set mode "status"
            case '-n' '--dry-run'
                set mode "dry-run"
        end
    end

    if test "$mode" = "status"
        _ui_step "Auditando repositório do Universal Shell em $target..."
        git -C "$target" status -s -b
        return 0
    else if test "$mode" = "dry-run"
        _ui_step "[DRY-RUN] Atualização do Universal Shell em $target..."
        _ui_sub "git -C $target pull --ff-only"
        return 0
    end

    _ui_step "Atualizando Universal Shell em $target..."
    _git_pull_resilient "$target" --clean-prod
    _ui_ok "Universal Shell atualizado com sucesso!"
end
function upsh --wraps='update-shell'; update-shell $argv; end

function reinstall-shell -d "Atualiza e reinstala o Universal Shell preservando o contexto ativo"
    set -l target ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/install.sh"
            set target "$cand"
            break
        end
    end
    if test -z "$target"
        _ui_err "Repositório do Universal Shell não encontrado."
        return 1
    end
    _ui_step "Atualizando repositório do Universal Shell em $target..."
    _git_pull_resilient "$target" --clean-prod; or return 1
    set -l ctx (test -n "$SHELL_CONTEXT"; and echo "$SHELL_CONTEXT"; or echo "desktop")
    set -l ul (test -n "$SHELL_USERLAND"; and echo "$SHELL_USERLAND"; or echo "default")
    set -l rt (test -n "$SHELL_RUNTIME"; and echo "$SHELL_RUNTIME"; or echo "auto")
    set -l inst_args --context "$ctx" --userland "$ul" --runtime "$rt"
    _ui_sub "Reinstalando via install.sh com contexto '$ctx' (fish)..."
    sh "$target/install.sh" $inst_args $argv; or return 1
    _ui_info "Recarregando ambiente do Fish..."
    if test -f "$HOME/.config/fish/config.fish"
        source "$HOME/.config/fish/config.fish"
    end
    _ui_ok "Universal Shell totalmente reinstalado e recarregado!"
end
function resh --wraps='reinstall-shell'; reinstall-shell $argv; end

function bench-shell -d "Executa benchmark de latência do Universal Shell"
    set -l target ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/benchmark.sh"
            set target "$cand"
            break
        end
    end
    if test -z "$target"
        _ui_err "Script benchmark.sh não encontrado."
        return 1
    end
    sh "$target/benchmark.sh" $argv
end
function bsh --wraps='bench-shell'; bench-shell $argv; end
function shell-bench --wraps='bench-shell'; bench-shell $argv; end

function update-vault -d "Sincroniza o repositório Universal Vault e recarrega"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-vault [opções] (alias: upvt)"
                echo ""
                echo "Sincroniza segredos do Vault e recarrega chaves SSH."
                return 0
        end
    end

    set -l target ""
    set -l candidates "$VAULT_DIR" "$HOME/.local/share/vault" "$HOME/.config/vault" "$HOME/.vault"
    for cand in $candidates
        if test -n "$cand"; and test -d "$cand/.git"
            set target "$cand"
            break
        end
    end

    if test -z "$target"
        _ui_info "Repositório do Universal Vault não encontrado."
        return 1
    end

    for arg in $argv
        switch $arg
            case '-s' '--status'
                _ui_step "Status do Universal Vault em: $target..."
                git -C "$target" status -s -b
                return 0
            case '-k' '--keys'
                _ui_step "Sincronizando chaves SSH do Vault..."
                if type -q vault-keys
                    vault-keys
                else
                    _ui_warn "vault-keys indisponível"
                end
                return 0
            case '-p' '--perms'
                _ui_step "Auto-curando permissões do Vault..."
                if type -q vault-perms
                    vault-perms "$target"
                else
                    _ui_warn "vault-perms indisponível"
                end
                return 0
            case '-n' '--dry-run'
                _ui_step "[DRY-RUN] Atualização do Universal Vault em: $target..."
                _ui_sub "git -C $target pull --ff-only"
                return 0
        end
    end

    _ui_step "Atualizando Universal Vault em: $target..."
    _git_pull_resilient "$target" --clean-prod
    set -l _cache_dir "$HOME/.cache/shell"
    if set -q XDG_RUNTIME_DIR; and test -n "$XDG_RUNTIME_DIR"
        set -l _uid (id -un 2> "/dev/null")
        test -z "$_uid"; and set _uid "user"
        set _cache_dir "$XDG_RUNTIME_DIR/.universal_shell_cache_$_uid"
    end
    rm -f "$_cache_dir/ssh_keys_sig" 2> "/dev/null"
    type -q vault-perms; and vault-perms > "/dev/null" 2>&1
    type -q vault-keys; and vault-keys --quiet > "/dev/null" 2>&1
    _ui_ok "Universal Vault atualizado com sucesso!"
end
function upvt --wraps='update-vault'; update-vault $argv; end

function _ensure_windows_vim_junction --argument-names vimfiles_dir win_home is_status is_dry
    test -n "$vimfiles_dir"; and test -d "$vimfiles_dir"; or return 0

    set -l real_source (realpath "$vimfiles_dir" 2>/dev/null; or command sh -c 'CDPATH="" cd -P "$1" 2>/dev/null && pwd -P' _ "$vimfiles_dir"; or echo "$vimfiles_dir")
    set -l seen_dests
    set -l raw_dests "$HOME/.vim"
    if test -n "$win_home"
        set raw_dests $raw_dests "$win_home/.vim"
    end

    for dst in $raw_dests
        set -l parent_dir (dirname "$dst")
        test -d "$parent_dir"; or continue
        set -l real_parent (realpath "$parent_dir" 2>/dev/null; or command sh -c 'CDPATH="" cd -P "$1" 2>/dev/null && pwd -P' _ "$parent_dir"; or echo "$parent_dir")
        set -l canon_dst "$real_parent/.vim"
        if contains -- "$canon_dst" $seen_dests
            continue
        end
        set seen_dests $seen_dests "$canon_dst"

        if test -L "$dst"
            if test -d "$dst"
                set -l real_dst (realpath "$dst" 2>/dev/null; or command sh -c 'CDPATH="" cd -P "$1" 2>/dev/null && pwd -P' _ "$dst")
                if test "$real_dst" = "$real_source"
                    if test $is_dry -eq 1
                        _ui_sub "[IN-SYNC] Junction Vim: $dst -> $vimfiles_dir"
                    else
                        _ui_ok "Junction Vim sincronizada: $dst -> $vimfiles_dir"
                    end
                    continue
                end
                if test $is_status -eq 1
                    _ui_warn "Junction Vim divergente: $dst -> $real_dst (esperado: $vimfiles_dir)"
                    continue
                else if test $is_dry -eq 1
                    _ui_sub "[DRY-RUN JUNCTION] Recriar $dst -> $vimfiles_dir"
                    continue
                end
            else
                if test $is_status -eq 1
                    _ui_warn "Link Vim quebrado em $dst (esperado: $vimfiles_dir)"
                    continue
                else if test $is_dry -eq 1
                    _ui_sub "[DRY-RUN JUNCTION] Recriar $dst -> $vimfiles_dir"
                    continue
                end
            end
            unlink "$dst" 2>/dev/null; or rm -f "$dst" 2>/dev/null; or rmdir "$dst" 2>/dev/null
            if test -L "$dst"; or test -e "$dst"
                if type -q cmd.exe
                    set -l win_rm_dst "$dst"
                    if type -q cygpath
                        set win_rm_dst (cygpath -w "$dst" 2>/dev/null; or echo "$dst")
                    else
                        set win_rm_dst (string replace -a '/' '\\' -- "$dst")
                    end
                    begin
                        set -lx MSYS2_ARG_CONV_EXCL "*"
                        command cmd.exe /c rmdir "$win_rm_dst" >/dev/null 2>&1
                    end
                end
            end
            if test -L "$dst"; or test -e "$dst"
                _ui_warn "Não foi possível remover link Vim existente em $dst."
                continue
            end
        else if test -d "$dst"
            set -l real_dst (realpath "$dst" 2>/dev/null; or command sh -c 'CDPATH="" cd -P "$1" 2>/dev/null && pwd -P' _ "$dst")
            if test "$real_dst" = "$real_source"
                if test $is_dry -eq 1
                    _ui_sub "[IN-SYNC] Junction Vim: $dst -> $vimfiles_dir"
                else
                    _ui_ok "Junction Vim sincronizada: $dst -> $vimfiles_dir"
                end
                continue
            end
            set -l entries (command ls -A "$dst" 2>/dev/null)
            if not test -r "$dst"; or test (count $entries) -gt 0
                _ui_warn "Diretório real não-vazio em $dst; preservando dados do usuário sem criar junction."
                continue
            else if test $is_status -eq 1
                _ui_warn "Diretório vazio em $dst bloqueia junction para $vimfiles_dir"
                continue
            else if test $is_dry -eq 1
                _ui_sub "[DRY-RUN JUNCTION] Remover diretório vazio e criar $dst -> $vimfiles_dir"
                continue
            end
            rmdir "$dst" 2>/dev/null; or begin
                _ui_warn "Falha ao remover diretório vazio em $dst."
                continue
            end
        else if test -e "$dst"
            _ui_warn "Arquivo existente em $dst impede criação da junction para $vimfiles_dir."
            continue
        else
            if test $is_status -eq 1
                _ui_warn "Junction Vim ausente: $dst -> $vimfiles_dir"
                continue
            else if test $is_dry -eq 1
                _ui_sub "[DRY-RUN JUNCTION] $dst -> $vimfiles_dir"
                continue
            end
        end

        if type -q cmd.exe
            set -l win_dst "$dst"
            set -l win_src "$vimfiles_dir"
            if type -q cygpath
                set win_dst (cygpath -w "$dst" 2>/dev/null; or echo "$dst")
                set win_src (cygpath -w "$vimfiles_dir" 2>/dev/null; or echo "$vimfiles_dir")
            else
                set win_dst (string replace -a '/' '\\' -- "$dst")
                set win_src (string replace -a '/' '\\' -- "$vimfiles_dir")
            end
            begin
                set -lx MSYS2_ARG_CONV_EXCL "*"
                command cmd.exe /c mklink /J "$win_dst" "$win_src" >/dev/null 2>&1
            end
            if test $status -eq 0
                _ui_ok "Junction Vim criada: $dst -> $vimfiles_dir"
            else
                _ui_warn "Falha ao criar junction Vim em $dst."
            end
        else if ln -s "$vimfiles_dir" "$dst" >/dev/null 2>&1
            _ui_ok "Link Vim criado: $dst -> $vimfiles_dir"
        else
            _ui_warn "Falha ao criar link Vim em $dst."
        end
    end
end

function update-editors -d "Atualiza os repositórios da Suíte de Editores"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-editors [opções] (alias: uped)"
                echo ""
                echo "Inspeciona e atualiza ~/.emacs.d, ~/.config/nvim, helix e vim."
                return 0
        end
    end

    set -l is_status 0
    set -l is_dry 0
    for arg in $argv
        switch $arg
            case '-s' '--status'
                set is_status 1
            case '-n' '--dry-run'
                set is_dry 1
        end
    end

    set -l is_windows 0
    set -l win_home ""
    set -l win_appdata ""
    set -l win_localappdata ""
    if string match -rq '^(MINGW|MSYS|CYGWIN|.*_NT)' -- (uname -s 2>/dev/null)
        set is_windows 1
        if set -q USERPROFILE; and test -n "$USERPROFILE"
            if type -q cygpath
                set win_home (cygpath -u "$USERPROFILE" 2>/dev/null; or echo "$USERPROFILE")
            else
                set win_home (string replace -a '\\' '/' -- "$USERPROFILE")
            end
        end
        if set -q APPDATA; and test -n "$APPDATA"
            if type -q cygpath
                set win_appdata (cygpath -u "$APPDATA" 2>/dev/null; or echo "$APPDATA")
            else
                set win_appdata (string replace -a '\\' '/' -- "$APPDATA")
            end
        else if test -n "$win_home"
            set win_appdata "$win_home/AppData/Roaming"
        end
        if set -q LOCALAPPDATA; and test -n "$LOCALAPPDATA"
            if type -q cygpath
                set win_localappdata (cygpath -u "$LOCALAPPDATA" 2>/dev/null; or echo "$LOCALAPPDATA")
            else
                set win_localappdata (string replace -a '\\' '/' -- "$LOCALAPPDATA")
            end
        else if test -n "$win_home"
            set win_localappdata "$win_home/AppData/Local"
        end
    end

    set -l editor_dirs "$HOME/.emacs.d" "$HOME/.config/nvim" "$HOME/.config/helix" "$HOME/vimfiles" "$HOME/.vim"
    if test $is_windows -eq 1
        test -n "$win_home"; and set editor_dirs $editor_dirs "$win_home/.emacs.d" "$win_home/vimfiles" "$win_home/.vim"
        test -n "$win_appdata"; and set editor_dirs $editor_dirs "$win_appdata/.emacs.d" "$win_appdata/helix"
        test -n "$win_localappdata"; and set editor_dirs $editor_dirs "$win_localappdata/nvim"
    end

    set -l processed_targets
    set -l found 0
    if test $is_status -eq 1
        _ui_step "Auditando Suíte de Editores..."
    else if test $is_dry -eq 1
        _ui_step "Simulando atualização da Suíte de Editores..."
    else
        _ui_step "Atualizando a Suíte de Editores..."
    end
    for ed in $editor_dirs
        test -n "$ed"; or continue
        if test -d "$ed/.git"; or test -f "$ed/.git"
            set -l real_ed (realpath "$ed" 2>/dev/null; or command sh -c 'CDPATH="" cd -P "$1" 2>/dev/null && pwd -P' _ "$ed"; or echo "$ed")
            if contains -- "$real_ed" $processed_targets
                continue
            end
            set processed_targets $processed_targets "$real_ed"
            set found (math $found + 1)
            set -l ed_name (basename "$ed")
            if test $is_status -eq 1
                _ui_sub "Status de $ed_name em $ed..."
                git -C "$ed" status -s -b
            else if test $is_dry -eq 1
                _ui_sub "[DRY-RUN] Atualização de $ed_name em $ed"
            else
                _ui_sub "Atualizando $ed_name em $ed..."
                _git_pull_resilient "$ed" --clean-prod
            end
        end
    end

    if test $is_windows -eq 1
        set -l vimfiles_dir ""
        for cand in "$HOME/vimfiles" "$win_home/vimfiles"
            if test -n "$cand"; and test -d "$cand"
                set vimfiles_dir "$cand"
                break
            end
        end
        if test -n "$vimfiles_dir"
            set found (math $found + 1)
            _ensure_windows_vim_junction "$vimfiles_dir" "$win_home" $is_status $is_dry
        end
    end

    if test $found -eq 0
        _ui_info "Nenhum repositório de editor encontrado nos caminhos padrão."
    else
        _ui_ok "Suíte de Editores sincronizada com sucesso!"
    end
end
function uped --wraps='update-editors'; update-editors $argv; end

function update-profile -d "Atualiza Universal Profile e sincroniza dotfiles"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-profile [opções] (alias: uprc, upprofile, sync-profile)"
                echo ""
                echo "Atualiza o repositório Universal Profile e sincroniza dotfiles."
                return 0
        end
    end

    set -l target ""
    set -l candidates "$PROFILE_DIR" "$HOME/.local/share/profile" "$HOME/.config/profile" "$HOME/.profile.d"
    for cand in $candidates
        if test -n "$cand"; and test -d "$cand/.git"
            set target "$cand"
            break
        end
    end

    if test -z "$target"
        _ui_info "Repositório do Universal Profile não encontrado."
        return 1
    end

    for arg in $argv
        switch $arg
            case '-s' '--status'
                _ui_step "Status do Universal Profile em: $target..."
                git -C "$target" status -s -b
                return 0
            case '-n' '--dry-run'
                _ui_step "[DRY-RUN] Atualização do Universal Profile em: $target..."
                _ui_sub "git -C $target pull --ff-only"
                return 0
        end
    end

    _ui_step "Atualizando Universal Profile em: $target..."
    _git_pull_resilient "$target" --clean-prod
    if test -f "$target/profile.sh"
        _ui_sub "Sincronizando dotfiles via profile.sh..."
        sh "$target/profile.sh" sync $argv
    end
    _ui_ok "Universal Profile atualizado e sincronizado com sucesso!"
end
function uprc --wraps='update-profile'; update-profile $argv; end
function upprofile --wraps='update-profile'; update-profile $argv; end
function sync-profile --wraps='update-profile'; update-profile $argv; end

function update-git -d "Varre e atualiza recursivamente repositórios Git"
    set -l root_dir "."
    if test (count $argv) -gt 0; and not string match -r '^-' -- $argv[1]
        set root_dir $argv[1]
    end

    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-git [diretório] [opções] (alias: upgit)"
                echo ""
                echo "Varre e atualiza repositórios Git recursivamente."
                return 0
        end
    end

    _ui_step "Buscando repositórios Git/Got em: $root_dir"
    for vcs_dir in (find "$root_dir" -maxdepth 3 '(' -type d -name ".git" -print -prune ')' -o '(' -type d -name ".got" -print -prune ')' 2>/dev/null)
        set -l repo (dirname "$vcs_dir")
        if test (basename "$vcs_dir") = ".got"
            _ui_sub "Atualizando worktree Got $repo..."
            if type -q got
                command sh -c 'cd "$1" && got fetch > "/dev/null" 2>&1 || true; got update' _ "$repo"
            end
        else
            set -l branch (git -C "$repo" branch --show-current 2>/dev/null; or echo "detached")
            _ui_sub "Atualizando $repo [$branch]..."
            if _git_is_prod_clone "$repo"
                _git_pull_resilient "$repo" --clean-prod
            else
                _git_pull_resilient "$repo"
            end
        end
    end
    _ui_ok "Operação Git/Got concluída!"
end
function upgit --wraps='update-git'; update-git $argv; end

function clean-system -d "Limpeza de pacotes órfãos, dependências obsoletas e caches do sistema"
    _ui_step "Executando limpeza de pacotes órfãos e caches do sistema..."
    if type -q apt
        _ui_sub "Removendo pacotes órfãos via apt autoremove..."
        sudo apt autoremove --yes; or doas apt autoremove --yes
        _ui_sub "Limpando cache de pacotes baixados pelo apt..."
        sudo apt clean 2>/dev/null; or doas apt clean 2>/dev/null
    else if type -q dnf
        _ui_sub "Removendo pacotes órfãos via dnf autoremove..."
        sudo dnf autoremove --assumeyes; or doas dnf autoremove --assumeyes
    else if type -q pacman
        set -l orphans (pacman -Qtdq 2>/dev/null)
        if test -n "$orphans"
            _ui_sub "Removendo pacotes órfãos via pacman..."
            sudo pacman -Rns --noconfirm $orphans; or doas pacman -Rns --noconfirm $orphans
        end
    else if type -q pkg
        _ui_sub "Removendo pacotes órfãos via pkg autoremove..."
        sudo pkg autoremove --yes; or doas pkg autoremove --yes
        _ui_sub "Limpando cache de pacotes via pkg clean..."
        sudo pkg clean --yes 2>/dev/null; or doas pkg clean --yes 2>/dev/null
    else if type -q brew
        _ui_sub "Executando limpeza de dependências obsoletas via Homebrew..."
        brew cleanup --prune=all
    end

    if type -q flatpak
        _ui_sub "Removendo runtimes órfãos do Flatpak..."
        if command flatpak list --system --columns=ref 2> "/dev/null" | string match -qr '.'
            _as_root flatpak --system uninstall --unused --assumeyes > "/dev/null" 2>&1
        end
        if command flatpak list --user --columns=ref 2> "/dev/null" | string match -qr '.'
            command flatpak --user uninstall --unused --assumeyes > "/dev/null" 2>&1
        end
    end

    _ui_ok "Limpeza do sistema concluída com sucesso!"
end
function cleansys --wraps='clean-system'; clean-system $argv; end
function clearsys --wraps='clean-system'; clean-system $argv; end
function sysclean --wraps='clean-system'; clean-system $argv; end
function syscls --wraps='clean-system'; clean-system $argv; end
function clear-system --wraps='clean-system'; clean-system $argv; end

function update-agy -d "Atualiza o Antigravity CLI (agy)"
    set -l mode "update"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-agy [opções] (alias: upagy)"
                echo ""
                echo "Atualiza o binário do Antigravity CLI (agy update)."
                echo ""
                echo "Opções:"
                echo "  -s, --status    Exibe a versão atual e o caminho do binário"
                echo "  -n, --dry-run   Simula o comando sem executar a atualização"
                echo "  -h, --help      Exibe esta ajuda"
                return 0
            case '-s' '--status'
                set mode "status"
            case '-n' '--dry-run'
                set mode "dry-run"
        end
    end

    set -l agy_bin (command -s agy 2>/dev/null)
    if test -z "$agy_bin"
        for cand in "/usr/local/bin/agy" "$HOME/.gemini/antigravity-cli/bin/agy" "$HOME/.local/bin/agy"
            if test -f "$cand"; and test -x "$cand"
                set agy_bin "$cand"
                break
            end
        end
    end
    if test -z "$agy_bin"
        _ui_err "Antigravity CLI (agy) não encontrado no sistema."
        return 127
    end

    set -l os_name (uname -s 2>/dev/null)
    set -l need_root 0
    if not string match -rq '^(MINGW|MSYS|CYGWIN|.*_NT)' -- "$os_name"
        set -l agy_dir (dirname "$agy_bin")
        if test (id -u 2>/dev/null) -ne 0
            if not test -w "$agy_bin"; or not test -w "$agy_dir"
                set need_root 1
            end
        end
    end

    if test "$mode" = "status"
        set -l ver ""
        if test "$os_name" = "FreeBSD"
            set ver (env GODEBUG=netdns=go "$agy_bin" --version 2>/dev/null | head -n 1)
        else
            set ver ("$agy_bin" --version 2>/dev/null | head -n 1)
        end
        if test -z "$ver"
            set ver "versão desconhecida"
        end
        _ui_ok "Antigravity CLI (agy): $ver ($agy_bin)"
        return 0
    else if test "$mode" = "dry-run"
        if test $need_root -eq 1
            _ui_sub "[DRY-RUN] doas/sudo $agy_bin update"
        else
            _ui_sub "[DRY-RUN] $agy_bin update"
        end
        return 0
    end

    _ui_step "Atualizando Antigravity CLI ($agy_bin)..."
    if test "$os_name" = "FreeBSD"
        if test $need_root -eq 1
            if type -q doas
                doas env GODEBUG=netdns=go "$agy_bin" update
            else
                sudo env GODEBUG=netdns=go "$agy_bin" update
            end
        else
            env GODEBUG=netdns=go "$agy_bin" update
        end
    else if test $need_root -eq 1
        if type -q doas
            doas "$agy_bin" update
        else
            sudo "$agy_bin" update
        end
    else
        "$agy_bin" update
    end
    set -l ret $status
    if test $ret -ne 0
        _ui_err "Falha ao atualizar Antigravity CLI (código $ret)."
        return $ret
    end
    _ui_ok "Antigravity CLI (agy) atualizado com sucesso!"
end
function upagy --wraps='update-agy'; update-agy $argv; end

if set -q MSYSTEM
    function update-wsl -d "Atualiza o WSL (wsl.exe --update)"
        set -l mode "update"
        for arg in $argv
            switch $arg
                case '-h' '--help'
                    echo "Uso: update-wsl [opções] (alias: upwsl)"
                    echo ""
                    echo "Atualiza o kernel e runtime do Windows Subsystem for Linux (wsl --update)."
                    echo ""
                    echo "Opções:"
                    echo "  -s, --status    Exibe a versão do WSL e as distros instaladas"
                    echo "  -n, --dry-run   Simula o comando sem executar a atualização"
                    echo "  -h, --help      Exibe esta ajuda"
                    return 0
                case '-s' '--status'
                    set mode "status"
                case '-n' '--dry-run'
                    set mode "dry-run"
            end
        end

        set -l wsl_bin (command -s wsl.exe 2>/dev/null)
        if test -z "$wsl_bin"
            _ui_err "WSL (wsl.exe) não encontrado no sistema."
            return 127
        end

        if test "$mode" = "status"
            _ui_step "Status do WSL ($wsl_bin)..."
            "$wsl_bin" --version 2>/dev/null; or true
            "$wsl_bin" -l -v 2>/dev/null; or true
            return 0
        else if test "$mode" = "dry-run"
            _ui_sub "[DRY-RUN] $wsl_bin --update"
            return 0
        end

        _ui_step "Atualizando WSL ($wsl_bin --update)..."
        set -l wsl_out ("$wsl_bin" --update 2>&1 | tr -d '\000' | string collect)
        set -l ret $pipestatus[1]
        if test -n "$wsl_out"
            printf '%s\n' "$wsl_out"
        end
        if test $ret -eq 0
            _ui_ok "WSL atualizado com sucesso!"
            return 0
        end
        if string match -rq 'HTTP_E_STATUS_FORBIDDEN|\(403\)|Forbidden' -- "$wsl_out"
            _ui_warn "Rate limit anônimo da API do GitHub (60 req/h por IP) atingido pelo wsl.exe (HTTP 403)."
            set -l wg_bin (command -s winget.exe 2>/dev/null; or command -s winget 2>/dev/null)
            if test -n "$wg_bin"
                _ui_sub "Acionando fallback via Winget (Microsoft.WSL)..."
                "$wg_bin" upgrade --id Microsoft.WSL -e --accept-source-agreements --accept-package-agreements
                set -l wg_ret $status
                if test $wg_ret -eq 0; or test $wg_ret -eq 43
                    _ui_ok "WSL verificado/atualizado via Winget!"
                else
                    _ui_warn "Fallback via Winget não concluiu atualização (código $wg_ret). Tente mais tarde ou pela Microsoft Store."
                end
            else
                _ui_info "Tente novamente mais tarde ou atualize via Microsoft Store / winget upgrade Microsoft.WSL."
            end
            return 0
        else if string match -rq 'INTERNET_NAME_NOT_RESOLVED|TIMEOUT|CANNOT_CONNECT|HTTP_E_STATUS_SERVICE_UNAVAIL' -- "$wsl_out"
            _ui_warn "Não foi possível contatar o servidor de atualizações do WSL (sem rede ou indisponível)."
            return $ret
        end
        _ui_err "Falha ao atualizar WSL (código $ret)."
        return $ret
    end
    function upwsl --wraps='update-wsl'; update-wsl $argv; end
end

function _ut_needs_root --argument-names dir
    set -l os_name (uname -s 2>/dev/null | string lower)
    if test "$os_name" != "windows"; and test (id -u 2>/dev/null; or echo 1000) -ne 0
        if test -n "$dir"; and not test -w "$dir"
            return 0
        end
    end
    return 1
end

function update-npm -d "Atualiza pacotes globais via npm"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-npm [opções] (alias: upnpm)"
                return 0
            case '-s' '--status'
                type -q npm; or begin; _ui_err "npm não encontrado."; return 127; end
                _ui_ok "npm "(command npm --version 2>/dev/null; or echo "?")" (prefixo: "(command npm prefix -g 2>/dev/null; or echo "?")")"
                command npm outdated -g 2>/dev/null; or true
                return 0
            case '-n' '--dry-run'
                type -q npm; or begin; _ui_err "npm não encontrado."; return 127; end
                set -l prefix (command npm prefix -g 2>/dev/null)
                if _ut_needs_root "$prefix"
                    _ui_sub "[DRY-RUN] doas/sudo npm update -g"
                else
                    _ui_sub "[DRY-RUN] npm update -g"
                end
                return 0
        end
    end
    type -q npm; or begin; _ui_err "npm não encontrado no sistema."; return 127; end
    set -l prefix (command npm prefix -g 2>/dev/null)
    _ui_step "Atualizando pacotes globais via npm ($prefix)..."
    if _ut_needs_root "$prefix"
        _as_root npm update -g
    else
        command npm update -g
    end
    and _ui_ok "Pacotes globais do npm atualizados!"
end
function upnpm --wraps='update-npm'; update-npm $argv; end

function _ut_is_real_pnpm
    set -l pnpm_bin (command -s pnpm 2>/dev/null)
    test -n "$pnpm_bin"; or return 1
    if test -L "$pnpm_bin"
        set -l lnk (command readlink "$pnpm_bin" 2>/dev/null)
        string match -q "*corepack*" -- "$lnk"; and return 1
    end
    if type -q realpath
        set -l real_p (command realpath "$pnpm_bin" 2>/dev/null)
        string match -q "*corepack*" -- "$real_p"; and return 1
    end
    return 0
end

function update-pnpm -d "Atualiza pacotes globais via pnpm"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-pnpm [opções] (alias: uppnpm)"; return 0
            case '-s' '--status'
                _ut_is_real_pnpm; or begin; _ui_warn "pnpm é apenas um shim do Corepack (não instalado); pulando."; return 0; end
                _ui_ok "pnpm "(env COREPACK_ENABLE_DOWNLOAD_PROMPT=0 command pnpm --version 2>/dev/null; or echo "?")
                return 0
            case '-n' '--dry-run'
                _ut_is_real_pnpm; or begin; _ui_warn "pnpm é apenas um shim do Corepack (não instalado); pulando."; return 0; end
                _ui_sub "[DRY-RUN] pnpm update -g"; return 0
        end
    end
    type -q pnpm; or begin; _ui_err "pnpm não encontrado."; return 127; end
    _ut_is_real_pnpm; or begin; _ui_warn "pnpm é apenas um shim do Corepack (não instalado); pulando."; return 0; end
    _ui_step "Atualizando pacotes globais via pnpm..."
    env COREPACK_ENABLE_DOWNLOAD_PROMPT=0 command pnpm update -g; and _ui_ok "Pacotes globais do pnpm atualizados!"
end
function uppnpm --wraps='update-pnpm'; update-pnpm $argv; end

function update-bun -d "Atualiza pacotes globais via Bun"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-bun [opções] (alias: upbun)"; return 0
            case '-s' '--status'
                type -q bun; or return 127
                _ui_ok "bun "(command bun --version 2>/dev/null; or echo "?")
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] bun update -g"; return 0
        end
    end
    type -q bun; or begin; _ui_err "bun não encontrado."; return 127; end
    _ui_step "Atualizando pacotes globais via Bun..."
    command bun update -g; and _ui_ok "Pacotes globais do Bun atualizados!"
end
function upbun --wraps='update-bun'; update-bun $argv; end

function update-deno -d "Atualiza o runtime Deno"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-deno [opções] (alias: updeno)"; return 0
            case '-s' '--status'
                type -q deno; or return 127
                _ui_ok (command deno --version 2>/dev/null | head -n 1)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] deno upgrade"; return 0
        end
    end
    type -q deno; or begin; _ui_err "deno não encontrado."; return 127; end
    _ui_step "Atualizando runtime Deno..."
    command deno upgrade; and _ui_ok "Deno atualizado!"
end
function updeno --wraps='update-deno'; update-deno $argv; end

function update-uv -d "Atualiza ferramentas Python via uv"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-uv [opções] (alias: upuv)"; return 0
            case '-s' '--status'
                type -q uv; or return 127
                _ui_ok (command uv --version 2>/dev/null)
                command uv tool list 2>/dev/null; or true
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] uv tool upgrade --all"; return 0
        end
    end
    type -q uv; or begin; _ui_err "uv não encontrado."; return 127; end
    _ui_step "Atualizando ferramentas Python via uv..."
    command uv tool upgrade --all; and _ui_ok "Ferramentas uv atualizadas!"
end
function upuv --wraps='update-uv'; update-uv $argv; end

function update-pipx -d "Atualiza aplicativos Python via pipx"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-pipx [opções] (alias: uppipx)"; return 0
            case '-s' '--status'
                type -q pipx; or return 127
                _ui_ok "pipx "(command pipx --version 2>/dev/null; or echo "?")
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] pipx upgrade-all"; return 0
        end
    end
    type -q pipx; or begin; _ui_err "pipx não encontrado."; return 127; end
    _ui_step "Atualizando aplicativos via pipx..."
    command pipx upgrade-all; and _ui_ok "Aplicativos pipx atualizados!"
end
function uppipx --wraps='update-pipx'; update-pipx $argv; end

function update-rustup -d "Atualiza toolchains Rust via rustup"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-rustup [opções] (aliases: uprust, uprustup)"; return 0
            case '-s' '--status'
                type -q rustup; or return 127
                _ui_ok (command rustup --version 2>/dev/null | head -n 1)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] rustup update"; return 0
        end
    end
    type -q rustup; or begin; _ui_err "rustup não encontrado."; return 127; end
    _ui_step "Atualizando toolchains Rust via rustup..."
    command rustup update; and _ui_ok "Toolchains Rust atualizados!"
end
function uprust --wraps='update-rustup'; update-rustup $argv; end
function uprustup --wraps='update-rustup'; update-rustup $argv; end

function update-cargo -d "Atualiza binários Cargo via cargo-install-update"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-cargo [opções] (alias: upcargo)"; return 0
            case '-s' '--status'
                type -q cargo; or return 127
                _ui_ok (command cargo --version 2>/dev/null)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] cargo install-update -a"; return 0
        end
    end
    type -q cargo; or begin; _ui_err "cargo não encontrado."; return 127; end
    type -q cargo-install-update; or begin; _ui_warn "cargo-install-update não instalado."; return 0; end
    _ui_step "Atualizando binários Cargo..."
    command cargo install-update -a; and _ui_ok "Binários Cargo atualizados!"
end
function upcargo --wraps='update-cargo'; update-cargo $argv; end

function update-go -d "Atualiza binários Go via gup"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-go [opções] (alias: upgo)"; return 0
            case '-s' '--status'
                type -q go; or return 127
                _ui_ok (command go version 2>/dev/null)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] gup update"; return 0
        end
    end
    type -q go; or begin; _ui_err "go não encontrado."; return 127; end
    type -q gup; or begin; _ui_warn "gup não instalado."; return 0; end
    _ui_step "Atualizando binários Go via gup..."
    command gup update; and _ui_ok "Binários Go atualizados!"
end
function upgo --wraps='update-go'; update-go $argv; end

function update-zig -d "Atualiza toolchain Zig via zvm ou zigup"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-zig [opções] (alias: upzig)"; return 0
            case '-s' '--status'
                _ui_ok (command zig version 2>/dev/null; or echo "zig")
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] zvm upgrade / zigup master"; return 0
        end
    end
    if type -q zvm
        _ui_step "Atualizando Zig via zvm..."
        command zvm upgrade; and _ui_ok "Zig atualizado!"
    else if type -q zigup
        _ui_step "Atualizando Zig via zigup..."
        command zigup master; and _ui_ok "Zig atualizado!"
    else
        _ui_err "zvm ou zigup não encontrado."; return 127
    end
end
function upzig --wraps='update-zig'; update-zig $argv; end

function update-gem -d "Atualiza Ruby gems"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-gem [opções] (alias: upgem)"; return 0
            case '-s' '--status'
                type -q gem; or return 127
                _ui_ok "gem "(command gem --version 2>/dev/null; or echo "?")
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] gem update"; return 0
        end
    end
    type -q gem; or begin; _ui_err "gem não encontrado."; return 127; end
    set -l gemdir (command gem env gemdir 2>/dev/null)
    _ui_step "Atualizando Ruby gems..."
    if _ut_needs_root "$gemdir"
        _as_root gem update
    else
        command gem update
    end
    and _ui_ok "Ruby gems atualizadas!"
end
function upgem --wraps='update-gem'; update-gem $argv; end

function update-composer -d "Atualiza pacotes globais do Composer"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-composer [opções] (alias: upcomposer)"; return 0
            case '-s' '--status'
                type -q composer; or return 127
                _ui_ok (command composer --version 2>/dev/null | head -n 1)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] composer global update"; return 0
        end
    end
    type -q composer; or begin; _ui_err "composer não encontrado."; return 127; end
    _ui_step "Atualizando pacotes globais via Composer..."
    command composer global update; and _ui_ok "Composer atualizado!"
end
function upcomposer --wraps='update-composer'; update-composer $argv; end

function update-mise -d "Atualiza ferramentas via mise"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-mise [opções] (alias: upmise)"; return 0
            case '-s' '--status'
                type -q mise; or return 127
                _ui_ok (command mise --version 2>/dev/null)
                return 0
            case '-n' '--dry-run'
                _ui_sub "[DRY-RUN] mise upgrade"; return 0
        end
    end
    type -q mise; or begin; _ui_err "mise não encontrado."; return 127; end
    _ui_step "Atualizando ferramentas via mise..."
    command mise upgrade; and _ui_ok "Ferramentas mise atualizadas!"
end
function upmise --wraps='update-mise'; update-mise $argv; end

function update-tools -d "Orquestrador oportunista de ferramentas globais e CLIs"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-tools [opções] (alias: uptls)"
                echo ""
                echo "Atualiza oportunisticamente ferramentas globais instaladas (npm, pnpm, bun, deno, uv, pipx, rustup, cargo, go, zig, gem, composer, mise, agy, wsl)."
                return 0
        end
    end
    _ui_step "Atualizando ferramentas globais de linguagem e CLIs..."
    set -l count 0
    set -l fails 0
    if type -q npm; set count (math $count + 1); update-npm $argv; or set fails (math $fails + 1); end
    if _ut_is_real_pnpm; set count (math $count + 1); update-pnpm $argv; or set fails (math $fails + 1); end
    if type -q bun; set count (math $count + 1); update-bun $argv; or set fails (math $fails + 1); end
    if type -q deno; set count (math $count + 1); update-deno $argv; or set fails (math $fails + 1); end
    if type -q uv; set count (math $count + 1); update-uv $argv; or set fails (math $fails + 1); end
    if type -q pipx; set count (math $count + 1); update-pipx $argv; or set fails (math $fails + 1); end
    if type -q rustup; set count (math $count + 1); update-rustup $argv; or set fails (math $fails + 1); end
    if type -q cargo; and type -q cargo-install-update; set count (math $count + 1); update-cargo $argv; or set fails (math $fails + 1); end
    if type -q go; and type -q gup; set count (math $count + 1); update-go $argv; or set fails (math $fails + 1); end
    if type -q zvm; or type -q zigup; set count (math $count + 1); update-zig $argv; or set fails (math $fails + 1); end
    if type -q gem; set count (math $count + 1); update-gem $argv; or set fails (math $fails + 1); end
    if type -q composer; set count (math $count + 1); update-composer $argv; or set fails (math $fails + 1); end
    if type -q mise; set count (math $count + 1); update-mise $argv; or set fails (math $fails + 1); end
    if type -q agy; or test -x "/usr/local/bin/agy"; or test -x "$HOME/.gemini/antigravity-cli/bin/agy"; or test -x "$HOME/.local/bin/agy"
        set count (math $count + 1); update-agy $argv; or set fails (math $fails + 1)
    end
    if functions -q update-wsl; and type -q wsl.exe
        set count (math $count + 1); update-wsl $argv; or set fails (math $fails + 1)
    end
    if test $count -eq 0
        _ui_info "Nenhuma ferramenta global elegível detectada."
    else if test $fails -gt 0
        _ui_warn "update-tools concluído com $fails falha(s) em $count ferramenta(s)."
        return 1
    else
        _ui_ok "Ferramentas globais ($count) processadas com sucesso!"
    end
end
function uptls --wraps='update-tools'; update-tools $argv; end

function _packages_posix_dispatch
    set -l entry_func $argv[1]
    set -l forward_args $argv[2..-1]
    set -l repo ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/library/system/packages.sh"
            set repo "$cand"
            break
        end
    end
    if test -z "$repo"
        _ui_err "Módulo library/system/packages.sh não encontrado."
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
        . "${_repo}/library/system/packages.sh"
        "${_fn}" "$@"
    ' _ "$repo" "$entry_func" $forward_args
end

function update-aur -d "Atualiza pacotes do AUR via paru ou yay"; _packages_posix_dispatch update-aur $argv; end
function update-brew -d "Atualiza pacotes e fórmulas via Homebrew"; _packages_posix_dispatch update-brew $argv; end
function update-flatpak -d "Atualiza aplicativos e runtimes Flatpak"; _packages_posix_dispatch update-flatpak $argv; end
function update-snap -d "Atualiza pacotes Snap"; _packages_posix_dispatch update-snap $argv; end
function update-mas -d "Atualiza aplicativos da Mac App Store via mas"; _packages_posix_dispatch update-mas $argv; end
function upaur --wraps='update-aur'; update-aur $argv; end
function upbrew --wraps='update-brew'; update-brew $argv; end
function upflat --wraps='update-flatpak'; update-flatpak $argv; end
function upsnap --wraps='update-snap'; update-snap $argv; end
function upmas --wraps='update-mas'; update-mas $argv; end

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

function update-system -d "Atualiza pacotes do sistema operacional nativo"; _packages_posix_dispatch update-system $argv; end
function upsys --wraps='update-system'; update-system $argv; end
function update-wifi -d "Sincroniza credenciais Wi-Fi configuradas com o SO"; _system_posix_dispatch update-wifi $argv; end
function upwf --wraps='update-wifi'; update-wifi $argv; end
function update-network -d "Valida conectividade e sincroniza credenciais de rede"; _system_posix_dispatch update-network $argv; end
function upnet --wraps='update-network'; update-network $argv; end

function update-packages -d "Atualiza gerenciadores de pacotes extras não-sistema"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-packages [opções] (alias: uppm)"
                return 0
        end
    end
    _ui_step "Atualizando pacotes de gerenciadores extras..."
    set -l count 0
    if type -q paru; or type -q yay; set count (math $count + 1); update-aur $argv; or true; end
    if test (uname -s) != "Darwin"; and type -q brew; set count (math $count + 1); update-brew $argv; or true; end
    if type -q flatpak; set count (math $count + 1); update-flatpak $argv; or true; end
    if type -q snap; set count (math $count + 1); update-snap $argv; or true; end
    if type -q mas; set count (math $count + 1); update-mas $argv; or true; end
    if test $count -eq 0
        _ui_info "Nenhum gerenciador de pacotes extra detectado."
    else
        _ui_ok "Gerenciadores extras ($count) processados!"
    end
end
function uppm --wraps='update-packages'; update-packages $argv; end

function update-environment -d "Sincroniza repositórios residentes do Universal Environment"
    for arg in $argv
        switch $arg
            case '-h' '--help'
                echo "Uso: update-environment [opções] (alias: upenv)"
                return 0
        end
    end
    _ui_step "Sincronizando componentes do Universal Environment..."
    for cand in "$SETUP_DIR" "/usr/local/share/setup" "$HOME/.local/share/setup" "$HOME/.config/setup" "$HOME/.setup"
        if test -n "$cand"; and test -e "$cand/.git"
            update-setup $argv
            break
        end
    end
    update-shell $argv
    update-profile $argv
    update-vault $argv
    update-editors $argv
    _ui_ok "Componentes do ecossistema sincronizados!"
end
function upenv --wraps='update-environment'; update-environment $argv; end

function update-all -d "Orquestra atualização completa do sistema e ecossistema"
    _ui_banner "Atualização Global do Ecossistema e Sistema"
    update-system $argv
    update-packages $argv
    update-tools $argv
    update-environment $argv
    clean-system $argv
    _ui_banner "Atualização Global Concluída com Sucesso"
end
function upall --wraps='update-all'; update-all $argv; end
function u --wraps='update-all'; update-all $argv; end

# ----------------------------------------------------------------
# Module: Desktop Applications & Editor Aliases
# ----------------------------------------------------------------

function open-vlc -d "Abre o VLC media player"
    if type -q vlc
        vlc $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "vlc não encontrado."
        return 127
    end
end
function ov --wraps='open-vlc'; open-vlc $argv; end

function open-mpv -d "Abre o MPV media player"
    if type -q mpv
        mpv $argv
    else
        _ui_err "mpv não encontrado."
        return 127
    end
end
function om --wraps='open-mpv'; open-mpv $argv; end

function open-wireshark -d "Abre o Wireshark analisador de rede"
    if type -q wireshark
        wireshark $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "wireshark não encontrado."
        return 127
    end
end
function open-shark --wraps='open-wireshark'; open-wireshark $argv; end
function os --wraps='open-wireshark'; open-wireshark $argv; end

function open-firefox -d "Abre o navegador Mozilla Firefox"
    if type -q firefox
        firefox $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "firefox não encontrado."
        return 127
    end
end
function of --wraps='open-firefox'; open-firefox $argv; end

function open-browser -d "Abre o navegador web universal via cascata de preferência"
    set -l browser ""
    for cand in google-chrome google-chrome-stable brave-browser brave chromium chromium-browser
        if type -q $cand
            set browser $cand
            break
        end
    end
    if test -z "$browser"; and test (uname -s 2>/dev/null) = "FreeBSD"; and type -q chrome
        set browser "chrome"
    end
    if test -z "$browser"
        for cand in microsoft-edge firefox
            if type -q $cand
                set browser $cand
                break
            end
        end
    end
    if test -z "$browser"; and test (uname -s 2>/dev/null) = "Darwin"
        open -a Safari $argv
        return 0
    end
    if test -n "$browser"
        $browser $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "Nenhum navegador web suportado encontrado."
        return 127
    end
end
function open-web --wraps='open-browser'; open-browser $argv; end
function ow --wraps='open-browser'; open-browser $argv; end

function open-onlyoffice -d "Abre o OnlyOffice Desktop Editors"
    set -l bin ""
    for cand in onlyoffice-desktopeditors desktopeditors
        if type -q $cand
            set bin $cand
            break
        end
    end
    if test -n "$bin"
        $bin $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "OnlyOffice não encontrado."
        return 127
    end
end
function oo --wraps='open-onlyoffice'; open-onlyoffice $argv; end

function open-libreoffice -d "Abre a suíte LibreOffice"
    set -l bin ""
    for cand in libreoffice soffice
        if type -q $cand
            set bin $cand
            break
        end
    end
    if test -n "$bin"
        $bin $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "LibreOffice não encontrado."
        return 127
    end
end
function ol --wraps='open-libreoffice'; open-libreoffice $argv; end

function open-terminal -d "Abre novo emulador de terminal"
    set -l term ""
    for cand in konsole kgx gnome-terminal xfce4-terminal foot alacritty kitty wezterm xterm
        if type -q $cand
            set term $cand
            break
        end
    end
    if test -n "$term"
        $term $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "Nenhum emulador de terminal suportado encontrado."
        return 127
    end
end
function ot --wraps='open-terminal'; open-terminal $argv; end

function open-thunderbird -d "Abre o cliente de e-mail Mozilla Thunderbird"
    if type -q thunderbird
        thunderbird $argv >/dev/null 2>&1 &
        disown 2>/dev/null
    else
        _ui_err "thunderbird não encontrado."
        return 127
    end
end
function open-mail --wraps='open-thunderbird'; open-thunderbird $argv; end
function omail --wraps='open-thunderbird'; open-thunderbird $argv; end
function oth --wraps='open-thunderbird'; open-thunderbird $argv; end

function open-kate -d "Abre o editor Kate"
    if type -q kate; kate $argv >/dev/null 2>&1 &; disown 2>/dev/null; else; _ui_err "kate não encontrado."; return 127; end
end
function ok --wraps='open-kate'; open-kate $argv; end

function open-geany -d "Abre o editor Geany"
    if type -q geany; geany $argv >/dev/null 2>&1 &; disown 2>/dev/null; else; _ui_err "geany não encontrado."; return 127; end
end
function og --wraps='open-geany'; open-geany $argv; end

function open-code -d "Abre o Visual Studio Code"
    set -l bin ""
    for cand in vscode code
        if type -q $cand; set bin $cand; break; end
    end
    if test -n "$bin"; $bin $argv; else; _ui_err "VS Code não encontrado."; return 127; end
end
function oc --wraps='open-code'; open-code $argv; end

function open-codium -d "Abre o VSCodium"
    if type -q codium; codium $argv; else; _ui_err "codium não encontrado."; return 127; end
end
function ocm --wraps='open-codium'; open-codium $argv; end

function open-antigravity -d "Abre o Google Antigravity IDE"
    if type -q antigravity-ide; antigravity-ide $argv; else; _ui_err "antigravity-ide não encontrado."; return 127; end
end
function open-ant --wraps='open-antigravity'; open-antigravity $argv; end
function oa --wraps='open-antigravity'; open-antigravity $argv; end
function ant --wraps='antigravity-ide'; antigravity-ide $argv; end

function open-zed -d "Abre o editor Zed"
    if type -q zed; zed $argv; else; _ui_err "zed não encontrado."; return 127; end
end
function oz --wraps='open-zed'; open-zed $argv; end

# ----------------------------------------------------------------
# Module: Modern Single-Character & Rust CLI Tools
# ----------------------------------------------------------------

function r
    if type -q rg
        if isatty stdout
            command rg --smart-case $argv
        else
            command rg --smart-case --color=never $argv
        end
    else
        command grep -Ei $argv
    end
end

function g
    r $argv
end

function _shell_ls --argument-names mode
    set -l args $argv[2..-1]
    if type -q eza
        set -l opts --group-directories-first
        if isatty stdout
            set -p opts --icons=auto
        else
            set -p opts --icons=never --color=never
        end
        switch $mode
            case l
                command eza $opts $args
            case ll
                command eza -la $opts --git $args
            case la
                command eza -a $opts $args
            case lt
                command eza --tree $opts $args
            case lr
                command eza -R $opts $args
            case lar
                command eza -aR $opts $args
            case llr
                command eza -laR $opts --git $args
        end
    else if type -q exa
        set -l opts --group-directories-first
        if not isatty stdout
            set -p opts --color=never
        end
        switch $mode
            case l
                command exa $opts $args
            case ll
                command exa -la $opts --git $args
            case la
                command exa -a $opts $args
            case lt
                command exa --tree $opts $args
            case lr
                command exa -R $opts $args
            case lar
                command exa -aR $opts $args
            case llr
                command exa -laR $opts --git $args
        end
    else
        switch $mode
            case lt
                if type -q tree
                    if isatty stdout
                        command tree $args
                    else
                        command tree -n $args
                    end
                else
                    command ls -R $args
                end
            case l
                command ls $args
            case ll
                command ls -laF $args
            case la
                command ls -a $args
            case lr
                command ls -R $args
            case lar
                command ls -aR $args
            case llr
                command ls -laR $args
        end
    end
end

function l; _shell_ls l $argv; end
function ll; _shell_ls ll $argv; end
function la; _shell_ls la $argv; end
function lt; _shell_ls lt $argv; end
function lr; _shell_ls lr $argv; end
function lar; _shell_ls lar $argv; end
function llr; _shell_ls llr $argv; end

function c
    if type -q bat
        if isatty stdout
            command bat --paging=never $argv
        else
            command bat --plain --color=never --paging=never $argv
        end
    else
        command cat $argv
    end
end

function b
    if type -q bat
        if isatty stdout
            command bat $argv
        else
            command bat --plain --color=never --paging=never $argv
        end
    else if isatty stdout
        command less $argv
    else
        command cat $argv
    end
end

function f
    if type -q fd
        if isatty stdout
            command fd $argv
        else
            command fd --color=never $argv
        end
    else
        command find $argv
    end
end

function ff
    if type -q fd
        if isatty stdout
            command fd --hidden --no-ignore $argv
        else
            command fd --hidden --no-ignore --color=never $argv
        end
    else
        command find $argv
    end
end

function d
    if type -q dust
        if isatty stdout
            command dust $argv
        else
            NO_COLOR=1 command dust $argv
        end
    else
        command du -h $argv
    end
end

function p
    if type -q procs
        if isatty stdout
            command procs $argv
        else
            NO_COLOR=1 command procs --color disable $argv
        end
    else
        command ps aux $argv
    end
end

function pst
    if type -q procs
        if isatty stdout
            command procs --tree $argv
        else
            NO_COLOR=1 command procs --tree --color disable $argv
        end
    else
        command ps aux $argv
    end
end

if type -q btm
    function t --wraps='btm'; btm $argv; end
else if type -q btop
    function t --wraps='btop'; btop $argv; end
else if type -q htop
    function t --wraps='htop'; htop $argv; end
else
    function t --wraps='top'; top $argv; end
end

if not type -q delta; and type -q git-delta
    function delta --wraps='git-delta'; git-delta $argv; end
end

### ================================
### UNIVERSAL RUNTIME & AGY
### ================================
function runtime-exec -d "Executa comando no backend configurado por SHELL_RUNTIME"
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
        runtime-exec "$@"
    '
    command sh -c "$script" _ $argv
end
function rt --wraps='runtime-exec'; runtime-exec $argv; end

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

function agy-native -d "Executa agy diretamente no host"
    command agy $argv
end

function agy-compat -d "Executa agy no FreeBSD Linuxulator com tuning"
    command sh -c '. "${SHELL_REPO_DIR}/core/ui.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/core/detect.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/core/path.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/target/freebsd/compat.sh" && agy-compat "$@"' _ $argv
end
function agy-cp --wraps='agy-compat'; agy-compat $argv; end

function agy-bhyve -d "Executa agy na VM Linux Bhyve"
    command sh -c '. "${SHELL_REPO_DIR}/core/ui.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/core/elevate.sh" 2> "/dev/null" || true; . "${SHELL_REPO_DIR}/target/freebsd/bhyve.sh" && agy-bhyve "$@"' _ $argv
end
function agy-lx --wraps='agy-bhyve'; agy-bhyve $argv; end

function agy-container -d "Executa agy em container isolado"
    runtime-exec -m container -- agy $argv
end
function agy-ct --wraps='agy-container'; agy-container $argv; end

function agy -d "Despachante universal do Antigravity CLI"
    set -l host_os (command uname -s 2>/dev/null)
    set -l cur_rt "auto"
    if set -q SHELL_RUNTIME
        set cur_rt "$SHELL_RUNTIME"
    end
    if test "$host_os" != "FreeBSD"; and contains -- "$cur_rt" auto native ""
        command agy $argv
        return $status
    end
    command sh -c '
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
        agy "$@"
    ' _ $argv
end

function _is_got_worktree
    set -l d "$PWD"
    while test -n "$d"
        if test -d "$d/.got"; or test -f "$d/.got/base-commit"
            return 0
        end
        test "$d" = "/"; and return 1
        set d (dirname "$d")
    end
    return 1
end

function vcs-status; if _is_got_worktree; got status $argv; else; git status --short $argv; end; end
function vcs-diff; if _is_got_worktree; got diff $argv; else; git diff $argv; end; end
function vcs-log; if _is_got_worktree; got log -l 20 $argv; else; git log --oneline --decorate --graph -n 20 $argv; end; end
function vcs-commit; if _is_got_worktree; got commit $argv; else; git commit $argv; end; end
function vcs-pull; if _is_got_worktree; got fetch; and got update $argv; else; git pull $argv; end; end
function vcs-push; if _is_got_worktree; got send $argv; else; git push $argv; end; end
function vcs-branch; if _is_got_worktree; got branch $argv; else; git branch $argv; end; end
function vcs-switch; if _is_got_worktree; got update -b $argv; else; git switch $argv; end; end
function vcs-add; if _is_got_worktree; got add $argv; else; git add $argv; end; end
function vcs-revert; if _is_got_worktree; got revert $argv; else; git restore $argv; end; end

function gs --wraps='vcs-status'; vcs-status $argv; end
function gd --wraps='vcs-diff'; vcs-diff $argv; end
function glog --wraps='vcs-log'; vcs-log $argv; end
function gcm --wraps='vcs-commit -m'; vcs-commit -m $argv; end
function gl --wraps='vcs-pull'; vcs-pull $argv; end
function gp --wraps='vcs-push'; vcs-push $argv; end
function gsw --wraps='vcs-switch'; vcs-switch $argv; end
function gbr --wraps='vcs-branch'; vcs-branch $argv; end
function grev --wraps='vcs-revert'; vcs-revert $argv; end
function gst --wraps='git status'; git status $argv; end
function gco --wraps='git checkout'; git checkout $argv; end
function gcb --wraps='git checkout -b'; git checkout -b $argv; end
function gswc --wraps='git switch -c'; git switch -c $argv; end
function gaa --wraps='git add --all'; git add --all $argv; end

if type -q tog
    function tg --wraps='tog'; tog $argv; end
    function tgl --wraps='tog log'; tog log $argv; end
    function tgd --wraps='tog diff'; tog diff $argv; end
    function tgb --wraps='tog blame'; tog blame $argv; end
    function tgt --wraps='tog tree'; tog tree $argv; end
end

function a --wraps='agy'; agy $argv; end
function aa --wraps='agy --dangerously-skip-permissions'; agy --dangerously-skip-permissions $argv; end
function agy-continue --wraps='agy -c'; agy -c $argv; end
function agyc --wraps='agy -c'; agy -c $argv; end
function agy-return --wraps='agy -c'; agy -c $argv; end
function agyr --wraps='agy -c'; agy -c $argv; end
function agy-auto --wraps='agy --dangerously-skip-permissions'; agy --dangerously-skip-permissions $argv; end
function agy-danger --wraps='agy --dangerously-skip-permissions'; agy --dangerously-skip-permissions $argv; end
function agya --wraps='agy --dangerously-skip-permissions'; agy --dangerously-skip-permissions $argv; end
function agyd --wraps='agy --dangerously-skip-permissions'; agy --dangerously-skip-permissions $argv; end
function agy-continue-auto --wraps='agy -c --dangerously-skip-permissions'; agy -c --dangerously-skip-permissions $argv; end
function agy-continue-danger --wraps='agy -c --dangerously-skip-permissions'; agy -c --dangerously-skip-permissions $argv; end
function agy-return-auto --wraps='agy -c --dangerously-skip-permissions'; agy -c --dangerously-skip-permissions $argv; end
function agy-return-danger --wraps='agy -c --dangerously-skip-permissions'; agy -c --dangerously-skip-permissions $argv; end
function agyca --wraps='agy -c --dangerously-skip-permissions'; agy -c --dangerously-skip-permissions $argv; end
function agycd --wraps='agy -c --dangerously-skip-permissions'; agy -c --dangerously-skip-permissions $argv; end
function agyra --wraps='agy -c --dangerously-skip-permissions'; agy -c --dangerously-skip-permissions $argv; end
function agyrd --wraps='agy -c --dangerously-skip-permissions'; agy -c --dangerously-skip-permissions $argv; end

### ================================
### CLEAN ARCHIVE BUILDER
### ================================
function _archive_posix_dispatch
    set -l entry_func $argv[1]
    set -l forward_args $argv[2..-1]
    set -l repo ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/library/functions/archive.sh"
            set repo "$cand"
            break
        end
    end
    if test -z "$repo"
        _ui_err "Módulo library/functions/archive.sh não encontrado."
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
        [ -f "${_repo}/core/ui.sh" ] && . "${_repo}/core/ui.sh" 2> "/dev/null" || true
        . "${_repo}/library/functions/archive.sh"
        "${_fn}" "$@"
    ' _ "$repo" "$entry_func" $forward_args
end

function _mkar_dispatch
    _archive_posix_dispatch make-archive $argv
end

function extract-archive -d "Descompacta arquivos comprimidos com cascata automática de fallbacks"
    _archive_posix_dispatch extract-archive $argv
end

function extract -d "Descompacta arquivos comprimidos com cascata automática de fallbacks"
    _archive_posix_dispatch extract-archive $argv
end

function x -d "Descompacta arquivos comprimidos com cascata automática de fallbacks"
    _archive_posix_dispatch extract-archive $argv
end

function make-archive -d "Empacota working tree limpo ignorando .git e lixo de build"
    _mkar_dispatch $argv
end

function mkar -d "Empacota working tree limpo com menu interativo de formato"
    _mkar_dispatch $argv
end

function mkzip -d "Cria arquivo .zip limpo do diretório alvo"
    _mkar_dispatch -f zip $argv
end

function mktar -d "Cria arquivo .tar limpo do diretório alvo"
    _mkar_dispatch -f tar $argv
end

function mktgz -d "Cria arquivo .tar.gz limpo do diretório alvo"
    _mkar_dispatch -f tgz $argv
end

function mktxz -d "Cria arquivo .tar.xz limpo do diretório alvo"
    _mkar_dispatch -f txz $argv
end

function mktbz2 -d "Cria arquivo .tar.bz2 limpo do diretório alvo"
    _mkar_dispatch -f tbz2 $argv
end

function mktzst -d "Cria arquivo .tar.zst limpo do diretório alvo"
    _mkar_dispatch -f tzst $argv
end

function mktlz4 -d "Cria arquivo .tar.lz4 limpo do diretório alvo"
    _mkar_dispatch -f tlz4 $argv
end

function mktbr -d "Cria arquivo .tar.br limpo do diretório alvo"
    _mkar_dispatch -f tbr $argv
end

function mktlz -d "Cria arquivo .tar.lz limpo do diretório alvo"
    _mkar_dispatch -f tlz $argv
end

function mktlzma -d "Cria arquivo .tar.lzma limpo do diretório alvo"
    _mkar_dispatch -f tlzma $argv
end

function mktlzo -d "Cria arquivo .tar.lzo limpo do diretório alvo"
    _mkar_dispatch -f tlzo $argv
end

function mktZ -d "Cria arquivo .tar.Z limpo do diretório alvo"
    _mkar_dispatch -f tZ $argv
end

function mktz -d "Cria arquivo .tar.Z limpo do diretório alvo"
    _mkar_dispatch -f tZ $argv
end

### ================================
### NETWORK INTERFACE SWITCHER
### ================================
function _network_posix_dispatch
    set -l entry_func $argv[1]
    set -l forward_args $argv[2..-1]
    set -l repo ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/library/system/network.sh"
            set repo "$cand"
            break
        end
    end
    if test -z "$repo"
        _ui_err "Módulo library/system/network.sh não encontrado."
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
        [ -f "${_repo}/core/detect.sh" ] && . "${_repo}/core/detect.sh" 2> "/dev/null" || true
        [ -f "${_repo}/core/ui.sh" ] && . "${_repo}/core/ui.sh" 2> "/dev/null" || true
        [ -f "${_repo}/core/elevate.sh" ] && . "${_repo}/core/elevate.sh" 2> "/dev/null" || true
        [ -f "${_repo}/core/cmd-info.sh" ] && . "${_repo}/core/cmd-info.sh" 2> "/dev/null" || true
        . "${_repo}/library/system/network.sh"
        "${_fn}" "$@"
    ' _ "$repo" "$entry_func" $forward_args
end

function net-switch -d "Alterna a interface de saída ativa (universais: eth, wifi, usb, auto, status; explícitos: wlan, wifibox, <iface>)"
    _network_posix_dispatch net-switch $argv
end

function net-use --wraps='net-switch'; net-switch $argv; end
function nsw --wraps='net-switch'; net-switch $argv; end
function netsw --wraps='net-switch'; net-switch $argv; end
function nuse --wraps='net-switch'; net-switch $argv; end
function use-ue --wraps='net-switch ue'; net-switch ue $argv; end
function sw-ue --wraps='net-switch ue'; net-switch ue $argv; end
function use-usb --wraps='net-switch usb'; net-switch usb $argv; end
function sw-usb --wraps='net-switch usb'; net-switch usb $argv; end
function use-re --wraps='net-switch re'; net-switch re $argv; end
function sw-re --wraps='net-switch re'; net-switch re $argv; end
function use-eth --wraps='net-switch eth'; net-switch eth $argv; end
function sw-eth --wraps='net-switch eth'; net-switch eth $argv; end
function use-wlan --wraps='net-switch wlan'; net-switch wlan $argv; end
function sw-wlan --wraps='net-switch wlan'; net-switch wlan $argv; end
function use-wifibox --wraps='net-switch wifibox'; net-switch wifibox $argv; end
function sw-wifibox --wraps='net-switch wifibox'; net-switch wifibox $argv; end
function use-wifi --wraps='net-switch wifi'; net-switch wifi $argv; end
function sw-wifi --wraps='net-switch wifi'; net-switch wifi $argv; end
function use-auto --wraps='net-switch auto'; net-switch auto $argv; end
function sw-auto --wraps='net-switch auto'; net-switch auto $argv; end

function net-heal -d "Diagnostica e aplica auto-cura na conectividade Wi-Fi / DHCP / Wifibox"
    _network_posix_dispatch net-heal $argv
end
function nheal --wraps='net-heal'; net-heal $argv; end
function wifi-heal --wraps='net-heal'; net-heal $argv; end

### ================================
### HYPERVISOR & CONTAINERS
### ================================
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

function linux -d "Orquestrador da VM Linux Debian/Rocky/Alpine (bare-metal)"; _hypervisor_posix_dispatch linux $argv; end
function lx -d "Orquestrador da VM Linux Debian/Rocky/Alpine (bare-metal)"; _hypervisor_posix_dispatch lx $argv; end
function freebsd -d "Orquestrador da VM FreeBSD (bare-metal)"; _hypervisor_posix_dispatch freebsd $argv; end
function fb -d "Orquestrador da VM FreeBSD (bare-metal)"; _hypervisor_posix_dispatch fb $argv; end
function openbsd -d "Orquestrador da VM OpenBSD (bare-metal)"; _hypervisor_posix_dispatch openbsd $argv; end
function ob -d "Orquestrador da VM OpenBSD (bare-metal)"; _hypervisor_posix_dispatch ob $argv; end
function netbsd -d "Orquestrador da VM NetBSD (bare-metal)"; _hypervisor_posix_dispatch netbsd $argv; end
function nb -d "Orquestrador da VM NetBSD (bare-metal)"; _hypervisor_posix_dispatch nb $argv; end
function freebsd-container -d "Orquestrador de Jails FreeBSD (Bastille)"; _hypervisor_posix_dispatch freebsd-container $argv; end
function fbc -d "Orquestrador de Jails FreeBSD (Bastille)"; _hypervisor_posix_dispatch fbc $argv; end
function linux-container -d "Orquestrador de containers Linux (Linuxulator / LX-Zone / Incus)"; _hypervisor_posix_dispatch linux-container $argv; end
function lxc -d "Orquestrador de containers Linux (Linuxulator / LX-Zone / Incus)"; _hypervisor_posix_dispatch lxc $argv; end
function container -d "Despachante unificado de containers (Incus/Bastille)"; _hypervisor_posix_dispatch container $argv; end
function cntr -d "Despachante unificado de containers (Incus/Bastille)"; _hypervisor_posix_dispatch cntr $argv; end
function virt -d "Despachante unificado de VM nativa do SO do host"; _hypervisor_posix_dispatch virt $argv; end
function ix -d "Orquestrador da VM illumos/OmniOS (bare-metal)"; _hypervisor_posix_dispatch ix $argv; end
function illumos -d "Orquestrador da VM illumos/OmniOS (bare-metal)"; _hypervisor_posix_dispatch ix $argv; end
function windows-vm -d "Orquestrador da VM Windows (bare-metal)"; _hypervisor_posix_dispatch windows-vm $argv; end
function wn -d "Orquestrador da VM Windows (bare-metal)"; _hypervisor_posix_dispatch wn $argv; end
function macos-vm -d "Orquestrador da VM macOS (exclusivo macOS bare-metal)"; _hypervisor_posix_dispatch macos-vm $argv; end
function mx -d "Orquestrador da VM macOS (exclusivo macOS bare-metal)"; _hypervisor_posix_dispatch mx $argv; end
function android -d "Orquestrador multi-engine Android (waydroid/emulator/x86)"; _hypervisor_posix_dispatch android $argv; end
function ad -d "Orquestrador multi-engine Android (waydroid/emulator/x86)"; _hypervisor_posix_dispatch ad $argv; end
function vms -d "Visão geral de VMs e containers"; _hypervisor_posix_dispatch vms $argv; end
function ixc -d "Orquestrador de Zones illumos/OmniOS"; _hypervisor_posix_dispatch ixc $argv; end
function restore-point -d "Pontos de restauração multi-SO/FS (1-para-1)"; _hypervisor_posix_dispatch restore-point $argv; end
function rp -d "Atalho para restore-point"; _hypervisor_posix_dispatch restore-point $argv; end
function checkpoint -d "Atalho para restore-point"; _hypervisor_posix_dispatch restore-point $argv; end

### ================================
### PARIDADE POSIX
### ================================
function agy-export -d "Exporta sessões do Antigravity CLI com redação de segredos"
    set -l py (command -s python3 2>/dev/null)
    if test -z "$py"
        _ui_err "python3 não encontrado no PATH para executar agy-export."
        return 1
    end
    set -l script ""
    for cand in "$SHELL_REPO_DIR" "/usr/local/share/shell" "$HOME/.local/share/shell" "$HOME/.config/shell" "$HOME/.shell"
        if test -n "$cand"; and test -f "$cand/.scripts/agy-export.py"
            set script "$cand/.scripts/agy-export.py"
            break
        end
    end
    if test -z "$script"
        _ui_err "Script .scripts/agy-export.py não encontrado no runtime do Shell."
        return 1
    end
    env PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 $py -B "$script" $argv
end
function agy-exp --wraps='agy-export'; agy-export $argv; end
function agye --wraps='agy-export'; agy-export $argv; end

function clean-cache -d "Limpa caches de ferramentas e pacotes do usuário"; _hypervisor_posix_dispatch clean-cache $argv; end
function cleancache --wraps='clean-cache'; clean-cache $argv; end
function psgit -d "Executa push-git no repositório atual"; _hypervisor_posix_dispatch push-git $argv; end
function upext -d "Sincroniza extensões de editores"; _hypervisor_posix_dispatch sync-extensions $argv; end
function personal-server -d "Conecta ao servidor pessoal"; _hypervisor_posix_dispatch personal-server $argv; end
function venture-server -d "Conecta ao servidor venture"; _hypervisor_posix_dispatch venture-server $argv; end
function ec -d "Abre arquivo no Emacs Client"; emacsclient -n $argv; end
function take -d "Cria diretório e entra nele"
    mkdir -p -- $argv[1]; and cd -- $argv[1]
end

function take-dir --wraps='take'; take $argv; end
function mkcd --wraps='take'; take $argv; end
function ccache --wraps='clean-cache'; clean-cache $argv; end
function push-git --wraps='psgit'; psgit $argv; end
function sync-extensions --wraps='upext'; upext $argv; end
function update-extensions --wraps='upext'; upext $argv; end
function cd-git-root -d "Vai para a raiz do repositório Git atual"
    set -l root (command git rev-parse --show-toplevel 2>/dev/null)
    if test -n "$root"
        cd -- "$root"
    else
        _ui_err "Não está em um repositório Git."
        return 1
    end
end
function cdb --wraps='cd-git-root'; cd-git-root $argv; end
function path-front -d "Adiciona diretório ao início do PATH sem duplicar"
    test -n "$argv[1]"; and test -d "$argv[1]"; or return 0
    if not contains -- "$argv[1]" $PATH
        set -gx PATH "$argv[1]" $PATH
    end
end
function path-back -d "Adiciona diretório ao final do PATH sem duplicar"
    test -n "$argv[1]"; and test -d "$argv[1]"; or return 0
    if not contains -- "$argv[1]" $PATH
        set -gx PATH $PATH "$argv[1]"
    end
end
function path-dedup -d "Remove entradas duplicadas do PATH"
    set -l seen
    for p in $PATH
        if not contains -- "$p" $seen
            set -a seen "$p"
        end
    end
    set -gx PATH $seen
end
function hist-search -d "Busca no histórico do Fish"
    if test (count $argv) -gt 0
        history search --contains -- $argv
    else
        history
    end
end
function hist --wraps='hist-search'; hist-search $argv; end
function hg --wraps='hist-search'; hist-search $argv; end
function editor -d "Abre o editor preferido do ambiente"
    if set -q EDITOR; and test -n "$EDITOR"
        eval $EDITOR $argv
    else if command -q hx
        command hx $argv
    else if command -q nvim
        command nvim $argv
    else
        command vi $argv
    end
end
function e --wraps='editor'; editor $argv; end
function agy-kvm -d "Executa Antigravity via KVM"; _hypervisor_posix_dispatch agy-kvm $argv; end
function agy-vz -d "Executa Antigravity via VZ"; _hypervisor_posix_dispatch agy-vz $argv; end
function agy-wsl -d "Executa Antigravity via WSL"; _hypervisor_posix_dispatch agy-wsl $argv; end
function illumos-container -d "Orquestrador de Zones illumos/OmniOS"; _hypervisor_posix_dispatch illumos-container $argv; end
function pull-git -d "Executa pull-git no repositório atual"; _hypervisor_posix_dispatch pull-git $argv; end
function plgit --wraps='pull-git'; pull-git $argv; end
function update-emacs-modes -d "Atualiza modos do Emacs"; _hypervisor_posix_dispatch update-emacs-modes $argv; end
function upmodes --wraps='update-emacs-modes'; update-emacs-modes $argv; end
function userland -d "Seleciona userland (gnu/bsd/default)"; _hypervisor_posix_dispatch userland $argv; end
function gnu -d "Ativa userland GNU"; _hypervisor_posix_dispatch gnu $argv; end
function bsd -d "Ativa userland BSD"; _hypervisor_posix_dispatch bsd $argv; end
function default -d "Restaura userland padrão"; _hypervisor_posix_dispatch default $argv; end
function vault-run -d "Executa comando do Universal Vault"; _hypervisor_posix_dispatch vault-run $argv; end
function vault --wraps='vault-run'; vault-run $argv; end
function vlt --wraps='vault-run'; vault-run $argv; end
function profile-run -d "Executa comando do Universal Profile"; _hypervisor_posix_dispatch profile-run $argv; end
function profile --wraps='profile-run'; profile-run $argv; end
function prfl --wraps='profile-run'; profile-run $argv; end
function setup-run -d "Executa comando do Universal Setup"; _hypervisor_posix_dispatch setup-run $argv; end
function stp --wraps='setup-run'; setup-run $argv; end
function vcs-commit -d "Commit unificado Git/Got"; _hypervisor_posix_dispatch vcs-commit $argv; end
function vcs-pull -d "Pull unificado Git/Got"; _hypervisor_posix_dispatch vcs-pull $argv; end
function vcs-push -d "Push unificado Git/Got"; _hypervisor_posix_dispatch vcs-push $argv; end
function vcs-switch -d "Switch unificado Git/Got"; _hypervisor_posix_dispatch vcs-switch $argv; end
function vcs-branch -d "Branch unificado Git/Got"; _hypervisor_posix_dispatch vcs-branch $argv; end
function gbr --wraps='vcs-branch'; vcs-branch $argv; end
function vcs-add -d "Add unificado Git/Got"; _hypervisor_posix_dispatch vcs-add $argv; end
function vcs-revert -d "Revert unificado Git/Got"; _hypervisor_posix_dispatch vcs-revert $argv; end
function grev --wraps='vcs-revert'; vcs-revert $argv; end
function vcs-log -d "Log unificado Git/Got"; _hypervisor_posix_dispatch vcs-log $argv; end
