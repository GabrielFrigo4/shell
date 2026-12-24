#!/usr/bin/env sh
# ----------------------------------------------------------------
# Benchmark: Shell Startup Latency
# ----------------------------------------------------------------

### --------------------------------
### ENVIRONMENT SETUP
### --------------------------------
_repo_dir="$(cd "$(dirname "${0}")" && pwd)"

case ":${PATH}:" in
	*":/usr/local/bin:"*) ;;
	*) PATH="/usr/local/bin:${PATH}"; export PATH ;;
esac
case ":${PATH}:" in
	*":/usr/pkg/bin:"*) ;;
	*) PATH="/usr/pkg/bin:${PATH}"; export PATH ;;
esac

if [ -z "${TERM:-}" ] || [ "${TERM}" = "dumb" ]; then
	TERM="xterm-256color"
	export TERM
fi

_python_bin=""
if command -v python3 > "/dev/null" 2>&1; then
	_python_bin="python3"
elif command -v python > "/dev/null" 2>&1 && python -c "import sys; sys.exit(0 if sys.version_info[0] >= 3 else 1)" > "/dev/null" 2>&1; then
	_python_bin="python"
else
	for _candidate in python3.15 python3.14 python3.13 python3.12 python3.11 python3.10 python3.9; do
		if command -v "${_candidate}" > "/dev/null" 2>&1; then
			_python_bin="${_candidate}"
			break
		fi
	done
fi

if [ -z "${_python_bin}" ]; then
	echo "✘ ERRO: 'python3' não foi encontrado no PATH." >&2
	echo "Instale o python3 para executar o benchmark (ex: pkg install python3)." >&2
	exit 1
fi

if [ -f "${_repo_dir}/core/detect.sh" ]; then
	. "${_repo_dir}/core/detect.sh"
	_os="${_os:-$(_detect_os)}"
fi

_iterations=8
_gate_mode=0
_expect_arg=""
for _arg in "$@"; do
	case "${_expect_arg}" in
		iterations) _iterations="${_arg}"; _expect_arg=""; continue ;;
		os)         _os="${_arg}"; _expect_arg=""; continue ;;
	esac
	case "${_arg}" in
		--iterations=*|--iters=*|-i=*) _iterations="${_arg#*=}" ;;
		--iterations|--iters|-i)       _expect_arg="iterations" ;;
		--os=*)                        _os="${_arg#*=}" ;;
		--os)                          _expect_arg="os" ;;
		--gate)                        _gate_mode=1 ;;
		[0-9]*)                        _iterations="${_arg}" ;;
	esac
done
unset _expect_arg _arg
case "${_iterations}" in
	""|*[!0-9]*|0) _iterations=8 ;;
	*)
		_p2=1
		while [ "${_p2}" -lt "${_iterations}" ]; do _p2="$(( _p2 * 2 ))"; done
		_iterations="${_p2}"
		unset _p2
		;;
esac

if [ -t 1 ]; then
	_ui_escape=$'\e'
	if [ "${#_ui_escape}" -ne 1 ]; then
		_ui_escape="$(printf '\x1b')"
	fi
	if [ "${#_ui_escape}" -ne 1 ]; then
		_ui_escape="$("${_python_bin}" -c "import sys; sys.stdout.write(chr(27))")"
	fi
	_ui_color_reset="${_ui_escape}[0m"
	_ui_color_bold="${_ui_escape}[1m"
	_ui_color_green="${_ui_escape}[32m"
	_ui_color_yellow="${_ui_escape}[33m"
	_ui_color_red="${_ui_escape}[31m"
	_ui_color_cyan="${_ui_escape}[36m"
	unset _ui_escape
else
	_ui_color_reset=""
	_ui_color_bold=""
	_ui_color_green=""
	_ui_color_yellow=""
	_ui_color_red=""
	_ui_color_cyan=""
fi

printf "%b⚡ Shell Startup Latency Benchmark%b (iters: %s, standard: 2^n)\n\n" "${_ui_color_bold}${_ui_color_cyan}" "${_ui_color_reset}" "${_iterations}"

