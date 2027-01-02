.POSIX:
.SILENT:
# template:sync

MAKEFLAGS += --no-print-directory -s

# template:sync:local:start header
# ----------------------------------------------------------------
# Makefile: Shell Runtime Engine
# ----------------------------------------------------------------
# template:sync:local:end header

_PY_                 = python3
_PY_Windows_NT       = python
PYTHON              ?= $(_PY_$(OS))
PY                   = $(PYTHON) -B -X utf8
TASKS                = $(PY) .scripts/tasks
_MODE_WIN_           = PY
_MODE_WIN_UCRT64     = SH
_MODE_WIN_MSYS       = SH
_MODE_WIN_MINGW64    = SH
_MODE_WIN_MINGW32    = SH
_MODE_WIN_CLANG64    = SH
_MODE_WIN_CLANGARM64 = SH
_MODE_               = SH
_MODE_Windows_NT     = $(_MODE_WIN_$(MSYSTEM))
_MODE                = $(_MODE_$(OS))
_UI_SH               = sh .scripts/ui.sh
_UI_PY               = $(PY) .scripts/_ui.py
UI                  ?= $(_UI_$(_MODE))
_NL_SH               = printf '\n'
_NL_PY               = $(PY) -c "print()"
_NL                  = $(_NL_$(_MODE))
_DOC_SH              = if command -v $(PYTHON) > "/dev/null" 2>&1 && [ "$$($(TASKS) check-py 2> "/dev/null" || true)" = "ok" ]; then $(TASKS) doctest; else $(UI) info "Python 3.11+ ausente; pulando doctests."; fi
_DOC_PY              = $(PY) -c "import sys, subprocess; sys.exit(subprocess.call([sys.executable, '-B', '-X', 'utf8', '.scripts/tasks', 'doctest']) if sys.version_info >= (3, 11) else 0)"
DOCTEST_OPTIONAL     = $(_DOC_$(_MODE))

LOCAL_PHONY      =
ACTIONS_REPOS    = .
HOOKS_REPOS      = .
PRETTIER_REPOS   = .
CLEAN_ARGS       =
CLEAN_SUBDIRS    =
FORMAT_DEPS      =

# template:sync:local:start vars
FORMAT_DEPS      = completions
CLEAN_ARGS       = --glob '*.tmp' --glob '*.bak'
LOCAL_PHONY      = completions completions-check completions-audit bench audit test install ci
# template:sync:local:end vars

.PHONY: help hooks format prettier lint lint-format doctest clean actions actions-audit actions-logs actions-logs-all actions-rerun actions-cancel $(LOCAL_PHONY)

### ================================
### HELP & DOCUMENTATION
### ================================
# template:sync:local:start help
help:
	. ./.scripts/ui.sh; \
	_ui_help_header "Universal Shell — Motor Interativo de Terminal & Ergonomia"; \
	_ui_help_sec "Setup & Ganchos:"; \
	_ui_help_cmd "hooks"            "Configura e aplica permissões canônicas em .githooks"; \
	_ui_help_sec "Instalação & Runtime:"; \
	_ui_help_cmd "install"          "Instala e sincroniza o runtime do Shell"; \
	_ui_help_sec "Desempenho & Benchmark:"; \
	_ui_help_cmd "bench"            "Mede latência de boot e módulos (alvo binário <64ms)"; \
	_ui_help_sec "Qualidade & Testes:"; \
	_ui_help_cmd "audit"            "Alias para test (auditoria sintática e invariantes do Shell)"; \
	_ui_help_cmd "completions"      "Compila completions-spec.json e targets multi-shell"; \
	_ui_help_cmd "completions-check" "Verifica sincronia e audita drift de completions"; \
	_ui_help_cmd "completions-audit" "Audita drift entre CLIs, aliases e completions-spec.json"; \
	_ui_help_cmd "test"             "Valida sintaxe Zsh, Bash, POSIX sh e ksh em todos os módulos"; \
	_ui_help_cmd "doctest"          "Executa doctests Python filtrados via AST"; \
	_ui_help_cmd "format"           "Formata arquivos Markdown com Prettier"; \
	_ui_help_cmd "prettier"         "Formata arquivos Markdown com Prettier"; \
	_ui_help_cmd "clean"            "Remove artefatos temporários e caches do Shell"; \
	_ui_help_cmd "ci"               "Executa suíte completa de testes e quality gate local"; \
	_ui_help_sec "CI/CD & GitHub Actions:"; \
	_ui_help_cmd "actions"          "Resumo enxuto dos últimos runs de CI/CD (via gh)"; \
	_ui_help_cmd "actions-audit"    "Auditoria estruturada de CI/CD (jobs, falhas e sinais)"; \
	_ui_help_cmd "actions-logs"     "Exibe logs de falha dos últimos runs (via gh)"; \
	_ui_help_cmd "actions-logs-all" "Exibe log completo de todos os últimos runs (via gh)"; \
	_ui_help_cmd "actions-rerun"    "Re-executa apenas jobs falhos/cancelados"; \
	_ui_help_cmd "actions-cancel"   "Cancela todos os runs ativos/travados"; \
	printf '\n'
