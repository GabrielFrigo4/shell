-- ----------------------------------------------------------------
-- Completions: Universal Shell Clink/CMD Completions (Generated)
-- ----------------------------------------------------------------
if not clink or not clink.argmatcher then return end

local p_restore_point = clink.argmatcher("restore-point", "rp", "checkpoint", "be-save", "zfs-checkpoint")
p_restore_point:addarg("manual", "system", "agent", "save", "stage", "next", "promote", "confirm", "rename", "status", "list", "restore", "activate", "clean", "backend")
p_restore_point:addflags("--all", "-a", "--help", "-h", "--info", "-i")

local p_vm_manager = clink.argmatcher("linux", "lx", "freebsd", "fb", "openbsd", "ob", "netbsd", "nb", "illumos", "ix", "windows-vm", "wn", "macos-vm", "mx", "android", "ad", "virt")
p_vm_manager:addarg("create", "init", "bootstrap", "destroy", "start", "stop", "restart", "status", "ps", "list", "console", "ip", "snapshot", "push", "pull", "cp", "forward", "ports", "clone", "resize", "gui", "vnc", "prune", "clean", "ssh")
p_vm_manager:addflags("-n", "--pwd", "-C", "--login", "--start", "--stop", "--restart", "--status", "--list", "--console", "--name", "--ram", "--cpus", "--disk", "--root", "-u", "--user", "--ip", "--gui", "-g", "--cli", "--engine", "--version", "--fs", "--no-verify", "--shell", "--no-shell", "--setup" .. clink.argmatcher():addarg("base", "shells", "server", "desktop", "dev", "dev-host", "icpc", "contest", "ai", "security", "workspace", "virtualization", "host"), "--no-setup", "--profile", "--no-profile", "--editors", "--no-editors", "--vault", "--no-vault", "--none", "--vanilla", "--with", "--share", "--share-ro", "--no-share", "--keep-image", "--force", "--dry-run", "--all", "--help", "-h", "--distro" .. clink.argmatcher():addarg("debian", "rocky", "alpine"), "--info", "-i")

local p_vms_overview = clink.argmatcher("vms")
p_vms_overview:addarg("ps", "--list")
p_vms_overview:addflags("--help", "-h", "--info", "-i")

local p_container_manager = clink.argmatcher("freebsd-container", "fbc", "linux-container", "lxc", "illumos-container", "ixc", "container", "cntr")
p_container_manager:addarg("create", "init", "bootstrap", "destroy", "start", "stop", "restart", "status", "ps", "list", "console", "shell", "exec", "ip", "ssh")
p_container_manager:addflags("-n", "--name", "--pwd", "-C", "--root", "-u", "--user", "--start", "--stop", "--restart", "--status", "--list", "--console", "--shell", "--no-shell", "--setup" .. clink.argmatcher():addarg("base", "shells", "server", "desktop", "dev", "dev-host", "icpc", "contest", "ai", "security", "workspace", "virtualization", "host"), "--no-setup", "--profile", "--no-profile", "--editors", "--no-editors", "--vault", "--no-vault", "--none", "--vanilla", "--with", "--share", "--share-ro", "--no-share", "--force", "--help", "-h", "--distro" .. clink.argmatcher():addarg("debian", "rocky", "devuan", "alpine"), "--info", "-i")

local p_archive_maker = clink.argmatcher("make-archive", "mkar", "mkzip", "mktar", "mktgz", "mktxz", "mktbz2", "mktzst", "mktlz4", "mktbr", "mktlz", "mktlzma", "mktlzo", "mktZ", "mktz")
p_archive_maker:addflags("-f" .. clink.argmatcher():addarg("zip", "tar", "tgz", "txz", "tbz2", "tzst", "tlz4", "tbr", "tlz", "tlzma", "tlzo", "tZ"), "--format" .. clink.argmatcher():addarg("zip", "tar", "tgz", "txz", "tbz2", "tzst", "tlz4", "tbr", "tlz", "tlzma", "tlzo", "tZ"), "-o", "--output", "-p" .. clink.argmatcher():addarg("default", "lean", "code"), "--profile" .. clink.argmatcher():addarg("default", "lean", "code"), "-P", "--include-private", "--ip", "-S", "--max-size", "-B", "--max-total", "--fit", "-x", "--exclude", "-I", "--include", "--only", "-a", "--all", "-n", "--dry-run", "-q", "--quiet", "--info", "-i", "-h", "--help")

local p_extract_archive = clink.argmatcher("extract-archive", "extract", "x")
p_extract_archive:addflags("-C", "--directory", "-q", "--quiet", "--info", "-i", "-h", "--help")

local p_userland = clink.argmatcher("userland")
p_userland:addarg("gnu", "bsd", "default", "status")
p_userland:addflags("--help", "-h", "--info", "-i")

local p_runtime = clink.argmatcher("runtime")
p_runtime:addarg("auto", "native", "compat", "container", "vm", "status", "exec")
p_runtime:addflags("--help", "-h", "--info", "-i")

local p_runtime_exec = clink.argmatcher("runtime-exec", "rt")
p_runtime_exec:addflags("-m", "--mode", "--help", "-h", "--info", "-i")

