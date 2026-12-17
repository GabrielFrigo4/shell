# ----------------------------------------------------------------
# Module: Wi-Fi Profile Parsing & Renderer
# ----------------------------------------------------------------
"""Parse `WIFI_*` environment credentials and render OS Wi-Fi configs."""

from __future__ import annotations

import os
import shlex
from dataclasses import dataclass
from typing import TYPE_CHECKING

import _compat

if TYPE_CHECKING:
    from collections.abc import Mapping

_TYPE_ALIASES = _compat.frozen_mapping(
    {
        "": "WPA",
        "WPA": "WPA",
        "WPA2": "WPA",
        "WPA-PSK": "WPA",
        "WPA2-PSK": "WPA",
        "WPA2PSK": "WPA",
        "WPA3": "WPA3",
        "SAE": "WPA3",
        "WPA3-SAE": "WPA3",
        "WPA3SAE": "WPA3",
        "WEP": "WEP",
        "OPEN": "OPEN",
        "NOPASS": "OPEN",
        "NONE": "OPEN",
    }
)

_NETSH_SECURITY = _compat.frozen_mapping(
    {
        "WPA3": ("WPA3SAE", "AES", "passPhrase"),
        "WEP": ("open", "WEP", "networkKey"),
        "OPEN": ("open", "none", ""),
        "WPA": ("WPA2PSK", "AES", "passPhrase"),
    }
)

_INITIAL_AUTO_PRIORITY = 100
_PRIORITY_STEP = 10
_MIN_AUTO_PRIORITY = 1


@dataclass(frozen=True, slots=True)
class WifiProfile:
    """Normalized Wi-Fi credential entry extracted from environment variables.

    Attributes:
        suffix: Identifier suffix following `WIFI_SSID_`.
        ssid: Sanitized network SSID without carriage returns or newlines.
        password: Sanitized secret without carriage returns or newlines.
        security: Canonical security type (`WPA`, `WPA3`, `WEP`, or `OPEN`).
        priority: Non-negative selection priority used by `wpa_supplicant`.
    """

    suffix: str
    ssid: str
    password: str
    security: str
    priority: int


def _strip_crlf(value: str) -> str:
    """Remove CR and LF characters from VALUE.

    Args:
        value: Raw credential or configuration string.

    Returns:
        VALUE with all `\\r` and `\\n` characters removed.
    """
    return value.replace("\r", "").replace("\n", "")


def normalize_type(raw_type: str) -> str:
    """Normalize a Wi-Fi security type token to a canonical identifier.

    Args:
        raw_type: Security value supplied via `WIFI_TYPE_*` or CLI argument.

    Returns:
        One of `"WPA"`, `"WPA3"`, `"WEP"`, or `"OPEN"`.
    """
    key = _strip_crlf(raw_type).strip().upper()
    return _TYPE_ALIASES.get(key, "WPA")


def xml_escape(value: str) -> str:
    """Escape VALUE for embedding inside a Windows `WLANProfile` XML element.

    Args:
        value: Raw SSID or passphrase text.

    Returns:
        Single-line XML-escaped string with `&`, `<`, `>`, `"`, and `'` escaped.
    """
    clean = _strip_crlf(value)
    return (
        clean.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
        .replace("'", "&apos;")
    )


def conf_escape(value: str) -> str:
    """Escape VALUE for embedding inside a quoted `wpa_supplicant.conf` field.

    Args:
        value: Raw SSID or passphrase text.

    Returns:
        Single-line string with backslashes and double quotes escaped.
    """
    clean = _strip_crlf(value)
    return clean.replace("\\", "\\\\").replace('"', '\\"')


def _parse_priority(raw_priority: str, fallback: int) -> int:
    """Parse an explicit numeric priority or return FALLBACK.

    Args:
        raw_priority: Value from `WIFI_PRIORITY_<suffix>`.
        fallback: Automatic descending priority assigned when invalid or empty.

    Returns:
        Parsed non-negative integer priority or FALLBACK.
    """
    cleaned = _strip_crlf(raw_priority)
    if cleaned and cleaned.isascii() and cleaned.isdigit():
        return int(cleaned)
    return fallback


