#!/usr/bin/env sh
# ----------------------------------------------------------------
# Test: Universal Shell Navigation, Cache & Utility Helpers
# ----------------------------------------------------------------
set -eu

_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "${_ROOT}/core/ui.sh"
. "${_ROOT}/core/detect.sh"
. "${_ROOT}/library/functions/utils.sh"

_tmp="$(mktemp -d)"
_saved_pwd="${PWD}"
trap 'cd "${_saved_pwd}"; rm -rf "${_tmp}"' EXIT

(
	cd "${_tmp}"
	take-dir "${_tmp}/nested/work dir"
	[ "${PWD}" = "${_tmp}/nested/work dir" ] || {
		printf 'FAIL: take-dir did not enter created directory\n' >&2
		exit 1
	}
	if take-dir 2> "/dev/null"; then
		printf 'FAIL: take-dir with no arguments must fail\n' >&2
		exit 1
	fi
)

if command -v git > "/dev/null" 2>&1; then
	_git_dir="${_tmp}/gitproj"
	mkdir -p "${_git_dir}/sub/deep"
	git -C "${_git_dir}" init -q
	(
		cd "${_git_dir}/sub/deep"
		cd-git-root
		_top="$(cd "${_git_dir}" && pwd -P)"
		_cur="$(pwd -P)"
		[ "${_cur}" = "${_top}" ] || {
			printf 'FAIL: cd-git-root landed at %s instead of %s\n' "${_cur}" "${_top}" >&2
			exit 1
		}
	)

	(
		cd "${_tmp}"
		if cd-git-root > "/dev/null" 2>&1; then
			printf 'FAIL: cd-git-root outside repo must return non-zero\n' >&2
			exit 1
		fi
	)
fi

_probe_cache="${_tmp}/cache_probe"
mkdir -p "${_probe_cache}"
printf 'test\n' > "${_probe_cache}/cache.env"
_old_cache="${_SHELL_CACHE_DIR}"
_SHELL_CACHE_DIR="${_probe_cache}"
_cache_clean
if [ -d "${_probe_cache}" ]; then
	printf 'FAIL: _cache_clean did not remove cache directory\n' >&2
	exit 1
fi
_SHELL_CACHE_DIR="${_old_cache}"

if command -v python3 > "/dev/null" 2>&1; then
	PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 python3 -B - "${_ROOT}/core/ui.sh" "${_ROOT}/core/detect.sh" <<'PY'
import errno, os, select, subprocess, sys, time
try:
    import pty
except ImportError:
    sys.exit(0)
ui_sh, detect_sh = sys.argv[1], sys.argv[2]
def run_pty(extra, script='. "$1"; _ui_ok ping'):
    master, slave = pty.openpty()
    os.set_blocking(master, False)
    env = {"PATH": os.environ.get("PATH", ""), "TERM": "xterm-256color", **extra}
    chunks = []
    try:
        proc = subprocess.Popen(
            ["sh", "-c", script, "_", ui_sh, detect_sh],
            stdin=slave, stdout=slave, stderr=slave, env=env, close_fds=True,
        )
        deadline = time.monotonic() + 10.0
        while True:
            exited = proc.poll() is not None
            remaining = max(0.0, deadline - time.monotonic())
            timeout = 0.05 if exited else min(0.2, remaining)
            rlist, _, _ = select.select([master], [], [], timeout)
            if rlist:
                try:
                    data = os.read(master, 4096)
                except BlockingIOError:
                    if time.monotonic() < deadline:
                        continue
                    break
                except OSError as exc:
                    if exc.errno in (errno.EIO, errno.EBADF):
                        break
                    raise
                if not data:
                    break
                chunks.append(data)
                continue
            if exited:
                break
            if remaining <= 0.0:
                proc.kill()
                raise TimeoutError("PTY child timed out")
        rc = proc.wait(timeout=5)
        if rc != 0:
            raise subprocess.CalledProcessError(rc, proc.args)
    finally:
        for fd in (slave, master):
            try:
                os.close(fd)
            except OSError:
                pass
    return b"".join(chunks).decode("utf-8", errors="replace")
icon = "\u2714"
normal = run_pty({})
assert "\x1b[" in normal and icon in normal and "\u2705" not in normal, repr(normal)
for extra in ({"RAW_TTY": "1"}, {"NO_ICONS": "1"}, {"FORCE_RAW_TTY": "1"}, {"TERM": "linux"}, {"TERM": "wsvt25"}, {"TERM": "vt100"}):
    raw = run_pty(extra)
    assert "\x1b[" in raw and "OK" in raw and icon not in raw, (extra, repr(raw))
