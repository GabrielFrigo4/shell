-- ----------------------------------------------------------------
-- Module: Windows CMD Clink Prompt & Profile
-- ----------------------------------------------------------------

-- ================================
-- STARTUP
-- ================================

local function get_clink_dir()
	local info = debug and debug.getinfo and debug.getinfo(1, "S")
	if info and info.source and info.source:sub(1, 1) == "@" then
		local script_path = info.source:sub(2)
		local script_dir = script_path:match("^(.*)[\\/][^\\/]+$")
		if script_dir and script_dir ~= "" and (os.isdir and os.isdir(script_dir) or false) then
			return script_dir
		end
	end
	local env_clink_path = os.getenv("CLINK_PATH")
	if env_clink_path and env_clink_path ~= "" then
		return env_clink_path
	end
	local repo_dir = os.getenv("SHELL_REPO_DIR")
	if repo_dir and repo_dir ~= "" then
		return repo_dir .. [[\target\windows\cmd]]
	end
	local local_appdata = os.getenv("LOCALAPPDATA") or ""
	if local_appdata ~= "" then
		return local_appdata .. [[\clink]]
	end
	return os.getenv("CLINK_DIR") or ""
end

local function get_system32_dir()
	return (os.getenv("SystemRoot") or os.getenv("WINDIR") or [[C:\Windows]]) .. [[\System32]]
end

local function get_system32_path(file_name)
	return get_system32_dir() .. [[\]] .. file_name
end

local CLINK_PROFILE_DIR = get_clink_dir()

if clink and clink.setenv then
	local cache_home = os.getenv("XDG_CACHE_HOME")
	if cache_home and cache_home ~= "" then
		clink.setenv("PYTHONPYCACHEPREFIX", cache_home .. [[\pycache]])
	else
		local user_profile = os.getenv("USERPROFILE") or os.getenv("HOME") or ""
		clink.setenv("PYTHONPYCACHEPREFIX", user_profile .. [[\.cache\pycache]])
	end
end

-- ================================
-- SYSTEM
-- ================================

local function is_dir(target_path)
	if not target_path or target_path == "" then return false end
	if path and path.is_dir then return path.is_dir(target_path) end
	if os.isdir then return os.isdir(target_path) end
	local ok, _, code = os.rename(target_path, target_path)
	if ok or code == 13 or code == 17 then return true end
	return false
end

local function is_file(target_path)
	if not target_path or target_path == "" then return false end
	if path and path.is_file then return path.is_file(target_path) end
	if os.isfile then return os.isfile(target_path) end
	local handle = io.open(target_path, "r")
	if handle then
		handle:close()
		return true
	end
	return false
end

local function exists(target_path)
	if not target_path or target_path == "" then return false end
	return is_dir(target_path) or is_file(target_path)
end

local function is_git_repo(dir_path)
	if not dir_path or dir_path == "" then return false end
	if is_dir(dir_path .. [[\.git]]) then return true end
	local handle = io.open(dir_path .. [[\.git\HEAD]], "r")
		or io.open(dir_path .. [[\.git\config]], "r")
		or io.open(dir_path .. [[\.git]], "r")
	if handle then
		handle:close()
		return true
	end
	return false
end

local cmd_cache = {
	path_env = nil,
	pathext_env = nil,
	by_name = {},
	all_paths = {},
}

local function rebuild_cmd_index()
	local path_env = os.getenv("PATH") or ""
	local pathext_env = os.getenv("PATHEXT") or ".COM;.EXE;.BAT;.CMD"
	if cmd_cache.path_env == path_env and cmd_cache.pathext_env == pathext_env then
		return
	end

	cmd_cache.path_env = path_env
	cmd_cache.pathext_env = pathext_env
	cmd_cache.by_name = {}
	cmd_cache.all_paths = {}

	local ext_rank = {}
	local ext_list = {}
	local rank_index = 0
	for ext in pathext_env:gmatch("[^;]+") do
		local clean_ext = ext:match("^%s*(.-)%s*$"):lower()
		if clean_ext ~= "" then
			if clean_ext:sub(1, 1) ~= "." then
				clean_ext = "." .. clean_ext
			end
			if not ext_rank[clean_ext] then
				rank_index = rank_index + 1
				ext_rank[clean_ext] = rank_index
				table.insert(ext_list, clean_ext)
			end
		end
	end

	local seen_dirs = {}
	for raw_dir in path_env:gmatch("[^;]+") do
		local dir_path = raw_dir:match("^%s*(.-)%s*$"):gsub('^"(.*)"$', "%1"):gsub("[\\/]+$", "")
		local dir_key = dir_path:lower()
		if dir_path ~= "" and not seen_dirs[dir_key] and is_dir(dir_path) then
			seen_dirs[dir_key] = true
			local entries = os.globfiles and os.globfiles(dir_path .. [[\*]]) or nil
			if entries then
				local dir_best = {}
				for _, filename in ipairs(entries) do
					local lower_name = filename:lower()
					local dot_pos = lower_name:match("^.+()%.[^%.]+$")
					if dot_pos then
						local ext = lower_name:sub(dot_pos)
						local current_rank = ext_rank[ext]
						if current_rank then
							local base_name = lower_name:sub(1, dot_pos - 1)
							local full_path = dir_path .. [[\]] .. filename
							local previous = dir_best[base_name]
							if not previous or current_rank < previous.rank then
								dir_best[base_name] = { rank = current_rank, path = full_path }
							end
							if not cmd_cache.by_name[lower_name] then
								cmd_cache.by_name[lower_name] = full_path
							end
							if not cmd_cache.all_paths[lower_name] then
								cmd_cache.all_paths[lower_name] = {}
							end
							table.insert(cmd_cache.all_paths[lower_name], full_path)
						end
					end
				end
				for base_name, best in pairs(dir_best) do
					if not cmd_cache.by_name[base_name] then
						cmd_cache.by_name[base_name] = best.path
					end
					if not cmd_cache.all_paths[base_name] then
						cmd_cache.all_paths[base_name] = {}
					end
					table.insert(cmd_cache.all_paths[base_name], best.path)
				end
			else
				cmd_cache.fallback_exts = ext_list
			end
		end
	end
end

local function has_cmd(cmd_name)
	if not cmd_name or cmd_name == "" then return false end
	if cmd_name:find("[\\/]") then
		return is_file(cmd_name)
	end
	rebuild_cmd_index()
	local lower_cmd = cmd_name:lower()
	if cmd_cache.by_name[lower_cmd] ~= nil then
		return true
	end
	if not os.globfiles and cmd_cache.fallback_exts then
		for raw_dir in (cmd_cache.path_env or ""):gmatch("[^;]+") do
			local dir_path = raw_dir:match("^%s*(.-)%s*$"):gsub('^"(.*)"$', "%1"):gsub("[\\/]+$", "")
			if dir_path ~= "" then
				if is_file(dir_path .. [[\]] .. cmd_name) then
					cmd_cache.by_name[lower_cmd] = dir_path .. [[\]] .. cmd_name
					return true
				end
				for _, ext in ipairs(cmd_cache.fallback_exts) do
					local candidate = dir_path .. [[\]] .. cmd_name .. ext
					if is_file(candidate) then
						cmd_cache.by_name[lower_cmd] = candidate
						return true
					end
				end
			end
		end
	end
	return false
end

-- ================================
-- ENVIRONMENT
-- ================================

local current = {
	prompt = nil,
	branch = nil,
	is_dirty = false,
	venv = nil,
	cwd = nil,
	dir = nil,
}

-- ================================
-- MSYS2 ENVIRONMENT
-- ================================

local function trim(input_str)
	return (string.gsub(input_str, "^%s*(.-)%s*$", "%1"))
end

local function get_home_dir()
	return os.getenv("USERPROFILE") or os.getenv("HOME") or ""
end

local function get_msys2_home()
	local explicit = os.getenv("MSYS2_HOME") or os.getenv("MSYS_HOME")
	local user_name = os.getenv("MSYS2_USER") or os.getenv("USERNAME") or ""
	if explicit and is_dir(explicit) then
		if is_dir(explicit .. [[\.local]]) or is_dir(explicit .. [[\.emacs.d]]) then
			return explicit
		end
		if user_name ~= "" then
			if is_dir(explicit .. [[\]] .. user_name) then
				return explicit .. [[\]] .. user_name
			end
			if is_dir(explicit .. [[\]] .. string.lower(user_name)) then
				return explicit .. [[\]] .. string.lower(user_name)
			end
		end
		return explicit
	end

	local root_dir = os.getenv("MSYS2_ROOT") or [[C:\msys64]]
	local home_base = root_dir .. [[\home]]
	if not is_dir(home_base) then return nil end

	if user_name ~= "" then
		if is_dir(home_base .. [[\]] .. user_name) then
			return home_base .. [[\]] .. user_name
		end
		if is_dir(home_base .. [[\]] .. string.lower(user_name)) then
			return home_base .. [[\]] .. string.lower(user_name)
		end
	end

	if os.globdirs then
		local folders = os.globdirs(home_base .. [[\*]])
		if folders then
			for _, raw_folder in ipairs(folders) do
				local folder = trim(raw_folder):gsub("[\\/]+$", "")
				if folder ~= "" and folder ~= "." and folder ~= ".." and is_dir(home_base .. [[\]] .. folder) then
					return home_base .. [[\]] .. folder
				end
			end
		end
	end

	return nil
end

MSYS_HOME = get_msys2_home()

local function to_unix_path(win_path)
	local unix_path = win_path:gsub("\\", "/")
	local drive, rest = unix_path:match("^([A-Za-z]):(.*)")
	if drive then
		return "/" .. drive:lower() .. rest
	end
	return unix_path
end

local function resolve_candidate(candidates, validator)
	for _, candidate in ipairs(candidates) do
		if candidate and candidate ~= "" and validator(candidate) then
			return candidate
		end
	end
	return nil
end