def collect_profiles(environ: Mapping[str, str]) -> tuple[bool, list[WifiProfile]]:
    """Extract sorted, validated Wi-Fi profiles from ENVIRON without `eval`.

    Auto-priorities start at 100 and decrement by 10 down to 1 on every
    `WIFI_SSID_*` key, preserving deterministic slot spacing even when an
    entry overrides its own priority or is skipped due to missing fields.

    Args:
        environ: Mapping of environment variable names to values.

    Returns:
        Tuple `(has_any_ssid_key, profiles)` where `has_any_ssid_key` is `True`
        when at least one `WIFI_SSID_*` key exists in ENVIRON.
    """
    keys = sorted(key for key in environ if key.startswith("WIFI_SSID_"))
    if not keys:
        return False, []

    profiles: list[WifiProfile] = []
    auto_priority = _INITIAL_AUTO_PRIORITY
    for key in keys:
        suffix = key[len("WIFI_SSID_") :]
        ssid = _strip_crlf(environ.get(key, ""))
        password = _strip_crlf(environ.get(f"WIFI_PASS_{suffix}", ""))
        security = normalize_type(environ.get(f"WIFI_TYPE_{suffix}", ""))
        priority = _parse_priority(environ.get(f"WIFI_PRIORITY_{suffix}", ""), auto_priority)
        if auto_priority > _PRIORITY_STEP:
            auto_priority -= _PRIORITY_STEP
        else:
            auto_priority = _MIN_AUTO_PRIORITY

        if not ssid:
            continue
        if security != "OPEN" and not password:
            continue
        profiles.append(
            WifiProfile(
                suffix=suffix,
                ssid=ssid,
                password=password,
                security=security,
                priority=priority,
            )
        )
    return True, profiles


def render_wpa_supplicant(profiles: list[WifiProfile], country: str = "BR") -> str:
    """Render a complete `wpa_supplicant.conf` document for PROFILES.

    Args:
        profiles: Ordered sequence of normalized `WifiProfile` records.
        country: Regulatory domain country code; defaults to `"BR"`.

    Returns:
        Full `wpa_supplicant.conf` text terminated with LF line endings.
    """
    clean_country = _strip_crlf(country).strip() or "BR"
    lines = [
        "ctrl_interface=/var/run/wpa_supplicant",
        "ctrl_interface_group=wheel",
        "update_config=1",
        f"country={clean_country}",
        "ap_scan=1",
        "",
    ]
    for profile in profiles:
        ssid_esc = conf_escape(profile.ssid)
        pass_esc = conf_escape(profile.password)
        lines.append("network={")
        lines.append(f'    ssid="{ssid_esc}"')
        if profile.security == "WPA3":
            lines.append("    key_mgmt=SAE")
            lines.append("    ieee80211w=2")
            lines.append(f'    psk="{pass_esc}"')
        elif profile.security == "WEP":
            lines.append("    key_mgmt=NONE")
            lines.append(f'    wep_key0="{pass_esc}"')
            lines.append("    wep_tx_keyidx=0")
        elif profile.security == "OPEN":
            lines.append("    key_mgmt=NONE")
        else:
            lines.append(f'    psk="{pass_esc}"')
        lines.append(f"    priority={profile.priority}")
        lines.append("}")
        lines.append("")
    return "\n".join(lines) + "\n"


def render_wlan_profile_xml(profile: WifiProfile) -> str:
    """Render a Windows `netsh wlan` XML profile for PROFILE.

    Args:
        profile: Normalized `WifiProfile` record.

    Returns:
        XML payload suitable for `netsh wlan add profile filename=...`.
    """
    ssid_xml = xml_escape(profile.ssid)
    pass_xml = xml_escape(profile.password)
    auth, encryption, key_type = _NETSH_SECURITY.get(
        profile.security, _NETSH_SECURITY["WPA"]
    )
    lines = [
        '<?xml version="1.0"?>',
        '<WLANProfile xmlns="http://www.microsoft.com/networking/WLAN/profile/v1">',
        f"    <name>{ssid_xml}</name>",
        "    <SSIDConfig>",
        "        <SSID>",
        f"            <name>{ssid_xml}</name>",
        "        </SSID>",
        "    </SSIDConfig>",
        "    <connectionType>ESS</connectionType>",
        "    <connectionMode>auto</connectionMode>",
        "    <MSM>",
        "        <security>",
        "            <authEncryption>",
        f"                <authentication>{auth}</authentication>",
        f"                <encryption>{encryption}</encryption>",
        "                <useOneX>false</useOneX>",
        "            </authEncryption>",
    ]
    if key_type:
        lines.extend(
            [
                "            <sharedKey>",
                f"                <keyType>{key_type}</keyType>",
                "                <protected>false</protected>",
                f"                <keyMaterial>{pass_xml}</keyMaterial>",
                "            </sharedKey>",
            ]
        )
    lines.extend(
        [
            "        </security>",
            "    </MSM>",
            "</WLANProfile>",
        ]
    )
    return "\n".join(lines) + "\n"


