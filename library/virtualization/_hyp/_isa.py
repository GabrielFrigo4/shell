# ----------------------------------------------------------------
# Module: Pure Host ISA Detection & Target Compatibility Matrix
# ----------------------------------------------------------------
"""CPU ISA microarchitecture detection and guest/container compatibility checks."""

from __future__ import annotations

import ctypes
import os
import platform
import subprocess
from dataclasses import dataclass
from typing import Literal

CompatStatus = Literal["OK", "INSUFFICIENT_ISA", "UNSUPPORTED_ARCH"]

ISA_ORDER: dict[str, tuple[str, ...]] = {
    "x86_64": ("x86-64-v1", "x86-64-v2", "x86-64-v3", "x86-64-v4"),
    "arm64": ("armv8.0-a", "armv8.1-a", "armv8.2-a"),
    "riscv64": ("rva20", "rva22", "rva23"),
}

_X86_V2 = frozenset({"cx16", "lahf_lm", "popcnt", "sse4_1", "sse4_2", "ssse3"})
_X86_V3 = frozenset({"avx", "avx2", "bmi1", "bmi2", "f16c", "fma", "movbe", "xsave"})
_X86_V4 = frozenset({"avx512f", "avx512bw", "avx512cd", "avx512dq", "avx512vl"})
_ARM_V81 = frozenset({"atomics", "lse", "crc32", "rdm"})
_ARM_V82 = frozenset({"asimdhp", "fp16", "dpb", "dcpop"})
_RV_22 = frozenset({"zba", "zbb", "zbs", "zfhmin"})
_RV_23 = frozenset({"v", "zfhmin", "zba", "zbb", "zbs"})

TARGET_ISA_FLOOR: dict[str, dict[str, str | None]] = {
    "debian": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "devuan": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "alpine": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "rocky": {"x86_64": "x86-64-v3", "arm64": "armv8.0-a", "riscv64": None},
    "freebsd": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "openbsd": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "netbsd": {"x86_64": "x86-64-v1", "arm64": "armv8.0-a", "riscv64": "rva20"},
    "omnios": {"x86_64": "x86-64-v1", "arm64": None, "riscv64": None},
    "windows": {"x86_64": "x86-64-v2", "arm64": "armv8.1-a", "riscv64": None},
}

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


@dataclass(frozen=True)
class HostISA:
    """Detected host architecture, ISA tier, and normalized feature tokens."""

    arch: str
    level: str
    flags: frozenset[str]


@dataclass(frozen=True)
class CompatResult:
    """Typed compatibility verdict for a target against a host ISA."""

    status: CompatStatus
    reason: str


def normalize_arch(raw: str) -> str:
    """Normalize OS machine names into `x86_64`, `arm64`, `riscv64`, or lowercase."""
    key = raw.strip().lower()
    if key in ("x86_64", "amd64", "x64", "i86pc"):
        return "x86_64"
    if key in ("arm64", "aarch64"):
        return "arm64"
    if key in ("riscv64", "riscv"):
        return "riscv64"
    return key or "unknown"


def _run_text(cmd: list[str]) -> str:
    try:
        proc = subprocess.run(
            cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, timeout=3, check=False
        )
        return proc.stdout if proc.returncode == 0 else ""
    except (OSError, subprocess.SubprocessError):
        return ""


def _read_flags() -> frozenset[str]:
    override = os.environ.get("SETUP_CPU_FLAGS_OVERRIDE")
    if override is not None:
        return frozenset(tok.strip().lower().replace(".", "_") for tok in override.replace(",", " ").split() if tok.strip())
    sysname = platform.system().lower()
    if sysname.startswith("linux"):
        try:
            with open("/proc/cpuinfo", encoding="utf-8", errors="ignore") as fh:
                for line in fh:
                    if line.startswith(("flags", "Features", "isa")):
                        return frozenset(t.strip().lower().replace(".", "_") for t in line.split(":", 1)[1].split())
        except OSError:
            return frozenset()
    if sysname.startswith(("freebsd", "openbsd")):
        text = ""
        try:
            with open("/var/run/dmesg.boot", encoding="utf-8", errors="ignore") as fh:
                text = fh.read()
        except OSError:
            text = _run_text(["dmesg"])
        raw = frozenset(t.strip().lower().replace(".", "_") for t in text.replace(",", " ").replace("<", " ").replace(">", " ").split())
        if "lahf" in raw and "lahf_lm" not in raw:
            raw = raw | {"lahf_lm"}
        return raw
    if sysname.startswith("netbsd"):
        text = _run_text(["cpuctl", "identify", "0"])
        raw = frozenset(t.strip().lower().replace(".", "_") for t in text.replace(",", " ").replace("<", " ").replace(">", " ").split())
        if "lahf" in raw and "lahf_lm" not in raw:
            raw = raw | {"lahf_lm"}
        return raw
    if sysname.startswith("sunos"):
        text = _run_text(["isainfo", "-v"])
        return frozenset(t.strip().lower().replace(".", "_") for t in text.split())
    if sysname.startswith("darwin"):
        text = _run_text(["sysctl", "-n", "machdep.cpu.features", "machdep.cpu.leaf7_features"])
        return frozenset(t.strip().lower().replace(".", "_") for t in text.split())
    if os.name == "nt" and hasattr(ctypes, "windll"):
        k32 = ctypes.windll.kernel32
        found: set[str] = set()
        for feat, name in ((10, "sse2"), (36, "sse3"), (37, "sse4_1"), (38, "sse4_2"), (39, "avx"), (40, "avx2")):
            try:
                if k32.IsProcessorFeaturePresent(feat):
                    found.add(name)
            except OSError:
                pass
        return frozenset(found)
    return frozenset()


def _infer_level(arch: str, flags: frozenset[str]) -> str:
    if arch == "x86_64":
        if not flags:
            return "x86-64-v1"
        if _X86_V4.issubset(flags):
            return "x86-64-v4"
        if _X86_V3.issubset(flags) and _X86_V2.issubset(flags):
            return "x86-64-v3"
        if _X86_V2.issubset(flags):
            return "x86-64-v2"
        return "x86-64-v1"
    if arch == "arm64":
        if _ARM_V82.issubset(flags):
            return "armv8.2-a"
        if _ARM_V81 & flags:
            return "armv8.1-a"
        return "armv8.0-a"
    if arch == "riscv64":
        if _RV_23.issubset(flags):
            return "rva23"
        if _RV_22.issubset(flags):
            return "rva22"
        return "rva20"
    return "unknown"


def detect_host_isa() -> HostISA:
    """Detect host architecture, ISA tier, and normalized CPU feature flags."""
    raw_arch = os.environ.get("SETUP_CPU_ARCH_OVERRIDE") or platform.machine() or "x86_64"
    arch = normalize_arch(raw_arch)
    flags = _read_flags()
    return HostISA(arch=arch, level=_infer_level(arch, flags), flags=flags)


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
    try:
        if order.index(isa.level) >= order.index(required):
            return CompatResult("OK", "")
    except ValueError:
        return CompatResult("UNSUPPORTED_ARCH", f"nível ISA '{isa.level}' inválido em {isa.arch}")
    return CompatResult("INSUFFICIENT_ISA", f"exige {required} (host: {isa.level})")