# template:sync:local:end help

### ================================
### SHARED TASKS & HOOKS
### ================================
hooks:
	$(TASKS) hooks $(HOOKS_REPOS)

doctest:
	$(TASKS) doctest

format: $(FORMAT_DEPS) prettier

prettier:
	$(TASKS) prettier $(PRETTIER_REPOS)

lint:
	$(TASKS) prettier --check $(PRETTIER_REPOS)

lint-format: lint

clean:
	$(PY) -c "from pathlib import Path; import subprocess; [subprocess.run([r'$(MAKE)', 'clean'], cwd=d, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) for d in '$(CLEAN_SUBDIRS)'.split() if (Path(d) / 'Makefile').exists()]"
	$(TASKS) clean $(CLEAN_ARGS)

### ================================
### GITHUB ACTIONS CLI
### ================================
actions:
	$(TASKS) actions summary $(ACTIONS_REPOS)

actions-audit:
	$(TASKS) actions audit $(ACTIONS_REPOS)

actions-logs:
	$(TASKS) actions logs-failed $(ACTIONS_REPOS)

actions-logs-all:
	$(TASKS) actions logs-all $(ACTIONS_REPOS)

actions-rerun:
	$(TASKS) actions rerun $(ACTIONS_REPOS)

actions-cancel:
	$(TASKS) actions cancel $(ACTIONS_REPOS)

