# ----------------------------------------------------------------
# Module: Multi-OS Network Switching, Routing & Ports Core
# ----------------------------------------------------------------
"""Pure classification, parsing, and planning helpers for `network.sh`."""

from __future__ import annotations

import os
import re
import shlex
from datetime import date
from pathlib import Path
from typing import TYPE_CHECKING

import _compat

if TYPE_CHECKING:
    from collections.abc import Iterable, Sequence

FREEBSD_WIRED_PREFIXES: tuple[str, ...] = ("re", "em", "igb", "ix", "vtnet", "bge")
FREEBSD_USB_PREFIXES: tuple[str, ...] = ("ue",)
FREEBSD_WIFI_PREFIXES: tuple[str, ...] = ("wifibox", "wlan")
FREEBSD_EXPLICIT_PREFIXES = frozenset(
    ("ue", "re", "wlan", "wifibox", "em", "igb", "ix", "vtnet", "bge")
)

OPENBSD_ETH_PREFIXES: tuple[str, ...] = (
    "re",
    "em",
    "igb",
    "ix",
    "vio",
    "bge",
    "alc",
    "ale",
    "age",
    "msk",
    "nfe",
    "rl",
    "xl",
    "fxp",
)
OPENBSD_USB_PREFIXES: tuple[str, ...] = (
    "urndis",
    "cdce",
    "ure",
    "axe",
    "axen",
    "smsc",
    "mue",
)

NETBSD_USB_PREFIXES: tuple[str, ...] = ("urndis", "cdce", "axe", "axen", "ure", "mue")
NETBSD_ETH_PREFIXES: tuple[str, ...] = (
    "re",
    "wm",
    "vioif",
    "bge",
    "em",
    "ixg",
    "ixl",
    "alc",
    "msk",
    "nfe",
    "rtk",
    "fxp",
)
NETBSD_WIFI_PREFIXES: tuple[str, ...] = (
    "iwn",
    "iwm",
    "iwlwifi",
    "athn",
    "urtwn",
    "rtw",
    "rsu",
    "run",
    "bwfm",
    "wpi",
)

_ILLUMOS_USB_TOKENS: tuple[str, ...] = ("usb", "cdc", "rndis", "usbecm")

_MACOS_PATTERNS = _compat.frozen_mapping(
    {
        "usb": re.compile(r"iPhone USB|Android|USB|RNDIS|CDC|Tether", re.IGNORECASE),
        "eth": re.compile(r"Ethernet|LAN|Thunderbolt|AX88|USB 10", re.IGNORECASE),
        "wifi": re.compile(r"Wi-Fi|AirPort", re.IGNORECASE),
        "wlan": re.compile(r"Wi-Fi|AirPort", re.IGNORECASE),
    }
)

_WINDOWS_FILTERS = _compat.frozen_mapping(
    {
        "usb": (
            '($_.InterfaceDescription -match "USB|RNDIS|Apple|Android|Remote NDIS|CDC") '
            '-or ($_.Name -match "USB|Celular|Tether")'
        ),
        "eth": (
            '($_.InterfaceDescription -notmatch "Wi-Fi|Wireless|802\\.11|USB|RNDIS|'
            'Virtual|Bluetooth|Loopback|Hyper-V|TAP|VPN|WAN Miniport") '
            '-and ($_.Name -notmatch "Wi-Fi|WLAN|Bluetooth|Loopback|vEthernet")'
        ),
        "wifi": (
            '($_.InterfaceDescription -match "Wi-Fi|Wireless|802\\.11|WLAN") '
            '-or ($_.Name -match "Wi-Fi|WLAN")'
        ),
        "wlan": (
            '($_.InterfaceDescription -match "Wi-Fi|Wireless|802\\.11|WLAN") '
            '-or ($_.Name -match "Wi-Fi|WLAN")'
        ),
    }
)

_WINDOWS_STATUS_PS = (
    'Get-NetAdapter | Where-Object { $_.Status -eq "Up" } | '
    "Select-Object Name,InterfaceDescription,ifIndex,Status | Format-Table -AutoSize; "
    'Get-NetRoute -DestinationPrefix "0.0.0.0/0","::/0" -ErrorAction SilentlyContinue | '
    "Select-Object AddressFamily,InterfaceAlias,ifIndex,NextHop,RouteMetric | "
    "Format-Table -AutoSize"
)

_WINDOWS_AUTO_PS = (
    'Get-NetAdapter | Where-Object { $_.Status -eq "Up" } | '
    "ForEach-Object { Set-NetIPInterface -InterfaceIndex $_.ifIndex "
    "-AutomaticMetric Enabled -ErrorAction Stop }; Clear-DnsClientCache"
)

