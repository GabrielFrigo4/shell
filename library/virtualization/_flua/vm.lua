-- ----------------------------------------------------------------
-- Module: Bhyve VM, Linuxulator & Kernel Module Probe for flua
-- ----------------------------------------------------------------

return function(common)
	local M = {}

	function M.cmd_vm_active(vm_name)
		if not vm_name or vm_name == "" then
			common.write_error("Uso: freebsd.lua vm-active <nome>")
			return 2
		end
		if vm_name:find("/", 1, true) or vm_name == "." or vm_name == ".." then
			return 1
		end
		local stat_mod = common.require_optional("posix.sys.stat")
		local lfs_mod = common.require_optional("lfs")
		local exists = common.path_exists("/dev/vmm/" .. vm_name, stat_mod, lfs_mod)
		if exists == nil then
			common.write_error("Módulos flua 'posix.sys.stat' e 'lfs' indisponíveis.")
			return 2
		end
		return exists and 0 or 1
	end

	function M.cmd_vm_dirs(vm_root)
		local lfs_mod = common.require_optional("lfs")
		if not lfs_mod then
			common.write_error("Módulo flua 'lfs' indisponível.")
			return 2
		end
		local root = vm_root
		if not root or root == "" then
			root = os.getenv("VM_ROOT")
		end
		if not root or root == "" then
			root = "/zroot/vm"
		end
		if not common.is_directory(root, lfs_mod, nil) then
			return 0
		end
		for _, entry in ipairs(common.list_dir_entries(root, lfs_mod)) do
			if entry:sub(1, 1) ~= "." then
				local entry_path = root .. "/" .. entry
				if common.is_directory(entry_path, lfs_mod, nil)
					and common.is_regular_file(entry_path .. "/" .. entry .. ".conf", lfs_mod, nil) then
					io.write(entry, "\n")
				end
			end
		end
		return 0
	end

	function M.cmd_linux_jails(root, custom_distro)
		local lfs_mod = common.require_optional("lfs")
		if not lfs_mod then
			common.write_error("Módulo flua 'lfs' indisponível.")
			return 2
		end
		local base = (root and root ~= "") and root or "/compat/linux-jails"
		if not common.is_directory(base, lfs_mod, nil) then
			return 0
		end
		local needle = (custom_distro or ""):lower()
		for _, entry in ipairs(common.list_dir_entries(base, lfs_mod)) do
			local entry_path = base .. "/" .. entry
			if common.is_directory(entry_path, lfs_mod, nil) then
				if needle == ""
					or entry:lower():find(needle, 1, true) ~= nil
					or common.read_os_release_id(entry_path) == needle then
					io.write(entry, "\n")
				end
			end
		end
		return 0
	end

	function M.cmd_linux_jail_distro(jail_dir)
		if not jail_dir or jail_dir == "" then
			common.write_error("Uso: freebsd.lua linux-jail-distro <diretorio>")
			return 2
		end
		local os_id = common.read_os_release_id(jail_dir)
		if os_id == "alpine" then
			io.write("alpine-openrc\n")
		elseif os_id == "artix" then
			io.write("artix-openrc\n")
		else
			io.write("devuan-openrc\n")
		end
		return 0
	end

	function M.cmd_kmod_probe(modules)
		if #modules == 0 then
			common.write_error("Uso: freebsd.lua kmod-probe <mod1> [mod2...]")
			return 2
		end
		local linker = common.require_optional("freebsd.sys.linker")
		if not linker or type(linker.find) ~= "function" then
			return 2
		end
		local missing = {}
		for _, mod_name in ipairs(modules) do
			local ok, found = pcall(linker.find, mod_name)
			if not ok or not found then
				missing[#missing + 1] = mod_name
			end
		end
		for _, mod_name in ipairs(missing) do
			io.write(mod_name, "\n")
		end
		return #missing == 0 and 0 or 1
	end

	return M
end