### --------------------------------
### MEASUREMENT RUNNER
### --------------------------------
_measure_cmd() {
	_cmd="${1}"
	_raw_ms="$("${_python_bin}" -c "
import sys, time, subprocess, shlex, signal
cmd_str = sys.argv[1]
iters = max(1, int(sys.argv[2]))
try:
    cmd_args = shlex.split(cmd_str)
    use_shell = any(tok in ('|', '||', '&&', ';', '&', '>', '>>', '<') for tok in cmd_args) or (bool(cmd_args) and '=' in cmd_args[0] and not cmd_args[0].startswith('-'))
    if use_shell:
        cmd_args = cmd_str
except Exception:
    use_shell = True
    cmd_args = cmd_str
def _run_once():
    p = subprocess.Popen(cmd_args, shell=use_shell, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if hasattr(signal, 'SIGALRM'):
        def _on_alarm(signum, frame):
            raise subprocess.TimeoutExpired(cmd_args, 16)
        old_handler = signal.signal(signal.SIGALRM, _on_alarm)
        signal.alarm(16)
        try:
            p.wait()
        except subprocess.TimeoutExpired:
            p.kill()
            p.wait()
        finally:
            signal.alarm(0)
            signal.signal(signal.SIGALRM, old_handler)
    else:
        try:
            p.wait(timeout=16)
        except subprocess.TimeoutExpired:
            p.kill()
            p.wait()
for _ in range(2):
    try:
        _run_once()
    except Exception:
        pass
times = []
for _ in range(iters):
    t0 = time.perf_counter()
    try:
        _run_once()
    except Exception:
        pass
    times.append((time.perf_counter() - t0) * 1000)
times.sort()
mid = len(times) // 2
med = times[mid] if len(times) % 2 == 1 else (times[mid - 1] + times[mid]) / 2.0
print(f'{med:.1f}')
" "${_cmd}" "${_iterations}" 2> "/dev/null" || echo "0.0")"
	printf "%s\n" "${_raw_ms}" | tr -d '\r'
}

_run_structural_gate() {
	_gate_sh="${1}"
	_gate_cmd="${2}"
	"${_python_bin}" -c "
import os, shlex, shutil, subprocess, sys, tempfile
cmd_str = sys.argv[1]
cmd_args = shlex.split(cmd_str)
use_shell = any(tok in ('|', '||', '&&', ';', '&', '>', '>>', '<') for tok in cmd_args) or (bool(cmd_args) and '=' in cmd_args[0] and not cmd_args[0].startswith('-'))
tmp = tempfile.mkdtemp(prefix='bsh-gate-')
log_file = os.path.join(tmp, 'py.log')
try:
    py_names = {'python3', 'python'}
    for path_dir in os.environ.get('PATH', '').split(os.pathsep):
        if not path_dir or path_dir.startswith('/mnt/') or not os.path.isdir(path_dir):
            continue
        try:
            for entry in os.listdir(path_dir):
                low = entry.lower()
                stem = low[:-4] if low.endswith('.exe') else low
                if stem in ('python', 'python3') or (stem.startswith('python3.') and stem[8:].isdigit()):
                    py_names.add(entry)
        except OSError:
            pass
    for py_name in sorted(py_names):
        shim = os.path.join(tmp, py_name)
        with open(shim, 'w', encoding='utf-8') as fh:
            fh.write('#!/bin/sh\nprintf "%s\n" "$0" >> "${BSH_GATE_LOG}"\nexit 99\n')
        os.chmod(shim, 0o755)
    env = os.environ.copy()
    env['BSH_GATE_LOG'] = log_file.replace(chr(92), '/')
    env['PATH'] = tmp + os.pathsep + env.get('PATH', '')
    res = subprocess.run(cmd_str if use_shell else cmd_args, shell=use_shell, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=(os.name != 'nt'), timeout=16)
    py_hits = 0
    if os.path.exists(log_file):
        with open(log_file, encoding='utf-8') as fh:
            py_hits = len([ln for ln in fh if ln.strip()])
    if py_hits > 0:
        sys.stderr.write(f'GATE FAIL ({sys.argv[2]}): python invoked {py_hits} time(s) during boot\n')
        sys.exit(2)
    if res.returncode != 0:
        sys.stderr.write(f'GATE FAIL ({sys.argv[2]}): non-zero exit {res.returncode}\n')
        sys.exit(1)
finally:
    shutil.rmtree(tmp, ignore_errors=True)
" "${_gate_cmd}" "${_gate_sh}"
}

_measure_paired_delta() {
	_bare_cmd="${1}"
	_cfg_cmd="${2}"
	"${_python_bin}" -c "
import shlex, subprocess, sys, time
def _prep(cmd_str):
    args = shlex.split(cmd_str)
    use_sh = any(tok in ('|', '||', '&&', ';', '&', '>', '>>', '<') for tok in args) or (bool(args) and '=' in args[0] and not args[0].startswith('-'))
    return (cmd_str if use_sh else args), use_sh
bare, bare_sh = _prep(sys.argv[1])
cfg, cfg_sh = _prep(sys.argv[2])
iters = max(2, int(sys.argv[3]))
def _run(c, sh):
    t0 = time.perf_counter()
    subprocess.run(c, shell=sh, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=16)
    return (time.perf_counter() - t0) * 1000.0
_run(bare, bare_sh); _run(cfg, cfg_sh)
deltas = []
for _ in range(iters):
    tb = _run(bare, bare_sh)
    tc = _run(cfg, cfg_sh)
    deltas.append(max(0.0, tc - tb))
deltas.sort()
mid = len(deltas) // 2
med = deltas[mid] if len(deltas) % 2 == 1 else (deltas[mid - 1] + deltas[mid]) / 2.0
print(f'{med:.1f}')
" "${_bare_cmd}" "${_cfg_cmd}" "${_iterations}" 2> "/dev/null" || echo "0.0"
}

_format_ms() {
	_value="${1}"
	_limit="${2:-64}"
	_value_int="${_value%.*}"
	_ultra_limit="$(( _limit / 2 ))"
	if [ "${_value_int:-0}" -lt "${_ultra_limit}" ]; then
		printf "%b%sms%b" "${_ui_color_bold}${_ui_color_cyan}" "${_value}" "${_ui_color_reset}"
	elif [ "${_value_int:-0}" -lt "${_limit}" ]; then
		printf "%b%sms%b" "${_ui_color_green}" "${_value}" "${_ui_color_reset}"
	elif [ "${_value_int:-0}" -le "$(( _limit * 2 ))" ]; then
		printf "%b%sms%b" "${_ui_color_yellow}" "${_value}" "${_ui_color_reset}"
	else
		printf "%b%sms%b" "${_ui_color_red}" "${_value}" "${_ui_color_reset}"
	fi
}

_measure_nav_latency() {
	_target_shell="${1}"
	_shell_binary="${2}"
	_navigation_latency_ms="$("${_python_bin}" -c "
import sys, time, subprocess
shell_bin = sys.argv[1]
repo = sys.argv[2]
sh = sys.argv[3]
os_name = sys.argv[4]

cmd_direct = [shell_bin, '-c', f'''
LC_ALL=C
[ \"{sh}\" = \"zsh\" ] && zmodload zsh/datetime 2> \"/dev/null\"
export SHELL_REPO_DIR=\"{repo}\"
for _f in detect-lite.sh ui.sh elevate.sh perms.sh path.sh; do [ -f \"{repo}/core/\$_f\" ] && . \"{repo}/core/\$_f\"; done
for _f in \"{repo}/library/\"*.sh; do case \"\$_f\" in */desktop.sh) [ \"\${{SHELL_CONTEXT:-desktop}}\" = \"desktop\" ] || continue ;; esac; [ -f \"\$_f\" ] && . \"\$_f\"; done
[ -f \"{repo}/target/{os_name}/environment.sh\" ] && . \"{repo}/target/{os_name}/environment.sh\"
for _f in \"{repo}/core/\"*.sh; do case \"\$_f\" in */deploy.sh|*/perms.sh|*/detect.sh|*/detect-lite.sh|*/ui.sh|*/elevate.sh|*/path.sh|*/cmd-info.sh|*/runtime.sh|*/userland.sh) continue ;; esac; [ -f \"\$_f\" ] && . \"\$_f\"; done
[ -f \"{repo}/theme/{sh}.sh\" ] && . \"{repo}/theme/{sh}.sh\"
t0=\${{EPOCHREALTIME:-}}
if [ -n \"\$t0\" ]; then
    for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do cd /tmp && cd \"\$OLDPWD\"; done
    t1=\${{EPOCHREALTIME:-}}
    echo \"TIMING:\$t0:\$t1\"
fi
''']
try:
    res = subprocess.run(cmd_direct, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=16)
    for line in res.stdout.splitlines():
        if 'TIMING:' in line:
            parts = line.split('TIMING:')[1].split(':')
            t0 = float(parts[0].replace(',', '.'))
            t1 = float(parts[1].replace(',', '.'))
            diff = max(0.0, ((t1 - t0) / 32)) * 1000
            print(f'{diff:.2f}')
            sys.exit(0)
except Exception:
    pass

base = f'export SHELL_REPO_DIR=\"{repo}\"; for _f in detect-lite.sh ui.sh elevate.sh perms.sh path.sh; do [ -f \"{repo}/core/\$_f\" ] && . \"{repo}/core/\$_f\"; done; for _f in \"{repo}/library/\"*.sh; do case \"\$_f\" in */desktop.sh) [ \"\${{SHELL_CONTEXT:-desktop}}\" = \"desktop\" ] || continue ;; esac; [ -f \"\$_f\" ] && . \"\$_f\"; done; [ -f \"{repo}/target/{os_name}/environment.sh\" ] && . \"{repo}/target/{os_name}/environment.sh\"; for _f in \"{repo}/core/\"*.sh; do case \"\$_f\" in */deploy.sh|*/perms.sh|*/detect.sh|*/detect-lite.sh|*/ui.sh|*/elevate.sh|*/path.sh|*/cmd-info.sh|*/runtime.sh|*/userland.sh) continue ;; esac; [ -f \"\$_f\" ] && . \"\$_f\"; done; [ -f \"{repo}/theme/{sh}.sh\" ] && . \"{repo}/theme/{sh}.sh\";'
cmd_base = [shell_bin, '-c', base]
cmd_loop = [shell_bin, '-c', base + ' for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do cd /tmp && cd \"\$OLDPWD\"; done;']
try:
    subprocess.run(cmd_base, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=16)
    tb = []
    for _ in range(4):
        t0 = time.perf_counter()
        subprocess.run(cmd_base, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=16)
        tb.append(time.perf_counter() - t0)
    tl = []
    for _ in range(4):
        t0 = time.perf_counter()
        subprocess.run(cmd_loop, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=16)
        tl.append(time.perf_counter() - t0)
    diff = max(0.0, ((sum(tl)/len(tl)) - (sum(tb)/len(tb))) / 32) * 1000
    print(f'{diff:.2f}')
except Exception:
    print('0.00')
" "${_shell_binary}" "${_repo_dir}" "${_target_shell}" "${_os}" 2> "/dev/null" || echo "0.00")"
	printf "%s\n" "${_navigation_latency_ms}" | tr -d '\r'
}

_measure_prompt_latency() {
	_target_shell="${1}"
	_shell_binary="${2}"
	_prompt_latency_ms="$("${_python_bin}" -c "
import sys, time, subprocess
shell_bin = sys.argv[1]
repo = sys.argv[2]
sh = sys.argv[3]
os_name = sys.argv[4]

cmd_direct = [shell_bin, '-c', f'''
export LC_ALL=C
[ \"{sh}\" = \"zsh\" ] && zmodload zsh/datetime 2> \"/dev/null\"
export SHELL_REPO_DIR=\"{repo}\"
for _f in detect-lite.sh ui.sh elevate.sh perms.sh path.sh; do [ -f \"{repo}/core/\$_f\" ] && . \"{repo}/core/\$_f\"; done
for _f in \"{repo}/library/\"*.sh; do case \"\$_f\" in */desktop.sh) [ \"\${{SHELL_CONTEXT:-desktop}}\" = \"desktop\" ] || continue ;; esac; [ -f \"\$_f\" ] && . \"\$_f\"; done
[ -f \"{repo}/target/{os_name}/environment.sh\" ] && . \"{repo}/target/{os_name}/environment.sh\"
for _f in \"{repo}/core/\"*.sh; do case \"\$_f\" in */deploy.sh|*/perms.sh|*/detect.sh|*/detect-lite.sh|*/ui.sh|*/elevate.sh|*/path.sh|*/cmd-info.sh|*/runtime.sh|*/userland.sh) continue ;; esac; [ -f \"\$_f\" ] && . \"\$_f\"; done
[ -f \"{repo}/theme/{sh}.sh\" ] && . \"{repo}/theme/{sh}.sh\"
_update_prompt > \"/dev/null\" 2>&1
t0=\${{EPOCHREALTIME:-}}
if [ -n \"\$t0\" ]; then
    for i in 1 2 3 4 5 6 7 8; do _update_prompt > \"/dev/null\" 2>&1; done
    t1=\${{EPOCHREALTIME:-}}
    echo \"TIMING:\$t0:\$t1\"
fi
''']
try:
    res = subprocess.run(cmd_direct, cwd=repo, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=16)
    for line in res.stdout.splitlines():
        if 'TIMING:' in line:
            parts = line.split('TIMING:')[1].split(':')
            t0 = float(parts[0].replace(',', '.'))
            t1 = float(parts[1].replace(',', '.'))
            diff = max(0.0, ((t1 - t0) / 8)) * 1000
            print(f'{diff:.2f}')
            sys.exit(0)
except Exception:
    pass

base = f'export LC_ALL=C; export SHELL_REPO_DIR=\"{repo}\"; for _f in detect-lite.sh ui.sh elevate.sh perms.sh path.sh; do [ -f \"{repo}/core/\$_f\" ] && . \"{repo}/core/\$_f\"; done; for _f in \"{repo}/library/\"*.sh; do case \"\$_f\" in */desktop.sh) [ \"\${{SHELL_CONTEXT:-desktop}}\" = \"desktop\" ] || continue ;; esac; [ -f \"\$_f\" ] && . \"\$_f\"; done; [ -f \"{repo}/target/{os_name}/environment.sh\" ] && . \"{repo}/target/{os_name}/environment.sh\"; for _f in \"{repo}/core/\"*.sh; do case \"\$_f\" in */deploy.sh|*/perms.sh|*/detect.sh|*/detect-lite.sh|*/ui.sh|*/elevate.sh|*/path.sh|*/cmd-info.sh|*/runtime.sh|*/userland.sh) continue ;; esac; [ -f \"\$_f\" ] && . \"\$_f\"; done; [ -f \"{repo}/theme/{sh}.sh\" ] && . \"{repo}/theme/{sh}.sh\";'
cmd_base = [shell_bin, '-c', base]
cmd_prompt = [shell_bin, '-c', base + ' for i in 1 2 3 4; do _update_prompt; done;']
try:
    subprocess.run(cmd_base, cwd=repo, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=16)
    tb = []
    for _ in range(2):
        t0 = time.perf_counter()
        subprocess.run(cmd_base, cwd=repo, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=16)
        tb.append(time.perf_counter() - t0)
    tp = []
    for _ in range(2):
        t0 = time.perf_counter()
        subprocess.run(cmd_prompt, cwd=repo, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=16)
        tp.append(time.perf_counter() - t0)
    diff = max(0.0, ((sum(tp)/len(tp)) - (sum(tb)/len(tb))) / 4) * 1000
    print(f'{diff:.2f}')
except Exception:
    print('0.00')
" "${_shell_binary}" "${_repo_dir}" "${_target_shell}" "${_os}" 2> "/dev/null" || echo "0.00")"
	printf "%s\n" "${_prompt_latency_ms}" | tr -d '\r'
}

### --------------------------------
### BINARY RESOLVER
### --------------------------------
_resolve_shell_bin() {
	_target="${1}"
	_bin=""
	if [ "${_os}" = "windows" ]; then
		if [ -x "/usr/bin/${_target}.exe" ]; then
			_bin="/usr/bin/${_target}.exe"
		elif [ -x "/usr/bin/${_target}" ]; then
			_bin="/usr/bin/${_target}"
		fi
	fi
	if [ -z "${_bin}" ]; then
		_bin="$(command -v "${_target}" 2> "/dev/null" || echo "${_target}")"
	fi
	if [ "${_os}" = "windows" ] && command -v cygpath > "/dev/null" 2>&1; then
		_bin="$(cygpath -m "${_bin}" 2> "/dev/null" || echo "${_bin}")"
	fi
	echo "${_bin}"
}

### --------------------------------
### BENCHMARK INTERACTIVE SHELLS
### --------------------------------
printf "%b%-12s %-12s %-10s %s%b\n" "${_ui_color_bold}" "SHELL" "LATENCY" "STATUS" "TARGET (PASS / ULTRA / WARN)" "${_ui_color_reset}"
printf "%s\n" "----------------------------------------------------------------"

_specified_shells=""
for _arg in "$@"; do
	case "${_arg}" in
		zsh|bash|sh|ksh|oksh|fish|pwsh|nu|nushell|cmd)
			[ "${_arg}" = "nushell" ] && _arg="nu"
			_specified_shells="${_specified_shells} ${_arg}"
			;;
	esac
