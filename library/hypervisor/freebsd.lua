-- ----------------------------------------------------------------
-- Module: Native FreeBSD flua Helper for Jails & Bhyve
-- ----------------------------------------------------------------

local function require_optional(module_name)
	local loaded, result = pcall(require, module_name)
	if loaded then
		return result
	end
	return nil
end

local function write_error(message)
	io.stderr:write(message, "\n")
end

local function is_valid_ipv4(token)
	local a, b, c, d = token:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
	if not a then
		return false
	end
	local o1 = tonumber(a)
	local o2 = tonumber(b)
	local o3 = tonumber(c)
	local o4 = tonumber(d)
	if not (o1 and o2 and o3 and o4) then
		return false
	end
	if o1 > 255 or o2 > 255 or o3 > 255 or o4 > 255 then
		return false
	end
	return token ~= "0.0.0.0"
end

local function append_ipv4_from_string(text, target)
	for token in text:gmatch("(%d+%.%d+%.%d+%.%d+)") do
		if is_valid_ipv4(token) then
			target[#target + 1] = token
		end
	end
end

local function extract_ipv4_list(raw_value)
	local addresses = {}
	local value_type = type(raw_value)
	if value_type == "string" then
		append_ipv4_from_string(raw_value, addresses)
	elseif value_type == "table" then
		for _, entry in ipairs(raw_value) do
			if type(entry) == "string" then
				append_ipv4_from_string(entry, addresses)
			end
		end
	end
	return addresses
end

local function is_directory(path, lfs_mod, stat_mod)
	if lfs_mod then
		local ok, attr = pcall(lfs_mod.attributes, path)
		return ok and attr ~= nil and attr.mode == "directory"
	end
	if stat_mod then
		local ok, info = pcall(stat_mod.stat, path)
		return ok and info ~= nil and stat_mod.S_ISDIR(info.st_mode) ~= 0
	end
	return false
end

local function is_regular_file(path, lfs_mod, stat_mod)
	if lfs_mod then
		local ok, attr = pcall(lfs_mod.attributes, path)
		return ok and attr ~= nil and attr.mode == "file"
	end
	if stat_mod then
		local ok, info = pcall(stat_mod.stat, path)
		return ok and info ~= nil and stat_mod.S_ISREG(info.st_mode) ~= 0
	end
	local handle = io.open(path, "r")
	if handle then
		handle:close()
		return true
	end
	return false
end

local function path_exists(path, stat_mod, lfs_mod)
	if stat_mod then
		local ok, info = pcall(stat_mod.stat, path)
		if ok then
			return info ~= nil
		end
	end
	if lfs_mod then
		local ok, attr = pcall(lfs_mod.attributes, path)
		if ok then
			return attr ~= nil
		end
	end
	return nil
end

local function read_trimmed_file(path)
	local handle = io.open(path, "r")
	if not handle then
		return ""
	end
	local content = handle:read("*a") or ""
	handle:close()
	return content:match("^%s*(.-)%s*$") or ""
end

local function read_bastille_ip(conf_path)
	local handle = io.open(conf_path, "r")
	if not handle then
		return ""
	end
	for line in handle:lines() do
		if line:find("ip4%.addr") and line:find("=", 1, true) then
			local rhs = line:match("=(.*)$") or ""
			local addresses = extract_ipv4_list(rhs)
			if #addresses > 0 then
				handle:close()
				return addresses[1]
			end
		end
	end
	handle:close()
	return ""
end

local function read_os_release_id(jail_dir)
	local handle = io.open(jail_dir .. "/etc/os-release", "r")
	if not handle then
		return ""
	end
	for line in handle:lines() do
		local raw_id = line:match("^ID%s*=%s*(.+)$")
		if raw_id then
			handle:close()
			local cleaned = raw_id:gsub('"', ""):gsub("'", "")
			return (cleaned:match("^%s*(.-)%s*$") or ""):lower()
		end
	end
	handle:close()
	return ""
end

local function list_dir_entries(root, lfs_mod)
	local entries = {}
	local ok, iter, state, initial = pcall(lfs_mod.dir, root)
	if not ok then
		return entries
	end
	for entry in iter, state, initial do
		if entry ~= "." and entry ~= ".." then
			entries[#entries + 1] = entry
		end
	end
	table.sort(entries)
	return entries
end

local function collect_running_jail_ips(jail_mod)
	local addresses = {}
	local ok, err = pcall(function()
		for params in jail_mod.list({ "ip4.addr" }) do
			if type(params) == "table" then
				for _, ip in ipairs(extract_ipv4_list(params["ip4.addr"])) do
					addresses[#addresses + 1] = ip
				end
			end
		end
	end)
	if not ok then
		return nil, tostring(err)
	end
	return addresses, nil
end

local function cmd_jail_exists(jail_name)
	if not jail_name or jail_name == "" then
		write_error("Uso: freebsd.lua jail-exists <nome>")
		return 2
	end
	local jail_mod = require_optional("jail")
	if not jail_mod then
		write_error("Módulo flua 'jail' indisponível.")
		return 2
	end
	local ok, jid = pcall(jail_mod.getid, jail_name)
	if not ok then
		write_error("Falha ao consultar jail.getid: " .. tostring(jid))
		return 2
	end
	if jid ~= nil then
		return 0
	end
	return 1
end

local function cmd_jail_ip(jail_name)
	if not jail_name or jail_name == "" then
		write_error("Uso: freebsd.lua jail-ip <nome>")
		return 2
	end
	local jail_mod = require_optional("jail")
	if not jail_mod then
		write_error("Módulo flua 'jail' indisponível.")
		return 2
	end
	local ok, jid, params = pcall(jail_mod.getparams, jail_name, { "ip4.addr" })
	if not ok then
		write_error("Falha ao consultar jail.getparams: " .. tostring(jid))
		return 2
	end
	if not jid or type(params) ~= "table" then
		return 1
	end
	local addresses = extract_ipv4_list(params["ip4.addr"])
	if #addresses == 0 then
		return 1
	end
	io.write(addresses[1], "\n")
	return 0
end

local function cmd_jail_ips()
	local jail_mod = require_optional("jail")
	if not jail_mod then
		write_error("Módulo flua 'jail' indisponível.")
		return 2
	end
	local addresses, err = collect_running_jail_ips(jail_mod)
	if not addresses then
		write_error("Falha ao listar IPs de jails: " .. err)
		return 2
	end
	for _, ip in ipairs(addresses) do
		io.write(ip, "\n")
	end
	return 0
end

local function cmd_jail_list(output_flag)
	local jail_mod = require_optional("jail")
	if not jail_mod then
		write_error("Módulo flua 'jail' indisponível.")
		return 2
	end
	local requested = { "jid", "name", "host.hostname", "path", "ip4.addr" }
	local rows = {}
	local ok, err = pcall(function()
		for params in jail_mod.list(requested) do
			if type(params) == "table" then
				local addresses = extract_ipv4_list(params["ip4.addr"])
				rows[#rows + 1] = {
					jid = params.jid,
					name = tostring(params.name or ""),
					hostname = tostring(params["host.hostname"] or "-"),
					path = tostring(params.path or "-"),
					ip4 = addresses[1] or "-",
				}
			end
		end
	end)
	if not ok then
		write_error("Falha ao listar jails: " .. tostring(err))
		return 2
	end
	table.sort(rows, function(left, right)
		return (tonumber(left.jid) or 0) < (tonumber(right.jid) or 0)
	end)
	if output_flag == "--json" then
		local ucl_mod = require_optional("ucl")
		if not ucl_mod or type(ucl_mod.to_json) ~= "function" then
			write_error("Módulo flua 'ucl' indisponível para saída JSON.")
			return 2
		end
		io.write(ucl_mod.to_json({ jails = rows }), "\n")
		return 0
	end
	for _, row in ipairs(rows) do
		io.write(
			tostring(row.jid or "-"),
			"\t",
			row.name,
			"\t",
			row.hostname,
			"\t",
			row.path,
			"\t",
			row.ip4,
			"\n"
		)
	end
	return 0
end

local function cmd_alloc_jail_ip(target_name, bastille_root, linux_jails_root)
	local jail_mod = require_optional("jail")
	local lfs_mod = require_optional("lfs")
	if not jail_mod or not lfs_mod then
		write_error("Módulos flua 'jail' e 'lfs' são obrigatórios para alloc-jail-ip.")
		return 2
	end
	local b_root = (bastille_root and bastille_root ~= "") and bastille_root or "/usr/local/bastille/jails"
	local l_root = (linux_jails_root and linux_jails_root ~= "") and linux_jails_root or "/compat/linux-jails"
	local used = {}

	if is_directory(b_root, lfs_mod, nil) then
		for _, entry in ipairs(list_dir_entries(b_root, lfs_mod)) do
			local ip = read_bastille_ip(b_root .. "/" .. entry .. "/jail.conf")
			if ip:sub(1, 11) == "192.168.10." then
				used[ip] = true
			end
		end
	end

	if is_directory(l_root, lfs_mod, nil) then
		for _, entry in ipairs(list_dir_entries(l_root, lfs_mod)) do
			local ip = read_trimmed_file(l_root .. "/" .. entry .. "/.lxc-ip")
			if ip:sub(1, 11) == "192.168.10." then
				used[ip] = true
			end
		end
	end

	local running_ips, err = collect_running_jail_ips(jail_mod)
	if not running_ips then
		write_error("Falha ao listar IPs ativos de jails: " .. err)
		return 2
	end
	for _, ip in ipairs(running_ips) do
		if ip:sub(1, 11) == "192.168.10." then
			used[ip] = true
		end
	end
	local ifp = io.popen("ifconfig bastille0 2>/dev/null")
	if ifp then
		for line in ifp:lines() do
			local ip = line:match("inet%s+(192%.168%.10%.%d+)")
			if ip then
				used[ip] = true
			end
		end
		ifp:close()
	end

	local default_jail = os.getenv("FREEBSD_JAIL_NAME")
	if not default_jail or default_jail == "" then
		default_jail = "freebsd"
	end
	if target_name == default_jail and not used["192.168.10.10"] then
		io.write("192.168.10.10\n")
		return 0
	end
	for octet = 10, 250 do
		local candidate = "192.168.10." .. tostring(octet)
		if not used[candidate] then
			io.write(candidate, "\n")
			return 0
		end
	end
	io.write("192.168.10.10\n")
	return 0
end

local function cmd_vm_active(vm_name)
	if not vm_name or vm_name == "" then
		write_error("Uso: freebsd.lua vm-active <nome>")
		return 2
	end
	if vm_name:find("/", 1, true) or vm_name == "." or vm_name == ".." then
		return 1
	end
	local stat_mod = require_optional("posix.sys.stat")
	local lfs_mod = require_optional("lfs")
	local exists = path_exists("/dev/vmm/" .. vm_name, stat_mod, lfs_mod)
	if exists == nil then
		write_error("Módulos flua 'posix.sys.stat' e 'lfs' indisponíveis.")
		return 2
	end
	if exists then
		return 0
	end
	return 1
end

local function cmd_vm_dirs(vm_root)
	local lfs_mod = require_optional("lfs")
	if not lfs_mod then
		write_error("Módulo flua 'lfs' indisponível.")
		return 2
	end
	local root = vm_root
	if not root or root == "" then
		root = os.getenv("VM_ROOT")
	end
	if not root or root == "" then
		root = "/zroot/vm"
	end
	if not is_directory(root, lfs_mod, nil) then
		return 0
	end
	for _, entry in ipairs(list_dir_entries(root, lfs_mod)) do
		if entry:sub(1, 1) ~= "." then
			local entry_path = root .. "/" .. entry
			if is_directory(entry_path, lfs_mod, nil) and is_regular_file(entry_path .. "/" .. entry .. ".conf", lfs_mod, nil) then
				io.write(entry, "\n")
			end
		end
	end
	return 0
end

local function cmd_linux_jails(root, custom_distro)
	local lfs_mod = require_optional("lfs")
	if not lfs_mod then
		write_error("Módulo flua 'lfs' indisponível.")
		return 2
	end
	local base = (root and root ~= "") and root or "/compat/linux-jails"
	if not is_directory(base, lfs_mod, nil) then
		return 0
	end
	local needle = (custom_distro or ""):lower()
	for _, entry in ipairs(list_dir_entries(base, lfs_mod)) do
		local entry_path = base .. "/" .. entry
		if is_directory(entry_path, lfs_mod, nil) then
			if needle == "" or entry:lower():find(needle, 1, true) ~= nil or read_os_release_id(entry_path) == needle then
				io.write(entry, "\n")
			end
		end
	end
	return 0
end

local function cmd_linux_jail_distro(jail_dir)
	if not jail_dir or jail_dir == "" then
		write_error("Uso: freebsd.lua linux-jail-distro <diretorio>")
		return 2
	end
	if read_os_release_id(jail_dir) == "alpine" then
		io.write("alpine-openrc\n")
	else
		io.write("devuan-openrc\n")
	end
	return 0
end

local function cmd_probe()
	local modules = { "jail", "ucl", "lfs", "fbsd", "posix.sys.stat", "posix.unistd" }
	for _, module_name in ipairs(modules) do
		local status = require_optional(module_name) and "ok" or "missing"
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
		"  jail-list [--json]\n",
		"  alloc-jail-ip [alvo] [bastille_root] [linux_jails_root]\n",
		"  vm-active <nome>\n",
		"  vm-dirs [vm_root]\n",
		"  linux-jails [root] [distro]\n",
		"  linux-jail-distro <diretorio>\n",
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
		return cmd_jail_exists(args[2])
	end
	if command == "jail-ip" then
		return cmd_jail_ip(args[2])
	end
	if command == "jail-ips" then
		return cmd_jail_ips()
	end
	if command == "jail-list" then
		return cmd_jail_list(args[2])
	end
	if command == "alloc-jail-ip" then
		return cmd_alloc_jail_ip(args[2] or "", args[3], args[4])
	end
	if command == "vm-active" then
		return cmd_vm_active(args[2])
	end
	if command == "vm-dirs" then
		return cmd_vm_dirs(args[2])
	end
	if command == "linux-jails" then
		return cmd_linux_jails(args[2], args[3])
	end
	if command == "linux-jail-distro" then
		return cmd_linux_jail_distro(args[2])
	end
	if command == "probe" then
		return cmd_probe()
	end
	write_error("Subcomando desconhecido: '" .. tostring(command) .. "'.")
	return 2
end

os.exit(main(arg))
