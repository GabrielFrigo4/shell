local function _has_flag(flags, short_f, long_f)
	for _, tok in ipairs(split_cmd_args(flags or "")) do
		if (short_f and tok == short_f) or (long_f and tok == long_f) then
			return true
		end
	end
	return false
end

-- ----------------------------------------------------------------
-- Module: CMD/Clink Ecosystem & System Updaters (Lazy-Loaded)
-- ----------------------------------------------------------------

-- ================================
-- UPDATE COMMANDS ECOSYSTEM
-- ================================

local function is_prod_repo(dir_path)
	if not dir_path or dir_path == "" then return false end
	local norm = dir_path:gsub("/", "\\"):gsub("\\+$", ""):lower()
	if norm == [[c:\program files\shell]] then return true end
	local bases = {}
	local function add_base(b)
		if b and b ~= "" then
			table.insert(bases, b:gsub("/", "\\"):gsub("\\+$", ""):lower())
		end
	end
	add_base(get_home_dir())
	add_base(os.getenv("USERPROFILE"))
	add_base(MSYS_HOME)
	local rels = {
		[[\.local\share\profile]], [[\.local\share\shell]], [[\.local\share\setup]], [[\.local\share\vault]],
		[[\.config\profile]], [[\.config\shell]], [[\.config\setup]], [[\.config\vault]],
		[[\.config\nvim]], [[\.config\helix]], [[\.config\emacs]],
		[[\.profile]], [[\.shell]], [[\.setup]], [[\.vault]], [[\.emacs.d]], [[\.vim]], [[\vimfiles]],
		[[\appdata\roaming\helix]], [[\appdata\roaming\.emacs.d]], [[\appdata\local\nvim]],
	}
	for _, base in ipairs(bases) do
		for _, rel in ipairs(rels) do
			if norm == (base .. rel) then return true end
		end
	end
	return false
end

local function git_pull_resilient(dir_path, clean_prod)
	if not is_git_repo(dir_path) then return false end
	local function exec_ok(r) return r == true or r == 0 end
	local function git_run(args)
		local p = io.popen([[set "GIT_TERMINAL_PROMPT=0" && git -C "]] .. dir_path .. [[" ]] .. args .. [[ 2>&1]])
		if not p then return false, "" end
		local out = p:read("*a") or ""
		local ok = p:close()
		return exec_ok(ok), out
	end
	local num_pipe = io.popen([[git -C "]] .. dir_path .. [[" diff --numstat 2>nul]])
	if num_pipe then
		for line in num_pipe:lines() do
			local a, d, f = line:match("^(%d+)\t(%d+)\t(.+)$")
			if a == "0" and d == "0" and f and f ~= "" then
				os.execute([[git -C "]] .. dir_path .. [[" checkout -- "]] .. f .. [[" >nul 2>nul]])
			end
		end
		num_pipe:close()
	end
	local has_stash = false
	local st_pipe = io.popen([[git -C "]] .. dir_path .. [[" status --porcelain --ignore-submodules=all 2>nul]])
	local st_out = st_pipe and st_pipe:read("*a") or ""
	if st_pipe then st_pipe:close() end
	if st_out:match("%S") then
		local b_pipe = io.popen([[git -C "]] .. dir_path .. [[" rev-parse -q --verify refs/stash 2>nul]])
		local stash_before = b_pipe and trim(b_pipe:read("*a") or "") or ""
		if b_pipe then b_pipe:close() end
		_ui_warn("Alterações locais ou arquivos novos detectados em " .. dir_path .. ".")
		_ui_sub("Criando auto-stash defensivo antes da sincronização...")
		os.execute([[git -C "]] .. dir_path .. [[" stash push -u -m "autostash-before-update-]] .. tostring(os.time()) .. [[" >nul 2>nul]])
		local a_pipe = io.popen([[git -C "]] .. dir_path .. [[" rev-parse -q --verify refs/stash 2>nul]])
		local stash_after = a_pipe and trim(a_pipe:read("*a") or "") or ""
		if a_pipe then a_pipe:close() end
		if stash_after ~= "" and stash_after ~= stash_before then
			has_stash = true
		end
	end
	local gm = io.open(dir_path .. "/.gitmodules", "r")
	if gm then
		gm:close()
		local stale_subs = {}
		local sm_pipe = io.popen([[git -C "]] .. dir_path .. [[" diff --raw --ignore-submodules=dirty 2>nul]])
		if sm_pipe then
			for line in sm_pipe:lines() do
				local path = line:match("^:160000 160000 %S+ %S+ %S+\t(.+)$")
				if path and path ~= "" then
					table.insert(stale_subs, path)
				end
			end
			sm_pipe:close()
		end
		if #stale_subs > 0 then
			_ui_warn("Ponteiros de submódulo desatualizados em " .. dir_path .. " (" .. table.concat(stale_subs, ", ") .. "): faça commit/push no superprojeto.")
		end
	end
	local br_pipe = io.popen([[git -C "]] .. dir_path .. [[" branch --show-current 2>nul]])
	local current_branch = br_pipe and trim(br_pipe:read("*a") or "") or ""
	if br_pipe then br_pipe:close() end

	local pull_ok, git_err = git_run("fetch")
	if pull_ok then
		git_err = ""
		if current_branch ~= "" then
			local up_pipe = io.popen([[git -C "]] .. dir_path .. [[" rev-parse --abbrev-ref --symbolic-full-name @{u} 2>nul]])
			local upstream = up_pipe and trim(up_pipe:read("*a") or "") or ""
			if up_pipe then up_pipe:close() end
			if upstream ~= "" then
				pull_ok, git_err = git_run([[merge --ff-only "]] .. upstream .. [["]])
				if not pull_ok then
					pull_ok, git_err = git_run([[rebase "]] .. upstream .. [["]])
					if not pull_ok then
						os.execute([[git -C "]] .. dir_path .. [[" rebase --abort >nul 2>nul]])
						pull_ok, git_err = git_run([[merge --no-edit "]] .. upstream .. [["]])
						if not pull_ok then
							os.execute([[git -C "]] .. dir_path .. [[" merge --abort >nul 2>nul]])
						end
					end
				end
			else
				pull_ok = false
				git_err = "Branch '" .. current_branch .. "' sem upstream configurado."
			end
		end
	end
	if pull_ok then
		if has_stash then
			if clean_prod then
				_ui_warn("Alterações anômalas em produção isoladas em 'git stash list' (Zero-Dirty preservado).")
			elseif not exec_ok(os.execute([[git -C "]] .. dir_path .. [[" stash pop >nul 2>nul]])) then
				os.execute([[git -C "]] .. dir_path .. [[" reset --merge >nul 2>nul]])
				_ui_warn("Conflito detectado ao restaurar alterações locais em " .. dir_path .. ".")
				_ui_info("Sua versão local foi preservada com segurança em 'git stash list'.")
			end
		end
		local gm_f = io.open(dir_path .. [[\.gitmodules]], "r")
		if gm_f then
			gm_f:close()
			local stale_p = io.popen([[git -C "]] .. dir_path .. [[" diff --raw --ignore-submodules=dirty 2>nul]])
			local stale_out = stale_p and stale_p:read("*a") or ""
			if stale_p then stale_p:close() end
			if not stale_out:match(":160000 160000 ") then
				os.execute([[git -C "]] .. dir_path .. [[" submodule update --init --recursive >nul 2>nul]])
			end
		end
		return true
	end
	_ui_err("Falha na sincronização Git de " .. dir_path .. ".")
	local err_count = 0
	for line in (git_err or ""):gmatch("[^\r\n]+") do
		local trimmed = trim(line)
		if trimmed ~= "" then
			err_count = err_count + 1
			if err_count <= 6 then
				_ui_warn(trimmed)
			end
		end
	end
	return false
end