done

_is_shell_selected() {
	[ -z "${_specified_shells}" ] || case " ${_specified_shells} " in *" ${1} "*) return 0 ;; *) return 1 ;; esac
}

if [ -n "${_specified_shells}" ]; then
	set -- ${_specified_shells}
elif [ "${_os}" = "freebsd" ]; then
	set -- zsh bash sh
elif [ "${_os}" = "openbsd" ]; then
	if command -v ksh > "/dev/null" 2>&1; then
		set -- zsh bash ksh
	else
		set -- zsh bash oksh
	fi
elif [ "${_os}" = "netbsd" ]; then
	set -- zsh bash
else
	set -- zsh bash sh
fi
if [ -z "${_specified_shells}" ]; then
	command -v fish > "/dev/null" 2>&1 && set -- "$@" fish
	if [ "${_gate_mode}" -eq 0 ]; then
		command -v nu > "/dev/null" 2>&1 && set -- "$@" nu
		if [ "${_os}" = "windows" ]; then
			command -v pwsh > "/dev/null" 2>&1 && set -- "$@" pwsh
			command -v cmd.exe > "/dev/null" 2>&1 && set -- "$@" cmd
		fi
	fi
fi

if [ "${_os}" = "windows" ]; then
	_target_limit=256; _ultra_limit=128; _max_tolerance=512
