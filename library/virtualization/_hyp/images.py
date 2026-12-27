# ----------------------------------------------------------------
# Module: Upstream Container Image & Release Resolution
# ----------------------------------------------------------------
"""Dynamic upstream release, mirror, and minirootfs resolution helpers."""

from __future__ import annotations

__lazy_modules__ = [
    "platform",
    "re",
    "shutil",
    "subprocess",
    "urllib.error",
    "urllib.request",
]

import os
import platform
import re
import shutil
import subprocess
import urllib.error
import urllib.request
from typing import TYPE_CHECKING, Protocol

from . import cpu

if TYPE_CHECKING:
    from collections.abc import Mapping

DEVUAN_SUITE_MIRRORS = (
    "https://deb.devuan.org/merged",
    "https://pkgmaster.devuan.org/merged",
)
DEVUAN_MIRRORS = (
    "https://deb.devuan.org/merged",
    "https://pkgmaster.devuan.org/merged",
)
DEBIAN_STABLE_RELEASE_URL = (
    "https://deb.debian.org/debian/dists/stable/Release"
)
ROCKY_BASE_URL = "https://dl.rockylinux.org/pub/rocky/"
ALMALINUX_BASE_URL = "https://repo.almalinux.org/almalinux/"
FEDORA_RELEASES_BASE_URL = "https://dl.fedoraproject.org/pub/fedora/linux/releases/"
ALPINE_RELEASES_BASE = (
    "https://dl-cdn.alpinelinux.org/alpine/latest-stable/releases"
)


class HttpClient(Protocol):
    """Minimal HTTP protocol for resolving upstream container metadata."""

    def fetch_text(self, url: str, timeout: int = 8) -> str:
        """Fetch UTF-8 text from URL, returning empty string on failure.

        Args:
            url: Target HTTP or HTTPS URL.
            timeout: Maximum request timeout in seconds.

        Returns:
            Response body decoded as text, or empty string when unavailable.
        """

    def head_ok(self, url: str, timeout: int = 6) -> bool:
        """Return True when URL responds successfully to a HEAD probe.

        Args:
            url: Target HTTP or HTTPS URL.
            timeout: Maximum request timeout in seconds.

        Returns:
            True when reachable with a success or redirect status, else False.
        """


class SystemHttpClient:
    """HTTP client preferring `curl`, then `fetch`, with `urllib` fallback."""

    def __init__(self) -> None:
        """Discover available system HTTP CLI binaries on `PATH`."""
        self._curl = shutil.which("curl")
        self._fetch = shutil.which("fetch")

    def _run(self, argv: list[str]) -> tuple[int, str]:
        """Execute ARGV and capture return code and stdout text.

        Args:
            argv: Full command argument vector.

        Returns:
            Tuple `(returncode, stdout)`, using `(1, "")` on `OSError`.
        """
        try:
            proc = subprocess.run(
                argv,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                check=False,
            )
            return proc.returncode, proc.stdout
        except OSError:
            return 1, ""

    def fetch_text(self, url: str, timeout: int = 8) -> str:
        """Fetch text from URL via `curl`, `fetch`, or `urllib`.

        Args:
            url: Target HTTP or HTTPS URL.
            timeout: Maximum request timeout in seconds.

        Returns:
            Response body text, or empty string if the request fails.
        """
        if self._curl:
            rc, out = self._run(
                [
                    self._curl,
                    "-fsSL",
                    "--connect-timeout",
                    str(min(timeout, 6)),
                    "--max-time",
                    str(timeout),
                    url,
                ]
            )
            return out if rc == 0 else ""
        if self._fetch:
            rc, out = self._run([self._fetch, "-q", "-T", str(timeout), "-o", "-", url])
            return out if rc == 0 else ""
        try:
            with urllib.request.urlopen(url, timeout=timeout) as resp:
                return resp.read().decode("utf-8", errors="replace")
        except (urllib.error.URLError, OSError):
            return ""

    def head_ok(self, url: str, timeout: int = 6) -> bool:
        """Probe URL availability via `curl`, `fetch`, or `urllib` HEAD.

        Args:
            url: Target HTTP or HTTPS URL.
            timeout: Maximum request timeout in seconds.

        Returns:
            True when the endpoint answers without error, else False.
        """
        if self._curl:
            rc, _ = self._run(
                [self._curl, "-fsSLI", "--max-time", str(timeout), url]
            )
            return rc == 0
        if self._fetch:
            rc, _ = self._run(
                [self._fetch, "-q", "-T", str(timeout), "-o", os.devnull, url]
            )
            return rc == 0
        req = urllib.request.Request(url, method="HEAD")
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                status = getattr(resp, "status", 200)
                return 200 <= int(status) < 400
        except (urllib.error.URLError, OSError):
            return False


def _client_or_default(client: HttpClient | None) -> HttpClient:
    """Return CLIENT when supplied, otherwise construct `SystemHttpClient`.

    Args:
        client: Optional injected HTTP client.

    Returns:
        Active `HttpClient` implementation.
    """
    return SystemHttpClient() if client is None else client


