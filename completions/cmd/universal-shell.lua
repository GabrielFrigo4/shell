-- ----------------------------------------------------------------
-- Completions: Universal Shell Clink/CMD Completions (Generated)
-- ----------------------------------------------------------------
if not clink or not clink.argmatcher then return end

local p_restore_point = clink.argmatcher("restore-point", "rp", "checkpoint")
p_restore_point:addarg("manual", "system", "agent", "save", "stage", "next", "promote", "confirm", "rename", "status", "list", "restore", "activate", "clean", "backend")
p_restore_point:addflags("--all", "-a", "--help", "-h", "--info", "-i")

local p_vm_manager = clink.argmatcher("linux", "lx", "freebsd", "fb", "openbsd", "ob", "netbsd", "nb", "illumos", "ix", "windows-vm", "wn", "macos-vm", "mx", "android", "ad", "virt")
p_vm_manager:addarg("create", "init", "bootstrap", "destroy", "start", "stop", "restart", "status", "ps", "list", "console", "ip", "snapshot", "push", "pull", "cp", "forward", "ports", "clone", "resize", "gui", "vnc", "prune", "clean", "ssh")
p_vm_manager:addflags("-n", "--pwd", "-C", "--login", "--start", "--stop", "--restart", "--status", "--list", "--console", "--name", "--ram", "--cpus", "--disk", "--root", "-u", "--user", "--ip", "--gui", "-g", "--cli", "--engine", "--version", "--fs", "--no-verify", "--shell", "--no-shell", "--setup" .. clink.argmatcher():addarg("base", "shells", "server", "desktop", "dev", "dev-host", "icpc", "contest", "ai", "security", "workspace", "virtualization", "host"), "--no-setup", "--profile", "--no-profile", "--editors", "--no-editors", "--agents", "--no-agents", "--vault", "--no-vault", "--none", "--vanilla", "--with", "--share", "--share-ro", "--no-share", "--keep-image", "--force", "--dry-run", "--all", "--help", "-h", "--distro" .. clink.argmatcher():addarg("debian", "devuan", "rocky", "almalinux", "fedora", "alpine", "chimera", "gentoo", "void", "arch", "artix"), "--info", "-i")

local p_vms_overview = clink.argmatcher("vms")
p_vms_overview:addarg("ps", "--list")
p_vms_overview:addflags("--help", "-h", "--info", "-i")

local p_container_manager = clink.argmatcher("freebsd-container", "fbc", "linux-container", "lxc", "illumos-container", "ixc", "container", "cntr")
p_container_manager:addarg("create", "init", "bootstrap", "destroy", "start", "stop", "restart", "status", "ps", "list", "console", "shell", "exec", "ip", "ssh")
p_container_manager:addflags("-n", "--name", "--pwd", "-C", "--root", "-u", "--user", "--start", "--stop", "--restart", "--status", "--list", "--console", "--shell", "--no-shell", "--setup" .. clink.argmatcher():addarg("base", "shells", "server", "desktop", "dev", "dev-host", "icpc", "contest", "ai", "security", "workspace", "virtualization", "host"), "--no-setup", "--profile", "--no-profile", "--editors", "--no-editors", "--agents", "--no-agents", "--vault", "--no-vault", "--none", "--vanilla", "--with", "--share", "--share-ro", "--no-share", "--force", "--dry-run", "--help", "-h", "--distro" .. clink.argmatcher():addarg("debian", "rocky", "almalinux", "fedora", "devuan", "alpine", "chimera", "gentoo", "void", "arch", "artix"), "--info", "-i")

local p_archive_maker = clink.argmatcher("make-archive", "mkar", "mkzip", "mktar", "mktgz", "mktxz", "mktbz2", "mktzst", "mktlz4", "mktbr", "mktlz", "mktlzma", "mktlzo", "mktZ")
p_archive_maker:addflags("-f" .. clink.argmatcher():addarg("zip", "tar", "tgz", "txz", "tbz2", "tzst", "tlz4", "tbr", "tlz", "tlzma", "tlzo", "tZ"), "--format" .. clink.argmatcher():addarg("zip", "tar", "tgz", "txz", "tbz2", "tzst", "tlz4", "tbr", "tlz", "tlzma", "tlzo", "tZ"), "-o", "--output", "-p" .. clink.argmatcher():addarg("default", "lean", "code"), "--profile" .. clink.argmatcher():addarg("default", "lean", "code"), "-P", "--include-private", "--ip", "-S", "--max-size", "-B", "--max-total", "--fit", "-x", "--exclude", "-I", "--include", "--only", "-a", "--all", "-n", "--dry-run", "-q", "--quiet", "--info", "-i", "-h", "--help")