_QUARTER_RE = re.compile(r"^[1-2][0-9]{3}Q[1-4]$")
_IFACE_UNIT_RE = re.compile(r"^([a-z]+)[0-9].*$")
_IFACE_HEADER_RE = re.compile(r"^([a-z]+[0-9]+):")
_TRAILING_DIGITS_RE = re.compile(r"[0-9]*$")
_LINUX_ENP_USB_RE = re.compile(r"^enp.*u")
_BAD_GIT_REF_RE = re.compile(r"[\x00-\x20\x7f~^:?*\[\\]|@\{|\.\.|//")
_PS_WILDCARD_RE = re.compile(r"([`\[\]*?])")


def _matches_prefix_unit(iface: str, prefixes: tuple[str, ...]) -> bool:
    """Return whether IFACE begins with any driver prefix followed by a digit.

    Args:
        iface: Network interface name.
        prefixes: Tuple of candidate lowercase driver stems.

    Returns:
        `True` when IFACE has a matching driver stem and numeric suffix.
    """
    match = _IFACE_UNIT_RE.match(iface)
    return bool(match and match.group(1) in prefixes)


def _nth(items: Sequence[str], index: int) -> str | None:
    """Return `items[index]` when in bounds, otherwise `None`.

    Args:
        items: Ordered sequence of interface or service names.
        index: Zero-based selection index.

    Returns:
        Selected item or `None`.
    """
    if 0 <= index < len(items):
        return items[index]
    return None


def _parse_index(raw_index: str, default: int = 0) -> int:
    """Parse a non-negative integer interface index.

    Args:
        raw_index: Raw index token; empty string selects DEFAULT.
        default: Index returned when RAW_INDEX is empty.

    Returns:
        Non-negative integer index.

    Raises:
        ValueError: When RAW_INDEX is not strictly ASCII digits.
    """
    if not raw_index:
        return default
    if not (raw_index.isascii() and raw_index.isdigit()):
        raise ValueError(
            f"Índice de interface inválido: '{raw_index}'. "
            "Use um número inteiro não negativo."
        )
    return int(raw_index)


def _indexed_fallback(raw_name: str, raw_index: str) -> str:
    """Combine RAW_NAME with RAW_INDEX, stripping trailing digits first.

    Args:
        raw_name: Explicit interface name or stem.
        raw_index: Optional non-negative index string.

    Returns:
        Resolved interface identifier.
    """
    if not raw_index:
        return raw_name
    stem = _TRAILING_DIGITS_RE.sub("", raw_name)
    return f"{stem}{raw_index}"


def parse_switch_args(args: Sequence[str]) -> str:
    """Parse `net-switch` CLI arguments into `shlex.quote`d shell assignments.

    Args:
        args: Positional argument list forwarded from `net-switch`.

    Returns:
        Shell snippet setting `_net_help`, `_net_force`, `_net_raw_iface`, and
        `_net_iface_index`.

    Raises:
        ValueError: On unknown options, invalid indices, or extra arguments.
    """
    force = 0
    raw_iface = ""
    iface_index = ""
    for arg in args:
        if arg in ("--help", "-h"):
            return (
                "_net_help=1 _net_force=0 _net_raw_iface='' _net_iface_index=''"
            )
        if arg in ("--force", "-f"):
            force = 1
            continue
        if arg.startswith("-"):
            raise ValueError(f"Opção desconhecida: {arg}")
        if not raw_iface:
            raw_iface = arg
        elif not iface_index:
            _parse_index(arg)
            iface_index = arg
        else:
            raise ValueError(f"Argumento excedente: {arg}")
    return (
        f"_net_help=0 _net_force={force} "
        f"_net_raw_iface={shlex.quote(raw_iface)} "
        f"_net_iface_index={shlex.quote(iface_index)}"
    )


def freebsd_list_category(ifaces: Iterable[str], category: str) -> list[str]:
    """Filter FreeBSD `ifconfig -l` names by CATEGORY.

    Args:
        ifaces: Interface names from `ifconfig -l`.
        category: One of `"wired"`, `"usb"`, `"wifi"`, or `"managed"`.

    Returns:
        Ordered list of matching interface names.
    """
    result: list[str] = []
    for iface in ifaces:
        if category == "wired" and _matches_prefix_unit(iface, FREEBSD_WIRED_PREFIXES):
            result.append(iface)
        elif category == "usb" and _matches_prefix_unit(iface, FREEBSD_USB_PREFIXES):
            result.append(iface)
        elif category == "wifi" and _matches_prefix_unit(iface, FREEBSD_WIFI_PREFIXES):
            result.append(iface)
        elif category == "managed" and _matches_prefix_unit(
            iface, FREEBSD_WIRED_PREFIXES + FREEBSD_USB_PREFIXES + FREEBSD_WIFI_PREFIXES
        ):
            result.append(iface)
    return result


