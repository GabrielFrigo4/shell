#!/usr/libexec/flua
-- ----------------------------------------------------------------
-- Module: Native FreeBSD flua Dispatcher for Jails & Bhyve
-- ----------------------------------------------------------------

local function resolve_script_dir(argv)
	local src = debug and debug.getinfo and debug.getinfo(1, "S").source or ""
	if src:sub(1, 1) == "@" then
		src = src:sub(2)
	elseif argv and argv[0] then
		src = tostring(argv[0])
	end
	return src:match("^(.*)/[^/]+$") or "."
end

local argv = rawget(_G, "arg") or { ... }
local script_dir = resolve_script_dir(argv)
local common = dofile(script_dir .. "/_flua/common.lua")
local jail_cmds = dofile(script_dir .. "/_flua/jail.lua")(common)
local vm_cmds = dofile(script_dir .. "/_flua/vm.lua")(common)

local function cmd_probe()
	local modules = {
		"jail",
		"ucl",
		"lyaml",
		"lfs",
		"fbsd",
		"posix.sys.stat",
		"posix.unistd",
		"hash",
		"freebsd.kenv",
		"freebsd.sys.linker",
	}
	for _, module_name in ipairs(modules) do
		local status = common.require_optional(module_name) and "ok" or "missing"
		io.write(module_name, "=", status, "\n")
	end
	return 0
end

local function cmd_help()
	io.write(
		"Uso: /usr/libexec/flua freebsd.lua <subcomando> [args...]\n",
		"Subcomandos:\n",
		"  jail-exists <nome>\n",
		"  jail-ip <nome>\n",
		"  jail-ips\n",
		"  jail-list [--json|--ucl]\n",
		"  alloc-jail-ip [alvo] [bastille_root] [linux_jails_root]\n",
		"  vm-active <nome>\n",
		"  vm-dirs [vm_root]\n",
		"  linux-jails [root] [distro]\n",
		"  linux-jail-distro <diretorio>\n",
		"  kmod-probe <mod1> [mod2...]\n",
		"  probe\n"
	)
	return 0
end

local function main(arguments)
	local args = arguments or {}
	local command = args[1]
	if not command or command == "" or command == "--help" or command == "-h" or command == "help" then
		return cmd_help()
	end
	if command == "jail-exists" then
		return jail_cmds.cmd_jail_exists(args[2])
	end
	if command == "jail-ip" then
		return jail_cmds.cmd_jail_ip(args[2])
	end
	if command == "jail-ips" then
		return jail_cmds.cmd_jail_ips()
	end
	if command == "jail-list" then
		return jail_cmds.cmd_jail_list(args[2])
	end
	if command == "alloc-jail-ip" then
		return jail_cmds.cmd_alloc_jail_ip(args[2] or "", args[3], args[4])
	end
	if command == "vm-active" then
		return vm_cmds.cmd_vm_active(args[2])
	end
	if command == "vm-dirs" then
		return vm_cmds.cmd_vm_dirs(args[2])
	end
	if command == "linux-jails" then
		return vm_cmds.cmd_linux_jails(args[2], args[3])
	end
	if command == "linux-jail-distro" then
		return vm_cmds.cmd_linux_jail_distro(args[2])
	end
	if command == "kmod-probe" then
		local mods = {}
		for i = 2, #args do
			mods[#mods + 1] = args[i]
		end
		return vm_cmds.cmd_kmod_probe(mods)
	end
	if command == "probe" then
		return cmd_probe()
	end
	common.write_error("Subcomando desconhecido: '" .. tostring(command) .. "'.")
	return 2
end

os.exit(main(argv))