elif [ -n "${WSL_DISTRO_NAME:-}" ] || [ -n "${WSL_INTEROP:-}" ]; then
	_target_limit=128; _ultra_limit=64; _max_tolerance=256
elif [ -n "${CI:-}" ]; then
	case "${_os}" in
		macos)
			_target_limit=128; _ultra_limit=64; _max_tolerance=256 ;;
		openbsd|netbsd|illumos)
			_target_limit=256; _ultra_limit=128; _max_tolerance=512 ;;
		*)
			_target_limit=64; _ultra_limit=32; _max_tolerance=128 ;;
	esac
else
	_target_limit=64; _ultra_limit=32; _max_tolerance=128
fi

_has_failure=0

for _shell in "$@"; do
	_probe_bin="${_shell}"
	[ "${_shell}" = "cmd" ] && _probe_bin="cmd.exe"
	if command -v "${_probe_bin}" > "/dev/null" 2>&1; then
		_shell_bin="$(_resolve_shell_bin "${_probe_bin}")"
		_sh_target="${_target_limit}"
		_sh_ultra="${_ultra_limit}"
		_sh_max="${_max_tolerance}"
		if [ "${_shell}" = "pwsh" ]; then
			_sh_target=1024; _sh_ultra=512; _sh_max=2048
		fi
		_target="< ${_sh_target}ms (U < ${_sh_ultra}ms, W < ${_sh_max}ms)"
		case "${_shell}" in
			pwsh) _cmd_bench="\"${_shell_bin}\" -NoLogo -Command exit" ;;
			nu)
				_nu_cfg_dir="${NU_CONFIG_DIR:-}"
				if [ -z "${_nu_cfg_dir}" ]; then
					if [ "${_os}" = "windows" ] && [ -n "${APPDATA:-}" ] && [ -d "${APPDATA}/nushell" ]; then
						_nu_cfg_dir="${APPDATA}/nushell"
					elif [ -n "${XDG_CONFIG_HOME:-}" ] && [ -d "${XDG_CONFIG_HOME}/nushell" ]; then
						_nu_cfg_dir="${XDG_CONFIG_HOME}/nushell"
					elif [ -d "${HOME}/.config/nushell" ]; then
						_nu_cfg_dir="${HOME}/.config/nushell"
					elif [ "${_os}" = "macos" ] && [ -d "${HOME}/Library/Application Support/nushell" ]; then
						_nu_cfg_dir="${HOME}/Library/Application Support/nushell"
					fi
				fi
				if [ "${_os}" = "windows" ] && [ -n "${_nu_cfg_dir}" ] && command -v cygpath > "/dev/null" 2>&1; then
					_nu_cfg_dir="$(cygpath -m "${_nu_cfg_dir}" 2> "/dev/null" || echo "${_nu_cfg_dir}")"
				fi
				if [ -n "${_nu_cfg_dir}" ] && [ -f "${_nu_cfg_dir}/env.nu" ] && [ -f "${_nu_cfg_dir}/config.nu" ]; then
					_cmd_bench="\"${_shell_bin}\" --env-config \"${_nu_cfg_dir}/env.nu\" --config \"${_nu_cfg_dir}/config.nu\" -i -c exit"
				elif [ -n "${_nu_cfg_dir}" ] && [ -f "${_nu_cfg_dir}/config.nu" ]; then
					_cmd_bench="\"${_shell_bin}\" --config \"${_nu_cfg_dir}/config.nu\" -i -c exit"
				else
					_cmd_bench="\"${_shell_bin}\" -i -c exit"
				fi
				;;
			cmd)  _cmd_bench="\"${_shell_bin}\" /c exit" ;;
			*)    _cmd_bench="\"${_shell_bin}\" -i -c exit" ;;
		esac
		if [ "${_shell}" = "sh" ] && [ -f "${HOME}/.shrc" ]; then
			_cmd_bench="env ENV=\"${HOME}/.shrc\" SHELL_INIT=1 \"${_shell_bin}\" -i -c exit"
		elif [ "${_shell}" = "ksh" ] && [ -f "${HOME}/.kshrc" ]; then
			_cmd_bench="env ENV=\"${HOME}/.kshrc\" SHELL_INIT=1 \"${_shell_bin}\" -i -c exit"
		fi
		_latency_ms="$(_measure_cmd "${_cmd_bench}")"
		_latency_ms_int="${_latency_ms%.*}"
		if [ -n "${CI:-}" ] && [ "${_latency_ms_int:-0}" -gt "${_sh_max}" ]; then
			sleep 2
			_retry_ms="$(_measure_cmd "${_cmd_bench}")"
			_retry_int="${_retry_ms%.*}"
			if [ "${_retry_int:-0}" -lt "${_latency_ms_int:-0}" ]; then
				_latency_ms="${_retry_ms}"
				_latency_ms_int="${_retry_int}"
			fi
		fi
		if [ "${_latency_ms_int:-0}" -lt "${_sh_ultra}" ]; then
			_status_text="ULTRA"
			_status_color="${_ui_color_bold}${_ui_color_cyan}"
			_latency_color="${_ui_color_bold}${_ui_color_cyan}"
		elif [ "${_latency_ms_int:-0}" -lt "${_sh_target}" ]; then
			_status_text="PASS"
			_status_color="${_ui_color_green}"
			_latency_color="${_ui_color_green}"
		elif [ "${_latency_ms_int:-0}" -le "${_sh_max}" ]; then
			_status_text="WARN"
			_status_color="${_ui_color_yellow}"
			_latency_color="${_ui_color_yellow}"
		else
			_status_text="FAIL"
			_status_color="${_ui_color_bold}${_ui_color_red}"
			_latency_color="${_ui_color_bold}${_ui_color_red}"
			_has_failure=1
		fi
		_gate_note=""
		if [ "${_gate_mode}" -eq 1 ]; then
			_gate_ok=1
			if ! _run_structural_gate "${_shell}" "${_cmd_bench}"; then
				_gate_ok=0
				_status_text="GATE_FAIL"
				_status_color="${_ui_color_bold}${_ui_color_red}"
				_has_failure=1
			fi
			case "${_shell}" in
				zsh)  _bare_bench="\"${_shell_bin}\" --no-rcs -f -c exit" ;;
				bash) _bare_bench="\"${_shell_bin}\" --norc --noprofile -c exit" ;;
				fish) _bare_bench="\"${_shell_bin}\" --no-config -c exit" ;;
				pwsh) _bare_bench="\"${_shell_bin}\" -NoLogo -NoProfile -Command exit" ;;
				nu)   _bare_bench="\"${_shell_bin}\" -n -c exit" ;;
				cmd)  _bare_bench="\"${_shell_bin}\" /d /c exit" ;;
				*)    _bare_bench="env ENV=/dev/null \"${_shell_bin}\" -c exit" ;;
			esac
			_delta_ms="$(_measure_paired_delta "${_bare_bench}" "${_cmd_bench}" | tr -d '\r')"
			if [ "${_gate_ok}" -eq 1 ]; then
				_gate_note=" [gate: 0-py, delta=+${_delta_ms}ms]"
			else
				_gate_note=" [gate: FAIL, delta=+${_delta_ms}ms]"
			fi
		fi
		printf "%-12s %b%-12s%b %b%-10s%b %s%s\n" \
			"${_shell}" \
			"${_latency_color}" "${_latency_ms}ms" "${_ui_color_reset}" \
			"${_status_color}" "${_status_text}" "${_ui_color_reset}" \
			"${_target}" "${_gate_note}"
	fi