def freebsd_is_wired(iface: str) -> bool:
    """Return whether IFACE is a managed FreeBSD wired interface.

    Args:
        iface: FreeBSD interface name.

    Returns:
        `True` when IFACE matches `FREEBSD_WIRED_PREFIXES`.
    """
    return _matches_prefix_unit(iface, FREEBSD_WIRED_PREFIXES)


def resolve_iface_freebsd(
    raw_name: str,
    raw_index: str,
    all_ifaces: Sequence[str],
    active_wired: Sequence[str],
    has_wlan0: bool,
    has_wifibox0: bool,
    wifibox_enabled: bool,
) -> str:
    """Resolve a logical target or driver stem to a FreeBSD interface name.

    Args:
        raw_name: Target name (`auto`, `wifi`, `eth`, `usb`, driver, or iface).
        raw_index: Optional non-negative index string.
        all_ifaces: Interface names from `ifconfig -l`.
        active_wired: Wired interfaces currently reporting `status: active`.
        has_wlan0: Whether `wlan0` is present in `ifconfig`.
        has_wifibox0: Whether `wifibox0` is present in `ifconfig`.
        wifibox_enabled: Whether `wifibox` rc script is executable and enabled.

    Returns:
        Resolved FreeBSD interface identifier.
    """
    wired = freebsd_list_category(all_ifaces, "wired")
    usb = freebsd_list_category(all_ifaces, "usb")
    if raw_name == "auto":
        if active_wired:
            return active_wired[0]
        if has_wlan0:
            return "wlan0"
        if has_wifibox0 or wifibox_enabled:
            return "wifibox0"
        if usb:
            return usb[0]
        return wired[0] if wired else "re0"
    if raw_name == "wifi":
        if has_wlan0:
            return "wlan0"
        if has_wifibox0 or wifibox_enabled:
            return "wifibox0"
        return "wlan0"
    if raw_name == "eth":
        if raw_index:
            idx = _parse_index(raw_index)
            return _nth(wired, idx) or f"re{idx}"
        if active_wired:
            return active_wired[0]
        return wired[0] if wired else "re0"
    if raw_name == "usb":
        idx = _parse_index(raw_index)
        return _nth(usb, idx) or f"ue{idx}"
    if raw_name in FREEBSD_EXPLICIT_PREFIXES:
        idx = _parse_index(raw_index)
        return f"{raw_name}{idx}"
    return _indexed_fallback(raw_name, raw_index)


def freebsd_isolation_plan(
    all_ifaces: Sequence[str], target_iface: str
) -> list[tuple[str, int]]:
    """Compute competing managed FreeBSD interfaces to strip during switching.

    Args:
        all_ifaces: Interface names from `ifconfig -l`.
        target_iface: Selected active interface to preserve.

    Returns:
        List of `(iface, keep_up)` tuples where `keep_up` is `1` for wired and
        USB interfaces and `0` for `wlan*` / `wifibox*`.
    """
    plan: list[tuple[str, int]] = []
    for iface in all_ifaces:
        if iface == target_iface:
            continue
        if _matches_prefix_unit(iface, FREEBSD_WIRED_PREFIXES + FREEBSD_USB_PREFIXES):
            plan.append((iface, 1))
        elif _matches_prefix_unit(iface, FREEBSD_WIFI_PREFIXES):
            plan.append((iface, 0))
    return plan


def freebsd_should_pin(raw_iface: str, target_iface: str) -> str:
    """Determine pin-file action for FreeBSD `net-switch`.

    Args:
        raw_iface: Original requested target token.
        target_iface: Resolved FreeBSD interface name.

    Returns:
        `"none"` when RAW_IFACE is `"auto"`, `"remove"` when TARGET_IFACE is
        wired, or `"write"` when TARGET_IFACE should be pinned.
    """
    if raw_iface == "auto":
        return "none"
    if freebsd_is_wired(target_iface):
        return "remove"
    return "write"


