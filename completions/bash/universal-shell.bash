# ----------------------------------------------------------------
# Completions: Universal Shell Bash Completions (Generated)
# ----------------------------------------------------------------

_ushell_bash_restore_point() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  if [[ "${prev}" == "restore" || "${prev}" == "activate" ]] && command -v bectl > "/dev/null" 2>&1; then
    COMPREPLY=( $(compgen -W "$(bectl list -H 2> "/dev/null" | awk '{print $1}')" -- "${cur}") )
    return 0
  fi
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "--all -a --help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "manual system agent save stage next promote confirm rename status list restore activate clean backend --all -a --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "--all -a --help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_restore_point restore-point rp checkpoint be-save zfs-checkpoint

_ushell_bash_vm_manager() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  case "${prev}" in
    --distro)
      COMPREPLY=( $(compgen -W "debian rocky alpine" -- "${cur}") )
      return 0
      ;;
    --setup)
      COMPREPLY=( $(compgen -W "base shells server desktop dev dev-host icpc contest ai security workspace virtualization host" -- "${cur}") )
      return 0
      ;;
  esac
  case "${prev}" in
    -n|--name|destroy|rm|delete|bootstrap|start|stop|restart|status|console|ip|ssh|snapshot|snap)
      local _vms="" _d
      for _d in "${VM_ROOT:-/zroot/vm}"/* "${XDG_DATA_HOME:-${HOME}/.local/share}/vm"/*; do
        [ -d "${_d}" ] && _vms="${_vms} $(basename "${_d}")"
      done
      COMPREPLY=( $(compgen -W "${_vms}" -- "${cur}") )
      return 0
      ;;
  esac
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -n|-C|--name|--ram|--cpus|--disk|-u|--user|--ip|--engine|--version|--fs|--setup|--profile|--with|--share|--share-ro|--distro) (( _i += 2 )); continue ;;
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "-n --pwd -C --login --start --stop --restart --status --list --console --name --ram --cpus --disk --root -u --user --ip --gui -g --cli --engine --version --fs --no-verify --shell --no-shell --setup --no-setup --profile --no-profile --editors --no-editors --vault --no-vault --none --vanilla --with --share --share-ro --no-share --keep-image --force --dry-run --all --help -h --distro --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "create init bootstrap destroy start stop restart status ps list console ip snapshot push pull cp forward ports clone resize gui vnc prune clean ssh -n --pwd -C --login --start --stop --restart --status --list --console --name --ram --cpus --disk --root -u --user --ip --gui -g --cli --engine --version --fs --no-verify --shell --no-shell --setup --no-setup --profile --no-profile --editors --no-editors --vault --no-vault --none --vanilla --with --share --share-ro --no-share --keep-image --force --dry-run --all --help -h --distro --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "-n --pwd -C --login --start --stop --restart --status --list --console --name --ram --cpus --disk --root -u --user --ip --gui -g --cli --engine --version --fs --no-verify --shell --no-shell --setup --no-setup --profile --no-profile --editors --no-editors --vault --no-vault --none --vanilla --with --share --share-ro --no-share --keep-image --force --dry-run --all --help -h --distro --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_vm_manager linux lx freebsd fb openbsd ob netbsd nb illumos ix windows-vm wn macos-vm mx android ad virt

_ushell_bash_vms_overview() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "--help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "ps --list --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "--help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_vms_overview vms

_ushell_bash_container_manager() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  case "${prev}" in
    --distro)
      COMPREPLY=( $(compgen -W "debian rocky devuan alpine" -- "${cur}") )
      return 0
      ;;
    --setup)
      COMPREPLY=( $(compgen -W "base shells server desktop dev dev-host icpc contest ai security workspace virtualization host" -- "${cur}") )
      return 0
      ;;
  esac
  case "${prev}" in
    -n|--name|destroy|rm|delete|bootstrap|start|stop|restart|status|console|ip|ssh)
      local _cts="" _d
      for _d in /compat/linux-jails/* /usr/local/bastille/jails/*; do
        [ -d "${_d}" ] && _cts="${_cts} $(basename "${_d}")"
      done
      COMPREPLY=( $(compgen -W "${_cts}" -- "${cur}") )
      return 0
      ;;
  esac
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -n|--name|-C|-u|--user|--setup|--profile|--with|--share|--share-ro|--distro) (( _i += 2 )); continue ;;
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "-n --name --pwd -C --root -u --user --start --stop --restart --status --list --console --shell --no-shell --setup --no-setup --profile --no-profile --editors --no-editors --vault --no-vault --none --vanilla --with --share --share-ro --no-share --force --help -h --distro --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "create init bootstrap destroy start stop restart status ps list console shell exec ip ssh -n --name --pwd -C --root -u --user --start --stop --restart --status --list --console --shell --no-shell --setup --no-setup --profile --no-profile --editors --no-editors --vault --no-vault --none --vanilla --with --share --share-ro --no-share --force --help -h --distro --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "-n --name --pwd -C --root -u --user --start --stop --restart --status --list --console --shell --no-shell --setup --no-setup --profile --no-profile --editors --no-editors --vault --no-vault --none --vanilla --with --share --share-ro --no-share --force --help -h --distro --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_container_manager freebsd-container fbc linux-container lxc illumos-container ixc container cntr

_ushell_bash_archive_maker() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  case "${prev}" in
    -f)
      COMPREPLY=( $(compgen -W "zip tar tgz txz tbz2 tzst tlz4 tbr tlz tlzma tlzo tZ" -- "${cur}") )
      return 0
      ;;
    --format)
      COMPREPLY=( $(compgen -W "zip tar tgz txz tbz2 tzst tlz4 tbr tlz tlzma tlzo tZ" -- "${cur}") )
      return 0
      ;;
    -p)
      COMPREPLY=( $(compgen -W "default lean code" -- "${cur}") )
      return 0
      ;;
    --profile)
      COMPREPLY=( $(compgen -W "default lean code" -- "${cur}") )
      return 0
      ;;
  esac
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -f|--format|-o|--output|-p|--profile|--ip|-S|--max-size|-B|--max-total|-x|--exclude|-I|--include|--only|-n) (( _i += 2 )); continue ;;
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "-f --format -o --output -p --profile -P --include-private --ip -S --max-size -B --max-total --fit -x --exclude -I --include --only -a --all -n --dry-run -q --quiet --info -i -h --help" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "-f --format -o --output -p --profile -P --include-private --ip -S --max-size -B --max-total --fit -x --exclude -I --include --only -a --all -n --dry-run -q --quiet --info -i -h --help" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "-f --format -o --output -p --profile -P --include-private --ip -S --max-size -B --max-total --fit -x --exclude -I --include --only -a --all -n --dry-run -q --quiet --info -i -h --help" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_archive_maker make-archive mkar mkzip mktar mktgz mktxz mktbz2 mktzst mktlz4 mktbr mktlz mktlzma mktlzo mktZ mktz

_ushell_bash_extract_archive() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -C|--directory) (( _i += 2 )); continue ;;
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "-C --directory -q --quiet --info -i -h --help" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "-C --directory -q --quiet --info -i -h --help" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "-C --directory -q --quiet --info -i -h --help" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_extract_archive extract-archive extract x

_ushell_bash_userland() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "--help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "gnu bsd default status --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "--help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_userland userland

_ushell_bash_runtime() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "--help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "auto native compat container vm status exec --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "--help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_runtime runtime

_ushell_bash_runtime_exec() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -m|--mode) (( _i += 2 )); continue ;;
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "-m --mode --help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "-m --mode --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "-m --mode --help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_runtime_exec runtime-exec rt

_ushell_bash_setup_ecosystem() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "--dry-run --help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "base server dev-host desktop virtualization --dry-run --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "--dry-run --help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_setup_ecosystem setup update-setup upstp upsetup Invoke-Setup Update-Setup

_ushell_bash_vault_ecosystem() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "--force -f --help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "status lock unlock perms keys ssh-config audit backup --force -f --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "--force -f --help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_vault_ecosystem vault vlt update-vault upvt Update-Vault vault-status vault-lock vault-unlock vault-perms vault-keys vault-ssh-config vault-audit vault-backup

_ushell_bash_profile_ecosystem() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "--dry-run --headless --help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "sync export import --dry-run --headless --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "--dry-run --headless --help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_profile_ecosystem update-profile uprc upprofile sync-profile Update-Profile sync-extensions upext update-extensions Sync-Extensions

_ushell_bash_system_updates() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "--dry-run --force --yes -y --help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "--dry-run --force --yes -y --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "--dry-run --force --yes -y --help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_system_updates update-all upall u Update-All update-system upsys Update-System update-packages uppm Update-Packages update-tools uptls Update-Tools update-environment upenv Update-Environment update-npm upnpm Update-Npm update-pnpm uppnpm update-bun upbun update-deno updeno update-uv upuv update-pipx uppipx update-rustup uprust uprustup update-cargo upcargo update-go upgo update-zig upzig update-gem upgem update-composer upcomposer update-mise upmise update-windows upwin Update-Windows clean-system cleansys clearsys sysclean syscls clear-system update-shell upsh Update-Shell reinstall-shell resh bench-shell bsh shell-bench update-editors uped Update-Editors update-emacs-modes upmodes Update-EmacsModes update-agy upagy Update-Agy update-pkg uppkg update-apt upapt update-dnf updnf update-pacman upman update-aur upyay upparu update-yay update-paru upaur update-flatpak upflat update-snap upsnap update-brew upbrew update-ports upp upport upprts update-wifi upwf update-network upnet update-linux uplx updeb

_ushell_bash_agy_export() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      --id|-o|--out) (( _i += 2 )); continue ;;
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "--id -l --list -a --include-empty --full --with-artifacts --all --bundle --raw --stdout -o --out --clip --no-redact --help -h" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "--id -l --list -a --include-empty --full --with-artifacts --all --bundle --raw --stdout -o --out --clip --no-redact --help -h" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "--id -l --list -a --include-empty --full --with-artifacts --all --bundle --raw --stdout -o --out --clip --no-redact --help -h" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_agy_export agy-export agy-exp agye

_ushell_bash_agy_cli() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "-c --dangerously-skip-permissions --help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "update -c --dangerously-skip-permissions --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "-c --dangerously-skip-permissions --help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_agy_cli agy agy-native agy-compat agy-cp agy-bhyve agy-lx agy-container agy-ct agy-kvm agy-vz agy-wsl agy-continue agyc agy-auto agy-danger agya agyd agy-continue-auto agyca agycd

_ushell_bash_firewall_and_net() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "--help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "wifi eth status auto --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "--help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_firewall_and_net net-switch net-use nsw netsw net-heal pf-status pf-open pf-close pf-log pf-unban

_ushell_bash_display_and_editors() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -x|-m) (( _i += 2 )); continue ;;
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "-g -k -x -m -c --help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "sway labwc river hyprland niri openbox cwm fvwm3 fluxbox dwm -g -k -x -m -c --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "-g -k -x -m -c --help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_display_and_editors window-manager wm win win-man window window-manager-wayland wwm way wayland window-manager-x11 xwm xorg x11 graphical-launcher gui graphical-launcher-wayland wgui graphical-launcher-x11 xgui emacs-window-manager ewm ew emacs-window-manager-wayland wewm wew emacs-window-manager-x11 xewm xew exwm exw

_ushell_bash_vcs_helpers() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  local prev="${COMP_WORDS[COMP_CWORD-1]}"
  local _has_sub=0 _i=1 _w
  while (( _i < COMP_CWORD )); do
    _w="${COMP_WORDS[_i]}"
    case "${_w}" in
      -n) (( _i += 2 )); continue ;;
      -*) (( _i += 1 )); continue ;;
      *) _has_sub=1; break ;;
    esac
  done
  if [[ "${cur}" == -* ]]; then
    COMPREPLY=( $(compgen -W "-n --dry-run --all --help -h --info -i" -- "${cur}") )
  elif [[ ${_has_sub} -eq 0 ]]; then
    COMPREPLY=( $(compgen -W "-n --dry-run --all --help -h --info -i" -- "${cur}") )
  else
    COMPREPLY=( $(compgen -W "-n --dry-run --all --help -h --info -i" -- "${cur}") $(compgen -f -- "${cur}") )
  fi
}
complete -o default -F _ushell_bash_vcs_helpers vcs-status gs vcs-diff gd vcs-commit gcm vcs-pull gl vcs-push gp vcs-switch gsw vcs-branch gbr vcs-add vcs-revert grev vcs-log glog update-git upgit plgit pull-git Update-Git push-git psgit Push-Git