local function cmd_upgit(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: upgit [diretório] [opções] (alias: plgit, pull-git)")
		print("")
		print("Localiza e atualiza repositórios Git recursivamente com proteção resiliente.")
		print("")
		print("Opções:")
		print("  -s, --status    Audita status de branches, commits divergentes e alterações")
		print("  -n, --dry-run   Simula a sincronização sem efetuar git pull")
		print("  -h, --help      Exibe esta ajuda")
		return
	end
	local is_status = _has_flag(flags, "-s", "--status")
	local is_dry = _has_flag(flags, "-n", "--dry-run")
	local root_dir = "."
	for word in flags:gmatch("%S+") do
		if not word:match("^%-") then
			root_dir = word
			break
		end
	end

	local action_title = is_status and "Auditando status de" or (is_dry and "Simulando atualização de" or "Buscando e atualizando")
	_ui_step(action_title .. " repositórios Git em: " .. root_dir)
	print("")

	local pipe = io.popen([[for /r "]] .. root_dir .. [[" %d in (.) do @if exist "%d\.git" echo %~fd]])
	if not pipe then
		_ui_err("Falha ao iniciar varredura Git.")
		return
	end

	local seen = {}
	local repos = {}
	for line in pipe:lines() do
		local repo_path = trim(line)
		local lower_path = repo_path:lower()
		if repo_path ~= "" and not lower_path:find([[\.git\]], 1, true) and not seen[lower_path] and is_git_repo(repo_path) then
			seen[lower_path] = true
			table.insert(repos, repo_path)
		end
	end
	pipe:close()

	local function path_depth(target_path)
		local _, count = target_path:gsub([[\]], "")
		return count
	end

	table.sort(repos, function(left, right)
		return path_depth(left) < path_depth(right)
	end)

	if #repos == 0 then
		_ui_info("Nenhum repositório Git encontrado em " .. root_dir .. " (profundidade máxima de busca).")
		return
	end

	local git_fails = 0
	for _, repo_path in ipairs(repos) do
		local branch_pipe = io.popen([[git -C "]] .. repo_path .. [[" branch --show-current 2>nul]])
		local branch = branch_pipe and branch_pipe:read("*l") or ""
		if branch_pipe then branch_pipe:close() end
		local branch_label = (branch and branch ~= "") and branch or "detached"

		if is_status then
			local status_pipe = io.popen([[git -C "]] .. repo_path .. [[" status -s 2>nul]])
			local status_out = status_pipe and status_pipe:read("*a") or ""
			if status_pipe then status_pipe:close() end

			local cherry_pipe = io.popen([[git -C "]] .. repo_path .. [[" cherry -v 2>nul]])
			local unpushed = cherry_pipe and cherry_pipe:read("*a") or ""
			if cherry_pipe then cherry_pipe:close() end

			if (status_out and trim(status_out) ~= "") or (unpushed and trim(unpushed) ~= "") then
				_ui_warn(repo_path .. " [" .. branch_label .. "]: divergências detectadas")
				if unpushed and trim(unpushed) ~= "" then
					_ui_sub("Commits pendentes de push")
				end
				if status_out and trim(status_out) ~= "" then
					print("  \x1b[90m" .. trim(status_out) .. "\x1b[0m")
				end
			else
				_ui_ok(repo_path .. " [" .. branch_label .. "]: sincronizado e limpo")
			end
		elseif is_dry then
			_ui_sub("[DRY-RUN PULL] " .. repo_path .. " [" .. branch_label .. "]")
		else
			_ui_sub("Atualizando " .. repo_path .. "...")
			if not git_pull_resilient(repo_path, is_prod_repo(repo_path)) then
				git_fails = git_fails + 1
			end
		end
	end
	print("")
	if git_fails > 0 then
		_ui_err("Operação Git concluída com " .. git_fails .. " falha(s)!")
	else
		_ui_ok("Operação Git concluída!")
	end
end

local function cmd_psgit(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: psgit [diretório] [opções] (alias: push-git)")
		print("")
		print("Localiza repositórios Git recursivamente e envia commits pendentes upstream.")
		print("")
		print("Opções:")
		print("  -s, --status    Audita commits locais pendentes de envio (cherry -v)")
		print("  -n, --dry-run   Simula o push sem enviar commits")
		print("  -h, --help      Exibe esta ajuda")
		return
	end
	local is_status = _has_flag(flags, "-s", "--status")
	local is_dry = _has_flag(flags, "-n", "--dry-run")
	local root_dir = "."
	for word in flags:gmatch("%S+") do
		if not word:match("^%-") then
			root_dir = word
			break
		end
	end

	local action_title = is_status and "Auditando commits pendentes em" or (is_dry and "Simulando push de" or "Buscando e enviando")
	_ui_step(action_title .. " repositórios Git em: " .. root_dir)
	print("")

	local pipe = io.popen([[for /r "]] .. root_dir .. [[" %d in (.) do @if exist "%d\.git" echo %~fd]])
	if not pipe then
		_ui_err("Falha ao iniciar varredura Git.")
		return
	end

	local seen = {}
	local repos = {}
	for line in pipe:lines() do
		local repo_path = trim(line)
		local lower_path = repo_path:lower()
		if repo_path ~= "" and not lower_path:find([[\.git\]], 1, true) and not seen[lower_path] and is_git_repo(repo_path) then
			seen[lower_path] = true
			table.insert(repos, repo_path)
		end
	end
	pipe:close()

	local function path_depth(target_path)
		local _, count = target_path:gsub([[\]], "")
		return count
	end

	table.sort(repos, function(left, right)
		return path_depth(left) > path_depth(right)
	end)

	if #repos == 0 then
		_ui_info("Nenhum repositório Git encontrado em " .. root_dir .. ".")
		return
	end

	local git_fails = 0
	for _, repo_path in ipairs(repos) do
		local check_pipe = io.popen([[git -C "]] .. repo_path .. [[" cherry -v 2>nul]])
		local unpushed = check_pipe and check_pipe:read("*a") or ""
		if check_pipe then check_pipe:close() end

		local branch_pipe = io.popen([[git -C "]] .. repo_path .. [[" branch --show-current 2>nul]])
		local branch = branch_pipe and branch_pipe:read("*l") or ""
		if branch_pipe then branch_pipe:close() end
		local branch_label = (branch and branch ~= "") and branch or "detached"

		if trim(unpushed) ~= "" then
			if is_status then
				_ui_warn(repo_path .. " [" .. branch_label .. "]: commits pendentes de envio")
				print("  \x1b[1;33m" .. trim(unpushed) .. "\x1b[0m")
			elseif is_dry then
				_ui_sub("[DRY-RUN PUSH] " .. repo_path .. " [" .. branch_label .. "]")
			else
				_ui_sub("Enviando " .. repo_path .. " [" .. branch_label .. "]...")
				local ok = os.execute([[git -C "]] .. repo_path .. [[" push]])
				if ok == 0 or ok == true then
					_ui_ok(repo_path .. ": push concluído com sucesso!")
				else
					_ui_err(repo_path .. ": falha no push.")
				end
			end
		else
			if is_status then
				_ui_ok(repo_path .. " [" .. branch_label .. "]: nada a enviar")
			else
				_ui_ok(repo_path .. ": já atualizado com o remote.")
			end
		end
	end
	print("")
	_ui_ok("Operação Push Git concluída!")
end

local function cmd_sync_extensions(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: sync-extensions [opções] (alias: upext, update-extensions)")
		print("")
		print("Sincroniza extensões declarativas de IDE (VS Code, VSCodium, Antigravity).")
		print("")
		print("Opções:")
		print("  -s, --status    Audita extensões declaradas no manifesto")
		print("  -n, --dry-run   Simula a sincronização sem modificar o ambiente")
		print("  -h, --help      Exibe esta ajuda")
		return
	end
	_ui_step("Sincronizando extensões de IDE declarativas...")
	local home_dir = get_home_dir()
	local candidates = collect_home_candidates(
		"PROFILE_DIR",
		{ [[.local\share\profile]], [[.config\profile]], [[.profile]] },
		home_dir ~= "" and { home_dir .. [[\OneDrive\Documentos\Profile]], home_dir .. [[\Documents\Profile]] } or nil
	)
	local target_dir = resolve_candidate(candidates, function(dir_path)
		return is_file(dir_path .. [[\profile.sh]])
	end)

	if target_dir then
		local bash_cmd = get_bash_cmd()
		if bash_cmd then
			local unix_target = to_unix_path(target_dir)
			local mapped_flags = flags
				:gsub("%-%-status", "status")
				:gsub("(^|%s)%-s(%s|$)", "%1status%2")
			local safe_flags = trim(mapped_flags):gsub('"', '\\"')
			os.execute(bash_cmd .. [[ -c "MSYS=winsymlinks:nativestrict ']] .. unix_target .. [[/profile.sh' extensions ]] .. safe_flags .. [["]])
		else
			_ui_warn("Ambiente MSYS2/Bash não detectado no PATH.")
		end
	else
		_ui_info("Repositório do Profile não encontrado.")
	end
end

local function ensure_vim_junction(vimfiles_dir, is_status, is_dry)
	if not vimfiles_dir or vimfiles_dir == "" or not is_dir(vimfiles_dir) then return end

	local seen = {}
	local dests = {}
	local function add_dest(parent_dir)
		if not parent_dir or parent_dir == "" or not is_dir(parent_dir) then return end
		local clean_parent = parent_dir:gsub("/", "\\"):gsub("\\+$", "")
		local dst = clean_parent .. [[\.vim]]
		local key = dst:lower()
		if not seen[key] then
			seen[key] = true
			table.insert(dests, dst)
		end
	end

	add_dest(os.getenv("HOME"))
	add_dest(os.getenv("USERPROFILE"))
	if MSYS_HOME and is_dir(MSYS_HOME) then
		add_dest(MSYS_HOME)
	end
	if #dests == 0 then return end

	local pwsh_exe = get_pwsh_exe()
	local mode = is_status and "status" or (is_dry and "dry-run" or "update")
	local quoted_src = ps_single_quote(vimfiles_dir)
	local quoted_mode = ps_single_quote(mode)

	for _, dst in ipairs(dests) do
		local quoted_dst = ps_single_quote(dst)
		local ps_body = "$d=" .. quoted_dst
			.. ";$s=[System.IO.Path]::GetFullPath(" .. quoted_src .. ").TrimEnd([char[]]'\\/')"
			.. ";$a=" .. quoted_mode
			.. ";$i=Get-Item -LiteralPath $d -Force -ErrorAction SilentlyContinue"
			.. ";$rp=$false;$dirRp=$false"
			.. ";if($null -ne $i){$rp=($i.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0;$dirRp=$i.PSIsContainer -or (($i.Attributes -band [System.IO.FileAttributes]::Directory) -ne 0)}"
			.. "else{try{$at=[System.IO.File]::GetAttributes($d);if(($at -band [System.IO.FileAttributes]::ReparsePoint) -ne 0){$rp=$true;$dirRp=($at -band [System.IO.FileAttributes]::Directory) -ne 0}}catch{}}"
			.. ";if($rp){$t=$null;if(($null -ne $i) -and $i.PSObject.Properties['Target'] -and $i.Target){$t=@($i.Target)[0]}elseif(($null -ne $i) -and $i.PSObject.Properties['LinkTarget'] -and $i.LinkTarget){$t=$i.LinkTarget}"
			.. ";$ok=$false;if($t){if($t.StartsWith('\\\\?\\') -or $t.StartsWith('\\??\\')){$t=$t.Substring(4)}"
			.. ";if(-not [System.IO.Path]::IsPathRooted($t)){$t=[System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($d),$t)}"
			.. ";try{$ft=[System.IO.Path]::GetFullPath($t).TrimEnd([char[]]'\\/');if([string]::Equals($ft,$s,[System.StringComparison]::OrdinalIgnoreCase) -and [System.IO.Directory]::Exists($d)){$ok=$true}}catch{}}"
			.. ";if($ok){'OK';exit 0}"
			.. ";if($a -eq 'update'){try{if($dirRp){[System.IO.Directory]::Delete($d,$false)}else{[System.IO.File]::Delete($d)};New-Item -ItemType Junction -Path $d -Target $s -ErrorAction Stop|Out-Null;'RECREATED'}catch{'ERR:'+$_.Exception.Message}}"
			.. "else{if([System.IO.Directory]::Exists($d)){'DIVERGENT'}else{'BROKEN'}};exit 0}"
			.. ";if($null -eq $i){if($a -eq 'update'){try{New-Item -ItemType Junction -Path $d -Target $s -ErrorAction Stop|Out-Null;'CREATED'}catch{'ERR:'+$_.Exception.Message}}else{'MISSING'};exit 0}"
			.. ";if($i.PSIsContainer){$ne=$true;try{$ne=@([System.IO.Directory]::GetFileSystemEntries($d)).Count -gt 0}catch{$ne=$true}"
			.. ";if($ne){'NONEMPTY'}elseif($a -eq 'update'){try{[System.IO.Directory]::Delete($d,$false);New-Item -ItemType Junction -Path $d -Target $s -ErrorAction Stop|Out-Null;'CREATED'}catch{'ERR:'+$_.Exception.Message}}else{'EMPTY'}}"
			.. "else{'FILE'}"

		local cmd = pwsh_exe .. [[ -NoProfile -NonInteractive -Command "& { ]] .. ps_body .. [[ }" 2>nul]]
		local pipe = io.popen(cmd)
		local status_out = ""
		if pipe then
			status_out = trim(pipe:read("*a") or "")
			pipe:close()
		end

		if status_out == "OK" then
			if is_status then
				_ui_ok("Junction Vim sincronizada: " .. dst .. " -> " .. vimfiles_dir)
			elseif is_dry then
				_ui_sub("[IN-SYNC] Junction Vim: " .. dst .. " -> " .. vimfiles_dir)
			end
		elseif status_out == "CREATED" or status_out == "RECREATED" then
			_ui_ok("Junction Vim configurada: " .. dst .. " -> " .. vimfiles_dir)
		elseif status_out == "MISSING" then
			if is_status then
				_ui_warn("Junction Vim ausente: " .. dst .. " -> " .. vimfiles_dir)
			elseif is_dry then
				_ui_sub("[DRY-RUN JUNCTION] " .. dst .. " -> " .. vimfiles_dir)
			end
		elseif status_out == "BROKEN" then
			if is_status then
				_ui_warn("Junction Vim quebrada: " .. dst .. " (esperado: " .. vimfiles_dir .. ")")
			elseif is_dry then
				_ui_sub("[DRY-RUN JUNCTION] Recriar " .. dst .. " -> " .. vimfiles_dir)
			end
		elseif status_out == "DIVERGENT" then
			if is_status then
				_ui_warn("Junction Vim divergente: " .. dst .. " (esperado: " .. vimfiles_dir .. ")")
			elseif is_dry then
				_ui_sub("[DRY-RUN JUNCTION] Recriar " .. dst .. " -> " .. vimfiles_dir)
			end
		elseif status_out == "EMPTY" then
			if is_status then
				_ui_warn("Diretório vazio em " .. dst .. " bloqueia junction para " .. vimfiles_dir)
			elseif is_dry then
				_ui_sub("[DRY-RUN JUNCTION] Remover diretório vazio e criar " .. dst .. " -> " .. vimfiles_dir)
			end
		elseif status_out == "NONEMPTY" then
			_ui_warn("Diretório real não-vazio encontrado em " .. dst .. "; preservando dados do usuário sem criar junction.")
		elseif status_out == "FILE" then
			_ui_warn("Arquivo existente em " .. dst .. " impede criação da junction para " .. vimfiles_dir .. ".")
		elseif status_out:sub(1, 4) == "ERR:" then
			_ui_warn("Falha ao configurar junction Vim em " .. dst .. ": " .. status_out:sub(5))
		else
			_ui_warn("Não foi possível verificar junction Vim em " .. dst .. ".")
		end
	end
end

local function cmd_uped(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: uped [opções] (alias: update-editors)")
		print("")
		print("Atualiza os repositórios da Suíte de Editores (Emacs, Helix, NeoVim, Vim).")
		print("")
		print("Opções:")
		print("  -s, --status        Audita o status Git de cada editor instalado")
		print("  -n, --dry-run       Simula a sincronização sem puxar alterações")
		print("  -e, --extensions    Sincroniza também as extensões declarativas de IDE")
		print("  -h, --help          Exibe esta ajuda")
		return
	end
	local is_status = _has_flag(flags, "-s", "--status")
	local is_dry = _has_flag(flags, "-n", "--dry-run")
	local is_ext = flags:find("%-%-extensions") or flags:find("%-e")
	local action_title = is_status and "Auditando status da" or (is_dry and "Simulando atualização da" or "Atualizando a")
	_ui_step(action_title .. " Suíte de Editores no Windows...")
	local home_dir = get_home_dir()
	local appdata = os.getenv("APPDATA") or ""
	local localappdata = os.getenv("LOCALAPPDATA") or ""
	local found = false

	local function update_editor(name, dir_path, has_submodules)
		if is_git_repo(dir_path) then
			found = true
			if is_status then
				_ui_sub("Status de " .. name .. " em " .. dir_path .. "...")
				os.execute([[git -C "]] .. dir_path .. [[" status -s -b]])
			elseif is_dry then
				_ui_sub("[DRY-RUN] Atualização de " .. name .. " em " .. dir_path .. "...")
				_ui_sub([[git -C "]] .. dir_path .. [[" pull --ff-only]])
			else
				_ui_sub("Atualizando " .. name .. " em " .. dir_path .. "...")
				git_pull_resilient(dir_path, true)
				if has_submodules and exists(dir_path .. [[\.gitmodules]]) then
					_ui_sub("Sincronizando submódulos Elisp...")
					os.execute([[git -C "]] .. dir_path .. [[" submodule update --init --recursive --remote --merge]])
				end
				_ui_ok(name .. " atualizado com sucesso!")
			end
		end
	end

	local function find_editor_dir(candidates)
		return resolve_candidate(candidates, function(dir_path)
			return is_dir(dir_path .. [[\.git]])
		end)
	end

	local emacs_dir = find_editor_dir({
		home_dir .. [[\.emacs.d]],
		appdata ~= "" and (appdata .. [[\.emacs.d]]) or nil,
		home_dir .. [[\.config\emacs]],
		MSYS_HOME and (MSYS_HOME .. [[\.emacs.d]]) or nil,
	})
	if emacs_dir then update_editor("Emacs", emacs_dir, true) end

	local helix_dir = find_editor_dir({
		appdata ~= "" and (appdata .. [[\helix]]) or nil,
		home_dir .. [[\AppData\Roaming\helix]],
		home_dir .. [[\.config\helix]],
		MSYS_HOME and (MSYS_HOME .. [[\.config\helix]]) or nil,
	})
	if helix_dir then update_editor("Helix", helix_dir, false) end

	local nvim_dir = find_editor_dir({
		localappdata ~= "" and (localappdata .. [[\nvim]]) or nil,
		home_dir .. [[\AppData\Local\nvim]],
		home_dir .. [[\.config\nvim]],
		MSYS_HOME and (MSYS_HOME .. [[\.config\nvim]]) or nil,
	})
	if nvim_dir then update_editor("NeoVim", nvim_dir, false) end

	local vim_dir = find_editor_dir({
		home_dir .. [[\vimfiles]],
		home_dir .. [[\.vim]],
		MSYS_HOME and (MSYS_HOME .. [[\.vim]]) or nil,
	})
	if vim_dir then update_editor("Vim", vim_dir, false) end

	local env_home = os.getenv("HOME") or ""
	local vimfiles_dir = resolve_candidate({
		home_dir ~= "" and (home_dir .. [[\vimfiles]]) or nil,
		env_home ~= "" and (env_home .. [[\vimfiles]]) or nil,
	}, is_dir)
	if vimfiles_dir then
		found = true
		ensure_vim_junction(vimfiles_dir, is_status, is_dry)
	end

	if not found then
		_ui_info("Nenhum repositório de editor encontrado nos caminhos canônicos (~/.emacs.d, helix, nvim, vimfiles).")
	else
		_ui_ok("Suíte de Editores sincronizada com sucesso!")
	end

	if is_ext then
		cmd_sync_extensions(args)
	end
end

local function cmd_uprc(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: uprc [opções] (alias: upprofile, update-profile, sync-profile)")
		print("")
		print("Atualiza o repositório Universal Profile e sincroniza dotfiles via profile.sh.")
		print("")
		print("Opções:")
		print("  -s, --status        Audita o status do Profile e compara divergências")
		print("  -n, --dry-run       Simula a sincronização sem alterar arquivos")
		print("  -b, --backup        Cria backup (.bak) antes de substituir arquivos")
		print("  -e, --extensions    Sincroniza extensões declarativas de IDE")
		print("  --pull              Reconcilia alterações do sistema de volta ao Git")
		print("  -h, --help          Exibe esta ajuda")
		return
	end
	local home_dir = get_home_dir()
	local candidates = collect_home_candidates(
		"PROFILE_DIR",
		{ [[.local\share\profile]], [[.config\profile]], [[.profile]] },
		home_dir ~= "" and { home_dir .. [[\OneDrive\Documentos\Profile]], home_dir .. [[\Documents\Profile]] } or nil
	)
	local target_dir = resolve_candidate(candidates, is_git_repo)

	if target_dir then
		local is_query = _has_flag(flags, "-s", "--status")
		local is_pull = flags:find("%-%-pull")
		local is_dry = _has_flag(flags, "-n", "--dry-run")
		if not is_query and not is_pull and not is_dry then
			_ui_step("Atualizando Universal Profile em: " .. target_dir .. "...")
			git_pull_resilient(target_dir, true)
		end
		local script_path = target_dir .. [[\profile.sh]]
		if exists(script_path) then
			_ui_sub("Sincronizando dotfiles e links via profile.sh (MSYS2)...")
			local bash_cmd = get_bash_cmd()
			if bash_cmd then
				local unix_target = to_unix_path(target_dir)
				local safe_flags = flags:gsub('"', '\\"')
				os.execute(bash_cmd .. [[ -c "MSYS=winsymlinks:nativestrict ']] .. unix_target .. [[/profile.sh' sync ]] .. safe_flags .. [["]])
			else
				_ui_warn("Ambiente MSYS2/Bash não detectado no PATH (excluído WSL em System32).")
			end
		end
		_ui_ok("Universal Profile atualizado e sincronizado com sucesso!")
	else
		_ui_info("Repositório do Profile não encontrado.")
	end
end

local function cmd_upvt(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: upvt [opções] (alias: update-vault)")
		print("")
		print("Atualiza o repositório Universal Vault e aplica permissões e chaves de segurança.")
		print("")
		print("Opções:")
		print("  -s, --status    Audita o status do repositório do cofre")
		print("  -k, --keys      Recarrega variáveis e chaves SSH do cofre")
		print("  -p, --perms     Auto-cura permissões restritas do cofre")
		print("  -n, --dry-run   Simula o pull sem aplicar alterações")
		print("  -h, --help      Exibe esta ajuda")
		return
	end
	local candidates = collect_home_candidates(
		"VAULT_DIR",
		{ [[.local\share\vault]], [[.config\vault]], [[.vault]] },
		nil
	)
	local target_dir = resolve_candidate(candidates, is_git_repo)

	if target_dir then
		local is_status = _has_flag(flags, "-s", "--status")
		local is_keys = flags:find("%-%-keys") or flags:find("%-k")
		local is_perms = flags:find("%-%-perms") or flags:find("%-p")
		local is_dry = _has_flag(flags, "-n", "--dry-run")
		if is_status then
			_ui_step("Status do Universal Vault em: " .. target_dir .. "...")
			os.execute([[git -C "]] .. target_dir .. [[" status -s -b]])
			return
		end
		if is_keys then
			_ui_step("Sincronizando chaves SSH do Vault...")
			local ps1 = target_dir .. [[\vault.ps1]]
			if is_file(ps1) then
				os.execute(get_pwsh_exe() .. [[ -NoProfile -ExecutionPolicy Bypass -Command "& { . ']] .. ps1:gsub("'", "''") .. [['; vault-keys }"]])
			end
			return
		end
		if is_perms then
			_ui_step("Auto-curando permissões do Vault...")
			local ps1 = target_dir .. [[\vault.ps1]]
			if is_file(ps1) then
				os.execute(get_pwsh_exe() .. [[ -NoProfile -ExecutionPolicy Bypass -Command "& { . ']] .. ps1:gsub("'", "''") .. [['; vault-perms }"]])
			end
			return
		end
		if is_dry then
			_ui_step("[DRY-RUN] Atualização do Universal Vault em: " .. target_dir .. "...")
			_ui_sub([[git -C "]] .. target_dir .. [[" pull --ff-only]])
			return
		end
		_ui_step("Atualizando Universal Vault em: " .. target_dir .. "...")
		git_pull_resilient(target_dir, true)
		local vault_lua = target_dir .. [[\vault.lua]]
		if is_file(vault_lua) then
			_ui_sub("Recarregando segredos e ambiente do Vault...")
			pcall(dofile, vault_lua)
		end
		local ps1 = target_dir .. [[\vault.ps1]]
		if is_file(ps1) then
			local cache_sig = (os.getenv("LOCALAPPDATA") and (os.getenv("LOCALAPPDATA") .. [[\shell\ssh_keys_sig]]))
				or ((get_home_dir() ~= "") and (get_home_dir() .. [[\.cache\shell\ssh_keys_sig]]))
				or nil
			if cache_sig and is_file(cache_sig) then os.remove(cache_sig) end
			os.execute(get_pwsh_exe() .. [[ -NoProfile -ExecutionPolicy Bypass -Command "& { . ']] .. ps1:gsub("'", "''") .. [['; vault-perms *>$null; vault-keys *>$null }" >nul 2>nul]])
		end
		_ui_ok("Universal Vault atualizado com sucesso!")
	else
		_ui_info("Repositório do Vault não encontrado.")
	end
end

local function cmd_vault_perms(args)
	local candidates = collect_home_candidates(
		"VAULT_DIR",
		{ [[.local\share\vault]], [[.config\vault]], [[.vault]] },
		nil
	)
	local target_dir = resolve_candidate(candidates, is_dir)

	if target_dir then
		local current_user = get_user()
		_ui_step("Ajustando permissões de segurança em " .. target_dir .. "...")
		os.execute([[icacls "]] .. target_dir .. [[" /inheritance:r /grant:r "]] .. current_user .. [[":(OI)(CI)F /c /q >nul 2>&1]])
		os.execute([[icacls "]] .. target_dir .. [[\*" /reset /t /c /q >nul 2>&1]])
		local home_prof = os.getenv("USERPROFILE") or ""
		if home_prof ~= "" then
			for _, ssh_cfg in ipairs({ home_prof .. "\\.ssh\\config", home_prof .. "\\.ssh\\config.d\\vault.conf" }) do
				local f = io.open(ssh_cfg, "r")
				if f then
					f:close()
					os.execute([[icacls "]] .. ssh_cfg .. [[" /inheritance:r /grant:r "]] .. current_user .. [[":F "*S-1-5-18:F" "*S-1-5-32-544:F" /c /q >nul 2>&1]])
				end
			end
		end
		os.execute([[git -C "]] .. target_dir .. [[" config core.hooksPath .githooks >nul 2>&1]])
		_ui_ok("Permissões ajustadas com sucesso [acesso restrito a '" .. current_user .. "'].")
	else
		_ui_info("Repositório do Vault não encontrado.")
	end
end

local function cmd_upsh(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: upsh [opções] (alias: update-shell)")
		print("")
		print("Atualiza o repositório Universal Shell via git pull.")
		print("")
		print("Opções:")
		print("  -s, --status    Audita o status do repositório Git local sem puxar")
		print("  -n, --dry-run   Simula a sincronização sem efetuar pull")
		print("  -h, --help      Exibe esta ajuda")
		return
	end
	local candidates = collect_home_candidates(
		"SHELL_REPO_DIR",
		{ [[.local\share\shell]], [[.config\shell]], [[.shell]] },
		{ [[C:\Program Files\Shell]] }
	)
	local target_dir = resolve_candidate(candidates, is_git_repo)

	if target_dir then
		local is_status = _has_flag(flags, "-s", "--status")
		local is_dry = _has_flag(flags, "-n", "--dry-run")
		if is_status then
			_ui_step("Status do Universal Shell em: " .. target_dir .. "...")
			os.execute([[git -C "]] .. target_dir .. [[" status -s -b]])
			return
		end
		if is_dry then
			_ui_step("[DRY-RUN] Atualização do Universal Shell em: " .. target_dir .. "...")
			_ui_sub([[git -C "]] .. target_dir .. [[" pull --ff-only]])
			return
		end
		_ui_step("Atualizando Universal Shell em: " .. target_dir .. "...")
		git_pull_resilient(target_dir, true)
		local sync_script = "$r=" .. ps_single_quote(target_dir)
			.. ";try{if((Get-ExecutionPolicy -Scope CurrentUser -EA SilentlyContinue) -ne 'Bypass'){Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy Bypass -Force -EA SilentlyContinue}}catch{}"
			.. ";function s($src,$dst){if(-not(Test-Path $src)){return};if($src -match '\\.ps(1|m1|d1)$'){Unblock-File -LiteralPath $src -EA SilentlyContinue};if(Test-Path $dst){$i=Get-Item $dst -Force -EA SilentlyContinue;if($i -and($i.LinkType -or $i.FullName -eq(Get-Item $src -Force).FullName)){if($dst -match '\\.ps(1|m1|d1)$'){Unblock-File -LiteralPath $dst -EA SilentlyContinue};return}};$p=Split-Path $dst;if($p -and -not(Test-Path $p)){New-Item -ItemType Directory -Path $p -Force -EA SilentlyContinue|Out-Null};Copy-Item $src $dst -Force -EA SilentlyContinue;if($dst -match '\\.ps(1|m1|d1)$'){Unblock-File -LiteralPath $dst -EA SilentlyContinue}}"
			.. ";$h=if($env:USERPROFILE){$env:USERPROFILE}else{$HOME}"
			.. ";$cmdSrc=Join-Path $r 'target\\windows\\cmd'"
			.. ";if($env:LOCALAPPDATA){$cl=Join-Path $env:LOCALAPPDATA 'clink';if(Test-Path $cl){s(Join-Path $cmdSrc 'profile.lua')(Join-Path $cl 'profile.lua');s(Join-Path $cmdSrc 'profile.cmd')(Join-Path $cl 'profile.cmd');Get-ChildItem (Join-Path $cmdSrc 'lib') -Filter '*.lua' -ErrorAction SilentlyContinue | ForEach-Object { s $_.FullName (Join-Path $cl ('lib\\' + $_.Name)) };s(Join-Path $r 'completions\\cmd\\universal-shell.lua')(Join-Path $cl 'universal-shell.lua')}}"
			.. ";if($h){s(Join-Path $cmdSrc 'profile.cmd')(Join-Path $h 'profile.cmd');s(Join-Path $cmdSrc 'autorun.cmd')(Join-Path $h 'autorun.cmd')}"
			.. ";if($env:APPDATA){$nu=Join-Path $env:APPDATA 'nushell';$nuSrc=Join-Path $r 'target\\common\\nushell';if(Test-Path $nu){s(Join-Path $nuSrc 'config.nu')(Join-Path $nu 'config.nu');s(Join-Path $nuSrc 'env.nu')(Join-Path $nu 'env.nu')}}"
			.. ";$psSrc=Join-Path $r 'target\\windows\\powershell'"
			.. ";foreach($d in @((Join-Path $h 'OneDrive\\Documentos'),(Join-Path $h 'OneDrive\\Documents'),(Join-Path $h 'Documentos'),(Join-Path $h 'Documents'))){foreach($sub in @('PowerShell')){$pd=Join-Path $d $sub;if(Test-Path $pd){s(Join-Path $psSrc 'profile.ps1')(Join-Path $pd 'profile.ps1');s(Join-Path $psSrc 'Microsoft.PowerShell_profile.ps1')(Join-Path $pd 'Microsoft.PowerShell_profile.ps1');Get-ChildItem (Join-Path $psSrc 'lib') -Filter '*.ps1' -ErrorAction SilentlyContinue | ForEach-Object { s $_.FullName (Join-Path $pd ('lib\\' + $_.Name)) }}}}"
		os.execute(get_pwsh_exe() .. [[ -NoProfile -NonInteractive -Command "& { ]] .. sync_script .. [[ }" >nul 2>nul]])
		if clink and clink.reload then
			clink.reload()
		end
		_ui_ok("Universal Shell atualizado com sucesso!")
	else
		_ui_info("Repositório do Shell não encontrado.")
	end
end

local function cmd_upsys(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: upsys [opções] (alias: update-system)")
		print("")
		print("Atualiza pacotes dos gerenciadores nativos (Winget, Scoop, Chocolatey).")
		return
	end
	_ui_step("Atualizando gerenciadores de pacotes do sistema...")
	local found = false
	if has_cmd("winget") then
		found = true
		_ui_sub("Atualizando pacotes via Winget...")
		os.execute([[winget upgrade --all]])
	end
	if has_cmd("scoop") then
		found = true
		_ui_sub("Atualizando pacotes via Scoop...")
		os.execute([[scoop update && scoop update --all]])
	end
	if has_cmd("choco") then
		found = true
		_ui_sub("Atualizando pacotes via Chocolatey...")
		os.execute(get_pwsh_exe() .. [[ -NoProfile -Command "Start-Process choco -ArgumentList 'upgrade all -y' -Verb RunAs -Wait"]])
	end
	if not found then
		_ui_warn("Nenhum gerenciador de pacotes suportado (winget, scoop, choco) encontrado no sistema.")
		return
	end
	_ui_ok("Pacotes do sistema atualizados com sucesso!")
end

local function cmd_update_emacs_modes()
	local home_dir = get_home_dir()
	local appdata = os.getenv("APPDATA") or ""
	local emacs_dir = resolve_candidate({
		home_dir .. [[\.emacs.d]],
		appdata ~= "" and (appdata .. [[\.emacs.d]]) or nil,
		home_dir .. [[\.config\emacs]],
		MSYS_HOME and (MSYS_HOME .. [[\.emacs.d]]) or nil,
	}, function(dir_path)
		return is_dir(dir_path .. [[\.git]])
	end)
	if not emacs_dir then
		_ui_warn("Diretório do GNU Emacs não encontrado em ~/.emacs.d ou ~/.config/emacs.")
		return
	end
	_ui_step("Atualizando submódulos Elisp locais em " .. emacs_dir .. "...")
	os.execute([[git -C "]] .. emacs_dir .. [[" submodule update --init --recursive --remote --merge]])
	_ui_ok("Submódulos Elisp atualizados com sucesso!")
end

local cmd_clean_cache

local function cmd_reinstall_shell()
	cmd_clean_cache()
	_ui_step("Recarregando ambiente do Clink...")
	if clink and clink.reload then
		clink.reload()
	end
	_ui_ok("Clink recarregado com sucesso!")
end

local function cmd_bench_shell(args)
	local raw = trim(args or "")
	if _has_flag(raw, "-h", "--help") then
		print("Uso: bench-shell [ITERACOES] [-i N|--iterations N] [--gate] [-h] (aliases: bsh, shell-bench)")
		return
	end
	local iters = 8
	local toks = split_cmd_args(raw)
	for idx, tok in ipairs(toks) do
		if tok:match("^%d+$") then
			iters = tonumber(tok) or 8
		elseif tok == "-i" or tok == "--iterations" or tok == "--iters" then
			local nxt = toks[idx + 1]
			if nxt and nxt:match("^%d+$") then iters = tonumber(nxt) or 8 end
		else
			local v = tok:match("^%-%-iterations=(%d+)$") or tok:match("^%-%-iters=(%d+)$") or tok:match("^%-i=(%d+)$")
			if v then iters = tonumber(v) or 8 end
		end
	end
	if iters < 1 then iters = 8 end
	local p2 = 1
	while p2 < iters do p2 = p2 * 2 end
	iters = p2
	_ui_step("Medindo latencia real (wall-clock) do CMD / Clink (" .. tostring(iters) .. " iteracoes, 2 warmups, standard: 2^n)...")
	local ps_script = table.concat({
		"$iters = " .. tostring(iters) .. ";",
		"function Measure-Cmd([string]$argsStr, [bool]$feedExit) {",
		"  for ($w = 0; $w -lt 2; $w++) { $p = [System.Diagnostics.Process]::Start([System.Diagnostics.ProcessStartInfo]::new('cmd.exe', $argsStr)); $p.WaitForExit(); }",
		"  $times = @();",
		"  for ($i = 0; $i -lt $iters; $i++) {",
		"    $psi = [System.Diagnostics.ProcessStartInfo]::new('cmd.exe', $argsStr);",
		"    $psi.UseShellExecute = $false;",
		"    $psi.RedirectStandardOutput = $true;",
		"    $psi.RedirectStandardError = $true;",
		"    $psi.RedirectStandardInput = $feedExit;",
		"    $sw = [System.Diagnostics.Stopwatch]::StartNew();",
		"    $proc = [System.Diagnostics.Process]::Start($psi);",
		"    if ($feedExit) { $proc.StandardInput.WriteLine('exit'); $proc.StandardInput.Close(); }",
		"    $null = $proc.StandardOutput.ReadToEnd();",
		"    $proc.WaitForExit();",
		"    $sw.Stop();",
		"    $times += $sw.Elapsed.TotalMilliseconds;",
		"  }",
		"  $s = $times | Sort-Object; $n = $s.Count;",
		"  $med = if ($n % 2 -eq 1) { [double]$s[[int]($n/2)] } else { ([double]$s[$n/2-1] + [double]$s[$n/2]) / 2.0 };",
		"  $st = $times | Measure-Object -Minimum -Maximum;",
		"  return [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0:F1};{1:F1};{2:F1}', $med, $st.Minimum, $st.Maximum);",
		"}",
		"Write-Output ('CLEAN|' + (Measure-Cmd '/d /c exit' $false));",
		"Write-Output ('FULL|' + (Measure-Cmd '' $true));",
	}, " ")
	local pipe = io.popen(get_pwsh_exe() .. ' -NoLogo -NoProfile -Command "' .. ps_script .. '" 2>nul')
	local clean_med, clean_min, clean_max = 0, 0, 0
	local full_med, full_min, full_max = 0, 0, 0
	local ok = false
	if pipe then
		for line in pipe:lines() do
			local tag, a, mn, mx = line:match("^(%u+)|([%d%.]+);([%d%.]+);([%d%.]+)$")
			local function pn(v) return tonumber(v) or tonumber((v:gsub("%.", ","))) or 0 end
			if tag == "CLEAN" then
				clean_med, clean_min, clean_max = pn(a), pn(mn), pn(mx)
			elseif tag == "FULL" then
				full_med, full_min, full_max = pn(a), pn(mn), pn(mx)
				ok = true
			end
		end
		pipe:close()
	end
	if not ok then
		_ui_warn("pwsh indisponivel para medicao wall-clock precisa do CMD.")
		return
	end
	local overhead = full_med - clean_med
	if overhead < 0 then overhead = 0 end
	local status = "FAIL"
	if full_med < 128 then status = "ULTRA"
	elseif full_med < 256 then status = "PASS"
	elseif full_med <= 512 then status = "WARN"
	end
	print("")
	print("MODE                 MEDIAN     MIN        MAX        STATUS")
	print("----------------------------------------------------------------")
	print(string.format("%-20s %6.1fms   %6.1fms   %6.1fms", "CMD limpo (/d)", clean_med, clean_min, clean_max))
	print(string.format("%-20s %6.1fms   %6.1fms   %6.1fms   %s", "CMD + AutoRun/Clink", full_med, full_min, full_max, status))
	print(string.format("%-20s %6.1fms   (target: < 256ms, U < 128ms, W <= 512ms)", "Overhead do perfil", overhead))
	print("")
	if status == "FAIL" then
		_ui_err(string.format("Benchmark CMD FALHOU (mediana: %.1f ms > 512 ms)", full_med))
	else
		_ui_ok(string.format("Benchmark CMD concluido [%s] (mediana: %.1f ms, delta: +%.1f ms)", status, full_med, overhead))
	end
end

cmd_clean_cache = function()
	_ui_step("Limpando caches temporários do Shell...")
	local cache_file = get_win_cache_path()
	if cache_file and is_file(cache_file) then
		os.remove(cache_file)
	end
	local cache_root = os.getenv("LOCALAPPDATA")
	if cache_root and cache_root ~= "" then
		cache_root = cache_root .. [[\shell]]
	else
		local home = get_home_dir()
		cache_root = (home ~= "") and (home .. [[\.cache\shell]]) or ""
	end
	if cache_root ~= "" then
		for _, fname in ipairs({ "carapace_clink.lua", "carapace_clink.lua.stamp", "ssh_keys_sig" }) do
			local fp = cache_root .. [[\]] .. fname
			if is_file(fp) then os.remove(fp) end
		end
	end
	_ui_ok("Cache do Universal Shell limpo com sucesso!")
end

local function cmd_update_wifi()
	_ui_step("Auditando interfaces e perfis de rede sem fio...")
	os.execute([[netsh wlan show interfaces]])
	_ui_ok("Status de WiFi verificado com sucesso!")
end

local function cmd_update_network()
	_ui_step("Auditando configurações e adaptadores de rede...")
	os.execute(get_pwsh_exe() .. [[ -NoProfile -Command "Get-NetAdapter | Format-Table -AutoSize"]])
	_ui_ok("Rede verificada com sucesso!")
end

local function cmd_net_switch(args)
	local arg_str = trim(args or ""):lower()
	local ps_cmd = "Get-NetAdapter | Select-Object Name,InterfaceDescription,Status,LinkSpeed | Format-Table -AutoSize"
	if arg_str ~= "" and arg_str ~= "status" and arg_str ~= "list" and arg_str ~= "-h" and arg_str ~= "--help" then
		local pat = "*" .. arg_str .. "*"
		if arg_str == "wifi" then pat = "*Wi-Fi*|*Wireless*|*WLAN*"
		elseif arg_str == "eth" then pat = "*Ethernet*"
		elseif arg_str == "usb" then pat = "*RNDIS*|*USB*|*Android*|*Apple Mobile*"
		elseif arg_str == "auto" then pat = "*"
		end
		ps_cmd = "Get-NetAdapter | Where-Object { $_.Name -like '" .. pat .. "' -or $_.InterfaceDescription -like '" .. pat .. "' } | Enable-NetAdapter -Confirm:$false -ErrorAction SilentlyContinue; " .. ps_cmd
	end
	os.execute(get_pwsh_exe() .. [[ -NoProfile -ExecutionPolicy Bypass -Command "]] .. ps_cmd .. [["]])
end

local function cmd_clean_system(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: clean-system [opções] (alias: cleansys, sysclean, syscls, clear-system, clearsys)")
		print("")
		print("Limpeza de pacotes órfãos e caches no Windows.")
		print("")
		print("Opções:")
		print("  -h, --help      Exibe esta ajuda")
		return
	end
	_ui_step("Executando limpeza de pacotes e caches do sistema...")
	os.execute([[scoop cache rm * >nul 2>nul]])
	os.execute([[scoop cleanup * >nul 2>nul]])
	os.execute(get_pwsh_exe() .. [[ -NoProfile -Command "if (Get-Command choco -ErrorAction SilentlyContinue) { Start-Process choco -ArgumentList 'cache remove' -Verb RunAs -Wait }" >nul 2>nul]])
	_ui_ok("Limpeza do sistema concluída!")
end

local function cmd_upagy(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: upagy [opções] (alias: update-agy)")
		print("")
		print("Atualiza o binário do Antigravity CLI (agy update).")
		print("")
		print("Opções:")
		print("  -s, --status    Exibe a versão atual e o caminho do binário")
		print("  -n, --dry-run   Simula o comando sem executar a atualização")
		print("  -h, --help      Exibe esta ajuda")
		return
	end
	if not has_cmd("agy") then
		_ui_err("Antigravity CLI (agy) não encontrado no sistema.")
		return
	end
	local path_pipe = io.popen([[where agy 2>nul]])
	local agy_path = path_pipe and path_pipe:read("*l") or "agy"
	if path_pipe then path_pipe:close() end
	agy_path = trim(agy_path)
	if _has_flag(flags, "-s", "--status") then
		local ver_pipe = io.popen([[agy --version 2>nul]])
		local ver = ver_pipe and ver_pipe:read("*l") or ""
		if ver_pipe then ver_pipe:close() end
		ver = trim(ver)
		if ver == "" then ver = "versão desconhecida" end
		_ui_ok("Antigravity CLI (agy): " .. ver .. " (" .. agy_path .. ")")
		return
	end
	if _has_flag(flags, "-n", "--dry-run") then
		_ui_sub("[DRY-RUN] " .. agy_path .. " update")
		return
	end
	_ui_step("Atualizando Antigravity CLI (" .. agy_path .. ")...")
	local ok = os.execute([[agy update]])
	if ok == 0 or ok == true then
		_ui_ok("Antigravity CLI (agy) atualizado com sucesso!")
	else
		_ui_err("Falha ao atualizar Antigravity CLI.")
	end
end

local function cmd_upwsl(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: upwsl [opções] (alias: update-wsl)")
		print("")
		print("Atualiza o kernel e runtime do Windows Subsystem for Linux (wsl --update).")
		print("")
		print("Opções:")
		print("  -s, --status    Exibe a versão do WSL e as distros instaladas")
		print("  -n, --dry-run   Simula o comando sem executar a atualização")
		print("  -h, --help      Exibe esta ajuda")
		return
	end
	if not has_cmd("wsl.exe") then
		_ui_err("WSL (wsl.exe) não encontrado no sistema.")
		return
	end
	local path_pipe = io.popen([[where wsl.exe 2>nul]])
	local wsl_path = path_pipe and path_pipe:read("*l") or "wsl.exe"
	if path_pipe then path_pipe:close() end
	wsl_path = trim(wsl_path)
	if _has_flag(flags, "-s", "--status") then
		_ui_step("Status do WSL (" .. wsl_path .. ")...")
		os.execute([[wsl.exe --version]])
		os.execute([[wsl.exe -l -v]])
		return
	end
	if _has_flag(flags, "-n", "--dry-run") then
		_ui_sub("[DRY-RUN] " .. wsl_path .. " --update")
		return
	end
	_ui_step("Atualizando WSL (" .. wsl_path .. " --update)...")
	local pipe = io.popen([[wsl.exe --update 2>&1]])
	local raw_out = pipe and pipe:read("*a") or ""
	local ok = false
	if pipe then
		local r1, _, r3 = pipe:close()
		ok = (r1 == true or r1 == 0 or r3 == 0)
	end
	local clean_out = trim(raw_out:gsub("%z", ""))
	if clean_out ~= "" then print(clean_out) end
	if ok then
		_ui_ok("WSL atualizado com sucesso!")
	elseif clean_out:find("HTTP_E_STATUS_FORBIDDEN", 1, true) or clean_out:find("(403)", 1, true) or clean_out:find("Forbidden", 1, true) then
		_ui_warn("Rate limit anônimo da API do GitHub (60 req/h por IP) atingido pelo wsl.exe (HTTP 403).")
		if has_cmd("winget") then
			_ui_sub("Acionando fallback via Winget (Microsoft.WSL)...")
			local wg_ok, _, wg_code = os.execute([[winget upgrade --id Microsoft.WSL -e --accept-source-agreements --accept-package-agreements]])
			if wg_ok == 0 or wg_ok == true or wg_code == 0 or wg_code == -1978335189 then
				_ui_ok("WSL verificado/atualizado via Winget!")
			else
				_ui_warn("Fallback via Winget não concluiu atualização. Tente mais tarde ou pela Microsoft Store.")
			end
		else
			_ui_info("Tente novamente mais tarde ou atualize via Microsoft Store / winget upgrade Microsoft.WSL.")
		end
	elseif clean_out:find("INTERNET_NAME_NOT_RESOLVED", 1, true) or clean_out:find("TIMEOUT", 1, true) or clean_out:find("CANNOT_CONNECT", 1, true) then
		_ui_warn("Não foi possível contatar o servidor de atualizações do WSL (sem rede ou indisponível).")
	else
		_ui_err("Falha ao atualizar WSL.")
	end
end

local function cmd_upstp(args)
	os.execute(build_ps_invoke_args_cmd("Update-Setup", nil, args))
end

local function cmd_setup(args)
	os.execute(build_ps_invoke_args_cmd("Invoke-Setup", nil, args))
end

local function cmd_upnpm(args)
	os.execute(build_ps_invoke_args_cmd("Update-Npm", nil, args))
end

local function cmd_uptls(args)
	os.execute(build_ps_invoke_args_cmd("Update-Tools", nil, args))
end

local function cmd_uppm(args)
	os.execute(build_ps_invoke_args_cmd("Update-Packages", nil, args))
end

local function cmd_upenv(args)
	os.execute(build_ps_invoke_args_cmd("Update-Environment", nil, args))
end

local function cmd_upall(args)
	local flags = args and trim(args) or ""
	if _has_flag(flags, "-h", "--help") then
		print("Uso: upall [opções] (alias: update-all, u)")
		print("")
		print("Atualização geral e coordenada do ecossistema e gerenciadores de pacotes do sistema.")
		print("")
		print("Opções:")
		print("  -s, --status    Executa auditoria e diagnóstico geral sem atualizar")
		print("  -n, --dry-run   Simula a atualização de todos os componentes")
		print("  -h, --help      Exibe esta ajuda")
		return
	end
	local is_status = _has_flag(flags, "-s", "--status")
	local is_dry = _has_flag(flags, "-n", "--dry-run")
	local has_agy = has_cmd("agy")
	local has_wsl = has_cmd("wsl.exe")
	local home_dir = get_home_dir()
	local setup_cand = os.getenv("SETUP_DIR")
	local has_setup = (setup_cand and is_git_repo(setup_cand))
		or is_git_repo(home_dir .. [[\.local\share\setup]])
		or is_git_repo(home_dir .. [[\.config\setup]])
		or is_git_repo(home_dir .. [[\.setup]])
		or (MSYS_HOME and is_git_repo(MSYS_HOME .. [[\.local\share\setup]]))
	local profile_cand = os.getenv("PROFILE_DIR")
	local has_profile = (profile_cand and is_git_repo(profile_cand))
		or is_git_repo(home_dir .. [[\.local\share\profile]])
		or is_git_repo(home_dir .. [[\.config\profile]])
		or is_git_repo(home_dir .. [[\.profile_repo]])
	local vault_cand = os.getenv("VAULT_DIR")
	local has_vault = (vault_cand and is_git_repo(vault_cand))
		or is_git_repo(home_dir .. [[\.local\share\vault]])
		or is_git_repo(home_dir .. [[\.config\vault]])
		or is_git_repo(home_dir .. [[\.vault]])
	local has_editors = is_git_repo(home_dir .. [[\.config\nvim]])
		or is_git_repo(home_dir .. [[\.config\emacs]])
		or (os.getenv("APPDATA") and is_git_repo(os.getenv("APPDATA") .. [[\.emacs.d]]))
		or (os.getenv("LOCALAPPDATA") and is_git_repo(os.getenv("LOCALAPPDATA") .. [[\nvim]]))

	if is_status then
		_ui_banner("Status Global do Ecossistema")
		if has_setup then cmd_upstp(args) end
		if has_profile then cmd_uprc(args) end
		if has_vault then cmd_upvt(args) end
		cmd_upsh(args)
		if has_editors then cmd_uped(args) end
		cmd_uptls(args)
		if has_agy then cmd_upagy(args) end
		if has_wsl then cmd_upwsl(args) end
		_ui_banner("Verificação de Status Concluída")
		return
	end
	if is_dry then
		_ui_banner("Simulação Global do Ecossistema (Dry-Run)")
		if has_setup then cmd_upstp(args) end
		if has_profile then cmd_uprc(args) end
		if has_vault then cmd_upvt(args) end
		cmd_upsh(args)
		if has_editors then cmd_uped(args) end
		cmd_uptls(args)
		if has_agy then cmd_upagy(args) end
		if has_wsl then cmd_upwsl(args) end
		_ui_banner("Simulação Concluída")
		return
	end
	_ui_banner("Atualização Global do Ecossistema e Sistema")
	cmd_upsys()
	if has_setup then cmd_upstp() end
	if has_profile then cmd_uprc() end
	if has_vault then cmd_upvt() end
	cmd_upsh()
	if has_editors then cmd_uped() end
	cmd_uptls()
	if has_agy then cmd_upagy() end
	if has_wsl then cmd_upwsl() end
	cmd_clean_system()
	_ui_banner("Atualização Global Concluída com Sucesso")
end


local updater_commands = {
	["upstp"] = cmd_upstp,
	["upsetup"] = cmd_upstp,
	["update-setup"] = cmd_upstp,
	["setup"] = cmd_setup,
	["upgit"] = cmd_upgit,
	["plgit"] = cmd_upgit,
	["pull-git"] = cmd_upgit,
	["update-git"] = cmd_upgit,
	["psgit"] = cmd_psgit,
	["push-git"] = cmd_psgit,
	["sync-extensions"] = cmd_sync_extensions,
	["update-extensions"] = cmd_sync_extensions,
	["upext"] = cmd_sync_extensions,
	["uped"] = cmd_uped,
	["update-editors"] = cmd_uped,
	["uprc"] = cmd_uprc,
	["upprofile"] = cmd_uprc,
	["update-profile"] = cmd_uprc,
	["sync-profile"] = cmd_uprc,
	["upvt"] = cmd_upvt,
	["update-vault"] = cmd_upvt,
	["vault-perms"] = cmd_vault_perms,
	["upsh"] = cmd_upsh,
	["update-shell"] = cmd_upsh,
	["upsys"] = cmd_upsys,
	["update-system"] = cmd_upsys,
	["upagy"] = cmd_upagy,
	["update-agy"] = cmd_upagy,
	["upnpm"] = cmd_upnpm,
	["update-npm"] = cmd_upnpm,
	["update-pnpm"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Pnpm", nil, args)) end,
	["uppnpm"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Pnpm", nil, args)) end,
	["update-bun"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Bun", nil, args)) end,
	["upbun"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Bun", nil, args)) end,
	["update-deno"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Deno", nil, args)) end,
	["updeno"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Deno", nil, args)) end,
	["update-uv"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Uv", nil, args)) end,
	["upuv"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Uv", nil, args)) end,
	["update-pipx"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Pipx", nil, args)) end,
	["uppipx"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Pipx", nil, args)) end,
	["update-rustup"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Rustup", nil, args)) end,
	["uprust"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Rustup", nil, args)) end,
	["update-cargo"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Cargo", nil, args)) end,
	["upcargo"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Cargo", nil, args)) end,
	["update-go"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Go", nil, args)) end,
	["upgo"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Go", nil, args)) end,
	["update-zig"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Zig", nil, args)) end,
	["upzig"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Zig", nil, args)) end,
	["update-gem"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Gem", nil, args)) end,
	["upgem"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Gem", nil, args)) end,
	["update-composer"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Composer", nil, args)) end,
	["upcomposer"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Composer", nil, args)) end,
	["update-mise"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Mise", nil, args)) end,
	["upmise"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Mise", nil, args)) end,
	["uprustup"] = function(args) os.execute(build_ps_invoke_args_cmd("Update-Rustup", nil, args)) end,
	["uptls"] = cmd_uptls,
	["update-tools"] = cmd_uptls,
	["uppm"] = cmd_uppm,
	["update-packages"] = cmd_uppm,
	["upenv"] = cmd_upenv,
	["update-environment"] = cmd_upenv,
	["upwsl"] = cmd_upwsl,
	["update-wsl"] = cmd_upwsl,
	["upall"] = cmd_upall,
	["update-all"] = cmd_upall,
	["u"] = cmd_upall,
	["update-emacs-modes"] = cmd_update_emacs_modes,
	["upmodes"] = cmd_update_emacs_modes,
	["reinstall-shell"] = cmd_reinstall_shell,
	["resh"] = cmd_reinstall_shell,
	["bench-shell"] = cmd_bench_shell,
	["bsh"] = cmd_bench_shell,
	["shell-bench"] = cmd_bench_shell,
	["clean-cache"] = cmd_clean_cache,
	["ccache"] = cmd_clean_cache,
	["cleancache"] = cmd_clean_cache,
	["update-wifi"] = cmd_update_wifi,
	["upwf"] = cmd_update_wifi,
	["update-network"] = cmd_update_network,
	["upnet"] = cmd_update_network,
	["net-switch"] = function(args) cmd_net_switch(args) end,
	["net-use"] = function(args) cmd_net_switch(args) end,
	["nsw"] = function(args) cmd_net_switch(args) end,
	["netsw"] = function(args) cmd_net_switch(args) end,
	["nuse"] = function(args) cmd_net_switch(args) end,
	["use-usb"] = function(args) cmd_net_switch("usb " .. (args or "")) end,
	["sw-usb"] = function(args) cmd_net_switch("usb " .. (args or "")) end,
	["use-eth"] = function(args) cmd_net_switch("eth " .. (args or "")) end,
	["sw-eth"] = function(args) cmd_net_switch("eth " .. (args or "")) end,
	["use-wifi"] = function(args) cmd_net_switch("wifi " .. (args or "")) end,
	["sw-wifi"] = function(args) cmd_net_switch("wifi " .. (args or "")) end,
	["use-auto"] = function() cmd_net_switch("auto") end,
	["sw-auto"] = function() cmd_net_switch("auto") end,
	["clean-system"] = cmd_clean_system,
	["clear-system"] = cmd_clean_system,
	["cleansys"] = cmd_clean_system,
	["clearsys"] = cmd_clean_system,
	["sysclean"] = cmd_clean_system,
	["syscls"] = cmd_clean_system,
}

return updater_commands