def linux_is_usb_dev(dev: str, sys_class_net: str = "/sys/class/net") -> bool:
    """Return whether Linux interface DEV is a USB networking device.

    Args:
        dev: Linux interface name.
        sys_class_net: Root directory mirroring `/sys/class/net`.

    Returns:
        `True` when DEV name or resolved sysfs device path indicates USB.
    """
    if dev.startswith(("usb", "rndis", "enx")) or _LINUX_ENP_USB_RE.match(dev):
        return True
    device_path = Path(sys_class_net) / dev / "device"
    if device_path.exists():
        try:
            resolved = os.path.realpath(device_path)
        except OSError:
            return False
        if "usb" in resolved:
            return True
    return False


def linux_list_category(
    category: str, sys_class_net: str = "/sys/class/net"
) -> list[str]:
    """List Linux network interfaces under SYS_CLASS_NET matching CATEGORY.

    Args:
        category: One of `"usb"`, `"eth"`, or `"wifi"`.
        sys_class_net: Root directory mirroring `/sys/class/net`.

    Returns:
        Sorted list of matching interface names excluding `lo`.
    """
    root = Path(sys_class_net)
    if not root.is_dir():
        return []
    result: list[str] = []
    for entry in sorted(root.iterdir(), key=lambda p: p.name):
        dev = entry.name
        if dev == "lo":
            continue
        if category == "usb" and linux_is_usb_dev(dev, sys_class_net):
            result.append(dev)
        elif (
            category == "eth"
            and dev.startswith(("en", "eth", "em"))
            and not linux_is_usb_dev(dev, sys_class_net)
        ):
            result.append(dev)
        elif category == "wifi" and dev.startswith("wl"):
            result.append(dev)
    return result


def resolve_iface_linux(
    raw_name: str, raw_index: str, sys_class_net: str = "/sys/class/net"
) -> str:
    """Resolve a logical target or driver name to a Linux interface name.

    Args:
        raw_name: Target name (`usb`, `eth`, `wifi`, `wlan`, `re`, `ue`, or dev).
        raw_index: Optional non-negative index string.
        sys_class_net: Root directory mirroring `/sys/class/net`.

    Returns:
        Resolved Linux interface name.
    """
    if raw_name == "usb":
        idx = _parse_index(raw_index)
        return _nth(linux_list_category("usb", sys_class_net), idx) or f"usb{idx}"
    if raw_name == "eth":
        idx = _parse_index(raw_index)
        return _nth(linux_list_category("eth", sys_class_net), idx) or f"eth{idx}"
    if raw_name == "wifi":
        idx = _parse_index(raw_index)
        return _nth(linux_list_category("wifi", sys_class_net), idx) or f"wlan{idx}"
    if raw_name == "wlan":
        idx = _parse_index(raw_index)
        exact = f"wlan{idx}"
        if (Path(sys_class_net) / exact).is_dir():
            return exact
        return _nth(linux_list_category("wifi", sys_class_net), idx) or exact
    if raw_name in ("re", "ue"):
        idx = _parse_index(raw_index)
        return f"{raw_name}{idx}"
    return _indexed_fallback(raw_name, raw_index)


def linux_select_auto_iface(sys_class_net: str = "/sys/class/net") -> str:
    """Select the automatic fallback Linux interface without NetworkManager.

    Args:
        sys_class_net: Root directory mirroring `/sys/class/net`.

    Returns:
        Selected interface name, or empty string when none exist.
    """
    eth_devs = linux_list_category("eth", sys_class_net)
    for dev in eth_devs:
        carrier_path = Path(sys_class_net) / dev / "carrier"
        try:
            if carrier_path.read_text(encoding="utf-8", errors="replace").strip() == "1":
                return dev
        except OSError:
            continue
    for category in ("wifi", "usb"):
        devs = linux_list_category(category, sys_class_net)
        if devs:
            return devs[0]
    return eth_devs[0] if eth_devs else ""


def parse_ifconfig_headers(text: str) -> list[str]:
    """Extract interface names from full `ifconfig` output headers.

    Args:
        text: Standard output from `ifconfig`.

    Returns:
        Ordered list of interface names matching `^[a-z]+[0-9]+:`.
    """
    names: list[str] = []
    for line in text.splitlines():
        match = _IFACE_HEADER_RE.match(line)
        if match:
            names.append(match.group(1))
    return names


