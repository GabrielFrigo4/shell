# ----------------------------------------------------------------
# Module: CPU Microarchitecture Feature Detection
# ----------------------------------------------------------------
"""Cross-OS CPU feature flag lookup delegated to `_hyp._isa`."""

from __future__ import annotations

from typing import TYPE_CHECKING

from . import _isa

if TYPE_CHECKING:
    from collections.abc import Mapping

X86_64_V3_FLAGS = tuple(
    sorted(_isa._X86_V2_CORE | _isa._X86_V3_CORE | {"sse3", "lzcnt", "osxsave"})
)


def cpu_flags(env: Mapping[str, str] | None = None) -> str:
    """Return normalized lowercase CPU feature flags across supported OSes.

    Args:
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Space-delimited normalized lowercase feature flag string.
    """
    return _isa.raw_cpu_flags(env)


def cpu_supports_x86_64_v3(env: Mapping[str, str] | None = None) -> bool:
    """Return True when the host supports x86-64-v3 or cannot be ruled out.

    Non-x86_64 architectures and unreadable/uncertain flag outputs return True
    to avoid false warnings.

    Args:
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        True if non-x86_64, `known` is False, or host tier is >= `x86-64-v3`.
    """
    host = _isa.detect_host_isa(env)
    if host.arch != "x86_64" or not host.known:
        return True
    order = _isa.ISA_ORDER["x86_64"]
    return order.index(host.level) >= order.index("x86-64-v3")