local function collect_home_candidates(env_name, relative_paths, extra_paths)
	local home_dir = get_home_dir()
	local candidates = {}
	local function add(candidate)
		if candidate and candidate ~= "" then
			table.insert(candidates, candidate)
		end
	end

	if env_name then
		add(os.getenv(env_name))
	end
	for _, rel in ipairs(relative_paths) do
		if home_dir ~= "" then
			add(home_dir .. [[\]] .. rel)
		end
	end
	if extra_paths then
		for _, extra in ipairs(extra_paths) do
			add(extra)
		end
	end
	if MSYS_HOME then
		for _, rel in ipairs(relative_paths) do
			add(MSYS_HOME .. [[\]] .. rel)
		end
	end
	return candidates
end

local function get_bash_cmd()
	local roots = {
		os.getenv("MSYS2_ROOT"),
		[[C:\msys64]],
		[[D:\msys64]],
		[[E:\msys64]],
		(os.getenv("LOCALAPPDATA") or "") .. [[\Programs\msys64]],
		[[C:\Program Files\Git]],
	}
	for _, root_dir in ipairs(roots) do
		if root_dir and root_dir ~= "" then
			if is_file(root_dir .. [[\usr\bin\bash.exe]]) then
				return [["]] .. root_dir .. [[\usr\bin\bash.exe"]]
			elseif is_file(root_dir .. [[\bin\bash.exe]]) then
				return [["]] .. root_dir .. [[\bin\bash.exe"]]
			end
		end
	end

	rebuild_cmd_index()
	local matches = cmd_cache.all_paths["bash.exe"]
	if matches then
		for _, candidate in ipairs(matches) do
			if not candidate:lower():find("system32") and is_file(candidate) then
				return [["]] .. candidate .. [["]]
			end
		end
	end

	return nil
end