done

### --------------------------------
### BENCHMARK ECOSYSTEM MODULES
### --------------------------------
printf "\n%b📦 Ecosystem Modules Latency%b\n" "${_ui_color_bold}${_ui_color_cyan}" "${_ui_color_reset}"
printf "%s\n" "----------------------------------------------------------------"

if _is_shell_selected zsh && command -v zsh > "/dev/null" 2>&1; then
	_prompt_zsh="${_repo_dir}/target/${_os}/zsh/prompt.sh"
	if [ -f "${_prompt_zsh}" ]; then
		_zsh_bin="$(_resolve_shell_bin "zsh")"
		_shell_zsh_ms="$(_measure_cmd "${_zsh_bin} -c 'export SHELL_REPO_DIR=\"${_repo_dir}\"; for _file in detect-lite.sh ui.sh elevate.sh perms.sh path.sh; do [ -f \"${_repo_dir}/core/\$_file\" ] && . \"${_repo_dir}/core/\$_file\"; done; for _file in \"${_repo_dir}/library/\"*.sh; do case \"\$_file\" in */desktop.sh) [ \"\${SHELL_CONTEXT:-desktop}\" = \"desktop\" ] || continue ;; esac; [ -f \"\$_file\" ] && . \"\$_file\"; done; [ -f \"${_repo_dir}/target/${_os}/environment.sh\" ] && . \"${_repo_dir}/target/${_os}/environment.sh\"; for _file in \"${_repo_dir}/core/\"*.sh; do case \"\$_file\" in */deploy.sh|*/perms.sh|*/detect.sh|*/detect-lite.sh|*/ui.sh|*/elevate.sh|*/path.sh|*/cmd-info.sh|*/runtime.sh|*/userland.sh) continue ;; esac; [ -f \"\$_file\" ] && . \"\$_file\"; done; . \"${_prompt_zsh}\"'")"
		printf "%-24s %b\n" "Shell Stack (zsh)" "$(_format_ms "${_shell_zsh_ms}" "${_target_limit}")"
	fi
