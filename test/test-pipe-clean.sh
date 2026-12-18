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
	PYTHONDONTWRITEBYTECODE=1 PYTHONUTF8=1 PYTHONIOENCODING=utf-8 python3 -B - "${_ROOT}/core/ui.sh" <<'PY'
import errno, os, select, subprocess, sys, time
try:
    import pty
except ImportError:
    sys.exit(0)
ui_sh = sys.argv[1]
def run_pty(extra):
    master, slave = pty.openpty()
    os.set_blocking(master, False)
    env = {"PATH": os.environ.get("PATH", ""), "TERM": "xterm-256color", **extra}
    chunks = []
    try:
        proc = subprocess.Popen(
            ["sh", "-c", '. "$1"; _ui_ok ping', "_", ui_sh],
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
PY
fi

printf 'OK: test-pipe-clean.sh\n'