def version_key(text: str) -> tuple[tuple[int, int, str], ...]:
    """Build a portable natural-version sort key for TEXT.

    Digit runs compare numerically before non-digit runs, avoiding reliance on
    non-POSIX `sort -V`.

    Args:
        text: Version string or versioned filename.

    Returns:
        Tuple of comparable `(kind, numeric_value, raw_text)` segments.
    """
    parts: list[tuple[int, int, str]] = []
    for token in re.findall(r"[0-9]+|[^0-9]+", text):
        if token.isdigit():
            parts.append((0, int(token), ""))
        else:
            parts.append((1, 0, token))
    return tuple(parts)


def resolve_devuan_suite(
    client: HttpClient | None = None,
    env: Mapping[str, str] | None = None,
) -> str:
    """Resolve the current Devuan stable suite codename dynamically.

    Honors `DEVUAN_SUITE` when set and non-empty.

    Args:
        client: Optional HTTP client overriding `SystemHttpClient`.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Suite codename string (for example, `excalibur` or `daedalus`).

    Raises:
        RuntimeError: When no mirror provides a `Codename:` entry.
    """
    mapping = os.environ if env is None else env
    override = mapping.get("DEVUAN_SUITE", "")
    if override:
        return override
    http = _client_or_default(client)
    for mirror in DEVUAN_SUITE_MIRRORS:
        body = http.fetch_text(f"{mirror}/dists/stable/Release", timeout=8)
        match = re.search(r"^Codename:\s+(\S+)", body, re.MULTILINE)
        if match:
            return match.group(1)
    raise RuntimeError(
        "Falha ao resolver dinamicamente a release stable do Devuan "
        "(defina DEVUAN_SUITE para sobrescrever)."
    )


def resolve_devuan_mirror(
    suite: str, client: HttpClient | None = None
) -> str:
    """Select the first reachable Devuan mirror serving SUITE.

    Args:
        suite: Target Devuan codename.
        client: Optional HTTP client overriding `SystemHttpClient`.

    Returns:
        Reachable mirror base URL, falling back to `DEVUAN_MIRRORS[0]`.
    """
    http = _client_or_default(client)
    for mirror in DEVUAN_MIRRORS:
        if http.head_ok(f"{mirror}/dists/{suite}/Release", timeout=6):
            return mirror
    return DEVUAN_MIRRORS[0]


def resolve_debian_stable_image(
    client: HttpClient | None = None,
    env: Mapping[str, str] | None = None,
) -> str:
    """Resolve the latest Debian stable Incus image reference.

    Honors `DEBIAN_CONTAINER_IMAGE` when set and non-empty.

    Args:
        client: Optional HTTP client overriding `SystemHttpClient`.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Incus image reference formatted as `images:debian/<major>`.

    Raises:
        RuntimeError: When the Release file lacks a numeric `Version:`.
    """
    mapping = os.environ if env is None else env
    override = mapping.get("DEBIAN_CONTAINER_IMAGE", "")
    if override:
        return override
    body = _client_or_default(client).fetch_text(
        DEBIAN_STABLE_RELEASE_URL, timeout=8
    )
    match = re.search(r"^Version:\s+([0-9]+)", body, re.MULTILINE)
    if not match:
        raise RuntimeError(
            "Falha ao resolver dinamicamente a versão stable do Debian "
            "(defina DEBIAN_CONTAINER_IMAGE para sobrescrever)."
        )
    return f"images:debian/{match.group(1)}"


def resolve_rocky_stable_image(
    client: HttpClient | None = None,
    env: Mapping[str, str] | None = None,
) -> str:
    """Resolve the highest Rocky Linux major Incus image reference.

    Honors `ROCKY_CONTAINER_IMAGE` when set and non-empty.

    Args:
        client: Optional HTTP client overriding `SystemHttpClient`.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Incus image reference formatted as `images:rockylinux/<major>`.

    Raises:
        RuntimeError: When no numeric directory entry is found upstream.
    """
    mapping = os.environ if env is None else env
    override = mapping.get("ROCKY_CONTAINER_IMAGE", "")
    if override:
        return override
    body = _client_or_default(client).fetch_text(ROCKY_BASE_URL, timeout=8)
    majors = re.findall(r'href="([0-9]+)/"', body)
    if not majors:
        raise RuntimeError(
            "Falha ao resolver dinamicamente a versão stable do Rocky Linux "
            "(defina ROCKY_CONTAINER_IMAGE para sobrescrever)."
        )
    if not cpu.cpu_supports_x86_64_v3(mapping):
        raise RuntimeError(
            "CPU x86_64 deste host não suporta x86-64-v3 "
            "(AVX2/BMI1/BMI2/FMA/MOVBE/F16C), exigido pela release atual "
            "do Rocky Linux (use outra distro ou defina ROCKY_CONTAINER_IMAGE "
            "explicitamente)."
        )
    latest = max(majors, key=int)
    return f"images:rockylinux/{latest}"


