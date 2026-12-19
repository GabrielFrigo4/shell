# ----------------------------------------------------------------
# Module: Desktop & Editors CLI Spec
# ----------------------------------------------------------------
"""Build-time CLI completion metadata for display, session, kiosk, theme, and editors."""

from __future__ import annotations

from typing import Any

CLI_GROUPS: dict[str, Any] = {'display_and_editors': {'commands': ['window-manager',
                                      'wm',
                                      'win',
                                      'win-man',
                                      'window',
                                      'window-manager-wayland',
                                      'wwm',
                                      'way',
                                      'wayland',
                                      'window-manager-x11',
                                      'xwm',
                                      'xorg',
                                      'x11',
                                      'graphical-launcher',
                                      'gui',
                                      'graphical-launcher-wayland',
                                      'wgui',
                                      'graphical-launcher-x11',
                                      'xgui',
                                      'emacs-window-manager',
                                      'ewm',
                                      'ew',
                                      'emacs-window-manager-wayland',
                                      'wewm',
                                      'wew',
                                      'emacs-window-manager-x11',
                                      'xewm',
                                      'xew',
                                      'exwm',
                                      'exw'],
                         'subcommands': ['sway',
                                         'labwc',
                                         'river',
                                         'hyprland',
                                         'niri',
                                         'openbox',
                                         'cwm',
                                         'fvwm3',
                                         'fluxbox',
                                         'dwm'],
                         'flags': [['-g', 'Tema GTK/GNOME'],
                                   ['-k', 'Tema KDE/Qt'],
                                   ['-x', 'Tema XFCE'],
                                   ['-m', 'Tema MATE'],
                                   ['-c', 'Tema Cinnamon'],
                                   ['--help', 'Exibe ajuda'],
                                   ['-h', 'Exibe ajuda'],
                                   ['--info',
                                    'Exibe cartão de identidade do comando (nome por extenso e '
                                    'papel)'],
                                   ['-i', 'Atalho para --info']]}}

INFO_META: dict[str, Any] = {'groups': {'display_and_editors': {'title': 'Desktop, Display & Editor Helpers',
                                    'category': 'Desktop / Editors',
                                    'summary': 'Controle de sessão gráfica, monitores, clipboard e '
                                               'editores'}},
 'commands': {}}


def build_cli_spec() -> dict[str, Any]:
    """Return completion group definitions owned by this domain."""
    return CLI_GROUPS