def openbsd_list_category(
    ifaces: Iterable[str], category: str, wifi_ifaces: Iterable[str] = ()
) -> list[str]:
    """Filter OpenBSD interface names by CATEGORY.

    Args:
        ifaces: All interface names parsed from `ifconfig`.
        category: One of `"wifi"`, `"eth"`, `"usb"`, or `"switchable"`.
        wifi_ifaces: Interface names identified as 802.11 (`ifconfig -g wlan`).

    Returns:
        Ordered list of matching interface names.
    """
    if category == "wifi":
        return [name for name in wifi_ifaces if name]
    result: list[str] = []
    for iface in ifaces:
        if category == "eth" and _matches_prefix_unit(iface, OPENBSD_ETH_PREFIXES):
            result.append(iface)
        elif category == "usb" and _matches_prefix_unit(iface, OPENBSD_USB_PREFIXES):
            result.append(iface)
        elif category == "switchable" and not iface.startswith(("lo", "enc", "pflog")):
            result.append(iface)
    return result


def resolve_iface_openbsd(
    raw_name: str,
    raw_index: str,
    ifaces: Sequence[str],
    wifi_ifaces: Sequence[str] = (),
) -> str:
    """Resolve a logical target or driver name to an OpenBSD interface name.

    Args:
        raw_name: Target name (`usb`, `eth`, `wifi`, `wlan`, `re`, `ue`, or dev).
        raw_index: Optional non-negative index string.
        ifaces: All interface names parsed from `ifconfig`.
        wifi_ifaces: Wireless interface names from `ifconfig -g wlan` or probe.

    Returns:
        Resolved OpenBSD interface name.
    """
    if raw_name == "usb":
        idx = _parse_index(raw_index)
        return _nth(openbsd_list_category(ifaces, "usb"), idx) or f"urndis{idx}"
    if raw_name == "eth":
        idx = _parse_index(raw_index)
        return _nth(openbsd_list_category(ifaces, "eth"), idx) or f"em{idx}"
    if raw_name in ("wifi", "wlan"):
        idx = _parse_index(raw_index)
        return _nth(openbsd_list_category(ifaces, "wifi", wifi_ifaces), idx) or f"iwx{idx}"
    if raw_name in ("re", "ue"):
        idx = _parse_index(raw_index)
        return f"{raw_name}{idx}"
    return _indexed_fallback(raw_name, raw_index)


def netbsd_list_category(ifaces: Iterable[str], category: str) -> list[str]:
    """Filter NetBSD `ifconfig -l` names by CATEGORY.

    Args:
        ifaces: Interface names from `ifconfig -l`.
        category: One of `"usb"`, `"eth"`, `"wifi"`, or `"non_lo"`.

    Returns:
        Ordered list of matching interface names.
    """
    result: list[str] = []
    for iface in ifaces:
        if category == "usb" and _matches_prefix_unit(iface, NETBSD_USB_PREFIXES):
            result.append(iface)
        elif category == "eth" and _matches_prefix_unit(iface, NETBSD_ETH_PREFIXES):
            result.append(iface)
        elif category == "wifi" and _matches_prefix_unit(iface, NETBSD_WIFI_PREFIXES):
            result.append(iface)
        elif category == "non_lo" and not iface.startswith("lo"):
            result.append(iface)
    return result


def resolve_iface_netbsd(
    raw_name: str, raw_index: str, ifaces: Sequence[str]
) -> str:
    """Resolve a logical target or driver name to a NetBSD interface name.

    Args:
        raw_name: Target name (`usb`, `eth`, `wifi`, `wlan`, `re`, `ue`, or dev).
        raw_index: Optional non-negative index string.
        ifaces: Interface names from `ifconfig -l`.

    Returns:
        Resolved NetBSD interface name.
    """
    if raw_name == "usb":
        idx = _parse_index(raw_index)
        return _nth(netbsd_list_category(ifaces, "usb"), idx) or f"urndis{idx}"
    if raw_name == "eth":
        idx = _parse_index(raw_index)
        return _nth(netbsd_list_category(ifaces, "eth"), idx) or f"wm{idx}"
    if raw_name in ("wifi", "wlan"):
        idx = _parse_index(raw_index)
        return _nth(netbsd_list_category(ifaces, "wifi"), idx) or f"iwm{idx}"
    if raw_name in ("re", "ue"):
        idx = _parse_index(raw_index)
        return f"{raw_name}{idx}"
    return _indexed_fallback(raw_name, raw_index)


