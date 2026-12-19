# ----------------------------------------------------------------
# Module: Shell Functions & VCS CLI Spec
# ----------------------------------------------------------------
"""Build-time CLI completion metadata for VCS helpers and agy-export metadata."""

from __future__ import annotations

from typing import Any

CLI_GROUPS: dict[str, Any] = {'vcs_helpers': {'commands': ['vcs-status',
                              'gs',
                              'vcs-diff',
                              'gd',
                              'vcs-commit',
                              'gcm',
                              'vcs-pull',
                              'gl',
                              'vcs-push',
                              'gp',
                              'vcs-switch',
                              'gsw',
                              'vcs-branch',
                              'gbr',
                              'vcs-add',
                              'vcs-revert',
                              'grev',
                              'vcs-log',
                              'glog',
                              'update-git',
                              'upgit',
                              'plgit',
                              'pull-git',
                              'Update-Git',
                              'push-git',
                              'psgit',
                              'Push-Git'],
                 'subcommands': [],
                 'flags': [['-n', 'Modo dry-run'],
                           ['--dry-run', 'Modo dry-run'],
                           ['--all', 'Aplica em todos os repositórios'],
                           ['--help', 'Exibe ajuda'],
                           ['-h', 'Exibe ajuda'],
                           ['--info',
                            'Exibe cartão de identidade do comando (nome por extenso e papel)'],
                           ['-i', 'Atalho para --info']]}}

INFO_META: dict[str, Any] = {'groups': {'vcs_helpers': {'title': 'Universal VCS Helpers (Git / Got)',
                            'category': 'VCS / Git & Got',
                            'summary': 'Atalhos portáteis entre Git e Game of Trees (Got)'},
            'agy_export': {'title': 'Antigravity Workspace Exporter',
                           'category': 'AI / AGY',
                           'summary': 'Exporta sessões e artefatos do Antigravity CLI'}},
 'commands': {}}


def build_cli_spec() -> dict[str, Any]:
    """Return completion group definitions owned by this domain."""
    return CLI_GROUPS
