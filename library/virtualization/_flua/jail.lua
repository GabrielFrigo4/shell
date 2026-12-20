-- ----------------------------------------------------------------
-- Module: Jail Inspection & IP Allocation for FreeBSD flua
-- ----------------------------------------------------------------

return function(common)
	local M = {}

	local function collect_running_jail_ips(jail_mod)
		local addresses = {}
		local ok, err = pcall(function()
			for params in jail_mod.list({ "ip4.addr" }) do
				if type(params) == "table" then
					for _, ip in ipairs(common.extract_ipv4_list(params["ip4.addr"])) do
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

	local function supports_jail_param(jail_mod, param_name)
		if type(jail_mod.allparams) ~= "function" then
			return false
		end
		local ok, all = pcall(jail_mod.allparams)
		if not ok or type(all) ~= "table" then
			return false
		end
		for _, item in ipairs(all) do
			if item == param_name then
				return true
			end
		end
		return false
	end

	local function collect_bastille0_ips(used)
		local fbsd_mod = common.require_optional("fbsd")
		if fbsd_mod and type(fbsd_mod.exec) == "function" then
			local ok, out = pcall(fbsd_mod.exec, { "ifconfig", "bastille0" })
			if ok and type(out) == "string" then
				for ip in out:gmatch("inet%s+(192%.168%.10%.%d+)") do
					used[ip] = true
				end
				return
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
	end

	function M.cmd_jail_exists(jail_name)
		if not jail_name or jail_name == "" then
			common.write_error("Uso: freebsd.lua jail-exists <nome>")
			return 2
		end
		local jail_mod = common.require_optional("jail")
		if not jail_mod then
			common.write_error("Módulo flua 'jail' indisponível.")
			return 2
		end
		local ok, jid = pcall(jail_mod.getid, jail_name)
		if not ok then
			common.write_error("Falha ao consultar jail.getid: " .. tostring(jid))
			return 2
		end
		return jid ~= nil and 0 or 1
	end

	function M.cmd_jail_ip(jail_name)
		if not jail_name or jail_name == "" then
			common.write_error("Uso: freebsd.lua jail-ip <nome>")
			return 2
		end
		local jail_mod = common.require_optional("jail")
		if not jail_mod then
			common.write_error("Módulo flua 'jail' indisponível.")
			return 2
		end
		local ok, jid, params = pcall(jail_mod.getparams, jail_name, { "ip4.addr" })
		if not ok then
			common.write_error("Falha ao consultar jail.getparams: " .. tostring(jid))
			return 2
		end
		if not jid or type(params) ~= "table" then
			return 1
		end
		local addresses = common.extract_ipv4_list(params["ip4.addr"])
		if #addresses == 0 then
			return 1
		end
		io.write(addresses[1], "\n")
		return 0
	end

	function M.cmd_jail_ips()
		local jail_mod = common.require_optional("jail")
		if not jail_mod then
			common.write_error("Módulo flua 'jail' indisponível.")
			return 2
		end
		local addresses, err = collect_running_jail_ips(jail_mod)
		if not addresses then
			common.write_error("Falha ao listar IPs de jails: " .. err)
			return 2
		end
		for _, ip in ipairs(addresses) do
			io.write(ip, "\n")
		end
		return 0
	end

	function M.cmd_jail_list(output_flag)
		local jail_mod = common.require_optional("jail")
		if not jail_mod then
			common.write_error("Módulo flua 'jail' indisponível.")
			return 2
		end
		local requested = { "jid", "name", "host.hostname", "path", "ip4.addr" }
		local has_meta = supports_jail_param(jail_mod, "meta")
		local has_env = supports_jail_param(jail_mod, "env")
		if has_meta then
			requested[#requested + 1] = "meta"
		end
		if has_env then
			requested[#requested + 1] = "env"
		end

		local rows = {}
		local ok, err = pcall(function()
			for params in jail_mod.list(requested) do
				if type(params) == "table" then
					local addresses = common.extract_ipv4_list(params["ip4.addr"])
					local row = {
						jid = params.jid,
						name = tostring(params.name or ""),
						hostname = tostring(params["host.hostname"] or "-"),
						path = tostring(params.path or "-"),
						ip4 = addresses[1] or "-",
					}
					if has_meta and params.meta and params.meta ~= "" then
						row.meta = tostring(params.meta)
					end
					if has_env and params.env and params.env ~= "" then
						row.env = tostring(params.env)
					end
					rows[#rows + 1] = row
				end
			end
		end)
		if not ok then
			common.write_error("Falha ao listar jails: " .. tostring(err))
			return 2
		end
		table.sort(rows, function(left, right)
			return (tonumber(left.jid) or 0) < (tonumber(right.jid) or 0)
		end)
		if output_flag == "--json" or output_flag == "--ucl" then
			local ucl_mod = common.require_optional("ucl")
			if not ucl_mod then
				common.write_error("Módulo flua 'ucl' indisponível.")
				return 2
			end
			if output_flag == "--ucl" and type(ucl_mod.to_config) == "function" then
				io.write(ucl_mod.to_config({ jails = rows }), "\n")
				return 0
			end
			if type(ucl_mod.to_json) ~= "function" then
				common.write_error("Módulo flua 'ucl' indisponível para saída JSON.")
				return 2
			end
			io.write(ucl_mod.to_json({ jails = rows }), "\n")
			return 0
		end
		for _, row in ipairs(rows) do
			io.write(
				tostring(row.jid or "-"), "\t", row.name, "\t",
				row.hostname, "\t", row.path, "\t", row.ip4, "\n"
			)
		end
		return 0
	end

	function M.cmd_alloc_jail_ip(target_name, bastille_root, linux_jails_root)
		local jail_mod = common.require_optional("jail")
		local lfs_mod = common.require_optional("lfs")
		if not jail_mod or not lfs_mod then
			common.write_error("Módulos flua 'jail' e 'lfs' são obrigatórios para alloc-jail-ip.")
			return 2
		end
		local b_root = (bastille_root and bastille_root ~= "") and bastille_root or "/usr/local/bastille/jails"
		local l_root = (linux_jails_root and linux_jails_root ~= "") and linux_jails_root or "/compat/linux-jails"
		local used = {}

		if common.is_directory(b_root, lfs_mod, nil) then
			for _, entry in ipairs(common.list_dir_entries(b_root, lfs_mod)) do
				local ip = common.read_bastille_ip(b_root .. "/" .. entry .. "/jail.conf")
				if ip:sub(1, 11) == "192.168.10." then
					used[ip] = true
				end
			end
		end
		if common.is_directory(l_root, lfs_mod, nil) then
			for _, entry in ipairs(common.list_dir_entries(l_root, lfs_mod)) do
				local ip = common.read_trimmed_file(l_root .. "/" .. entry .. "/.lxc-ip")
				if ip:sub(1, 11) == "192.168.10." then
					used[ip] = true
				end
			end
		end

		local running_ips, err = collect_running_jail_ips(jail_mod)
		if not running_ips then
			common.write_error("Falha ao listar IPs ativos de jails: " .. err)
			return 2
		end
		for _, ip in ipairs(running_ips) do
			if ip:sub(1, 11) == "192.168.10." then
				used[ip] = true
			end
		end
		collect_bastille0_ips(used)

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
		common.write_error("Faixa 192.168.10.10..250 esgotada em bastille0.")
		return 1
	end

	return M
end
