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
