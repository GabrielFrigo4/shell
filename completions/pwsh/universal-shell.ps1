# ----------------------------------------------------------------
# Completions: Universal Shell PowerShell Completions (Generated)
# ----------------------------------------------------------------

$script:_UShellCompletionMap = @{
    'restore_point' = @(@{ Text = 'manual'; Tip = 'Cria checkpoint manual no slot manual (padrão do checkpoint)' }, @{ Text = 'system'; Tip = 'Cria checkpoint no slot de atualizações do sistema' }, @{ Text = 'agent'; Tip = 'Cria checkpoint no slot de Setup/agente IA' }, @{ Text = 'save'; Tip = 'Cria checkpoint em um slot nomeado' }, @{ Text = 'stage'; Tip = 'Cria BE nomeado e ativa temporariamente (-t) para o próximo boot' }, @{ Text = 'next'; Tip = 'Alias para stage' }, @{ Text = 'promote'; Tip = 'Promove o BE atual (N) ou <nome> para permanente (NR)' }, @{ Text = 'confirm'; Tip = 'Alias para promote' }, @{ Text = 'rename'; Tip = 'Renomeia um Boot Environment existente (<antigo> <novo>)' }, @{ Text = 'status'; Tip = 'Mostra backend detectado e lista checkpoints' }, @{ Text = 'list'; Tip = 'Lista pontos de restauração existentes (padrão do rp)' }, @{ Text = 'restore'; Tip = 'Restaura ou ativa um ponto específico' }, @{ Text = 'activate'; Tip = 'Ativa Boot Environment para o próximo reboot' }, @{ Text = 'clean'; Tip = 'Remove todos os BEs/pontos inativos exceto N e R (ou só o slot dado)' }, @{ Text = 'backend'; Tip = 'Imprime o backend nativo detectado (ou none)' }, @{ Text = '--all'; Tip = 'Limpa todos os BEs/pontos inativos exceto N e R (com clean)' }, @{ Text = '-a'; Tip = 'Atalho para --all' }, @{ Text = '--help'; Tip = 'Exibe ajuda do comando' }, @{ Text = '-h'; Tip = 'Atalho para --help' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'vm_manager' = @(@{ Text = 'create'; Tip = 'Baixa imagem oficial, cria VM e aplica perfil' }, @{ Text = 'init'; Tip = 'Alias de create' }, @{ Text = 'bootstrap'; Tip = 'Aplica perfil modular na VM existente' }, @{ Text = 'destroy'; Tip = 'Remove a VM e seu disco' }, @{ Text = 'start'; Tip = 'Inicia a VM sob demanda' }, @{ Text = 'stop'; Tip = 'Desliga a VM' }, @{ Text = 'restart'; Tip = 'Reinicia a VM' }, @{ Text = 'status'; Tip = 'Exibe status detalhado do backend nativo' }, @{ Text = 'ps'; Tip = 'Lista VMs em tabela padronizada' }, @{ Text = 'list'; Tip = 'Lista VMs em tabela padronizada' }, @{ Text = 'console'; Tip = 'Abre console serial direto da VM' }, @{ Text = 'ip'; Tip = 'Exibe o IP resolvido da VM' }, @{ Text = 'snapshot'; Tip = 'Gerencia snapshots (create|list|restore|delete)' }, @{ Text = 'push'; Tip = 'Envia arquivo/pasta do host para a VM' }, @{ Text = 'pull'; Tip = 'Baixa arquivo/pasta da VM para o host' }, @{ Text = 'cp'; Tip = 'Cópia bidirecional (marque o lado remoto com '':'')' }, @{ Text = 'forward'; Tip = 'Abre túnel SSH de porta local para a VM' }, @{ Text = 'ports'; Tip = 'Alias de forward' }, @{ Text = 'clone'; Tip = 'Clona a VM (CoW ZFS no FreeBSD)' }, @{ Text = 'resize'; Tip = 'Redimensiona --ram, --cpus ou --disk da VM' }, @{ Text = 'gui'; Tip = 'Abre viewer gráfico (VNC/SPICE/QEMU (WHPX))' }, @{ Text = 'vnc'; Tip = 'Alias de gui' }, @{ Text = 'prune'; Tip = 'Limpa cache de imagens e estados órfãos' }, @{ Text = 'clean'; Tip = 'Alias de prune' }, @{ Text = 'ssh'; Tip = 'Conecta via SSH ou executa comando remoto' }, @{ Text = '-n'; Tip = 'Seleciona instância específica por nome' }, @{ Text = '--pwd'; Tip = 'Sincroniza $PWD do host ao abrir a VM (opt-in)' }, @{ Text = '-C'; Tip = 'Atalho para --pwd' }, @{ Text = '--login'; Tip = 'Abre diretamente na $HOME da VM' }, @{ Text = '--start'; Tip = 'Inicia a VM sob demanda' }, @{ Text = '--stop'; Tip = 'Desliga a VM' }, @{ Text = '--restart'; Tip = 'Reinicia a VM' }, @{ Text = '--status'; Tip = 'Status do backend' }, @{ Text = '--list'; Tip = 'Lista VMs' }, @{ Text = '--console'; Tip = 'Abre console serial' }, @{ Text = '--name'; Tip = 'Define o nome da VM' }, @{ Text = '--ram'; Tip = 'Define memória RAM (ex.: 4G)' }, @{ Text = '--cpus'; Tip = 'Define número de vCPUs' }, @{ Text = '--disk'; Tip = 'Define tamanho do disco (ex.: 40G)' }, @{ Text = '--root'; Tip = 'Conecta como usuário root' }, @{ Text = '-u'; Tip = 'Atalho para --user' }, @{ Text = '--user'; Tip = 'Define usuário da VM' }, @{ Text = '--ip'; Tip = 'Define IP estático' }, @{ Text = '--gui'; Tip = 'Habilita saída gráfica (VNC/SPICE/janela; bloqueado no OpenBSD vmm)' }, @{ Text = '-g'; Tip = 'Atalho para --gui' }, @{ Text = '--cli'; Tip = 'Modo serial headless sem interface gráfica (padrão)' }, @{ Text = '--engine'; Tip = 'Seleciona engine Android (waydroid|emulator|x86)' }, @{ Text = '--version'; Tip = 'Define versão específica da imagem' }, @{ Text = '--fs'; Tip = 'Define filesystem da imagem (ufs ou zfs no fb)' }, @{ Text = '--no-verify'; Tip = 'Ignora verificação de checksum' }, @{ Text = '--shell'; Tip = 'Habilita Universal Shell (padrão: sim)' }, @{ Text = '--no-shell'; Tip = 'Desabilita Universal Shell' }, @{ Text = '--setup'; Tip = 'Habilita Setup e receita opcional (dev|server|icpc|contest)' }, @{ Text = '--no-setup'; Tip = 'Desabilita Universal Setup' }, @{ Text = '--profile'; Tip = 'Habilita Universal Profile (padrão: sim)' }, @{ Text = '--no-profile'; Tip = 'Desabilita Universal Profile' }, @{ Text = '--editors'; Tip = 'Instala editores (all|emacs,helix,neovim,vim; padrão: não)' }, @{ Text = '--no-editors'; Tip = 'Desabilita instalação de editores' }, @{ Text = '--agents'; Tip = 'Habilita agentes remotos opt-in (all|antigravity; padrão: não)' }, @{ Text = '--no-agents'; Tip = 'Desabilita agentes remotos' }, @{ Text = '--vault'; Tip = 'Inclui Vault privado (padrão: não)' }, @{ Text = '--no-vault'; Tip = 'Desabilita Vault privado' }, @{ Text = '--none'; Tip = 'Desabilita todas as camadas extras' }, @{ Text = '--vanilla'; Tip = 'Alias de --none' }, @{ Text = '--with'; Tip = 'Composição livre de camadas' }, @{ Text = '--share'; Tip = 'Compartilha diretório do host em RW' }, @{ Text = '--share-ro'; Tip = 'Compartilha diretório do host em RO' }, @{ Text = '--no-share'; Tip = 'Desabilita compartilhamento do host' }, @{ Text = '--keep-image'; Tip = 'Mantém imagem base em cache' }, @{ Text = '--force'; Tip = 'Força remoção sem confirmação' }, @{ Text = '--dry-run'; Tip = 'Simula sem criar VM' }, @{ Text = '--all'; Tip = 'Inclui todos os tipos de VM (com ps/list)' }, @{ Text = '--help'; Tip = 'Exibe ajuda do comando' }, @{ Text = '-h'; Tip = 'Atalho para --help' }, @{ Text = '--distro'; Tip = 'Distro Linux da VM (debian|devuan|rocky|almalinux|fedora|alpine|chimera|gentoo|void|arch|artix)' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'vms_overview' = @(@{ Text = 'ps'; Tip = 'Lista VMs e containers do host' }, @{ Text = '--list'; Tip = 'Lista VMs e containers do host' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'container_manager' = @(@{ Text = 'create'; Tip = 'Cria e provisiona container' }, @{ Text = 'init'; Tip = 'Alias de create' }, @{ Text = 'bootstrap'; Tip = 'Aplica perfil modular no container' }, @{ Text = 'destroy'; Tip = 'Remove o container' }, @{ Text = 'start'; Tip = 'Inicia o container' }, @{ Text = 'stop'; Tip = 'Para o container' }, @{ Text = 'restart'; Tip = 'Reinicia o container' }, @{ Text = 'status'; Tip = 'Exibe status nativo do container' }, @{ Text = 'ps'; Tip = 'Lista containers em tabela padronizada' }, @{ Text = 'list'; Tip = 'Lista containers em tabela padronizada' }, @{ Text = 'console'; Tip = 'Abre console interativo do container' }, @{ Text = 'shell'; Tip = 'Abre shell interativo do container' }, @{ Text = 'exec'; Tip = 'Executa comando dentro do container' }, @{ Text = 'ip'; Tip = 'Exibe o IP resolvido do container' }, @{ Text = 'ssh'; Tip = 'Conecta via SSH no container' }, @{ Text = '-n'; Tip = 'Seleciona instância específica por nome' }, @{ Text = '--name'; Tip = 'Seleciona instância específica por nome' }, @{ Text = '--pwd'; Tip = 'Sincroniza $PWD do host ao entrar (opt-in)' }, @{ Text = '-C'; Tip = 'Atalho para --pwd' }, @{ Text = '--root'; Tip = 'Entra como usuário root' }, @{ Text = '-u'; Tip = 'Define usuário do container' }, @{ Text = '--user'; Tip = 'Define usuário do container' }, @{ Text = '--start'; Tip = 'Inicia o container' }, @{ Text = '--stop'; Tip = 'Para o container' }, @{ Text = '--restart'; Tip = 'Reinicia o container' }, @{ Text = '--status'; Tip = 'Exibe status' }, @{ Text = '--list'; Tip = 'Lista containers' }, @{ Text = '--console'; Tip = 'Abre console' }, @{ Text = '--shell'; Tip = 'Habilita Universal Shell (padrão: sim)' }, @{ Text = '--no-shell'; Tip = 'Desabilita Universal Shell' }, @{ Text = '--setup'; Tip = 'Habilita Setup e receita opcional (dev|server|icpc|contest)' }, @{ Text = '--no-setup'; Tip = 'Desabilita Universal Setup' }, @{ Text = '--profile'; Tip = 'Habilita Universal Profile (padrão: sim)' }, @{ Text = '--no-profile'; Tip = 'Desabilita Universal Profile' }, @{ Text = '--editors'; Tip = 'Instala editores (all|emacs,helix,neovim,vim; padrão: não)' }, @{ Text = '--no-editors'; Tip = 'Desabilita instalação de editores' }, @{ Text = '--agents'; Tip = 'Habilita agentes remotos opt-in (all|antigravity; padrão: não)' }, @{ Text = '--no-agents'; Tip = 'Desabilita agentes remotos' }, @{ Text = '--vault'; Tip = 'Inclui Vault privado (padrão: não)' }, @{ Text = '--no-vault'; Tip = 'Desabilita Vault privado' }, @{ Text = '--none'; Tip = 'Desabilita todas as camadas extras' }, @{ Text = '--vanilla'; Tip = 'Alias de --none' }, @{ Text = '--with'; Tip = 'Composição livre de camadas' }, @{ Text = '--share'; Tip = 'Anexa diretório do host em RW' }, @{ Text = '--share-ro'; Tip = 'Anexa diretório do host em RO' }, @{ Text = '--no-share'; Tip = 'Desabilita compartilhamento do host' }, @{ Text = '--force'; Tip = 'Força remoção sem confirmação (com destroy)' }, @{ Text = '--dry-run'; Tip = 'Simula criação e exibe comando sem alterar o host' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--distro'; Tip = 'Distro Linux do container (debian|rocky|almalinux|fedora|devuan|alpine|chimera|gentoo|void|arch|artix)' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'archive_maker' = @(@{ Text = '-f'; Tip = 'Formato de saída (zip, tar, tgz, txz, tbz2, tzst, tlz4, tbr, tlz, tlzma, tlzo, tZ)' }, @{ Text = '--format'; Tip = 'Formato de saída' }, @{ Text = '-o'; Tip = 'Caminho do arquivo de saída' }, @{ Text = '--output'; Tip = 'Caminho do arquivo de saída' }, @{ Text = '-p'; Tip = 'Perfil de filtragem (default, lean, code)' }, @{ Text = '--profile'; Tip = 'Perfil de filtragem (default, lean, code)' }, @{ Text = '-P'; Tip = 'Inclui repositórios privados gitignorados (ex.: Vault)' }, @{ Text = '--include-private'; Tip = 'Inclui repositórios privados gitignorados' }, @{ Text = '--ip'; Tip = 'Atalho para --include-private' }, @{ Text = '-S'; Tip = 'Tamanho máximo por arquivo (ex.: 20M)' }, @{ Text = '--max-size'; Tip = 'Tamanho máximo por arquivo' }, @{ Text = '-B'; Tip = 'Orçamento máximo total (ex.: 50M)' }, @{ Text = '--max-total'; Tip = 'Orçamento máximo total' }, @{ Text = '--fit'; Tip = 'Recorta automaticamente excedentes para caber no orçamento' }, @{ Text = '-x'; Tip = 'Padrão extra para excluir' }, @{ Text = '--exclude'; Tip = 'Padrão extra para excluir' }, @{ Text = '-I'; Tip = 'Padrão extra para incluir' }, @{ Text = '--include'; Tip = 'Padrão extra para incluir' }, @{ Text = '--only'; Tip = 'Restringe a seleção a um subcaminho relativo (pode repetir)' }, @{ Text = '-a'; Tip = 'Inclui arquivos ignorados (sem .git)' }, @{ Text = '--all'; Tip = 'Inclui arquivos ignorados' }, @{ Text = '-n'; Tip = 'Simula listagem sem criar arquivo' }, @{ Text = '--dry-run'; Tip = 'Simula listagem sem criar arquivo' }, @{ Text = '-q'; Tip = 'Modo silencioso' }, @{ Text = '--quiet'; Tip = 'Modo silencioso' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--help'; Tip = 'Exibe ajuda' })
    'extract_archive' = @(@{ Text = '-C'; Tip = 'Diretório de destino' }, @{ Text = '--directory'; Tip = 'Diretório de destino' }, @{ Text = '-q'; Tip = 'Modo silencioso' }, @{ Text = '--quiet'; Tip = 'Modo silencioso' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--help'; Tip = 'Exibe ajuda' })
    'runtime' = @(@{ Text = 'auto'; Tip = 'Seleção automática de camada de execução' }, @{ Text = 'native'; Tip = 'Execução nativa no host' }, @{ Text = 'compat'; Tip = 'Camada de compatibilidade (Linuxulator)' }, @{ Text = 'container'; Tip = 'Execução em container nativo' }, @{ Text = 'vm'; Tip = 'Execução em VM gerenciada' }, @{ Text = 'status'; Tip = 'Exibe modo SHELL_RUNTIME ativo' }, @{ Text = 'exec'; Tip = 'Executa comando no modo ativo' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'runtime_exec' = @(@{ Text = '-m'; Tip = 'Força modo (native, compat, container, vm, kvm, vz, wsl)' }, @{ Text = '--mode'; Tip = 'Força modo de execução' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'setup_ecosystem' = @(@{ Text = 'base'; Tip = 'Pacotes essenciais e ferramentas base' }, @{ Text = 'server'; Tip = 'Perfil servidor enxuto' }, @{ Text = 'dev-host'; Tip = 'Stack completo de desenvolvimento' }, @{ Text = 'desktop'; Tip = 'Ambiente gráfico e desktop' }, @{ Text = 'virtualization'; Tip = 'Stack de virtualização e containers' }, @{ Text = '--dry-run'; Tip = 'Simula execução sem alterar sistema' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'vault_ecosystem' = @(@{ Text = 'status'; Tip = 'Status do git-crypt e chave mestra' }, @{ Text = 'lock'; Tip = 'Tranca o cofre com segurança' }, @{ Text = 'unlock'; Tip = 'Destranca o cofre usando vault.key' }, @{ Text = 'perms'; Tip = 'Reaplica permissões estritas 0700/0600' }, @{ Text = 'keys'; Tip = 'Carrega chaves SSH no ssh-agent' }, @{ Text = 'ssh-config'; Tip = 'Atualiza ~/.ssh/config.d/vault.conf' }, @{ Text = 'audit'; Tip = 'Executa auditoria de segurança do cofre' }, @{ Text = 'backup'; Tip = 'Gera backup criptografado do cofre' }, @{ Text = '--force'; Tip = 'Força operação sem validação extra' }, @{ Text = '-f'; Tip = 'Atalho para --force' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'profile_ecosystem' = @(@{ Text = 'sync'; Tip = 'Sincroniza dotfiles, regras e extensões' }, @{ Text = 'export'; Tip = 'Exporta lista atual de extensões' }, @{ Text = 'import'; Tip = 'Instala extensões declaradas' }, @{ Text = '--dry-run'; Tip = 'Simula sincronização' }, @{ Text = '--headless'; Tip = 'Sincroniza apenas CLI, linters e agentes (sem GUI)' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'system_updates' = @(@{ Text = '--dry-run'; Tip = 'Simula operação' }, @{ Text = '--force'; Tip = 'Força atualização/reinstalação' }, @{ Text = '--yes'; Tip = 'Confirma automaticamente' }, @{ Text = '-y'; Tip = 'Confirma automaticamente' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'agy_export' = @(@{ Text = '--id'; Tip = 'UUID completo ou prefixo único da sessão' }, @{ Text = '-l'; Tip = 'Lista sessões disponíveis (oculta 0B por padrão)' }, @{ Text = '--list'; Tip = 'Lista sessões disponíveis (oculta 0B por padrão)' }, @{ Text = '-a'; Tip = 'Inclui sessões 0B (sem transcript) no --list' }, @{ Text = '--include-empty'; Tip = 'Inclui sessões 0B (sem transcript) no --list' }, @{ Text = '--full'; Tip = 'Usa transcript_full.jsonl sem truncamento' }, @{ Text = '--with-artifacts'; Tip = 'Inclui artefatos *.md da sessão' }, @{ Text = '--all'; Tip = 'Inclui artefatos *.md da sessão' }, @{ Text = '--bundle'; Tip = 'Gera pacote .tar.gz enxuto (sem scratch/ nem *.pb)' }, @{ Text = '--raw'; Tip = 'Gera pacote .tar.gz enxuto (sem scratch/ nem *.pb)' }, @{ Text = '--stdout'; Tip = 'Imprime o Markdown diretamente no stdout' }, @{ Text = '-o'; Tip = 'Grava a saída no arquivo indicado' }, @{ Text = '--out'; Tip = 'Grava a saída no arquivo indicado' }, @{ Text = '--clip'; Tip = 'Copia o Markdown para o clipboard do sistema' }, @{ Text = '--no-redact'; Tip = 'Desativa redação automática de segredos' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' })
    'agy_cli' = @(@{ Text = 'update'; Tip = '' }, @{ Text = '-c'; Tip = 'Retoma última conversa' }, @{ Text = '--dangerously-skip-permissions'; Tip = 'Auto-aprova ferramentas' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'firewall_and_net' = @(@{ Text = 'wifi'; Tip = '' }, @{ Text = 'eth'; Tip = '' }, @{ Text = 'status'; Tip = '' }, @{ Text = 'auto'; Tip = '' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'display_and_editors' = @(@{ Text = 'sway'; Tip = '' }, @{ Text = 'labwc'; Tip = '' }, @{ Text = 'river'; Tip = '' }, @{ Text = 'hyprland'; Tip = '' }, @{ Text = 'niri'; Tip = '' }, @{ Text = 'openbox'; Tip = '' }, @{ Text = 'cwm'; Tip = '' }, @{ Text = 'fvwm3'; Tip = '' }, @{ Text = 'fluxbox'; Tip = '' }, @{ Text = 'dwm'; Tip = '' }, @{ Text = '-g'; Tip = 'Tema GTK/GNOME' }, @{ Text = '-k'; Tip = 'Tema KDE/Qt' }, @{ Text = '-x'; Tip = 'Tema XFCE' }, @{ Text = '-m'; Tip = 'Tema MATE' }, @{ Text = '-c'; Tip = 'Tema Cinnamon' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
    'vcs_helpers' = @(@{ Text = '-n'; Tip = 'Modo dry-run' }, @{ Text = '--dry-run'; Tip = 'Modo dry-run' }, @{ Text = '--all'; Tip = 'Aplica em todos os repositórios' }, @{ Text = '--help'; Tip = 'Exibe ajuda' }, @{ Text = '-h'; Tip = 'Exibe ajuda' }, @{ Text = '--info'; Tip = 'Exibe cartão de identidade do comando (nome por extenso e papel)' }, @{ Text = '-i'; Tip = 'Atalho para --info' })
}

$script:_UShellFlagValueMap = @{
    'vm_manager' = @{ '--distro' = @(@{ Text = 'debian'; Tip = 'Debian + systemd (padrão)' }, @{ Text = 'devuan'; Tip = 'Devuan + OpenRC' }, @{ Text = 'rocky'; Tip = 'Rocky Linux + systemd' }, @{ Text = 'almalinux'; Tip = 'AlmaLinux + systemd' }, @{ Text = 'fedora'; Tip = 'Fedora Linux + systemd' }, @{ Text = 'alpine'; Tip = 'Alpine Linux + OpenRC' }, @{ Text = 'chimera'; Tip = 'Chimera Linux + dinit' }, @{ Text = 'gentoo'; Tip = 'Gentoo Linux + OpenRC' }, @{ Text = 'void'; Tip = 'Void Linux + runit' }, @{ Text = 'arch'; Tip = 'Arch Linux + systemd' }, @{ Text = 'artix'; Tip = 'Artix Linux + OpenRC' }); '--setup' = @(@{ Text = 'base'; Tip = 'Perfil base' }, @{ Text = 'shells'; Tip = 'Apenas shells' }, @{ Text = 'server'; Tip = 'Perfil servidor' }, @{ Text = 'desktop'; Tip = 'Perfil desktop' }, @{ Text = 'dev'; Tip = 'base + dev-host' }, @{ Text = 'dev-host'; Tip = 'Stack dev-host' }, @{ Text = 'icpc'; Tip = 'Oficial SBC/ICPC' }, @{ Text = 'contest'; Tip = 'Contest poliglota' }, @{ Text = 'ai'; Tip = 'ai' }, @{ Text = 'security'; Tip = 'security' }, @{ Text = 'workspace'; Tip = 'workspace' }, @{ Text = 'virtualization'; Tip = 'virtualization' }, @{ Text = 'host'; Tip = 'host' }) }
    'container_manager' = @{ '--distro' = @(@{ Text = 'debian'; Tip = 'Debian (Incus padrão)' }, @{ Text = 'rocky'; Tip = 'Rocky Linux (Incus)' }, @{ Text = 'almalinux'; Tip = 'AlmaLinux (Incus)' }, @{ Text = 'fedora'; Tip = 'Fedora Linux (Incus)' }, @{ Text = 'devuan'; Tip = 'Devuan + OpenRC (FreeBSD/OmniOS padrão)' }, @{ Text = 'alpine'; Tip = 'Alpine Linux + OpenRC' }, @{ Text = 'chimera'; Tip = 'Chimera Linux + dinit' }, @{ Text = 'gentoo'; Tip = 'Gentoo Linux + OpenRC' }, @{ Text = 'void'; Tip = 'Void Linux + runit' }, @{ Text = 'arch'; Tip = 'Arch Linux + systemd (Incus)' }, @{ Text = 'artix'; Tip = 'Artix Linux + OpenRC (FreeBSD/OmniOS/Incus)' }); '--setup' = @(@{ Text = 'base'; Tip = 'Perfil base' }, @{ Text = 'shells'; Tip = 'Apenas shells' }, @{ Text = 'server'; Tip = 'Perfil servidor' }, @{ Text = 'desktop'; Tip = 'Perfil desktop' }, @{ Text = 'dev'; Tip = 'base + dev-host' }, @{ Text = 'dev-host'; Tip = 'Stack dev-host' }, @{ Text = 'icpc'; Tip = 'Oficial SBC/ICPC' }, @{ Text = 'contest'; Tip = 'Contest poliglota' }, @{ Text = 'ai'; Tip = 'ai' }, @{ Text = 'security'; Tip = 'security' }, @{ Text = 'workspace'; Tip = 'workspace' }, @{ Text = 'virtualization'; Tip = 'virtualization' }, @{ Text = 'host'; Tip = 'host' }) }
    'archive_maker' = @{ '-f' = @(@{ Text = 'zip'; Tip = 'zip (.zip) [padrão]' }, @{ Text = 'tar'; Tip = 'tar (.tar)' }, @{ Text = 'tgz'; Tip = 'tar.gz (.tar.gz)' }, @{ Text = 'txz'; Tip = 'tar.xz (.tar.xz)' }, @{ Text = 'tbz2'; Tip = 'tar.bz2 (.tar.bz2)' }, @{ Text = 'tzst'; Tip = 'tar.zst (.tar.zst)' }, @{ Text = 'tlz4'; Tip = 'tar.lz4 (.tar.lz4)' }, @{ Text = 'tbr'; Tip = 'tar.br (.tar.br)' }, @{ Text = 'tlz'; Tip = 'tar.lz (.tar.lz)' }, @{ Text = 'tlzma'; Tip = 'tar.lzma (.tar.lzma)' }, @{ Text = 'tlzo'; Tip = 'tar.lzo (.tar.lzo)' }, @{ Text = 'tZ'; Tip = 'tar.Z (.tar.Z)' }); '--format' = @(@{ Text = 'zip'; Tip = 'zip (.zip) [padrão]' }, @{ Text = 'tar'; Tip = 'tar (.tar)' }, @{ Text = 'tgz'; Tip = 'tar.gz (.tar.gz)' }, @{ Text = 'txz'; Tip = 'tar.xz (.tar.xz)' }, @{ Text = 'tbz2'; Tip = 'tar.bz2 (.tar.bz2)' }, @{ Text = 'tzst'; Tip = 'tar.zst (.tar.zst)' }, @{ Text = 'tlz4'; Tip = 'tar.lz4 (.tar.lz4)' }, @{ Text = 'tbr'; Tip = 'tar.br (.tar.br)' }, @{ Text = 'tlz'; Tip = 'tar.lz (.tar.lz)' }, @{ Text = 'tlzma'; Tip = 'tar.lzma (.tar.lzma)' }, @{ Text = 'tlzo'; Tip = 'tar.lzo (.tar.lzo)' }, @{ Text = 'tZ'; Tip = 'tar.Z (.tar.Z)' }); '-p' = @(@{ Text = 'default'; Tip = 'Ignora apenas .git, .gitignore e lixo de build' }, @{ Text = 'lean'; Tip = 'Remove mídia, binários pesados, logs e compactados' }, @{ Text = 'code'; Tip = 'Apenas texto e código-fonte por inspeção real' }); '--profile' = @(@{ Text = 'default'; Tip = 'Ignora apenas .git, .gitignore e lixo de build' }, @{ Text = 'lean'; Tip = 'Remove mídia, binários pesados, logs e compactados' }, @{ Text = 'code'; Tip = 'Apenas texto e código-fonte por inspeção real' }) }
}

$script:_UShellCommandGroup = @{
    'restore-point' = 'restore_point'
    'rp' = 'restore_point'
    'checkpoint' = 'restore_point'
    'linux' = 'vm_manager'
    'lx' = 'vm_manager'
    'freebsd' = 'vm_manager'
    'fb' = 'vm_manager'
    'openbsd' = 'vm_manager'
    'ob' = 'vm_manager'
    'netbsd' = 'vm_manager'
    'nb' = 'vm_manager'
    'illumos' = 'vm_manager'
    'ix' = 'vm_manager'
    'windows-vm' = 'vm_manager'
    'wn' = 'vm_manager'
    'macos-vm' = 'vm_manager'
    'mx' = 'vm_manager'
    'android' = 'vm_manager'
    'ad' = 'vm_manager'
    'virt' = 'vm_manager'
    'vms' = 'vms_overview'
    'freebsd-container' = 'container_manager'
    'fbc' = 'container_manager'
    'linux-container' = 'container_manager'
    'lxc' = 'container_manager'
    'illumos-container' = 'container_manager'
    'ixc' = 'container_manager'
    'container' = 'container_manager'
    'cntr' = 'container_manager'
    'make-archive' = 'archive_maker'
    'mkar' = 'archive_maker'
    'mkzip' = 'archive_maker'
    'mktar' = 'archive_maker'
    'mktgz' = 'archive_maker'
    'mktxz' = 'archive_maker'
    'mktbz2' = 'archive_maker'
    'mktzst' = 'archive_maker'
    'mktlz4' = 'archive_maker'
    'mktbr' = 'archive_maker'
    'mktlz' = 'archive_maker'
    'mktlzma' = 'archive_maker'
    'mktlzo' = 'archive_maker'
    'mktZ' = 'archive_maker'
    'extract-archive' = 'extract_archive'
    'extract' = 'extract_archive'
    'x' = 'extract_archive'
    'runtime' = 'runtime'
    'runtime-exec' = 'runtime_exec'
    'rt' = 'runtime_exec'
    'setup' = 'setup_ecosystem'
    'update-setup' = 'setup_ecosystem'
    'upstp' = 'setup_ecosystem'
    'upsetup' = 'setup_ecosystem'
    'Invoke-Setup' = 'setup_ecosystem'
    'vault' = 'vault_ecosystem'
    'vlt' = 'vault_ecosystem'
    'update-vault' = 'vault_ecosystem'
    'upvt' = 'vault_ecosystem'
    'vault-status' = 'vault_ecosystem'
    'vault-lock' = 'vault_ecosystem'
    'vault-unlock' = 'vault_ecosystem'
    'vault-perms' = 'vault_ecosystem'
    'vault-keys' = 'vault_ecosystem'
    'vault-ssh-config' = 'vault_ecosystem'
    'vault-audit' = 'vault_ecosystem'
    'vault-backup' = 'vault_ecosystem'
    'update-profile' = 'profile_ecosystem'
    'uprc' = 'profile_ecosystem'
    'upprofile' = 'profile_ecosystem'
    'sync-profile' = 'profile_ecosystem'
    'sync-extensions' = 'profile_ecosystem'
    'upext' = 'profile_ecosystem'
    'update-extensions' = 'profile_ecosystem'
    'update-all' = 'system_updates'
    'upall' = 'system_updates'
    'u' = 'system_updates'
    'update-system' = 'system_updates'
    'upsys' = 'system_updates'
    'update-packages' = 'system_updates'
    'uppm' = 'system_updates'
    'update-tools' = 'system_updates'
    'uptls' = 'system_updates'
    'update-environment' = 'system_updates'
    'upenv' = 'system_updates'
    'update-npm' = 'system_updates'
    'upnpm' = 'system_updates'
    'update-pnpm' = 'system_updates'
    'uppnpm' = 'system_updates'
    'update-bun' = 'system_updates'
    'upbun' = 'system_updates'
    'update-deno' = 'system_updates'
    'updeno' = 'system_updates'
    'update-uv' = 'system_updates'
    'upuv' = 'system_updates'
    'update-pipx' = 'system_updates'
    'uppipx' = 'system_updates'
    'update-rustup' = 'system_updates'
    'uprust' = 'system_updates'
    'uprustup' = 'system_updates'
    'update-cargo' = 'system_updates'
    'upcargo' = 'system_updates'
    'update-go' = 'system_updates'
    'upgo' = 'system_updates'
    'update-zig' = 'system_updates'
    'upzig' = 'system_updates'
    'update-gem' = 'system_updates'
    'upgem' = 'system_updates'
    'update-composer' = 'system_updates'
    'upcomposer' = 'system_updates'
    'update-mise' = 'system_updates'
    'upmise' = 'system_updates'
    'update-windows' = 'system_updates'
    'upwin' = 'system_updates'
    'clean-system' = 'system_updates'
    'cleansys' = 'system_updates'
    'clearsys' = 'system_updates'
    'sysclean' = 'system_updates'
    'syscls' = 'system_updates'
    'clear-system' = 'system_updates'
    'update-shell' = 'system_updates'
    'upsh' = 'system_updates'
    'reinstall-shell' = 'system_updates'
    'resh' = 'system_updates'
    'bench-shell' = 'system_updates'
    'bsh' = 'system_updates'
    'shell-bench' = 'system_updates'
    'update-editors' = 'system_updates'
    'uped' = 'system_updates'
    'update-emacs-modes' = 'system_updates'
    'upmodes' = 'system_updates'
    'Update-EmacsModes' = 'system_updates'
    'update-agy' = 'system_updates'
    'upagy' = 'system_updates'
    'update-wifi' = 'system_updates'
    'upwf' = 'system_updates'
    'update-network' = 'system_updates'
    'upnet' = 'system_updates'
    'agy-export' = 'agy_export'
    'agy-exp' = 'agy_export'
    'agye' = 'agy_export'
    'agy' = 'agy_cli'
    'agy-native' = 'agy_cli'
    'agy-compat' = 'agy_cli'
    'agy-cp' = 'agy_cli'
    'agy-bhyve' = 'agy_cli'
    'agy-lx' = 'agy_cli'
    'agy-container' = 'agy_cli'
    'agy-ct' = 'agy_cli'
    'agy-kvm' = 'agy_cli'
    'agy-vz' = 'agy_cli'
    'agy-wsl' = 'agy_cli'
    'agy-continue' = 'agy_cli'
    'agyc' = 'agy_cli'
    'agy-auto' = 'agy_cli'
    'agy-danger' = 'agy_cli'
    'agya' = 'agy_cli'
    'agyd' = 'agy_cli'
    'agy-continue-auto' = 'agy_cli'
    'agyca' = 'agy_cli'
    'agycd' = 'agy_cli'
    'net-switch' = 'firewall_and_net'
    'net-use' = 'firewall_and_net'
    'nsw' = 'firewall_and_net'
    'netsw' = 'firewall_and_net'
    'net-heal' = 'firewall_and_net'
    'win-man' = 'display_and_editors'
    'vcs-status' = 'vcs_helpers'
    'gs' = 'vcs_helpers'
    'vcs-diff' = 'vcs_helpers'
    'gd' = 'vcs_helpers'
    'vcs-commit' = 'vcs_helpers'
    'gcm' = 'vcs_helpers'
    'vcs-pull' = 'vcs_helpers'
    'gl' = 'vcs_helpers'
    'vcs-push' = 'vcs_helpers'
    'gp' = 'vcs_helpers'
    'vcs-switch' = 'vcs_helpers'
    'gsw' = 'vcs_helpers'
    'vcs-branch' = 'vcs_helpers'
    'gbr' = 'vcs_helpers'
    'vcs-add' = 'vcs_helpers'
    'vcs-revert' = 'vcs_helpers'
    'grev' = 'vcs_helpers'
    'vcs-log' = 'vcs_helpers'
    'glog' = 'vcs_helpers'
    'update-git' = 'vcs_helpers'
    'upgit' = 'vcs_helpers'
    'plgit' = 'vcs_helpers'
    'pull-git' = 'vcs_helpers'
    'push-git' = 'vcs_helpers'
    'psgit' = 'vcs_helpers'
}

$script:_UShellCompleterBlock = {
    param($wordToComplete, $commandAst, $cursorPosition)
    $cmdName = $commandAst.GetCommandName()
    $grp = $script:_UShellCommandGroup[$cmdName]
    if (-not $grp) { return }
    $elems = $commandAst.CommandElements
    $prev = if ($elems.Count -ge 2) { $elems[$elems.Count - $(if ($wordToComplete) { 2 } else { 1 })].Extent.Text } else { '' }
    $src = if ($script:_UShellFlagValueMap.ContainsKey($grp) -and $script:_UShellFlagValueMap[$grp].ContainsKey($prev)) { $script:_UShellFlagValueMap[$grp][$prev] } else { $script:_UShellCompletionMap[$grp] }
    foreach ($item in $src) {
        if ($item.Text -like "$wordToComplete*") {
            $tip = if ($item.Tip) { $item.Tip } else { $item.Text }
            [System.Management.Automation.CompletionResult]::new($item.Text, $item.Text, 'ParameterValue', $tip)
        }
    }
}
Register-ArgumentCompleter -Native -CommandName @($script:_UShellCommandGroup.Keys) -ScriptBlock $script:_UShellCompleterBlock
Register-ArgumentCompleter -CommandName @($script:_UShellCommandGroup.Keys) -ScriptBlock {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
    & $script:_UShellCompleterBlock $wordToComplete $commandAst 0
}