local p_extract_archive = clink.argmatcher("extract-archive", "extract", "x")
p_extract_archive:addflags("-C", "--directory", "-q", "--quiet", "--info", "-i", "-h", "--help")

local p_runtime = clink.argmatcher("runtime")
p_runtime:addarg("auto", "native", "compat", "container", "vm", "status", "exec")
p_runtime:addflags("--help", "-h", "--info", "-i")

local p_runtime_exec = clink.argmatcher("runtime-exec", "rt")
p_runtime_exec:addflags("-m", "--mode", "--help", "-h", "--info", "-i")

local p_setup_ecosystem = clink.argmatcher("setup", "update-setup", "upstp", "upsetup")
p_setup_ecosystem:addarg("base", "server", "dev-host", "desktop", "virtualization")
p_setup_ecosystem:addflags("--dry-run", "--help", "-h", "--info", "-i")

local p_vault_ecosystem = clink.argmatcher("vault", "vlt", "update-vault", "upvt", "vault-status", "vault-lock", "vault-unlock", "vault-perms", "vault-keys", "vault-ssh-config", "vault-audit", "vault-backup")
p_vault_ecosystem:addarg("status", "lock", "unlock", "perms", "keys", "ssh-config", "audit", "backup")
p_vault_ecosystem:addflags("--force", "-f", "--help", "-h", "--info", "-i")

local p_profile_ecosystem = clink.argmatcher("update-profile", "uprc", "upprofile", "sync-profile", "sync-extensions", "upext", "update-extensions")
p_profile_ecosystem:addarg("sync", "export", "import")
p_profile_ecosystem:addflags("--dry-run", "--headless", "--help", "-h", "--info", "-i")

local p_system_updates = clink.argmatcher("update-all", "upall", "u", "update-system", "upsys", "update-packages", "uppm", "update-tools", "uptls", "update-environment", "upenv", "update-npm", "upnpm", "update-pnpm", "uppnpm", "update-bun", "upbun", "update-deno", "updeno", "update-uv", "upuv", "update-pipx", "uppipx", "update-rustup", "uprust", "uprustup", "update-cargo", "upcargo", "update-go", "upgo", "update-zig", "upzig", "update-gem", "upgem", "update-composer", "upcomposer", "update-mise", "upmise", "update-windows", "upwin", "clean-system", "cleansys", "clearsys", "sysclean", "syscls", "clear-system", "update-shell", "upsh", "reinstall-shell", "resh", "bench-shell", "bsh", "shell-bench", "update-editors", "uped", "update-emacs-modes", "upmodes", "update-agy", "upagy", "update-wifi", "upwf", "update-network", "upnet")
p_system_updates:addflags("--dry-run", "--force", "--yes", "-y", "--help", "-h", "--info", "-i")

local p_agy_export = clink.argmatcher("agy-export", "agy-exp", "agye")
p_agy_export:addflags("--id", "-l", "--list", "-a", "--include-empty", "--full", "--with-artifacts", "--all", "--bundle", "--raw", "--stdout", "-o", "--out", "--clip", "--no-redact", "--help", "-h")

local p_agy_cli = clink.argmatcher("agy", "agy-native", "agy-container", "agy-ct", "agy-wsl", "agy-continue", "agyc", "agy-auto", "agy-danger", "agya", "agyd", "agy-continue-auto", "agyca", "agycd")
p_agy_cli:addarg("update")
p_agy_cli:addflags("-c", "--dangerously-skip-permissions", "--help", "-h", "--info", "-i")

local p_firewall_and_net = clink.argmatcher("net-switch", "net-use", "nsw", "netsw", "net-heal")
p_firewall_and_net:addarg("wifi", "eth", "status", "auto")
p_firewall_and_net:addflags("--help", "-h", "--info", "-i")

local p_vcs_helpers = clink.argmatcher("vcs-status", "gs", "vcs-diff", "gd", "vcs-commit", "gcm", "vcs-pull", "gl", "vcs-push", "gp", "vcs-switch", "gsw", "vcs-branch", "gbr", "vcs-add", "vcs-revert", "grev", "vcs-log", "glog", "update-git", "upgit", "plgit", "pull-git", "push-git", "psgit")
p_vcs_helpers:addflags("-n", "--dry-run", "--all", "--help", "-h", "--info", "-i")