local p_setup_ecosystem = clink.argmatcher("setup", "update-setup", "upstp", "upsetup", "Invoke-Setup", "Update-Setup")
p_setup_ecosystem:addarg("base", "server", "dev-host", "desktop", "virtualization")
p_setup_ecosystem:addflags("--dry-run", "--help", "-h", "--info", "-i")

local p_vault_ecosystem = clink.argmatcher("vault", "vlt", "update-vault", "upvt", "Update-Vault", "vault-status", "vault-lock", "vault-unlock", "vault-perms", "vault-keys", "vault-ssh-config", "vault-audit", "vault-backup")
p_vault_ecosystem:addarg("status", "lock", "unlock", "perms", "keys", "ssh-config", "audit", "backup")
p_vault_ecosystem:addflags("--force", "-f", "--help", "-h", "--info", "-i")

local p_profile_ecosystem = clink.argmatcher("update-profile", "uprc", "upprofile", "sync-profile", "Update-Profile", "sync-extensions", "upext", "update-extensions", "Sync-Extensions")
p_profile_ecosystem:addarg("sync", "export", "import")
p_profile_ecosystem:addflags("--dry-run", "--headless", "--help", "-h", "--info", "-i")

local p_system_updates = clink.argmatcher("update-all", "upall", "u", "Update-All", "update-system", "upsys", "Update-System", "update-packages", "uppm", "Update-Packages", "update-tools", "uptls", "Update-Tools", "update-environment", "upenv", "Update-Environment", "update-npm", "upnpm", "Update-Npm", "update-pnpm", "uppnpm", "update-bun", "upbun", "update-deno", "updeno", "update-uv", "upuv", "update-pipx", "uppipx", "update-rustup", "uprust", "uprustup", "update-cargo", "upcargo", "update-go", "upgo", "update-zig", "upzig", "update-gem", "upgem", "update-composer", "upcomposer", "update-mise", "upmise", "update-windows", "upwin", "Update-Windows", "clean-system", "cleansys", "clearsys", "sysclean", "syscls", "clear-system", "update-shell", "upsh", "Update-Shell", "reinstall-shell", "resh", "bench-shell", "bsh", "shell-bench", "update-editors", "uped", "Update-Editors", "update-emacs-modes", "upmodes", "Update-EmacsModes", "update-agy", "upagy", "Update-Agy", "update-pkg", "uppkg", "update-apt", "upapt", "update-dnf", "updnf", "update-pacman", "upman", "update-aur", "upyay", "upparu", "update-yay", "update-paru", "upaur", "update-flatpak", "upflat", "update-snap", "upsnap", "update-brew", "upbrew", "update-ports", "upp", "upport", "upprts", "update-wifi", "upwf", "update-network", "upnet", "update-linux", "uplx", "updeb")
p_system_updates:addflags("--dry-run", "--force", "--yes", "-y", "--help", "-h", "--info", "-i")

local p_agy_export = clink.argmatcher("agy-export", "agy-exp", "agye")
p_agy_export:addflags("--id", "-l", "--list", "-a", "--include-empty", "--full", "--with-artifacts", "--all", "--bundle", "--raw", "--stdout", "-o", "--out", "--clip", "--no-redact", "--help", "-h")

local p_agy_cli = clink.argmatcher("agy", "agy-native", "agy-compat", "agy-cp", "agy-bhyve", "agy-lx", "agy-container", "agy-ct", "agy-kvm", "agy-vz", "agy-wsl", "agy-continue", "agyc", "agy-auto", "agy-danger", "agya", "agyd", "agy-continue-auto", "agyca", "agycd")
p_agy_cli:addarg("update")
p_agy_cli:addflags("-c", "--dangerously-skip-permissions", "--help", "-h", "--info", "-i")

local p_firewall_and_net = clink.argmatcher("net-switch", "net-use", "nsw", "netsw", "net-heal", "pf-status", "pf-open", "pf-close", "pf-log", "pf-unban")
p_firewall_and_net:addarg("wifi", "eth", "status", "auto")
p_firewall_and_net:addflags("--help", "-h", "--info", "-i")

local p_display_and_editors = clink.argmatcher("window-manager", "wm", "win", "win-man", "window", "window-manager-wayland", "wwm", "way", "wayland", "window-manager-x11", "xwm", "xorg", "x11", "graphical-launcher", "gui", "graphical-launcher-wayland", "wgui", "graphical-launcher-x11", "xgui", "emacs-window-manager", "ewm", "ew", "emacs-window-manager-wayland", "wewm", "wew", "emacs-window-manager-x11", "xewm", "xew", "exwm", "exw")
p_display_and_editors:addarg("sway", "labwc", "river", "hyprland", "niri", "openbox", "cwm", "fvwm3", "fluxbox", "dwm")
p_display_and_editors:addflags("-g", "-k", "-x", "-m", "-c", "--help", "-h", "--info", "-i")

local p_vcs_helpers = clink.argmatcher("vcs-status", "gs", "vcs-diff", "gd", "vcs-commit", "gcm", "vcs-pull", "gl", "vcs-push", "gp", "vcs-switch", "gsw", "vcs-branch", "gbr", "vcs-add", "vcs-revert", "grev", "vcs-log", "glog", "update-git", "upgit", "plgit", "pull-git", "Update-Git", "push-git", "psgit", "Push-Git")
p_vcs_helpers:addflags("-n", "--dry-run", "--all", "--help", "-h", "--info", "-i")
