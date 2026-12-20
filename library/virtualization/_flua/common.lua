-- ----------------------------------------------------------------
-- Module: Shared Helpers for FreeBSD flua Virtualization Helper
-- ----------------------------------------------------------------

local M = {}

function M.require_optional(module_name)
	local loaded, result = pcall(require, module_name)
	if loaded then
		return result
	end
	return nil
end

function M.write_error(message)
	io.stderr:write(message, "\n")
end

function M.is_valid_ipv4(token)
	local a, b, c, d = token:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
	if not a then
		return false
	end
	local o1, o2, o3, o4 = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
	if not (o1 and o2 and o3 and o4) then
		return false
	end
	if o1 > 255 or o2 > 255 or o3 > 255 or o4 > 255 then
		return false
	end
	return token ~= "0.0.0.0"
end

function M.append_ipv4_from_string(text, target)
	for token in text:gmatch("(%d+%.%d+%.%d+%.%d+)") do
		if M.is_valid_ipv4(token) then
			target[#target + 1] = token
		end
	end
end

function M.extract_ipv4_list(raw_value)
	local addresses = {}
	local value_type = type(raw_value)
	if value_type == "string" then
		M.append_ipv4_from_string(raw_value, addresses)
	elseif value_type == "table" then
		for _, entry in ipairs(raw_value) do
			if type(entry) == "string" then
				M.append_ipv4_from_string(entry, addresses)
			end
		end
	end
	return addresses
end

function M.is_directory(path, lfs_mod, stat_mod)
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

function M.is_regular_file(path, lfs_mod, stat_mod)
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

function M.path_exists(path, stat_mod, lfs_mod)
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

function M.read_trimmed_file(path)
	local handle = io.open(path, "r")
	if not handle then
		return ""
	end
	local content = handle:read("*a") or ""
	handle:close()
	return content:match("^%s*(.-)%s*$") or ""
end

function M.read_bastille_ip(conf_path)
	local handle = io.open(conf_path, "r")
	if not handle then
		return ""
	end
	for line in handle:lines() do
		if line:find("ip4%.addr") and line:find("=", 1, true) then
			local rhs = line:match("=(.*)$") or ""
			local addresses = M.extract_ipv4_list(rhs)
			if #addresses > 0 then
				handle:close()
				return addresses[1]
			end
		end
	end
	handle:close()
	return ""
end

function M.read_os_release_id(jail_dir)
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

function M.list_dir_entries(root, lfs_mod)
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

return M