local function load_vault_lua()
	local candidates = collect_home_candidates(
		"VAULT_DIR",
		{ [[.local\share\vault]], [[.config\vault]], [[.vault]] },
		nil
	)
	for _, dir_path in ipairs(candidates) do
		local vault_file = dir_path .. [[\vault.lua]]
		if is_file(vault_file) then
			pcall(dofile, vault_file)
			local ssh_dir = dir_path .. [[\keys\ssh]]
			if not is_dir(ssh_dir) then
				ssh_dir = dir_path .. [[\keys]]
			end
			if is_dir(ssh_dir) and os.globfiles then
				local entries = os.globfiles(ssh_dir .. [[\*]], 2) or os.globfiles(ssh_dir .. [[\*]]) or {}
				local sig_parts = {}
				for _, entry in ipairs(entries) do
					if type(entry) == "table" then
						local ename = tostring(entry.name or "")
						local etype = tostring(entry.type or "")
						if ename ~= "" and ename ~= "." and ename ~= ".." and not etype:find("dir") then
							table.insert(sig_parts, ename .. "|" .. tostring(entry.size or ""))
						end
					else
						local estr = tostring(entry)
						if estr ~= "" and estr ~= "." and estr ~= ".." then
							table.insert(sig_parts, estr)
						end
					end
				end
				table.sort(sig_parts)
				local ssh_sig = table.concat(sig_parts, ";")
				local cache_root = (os.getenv("LOCALAPPDATA") and (os.getenv("LOCALAPPDATA") .. [[\shell]]))
					or ((get_home_dir() ~= "") and (get_home_dir() .. [[\.cache\shell]]))
					or nil
				if cache_root then
					local sig_file = cache_root .. [[\ssh_keys_sig]]
					local prev_sig = ""
					local fh = io.open(sig_file, "r")
					if fh then
						prev_sig = trim(fh:read("*a") or "")
						fh:close()
					end
					if ssh_sig ~= prev_sig then
						local pw = "pwsh"
						local ps1 = dir_path .. [[\vault.ps1]]
						if is_file(ps1) then
							os.execute(pw .. [[ -NoProfile -ExecutionPolicy Bypass -Command "& { . ']] .. ps1:gsub("'", "''") .. [['; vault-keys -Quiet }" >nul 2>nul]])
						end
						os.execute([[if not exist "]] .. cache_root .. [[" mkdir "]] .. cache_root .. [[" >nul 2>nul]])
						local out = io.open(sig_file, "w")
						if out then
							out:write(ssh_sig)
							out:close()
						end
					end
				end
			end
			break
		end
	end
end
load_vault_lua()

-- ================================
-- CONSTANT
-- ================================

local function DEFAULT_BRANCH_DATA() return "" end

-- ================================
-- FUNCTIONS
-- ================================

local function split(input_str, pattern)
	local parts = {}
	for chunk in input_str:gmatch("[^" .. pattern .. "]+") do
		table.insert(parts, chunk)
	end
	return parts
end

local function last(list)
	return list[#list]
end

local function get_admin()
	if os and os.isuseradmin then
		local ok, is_admin = pcall(os.isuseradmin)
		if ok and is_admin ~= nil then
			return is_admin == true
		end
	end
	return false
end

local function get_user()
	local env_user = os.getenv("USERNAME") or os.getenv("USER")
	if env_user and env_user ~= "" then
		return env_user
	end
	return "user"
end

local function get_git_branch()
	local handle = io.popen([[git symbolic-ref --short HEAD 2>nul]])
	if handle == nil then
		return { branch = DEFAULT_BRANCH_DATA(), is_dirty = false }
	end
	local content = handle:read("*a")
	handle:close()

	if content == nil then
		return { branch = DEFAULT_BRANCH_DATA(), is_dirty = false }
	end
	local branch_data = content:match("([^\r\n]+)")
	if not branch_data or trim(branch_data) == "" then
		local sha_handle = io.popen([[git rev-parse --short HEAD 2>nul]])
		local sha = sha_handle and sha_handle:read("*a") or ""
		if sha_handle then sha_handle:close() end
		sha = trim(sha:match("([^\r\n]+)") or "")
		if sha ~= "" then
			branch_data = "HEAD@" .. sha
		else
			return { branch = nil, is_dirty = false }
		end
	end

	local is_dirty = false
	local status_handle = io.popen([[git status --porcelain=v1 -uno --ignore-submodules=dirty 2>nul]])
	if status_handle then
		local status_line = status_handle:read("*l")
		status_handle:close()
		if status_line and trim(status_line) ~= "" then
			is_dirty = true
		end
	end

	return {
		branch = branch_data,
		is_dirty = is_dirty,
	}
end

local function get_win_version_parts()
	if not (os and os.getfileversion) then
		return nil, nil, nil, nil
	end
	local binaries = {
		get_system32_path("kernel32.dll"),
		get_system32_path("cmd.exe"),
	}
	for _, binary_path in ipairs(binaries) do
		local ok, version_info = pcall(os.getfileversion, binary_path)
		if ok and type(version_info) == "table" then
			local raw_ver = version_info.productvernum
				or version_info.filevernum
				or version_info.productversion
				or version_info.fileversion
			if type(raw_ver) == "string" then
				local sig = raw_ver:gsub("[|\r\n]", "")
				local maj, min, bld = raw_ver:match("(%d+)%.(%d+)%.(%d+)")
				if maj and min and bld then
					return tonumber(maj), tonumber(min), tonumber(bld), sig
				end
				maj, min = raw_ver:match("(%d+)%.(%d+)")
				if maj and min then
					return tonumber(maj), tonumber(min), nil, sig
				end
			end
		end
	end
	return nil, nil, nil, nil
end

local function get_win_cache_path()
	local cache_root = os.getenv("XDG_CACHE_HOME") or os.getenv("LOCALAPPDATA") or os.getenv("TEMP")
	if not cache_root or cache_root == "" then
		return nil
	end
	return cache_root .. [[\clink_winver.cache]]
end

local function read_cached_win_metadata(expected_sig)
	local cache_path = get_win_cache_path()
	if not cache_path then return nil end
	local handle = io.open(cache_path, "r")
	if not handle then return nil end
	local line = handle:read("*l")
	handle:close()
	if not line then return nil end
	local cached_sig, maj, min, bld, dv, prod = line:match("^v3:([^|]*)|(%d*)%.(%d*)%.(%d*)|([^|]*)|(.*)$")
	if not maj then return nil end
	if expected_sig and cached_sig ~= "" and cached_sig ~= expected_sig then
		return nil
	end
	return {
		sig = cached_sig ~= "" and cached_sig or nil,
		major = tonumber(maj),
		minor = tonumber(min),
		build = tonumber(bld),
		dv = dv ~= "" and dv or nil,
		product = prod ~= "" and prod or nil,
	}
end

local function write_cached_win_metadata(meta)
	local cache_path = get_win_cache_path()
	if not cache_path then return end
	local handle = io.open(cache_path, "w")
	if handle then
		local payload = string.format(
			"v3:%s|%s.%s.%s|%s|%s\n",
			(meta.sig or ""):gsub("[|\r\n]", ""),
			meta.major and tostring(meta.major) or "",
			meta.minor and tostring(meta.minor) or "",
			meta.build and tostring(meta.build) or "",
			(meta.dv or ""):gsub("[|\r\n]", ""),
			(meta.product or ""):gsub("[|\r\n]", "")
		)
		handle:write(payload)
		handle:close()
	end
end

local win_major_num, win_minor_num, win_build_num, win_bin_sig = get_win_version_parts()
local win_cached_meta = read_cached_win_metadata(win_bin_sig)
if win_cached_meta then
	win_major_num = win_cached_meta.major or win_major_num
	win_minor_num = win_cached_meta.minor or win_minor_num
	win_build_num = win_cached_meta.build or win_build_num
end
local win_display_version = win_cached_meta and win_cached_meta.dv or nil
local win_product_name = win_cached_meta and win_cached_meta.product or nil
local win_metadata_fetched = win_cached_meta ~= nil

local function format_win_nt(major_num, minor_num, build_num)
	if major_num and minor_num and build_num then
		return string.format("NT %d.%d.%d", major_num, minor_num, build_num)
	elseif major_num and minor_num then
		return string.format("NT %d.%d", major_num, minor_num)
	end
	return nil
end

local function format_win_info(major_num, minor_num, build_num, display_ver, product_name)
	local win_base = nil
	if product_name and product_name ~= "" then
		local srv_ver = product_name:match("Windows Server%s+(%S+)")
		if srv_ver then
			win_base = "Server " .. srv_ver
		else
			local cli_ver = product_name:match("Windows%s+(%d+)")
			if cli_ver then
				win_base = cli_ver
			end
		end
	end
	if major_num == 10 and build_num and build_num >= 22000 then
		local base_num = win_base and tonumber(win_base) or nil
		if not ((win_base and win_base:sub(1, 6) == "Server") or (base_num and base_num >= 11)) then
			win_base = "11"
		end
	elseif (not win_base or win_base == "") and major_num == 10 and build_num and build_num >= 10240 then
		win_base = "10"
	end
	if win_base and win_base ~= "" then
		return (display_ver and display_ver ~= "") and (win_base .. " " .. display_ver) or win_base
	end
	return format_win_nt(major_num, minor_num, build_num) or "Windows"
end

local function get_win_icon(major_num, build_num)
	if (major_num and major_num > 10) or (major_num == 10 and build_num and build_num >= 22000) or not major_num then
		return ""
	end
	return ""
end

local function get_win_info()
	return format_win_info(win_major_num, win_minor_num, win_build_num, win_display_version, win_product_name)
end

local function refresh_win_metadata()
	local reg_handle = io.popen(get_system32_path("reg") .. [[ query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" 2>nul]])
	if not reg_handle then return {} end
	local reg_out = reg_handle:read("*a")
	reg_handle:close()
	if not reg_out then return {} end

	local reg_maj = tonumber(reg_out:match("CurrentMajorVersionNumber%s+REG_DWORD%s+0x([0-9a-fA-F]+)"), 16)
		or tonumber(reg_out:match("CurrentMajorVersionNumber%s+REG_DWORD%s+(%d+)"))
	local reg_min = tonumber(reg_out:match("CurrentMinorVersionNumber%s+REG_DWORD%s+0x([0-9a-fA-F]+)"), 16)
		or tonumber(reg_out:match("CurrentMinorVersionNumber%s+REG_DWORD%s+(%d+)"))
	if not reg_maj then
		local cur_maj, cur_min = reg_out:match("CurrentVersion%s+REG_SZ%s+(%d+)%.(%d+)")
		reg_maj = tonumber(cur_maj)
		reg_min = tonumber(cur_min)
	end
	local reg_bld = tonumber(reg_out:match("CurrentBuildNumber%s+REG_SZ%s+(%d+)"))
		or tonumber(reg_out:match("CurrentBuild%s+REG_SZ%s+(%d+)"))
	local display_ver = reg_out:match("DisplayVersion%s+REG_SZ%s+(%S+)")
		or reg_out:match("ReleaseId%s+REG_SZ%s+(%S+)")
	local product_name = reg_out:match("ProductName%s+REG_SZ%s+([^\r\n]+)")
	if product_name then
		product_name = trim(product_name)
	end

	local meta = {
		sig = win_bin_sig,
		major = reg_maj or win_major_num,
		minor = reg_min or win_minor_num or 0,
		build = reg_bld or win_build_num,
		dv = display_ver,
		product = product_name,
	}
	if reg_maj or reg_bld or display_ver or product_name then
		write_cached_win_metadata(meta)
	end
	return meta
end

local function extract_prompt(prompt_text)
	local prompt_venv = string.match(prompt_text, "^%((.-)%)")
	local prompt_cwd = os.getcwd()
	local prompt_dir = last(split(prompt_cwd, "\\"))
	if prompt_cwd == os.getenv("HOME") or prompt_cwd == os.getenv("USERPROFILE") or (MSYS_HOME and prompt_cwd == MSYS_HOME) then
		prompt_dir = "~"
	elseif not prompt_dir or prompt_dir == "" then
		prompt_dir = prompt_cwd
	end

	return {
		venv = prompt_venv,
		cwd = prompt_cwd,
		dir = prompt_dir,
	}
end

-- ================================
-- CONSTANT COLORS
-- ================================

local function GET_RESET() return "\x1b[0m" end

local function GET_BLACK() return "0" end
local function GET_RED() return "1" end
local function GET_GREEN() return "2" end
local function GET_YELLOW() return "3" end
local function GET_BLUE() return "4" end
local function GET_MAGENTA() return "5" end
local function GET_CYAN() return "6" end
local function GET_WHITE() return "7" end

-- ================================
-- FUNCTIONS COLORS
-- ================================

local function set_text_color(color_code)
	return "\x1b[3" .. color_code .. "m"
end

local function set_text_bright_color(color_code)
	return "\x1b[9" .. color_code .. "m"
end

local function text_red(text)
	return set_text_color(GET_RED()) .. text .. GET_RESET()
end

local function text_green(text)
	return set_text_color(GET_GREEN()) .. text .. GET_RESET()
end

local function text_yellow(text)
	return set_text_color(GET_YELLOW()) .. text .. GET_RESET()
end

local function text_blue(text)
	return set_text_color(GET_BLUE()) .. text .. GET_RESET()
end

local function text_magenta(text)
	return set_text_color(GET_MAGENTA()) .. text .. GET_RESET()
end

local function text_cyan(text)
	return set_text_color(GET_CYAN()) .. text .. GET_RESET()
end

local function text_bright_black(text)
	return set_text_bright_color(GET_BLACK()) .. text .. GET_RESET()
end

local function text_bright_red(text)
	return set_text_bright_color(GET_RED()) .. text .. GET_RESET()
end

local function text_bright_green(text)
	return set_text_bright_color(GET_GREEN()) .. text .. GET_RESET()
end

local function text_bright_yellow(text)
	return set_text_bright_color(GET_YELLOW()) .. text .. GET_RESET()
end

local function text_bright_blue(text)
	return set_text_bright_color(GET_BLUE()) .. text .. GET_RESET()
end

local function text_bright_magenta(text)
	return set_text_bright_color(GET_MAGENTA()) .. text .. GET_RESET()
end

local function text_bright_cyan(text)
	return set_text_bright_color(GET_CYAN()) .. text .. GET_RESET()
end

-- ================================
-- VARIABLES
-- ================================

local is_admin = get_admin()
local active_user = get_user()
local win_nt_ver = format_win_nt(win_major_num, win_minor_num, win_build_num)
local win_info = get_win_info()
local win_icon = get_win_icon(win_major_num, win_build_num)

-- ================================
-- APPEARANCE
-- ================================

local prompt_first_render = true
if clink and clink.onendedit then
	clink.onendedit(function(line)
		local cmd = (line or ""):match("^%s*(%S+)")
		cmd = cmd and cmd:lower() or ""
		prompt_first_render = (cmd == "cls" or cmd == "clear" or cmd == "c")
	end)
end

local prompt_filter = clink.promptfilter(10)
function prompt_filter:filter(prompt)
	local lead_nl = prompt_first_render and "" or "\n"
	local prompt_info = extract_prompt(prompt)
	current.venv = prompt_info.venv
	current.cwd = prompt_info.cwd
	current.dir = prompt_info.dir

	if not win_metadata_fetched and clink.promptcoroutine then
		local fetched_meta = clink.promptcoroutine(refresh_win_metadata)
		if fetched_meta ~= nil then
			win_metadata_fetched = true
			win_major_num = fetched_meta.major or win_major_num
			win_minor_num = fetched_meta.minor or win_minor_num
			win_build_num = fetched_meta.build or win_build_num
			win_display_version = fetched_meta.dv or win_display_version
			win_product_name = fetched_meta.product or win_product_name
			win_nt_ver = format_win_nt(win_major_num, win_minor_num, win_build_num)
			win_info = get_win_info()
			win_icon = get_win_icon(win_major_num, win_build_num)
		end
	end

	local style = os.getenv("PROMPT_STYLE") or "multi"
	if style ~= "multi" and style ~= "multi-mini" and style ~= "single" and style ~= "single-mini" then
		style = "single"
	end

	local nt_segment = ""
	if win_nt_ver and win_nt_ver ~= "" then
		nt_segment = text_bright_blue(" 󰣆 ") .. text_bright_magenta(win_nt_ver)
	end

	local branch_info = clink.promptcoroutine(get_git_branch)
	local active_branch = nil
	local active_dirty = false
	if branch_info ~= nil then
		active_branch = branch_info.branch
		active_dirty = branch_info.is_dirty or false
		current.branch = active_branch
		current.is_dirty = active_dirty
	elseif current.branch ~= nil then
		active_branch = current.branch
		active_dirty = current.is_dirty or false
	end

	local arrow_fn = is_admin and text_bright_red or text_bright_blue
	local dirty_indicator = active_dirty and text_bright_yellow("*") or ""

	if style == "single-mini" then
		local git_single = active_branch and (" " .. text_bright_red("󰊢 ") .. text_bright_magenta(active_branch) .. dirty_indicator) or ""
		prompt = GET_RESET() ..
			text_bright_blue(" ") .. text_bright_magenta("cmd") ..
			" " .. text_bright_yellow(" ") .. text_bright_cyan(prompt_info.dir) ..
			git_single .. " " .. arrow_fn(" ") .. GET_RESET()
		current.prompt = prompt
		return prompt
	end

	if style == "single" then
		local git_single = active_branch and (" " .. text_bright_red("󰊢 ") .. text_bright_magenta(active_branch) .. dirty_indicator) or ""
		prompt = GET_RESET() ..
			text_bright_black("") .. text_bright_blue(win_icon .. " ") .. text_bright_magenta(win_info) .. nt_segment ..
			text_bright_blue("  ") .. text_bright_magenta("cmd") .. text_bright_black(" ") ..
			text_bright_yellow(" ") .. text_bright_cyan(prompt_info.dir) ..
			git_single .. " " .. arrow_fn(" ") .. GET_RESET()
		current.prompt = prompt
		return prompt
	end

	if style == "multi-mini" then
		local root_info = ""
		if is_admin then
			root_info = text_bright_black("─") .. text_bright_red(" ") .. text_bright_magenta("admin") .. text_bright_black("")
		end
		local git_mini = ""
		if active_branch then
			git_mini = text_bright_black("─") .. text_bright_red("󰊢 ") .. text_bright_magenta(active_branch) .. dirty_indicator .. text_bright_black("")
		end
		local mini_l1 = text_bright_black(lead_nl .. "┌─") ..
			text_bright_blue(win_icon .. " ") .. text_bright_magenta(win_info) ..
			text_bright_blue("  ") .. text_bright_magenta("cmd") .. text_bright_black("─") ..
			text_bright_yellow(" ") .. text_bright_cyan(prompt_info.dir) .. text_bright_black("") ..
			root_info .. git_mini
		local mini_l2 = text_bright_black("\n└─") .. arrow_fn(" ")
		prompt = GET_RESET() .. mini_l1 .. mini_l2 .. GET_RESET()
		current.prompt = prompt
		return prompt
	end

	local line1 = text_bright_black(lead_nl .. "") ..
		text_bright_blue(win_icon .. " ") ..
		text_bright_magenta(win_info) ..
		nt_segment ..
		text_bright_blue("  ") ..
		text_bright_magenta("cmd") ..
		text_bright_black("\n")

	local time_str = os.date("%H:%M:%S")
	local date_str = os.date("%d/%m/%y")

	local line2 = text_bright_black("┌──") ..
		text_bright_blue(" ") .. text_bright_green(time_str) .. text_bright_black("─") ..
		text_bright_blue(" ") .. text_bright_green(date_str) .. text_bright_black("─") ..
		text_bright_yellow(" ") .. text_bright_cyan(prompt_info.dir) .. text_bright_black("─ ")

	if is_admin then
		line2 = line2 .. text_bright_black("") .. text_bright_red(" ") .. text_bright_magenta("admin") .. text_bright_black("")
	else
		line2 = line2 .. text_bright_black("") .. text_bright_blue(" ") .. text_bright_green(active_user) .. text_bright_black("")
	end

	if active_branch then
		line2 = line2 .. " " .. text_bright_black("") .. text_bright_red("󰊢 ") .. text_bright_magenta(active_branch) .. dirty_indicator .. text_bright_black("")
	end

	if prompt_info.venv ~= nil then
		line2 = line2 .. " " .. text_bright_black("") .. text_bright_blue(" ") .. text_bright_cyan(prompt_info.venv) .. text_bright_black("")
	end

	local line3 = text_bright_black("\n└─") .. arrow_fn(" ")

	prompt = GET_RESET() .. line1 .. line2 .. line3 .. GET_RESET()
	current.prompt = prompt
	return prompt
end

function prompt_filter:transientfilter(prompt)
	return current.prompt
end

-- ================================
-- SSH KEY RESOLUTION
-- ================================

local function resolve_vault_ssh_key(explicit_key, key_name)
	if explicit_key and explicit_key ~= "" and is_file(explicit_key) then
		return explicit_key
	end
	local candidates = collect_home_candidates(
		nil,
		{
			[[.local\share\vault\keys\ssh\]] .. key_name,
			[[.local\share\vault\keys\]] .. key_name,
			[[.config\vault\keys\ssh\]] .. key_name,
			[[.config\vault\keys\]] .. key_name,
			[[.vault\keys\ssh\]] .. key_name,
			[[.vault\keys\]] .. key_name,
		},
		os.getenv("VAULT_DIR") and { os.getenv("VAULT_DIR") .. [[\keys\ssh\]] .. key_name, os.getenv("VAULT_DIR") .. [[\keys\]] .. key_name } or nil
	)
	return resolve_candidate(candidates, is_file)
end

-- ================================
-- POWERSHELL HELPERS
-- ================================

local function get_pwsh_exe()
	return "pwsh"
end

local function ps_single_quote(value)
	return "'" .. tostring(value):gsub("'", "''") .. "'"
end

local function ps_escape_single_quote(value)
	return tostring(value):gsub("'", "''")
end

local function get_shell_repo_dir()
	local repo_dir = os.getenv("SHELL_REPO_DIR")
	if repo_dir and repo_dir ~= "" then return repo_dir end
	local repo_candidates = collect_home_candidates(
		"SHELL_REPO_DIR",
		{ [[.local\share\shell]], [[.config\shell]], [[.shell]] },
		{ [[C:\Program Files\Shell]] }
	)
	return resolve_candidate(repo_candidates, is_dir)
end

local function get_pwsh_profile_loader()
	local repo_dir = os.getenv("SHELL_REPO_DIR")
	if not repo_dir or repo_dir == "" then
		local repo_candidates = collect_home_candidates(
			"SHELL_REPO_DIR",
			{ [[.local\share\shell]], [[.config\shell]], [[.shell]] },
			{ [[C:\Program Files\Shell]] }
		)
		repo_dir = resolve_candidate(repo_candidates, is_dir)
	end
	local fallback_block = ""
	if repo_dir and repo_dir ~= "" then
		local ps1_path = repo_dir .. [[\target\windows\powershell\profile.ps1]]
		fallback_block = "; if (-not (Get-Command Update-All -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath "
			.. ps_single_quote(ps1_path)
			.. ")) { . "
			.. ps_single_quote(ps1_path)
			.. " }"
	end
	return "if ($PROFILE -and $PROFILE.CurrentUserAllHosts -and (Test-Path -LiteralPath $PROFILE.CurrentUserAllHosts)) { . $PROFILE.CurrentUserAllHosts }; if ($PROFILE -and (Test-Path -LiteralPath $PROFILE)) { . $PROFILE }" .. fallback_block
end

local function parse_first_arg(raw_args)
	local cleaned = trim(raw_args or "")
	if cleaned == "" then return "" end
	if cleaned:sub(1, 1) == '"' then
		local unquoted = cleaned:match('^"([^"]*)"')
		if unquoted then return unquoted end
	end
	return cleaned
end

local function get_pwsh_archive_loader()
	local repo_dir = get_shell_repo_dir()
	local candidates = {}
	if repo_dir and repo_dir ~= "" then
		table.insert(candidates, repo_dir .. [[\target\windows\powershell\lib\archive.ps1]])
	end
	local h = os.getenv("USERPROFILE") or ""
	if h ~= "" then
		table.insert(candidates, h .. [[\.local\share\shell\target\windows\powershell\lib\archive.ps1]])
	end
	for _, c in ipairs(candidates) do
		if exists(c) then
			return ". '" .. ps_escape_single_quote(c) .. "'"
		end
	end
	return get_pwsh_profile_loader()
end

local function build_ps_archive_cmd(ps_func, prefix_args, raw_args)
	local pwsh_exe = get_pwsh_exe()
	local loader = get_pwsh_archive_loader()
	local args = {}
	if prefix_args then
		for _, a in ipairs(prefix_args) do table.insert(args, a) end
	end
	local parsed = split_cmd_args(raw_args or "")
	for _, a in ipairs(parsed) do table.insert(args, a) end
	local arg_parts = {}
	for _, a in ipairs(args) do
		table.insert(arg_parts, "'" .. ps_escape_single_quote(a) .. "'")
	end
	local call_str = ps_func
	if #arg_parts > 0 then call_str = call_str .. " " .. table.concat(arg_parts, " ") end
	local script = "& { " .. loader .. "; " .. call_str .. "; if ($null -ne $global:LASTEXITCODE -and $global:LASTEXITCODE -ne 0) { exit $global:LASTEXITCODE } }"
	return pwsh_exe .. ' -NoProfile -ExecutionPolicy Bypass -Command "' .. script:gsub('"', '\\"') .. '"'
end

local function build_ps_invoke_cmd(ps_func, raw_args)
	local pwsh_exe = get_pwsh_exe()
	local loader = get_pwsh_profile_loader()
	local target_arg = parse_first_arg(raw_args)
	local invocation = ps_func
	if target_arg ~= "" then
		invocation = invocation .. " " .. ps_single_quote(target_arg)
	end
	return pwsh_exe .. [[ -NoProfile -ExecutionPolicy Bypass -Command "& { ]] .. loader .. [[; ]] .. invocation .. [[; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"]]
end

local function split_cmd_args(raw_args)
	local tokens = {}
	local text = trim(raw_args or "")
	if text == "" then return tokens end
	local idx = 1
	local length = #text
	while idx <= length do
		while idx <= length and text:sub(idx, idx):match("%s") do
			idx = idx + 1
		end
		if idx > length then break end
		local buffer = {}
		local in_quote = false
		while idx <= length do
			local ch = text:sub(idx, idx)
			if ch == '"' then
				in_quote = not in_quote
				idx = idx + 1
			elseif not in_quote and ch:match("%s") then
				break
			else
				buffer[#buffer + 1] = ch
				idx = idx + 1
			end
		end
		tokens[#tokens + 1] = table.concat(buffer)
	end
	return tokens
end

local function build_ps_invoke_args_cmd(ps_func, prefix_args, raw_args)
	local pwsh_exe = get_pwsh_exe()
	local loader = get_pwsh_profile_loader()
	local parts = { ps_func }
	if prefix_args then
		for _, arg in ipairs(prefix_args) do
			parts[#parts + 1] = ps_single_quote(arg)
		end
	end
	for _, arg in ipairs(split_cmd_args(raw_args)) do
		parts[#parts + 1] = ps_single_quote(arg)
	end
	local invocation = table.concat(parts, " ")
	return pwsh_exe .. [[ -NoProfile -ExecutionPolicy Bypass -Command "& { ]] .. loader .. [[; ]] .. invocation .. [[; if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { exit $LASTEXITCODE } elseif (-not $?) { exit 1 } }"]]
end

-- ================================
-- EMISSAO E UI SEMANTICA
-- ================================

local function _ui_flag_is(val, a, b, c)
	return val == a or val == b or val == c
end

local function _ui_has_color(stream)
	local no_color = os.getenv("NO_COLOR")
	if no_color and no_color ~= "" then return false end
	if os.getenv("CLICOLOR") == "0" then return false end
	if os.getenv("TERM") == "dumb" then return false end
	if type(os.isatty) == "function" then
		local ok_tty, is_tty = pcall(os.isatty, stream or io.stdout)
		if ok_tty and is_tty == false then return false end
	end
	return true
end

local function _ui_has_icons(stream)
	if not _ui_has_color(stream) then return false end
	local no_icons = os.getenv("NO_ICONS")
	if no_icons and no_icons ~= "" then return false end
	if _ui_flag_is(os.getenv("FORCE_RAW_TTY"), "1", "true", "yes") then return false end
	local flags = { os.getenv("RAW_TTY"), os.getenv("LC_RAW_TTY"), os.getenv("UNIVERSAL_RAW_TTY") }
	for i = 1, 3 do
		if _ui_flag_is(flags[i], "0", "false", "no") then return true end
	end
	for i = 1, 3 do
		if _ui_flag_is(flags[i], "1", "true", "yes") then return false end
	end
	local term = os.getenv("TERM") or ""
	if term == "linux" or term:match("^cons25") or term:match("^wvt25") or term:match("^wsvt") or term:match("^vt%d") then
		return false
	end
	return true
end

local function _ui_emit(color_fn, glyph, plain, msg, is_err)
	local stream = is_err and io.stderr or io.stdout
	local line
	if _ui_has_icons(stream) then
		line = color_fn(glyph .. " ") .. msg
	elseif _ui_has_color(stream) then
		line = color_fn(plain) .. " " .. msg
	else
		line = plain .. " " .. msg
	end
	if is_err then io.stderr:write(line .. "\n") else print(line) end
end

local function _ui_step(msg) _ui_emit(text_cyan, "==>", "==>", msg, false) end
local function _ui_sub(msg)  _ui_emit(text_blue, "  ↳", "  ->", msg, false) end
local function _ui_ok(msg)   _ui_emit(text_green, "  ✔", "  OK", msg, false) end
local function _ui_warn(msg) _ui_emit(text_yellow, "  ▲", "  WARN", msg, true) end
local function _ui_err(msg)  _ui_emit(text_red, "  ✘", "  FAIL", msg, true) end
local function _ui_info(msg) _ui_emit(text_magenta, "  •", "  INFO", msg, false) end
local function _ui_banner(title)
	local sep = string.rep("=", 64)
	if _ui_has_color(io.stdout) then
		print("\n" .. text_cyan(sep) .. "\n  " .. title .. "\n" .. text_cyan(sep) .. "\n")
	else
		print("\n" .. sep .. "\n  " .. title .. "\n" .. sep .. "\n")
	end
end

-- ================================
-- ALIASES
-- ================================

local function get_web_browser_cmd()
	local candidates = { "google-chrome", "google-chrome-stable", "chrome", "brave", "chromium", "msedge", "firefox" }
	for _, browser_name in ipairs(candidates) do
		if has_cmd(browser_name) then return browser_name end
	end
	local program_files = os.getenv("ProgramFiles") or [[C:\Program Files]]
	local program_files_x86 = os.getenv("ProgramFiles(x86)") or [[C:\Program Files (x86)]]
	local local_appdata = os.getenv("LOCALAPPDATA") or ""
	local paths = {
		program_files .. [[\Google\Chrome\Application\chrome.exe]],
		program_files_x86 .. [[\Google\Chrome\Application\chrome.exe]],
		program_files .. [[\BraveSoftware\Brave-Browser\Application\brave.exe]],
		local_appdata .. [[\BraveSoftware\Brave-Browser\Application\brave.exe]],
		program_files_x86 .. [[\Microsoft\Edge\Application\msedge.exe]],
		program_files .. [[\Mozilla Firefox\firefox.exe]],
	}
	for _, browser_path in ipairs(paths) do
		if is_file(browser_path) then return [["]] .. browser_path .. [["]] end
	end
	return "explorer"
end

local pwsh_exe_cmd = get_pwsh_exe()
local web_browser_cmd = get_web_browser_cmd()
local default_editor_cmd = has_cmd("nvim") and [[nvim]]
	or (has_cmd("hx") and [[hx]]
	or (has_cmd("vim") and [[vim]] or [[emacs.exe --no-site-file -nw]]))
local has_rg = has_cmd("rg")
local has_eza = has_cmd("eza")
local has_bat = has_cmd("bat")
local has_fd = has_cmd("fd")
local has_dust = has_cmd("dust")
local has_procs = has_cmd("procs")
local has_btm = has_cmd("btm")
local delta_cmd = has_cmd("delta") and [[delta]]
	or (has_cmd("git-delta") and [[git-delta]] or [[busybox diff --color=auto]])
local msys_target_dir = MSYS_HOME or os.getenv("MSYS2_ROOT") or [[C:\msys64]]

local aliases = {
	-- --------------------------------
	-- MY SHORTCUTS
	-- --------------------------------
	["upget"] = [[winget upgrade --all]],
	["upscp"] = [[scoop update && scoop update --all]],
	["upcho"] = pwsh_exe_cmd .. [[ -NoProfile -Command "Start-Process choco -ArgumentList 'upgrade all -y' -Verb RunAs -Wait"]],
	["upwin"] = pwsh_exe_cmd .. [[ -NoProfile -ExecutionPolicy Bypass -Command "& { if ($PROFILE -and (Test-Path -LiteralPath $PROFILE)) { . $PROFILE }; if (Get-Command Update-Windows -ErrorAction SilentlyContinue) { Update-Windows } else { Get-WindowsUpdate -AcceptAll -Install -IgnoreReboot } }"]],
	["update-windows"] = pwsh_exe_cmd .. [[ -NoProfile -ExecutionPolicy Bypass -Command "& { if ($PROFILE -and (Test-Path -LiteralPath $PROFILE)) { . $PROFILE }; if (Get-Command Update-Windows -ErrorAction SilentlyContinue) { Update-Windows } else { Get-WindowsUpdate -AcceptAll -Install -IgnoreReboot } }"]],
	["vcs-commit"] = [[git commit]],
	["vcs-pull"] = [[git pull]],
	["vcs-push"] = [[git push]],
	["vcs-switch"] = [[git switch]],
	["vcs-branch"] = [[git branch]],
	["gbr"] = [[git branch]],
	["vcs-add"] = [[git add]],
	["vcs-revert"] = [[git revert]],
	["grev"] = [[git revert]],
	["vcs-log"] = [[git log --oneline --graph --decorate]],

	["goto-msys"] = [[cd /d "]] .. msys_target_dir .. [["]],
	["show-msys"] = [[start "" "]] .. msys_target_dir .. [["]],

	["en"] = [[emacs.exe --no-site-file -nw]],
	["enw"] = [[emacs.exe --no-site-file -nw]],
	["emacs-nw"] = [[emacs.exe --no-site-file -nw]],
	["oen"] = [[emacs.exe --no-site-file -nw .]],
	["oenw"] = [[emacs.exe --no-site-file -nw .]],
	["open-emacs-nw"] = [[emacs.exe --no-site-file -nw .]],

	-- --------------------------------
	-- DESKTOP APPLICATIONS & EDITORS
	-- --------------------------------
	["editor"] = default_editor_cmd,
	["e"] = default_editor_cmd,
	["open-helix"] = [[hx]],
	["open-hx"] = [[hx]],
	["oh"] = [[hx]],
	["h"] = [[hx]],
	["open-vlc"] = [[start "" vlc]],
	["ov"] = [[start "" vlc]],
	["open-mpv"] = [[mpv]],
	["om"] = [[mpv]],
	["open-wireshark"] = [[start "" wireshark]],
	["open-shark"] = [[start "" wireshark]],
	["os"] = [[start "" wireshark]],
	["open-firefox"] = [[start "" firefox]],
	["of"] = [[start "" firefox]],
	["open-browser"] = [[start "" ]] .. web_browser_cmd,
	["open-web"] = [[start "" ]] .. web_browser_cmd,
	["ow"] = [[start "" ]] .. web_browser_cmd,
	["open-onlyoffice"] = [[start "" desktopeditors]],
	["oo"] = [[start "" desktopeditors]],
	["open-libreoffice"] = [[start "" soffice]],
	["ol"] = [[start "" soffice]],
	["open-terminal"] = [[start "" wt.exe]],
	["ot"] = [[start "" wt.exe]],
	["open-thunderbird"] = [[start "" thunderbird]],
	["open-mail"] = [[start "" thunderbird]],
	["omail"] = [[start "" thunderbird]],
	["oth"] = [[start "" thunderbird]],

	["open-kate"] = [[start "" kate]],
	["ok"] = [[start "" kate]],
	["open-geany"] = [[start "" geany]],
	["og"] = [[start "" geany]],
	["open-code"] = [[code .]],
	["oc"] = [[code .]],
	["open-codium"] = [[codium .]],
	["ocm"] = [[codium .]],
	["open-antigravity"] = [[antigravity-ide .]],
	["open-ant"] = [[antigravity-ide .]],
	["oa"] = [[antigravity-ide .]],
	["open-zed"] = [[zed .]],
	["oz"] = [[zed .]],
	["ant"] = [[antigravity-ide]],

	-- --------------------------------
	-- GOOGLE ANTIGRAVITY CLI
	-- --------------------------------
	["agy-native"] = [[agy]],
	["agy-wsl"] = [[wsl.exe --cd "%CD%" -- agy]],
	["a"] = [[agy]],
	["aa"] = [[agy --dangerously-skip-permissions]],
	["agy-continue"] = [[agy -c]],
	["agyc"] = [[agy -c]],
	["agyr"] = [[agy -c]],
	["agy-return"] = [[agy -c]],
	["agy-auto"] = [[agy --dangerously-skip-permissions]],
	["agy-danger"] = [[agy --dangerously-skip-permissions]],
	["agya"] = [[agy --dangerously-skip-permissions]],
	["agyd"] = [[agy --dangerously-skip-permissions]],
	["agy-continue-auto"] = [[agy -c --dangerously-skip-permissions]],
	["agy-continue-danger"] = [[agy -c --dangerously-skip-permissions]],
	["agyca"] = [[agy -c --dangerously-skip-permissions]],
	["agycd"] = [[agy -c --dangerously-skip-permissions]],
	["agyra"] = [[agy -c --dangerously-skip-permissions]],
	["agyrd"] = [[agy -c --dangerously-skip-permissions]],
	["agy-return-auto"] = [[agy -c --dangerously-skip-permissions]],
	["agy-return-danger"] = [[agy -c --dangerously-skip-permissions]],

	-- --------------------------------
	-- CONSOLE AND TERMINAL
	-- --------------------------------
	["clear"] = [[cls]],

	-- --------------------------------
	-- FILES AND DIRECTORIES
	-- --------------------------------
	["ls"] = [[busybox ls -F --color=auto]],
	["pwd"] = [[cd]],
	["cd"] = [[cd /d]],
	["cp"] = [[busybox cp -i]],
	["cpr"] = [[busybox cp -r]],
	["mv"] = [[busybox mv -i]],
	["rm"] = [[busybox rm -i]],
	["rmrf"] = [[busybox rm -rf]],
	["mkdir"] = [[md]],
	["cat"] = [[busybox cat]],
	["less"] = [[busybox less -R]],
	["head"] = [[busybox head]],
	["tail"] = [[busybox tail]],
	["touch"] = [[busybox touch]],
	["which"] = [[where]],
	["hist"] = [[doskey /history]],
	["hg"] = [[doskey /history]],
	["z"] = [[zoxide]],
	[".."] = [[cd /d ..]],
	["..."] = [[cd /d ..\..]],
	["...."] = [[cd /d ..\..\..]],
	["~"] = [[cd /d "%USERPROFILE%"]],

	-- --------------------------------
	-- SYSTEM AND PROCESSES
	-- --------------------------------
	["ps"] = [[tasklist]],
	["kill"] = [[taskkill /F /IM]],
	["top"] = [[taskmgr]],
	["htop"] = [[taskmgr]],
	["uname"] = [[ver]],
	["history"] = [[doskey /history]],
	["man"] = [[help]],
	["reboot"] = [[shutdown /r /t 0]],
	["poweroff"] = [[shutdown /s /t 0]],

	-- --------------------------------
	-- DISK UTILS AND INFO
	-- --------------------------------
	["free"] = [[busybox free -m]],
	["who"] = [[quser]],
	["wc"] = [[busybox wc]],
	["diff"] = [[busybox diff --color=auto]],

	-- --------------------------------
	-- SEARCH AND NETWORK
	-- --------------------------------
	["grep"] = [[busybox grep --color=auto]],
	["find"] = [[busybox find]],
	["ifconfig"] = [[ipconfig]],
	["ip"] = [[ipconfig]],
	["ping"] = [[ping -t]],
	["wget"] = [[curl -O]],
	["env"] = [[set]],
	["export"] = [[set]],

	-- --------------------------------
	-- MODERN RUST CLI TOOLS
	-- --------------------------------
	["r"] = has_rg and [[rg --smart-case]] or [[findstr /I]],
	["g"] = has_rg and [[rg --smart-case]] or [[findstr /I]],
	["l"] = has_eza and [[eza --icons=auto --group-directories-first]] or [[busybox ls -F --color=auto]],
	["ll"] = has_eza and [[eza -la --icons=auto --group-directories-first --git]] or [[busybox ls -alF --color=auto]],
	["la"] = has_eza and [[eza -a --icons=auto --group-directories-first]] or [[busybox ls -A --color=auto]],
	["lt"] = has_eza and [[eza --tree --icons=auto --group-directories-first]] or [[tree]],
	["lr"] = has_eza and [[eza -R --icons=auto --group-directories-first]] or [[busybox ls -RF --color=auto]],
	["lar"] = has_eza and [[eza -aR --icons=auto --group-directories-first]] or [[busybox ls -aRF --color=auto]],
	["llr"] = has_eza and [[eza -laR --icons=auto --group-directories-first --git]] or [[busybox ls -laRF --color=auto]],
	["c"] = has_bat and [[bat --paging=never]] or [[busybox cat]],
	["b"] = has_bat and [[bat]] or [[busybox less -R]],
	["f"] = has_fd and [[fd]] or [[busybox find]],
	["ff"] = has_fd and [[fd --hidden --no-ignore]] or [[busybox find]],
	["d"] = has_dust and [[dust]] or [[busybox free -m]],
	["p"] = has_procs and [[procs]] or [[tasklist]],
	["pst"] = has_procs and [[procs --tree]] or [[tasklist]],
	["t"] = has_btm and [[btm]] or [[taskmgr]],
	["delta"] = delta_cmd,

	-- --------------------------------
	-- VERSION CONTROL ALIASES
	-- --------------------------------
	["gs"] = [[git status -sb]],
	["vcs-status"] = [[git status -sb]],
	["gd"] = [[git diff]],
	["vcs-diff"] = [[git diff]],
	["gst"] = [[git status]],
	["gco"] = [[git checkout]],
	["gcb"] = [[git checkout -b]],
	["gsw"] = [[git switch]],
	["gswc"] = [[git switch -c]],
	["gcm"] = [[git commit -m]],
	["gaa"] = [[git add --all]],
	["gl"] = [[git pull]],
	["gp"] = [[git push]],
	["glog"] = [[git log --oneline --decorate --graph -n 20]],
}

local function build_ssh_server_cmd(ip_var, user_var, key_var, default_key_name, extra_args)
	local server_ip = os.getenv(ip_var)
	if not server_ip or server_ip == "" then
		_ui_err(ip_var .. " não definido (configure no Vault ou variável de ambiente).")
		return ""
	end
	local server_user = os.getenv(user_var)
	if not server_user or server_user == "" then
		server_user = "ubuntu"
	end
	local key_path = resolve_vault_ssh_key(os.getenv(key_var), default_key_name)
	local suffix = (extra_args and extra_args ~= "") and (" " .. extra_args) or ""
	if key_path then
		return [[ssh -i "]] .. key_path .. [[" "]] .. server_user .. [[@]] .. server_ip .. [["]] .. suffix
	end
	return [[ssh "]] .. server_user .. [[@]] .. server_ip .. [["]] .. suffix
end

local function cmd_take_dir(raw_args)
	local target_dir = parse_first_arg(raw_args):gsub('"', "")
	if target_dir == "" then
		_ui_err("Uso: take <diretorio>")
		return ""
	end
	return [[(if not exist "]] .. target_dir .. [[" mkdir "]] .. target_dir .. [[") && cd /d "]] .. target_dir .. [["]]
end

local function cmd_cd_git_root()
	local pipe = io.popen([[git rev-parse --show-toplevel 2>nul]])
	local git_root = pipe and pipe:read("*l") or ""
	if pipe then pipe:close() end
	git_root = trim(git_root)
	if git_root == "" then
		_ui_err("Não está dentro de um repositório git.")
		return ""
	end
	return [[cd /d "]] .. git_root:gsub("/", "\\") .. [["]]
end

local function cmd_extract_archive(raw_args)
	return build_ps_archive_cmd("Invoke-ExtractArchive", nil, raw_args)
end

local rewrite_commands = {
	["personal-server"] = function(raw_args)
		return build_ssh_server_cmd("PERSONAL_SERVER_IP", "PERSONAL_SERVER_USER", "PERSONAL_SERVER_KEY", "personal-server.key", raw_args)
	end,
	["venture-server"] = function(raw_args)
		return build_ssh_server_cmd("VENTURE_SERVER_IP", "VENTURE_SERVER_USER", "VENTURE_SERVER_KEY", "venture-server.key", raw_args)
	end,
	["o"] = function(raw_args)
		local t = (raw_args or ""):match("^%s*(.-)%s*$")
		if t == "" then t = "." end
		return 'start "" ' .. t
	end,
	["open-smart"] = function(raw_args)
		local t = (raw_args or ""):match("^%s*(.-)%s*$")
		if t == "" then t = "." end
		return 'start "" ' .. t
	end,
	["open"] = function(raw_args)
		local t = (raw_args or ""):match("^%s*(.-)%s*$")
		if t == "" then t = "." end
		return 'start "" ' .. t
	end,
	["ek"] = function()
		return 'emacsclient -e "(kill-emacs)" >NUL 2>&1 || taskkill /IM emacs.exe /F >NUL 2>&1'
	end,
	["emacs-kill"] = function()
		return 'emacsclient -e "(kill-emacs)" >NUL 2>&1 || taskkill /IM emacs.exe /F >NUL 2>&1'
	end,
	["es"] = function()
		return 'start "" /b runemacs --daemon'
	end,
	["emacs-start"] = function()
		return 'start "" /b runemacs --daemon'
	end,
	["er"] = function()
		return '(emacsclient -e "(kill-emacs)" >NUL 2>&1 || taskkill /IM emacs.exe /F >NUL 2>&1) & start "" /b runemacs --daemon'
	end,
	["emacs-restart"] = function()
		return '(emacsclient -e "(kill-emacs)" >NUL 2>&1 || taskkill /IM emacs.exe /F >NUL 2>&1) & start "" /b runemacs --daemon'
	end,
	["ec"] = function(raw_args)
		local t = (raw_args or ""):match("^%s*(.-)%s*$")
		return 'emacsclient -t -a "" ' .. t
	end,
	["emacs-client"] = function(raw_args)
		local t = (raw_args or ""):match("^%s*(.-)%s*$")
		return 'emacsclient -t -a "" ' .. t
	end,
	["oe"] = function(raw_args)
		local t = (raw_args or ""):match("^%s*(.-)%s*$")
		return 'start "" /b emacsclientw -c -n -a runemacs ' .. t
	end,
	["emacs-open"] = function(raw_args)
		local t = (raw_args or ""):match("^%s*(.-)%s*$")
		return 'start "" /b emacsclientw -c -n -a runemacs ' .. t
	end,
	["open-emacs"] = function(raw_args)
		local t = (raw_args or ""):match("^%s*(.-)%s*$")
		return 'start "" /b emacsclientw -c -n -a runemacs ' .. t
	end,
	["emacs-eshell"] = function(raw_args)
		return build_ps_invoke_args_cmd("Invoke-EmacsEshell", nil, raw_args)
	end,
	["open-eshell"] = function(raw_args)
		return build_ps_invoke_args_cmd("Invoke-EmacsEshell", nil, raw_args)
	end,
	["oes"] = function(raw_args)
		return build_ps_invoke_args_cmd("Invoke-EmacsEshell", nil, raw_args)
	end,
	["esh"] = function(raw_args)
		return build_ps_invoke_args_cmd("Invoke-EmacsEshell", nil, raw_args)
	end,
	["runtime"] = function(raw_args)
		return build_ps_invoke_args_cmd("runtime", nil, raw_args)
	end,
	["runtime-exec"] = function(raw_args)
		return build_ps_invoke_args_cmd("runtime-exec", nil, raw_args)
	end,
	["rt"] = function(raw_args)
		return build_ps_invoke_args_cmd("runtime-exec", nil, raw_args)
	end,
	["agy-container"] = function(raw_args)
		return build_ps_invoke_args_cmd("agy-container", nil, raw_args)
	end,
	["agy-ct"] = function(raw_args)
		return build_ps_invoke_args_cmd("agy-container", nil, raw_args)
	end,
	["path-front"] = function(raw_args)
		local p = parse_first_arg(raw_args):gsub('"', "")
		if p == "" then return "" end
		return [[set "PATH=]] .. p .. [[;%PATH%"]]
	end,
	["path-back"] = function(raw_args)
		local p = parse_first_arg(raw_args):gsub('"', "")
		if p == "" then return "" end
		return [[set "PATH=%PATH%;]] .. p .. [["]]
	end,
	["take"] = cmd_take_dir,
	["take-dir"] = cmd_take_dir,
	["mkcd"] = cmd_take_dir,
	["cdb"] = cmd_cd_git_root,
	["cd-git-root"] = cmd_cd_git_root,
	["extract-archive"] = cmd_extract_archive,
	["extract"] = cmd_extract_archive,
	["x"] = cmd_extract_archive,
	["make-archive"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", nil, raw_args) end,
	["mkar"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", nil, raw_args) end,
	["mkzip"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "zip" }, raw_args) end,
	["mktar"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tar" }, raw_args) end,
	["mktgz"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tgz" }, raw_args) end,
	["mktxz"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "txz" }, raw_args) end,
	["mktbz2"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tbz2" }, raw_args) end,
	["mktzst"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tzst" }, raw_args) end,
	["mktlz4"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tlz4" }, raw_args) end,
	["mktbr"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tbr" }, raw_args) end,
	["mktlz"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tlz" }, raw_args) end,
	["mktlzma"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tlzma" }, raw_args) end,
	["mktlzo"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tlzo" }, raw_args) end,
	["mktZ"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tZ" }, raw_args) end,
	["mktz"] = function(raw_args) return build_ps_archive_cmd("Invoke-MakeArchive", { "-f", "tZ" }, raw_args) end,
	["linux"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "lx" }, raw_args) end,
	["lx"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "lx" }, raw_args) end,
	["freebsd"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "fb" }, raw_args) end,
	["fb"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "fb" }, raw_args) end,
	["openbsd"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "ob" }, raw_args) end,
	["ob"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "ob" }, raw_args) end,
	["netbsd"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "nb" }, raw_args) end,
	["nb"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "nb" }, raw_args) end,
	["illumos"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "ix" }, raw_args) end,
	["ix"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "ix" }, raw_args) end,
	["windows-vm"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "wn" }, raw_args) end,
	["wn"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "wn" }, raw_args) end,
	["virt"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "wn" }, raw_args) end,
	["macos-vm"] = function(raw_args) return build_ps_invoke_args_cmd("macos-vm", nil, raw_args) end,
	["mx"] = function(raw_args) return build_ps_invoke_args_cmd("macos-vm", nil, raw_args) end,
	["android"] = function(raw_args) return build_ps_invoke_args_cmd("android", nil, raw_args) end,
	["ad"] = function(raw_args) return build_ps_invoke_args_cmd("android", nil, raw_args) end,
	["vm"] = function(raw_args) return build_ps_invoke_args_cmd("Invoke-GuestVm", { "vm" }, raw_args) end,
	["vms"] = function(raw_args) return build_ps_invoke_args_cmd("vms", nil, raw_args) end,
	["cntr"] = function(raw_args) return build_ps_invoke_args_cmd("cntr", nil, raw_args) end,
	["container"] = function(raw_args) return build_ps_invoke_args_cmd("container", nil, raw_args) end,
	["fbc"] = function(raw_args) return build_ps_invoke_args_cmd("fbc", nil, raw_args) end,
	["freebsd-container"] = function(raw_args) return build_ps_invoke_args_cmd("freebsd-container", nil, raw_args) end,
	["lxc"] = function(raw_args) return build_ps_invoke_args_cmd("lxc", nil, raw_args) end,
	["linux-container"] = function(raw_args) return build_ps_invoke_args_cmd("linux-container", nil, raw_args) end,
	["ixc"] = function(raw_args) return build_ps_invoke_args_cmd("ixc", nil, raw_args) end,
	["illumos-container"] = function(raw_args) return build_ps_invoke_args_cmd("illumos-container", nil, raw_args) end,
	["restore-point"] = function(raw_args) return build_ps_invoke_args_cmd("restore-point", nil, raw_args) end,
	["rp"] = function(raw_args) return build_ps_invoke_args_cmd("restore-point", nil, raw_args) end,
	["checkpoint"] = function(raw_args) return build_ps_invoke_args_cmd("restore-point", nil, raw_args) end,
	["agy-export"] = function(raw_args) return build_ps_invoke_args_cmd("agy-export", nil, raw_args) end,
	["agy-exp"] = function(raw_args) return build_ps_invoke_args_cmd("agy-export", nil, raw_args) end,
	["agye"] = function(raw_args) return build_ps_invoke_args_cmd("agy-export", nil, raw_args) end,
	["net-heal"] = function(raw_args) return build_ps_invoke_args_cmd("net-heal", nil, raw_args) end,
	["nheal"] = function(raw_args) return build_ps_invoke_args_cmd("net-heal", nil, raw_args) end,
	["wifi-heal"] = function(raw_args) return build_ps_invoke_args_cmd("net-heal", nil, raw_args) end,
	["vault"] = function(raw_args) return build_ps_invoke_args_cmd("vault", nil, raw_args) end,
	["vlt"] = function(raw_args) return build_ps_invoke_args_cmd("vault", nil, raw_args) end,
	["vault-status"] = function(raw_args) return build_ps_invoke_args_cmd("vault-status", nil, raw_args) end,
	["vault-keys"] = function(raw_args) return build_ps_invoke_args_cmd("vault-keys", nil, raw_args) end,
	["vault-lock"] = function(raw_args) return build_ps_invoke_args_cmd("vault-lock", nil, raw_args) end,
	["vault-unlock"] = function(raw_args) return build_ps_invoke_args_cmd("vault-unlock", nil, raw_args) end,
	["vault-ssh-config"] = function(raw_args) return build_ps_invoke_args_cmd("vault-ssh-config", nil, raw_args) end,
	["vault-audit"] = function(raw_args) return build_ps_invoke_args_cmd("vault-audit", nil, raw_args) end,
	["vault-backup"] = function(raw_args) return build_ps_invoke_args_cmd("vault-backup", nil, raw_args) end,
	["vault-age-encrypt"] = function(raw_args) return build_ps_invoke_args_cmd("vault-age-encrypt", nil, raw_args) end,
	["vault-age-decrypt"] = function(raw_args) return build_ps_invoke_args_cmd("vault-age-decrypt", nil, raw_args) end,
	["vault-age-keygen"] = function(raw_args) return build_ps_invoke_args_cmd("vault-age-keygen", nil, raw_args) end,
	["agy"] = function(raw_args) return build_ps_invoke_args_cmd("agy", nil, raw_args) end,
	["agy-native"] = function(raw_args) return raw_args ~= "" and ("agy " .. raw_args) or "agy" end,
	["agy-wsl"] = function(raw_args)
		local cd = os.getenv("CD") or "."
		return 'wsl.exe --cd "' .. cd .. '" -- agy' .. (raw_args ~= "" and (" " .. raw_args) or "")
	end,
}

for alias_name, _ in pairs(aliases) do
	local alias_parser = clink.arg.new_parser()
	clink.arg.register_parser(alias_name, alias_parser)
end

for cmd_name, _ in pairs(rewrite_commands) do
	local rewrite_parser = clink.arg.new_parser()
	clink.arg.register_parser(cmd_name, rewrite_parser)
end

local function filter_alias(text)
	local cmd_name, raw_args = text:match("^%s*(%S+)(.*)")
	if not cmd_name then
		return nil
	end
	if rewrite_commands[cmd_name] then
		return rewrite_commands[cmd_name](trim(raw_args or "")), false
	end
	if aliases[cmd_name] then
		return aliases[cmd_name] .. (raw_args or ""), false
	end
	return nil
end

if clink.onfilterinput then
	clink.onfilterinput(filter_alias)
end

-- ================================
-- LUA COMMAND
-- ================================

local lua_commands = {
	["lc"] = true,
	["lua"] = true,
}

local lua_parser = clink.arg.new_parser()
for cmd_name, _ in pairs(lua_commands) do
	clink.arg.register_parser(cmd_name, lua_parser)
end

local function run_lua_logic(code)
	local handle = io.open(code, "r")
	if handle then
		handle:close()
		dofile(code)
		return
	end

	local func, err = load("return " .. code)
	if not func then
		func, err = load(code)
	end

	if func then
		local success, result = pcall(func)
		if success then
			if result ~= nil then
				print(result)
			end
		else
			print("[LuaCMD]: Erro de Execução Lua: " .. tostring(result))
		end
	else
		print("[LuaCMD]: Erro de Sintaxe: " .. tostring(err))
	end
end

local function filter_lua_cmd(text)
	local cmd_name, raw_args = text:match("^%s*(%S+)%s+(.*)")
	if not cmd_name then
		cmd_name = text:match("^%s*(%S+)%s*$")
		raw_args = ""
	end

	if cmd_name and lua_commands[cmd_name] then
		if #raw_args > 0 then
			run_lua_logic(raw_args)
		else
			print("[LuaCMD]: Digite um codigo ou arquivo para executar.")
		end
		return "", false
	end
	return nil
end

if clink.onfilterinput then
	clink.onfilterinput(filter_lua_cmd)
end

-- ================================
-- COMMAND DISPATCH / LAZY LOAD
-- ================================

local updater_cmd_names = {
	["upstp"] = true,
	["upsetup"] = true,
	["update-setup"] = true,
	["setup"] = true,
	["upgit"] = true,
	["plgit"] = true,
	["pull-git"] = true,
	["update-git"] = true,
	["psgit"] = true,
	["push-git"] = true,
	["sync-extensions"] = true,
	["update-extensions"] = true,
	["upext"] = true,
	["uped"] = true,
	["update-editors"] = true,
	["uprc"] = true,
	["upprofile"] = true,
	["update-profile"] = true,
	["sync-profile"] = true,
	["upvt"] = true,
	["update-vault"] = true,
	["vault-perms"] = true,
	["upsh"] = true,
	["update-shell"] = true,
	["upsys"] = true,
	["update-system"] = true,
	["upagy"] = true,
	["update-agy"] = true,
	["upnpm"] = true,
	["update-npm"] = true,
	["update-pnpm"] = true,
	["uppnpm"] = true,
	["update-bun"] = true,
	["upbun"] = true,
	["update-deno"] = true,
	["updeno"] = true,
	["update-uv"] = true,
	["upuv"] = true,
	["update-pipx"] = true,
	["uppipx"] = true,
	["update-rustup"] = true,
	["uprust"] = true,
	["update-cargo"] = true,
	["upcargo"] = true,
	["update-go"] = true,
	["upgo"] = true,
	["update-zig"] = true,
	["upzig"] = true,
	["update-gem"] = true,
	["upgem"] = true,
	["update-composer"] = true,
	["upcomposer"] = true,
	["update-mise"] = true,
	["upmise"] = true,
	["uprustup"] = true,
	["uptls"] = true,
	["update-tools"] = true,
	["uppm"] = true,
	["update-packages"] = true,
	["upenv"] = true,
	["update-environment"] = true,
	["upwsl"] = true,
	["update-wsl"] = true,
	["upall"] = true,
	["update-all"] = true,
	["u"] = true,
	["update-emacs-modes"] = true,
	["upmodes"] = true,
	["reinstall-shell"] = true,
	["resh"] = true,
	["bench-shell"] = true,
	["bsh"] = true,
	["shell-bench"] = true,
	["clean-cache"] = true,
	["ccache"] = true,
	["cleancache"] = true,
	["update-wifi"] = true,
	["upwf"] = true,
	["update-network"] = true,
	["upnet"] = true,
	["net-switch"] = true,
	["net-use"] = true,
	["nsw"] = true,
	["netsw"] = true,
	["nuse"] = true,
	["use-usb"] = true,
	["sw-usb"] = true,
	["use-eth"] = true,
	["sw-eth"] = true,
	["use-wifi"] = true,
	["sw-wifi"] = true,
	["use-auto"] = true,
	["sw-auto"] = true,
	["clean-system"] = true,
	["clear-system"] = true,
	["cleansys"] = true,
	["clearsys"] = true,
	["sysclean"] = true,
	["syscls"] = true,
}

local function resolve_cmd_lib(name)
	local src = debug and debug.getinfo and debug.getinfo(1, "S").source or ""
	if src:sub(1, 1) == "@" then
		local dir = src:sub(2):match("^(.*)[\\/][^\\/]+$")
		if dir and dir ~= "" then
			local cand = dir .. "\\lib\\" .. name
			if is_file(cand) then return cand end
		end
	end
	local repo = os.getenv("SHELL_REPO_DIR") or ""
	if repo ~= "" then
		local cand = repo .. "\\target\\windows\\cmd\\lib\\" .. name
		if is_file(cand) then return cand end
	end
	local h = os.getenv("USERPROFILE") or ""
	if h ~= "" then
		local cand = h .. "\\.local\\share\\shell\\target\\windows\\cmd\\lib\\" .. name
		if is_file(cand) then return cand end
	end
	return nil
end

local _updater_commands_cache = nil
local function load_updater_commands()
	if _updater_commands_cache then return _updater_commands_cache end
	local lib_path = resolve_cmd_lib("update.lua")
	if not lib_path then
		_ui_err("Modulo CMD/Clink nao encontrado: lib\\update.lua")
		return {}
	end
	local env = setmetatable({
		_ui_banner = _ui_banner,
		_ui_err = _ui_err,
		_ui_info = _ui_info,
		_ui_ok = _ui_ok,
		_ui_step = _ui_step,
		_ui_sub = _ui_sub,
		_ui_warn = _ui_warn,
		build_ps_invoke_args_cmd = build_ps_invoke_args_cmd,
		collect_home_candidates = collect_home_candidates,
		get_bash_cmd = get_bash_cmd,
		get_home_dir = get_home_dir,
		get_pwsh_exe = get_pwsh_exe,
		get_user = get_user,
		exists = exists,
		get_win_cache_path = get_win_cache_path,
		has_cmd = has_cmd,
		home_dir = get_home_dir(),
		is_dir = is_dir,
		is_file = is_file,
		is_git_repo = is_git_repo,
		ps_single_quote = ps_single_quote,
		resolve_candidate = resolve_candidate,
		split_cmd_args = split_cmd_args,
		to_unix_path = to_unix_path,
		trim = trim,
	}, { __index = _G })
	local chunk, err = loadfile(lib_path, "t", env)
	if not chunk then
		_ui_err("Falha ao carregar lib\\update.lua: " .. tostring(err))
		return {}
	end
	_updater_commands_cache = chunk() or {}
	return _updater_commands_cache
end

local updater_parser = clink.arg.new_parser()
for cmd_name, _ in pairs(updater_cmd_names) do
	clink.arg.register_parser(cmd_name, updater_parser)
end

local function filter_updater_cmd(text)
	local cmd_name, raw_args = text:match("^%s*(%S+)%s*(.*)")
	if cmd_name and updater_cmd_names[cmd_name] then
		local cmds = load_updater_commands()
		if cmds[cmd_name] then
			cmds[cmd_name](raw_args)
			return "", false
		end
	end
	return nil
end
if clink.onfilterinput then
	clink.onfilterinput(filter_updater_cmd)
end

if clink and clink.argmatcher then
	local has_carapace = false
	local car_bin = nil
	local path_env = os.getenv("PATH") or ""
	for dir in path_env:gmatch("[^;]+") do
		local clean_dir = dir:gsub('^"(.*)"$', "%1"):gsub("[\\/]+$", "")
		if clean_dir ~= "" then
			local cand = clean_dir .. "\\carapace.exe"
			local f = io.open(cand, "rb")
			if f then
				f:close()
				car_bin = cand
				break
			end
		end
	end
	if car_bin then
		has_carapace = true
		local cache_root = os.getenv("LOCALAPPDATA")
		if cache_root and cache_root ~= "" then
			cache_root = cache_root .. "\\shell"
		else
			local up = os.getenv("USERPROFILE") or os.getenv("HOME") or ""
			cache_root = up .. "\\.cache\\shell"
		end
		local car_cache = cache_root .. "\\carapace_clink.lua"
		local car_stamp = car_cache .. ".stamp"
		local expected_stamp = car_bin
		if os.stat then
			local st = os.stat(car_bin)
			if st then
				expected_stamp = car_bin .. "|" .. tostring(st.size or 0) .. "|" .. tostring(st.mtime or 0)
			end
		end
		local cache_valid = false
		local sf = io.open(car_stamp, "r")
		if sf then
			local saved = sf:read("*l") or ""
			sf:close()
			if saved == expected_stamp then
				local cf = io.open(car_cache, "r")
				if cf then
					cf:close()
					cache_valid = true
				end
			end
		end
		if not cache_valid then
			local init_pipe = io.popen('"' .. car_bin .. '" _carapace cmd-clink 2>nul', "r")
			if init_pipe then
				local chunk_src = init_pipe:read("*a")
				init_pipe:close()
				if chunk_src and chunk_src ~= "" then
					if os.mkdir then os.mkdir(cache_root) end
					local wf = io.open(car_cache, "w")
					if wf then
						wf:write(chunk_src)
						wf:close()
						local ws = io.open(car_stamp, "w")
						if ws then
							ws:write(expected_stamp)
							ws:close()
						end
						cache_valid = true
					else
						local fn = load(chunk_src)
						if fn then pcall(fn) end
					end
				end
			end
		end
		if cache_valid then
			local fn = loadfile(car_cache)
			if fn then pcall(fn) end
		end
	end
	if not has_carapace then
		local function gh_complete_cb(_, _, line_state)
			local args = {}
			local count = line_state:getwordcount()
			for i = 2, count do
				local w = line_state:getword(i) or ""
				table.insert(args, '"' .. w:gsub('"', '\\"') .. '"')
			end
			if count < 2 then
				table.insert(args, '""')
			end
			local cmd = 'gh __complete ' .. table.concat(args, " ") .. ' 2>nul'
			local pipe = io.popen(cmd, "r")
			if not pipe then return {} end
			local matches = {}
			for line in pipe:lines() do
				if line ~= "" and line:sub(1, 1) ~= ":" then
					local val, desc = line:match("^([^\t]+)\t?(.*)$")
					if val and val ~= "" then
						table.insert(matches, { match = val, description = desc or "", type = "arg" })
					end
				end
			end
			pipe:close()
			return matches
		end
		clink.argmatcher("gh"):addarg({ fromhistory = false, nosort = true, gh_complete_cb }):loop(1)
	end
	local _ushell_lua_repo = os.getenv("SHELL_REPO_DIR") or ""
	if _ushell_lua_repo == "" then
		local _i = debug and debug.getinfo and debug.getinfo(1, "S")
		local _sp = (_i and _i.source and _i.source:gsub("^@", "")) or ""
		local _sd = _sp:match("^(.*)[\\/][^\\/]+$")
		if _sd then _ushell_lua_repo = _sd .. "\\..\\..\\.." end
	end
	if _ushell_lua_repo ~= "" then
		local _ushell_comp = _ushell_lua_repo .. "\\completions\\cmd\\universal-shell.lua"
		local _fh = io.open(_ushell_comp, "r")
		if _fh then
			_fh:close()
			pcall(dofile, _ushell_comp)
		end
	end
end

if settings and settings.set then
	settings.set("autosuggest.enable", true)
	settings.set("autosuggest.strategy", "history,completion")
	settings.set("match.preview", true)
end
