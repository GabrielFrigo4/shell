# ----------------------------------------------------------------
# Module: CPU Microarchitecture Feature Detection
# ----------------------------------------------------------------
"""Cross-OS CPU feature flag lookup and x86-64-v3 capability check."""

from __future__ import annotations

import os
import platform
import re
import shutil
import subprocess
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from collections.abc import Mapping

X86_64_V3_FLAGS = ("avx2", "bmi1", "bmi2", "fma", "movbe", "f16c")


def _run_text(argv: list[str]) -> str:
    """Execute ARGV and return captured stdout text, or empty string on error.

    Args:
        argv: Command vector whose first element must exist on `PATH`.

    Returns:
        Decoded stdout string, or empty string if absent or unexecutable.
    """
    if not argv or shutil.which(argv[0]) is None:
        return ""
    try:
        proc = subprocess.run(
            argv,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            check=False,
        )
        return proc.stdout
    except OSError:
        return ""


def _read_text(path: str) -> str:
    """Read UTF-8 text from PATH, returning empty string on I/O failure.

    Args:
        path: Filesystem path to inspect.

    Returns:
        File contents decoded with replacement, or empty string on `OSError`.
    """
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as handle:
            return handle.read()
    except OSError:
        return ""


def cpu_flags(env: Mapping[str, str] | None = None) -> str:
    """Return lowercase CPU feature flags across supported operating systems.

    Honors `HYP_CPU_FLAGS_OVERRIDE` (including when set to the empty string)
    before reading `/proc/cpuinfo` or querying platform tools.

    Args:
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Whitespace- or comma-delimited lowercase feature flag string.
    """
    mapping = os.environ if env is None else env
    if "HYP_CPU_FLAGS_OVERRIDE" in mapping:
        return mapping["HYP_CPU_FLAGS_OVERRIDE"].lower()
    cpuinfo = _read_text("/proc/cpuinfo")
    if cpuinfo:
        for line in cpuinfo.splitlines():
            if re.match(r"^flags\s*:", line):
                return line.split(":", 1)[1].lower()
        return ""
    sysname = platform.system()
    if sysname.startswith("Darwin"):
        return _run_text(
            ["sysctl", "-n", "machdep.cpu.features", "machdep.cpu.leaf7_features"]
        ).lower()
    if sysname.startswith(("FreeBSD", "OpenBSD")):
        log = _run_text(["dmesg"]) or _read_text("/var/run/dmesg.boot")
        tokens: list[str] = []
        for line in log.splitlines():
            if line.startswith("cpu0:"):
                tokens.append(line.lower())
            if "Features" in line:
                for match in re.findall(r"<([^>]+)>", line):
                    tokens.append(match.lower())
        return " ".join(tokens)
    if sysname.startswith("SunOS"):
        return _run_text(["isainfo", "-v"]).lower()
    if sysname.startswith("NetBSD"):
        out = _run_text(["cpuctl", "identify", "0"])
        return " ".join(
            match.lower()
            for line in out.splitlines()
            if "features" in line
            for match in re.findall(r"<([^>]+)>", line)
        )
    return ""


def cpu_supports_x86_64_v3(env: Mapping[str, str] | None = None) -> bool:
    """Return True when the host supports x86-64-v3 or cannot be ruled out.

    Non-x86_64 architectures and unreadable/empty flag outputs return True to
    avoid false warnings. Honors `HYP_CPU_ARCH_OVERRIDE` and
    `HYP_CPU_FLAGS_OVERRIDE`.

    Args:
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        True if non-x86_64, flags are empty, or all `X86_64_V3_FLAGS` appear;
        False otherwise.
    """
    mapping = os.environ if env is None else env
    arch = mapping.get("HYP_CPU_ARCH_OVERRIDE", "") or platform.machine() or ""
    if arch not in ("x86_64", "amd64"):
        return True
    raw = re.sub(r"[,\n\t]+", " ", cpu_flags(mapping)).strip()
    if not raw:
        return True
    flag_set = set(raw.split())
    return all(req in flag_set for req in X86_64_V3_FLAGS)