def illumos_list_category(
    wifi_text: str, phys_text: str, category: str
) -> list[str]:
    """Filter illumos `dladm` link listings by CATEGORY.

    Args:
        wifi_text: Output of `dladm show-wifi -p -o link`.
        phys_text: Output of `dladm show-phys -p -o link,device`.
        category: One of `"wifi"`, `"usb"`, or `"eth"`.

    Returns:
        Ordered list of matching link names.
    """
    wifi_links = [line.strip() for line in wifi_text.splitlines() if line.strip()]
    if category == "wifi":
        return wifi_links
    wifi_set = set(wifi_links)
    result: list[str] = []
    for raw_line in phys_text.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        link, _, media = line.partition(":")
        if not link:
            continue
        if category == "usb":
            combined = f"{link}:{media}".lower()
            if any(token in combined for token in _ILLUMOS_USB_TOKENS):
                result.append(link)
        elif category == "eth" and link not in wifi_set:
            result.append(link)
    return result


def resolve_iface_illumos(
    raw_name: str, raw_index: str, wifi_text: str, phys_text: str
) -> str:
    """Resolve a logical target or driver name to an illumos link name.

    Args:
        raw_name: Target name (`wifi`, `wlan`, `usb`, `eth`, `re`, `ue`, or link).
        raw_index: Optional non-negative index string.
        wifi_text: Output of `dladm show-wifi -p -o link`.
        phys_text: Output of `dladm show-phys -p -o link,device`.

    Returns:
        Resolved illumos link name.
    """
    if raw_name in ("wifi", "wlan"):
        idx = _parse_index(raw_index)
        return _nth(illumos_list_category(wifi_text, phys_text, "wifi"), idx) or f"wlan{idx}"
    if raw_name == "usb":
        idx = _parse_index(raw_index)
        return _nth(illumos_list_category(wifi_text, phys_text, "usb"), idx) or f"usbecm{idx}"
    if raw_name == "eth":
        idx = _parse_index(raw_index)
        return _nth(illumos_list_category(wifi_text, phys_text, "eth"), idx) or f"net{idx}"
    if raw_name in ("re", "ue"):
        idx = _parse_index(raw_index)
        return f"{raw_name}{idx}"
    return _indexed_fallback(raw_name, raw_index)


def macos_list_services(raw_output: str) -> list[str]:
    """Parse `networksetup -listallnetworkservices` output into clean names.

    Skips the leading informational header line and strips any `*` prefix that
    marks a disabled service.

    Args:
        raw_output: Standard output from `networksetup -listallnetworkservices`.

    Returns:
        Ordered list of non-empty macOS network service names.
    """
    lines = raw_output.splitlines()
    if not lines:
        return []
    services: list[str] = []
    for raw_line in lines[1:]:
        cleaned = raw_line.rstrip("\r")
        if cleaned.startswith("*"):
            cleaned = cleaned[1:]
        if cleaned:
            services.append(cleaned)
    return services


def resolve_service_macos(
    services: Sequence[str], raw_name: str, raw_index: str = "0"
) -> str | None:
    """Select a macOS network service matching RAW_NAME and RAW_INDEX.

    Category targets (`usb`, `eth`, `wifi`, `wlan`) match curated regex patterns;
    any other target performs a case-insensitive literal substring match to avoid
    unintended regular-expression injection.

    Args:
        services: Parsed macOS network service names.
        raw_name: Category token or literal service name substring.
        raw_index: Optional non-negative index string.

    Returns:
        Matched service name, or `None` when no candidate matches.
    """
    idx = _parse_index(raw_index)
    pattern = _MACOS_PATTERNS.get(raw_name)
    if pattern is not None:
        matches = [svc for svc in services if pattern.search(svc)]
    else:
        needle = raw_name.lower()
        matches = [svc for svc in services if needle in svc.lower()]
    return _nth(matches, idx)


def macos_order_services(
    services: Sequence[str], raw_iface: str, raw_index: str = "0"
) -> tuple[str, list[str]]:
    """Compute the deduplicated macOS service order for `networksetup`.

    Args:
        services: Parsed macOS network service names.
        raw_iface: `"auto"`, category token, or literal service substring.
        raw_index: Optional non-negative index string for explicit targets.

    Returns:
        Tuple `(target_service, ordered_services)` where `target_service` is
        empty for `"auto"`.

    Raises:
        ValueError: When RAW_IFACE is not `"auto"` and matches no service.
    """
    ordered: list[str] = []
    seen: set[str] = set()

    def _add(item: str | None) -> None:
        if item and item not in seen:
            seen.add(item)
            ordered.append(item)

    target_svc = ""
    if raw_iface == "auto":
        for cat in ("eth", "wifi", "usb"):
            _add(resolve_service_macos(services, cat, "0"))
    else:
        found = resolve_service_macos(services, raw_iface, raw_index)
        if found is None:
            raise ValueError(
                f"Serviço de rede correspondente a '{raw_iface}' não encontrado no macOS."
            )
        target_svc = found
        _add(found)

    for svc in services:
        _add(svc)
    return target_svc, ordered