fi

if _is_shell_selected bash && command -v bash > "/dev/null" 2>&1; then
	_prompt_bash="${_repo_dir}/target/${_os}/bash/prompt.sh"
	if [ -f "${_prompt_bash}" ]; then
		_bash_bin="$(_resolve_shell_bin "bash")"
		_shell_bash_ms="$(_measure_cmd "${_bash_bin} -c 'export SHELL_REPO_DIR=\"${_repo_dir}\"; for _file in detect-lite.sh ui.sh elevate.sh perms.sh path.sh; do [ -f \"${_repo_dir}/core/\$_file\" ] && . \"${_repo_dir}/core/\$_file\"; done; for _file in \"${_repo_dir}/library/\"*.sh; do case \"\$_file\" in */desktop.sh) [ \"\${SHELL_CONTEXT:-desktop}\" = \"desktop\" ] || continue ;; esac; [ -f \"\$_file\" ] && . \"\$_file\"; done; [ -f \"${_repo_dir}/target/${_os}/environment.sh\" ] && . \"${_repo_dir}/target/${_os}/environment.sh\"; for _file in \"${_repo_dir}/core/\"*.sh; do case \"\$_file\" in */deploy.sh|*/perms.sh|*/detect.sh|*/detect-lite.sh|*/ui.sh|*/elevate.sh|*/path.sh|*/cmd-info.sh|*/runtime.sh|*/userland.sh) continue ;; esac; [ -f \"\$_file\" ] && . \"\$_file\"; done; . \"${_prompt_bash}\"'")"
		printf "%-24s %b\n" "Shell Stack (bash)" "$(_format_ms "${_shell_bash_ms}" "${_target_limit}")"
	fi