def resolve_almalinux_stable_image(
    client: HttpClient | None = None,
    env: Mapping[str, str] | None = None,
    isa_variant: str | None = None,
) -> str:
    """Resolve the highest AlmaLinux major Incus image reference.

    Defaults to `x86_64` (x86-64-v3 on AlmaLinux 10+). When `isa_variant` is
    `"x86_64_v2"` or the host lacks x86-64-v3, probes `cloud/x86_64_v2/images/`
    for the latest major and falls back safely to `x86_64` if unavailable.
    """
    mapping = os.environ if env is None else env
    override = mapping.get("ALMALINUX_CONTAINER_IMAGE", "")
    if override:
        return override
    http = _client_or_default(client)
    body = http.fetch_text(ALMALINUX_BASE_URL, timeout=8)
    majors = re.findall(r'href="([0-9]+)/"', body)
    if not majors:
        raise RuntimeError(
            "Falha ao resolver dinamicamente a versão stable do AlmaLinux "
            "(defina ALMALINUX_CONTAINER_IMAGE para sobrescrever)."
        )
    latest = max(majors, key=int)
    want_v2 = (isa_variant or mapping.get("ALMALINUX_ISA_VARIANT", "")).strip().lower() == "x86_64_v2"
    if not want_v2 and not isa_variant and not mapping.get("ALMALINUX_ISA_VARIANT"):
        want_v2 = not cpu.cpu_supports_x86_64_v3(mapping)
    if want_v2:
        v2_url = f"{ALMALINUX_BASE_URL}{latest}/cloud/x86_64_v2/images/"
        if http.fetch_text(v2_url, timeout=8):
            return f"images:almalinux/{latest}"
    return f"images:almalinux/{latest}"


def resolve_fedora_stable_image(
    client: HttpClient | None = None,
    env: Mapping[str, str] | None = None,
) -> str:
    """Resolve the highest Fedora stable major Incus image reference."""
    mapping = os.environ if env is None else env
    override = mapping.get("FEDORA_CONTAINER_IMAGE", "")
    if override:
        return override
    body = _client_or_default(client).fetch_text(FEDORA_RELEASES_BASE_URL, timeout=8)
    majors = re.findall(r'href="([0-9]+)/"', body)
    if not majors:
        raise RuntimeError(
            "Falha ao resolver dinamicamente a versão stable do Fedora "
            "(defina FEDORA_CONTAINER_IMAGE para sobrescrever)."
        )
    latest = max(majors, key=int)
    return f"images:fedora/{latest}"


def resolve_arch_image(
    env: Mapping[str, str] | None = None,
) -> str:
    """Resolve the Arch Linux Incus image reference (`images:archlinux`)."""
    mapping = os.environ if env is None else env
    return mapping.get("ARCH_CONTAINER_IMAGE", "") or "images:archlinux"


def resolve_artix_image(
    env: Mapping[str, str] | None = None,
) -> str:
    """Resolve the Artix Linux OpenRC Incus image reference (`images:artixlinux/openrc`)."""
    mapping = os.environ if env is None else env
    return mapping.get("ARTIX_CONTAINER_IMAGE", "") or "images:artixlinux/openrc"


def alpine_arch(machine: str = "") -> str:
    """Map a host `uname -m` string to an Alpine release architecture.

    Args:
        machine: Machine hardware identifier; defaults to `platform.machine()`.

    Returns:
        `"aarch64"` for `arm64`/`aarch64`, `"riscv64"` for `riscv64`/`rv64`, otherwise `"x86_64"`.
    """
    raw = (machine or platform.machine() or "").strip().lower()
    if raw in ("arm64", "aarch64"):
        return "aarch64"
    if raw in ("riscv64", "riscv64gc", "rv64"):
        return "riscv64"
    return "x86_64"


def resolve_alpine_minirootfs(
    machine: str = "", client: HttpClient | None = None
) -> tuple[str, str]:
    """Resolve the base URL and latest Alpine minirootfs tarball filename.

    Args:
        machine: Optional `uname -m` identifier overriding `platform.machine()`.
        client: Optional HTTP client overriding `SystemHttpClient`.

    Returns:
        Tuple `(base_url, tarball_filename)` for the highest matching version.

    Raises:
        RuntimeError: When no minirootfs tarball matches the architecture.
    """
    arch = alpine_arch(machine)
    base = f"{ALPINE_RELEASES_BASE}/{arch}"
    body = _client_or_default(client).fetch_text(f"{base}/", timeout=10)
    pattern = rf"alpine-minirootfs-[0-9.]+-{re.escape(arch)}\.tar\.gz"
    matches = set(re.findall(pattern, body))
    if not matches:
        raise RuntimeError(
            f"Não foi possível resolver alpine-minirootfs em {base}."
        )
    latest = max(matches, key=version_key)
    return base, latest