def render_windows_ps(raw_iface: str, raw_index: str = "0") -> str:
    """Build a safe PowerShell command string for Windows `net-switch`.

    Escapes single quotes and PowerShell wildcard metacharacters when building
    custom `-like` filters and validates that RAW_INDEX is a non-negative integer.

    Args:
        raw_iface: `"status"`, `"auto"`, category token, or literal substring.
        raw_index: Optional non-negative index string.

    Returns:
        PowerShell script suitable for `pwsh -NoProfile -Command`.

    Raises:
        ValueError: When RAW_INDEX is non-numeric or RAW_IFACE contains control
            characters or is empty.
    """
    if raw_iface == "status":
        return _WINDOWS_STATUS_PS
    if raw_iface == "auto":
        return _WINDOWS_AUTO_PS
    if not raw_iface or any(ord(ch) < 0x20 or ord(ch) == 0x7F for ch in raw_iface):
        raise ValueError(f"Nome de interface inválido: {raw_iface!r}.")
    idx = _parse_index(raw_index)
    filt = _WINDOWS_FILTERS.get(raw_iface)
    if filt is None:
        escaped = _PS_WILDCARD_RE.sub(r"`\1", raw_iface).replace("'", "''")
        filt = (
            f"($_.Name -like '*{escaped}*') "
            f"-or ($_.InterfaceDescription -like '*{escaped}*')"
        )
    return (
        "$up = @(Get-NetAdapter | Where-Object { $_.Status -eq 'Up' }); "
        f"$cands = @($up | Where-Object {{ {filt} }}); "
        f"$t = if ({idx} -lt $cands.Count) {{ $cands[{idx}] }} else {{ $null }}; "
        "if (-not $t) { Write-Error 'Interface nao encontrada'; exit 1 }; "
        "$up | ForEach-Object { if ($_.ifIndex -eq $t.ifIndex) { "
        "Set-NetIPInterface -InterfaceIndex $_.ifIndex -AutomaticMetric Disabled "
        "-InterfaceMetric 5 -ErrorAction Stop } else { "
        "Set-NetIPInterface -InterfaceIndex $_.ifIndex -AutomaticMetric Disabled "
        "-InterfaceMetric 500 -ErrorAction Stop } }; "
        "Clear-DnsClientCache; Write-Output ('Ativa: ' + $t.Name)"
    )


def parse_route4(text: str, include_priority: bool = False) -> str:
    """Summarize `route -n get 1.1.1.1` output as `key=value` pairs.

    Args:
        text: Standard output from `route -n get 1.1.1.1`.
        include_priority: Whether to include `priority` (used on OpenBSD).

    Returns:
        Space-separated summary string, or empty string when absent.
    """
    wanted = {"gateway", "interface"}
    if include_priority:
        wanted.add("priority")
    parts: list[str] = []
    for line in text.splitlines():
        tokens = line.split()
        if len(tokens) < 2:
            continue
        key = tokens[0].rstrip(":")
        if tokens[0].endswith(":") and key in wanted:
            parts.append(f"{key}={tokens[1]}")
    return " ".join(parts)


def parse_route6(text: str) -> str:
    """Summarize default IPv6 routes from `netstat -rn -6`.

    Args:
        text: Standard output from `netstat -rn -6`.

    Returns:
        Space-separated `<gateway> (<iface>)` entries, or empty string.
    """
    parts: list[str] = []
    for line in text.splitlines():
        tokens = line.split()
        if len(tokens) >= 4 and tokens[0] == "default":
            parts.append(f"{tokens[1]} ({tokens[3]})")
    return " ".join(parts)


def parse_resolv_conf(path: str = "/etc/resolv.conf") -> str:
    """Read `nameserver` entries from PATH.

    Args:
        path: Path to a `resolv.conf` file.

    Returns:
        Space-separated nameserver addresses, or empty string if unreadable.
    """
    try:
        content = Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""
    servers: list[str] = []
    for line in content.splitlines():
        if line.startswith("nameserver"):
            tokens = line.split()
            if len(tokens) >= 2:
                servers.append(tokens[1])
    return " ".join(servers)


def parse_freebsd_iface_status(text: str) -> str:
    """Extract the `status:` value from FreeBSD `ifconfig <iface>` output.

    Args:
        text: Standard output from `ifconfig <iface>`.

    Returns:
        Status string (such as `"active"` or `"no carrier"`), or empty string.
    """
    for line in text.splitlines():
        if "status:" in line:
            _, _, rest = line.partition("status:")
            return rest.strip()
    return ""


