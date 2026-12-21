function update-all -d "Orquestra atualização completa do sistema e ecossistema"
    _ui_banner "Atualização Global do Ecossistema e Sistema"
    update-system $argv
    update-packages $argv
    update-tools $argv
    update-environment $argv
    clean-system $argv
    _ui_banner "Atualização Global Concluída com Sucesso"
end
