# ----------------------------------------------------------------
# Module: BSD PF Firewall Validation & Rule Builder
# ----------------------------------------------------------------
"""Pure parsing and validation helpers for `firewall.sh`."""

from __future__ import annotations

import ipaddress
import re
from pathlib import Path

_MACRO_RE = re.compile(r'^\s*(wired_if|wifi_if|wifibox_if)\s*=\s*"([^"]*)"')
_PORT_RE = re.compile(r"^([0-9]+)(?::([0-9]+))?$")
_ANCHOR_RE = re.compile(r"^[a-zA-Z0-9_-]+$")
_HOSTNAME_LABEL_RE = re.compile(r"^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$")

_MIN_PORT = 1
_MAX_PORT = 65535
_MAX_HOSTNAME_LEN = 253


def detect_ifaces(conf_text: str) -> str:
    """Parse `wired_if`, `wifi_if`, and `wifibox_if` macros from `pf.conf`.

    Args:
        conf_text: Contents of `/etc/pf.conf`.

    Returns:
        PF interface list formatted as `"{ wired, wifi }"` or
        `"{ wired, wifi, wifibox }"`.
    """
    found: dict[str, str] = {}
    for line in conf_text.splitlines():
        match = _MACRO_RE.match(line)
        if match and match.group(1) not in found:
            found[match.group(1)] = match.group(2)
    wired = found.get("wired_if") or "re0"
    wifi = found.get("wifi_if") or "wlan0"
    wifibox = found.get("wifibox_if") or ""
    if wifibox:
        return f"{{ {wired}, {wifi}, {wifibox} }}"
    return f"{{ {wired}, {wifi} }}"


def detect_ifaces_from_file(path: str = "/etc/pf.conf") -> str:
    """Read PATH and return the formatted PF interface list.

    Args:
        path: Path to `pf.conf`.

    Returns:
        PF interface list string using defaults when PATH cannot be read.
    """
    try:
        content = Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError:
        content = ""
    return detect_ifaces(content)


def validate_port_spec(port_spec: str) -> str:
    """Validate a single TCP/UDP port or inclusive `start:end` port range.

    Args:
        port_spec: Port number (1..65535) or `start:end` with `start <= end`.

    Returns:
        Validated PORT_SPEC string.

    Raises:
        ValueError: When PORT_SPEC is malformed, out of range, or inverted.
    """
    match = _PORT_RE.match(port_spec)
    if not match:
        raise ValueError(
            f"Porta inválida: '{port_spec}'. "
            "Use número (ex: 8080) ou faixa (ex: 8000:8010)."
        )
    start = int(match.group(1))
    end = int(match.group(2)) if match.group(2) is not None else start
    if not (_MIN_PORT <= start <= _MAX_PORT) or not (_MIN_PORT <= end <= _MAX_PORT):
        raise ValueError(
            f"Porta fora do intervalo permitido ({_MIN_PORT}-{_MAX_PORT}): '{port_spec}'."
        )
    if start > end:
        raise ValueError(
            f"Faixa de portas invertida: '{port_spec}' (início maior que o fim)."
        )
    return port_spec


def normalize_proto(proto: str) -> str:
    """Normalize a `pf-open` protocol argument to a PF syntax fragment.

    Args:
        proto: `"tcp"`, `"udp"`, `"both"`, or `"all"`.

    Returns:
        `"tcp"`, `"udp"`, or `"{ tcp, udp }"`.

    Raises:
        ValueError: When PROTO is not supported.
    """
    if proto in ("tcp", "udp"):
        return proto
    if proto in ("both", "all"):
        return "{ tcp, udp }"
    raise ValueError(f"Protocolo inválido: '{proto}'. Use tcp, udp ou both.")


def validate_anchor_name(name: str) -> str:
    """Validate a PF `dev/<name>` sub-anchor identifier.

    Args:
        name: Candidate sub-anchor name.

    Returns:
        Validated NAME string.

    Raises:
        ValueError: When NAME does not match `^[a-zA-Z0-9_-]+$`.
    """
    if not _ANCHOR_RE.match(name):
        raise ValueError(
            f"Nome de âncora inválido: '{name}'. "
            "Use apenas letras, números, '-' ou '_'."
        )
    return name