# template:sync:local:start local
### ================================
### TESTING & BENCHMARK
### ================================
test:
	$(UI) step "Validando sintaxe dos scripts do Shell..."
	if command -v zsh > "/dev/null" 2>&1; then \
		find . -name "*.sh" ! -path "*/.git/*" ! -path "*/bash/*" ! -name "bash.sh" ! -path "*/ksh/*" ! -name "ksh.sh" -exec sh -c 'for _f in "$$@"; do zsh -n "$${_f}" || exit 1; done' sh {} + || exit 1; \
		zsh -n .scripts/emacs-client || exit 1; \
	fi
	if command -v bash > "/dev/null" 2>&1; then \
		find . -name "*.sh" ! -path "*/.git/*" ! -path "*/zsh/*" ! -name "zsh.sh" ! -path "*/ksh/*" ! -name "ksh.sh" -exec sh -c 'for _f in "$$@"; do bash -n "$${_f}" || exit 1; done' sh {} + || exit 1; \
		bash -n .scripts/emacs-client || exit 1; \
	elif sh -c 'f-f() { :; }' 2> "/dev/null"; then \
		find . -name "*.sh" ! -path "*/.git/*" ! -path "*/zsh/*" ! -name "zsh.sh" ! -path "*/ksh/*" ! -name "ksh.sh" -exec sh -c 'for _f in "$$@"; do sh -n "$${_f}" || exit 1; done' sh {} + || exit 1; \
		sh -n .scripts/emacs-client || exit 1; \
	fi
	if command -v ksh > "/dev/null" 2>&1; then \
		find core library target/openbsd/ksh target/common/ksh theme/ksh.sh -name "*.sh" -exec sh -c 'for _f in "$$@"; do ksh -n "$${_f}" || exit 1; done' sh {} + || exit 1; \
	elif command -v oksh > "/dev/null" 2>&1; then \
		find core library target/openbsd/ksh target/common/ksh theme/ksh.sh -name "*.sh" -exec sh -c 'for _f in "$$@"; do oksh -n "$${_f}" || exit 1; done' sh {} + || exit 1; \
	fi
	if command -v fish > "/dev/null" 2>&1; then \
		for _fish_file in target/common/fish/*.fish; do \
			[ -f "$${_fish_file}" ] && fish -n "$${_fish_file}" || exit 1; \
		done; \
	fi
	$(UI) sub "Validando variáveis e funções canônicas..."
	grep -q 'PYTHONPYCACHEPREFIX=' core/environment.sh || { $(UI) err "PYTHONPYCACHEPREFIX ausente em core/environment.sh"; exit 1; }
	for _a in mkar mkzip mktar mktgz mktxz mktbz2 mktzst mktlz4 mktbr mktlz mktlzma mktlzo mktZ mktz; do \
		grep -qE "(^alias $${_a}=|^alias .*[[:space:]]$${_a}=|^$${_a}\(\))" core/environment.sh || { $(UI) err "Comando/Alias $${_a} ausente em core/environment.sh"; exit 1; }; \
	done
	grep -q '^make-archive()' library/functions/archive.sh || { $(UI) err "Função make-archive ausente em library/functions/archive.sh"; exit 1; }
	grep -q '^extract-archive()' library/functions/archive.sh || { $(UI) err "Função extract-archive ausente em library/functions/archive.sh"; exit 1; }
	for _a in l la ll lr lar llr; do \
		grep -qE "(alias $${_a}=|^$${_a}\(\))" core/environment.sh || { $(UI) err "Comando/Alias $${_a} ausente em core/environment.sh"; exit 1; }; \
	done
	if grep -q '^_shell_ls()' core/environment.sh; then \
		$(UI) sub "Validando comportamento limpo em pipe (sem ANSI ou glifos Nerd Fonts)..."; \
		_pipe_sh=""; \
		if command -v zsh > "/dev/null" 2>&1; then \
			_pipe_sh="zsh"; \
		elif command -v bash > "/dev/null" 2>&1; then \
			_pipe_sh="bash"; \
		elif sh -c 'f-f() { :; }' 2> "/dev/null"; then \
			_pipe_sh="sh"; \
		fi; \
		if [ -n "$${_pipe_sh}" ]; then \
			"$${_pipe_sh}" -c 'export SHELL_REPO_DIR="."; . ./core/detect.sh 2> "/dev/null" && . ./core/ui.sh 2> "/dev/null" && . ./core/elevate.sh 2> "/dev/null" && . ./core/path.sh 2> "/dev/null" && . ./library/functions.sh 2> "/dev/null" && . ./core/environment.sh 2> "/dev/null"; \
				for _fn in l la ll lr lar llr; do \
					_out=$$("$${_fn}" core | cat); \
					[ -n "$${_out}" ] || { _ui_err "Saída vazia em $${_fn} | cat"; exit 1; }; \
					printf "%s" "$${_out}" | $(TASKS) check-pipe-clean \
						|| { _ui_err "Escape ANSI ou glifo Nerd Font detectado em $${_fn} | cat"; exit 1; }; \
				done; \
				_out=$$(c Makefile | cat); [ -n "$${_out}" ] && printf "%s" "$${_out}" | $(TASKS) check-pipe-clean || exit 1; \
				_out=$$(g test Makefile | cat); [ -n "$${_out}" ] && printf "%s" "$${_out}" | $(TASKS) check-pipe-clean || exit 1; \
				_out=$$(r test Makefile | cat); [ -n "$${_out}" ] && printf "%s" "$${_out}" | $(TASKS) check-pipe-clean || exit 1; \
				_out=$$(f Makefile | cat); [ -n "$${_out}" ] && printf "%s" "$${_out}" | $(TASKS) check-pipe-clean || exit 1'; \
		fi; \
	fi
	$(UI) sub "Validando E2E round-trip (make-archive <-> extract-archive)..."
	_e2e_sh=""; \
	if command -v zsh > "/dev/null" 2>&1; then \
		_e2e_sh="zsh"; \
	elif command -v bash > "/dev/null" 2>&1; then \
		_e2e_sh="bash"; \
	elif sh -c 'f-f() { :; }' 2> "/dev/null"; then \
		_e2e_sh="sh"; \
	fi; \
	if [ -n "$${_e2e_sh}" ]; then \
		"$${_e2e_sh}" -c 'set -eu; \
			export SHELL_REPO_DIR="$$(pwd -P)"; \
			. ./core/ui.sh 2> "/dev/null" || true; \
			. ./library/functions/archive.sh; \
			_tmp="$$(mktemp -d)"; \
			trap "rm -rf -- \"$${_tmp}\"" EXIT INT TERM; \
			_plain="$${_tmp}/plain_proj"; \
			mkdir -p "$${_plain}/src" "$${_plain}/node_modules/pkg" "$${_plain}/__pycache__" "$${_plain}/pasta com espaço"; \
			printf "ok\n" > "$${_plain}/src/main.sh"; \
			printf "ação\n" > "$${_plain}/pasta com espaço/ação_resumo.txt"; \
			printf "pdf\n" > "$${_plain}/guia.pdf"; \
			printf "junk\n" > "$${_plain}/node_modules/pkg/index.js"; \
			printf "junk\n" > "$${_plain}/__pycache__/mod.pyc"; \
			make-archive -f zip -q -o "$${_plain}/self.zip" "$${_plain}"; \
			[ -s "$${_plain}/self.zip" ]; \
			_out_plain="$${_tmp}/out_plain"; \
			extract-archive -q -C "$${_out_plain}" "$${_plain}/self.zip"; \
			[ -f "$${_out_plain}/plain_proj/src/main.sh" ]; \
			[ -f "$${_out_plain}/plain_proj/pasta com espaço/ação_resumo.txt" ]; \
			[ -f "$${_out_plain}/plain_proj/guia.pdf" ]; \
			[ ! -e "$${_out_plain}/plain_proj/node_modules" ]; \
			[ ! -e "$${_out_plain}/plain_proj/__pycache__" ]; \
			[ ! -e "$${_out_plain}/plain_proj/self.zip" ]; \
			for _fmt in tar tgz; do \
				_ext="$$(_mkar_format_extension "$${_fmt}")"; \
				make-archive -f "$${_fmt}" -q -o "$${_tmp}/pkg$${_ext}" "$${_plain}"; \
				_out_fmt="$${_tmp}/out_$${_fmt}"; \
				extract-archive -q -C "$${_out_fmt}" "$${_tmp}/pkg$${_ext}"; \
				[ -f "$${_out_fmt}/plain_proj/pasta com espaço/ação_resumo.txt" ]; \
			done; \
			if command -v git > "/dev/null" 2>&1; then \
				_git_proj="$${_tmp}/git_proj"; \
				mkdir -p "$${_git_proj}/docs"; \
				git -C "$${_git_proj}" init -q; \
				printf "*.log\nsecret.env\n" > "$${_git_proj}/.gitignore"; \
				printf "code\n" > "$${_git_proj}/app.sh"; \
				printf "ignored\n" > "$${_git_proj}/debug.log"; \
				printf "secret\n" > "$${_git_proj}/secret.env"; \
				printf "note\n" > "$${_git_proj}/docs/skip.txt"; \
				ln -s app.sh "$${_git_proj}/link.sh"; \
				_dry="$$(make-archive -f zip -n -q "$${_git_proj}")"; \
				printf "%s\n" "$${_dry}" | grep -q "git_proj/app.sh"; \
				make-archive -f zip -q -I "secret.env" -x "docs/skip.txt" -o "$${_tmp}/git_out.zip" "$${_git_proj}"; \
				_out_git="$${_tmp}/out_git"; \
				extract-archive -q -C "$${_out_git}" "$${_tmp}/git_out.zip"; \
				[ -f "$${_out_git}/git_proj/app.sh" ]; \
				[ -f "$${_out_git}/git_proj/secret.env" ]; \
				if [ -L "$${_git_proj}/link.sh" ]; then [ -L "$${_out_git}/git_proj/link.sh" ]; else [ -f "$${_out_git}/git_proj/link.sh" ]; fi; \
				[ ! -e "$${_out_git}/git_proj/debug.log" ]; \
				[ ! -e "$${_out_git}/git_proj/docs/skip.txt" ]; \
				[ ! -e "$${_out_git}/git_proj/.git" ]; \
			fi; \
			if make-archive -f invalid_fmt -q "$${_plain}" > "/dev/null" 2>&1; then exit 1; fi; \
			if extract-archive -q "$${_tmp}/nao_existe.zip" > "/dev/null" 2>&1; then exit 1; fi'; \
	fi
	$(UI) sub "Validando E2E de sincronização Git resiliente (_git_pull_resilient)..."
	_git_e2e_sh=""; \
	if command -v zsh > "/dev/null" 2>&1; then \
		_git_e2e_sh="zsh"; \
	elif command -v bash > "/dev/null" 2>&1; then \
		_git_e2e_sh="bash"; \
	elif sh -c 'f-f() { :; }' 2> "/dev/null"; then \
		_git_e2e_sh="sh"; \
	fi; \
	if [ -n "$${_git_e2e_sh}" ] && command -v git > "/dev/null" 2>&1; then \
		"$${_git_e2e_sh}" -c 'set -eu; \
			export SHELL_REPO_DIR="$$(pwd -P)"; \
			_tmp="$$(mktemp -d)"; \
			trap "rm -rf -- \"$${_tmp}\"" EXIT INT TERM; \
			export HOME="$${_tmp}/home"; \
			mkdir -p "$${HOME}"; \
			. ./core/detect.sh 2> "/dev/null" || true; \
			. ./core/ui.sh 2> "/dev/null" || true; \
			. ./core/elevate.sh 2> "/dev/null" || true; \
			. ./library/functions/git.sh; \
			_remote="$${_tmp}/remote.git"; \
			_a="$${_tmp}/clone_a"; \
			_b="$${_tmp}/clone_b"; \
			git init --bare "$${_remote}" > "/dev/null" 2>&1; \
			git clone -q "$${_remote}" "$${_a}" 2> "/dev/null"; \
			git -C "$${_a}" config user.name "test"; \
			git -C "$${_a}" config user.email "test@example.com"; \
			git -C "$${_a}" checkout -b main > "/dev/null" 2>&1 || true; \
			printf "base\n" > "$${_a}/shared.txt"; \
			git -C "$${_a}" add shared.txt; \
			git -C "$${_a}" commit -q -m "init"; \
			git -C "$${_a}" push -q -u origin main; \
			git -C "$${_remote}" symbolic-ref HEAD refs/heads/main; \
			git clone -q "$${_remote}" "$${_b}" 2> "/dev/null"; \
			git -C "$${_b}" config user.name "test"; \
			git -C "$${_b}" config user.email "test@example.com"; \
			printf "ff\n" > "$${_a}/ff.txt"; \
			git -C "$${_a}" add ff.txt; \
			git -C "$${_a}" commit -q -m "ff"; \
			git -C "$${_a}" push -q; \
			_ff_out="$$(_git_pull_resilient "$${_b}" 2>&1)"; \
			[ -z "$${_ff_out}" ]; \
			[ -f "$${_b}/ff.txt" ]; \
			printf "from_a\n" > "$${_a}/a_only.txt"; \
			git -C "$${_a}" add a_only.txt; \
			git -C "$${_a}" commit -q -m "a_only"; \
			git -C "$${_a}" push -q; \
			printf "from_b\n" > "$${_b}/b_only.txt"; \
			git -C "$${_b}" add b_only.txt; \
			git -C "$${_b}" commit -q -m "b_only"; \
			_rb_out="$$(_git_pull_resilient "$${_b}" 2>&1)"; \
			[ -z "$${_rb_out}" ]; \
			[ -f "$${_b}/a_only.txt" ] && [ -f "$${_b}/b_only.txt" ]; \
			printf "conflict_a\n" > "$${_a}/shared.txt"; \
			git -C "$${_a}" add shared.txt; \
			git -C "$${_a}" commit -q -m "conflict_a"; \
			git -C "$${_a}" push -q; \
			printf "conflict_b\n" > "$${_b}/shared.txt"; \
			git -C "$${_b}" add shared.txt; \
			git -C "$${_b}" commit -q -m "conflict_b"; \
			set +e; \
			_conf_out="$$(_git_pull_resilient "$${_b}" 2>&1)"; \
			_conf_rc=$$?; \
			set -e; \
			[ "$${_conf_rc}" -ne 0 ]; \
			[ ! -d "$${_b}/.git/rebase-merge" ] && [ ! -d "$${_b}/.git/rebase-apply" ] && [ ! -f "$${_b}/.git/MERGE_HEAD" ]; \
			printf "%s\n" "$${_conf_out}" | grep -q "Falha na sincronização Git"; \
			printf "%s\n" "$${_conf_out}" | grep -q "WARN"; \
			git -C "$${_b}" reset --hard origin/main > "/dev/null" 2>&1; \
			git -C "$${_b}" checkout -b local-only > "/dev/null" 2>&1; \
			set +e; \
			_up_out="$$(_git_pull_resilient "$${_b}" 2>&1)"; \
			_up_rc=$$?; \
			set -e; \
			[ "$${_up_rc}" -ne 0 ]; \
			printf "%s\n" "$${_up_out}" | grep -q "sem upstream configurado"; \
			git -C "$${_b}" checkout -q main; \
			git -C "$${_b}" remote set-url origin "file://$${_tmp}/nao_existe_remote.git"; \
			set +e; \
			_net_out="$$(_git_pull_resilient "$${_b}" 2>&1)"; \
			_net_rc=$$?; \
			set -e; \
			[ "$${_net_rc}" -ne 0 ]; \
			printf "%s\n" "$${_net_out}" | grep -q "WARN"'; \
	fi
	$(UI) sub "Executando suítes modulares em test/ (multi-shell + Windows)..."
	for _t_sh in sh bash zsh; do \
		if command -v "$${_t_sh}" > "/dev/null" 2>&1; then \
			if ! "$${_t_sh}" -c 'f-f() { :; }' 2> "/dev/null"; then continue; fi; \
			for _tf in test/test-*.sh; do \
				[ -f "$${_tf}" ] && "$${_t_sh}" "$${_tf}" || exit 1; \
			done; \
		fi; \
	done
	if [ "$$($(TASKS) check-py 2> "/dev/null" || true)" = "ok" ]; then \
		$(UI) sub "Executando testes unitários Python em test/..."; \
		$(PY) -m unittest discover -s test -p "test_*.py" -v || exit 1; \
		$(TASKS) doctest || exit 1; \
		$(UI) sub "Verificando ausência de __pycache__ e *.py[cod] no Shell..."; \
		$(TASKS) check-bytecode || exit 1; \
	else \
		$(UI) warn "Python 3.11+ ausente; pulando testes unitários Python."; \
	fi
	_luac_bin="$$(command -v luac 2> "/dev/null" || true)"; \
	if [ -z "$${_luac_bin}" ]; then \
		_luac_bin="$$(printf '%s\n' "$${PATH}" | tr ':' '\n' | while IFS= read -r _d; do \
			[ -d "$${_d}" ] || continue; \
			for _c in "$${_d}"/luac[0-9]*.[0-9]*; do \
				[ -x "$${_c}" ] && [ -f "$${_c}" ] || continue; \
				printf '%s\n' "$${_c}"; \
			done; \
		done | awk -F/ '{ b = $$NF; if (b ~ /^luac[0-9]+\.[0-9]+$$/) { v = b; sub(/^luac/, "", v); split(v, a, "."); printf "%012d.%012d\t%s\n", a[1], a[2], $$0 } }' | LC_ALL=C sort -r | head -n 1 | cut -f2- || true)"; \
	fi; \
	if [ -n "$${_luac_bin}" ]; then \
		find . -path '*/.git' -prune -o -type f -name '*.lua' -exec sh -c '_lc="$$1"; shift; for _f in "$$@"; do "$${_lc}" -p "$${_f}" || exit 1; done' sh "$${_luac_bin}" {} + || exit 1; \
	fi
	case "$$(uname -s 2> "/dev/null" || echo "")" in \
		MINGW*|MSYS*|CYGWIN*) \
			if command -v pwsh > "/dev/null" 2>&1; then pwsh -NoProfile -ExecutionPolicy Bypass -File test/test-windows.ps1 || exit 1; fi; \
			if command -v cmd.exe > "/dev/null" 2>&1; then MSYS2_ARG_CONV_EXCL="*" cmd.exe /c test\\test-windows-cmd.cmd || exit 1; fi; \
			if command -v nu > "/dev/null" 2>&1; then nu test/test-windows-nu.nu || exit 1; fi; \
			;; \
	esac
	$(UI) ok "Sintaxe e invariantes do Shell validadas"

completions:
	$(PY) .scripts/gen-completions.py

completions-check:
	$(PY) .scripts/gen-completions.py --check
	$(PY) .scripts/audit-completions.py

completions-audit:
	$(PY) .scripts/audit-completions.py

audit: test

bench:
	sh benchmark.sh

install: completions
	sh install.sh

ci: test
	sh .githooks/pre-commit
	$(UI) ok "Shell pronto para produção e commits"
# template:sync:local:end local