override = run_pty({"TERM": "linux", "RAW_TTY": "0"})
assert "\x1b[" in override and icon in override, repr(override)
for extra in ({"NO_COLOR": "1"}, {"CLICOLOR": "0"}, {"TERM": "dumb"}):
    no_col = run_pty(extra)
    assert "\x1b[" not in no_col and "OK" in no_col and icon not in no_col, (extra, repr(no_col))

all_ui = '. "$1"; _ui_step s; _ui_sub u; _ui_ok o; _ui_info i; _ui_banner b'
pty_all = run_pty({}, all_ui)
assert "==>" in pty_all and "\u21b3" in pty_all and "\u2714" in pty_all and "\u2022" in pty_all and "\x1b[" in pty_all, repr(pty_all)
pipe_all = subprocess.run(
    ["sh", "-c", all_ui, "_", ui_sh],
    env={"PATH": os.environ.get("PATH", ""), "TERM": "xterm-256color"},
    capture_output=True, text=True, check=True,
).stdout
assert "\x1b[" not in pipe_all and "->" in pipe_all and "OK" in pipe_all and "INFO" in pipe_all and "\u21b3" not in pipe_all and "\u2714" not in pipe_all, repr(pipe_all)

for extra in ({"FORCE_RAW_TTY": "1", "RAW_TTY": "0"}, {"LC_RAW_TTY": "1"}, {"UNIVERSAL_RAW_TTY": "1"}):
    raw_p = run_pty(extra)
    assert "\x1b[" in raw_p and "OK" in raw_p and icon not in raw_p, (extra, repr(raw_p))
lc_override = run_pty({"TERM": "linux", "LC_RAW_TTY": "0"})
assert "\x1b[" in lc_override and icon in lc_override, repr(lc_override)
empty_term = run_pty({"TERM": ""})
assert "\x1b[" not in empty_term and "OK" in empty_term and icon not in empty_term, repr(empty_term)

import tempfile
with tempfile.TemporaryDirectory() as rt_dir:
    for term_val in ("cons25", "vt220"):
        det_out = run_pty({"TERM": term_val, "XDG_RUNTIME_DIR": rt_dir}, '. "$2"; . "$1"; _ui_ok ping')
        assert "OK" in det_out and icon not in det_out, (term_val, repr(det_out))
    x_raw = run_pty({"DISPLAY": ":0", "RAW_TTY": "1", "XDG_RUNTIME_DIR": rt_dir}, '. "$2"; . "$1"; _ui_ok ping')
    assert "\x1b[" in x_raw and "OK" in x_raw and icon not in x_raw, repr(x_raw)

os_pty = run_pty({}, '. "$1"; _ui_os_icon debian')
assert "\uf306 " in os_pty, repr(os_pty)
os_raw = run_pty({"RAW_TTY": "1"}, '. "$1"; _ui_os_icon debian')
assert os_raw == "", repr(os_raw)
os_noicon = run_pty({"NO_ICONS": "1"}, '. "$1"; _ui_os_icon debian')
assert os_noicon == "", repr(os_noicon)
os_nocolor = run_pty({"NO_COLOR": "1"}, '. "$1"; _ui_os_icon debian')
assert os_nocolor == "", repr(os_nocolor)
os_raw_ns = run_pty({"RAW_TTY": "1"}, '. "$1"; _ui_os_icon --raw --no-space debian')
assert os_raw_ns == "\uf306", repr(os_raw_ns)

master, slave = pty.openpty()
os.set_blocking(master, False)
try:
    split_proc = subprocess.Popen(
        ["sh", "-c", '. "$1"; _ui_ok out_msg; _ui_err err_msg; _ui_os_icon --fd 2 debian', "_", ui_sh],
        stdin=slave, stdout=subprocess.PIPE, stderr=slave,
        env={"PATH": os.environ.get("PATH", ""), "TERM": "xterm-256color"},
        close_fds=True,
    )
    out_bytes, _ = split_proc.communicate(timeout=10)
    err_chunks = []
    while True:
        rlist, _, _ = select.select([master], [], [], 0.05)
        if not rlist:
            break
        try:
            d = os.read(master, 4096)
        except OSError:
            break
        if not d:
            break
        err_chunks.append(d)
    assert split_proc.returncode == 0
    out_str = out_bytes.decode("utf-8", errors="replace")
    err_str = b"".join(err_chunks).decode("utf-8", errors="replace")
    assert "\x1b[" not in out_str and "OK" in out_str and "\uf306" in out_str, repr(out_str)
    assert "\x1b[" in err_str and "\u2718" in err_str, repr(err_str)
finally:
    for fd in (slave, master):
        try:
            os.close(fd)
        except OSError:
            pass
PY
fi


printf 'OK: test-pipe-clean.sh\n'
