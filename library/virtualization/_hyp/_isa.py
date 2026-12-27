# ----------------------------------------------------------------
# Module: Host ISA Tier Detection & Guest Compatibility Matrix
# ----------------------------------------------------------------
"""Pure-stdlib ISA level detection and guest/distro compatibility checks."""

from __future__ import annotations

import ctypes
import os
import platform
import re
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import TYPE_CHECKING, Literal

if TYPE_CHECKING:
    from collections.abc import Mapping

CompatStatus = Literal["OK", "INSUFFICIENT_ISA", "UNSUPPORTED_ARCH"]

ISA_ORDER: dict[str, tuple[str, ...]] = {
    "x86_64": ("x86-64-v1", "x86-64-v2", "x86-64-v3", "x86-64-v4"),
    "arm64": ("armv8.0-a", "armv8.1-a", "armv8.2-a"),
    "riscv64": ("rva20", "rva22", "rva23"),
}

_X86_V2_CORE: frozenset[str] = frozenset({"cx16", "lahf_lm", "popcnt", "sse4_1", "sse4_2", "ssse3"})
_X86_V3_CORE: frozenset[str] = frozenset({"avx", "avx2", "bmi1", "bmi2", "f16c", "fma", "movbe"})
_X86_V4_CORE: frozenset[str] = frozenset({"avx512f", "avx512bw", "avx512cd", "avx512dq", "avx512vl"})
_RV_22_CORE: frozenset[str] = frozenset({"zba", "zbb", "zbs", "zihintpause"})
_RV_23_CORE: frozenset[str] = frozenset({"zfhmin", "zvbb"})