def _write_secret_file(path: str, content: str) -> None:
    """Write CONTENT as UTF-8 to PATH with mode `0600`.

    Args:
        path: Destination filesystem path.
        content: Text content written with LF endings.
    """
    flags = os.O_WRONLY | os.O_CREAT | os.O_TRUNC
    fd = os.open(path, flags, 0o600)
    try:
        try:
            os.fchmod(fd, 0o600)
        except (AttributeError, OSError):
            pass
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
            fd = -1
            handle.write(content)
    finally:
        if fd >= 0:
            os.close(fd)
    try:
        os.chmod(path, 0o600)
    except OSError:
        pass


def write_wpa_supplicant(path: str, environ: Mapping[str, str]) -> tuple[bool, list[str]]:
    """Write a rendered `wpa_supplicant.conf` to PATH and return log lines.

    Args:
        path: Destination path for the `0600` temporary config file.
        environ: Mapping of environment variables containing `WIFI_*` entries.

    Returns:
        Tuple `(has_any_ssid_key, messages)` where `messages` never include
        passphrases.
    """
    has_any, profiles = collect_profiles(environ)
    if not has_any:
        return False, []
    country = environ.get("WIFI_COUNTRY", "BR")
    content = render_wpa_supplicant(profiles, country=country)
    _write_secret_file(path, content)
    messages = [
        f"Mapeando rede ({p.security}, prioridade={p.priority}): '{p.ssid}'"
        for p in profiles
    ]
    return True, messages


def write_netsh_profiles(out_dir: str, environ: Mapping[str, str]) -> tuple[bool, str]:
    """Write `0600` XML profiles into OUT_DIR and emit shell callback commands.

    Passwords stay inside the `0600` XML files and are never emitted into the
    returned shell command lines.

    Args:
        out_dir: Existing private directory for generated XML files.
        environ: Mapping of environment variables containing `WIFI_*` entries.

    Returns:
        Tuple `(has_any_ssid_key, script)` where `script` invokes
        `_net_wifi_netsh_one` once per profile with `shlex.quote`d arguments.
    """
    has_any, profiles = collect_profiles(environ)
    if not has_any:
        return False, ""
    lines: list[str] = []
    for index, profile in enumerate(profiles, start=1):
        xml_path = os.path.join(out_dir, f"profile_{index:03d}.xml")
        _write_secret_file(xml_path, render_wlan_profile_xml(profile))
        args = " ".join(
            shlex.quote(part) for part in (profile.security, xml_path, profile.ssid)
        )
        lines.append(f"_net_wifi_netsh_one {args} || _net_wifi_rc=1")
    return True, "\n".join(lines)


def emit_nmcli_plan(environ: Mapping[str, str]) -> tuple[bool, str]:
    """Build `shlex.quote`d shell invocations for applying profiles via `nmcli`.

    Args:
        environ: Mapping of environment variables containing `WIFI_*` entries.

    Returns:
        Tuple `(has_any_ssid_key, script)` where `script` invokes
        `_net_wifi_nmcli_one` with quoted `(security, ssid, password)` arguments.
    """
    has_any, profiles = collect_profiles(environ)
    if not has_any:
        return False, ""
    lines = [
        f"_net_wifi_nmcli_one {shlex.quote(p.security)} {shlex.quote(p.ssid)} "
        f"{shlex.quote(p.password)} || _net_wifi_rc=1"
        for p in profiles
    ]
    return True, "\n".join(lines)