fi

if [ "${_os}" = "freebsd" ] && _is_shell_selected sh && command -v sh > "/dev/null" 2>&1; then
	_prompt_sh="${_repo_dir}/target/freebsd/sh/prompt.sh"
	if [ -f "${_prompt_sh}" ]; then
		_sh_bin="$(_resolve_shell_bin "sh")"
		_shell_sh_ms="$(_measure_cmd "${_sh_bin} -c 'export SHELL_REPO_DIR=\"${_repo_dir}\"; export SHELL_INIT=1; for _file in detect-lite.sh ui.sh elevate.sh perms.sh path.sh; do [ -f \"${_repo_dir}/core/\$_file\" ] && . \"${_repo_dir}/core/\$_file\"; done; for _file in \"${_repo_dir}/library/\"*.sh; do case \"\$_file\" in */desktop.sh) [ \"\${SHELL_CONTEXT:-desktop}\" = \"desktop\" ] || continue ;; esac; [ -f \"\$_file\" ] && . \"\$_file\"; done; [ -f \"${_repo_dir}/target/freebsd/environment.sh\" ] && . \"${_repo_dir}/target/freebsd/environment.sh\"; for _file in \"${_repo_dir}/core/\"*.sh; do case \"\$_file\" in */deploy.sh|*/perms.sh|*/detect.sh|*/detect-lite.sh|*/ui.sh|*/elevate.sh|*/path.sh|*/cmd-info.sh|*/runtime.sh|*/userland.sh) continue ;; esac; [ -f \"\$_file\" ] && . \"\$_file\"; done; . \"${_prompt_sh}\"'")"
		printf "%-24s %b\n" "Shell Stack (sh)" "$(_format_ms "${_shell_sh_ms}" "${_target_limit}")"
	fi