def parse_freebsd_iface_ipv4(text: str) -> list[str]:
    """Extract IPv4 addresses from `ifconfig <iface>` output.

    Args:
        text: Standard output from `ifconfig <iface>`.

    Returns:
        List of IPv4 address tokens from lines starting with `inet `.
    """
    addrs: list[str] = []
    for line in text.splitlines():
        stripped = line.lstrip()
        if stripped.startswith("inet "):
            tokens = stripped.split()
            if len(tokens) >= 2:
                addrs.append(tokens[1])
    return addrs


def parse_wpa_status(text: str) -> tuple[str, str]:
    """Extract `(wpa_state, ssid)` from `wpa_cli status` output.

    Args:
        text: Standard output from `wpa_cli -i <iface> status`.

    Returns:
        Tuple `(wpa_state, ssid)` with empty strings for missing keys.
    """
    state = ""
    ssid = ""
    for line in text.splitlines():
        key, sep, value = line.partition("=")
        if not sep:
            continue
        if key == "wpa_state" and not state:
            state = value
        elif key == "ssid" and not ssid:
            ssid = value
    return state, ssid


def current_ports_quarter(today: date | None = None) -> str:
    """Return the FreeBSD Ports quarterly branch name for TODAY.

    Args:
        today: Optional reference date; defaults to `date.today()`.

    Returns:
        Branch identifier formatted as `YYYYQ<1-4>`.
    """
    ref = today if today is not None else date.today()
    quarter = ((ref.month - 1) // 3) + 1
    return f"{ref.year}Q{quarter}"


def resolve_ports_branch(requested: str, quarter: str) -> str:
    """Validate and resolve the target FreeBSD Ports checkout branch.

    Maps empty string and `"quarterly"` to QUARTER while preserving `"main"` or
    an explicit valid branch name.

    Args:
        requested: Optional user-supplied branch argument.
        quarter: Current quarterly branch name (`YYYYQ<1-4>`).

    Returns:
        Validated Git branch name.

    Raises:
        ValueError: When REQUESTED is not a safe Git branch name.
    """
    if not requested or requested == "quarterly":
        return quarter
    if (
        requested.startswith(("-", "/", "."))
        or requested.endswith(("/", ".", ".lock"))
        or _BAD_GIT_REF_RE.search(requested)
    ):
        raise ValueError(f"Branch de Ports inválida: '{requested}'.")
    return requested


def obsolete_ports_branches(
    existing: Iterable[str], quarter: str, target_branch: str
) -> list[str]:
    """Return obsolete local `YYYYQ<1-4>` FreeBSD Ports branches to delete.

    Args:
        existing: Local short branch names from `git for-each-ref`.
        quarter: Current quarterly branch name to preserve.
        target_branch: Resolved target checkout branch to preserve.

    Returns:
        Ordered list of obsolete quarterly branch names.
    """
    result: list[str] = []
    for branch in existing:
        cleaned = branch.strip()
        if (
            _QUARTER_RE.match(cleaned)
            and cleaned != quarter
            and cleaned != target_branch
        ):
            result.append(cleaned)
    return result


def select_freebsd_linux_zvol(
    vm_name: str,
    volumes: Sequence[str],
    filesystems: Sequence[str],
) -> str:
    """Pick a fallback ZFS volume or filesystem for the FreeBSD Linux VM.

    Args:
        vm_name: Bhyve VM directory/dataset name (default `"debian"`).
        volumes: All ZFS volume names (`zfs list -H -o name -t volume`).
        filesystems: All ZFS filesystem names (`zfs list -H -o name -t filesystem`).

    Returns:
        First matching dataset/zvol name, or empty string when none match.
    """
    needle = f"/{vm_name}/"
    for vol in volumes:
        cleaned = vol.strip()
        if needle in cleaned:
            return cleaned
    suffix = f"/vm/{vm_name}"
    for fs_name in filesystems:
        cleaned = fs_name.strip()
        if cleaned.endswith(suffix):
            return cleaned
    return ""


def parse_nmcli_active_uuid(text: str, target_dev: str) -> str:
    """Find the active NetworkManager connection UUID bound to TARGET_DEV.

    Args:
        text: Output of `nmcli -t -f UUID,DEVICE connection show --active`.
        target_dev: Linux interface name to locate.

    Returns:
        Matching UUID string, or empty string when absent.
    """
    for line in text.splitlines():
        uuid, sep, dev = line.partition(":")
        if sep and dev == target_dev and uuid:
            return uuid
    return ""
