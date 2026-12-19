# ----------------------------------------------------------------
# Module: Core Runtime & Userland CLI Spec
# ----------------------------------------------------------------
"""Build-time CLI completion metadata for core userland, runtime, and agy_cli."""

from __future__ import annotations

from typing import Any

CLI_GROUPS: dict[str, Any] = {'userland': {'commands': ['userland'],
              'subcommands': [['gnu', 'Prioriza ferramentas GNU no PATH'],
                              ['bsd', 'Prioriza ferramentas BSD nativas no PATH'],
                              ['default', 'Restaura precedência padrão'],
                              ['status', 'Exibe modo de userland ativo']],
              'flags': [['--help', 'Exibe ajuda'],
                        ['-h', 'Exibe ajuda'],
                        ['--info',
                         'Exibe cartão de identidade do comando (nome por extenso e papel)'],
                        ['-i', 'Atalho para --info']]},
 'runtime': {'commands': ['runtime'],
             'subcommands': [['auto', 'Seleção automática de camada de execução'],
                             ['native', 'Execução nativa no host'],
                             ['compat', 'Camada de compatibilidade (Linuxulator)'],
                             ['container', 'Execução em container nativo'],
                             ['vm', 'Execução em VM gerenciada'],
                             ['status', 'Exibe modo SHELL_RUNTIME ativo'],
                             ['exec', 'Executa comando no modo ativo']],
             'flags': [['--help', 'Exibe ajuda'],
                       ['-h', 'Exibe ajuda'],
                       ['--info',
                        'Exibe cartão de identidade do comando (nome por extenso e papel)'],
                       ['-i', 'Atalho para --info']]},
 'runtime_exec': {'commands': ['runtime-exec', 'rt'],
                  'subcommands': [],
                  'flags': [['-m', 'Força modo (native, compat, container, vm, kvm, vz, wsl)'],
                            ['--mode', 'Força modo de execução'],
                            ['--help', 'Exibe ajuda'],
                            ['-h', 'Exibe ajuda'],
                            ['--info',
                             'Exibe cartão de identidade do comando (nome por extenso e papel)'],
                            ['-i', 'Atalho para --info']]},
 'agy_cli': {'commands': ['agy',
                          'agy-native',
                          'agy-compat',
                          'agy-cp',
                          'agy-bhyve',
                          'agy-lx',
                          'agy-container',
                          'agy-ct',
                          'agy-kvm',
                          'agy-vz',
                          'agy-wsl',
                          'agy-continue',
                          'agyc',
                          'agy-auto',
                          'agy-danger',
                          'agya',
                          'agyd',
                          'agy-continue-auto',
                          'agyca',
                          'agycd'],
             'subcommands': ['update'],
             'flags': [['-c', 'Retoma última conversa'],
                       ['--dangerously-skip-permissions', 'Auto-aprova ferramentas'],
                       ['--help', 'Exibe ajuda'],
                       ['-h', 'Exibe ajuda'],
                       ['--info',
                        'Exibe cartão de identidade do comando (nome por extenso e papel)'],
                       ['-i', 'Atalho para --info']]}}

INFO_META: dict[str, Any] = {'groups': {'userland': {'title': 'Universal Shell Userland Selector',
                         'category': 'Shell / Runtime',
                         'summary': 'Alterna perfil de ferramentas (default/minimal/full)'},
            'runtime': {'title': 'Universal Shell Runtime Selector',
                        'category': 'Shell / Runtime',
                        'summary': 'Alterna engine de runtime do Universal Shell'},
            'runtime_exec': {'title': 'Universal Shell Runtime Executor',
                             'category': 'Shell / Runtime',
                             'summary': 'Executa comandos isolados sob um runtime específico'},
            'agy_cli': {'title': 'Antigravity CLI Dispatcher',
                        'category': 'AI / AGY',
                        'summary': 'Orquestrador do Antigravity CLI em host, VM ou container'}},
 'commands': {}}


def build_cli_spec() -> dict[str, Any]:
    """Return completion group definitions owned by this domain."""
    return CLI_GROUPS