def build_open_rule(
    port_spec: str,
    proto: str,
    name: str,
    ifaces: str,
) -> tuple[str, str]:
    """Validate inputs and synthesize a PF ephemeral `dev/<name>` pass rule.

    Args:
        port_spec: Single port or `start:end` range.
        proto: Protocol token (`tcp`, `udp`, `both`, or `all`).
        name: Optional sub-anchor name; defaults to `p<port>` (`:` replaced by `_`).
        ifaces: Formatted PF interface macro list.

    Returns:
        Tuple `(anchor_name, rule_line)`.

    Raises:
        ValueError: When PORT_SPEC, PROTO, or NAME is invalid.
    """
    if not port_spec:
        raise ValueError(
            "Informe a porta ou faixa. "
            "Uso: pf-open <porta|inicio:fim> [tcp|udp|both] [nome]"
        )
    valid_port = validate_port_spec(port_spec)
    proto_spec = normalize_proto(proto or "tcp")
    anchor_name = name or f"p{valid_port.replace(':', '_')}"
    validate_anchor_name(anchor_name)
    rule = (
        f"pass in quick on {ifaces} proto {proto_spec} "
        f"from <lan_nets> to any port {valid_port}"
    )
    return anchor_name, rule


def normalize_dev_anchors(raw_output: str) -> list[str]:
    """Normalize `pfctl -a dev -sA` output into `dev/<name>` lines.

    Args:
        raw_output: Standard output from `pfctl -a dev -sA`.

    Returns:
        Ordered list of anchor paths prefixed with `dev/`.
    """
    anchors: list[str] = []
    for token in raw_output.split():
        cleaned = token.strip()
        if not cleaned:
            continue
        anchors.append(cleaned if cleaned.startswith("dev/") else f"dev/{cleaned}")
    return anchors


def _is_valid_hostname(target: str) -> bool:
    """Return whether TARGET is a strict RFC hostname with an alphabetic TLD.

    Rejects pure-digit labels such as malformed IPv4 strings (`999.999.999.999`).

    Args:
        target: Candidate hostname string.

    Returns:
        `True` when TARGET matches RFC label rules and ends with a letter label.
    """
    host = target[:-1] if target.endswith(".") else target
    if not host or len(host) > _MAX_HOSTNAME_LEN:
        return False
    labels = host.split(".")
    if not all(_HOSTNAME_LABEL_RE.match(label) for label in labels):
        return False
    return any(ch.isalpha() for ch in labels[-1])


def validate_unban_target(target: str) -> str:
    """Validate an IPv4/IPv6 address, CIDR prefix, or strict hostname for PF.

    Args:
        target: Candidate address passed to `pfctl -t bruteforce -T delete`.

    Returns:
        Validated TARGET string.

    Raises:
        ValueError: When TARGET is empty, starts with `'-'`, contains whitespace
            or control characters, or fails IP/CIDR/hostname validation.
    """
    if (
        not target
        or target.startswith("-")
        or any(ch.isspace() or ord(ch) < 0x20 or ord(ch) == 0x7F for ch in target)
    ):
        raise ValueError(
            f"Alvo inválido para <bruteforce>: '{target}'. "
            "Informe IP, CIDR ou hostname válido."
        )
    if "/" in target:
        try:
            ipaddress.ip_network(target, strict=False)
            return target
        except ValueError as exc:
            raise ValueError(
                f"Alvo CIDR inválido para <bruteforce>: '{target}'."
            ) from exc
    try:
        ipaddress.ip_address(target)
        return target
    except ValueError:
        pass
    if _is_valid_hostname(target):
        return target
    raise ValueError(
        f"Alvo inválido para <bruteforce>: '{target}'. "
        "Informe IP, CIDR ou hostname válido."
    )
