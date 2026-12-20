# ----------------------------------------------------------------
# Module: Ecosystem Wrappers CLI Spec
# ----------------------------------------------------------------
"""Build-time CLI completion metadata for setup, vault, and profile wrappers."""

from __future__ import annotations

from typing import Any

CLI_GROUPS: dict[str, Any] = {'setup_ecosystem': {'commands': ['setup',
                                  'update-setup',
                                  'upstp',
                                  'upsetup',
                                  'Invoke-Setup',
                                  'Update-Setup'],
                     'subcommands': [['base', 'Pacotes essenciais e ferramentas base'],
                                     ['server', 'Perfil servidor enxuto'],
                                     ['dev-host', 'Stack completo de desenvolvimento'],
                                     ['desktop', 'Ambiente gráfico e desktop'],
                                     ['virtualization', 'Stack de virtualização e containers']],
                     'flags': [['--dry-run', 'Simula execução sem alterar sistema'],
                               ['--help', 'Exibe ajuda'],
                               ['-h', 'Exibe ajuda'],
                               ['--info',
                                'Exibe cartão de identidade do comando (nome por extenso e papel)'],
                               ['-i', 'Atalho para --info']]},
 'vault_ecosystem': {'commands': ['vault',
                                  'vlt',
                                  'update-vault',
                                  'upvt',
                                  'Update-Vault',
                                  'vault-status',
                                  'vault-lock',
                                  'vault-unlock',
                                  'vault-perms',
                                  'vault-keys',
                                  'vault-ssh-config',
                                  'vault-audit',
                                  'vault-backup'],
                     'subcommands': [['status', 'Status do git-crypt e chave mestra'],
                                     ['lock', 'Tranca o cofre com segurança'],
                                     ['unlock', 'Destranca o cofre usando vault.key'],
                                     ['perms', 'Reaplica permissões estritas 0700/0600'],
                                     ['keys', 'Carrega chaves SSH no ssh-agent'],
                                     ['ssh-config', 'Atualiza ~/.ssh/config.d/vault.conf'],
                                     ['audit', 'Executa auditoria de segurança do cofre'],
                                     ['backup', 'Gera backup criptografado do cofre']],
                     'flags': [['--force', 'Força operação sem validação extra'],
                               ['-f', 'Atalho para --force'],
                               ['--help', 'Exibe ajuda'],
                               ['-h', 'Exibe ajuda'],
                               ['--info',
                                'Exibe cartão de identidade do comando (nome por extenso e papel)'],
                               ['-i', 'Atalho para --info']]},
 'profile_ecosystem': {'commands': ['update-profile',
                                    'uprc',
                                    'upprofile',
                                    'sync-profile',
                                    'Update-Profile',
                                    'sync-extensions',
                                    'upext',
                                    'update-extensions',
                                    'Sync-Extensions'],
                       'subcommands': [['sync', 'Sincroniza dotfiles, regras e extensões'],
                                       ['export', 'Exporta lista atual de extensões'],
                                       ['import', 'Instala extensões declaradas']],
                       'flags': [['--dry-run', 'Simula sincronização'],
                                 ['--headless', 'Sincroniza apenas CLI, linters e agentes (sem GUI)'],
                                 ['--help', 'Exibe ajuda'],
                                 ['-h', 'Exibe ajuda'],
                                 ['--info',
                                  'Exibe cartão de identidade do comando (nome por extenso e '
                                  'papel)'],
                                 ['-i', 'Atalho para --info']]}}

INFO_META: dict[str, Any] = {'groups': {'setup_ecosystem': {'title': 'Universal Setup Ecosystem',
                                'category': 'Ecosystem / Setup',
                                'summary': 'Provisionamento declarativo multi-SO e atualizações do '
                                           'Setup'},
            'vault_ecosystem': {'title': 'Universal Vault Secrets Manager',
                                'category': 'Ecosystem / Security',
                                'summary': 'Cofre criptográfico (git-crypt + SSH) e sincronização'},
            'profile_ecosystem': {'title': 'Universal Profile Dotfiles Manager',
                                  'category': 'Ecosystem / Profile',
                                  'summary': 'Sincronização declarativa de dotfiles, editores e '
                                             'agentes'}},
 'commands': {}}


def build_cli_spec() -> dict[str, Any]:
    """Return completion group definitions owned by this domain."""
    return CLI_GROUPS