TARGET_ISA_FLOOR: dict[str, dict[str, str | None]] = {
    "debian": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "devuan": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": None},
    "ubuntu": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva23"},
    "kali": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": None},
    "arch": {"x86_64": "x86-64-v1", "arm64": None, "riscv64": None},
    "artix": {"x86_64": "x86-64-v1", "arm64": None, "riscv64": None},
    "alpine": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "chimera": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "gentoo": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "void": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": None},
    "rocky": {"x86_64": "x86-64-v3", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "almalinux": {"x86_64": "x86-64-v3", "arm64": "armv8.0-a", "riscv64": None},
    "oraclelinux": {"x86_64": "x86-64-v3", "arm64": "armv8.0-a", "riscv64": None},
    "amazonlinux": {"x86_64": "x86-64-v2", "arm64": "armv8.0-a", "riscv64": None},
    "azurelinux": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": None},
    "fedora": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": None},
    "flatcar": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": None},
    "talos": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": None},
    "freebsd": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "openbsd": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "netbsd": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "omnios": {"x86_64": "x86-64-v1", "arm64": None, "riscv64": None},
    "windows": {"x86_64": "x86-64-v2", "arm64": "armv8.1-a", "riscv64": None},
}

OS_ISA_REQUIREMENTS = TARGET_ISA_FLOOR

_TARGET_ALIASES: dict[str, str] = {
    "lx": "debian",
    "lxc": "devuan",
    "fb": "freebsd",
    "fbc": "freebsd",
    "ob": "openbsd",
    "nb": "netbsd",
    "ix": "omnios",
    "ixc": "omnios",
    "wn": "windows",
}

_WIN_FEATURES: tuple[tuple[int, str], ...] = (
    (13, "sse3"),
    (14, "cx16"),
    (17, "osxsave"),
    (30, "aes"),
    (31, "crc32"),
    (34, "lse"),
    (36, "ssse3"),
    (37, "sse4_1"),
    (38, "sse4_2"),
    (39, "avx"),
    (40, "avx2"),
    (41, "avx512f"),
    (42, "erms"),
    (60, "bmi2"),
    (62, "lse2"),
    (67, "fp16"),
)

_DMESG_CPU_RE = re.compile(
    r"(?:^(?:cpu\d*|CPU):|\b(?:AMD |Structured Extended |Extended |)Features\d*\b)"
)


@dataclass(frozen=True)
class HostISA:
    """Detected host architecture, ISA tier, normalized flags, and certainty."""

    arch: str
    level: str
    flags: frozenset[str]
    known: bool = True

    @property
    def tier(self) -> str:
        """Alias for `level` matching `setup` HostISA contract."""
        return self.level


@dataclass(frozen=True)
class CompatResult:
    """Typed compatibility verdict for a target against a host ISA."""

    status: CompatStatus
    reason: str


def normalize_arch(raw: str) -> str:
    """Normalize platform machine tokens to x86_64, arm64, or riscv64."""
    low = (raw or "").strip().lower()
    if low in ("amd64", "x86_64", "x64", "em64t", "i86pc"):
        return "x86_64"
    if low in ("arm64", "aarch64"):
        return "arm64"
    if low in ("riscv64", "riscv64gc", "riscv"):
        return "riscv64"
    return low or "x86_64"


def normalize_flags(raw: str) -> frozenset[str]:
    """Normalize whitespace/comma-separated CPU feature tokens (`.` -> `_`)."""
    cleaned = re.sub(r"[,\n\t<>]+", " ", raw or "").strip()
    if not cleaned:
        return frozenset()
    tokens = {tok.strip().lower().replace(".", "_") for tok in cleaned.split() if tok.strip()}
    if "lahf" in tokens and "lahf_lm" not in tokens:
        tokens.add("lahf_lm")
    return frozenset(tokens)


def _read_text(path: str) -> str:
    try:
        return Path(path).read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return ""


def _run_text(argv: list[str]) -> str:
    try:
        proc = subprocess.run(
            argv,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=3,
            check=False,
        )
        return proc.stdout if proc.returncode == 0 else ""
    except (OSError, subprocess.SubprocessError):
        return ""


def _parse_dmesg_flags(log: str) -> str:
    """Extract feature tokens solely from CPU feature lines in BSD dmesg output."""
    tokens: list[str] = []
    for line in log.splitlines():
        if not _DMESG_CPU_RE.search(line):
            continue
        for group in re.findall(r"<([^>]+)>", line):
            tokens.append(group.lower())
    return " ".join(tokens)


def _win_cpu_flags() -> str:
    """Probe verified x86_64/arm64 features on Windows via kernel32."""
    if os.name != "nt":
        return ""
    try:
        fn = ctypes.windll.kernel32.IsProcessorFeaturePresent
        fn.argtypes, fn.restype = [ctypes.c_uint32], ctypes.c_int
    except (AttributeError, OSError):
        return ""
    found: list[str] = []
    for feat_id, name in _WIN_FEATURES:
        try:
            if fn(feat_id):
                found.append(name)
        except OSError:
            pass
    return " ".join(found)


def _read_cpu_flags(env: Mapping[str, str] | None = None) -> tuple[str, bool]:
    """Return `(raw_flags, from_win32)` across supported operating systems."""
    mapping = os.environ if env is None else env
    for key in ("SETUP_CPU_FLAGS_OVERRIDE", "HYP_CPU_FLAGS_OVERRIDE"):
        if key in mapping:
            return mapping[key].lower(), False
    cpuinfo = _read_text("/proc/cpuinfo")
    if cpuinfo:
        for line in cpuinfo.splitlines():
            if re.match(r"^(flags|Features|isa)\s*:", line):
                return line.split(":", 1)[1].lower(), False
        return "", False
    sysname = platform.system()
    if sysname.startswith("Darwin"):
        return _run_text(["sysctl", "-n", "machdep.cpu.features", "machdep.cpu.leaf7_features"]).lower(), False
    if sysname.startswith(("FreeBSD", "OpenBSD")):
        log = _run_text(["dmesg"]) or _read_text("/var/run/dmesg.boot")
        return _parse_dmesg_flags(log), False
    if sysname.startswith("SunOS"):
        return _run_text(["isainfo", "-v"]).lower(), False
    if sysname.startswith("NetBSD"):
        out = _run_text(["cpuctl", "identify", "0"])
        return _parse_dmesg_flags(out), False
    return _win_cpu_flags(), True


def raw_cpu_flags(env: Mapping[str, str] | None = None) -> str:
    """Return normalized lowercase CPU feature flags across supported OSes."""
    raw, _ = _read_cpu_flags(env)
    return " ".join(sorted(normalize_flags(raw)))


def _has_x86_v2(flag_set: frozenset[str]) -> bool:
    return ("sse3" in flag_set or "pni" in flag_set) and _X86_V2_CORE.issubset(flag_set)


def _has_x86_v3(flag_set: frozenset[str]) -> bool:
    return (
        _has_x86_v2(flag_set)
        and _X86_V3_CORE.issubset(flag_set)
        and ("lzcnt" in flag_set or "abm" in flag_set)
        and ("osxsave" in flag_set or "xsave" in flag_set)
    )


def _has_x86_v4(flag_set: frozenset[str]) -> bool:
    return _has_x86_v3(flag_set) and _X86_V4_CORE.issubset(flag_set)


def _has_arm_v81(flag_set: frozenset[str]) -> bool:
    return ("lse" in flag_set or "atomics" in flag_set) and "crc32" in flag_set


def _has_arm_v82(flag_set: frozenset[str]) -> bool:
    return _has_arm_v81(flag_set) and ("dcpop" in flag_set or "dpb" in flag_set)


def _infer_level(arch: str, flag_set: frozenset[str]) -> str:
    if arch == "x86_64":
        if _has_x86_v4(flag_set):
            return "x86-64-v4"
        if _has_x86_v3(flag_set):
            return "x86-64-v3"
        if _has_x86_v2(flag_set):
            return "x86-64-v2"
        return "x86-64-v1"
    if arch == "arm64":
        if _has_arm_v82(flag_set):
            return "armv8.2-a"
        if _has_arm_v81(flag_set):
            return "armv8.1-a"
        return "armv8.0-a"
    if arch == "riscv64":
        if _RV_23_CORE.issubset(flag_set) and ("v" in flag_set or "rvv" in flag_set):
            return "rva23"
        if _RV_22_CORE.issubset(flag_set):
            return "rva22"
        return "rva20"
    return "unknown"


def _win_level_proven(arch: str, flag_set: frozenset[str]) -> bool:
    """Return True only when Win32 feature flags can prove the full ISA tier."""
    if arch == "arm64":
        return _has_arm_v81(flag_set)
    return False


def detect_host_isa(env: Mapping[str, str] | None = None) -> HostISA:
    """Detect host architecture, ISA tier, and normalized CPU feature flags."""
    mapping = os.environ if env is None else env
    raw_arch = (
        mapping.get("SETUP_CPU_ARCH_OVERRIDE")
        or mapping.get("HYP_CPU_ARCH_OVERRIDE")
        or platform.machine()
        or "x86_64"
    )
    arch = normalize_arch(raw_arch)
    raw, from_win32 = _read_cpu_flags(mapping)
    flag_set = normalize_flags(raw)
    if not flag_set:
        default_tier = ISA_ORDER[arch][0] if arch in ISA_ORDER else "unknown"
        return HostISA(arch=arch, level=default_tier, flags=frozenset(), known=False)
    known = _win_level_proven(arch, flag_set) if from_win32 else True
    return HostISA(arch=arch, level=_infer_level(arch, flag_set), flags=flag_set, known=known)


def check_compat(target: str, host_isa: HostISA | None = None) -> CompatResult:
    """Check whether TARGET is supported on HOST_ISA."""
    key = _TARGET_ALIASES.get(target.strip().lower(), target.strip().lower())
    floor_map = TARGET_ISA_FLOOR.get(key)
    if floor_map is None:
        return CompatResult("OK", "")
    isa = host_isa if host_isa is not None else detect_host_isa()
    order = ISA_ORDER.get(isa.arch)
    if order is None:
        return CompatResult("UNSUPPORTED_ARCH", f"arch '{isa.arch}' não suportada")
    required = floor_map.get(isa.arch)
    if required is None:
        return CompatResult("UNSUPPORTED_ARCH", f"{key} indisponível em {isa.arch}")
    if not isa.known:
        return CompatResult("OK", "")
    try:
        if order.index(isa.level) >= order.index(required):
            return CompatResult("OK", "")
    except ValueError:
        return CompatResult("UNSUPPORTED_ARCH", f"nível ISA '{isa.level}' inválido em {isa.arch}")
    return CompatResult("INSUFFICIENT_ISA", f"exige {required} (host: {isa.level})")
