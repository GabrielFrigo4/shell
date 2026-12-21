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