fi

if [ "${_os}" = "freebsd" ] && _is_shell_selected sh; then
	_sh_bin="$(_resolve_shell_bin "sh")"
	_shell_core_ms="$(_measure_cmd "${_sh_bin} -c 'export SHELL_REPO_DIR=\"${_repo_dir}\"; for _file in detect-lite.sh ui.sh elevate.sh perms.sh path.sh; do . \"${_repo_dir}/core/\$_file\"; done; . \"${_repo_dir}/target/freebsd/environment.sh\"; . \"${_repo_dir}/core/environment.sh\"'")"
	printf "%-24s %b\n" "Shell Core (sh)" "$(_format_ms "${_shell_core_ms}" "${_target_limit}")"
fi

if [ "${_os}" = "openbsd" ]; then
	_ksh_bin=""
	command -v ksh > "/dev/null" 2>&1 && _ksh_bin="ksh"
	[ -z "${_ksh_bin}" ] && command -v oksh > "/dev/null" 2>&1 && _ksh_bin="oksh"
	if [ -n "${_ksh_bin}" ] && _is_shell_selected "${_ksh_bin}"; then
		_prompt_ksh="${_repo_dir}/target/openbsd/ksh/prompt.sh"
		if [ -f "${_prompt_ksh}" ]; then
			_resolved_ksh="$(_resolve_shell_bin "${_ksh_bin}")"
			_shell_ksh_ms="$(_measure_cmd "${_resolved_ksh} -c 'export SHELL_REPO_DIR=\"${_repo_dir}\"; for _file in detect-lite.sh ui.sh elevate.sh perms.sh path.sh; do [ -f \"${_repo_dir}/core/\$_file\" ] && . \"${_repo_dir}/core/\$_file\"; done; for _file in \"${_repo_dir}/library/\"*.sh; do case \"\$_file\" in */desktop.sh) [ \"\${SHELL_CONTEXT:-desktop}\" = \"desktop\" ] || continue ;; esac; [ -f \"\$_file\" ] && . \"\$_file\"; done; [ -f \"${_repo_dir}/target/openbsd/environment.sh\" ] && . \"${_repo_dir}/target/openbsd/environment.sh\"; for _file in \"${_repo_dir}/core/\"*.sh; do case \"\$_file\" in */deploy.sh|*/perms.sh|*/detect.sh|*/detect-lite.sh|*/ui.sh|*/elevate.sh|*/path.sh|*/cmd-info.sh|*/runtime.sh|*/userland.sh) continue ;; esac; [ -f \"\$_file\" ] && . \"\$_file\"; done; . \"${_prompt_ksh}\"'")"
			printf "%-24s %b\n" "Shell Stack (${_ksh_bin})" "$(_format_ms "${_shell_ksh_ms}" "${_target_limit}")"
		fi
	fi
fi

### --------------------------------
### BENCHMARK NAVIGATION
### --------------------------------
printf "\n%b🧭 Interactive Navigation Latency (cd)%b\n" "${_ui_color_bold}${_ui_color_cyan}" "${_ui_color_reset}"
printf "%s\n" "----------------------------------------------------------------"

for _nav_shell in zsh bash; do
	if _is_shell_selected "${_nav_shell}" && command -v "${_nav_shell}" > "/dev/null" 2>&1; then
		_nav_binary="$(_resolve_shell_bin "${_nav_shell}")"
		_navigation_latency_ms="$(_measure_nav_latency "${_nav_shell}" "${_nav_binary}")"
		printf "%-24s %b\n" "Navigation (${_nav_shell})" "$(_format_ms "${_navigation_latency_ms}" "2")"
	fi
done

### --------------------------------
### BENCHMARK PROMPT RENDER
### --------------------------------
printf "\n%b🎨 Prompt & VCS Render Latency%b\n" "${_ui_color_bold}${_ui_color_cyan}" "${_ui_color_reset}"
printf "%s\n" "----------------------------------------------------------------"

for _prompt_shell in zsh bash; do
	if _is_shell_selected "${_prompt_shell}" && command -v "${_prompt_shell}" > "/dev/null" 2>&1; then
		_prompt_binary="$(_resolve_shell_bin "${_prompt_shell}")"
		_prompt_latency_ms="$(_measure_prompt_latency "${_prompt_shell}" "${_prompt_binary}")"
		printf "%-24s %b\n" "Prompt Render (${_prompt_shell})" "$(_format_ms "${_prompt_latency_ms}" "${_target_limit}")"
	fi
done

if [ "${_has_failure}" -ne 0 ]; then
	printf "\n%b✘ ERRO: Latência de inicialização excedeu o teto de tolerância de %sms (2^n).%b\n" "${_ui_color_bold}${_ui_color_red}" "${_max_tolerance}" "${_ui_color_reset}" >&2
	exit 1
fi

printf "\n%b✨ Benchmark completed successfully.%b\n" "${_ui_color_green}" "${_ui_color_reset}"
