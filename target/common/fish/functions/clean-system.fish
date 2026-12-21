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
