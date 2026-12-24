# ----------------------------------------------------------------
# Module: Unit Tests for System Python Core (_sys)
# ----------------------------------------------------------------
"""Unit tests covering the standalone `_sys` system operations package."""

from __future__ import annotations

import contextlib
import io
import os
import stat
import sys
import tempfile
import unittest
from datetime import date, datetime
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
_SYS_PARENT = str(Path(__file__).resolve().parent.parent / "library" / "system")
if _SYS_PARENT not in sys.path:
    sys.path.insert(0, _SYS_PARENT)

from _sys import (  # noqa: E402
    MIN_PYTHON,
    cli,
    firewall,
    lifecycle,
    network,
    packages,
    restore,
    tools,
    wifi,
)


def _run_cli(
    argv: list[str],
    stdin_text: str = "",
    env: dict[str, str] | None = None,
) -> tuple[int, str, str]:
    """Invoke `_sys.cli.main` capturing exit code, stdout, and stderr.

    Args:
        argv: CLI arguments excluding the executable name.
        stdin_text: Text supplied on standard input.
        env: Optional replacement environment mapping.

    Returns:
        Tuple `(exit_code, stdout_text, stderr_text)`.
    """
    out = io.StringIO()
    err = io.StringIO()
    stdin_buf = io.StringIO(stdin_text)
    with contextlib.ExitStack() as stack:
        stack.enter_context(mock.patch.object(sys, "stdin", stdin_buf))
        stack.enter_context(contextlib.redirect_stdout(out))
        stack.enter_context(contextlib.redirect_stderr(err))
        if env is not None:
            stack.enter_context(mock.patch.dict(os.environ, env, clear=True))
        code = cli.main(argv)
    return code, out.getvalue(), err.getvalue()


class TestWifiModule(unittest.TestCase):
    """Tests for `_sys.wifi` parsing, escaping, and config generation."""

    def test_min_python_floor(self) -> None:
        """Verify `_sys` re-exports the `(3, 11)` Python floor."""
        self.assertEqual(MIN_PYTHON, (3, 11))

    def test_normalize_type_variants(self) -> None:
        """Normalize all supported Wi-Fi security tokens and fallback."""
        cases = {
            "": "WPA",
            "wpa": "WPA",
            "WPA2-PSK": "WPA",
            "wpa2psk\n": "WPA",
            "WPA3": "WPA3",
            "sae": "WPA3",
            "WPA3-SAE": "WPA3",
            "wep": "WEP",
            "OPEN": "OPEN",
            "nopass": "OPEN",
            "none": "OPEN",
            "unknown": "WPA",
        }
        for raw, expected in cases.items():
            with self.subTest(raw=raw):
                self.assertEqual(wifi.normalize_type(raw), expected)

    def test_xml_and_conf_escape(self) -> None:
        """Escape XML/wpa_supplicant metacharacters and strip CR/LF."""
        self.assertEqual(
            wifi.xml_escape("A&B <C> \"D\" 'E'\r\n"),
            "A&amp;B &lt;C&gt; &quot;D&quot; &apos;E&apos;",
        )
        self.assertEqual(
            wifi.conf_escape('a\\b"c\r\n'),
            'a\\\\b\\"c',
        )

    def test_collect_profiles_no_eval_and_priorities(self) -> None:
        """Parse sorted `WIFI_*` safely without `eval` and preserve slot spacing."""
        env = {
            "WIFI_SSID_01": "Casa $(touch /tmp/pwn)",
            "WIFI_PASS_01": "s3'cr\"et\\$(id)\n",
            "WIFI_PRIORITY_01": "20",
            "WIFI_SSID_02": "Lab 5G",
            "WIFI_PASS_02": "wpa3pass",
            "WIFI_TYPE_02": "sae",
            "WIFI_SSID_03": "Legacy",
            "WIFI_PASS_03": "12345",
            "WIFI_TYPE_03": "wep",
            "WIFI_SSID_04": "Cafe",
            "WIFI_TYPE_04": "open",
            "WIFI_SSID_05": "MissingPass",
            "WIFI_SSID_06": "",
            "WIFI_PASS_06": "ignored",
        }
        has_any, profiles = wifi.collect_profiles(env)
        self.assertTrue(has_any)
        self.assertEqual([p.suffix for p in profiles], ["01", "02", "03", "04"])
        self.assertEqual(profiles[0].ssid, "Casa $(touch /tmp/pwn)")
        self.assertEqual(profiles[0].password, "s3'cr\"et\\$(id)")
        self.assertEqual([p.priority for p in profiles], [20, 90, 80, 70])
        self.assertEqual([p.security for p in profiles], ["WPA", "WPA3", "WEP", "OPEN"])

    def test_collect_profiles_priority_floor(self) -> None:
        """Clamp automatic descending priority to `1` after 10+ entries."""
        env: dict[str, str] = {}
        for idx in range(1, 13):
            key = f"{idx:02d}"
            env[f"WIFI_SSID_{key}"] = f"Net{key}"
            env[f"WIFI_TYPE_{key}"] = "OPEN"
        _, profiles = wifi.collect_profiles(env)
        self.assertEqual(
            [p.priority for p in profiles],
            [100, 90, 80, 70, 60, 50, 40, 30, 20, 10, 1, 1],
        )

    def test_collect_profiles_empty(self) -> None:
        """Report `has_any=False` when no `WIFI_SSID_*` key exists."""
        self.assertEqual(wifi.collect_profiles({"PATH": "/usr/bin"}), (False, []))

    def test_render_wpa_and_xml_all_types(self) -> None:
        """Render all four security types in `wpa_supplicant` and WLAN XML."""
        profiles = [
            wifi.WifiProfile("1", "Home", "pw1", "WPA", 100),
            wifi.WifiProfile("2", "Fast", "pw2", "WPA3", 90),
            wifi.WifiProfile("3", "Old", "pw3", "WEP", 80),
            wifi.WifiProfile("4", "Pub & Co", "", "OPEN", 70),
        ]
        conf = wifi.render_wpa_supplicant(profiles, country="US")
        self.assertIn("country=US", conf)
        self.assertIn('psk="pw1"', conf)
        self.assertIn("key_mgmt=SAE", conf)
        self.assertIn("ieee80211w=2", conf)
        self.assertIn('wep_key0="pw3"', conf)
        self.assertIn("key_mgmt=NONE", conf)

        xml_wpa3 = wifi.render_wlan_profile_xml(profiles[1])
        self.assertIn("<authentication>WPA3SAE</authentication>", xml_wpa3)
        self.assertIn("<keyMaterial>pw2</keyMaterial>", xml_wpa3)

        xml_wep = wifi.render_wlan_profile_xml(profiles[2])
        self.assertIn("<encryption>WEP</encryption>", xml_wep)
        self.assertIn("<keyType>networkKey</keyType>", xml_wep)

        xml_open = wifi.render_wlan_profile_xml(profiles[3])
        self.assertIn("<name>Pub &amp; Co</name>", xml_open)
        self.assertNotIn("<sharedKey>", xml_open)

    def test_write_secret_files_and_no_password_leak(self) -> None:
        """Write `0600` config files and omit passphrases from messages/scripts."""
        secret = "SuperSecret$99!"
        env = {
            "WIFI_SSID_1": "My Net",
            "WIFI_PASS_1": secret,
            "WIFI_TYPE_1": "WPA2",
        }
        with tempfile.TemporaryDirectory() as tmp:
            wpa_path = os.path.join(tmp, "wpa.conf")
            has_any, msgs = wifi.write_wpa_supplicant(wpa_path, env)
            self.assertTrue(has_any)
            self.assertEqual(len(msgs), 1)
            self.assertNotIn(secret, msgs[0])
            self.assertIn("My Net", msgs[0])
            if os.name == "posix" and not sys.platform.startswith(("msys", "cygwin")):
                mode = stat.S_IMODE(os.stat(wpa_path).st_mode)
                self.assertEqual(mode, 0o600)
            self.assertIn(secret, Path(wpa_path).read_text(encoding="utf-8"))

            xml_dir = os.path.join(tmp, "xml")
            os.mkdir(xml_dir)
            has_xml, script = wifi.write_netsh_profiles(xml_dir, env)
            self.assertTrue(has_xml)
            self.assertNotIn(secret, script)
            self.assertIn("_net_wifi_netsh_one", script)
            xml_file = os.path.join(xml_dir, "profile_001.xml")
            self.assertTrue(os.path.isfile(xml_file))
            if os.name == "posix" and not sys.platform.startswith(("msys", "cygwin")):
                self.assertEqual(stat.S_IMODE(os.stat(xml_file).st_mode), 0o600)
            self.assertIn(secret, Path(xml_file).read_text(encoding="utf-8"))

    def test_emit_nmcli_plan_and_cli_exit_2(self) -> None:
        """Quote `nmcli` plan arguments and return exit `2` when unconfigured."""
        env = {
            "WIFI_SSID_1": "Net's 1",
            "WIFI_PASS_1": "p$(x)",
            "WIFI_TYPE_1": "WPA3",
        }
        has_any, script = wifi.emit_nmcli_plan(env)
        self.assertTrue(has_any)
        self.assertIn("_net_wifi_nmcli_one WPA3", script)
        self.assertIn("'p$(x)'", script)

        for sub in ("nmcli-plan", "write-wpa", "write-netsh"):
            args = ["wifi", sub]
            if sub != "nmcli-plan":
                args.extend(["--", "/tmp/unused"])
            code, out, _ = _run_cli(args, env={})
            self.assertEqual(code, 2, msg=sub)
            self.assertEqual(out, "")


class TestNetworkModule(unittest.TestCase):
    """Tests for `_sys.network` multi-OS resolution, parsing, and Ports logic."""

    def test_parse_switch_args(self) -> None:
        """Parse flags, target, and numeric index while rejecting bad inputs."""
        self.assertIn("_net_help=1", network.parse_switch_args(["--help"]))
        self.assertEqual(
            network.parse_switch_args(["-f", "eth", "1"]),
            "_net_help=0 _net_force=1 _net_raw_iface=eth _net_iface_index=1",
        )
        with self.assertRaises(ValueError):
            network.parse_switch_args(["--bogus"])
        with self.assertRaises(ValueError):
            network.parse_switch_args(["eth", "abc"])
        with self.assertRaises(ValueError):
            network.parse_switch_args(["eth", "0", "extra"])

    def test_freebsd_resolution_isolation_and_pin(self) -> None:
        """Resolve FreeBSD targets, isolation keep-up flags, and pin action."""
        all_if = ["re0", "igb0", "wlan0", "wifibox0", "ue0", "lo0"]
        self.assertEqual(
            network.freebsd_list_category(all_if, "wired"), ["re0", "igb0"]
        )
        self.assertEqual(
            network.resolve_iface_freebsd("auto", "", all_if, ["igb0"], True, True, True),
            "igb0",
        )
        self.assertEqual(
            network.resolve_iface_freebsd("auto", "", all_if, [], False, False, True),
            "wifibox0",
        )
        self.assertEqual(
            network.resolve_iface_freebsd("auto", "", all_if, [], False, False, False),
            "ue0",
        )
        self.assertEqual(
            network.resolve_iface_freebsd("eth", "1", all_if, ["re0"], False, False, False),
            "igb0",
        )
        self.assertEqual(
            network.resolve_iface_freebsd("em", "2", all_if, [], False, False, False),
            "em2",
        )
        self.assertEqual(
            network.freebsd_isolation_plan(all_if, "wlan0"),
            [("re0", 1), ("igb0", 1), ("wifibox0", 0), ("ue0", 1)],
        )
        self.assertEqual(network.freebsd_should_pin("auto", "wlan0"), "none")
        self.assertEqual(network.freebsd_should_pin("eth", "re0"), "remove")
        self.assertEqual(network.freebsd_should_pin("wifi", "wlan0"), "write")

    def test_linux_detection_with_sysfs_symlink(self) -> None:
        """Classify Linux USB/eth/wifi interfaces including sysfs symlinks."""
        with tempfile.TemporaryDirectory() as tmp:
            sys_net = Path(tmp) / "net"
            usb_dev = Path(tmp) / "devices" / "pci0" / "usb1" / "1-1"
            pci_name = "0000-02-00.0" if os.name == "nt" else "0000:02:00.0"
            pci_dev = Path(tmp) / "devices" / "pci0" / pci_name
            usb_dev.mkdir(parents=True)
            pci_dev.mkdir(parents=True)
            for name in ("lo", "enp2s0", "enp3s0", "wlp4s0", "enx001122"):
                (sys_net / name).mkdir(parents=True)
            os.symlink(pci_dev, sys_net / "enp2s0" / "device")
            os.symlink(usb_dev, sys_net / "enp3s0" / "device")
            (sys_net / "enp2s0" / "carrier").write_text("0\n", encoding="utf-8")

            self.assertTrue(network.linux_is_usb_dev("enp3s0", str(sys_net)))
            self.assertTrue(network.linux_is_usb_dev("enx001122", str(sys_net)))
            self.assertFalse(network.linux_is_usb_dev("enp2s0", str(sys_net)))
            self.assertEqual(network.linux_list_category("eth", str(sys_net)), ["enp2s0"])
            self.assertEqual(
                network.linux_list_category("usb", str(sys_net)),
                ["enp3s0", "enx001122"],
            )
            self.assertEqual(network.resolve_iface_linux("wlan", "0", str(sys_net)), "wlp4s0")
            self.assertEqual(network.linux_select_auto_iface(str(sys_net)), "wlp4s0")

            (sys_net / "enp2s0" / "carrier").write_text("1\n", encoding="utf-8")
            self.assertEqual(network.linux_select_auto_iface(str(sys_net)), "enp2s0")

    def test_openbsd_netbsd_illumos_resolution(self) -> None:
        """Resolve OpenBSD, NetBSD, and illumos targets by category and index."""
        headers = network.parse_ifconfig_headers(
            "lo0: flags=8049<UP>\n\tinet 127.0.0.1\nem0: flags=8843<UP>\niwx0: flags=8843<UP>\n"
        )
        self.assertEqual(headers, ["lo0", "em0", "iwx0"])
        self.assertEqual(
            network.resolve_iface_openbsd("wifi", "0", headers, ["iwx0"]), "iwx0"
        )
        self.assertEqual(network.resolve_iface_openbsd("eth", "", headers, []), "em0")
        self.assertEqual(
            network.resolve_iface_netbsd("eth", "", ["lo0", "wm0", "iwm0"]), "wm0"
        )
        self.assertEqual(
            network.resolve_iface_netbsd("wifi", "0", ["lo0", "wm0", "iwm0"]), "iwm0"
        )
        phys = "net0:e1000g0\nnet1:usbecm0\nwlan0:iwh0\n"
        self.assertEqual(network.resolve_iface_illumos("wifi", "", "wlan0\n", phys), "wlan0")
        self.assertEqual(network.resolve_iface_illumos("usb", "", "wlan0\n", phys), "net1")
        self.assertEqual(network.resolve_iface_illumos("eth", "", "wlan0\n", phys), "net0")

    def test_macos_order_services_dedup_and_literal(self) -> None:
        """Deduplicate macOS services with spaces/apostrophes and match literally."""
        raw = (
            "An asterisk (*) denotes that a network service is disabled.\n"
            "Wi-Fi\n"
            "*Gabriel's iPhone USB\n"
            "USB 10/100/1000 LAN\n"
            "VPN [Prod]\n"
        )
        services = network.macos_list_services(raw)
        self.assertEqual(len(services), 4)
        self.assertEqual(services[1], "Gabriel's iPhone USB")

        target, ordered = network.macos_order_services(services, "auto")
        self.assertEqual(target, "")
        self.assertEqual(
            ordered,
            ["USB 10/100/1000 LAN", "Wi-Fi", "Gabriel's iPhone USB", "VPN [Prod]"],
        )

        target2, ordered2 = network.macos_order_services(services, "[prod]")
        self.assertEqual(target2, "VPN [Prod]")
        self.assertEqual(ordered2[0], "VPN [Prod]")
        self.assertEqual(len(ordered2), len(set(ordered2)))

        with self.assertRaises(ValueError):
            network.macos_order_services(services, ".*")

    def test_render_windows_ps_escaping_and_validation(self) -> None:
        """Escape quotes/wildcards and reject invalid indices or control chars."""
        script = network.render_windows_ps("O'Brien[0]*?`x", "1")
        self.assertIn("O''Brien`[0`]`*`?``x", script)
        self.assertIn("$cands[1]", script)
        self.assertIn("Get-NetRoute", network.render_windows_ps("status"))
        self.assertIn("AutomaticMetric Enabled", network.render_windows_ps("auto"))

        with self.assertRaises(ValueError):
            network.render_windows_ps("eth", "not-an-int")
        with self.assertRaises(ValueError):
            network.render_windows_ps("bad\nname", "0")
        with self.assertRaises(ValueError):
            network.render_windows_ps("", "0")

    def test_route_resolv_iface_and_wpa_parsers(self) -> None:
        """Parse route4, route6, resolv.conf, FreeBSD ifconfig, and wpa status."""
        r4 = "   route to: 1.1.1.1\n    gateway: 192.168.1.1\n   priority: 8\n  interface: re0\n"
        self.assertEqual(network.parse_route4(r4), "gateway=192.168.1.1 interface=re0")
        self.assertEqual(
            network.parse_route4(r4, include_priority=True),
            "gateway=192.168.1.1 priority=8 interface=re0",
        )
        r6 = "Destination Gateway Flags Netif\ndefault fe80::1%re0 UG re0\n"
        self.assertEqual(network.parse_route6(r6), "fe80::1%re0 (re0)")

        with tempfile.TemporaryDirectory() as tmp:
            rc = Path(tmp) / "resolv.conf"
            rc.write_text("# comment\nnameserver 1.1.1.1\nnameserver 9.9.9.9\n", encoding="utf-8")
            self.assertEqual(network.parse_resolv_conf(str(rc)), "1.1.1.1 9.9.9.9")

        if_txt = "\tinet 10.0.0.2 netmask 0xffffff00\n\tstatus: active\n"
        self.assertEqual(network.parse_freebsd_iface_status(if_txt), "active")
        self.assertEqual(network.parse_freebsd_iface_ipv4(if_txt), ["10.0.0.2"])
        self.assertEqual(
            network.parse_wpa_status("wpa_state=COMPLETED\nssid=Home Wi-Fi\n"),
            ("COMPLETED", "Home Wi-Fi"),
        )
        self.assertEqual(
            network.parse_nmcli_active_uuid("abc-1:lo\ndef-2:wlp4s0\n", "wlp4s0"),
            "def-2",
        )

    def test_ports_and_zvol_helpers(self) -> None:
        """Resolve quarterly Ports branch, reject bad refs, and pick fallback zvol."""
        self.assertEqual(network.current_ports_quarter(date(2026, 1, 1)), "2026Q1")
        self.assertEqual(network.current_ports_quarter(date(2026, 12, 17)), "2026Q4")
        self.assertEqual(network.resolve_ports_branch("", "2026Q4"), "2026Q4")
        self.assertEqual(network.resolve_ports_branch("quarterly", "2026Q4"), "2026Q4")
        self.assertEqual(network.resolve_ports_branch("main", "2026Q4"), "main")
        for bad in ("-flag", "a..b", "foo.lock", "bad ref", "a//b", "a@{1}"):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    network.resolve_ports_branch(bad, "2026Q4")
        self.assertEqual(
            network.obsolete_ports_branches(
                ["main", "2025Q4", "2026Q3", "2026Q4", "custom"], "2026Q4", "2026Q3"
            ),
            ["2025Q4"],
        )
        self.assertEqual(
            network.select_freebsd_linux_zvol(
                "debian", ["zroot/vm/debian/disk0"], ["zroot/vm/debian"]
            ),
            "zroot/vm/debian/disk0",
        )
        self.assertEqual(
            network.select_freebsd_linux_zvol("debian", [], ["zroot/vm/debian"]),
            "zroot/vm/debian",
        )


class TestRestoreModule(unittest.TestCase):
    """Tests for `_sys.restore` detection, validation, and prune planning."""

    def test_validators_and_vss_commands(self) -> None:
        """Validate slot names, VSS sequence numbers, and PowerShell builders."""
        self.assertTrue(restore.valid_slot("manual_1.0-rc"))
        self.assertFalse(restore.valid_slot(""))
        self.assertFalse(restore.valid_slot("-bad"))
        self.assertFalse(restore.valid_slot("a/b"))

        self.assertTrue(restore.valid_vss_sequence("1"))
        self.assertTrue(restore.valid_vss_sequence("42"))
        self.assertFalse(restore.valid_vss_sequence("0"))
        self.assertFalse(restore.valid_vss_sequence("-1"))
        self.assertFalse(restore.valid_vss_sequence("1; calc"))

        self.assertEqual(
            restore.vss_restore_command("42"),
            "Restore-Computer -RestorePoint 42",
        )
        with self.assertRaises(ValueError):
            restore.vss_restore_command("42; Remove-Item C:\\")
        with self.assertRaises(ValueError):
            restore.vss_checkpoint_command("bad'name")

    def test_detect_backend_matrix(self) -> None:
        """Detect backend across OSes, honoring `macos`/`darwin` and virt guard."""
        self.assertEqual(
            restore.detect_backend("freebsd", "vm", "", "zroot/ROOT/def", True, False, False, False, False, False),
            "",
        )
        self.assertEqual(
            restore.detect_backend("macos", "bare-metal", "", "", False, False, False, False, True, False),
            "apfs-tmutil",
        )
        self.assertEqual(
            restore.detect_backend("darwin", "bare-metal", "", "", False, False, False, False, True, False),
            "apfs-tmutil",
        )
        self.assertEqual(
            restore.detect_backend("freebsd", "bare-metal", "", "zroot/ROOT/def", True, False, False, False, False, False),
            "zfs-bectl",
        )
        self.assertEqual(
            restore.detect_backend("illumos", "bare-metal", "", "rpool/ROOT/oi", False, True, False, False, False, False),
            "zfs-beadm",
        )
        self.assertEqual(
            restore.detect_backend("linux", "bare-metal", "", "", False, False, True, True, False, False),
            "btrfs-snapper",
        )
        self.assertEqual(
            restore.detect_backend("windows", "bare-metal", "", "", False, False, False, False, False, True),
            "ntfs-vss",
        )

    def test_be_helpers_and_timestamp(self) -> None:
        """Inspect `bectl`/`beadm` listings and format timestamps."""
        bectl = "default\tNR\t/\nenv-auto-manual-1\t-\t-\n"
        self.assertTrue(restore.be_has_name("zfs-bectl", bectl, "default"))
        self.assertFalse(restore.be_has_name("zfs-bectl", bectl, "missing"))
        self.assertEqual(restore.active_be_name("zfs-bectl", bectl), "default")

        beadm = "omnios;uuid;NR;/\nold;uuid;-\n"
        self.assertEqual(restore.active_be_name("zfs-beadm", beadm), "omnios")
        self.assertEqual(
            restore.timestamp_name("manual", datetime(2026, 12, 17, 14, 30, 5)),
            "env-auto-manual-20261217-143005",
        )

    def test_plan_prune_all_backends(self) -> None:
        """Protect `N`/`R` BEs and skip Snapper CSV header and snapshot `0`."""
        bectl = (
            "default\tNR\t/\n"
            "env-auto-agent-1\tN\t/\n"
            "env-auto-agent-2\tR\t-\n"
            "env-auto-agent-3\t-\t-\n"
            "env-auto-agent-keep\t-\t-\n"
            "env-auto-manual-1\t-\t-\n"
        )
        self.assertEqual(
            restore.plan_prune("zfs-bectl", "agent", "env-auto-agent-keep", bectl),
            [
                "KEEP_WARN\tenv-auto-agent-1\tN",
                "KEEP_WARN\tenv-auto-agent-2\tR",
                "DELETE\tenv-auto-agent-3",
            ],
        )

        beadm = "env-auto-sys-1;u1;N;/\nenv-auto-sys-2;u2;-;-\n"
        self.assertEqual(
            restore.plan_prune("zfs-beadm", "sys", "", beadm),
            ["KEEP_WARN\tenv-auto-sys-1\tN", "DELETE\tenv-auto-sys-2"],
        )

        snaps = "zroot@env-auto-manual-1\nzroot@env-auto-manual-2\nzroot@other\n"
        self.assertEqual(
            restore.plan_prune(
                "zfs-snapshot", "manual", "env-auto-manual-2", snaps, root_ds="zroot"
            ),
            ["DELETE\tzroot@env-auto-manual-1"],
        )

        snapper = (
            "number,description\n"
            "0,current\n"
            "5,env-auto-manual-1\n"
            "6,env-auto-manual-2\n"
            "7,user-snap\n"
        )
        self.assertEqual(
            restore.plan_prune("btrfs-snapper", "ALL", "env-auto-manual-2", snapper),
            ["DELETE\t5", "DELETE\t7"],
        )
        self.assertEqual(
            restore.plan_prune("btrfs-snapper", "manual", "env-auto-manual-2", snapper),
            ["DELETE\t5"],
        )

        subvols = "env-auto-manual-2\nenv-auto-manual-1\ncustom\n"
        self.assertEqual(
            restore.plan_prune(
                "btrfs-subvol", "manual", "env-auto-manual-2", subvols, btrfs_dir="/.snapshots"
            ),
            ["DELETE\t/.snapshots/env-auto-manual-1"],
        )
        self.assertEqual(
            restore.normalize_snapshot_target("zroot", "snap1"), "zroot@snap1"
        )
        self.assertEqual(
            restore.normalize_snapshot_target("zroot", "zroot@snap1"), "zroot@snap1"
        )


class TestFirewallModule(unittest.TestCase):
    """Tests for `_sys.firewall` parsing and strict input validation."""

    def test_detect_ifaces(self) -> None:
        """Read `pf.conf` macros with defaults and optional `wifibox_if`."""
        self.assertEqual(firewall.detect_ifaces(""), "{ re0, wlan0 }")
        conf = 'wired_if = "igb0"\nwifi_if="wlan0"\nwifibox_if="wifibox0"\n'
        self.assertEqual(firewall.detect_ifaces(conf), "{ igb0, wlan0, wifibox0 }")

    def test_port_proto_and_rule(self) -> None:
        """Validate ports/ranges, protocols, anchors, and synthesized rule text."""
        anchor, rule = firewall.build_open_rule("8000:8010", "both", "", "{ re0, wlan0 }")
        self.assertEqual(anchor, "p8000_8010")
        self.assertEqual(
            rule,
            "pass in quick on { re0, wlan0 } proto { tcp, udp } from <lan_nets> to any port 8000:8010",
        )
        for bad_port in ("0", "65536", "9000:8000", "80:abc", "-1", ""):
            with self.subTest(bad_port=bad_port):
                with self.assertRaises(ValueError):
                    firewall.validate_port_spec(bad_port)
        with self.assertRaises(ValueError):
            firewall.normalize_proto("icmp")
        with self.assertRaises(ValueError):
            firewall.validate_anchor_name("bad/name")
        self.assertEqual(
            firewall.normalize_dev_anchors("  p8080\ndev/web\n"),
            ["dev/p8080", "dev/web"],
        )

    def test_validate_unban_target(self) -> None:
        """Accept valid IP/CIDR/hostname and reject malformed or injected tokens."""
        for ok in ("192.168.1.10", "2001:db8::1", "10.0.0.0/8", "2001:db8::/32", "host-1.example.com"):
            with self.subTest(ok=ok):
                self.assertEqual(firewall.validate_unban_target(ok), ok)
        for bad in ("", "999.999.999.999", "1.2.3.4/99", "-f", "1.2.3.4;id", "a b", "bad_host.com"):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    firewall.validate_unban_target(bad)


class TestToolsModule(unittest.TestCase):
    """Tests for `_sys.tools` specifications, mode parsing, and helpers."""

    def test_parse_mode_precedence(self) -> None:
        """Resolve execution mode giving early exit to help and info flags."""
        self.assertEqual(tools.parse_mode([]), "update")
        self.assertEqual(tools.parse_mode(["--status", "--dry-run"]), "dry-run")
        self.assertEqual(tools.parse_mode(["-n", "-s"]), "status")
        self.assertEqual(tools.parse_mode(["-y", "--yes"]), "update")
        self.assertEqual(tools.parse_mode(["-n", "--help"]), "help")
        self.assertEqual(tools.parse_mode(["-s", "-i"]), "info")

    def test_corepack_detection(self) -> None:
        """Distinguish Corepack shims from standalone `pnpm` binaries."""
        self.assertTrue(tools.is_corepack_path("../lib/node_modules/corepack/dist/pnpm.js"))
        self.assertTrue(tools.is_corepack_path("", "/usr/share/Corepack/pnpm"))
        self.assertFalse(tools.is_corepack_path("/usr/local/bin/pnpm", "/usr/local/bin/pnpm"))
        self.assertFalse(tools.is_real_pnpm(""))
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            real_bin = base / "pnpm"
            real_bin.write_text("#!/bin/sh\n", encoding="utf-8")
            self.assertTrue(tools.is_real_pnpm(str(real_bin)))
            cp_dir = base / "corepack"
            cp_dir.mkdir()
            cp_target = cp_dir / "pnpm.js"
            cp_target.write_text("// shim\n", encoding="utf-8")
            shim = base / "pnpm-shim"
            try:
                os.symlink(cp_target, shim)
            except OSError:
                return
            self.assertFalse(tools.is_real_pnpm(str(shim)))

    def test_needs_root_zig_dry_run_and_ruby_headers(self) -> None:
        """Verify escalation rules, Zig manager preference, dry-run text, and `ruby.h`."""
        self.assertFalse(tools.needs_root("windows", 1000, [False]))
        self.assertFalse(tools.needs_root("linux", 0, [False]))
        self.assertFalse(tools.needs_root("linux", 1000, [True, True]))
        self.assertTrue(tools.needs_root("linux", 1000, [True, False]))

        self.assertEqual(tools.select_zig_manager(True, True), "zvm")
        self.assertEqual(tools.select_zig_manager(False, True), "zigup")
        self.assertEqual(tools.select_zig_manager(False, False), "")

        self.assertEqual(
            tools.format_dry_run(True, "", ["npm", "update", "-g"]),
            "[DRY-RUN] doas/sudo npm update -g",
        )
        self.assertEqual(
            tools.format_dry_run(True, "doas", ["gem", "update"]),
            "[DRY-RUN] doas gem update",
        )
        self.assertEqual(
            tools.format_dry_run(False, "sudo", ["bun", "update", "-g"]),
            "[DRY-RUN] bun update -g",
        )

        self.assertTrue(tools.has_ruby_headers(""))
        with tempfile.TemporaryDirectory() as td:
            self.assertFalse(tools.has_ruby_headers(td))
            (Path(td) / "ruby.h").write_text("", encoding="utf-8")
            self.assertTrue(tools.has_ruby_headers(td))

    def test_render_help_all_specs(self) -> None:
        """Render help for every registered tool updater, orchestrator, and reject invalid."""
        expected = {
            "npm", "pnpm", "bun", "deno", "uv", "pipx", "rustup",
            "cargo", "go", "zig", "gem", "composer", "mise",
        }
        self.assertEqual(set(tools.TOOL_SPECS.keys()), expected)
        for name in sorted(expected):
            with self.subTest(name=name):
                text = tools.render_help(name)
                self.assertIn(f"Uso: update-{name}", text)
                self.assertIn("--dry-run", text)
        orch = tools.render_help("tools")
        self.assertIn("Uso: update-tools", orch)
        self.assertIn("upagy", orch)
        with self.assertRaises(ValueError):
            tools.render_help("nonexistent")


class TestPackagesModule(unittest.TestCase):
    """Tests for `_sys.packages` detection, token quoting, and dry-run logic."""

    def test_detect_distro_family_and_host(self) -> None:
        """Classify OS/distro families across exact IDs, prefixes, ID_LIKE, and markers."""
        self.assertEqual(packages.detect_distro_family("freebsd"), "bsd")
        self.assertEqual(packages.detect_distro_family("illumos"), "illumos")
        self.assertEqual(packages.detect_distro_family("macos"), "darwin")
        self.assertEqual(packages.detect_distro_family("windows"), "windows")
        self.assertEqual(packages.detect_distro_family("linux", 'ID="almalinux"\n'), "fedora")
        self.assertEqual(packages.detect_distro_family("linux", "ID=opensuse-tumbleweed\n"), "suse")
        self.assertEqual(packages.detect_distro_family("linux", 'ID=custom\nID_LIKE="arch"\n'), "arch")
        self.assertEqual(packages.detect_distro_family("linux", "", ["/etc/devuan_version"]), "debian")
        self.assertEqual(packages.detect_distro_family("linux", ""), "unknown")

        with tempfile.TemporaryDirectory() as td:
            etc = Path(td) / "etc"
            etc.mkdir()
            (etc / "os-release").write_text("ID=fedora\n# comment\n", encoding="utf-8")
            self.assertEqual(packages.detect_distro_family_from_host("linux", td), "fedora")
            (etc / "os-release").unlink()
            (etc / "arch-release").write_text("", encoding="utf-8")
            self.assertEqual(packages.detect_distro_family_from_host("linux", td), "arch")

    def test_resolve_system_manager(self) -> None:
        """Pick native package manager respecting illumos IPS fallback and OS rules."""
        self.assertEqual(packages.resolve_system_manager("fedora", "linux", ["tdnf"]), "tdnf")
        self.assertEqual(packages.resolve_system_manager("fedora", "linux", ["dnf", "tdnf"]), "dnf")
        self.assertEqual(packages.resolve_system_manager("arch", "linux", []), "")
        self.assertEqual(packages.resolve_system_manager("bsd", "freebsd", ["pkg"]), "pkg")
        self.assertEqual(packages.resolve_system_manager("bsd", "openbsd", ["pkg_add"]), "pkg-add")
        self.assertEqual(packages.resolve_system_manager("bsd", "netbsd", ["pkgin"]), "pkgin")
        self.assertEqual(packages.resolve_system_manager("illumos", "illumos", ["pkg", "pkgin"], True), "ips")
        self.assertEqual(packages.resolve_system_manager("illumos", "illumos", ["pkgin"], True), "pkgin")
        self.assertEqual(packages.resolve_system_manager("illumos", "illumos", ["pkg"], False), "ips")
        self.assertEqual(packages.resolve_system_manager("illumos", "illumos", [], True), "")
        self.assertEqual(packages.resolve_system_manager("darwin", "macos", ["brew"]), "brew")
        self.assertEqual(packages.resolve_system_manager("windows", "windows", ["pacman"]), "pacman")

    def test_package_tokens_and_filter_args(self) -> None:
        """Deduplicate safe package tokens, drop unsafe entries, and strip generic flags."""
        raw = "pkg-a\npkg_b@1.0\npkg-a\n--noconfirm\n-f\nbad;id\nfoo+bar\n"
        self.assertEqual(packages.parse_package_tokens(raw), ["pkg-a", "pkg_b@1.0", "foo+bar"])
        self.assertEqual(packages.quote_package_tokens(raw), "pkg-a pkg_b@1.0 foo+bar")
        self.assertEqual(packages.quote_package_tokens("  -x  ;rm "), "")

        self.assertEqual(
            packages.filter_system_args(["-y", "--dry-run", "--refresh", "quarterly"]),
            ("dry-run", ["--refresh", "quarterly"]),
        )
        self.assertEqual(packages.filter_system_args(["--yes", "-h", "foo"]), ("help", []))
        self.assertEqual(packages.filter_system_args(["-i"]), ("info", []))
        self.assertEqual(packages.extract_ports_branch(["--refresh", "quarterly", "-v"]), "quarterly")
        self.assertEqual(packages.extract_ports_branch(["--yes", "-f"]), "")

    def test_dry_run_xdg_agy_ports_and_help(self) -> None:
        """Validate dry-run formatting, XDG deduplication, `agy`, gitlink ports, and help."""
        self.assertEqual(
            packages.format_system_dry_run("pacman", "linux", "sudo"),
            "[DRY-RUN] sudo pacman --noconfirm -Syu",
        )
        self.assertEqual(
            packages.format_system_dry_run("pacman", "windows", "sudo"),
            "[DRY-RUN] pacman --noconfirm -Syu",
        )
        self.assertEqual(
            packages.format_system_dry_run("brew", "macos", "sudo", ["--cask"]),
            "[DRY-RUN] brew update && brew upgrade --cask",
        )
        with self.assertRaises(ValueError):
            packages.format_system_dry_run("bogus", "linux", "sudo")

        fp = packages.FLATPAK_EXPORTS_DIR
        self.assertEqual(
            packages.ensure_colon_entry("", fp),
            f"{packages.DEFAULT_XDG_DATA_DIRS}:{fp}",
        )
        self.assertEqual(packages.ensure_colon_entry(f"/a:{fp}:/b", fp), f"/a:{fp}:/b")
        self.assertEqual(packages.ensure_colon_entry("", fp, ""), fp)

        self.assertEqual(packages.agy_godebug(""), packages.DEFAULT_COMPAT_GODEBUG)
        self.assertEqual(packages.agy_godebug("netdns=cgo"), "netdns=cgo")

        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            cand_dir = base / "bin"
            cand_dir.mkdir()
            agy = cand_dir / "agy"
            agy.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            agy.chmod(stat.S_IRWXU)
            non_exec = cand_dir / "agy-noexec"
            non_exec.write_text("#!/bin/sh\n", encoding="utf-8")
            non_exec.chmod(stat.S_IRUSR | stat.S_IWUSR)
            if not os.access(non_exec, os.X_OK):
                self.assertEqual(packages.resolve_agy_bin(str(non_exec), td, ()), "")
            self.assertEqual(packages.resolve_agy_bin(str(agy), td, ()), str(agy))
            self.assertEqual(packages.resolve_agy_bin("", td, [str(base / "missing"), str(agy)]), str(agy))
            self.assertEqual(packages.resolve_agy_bin("", td, [str(base / "missing")]), "")

            ports = base / "ports"
            ports.mkdir()
            self.assertFalse(packages.has_ports_repo(str(ports), extra_roots=()))
            (ports / ".git").write_text("gitdir: /tmp/x\n", encoding="utf-8")
            self.assertTrue(packages.has_ports_repo(str(ports), extra_roots=()))

        self.assertIn("Uso: update-agy", packages.render_help("agy"))
        self.assertIn("Uso: update-system", packages.render_help("system"))
        with self.assertRaises(ValueError):
            packages.render_help("other")


class TestLifecycleModule(unittest.TestCase):
    """Tests for `_sys.lifecycle` cleanup plans, extra managers, and env detection."""

    def test_clean_plan_and_extra_managers(self) -> None:
        """Build ordered clean plans and extra manager lists, skipping Linuxbrew on macOS."""
        linux_plan = lifecycle.resolve_clean_plan("arch", "linux", ["pacman", "brew", "flatpak"])
        self.assertEqual([k for k, _ in linux_plan], ["pacman", "linuxbrew", "flatpak"])
        mac_plan = lifecycle.resolve_clean_plan("darwin", "macos", ["brew", "flatpak"])
        self.assertEqual([k for k, _ in mac_plan], ["brew", "flatpak"])
        win_plan = lifecycle.resolve_clean_plan("windows", "windows", ["pacman"])
        self.assertEqual([k for k, _ in win_plan], ["pacman-win"])

        linux_extra = lifecycle.resolve_extra_managers("linux", ["paru", "yay", "brew", "flatpak", "zap"])
        self.assertEqual([k for k, _, _ in linux_extra], ["aur", "brew", "flatpak", "zap"])
        mac_extra = lifecycle.resolve_extra_managers("macos", ["brew", "mas"])
        self.assertEqual([k for k, _, _ in mac_extra], ["mas"])

    def test_env_components_and_help(self) -> None:
        """Detect resident components including `.git` gitlink files and render help."""
        with tempfile.TemporaryDirectory() as td:
            home = Path(td)
            xdg = home / "cfg"
            vault = home / ".local" / "share" / "vault"
            vault.mkdir(parents=True)
            (vault / ".git").write_text("gitdir: ../real\n", encoding="utf-8")
            nvim = xdg / "nvim" / ".git"
            nvim.mkdir(parents=True)
            found = lifecycle.detect_env_components(str(home), str(xdg), include_system=False)
            self.assertEqual(found, ["vault", "editors"])
            matched = lifecycle.match_env_components(
                [str(home / ".local" / "share" / "profile" / ".git")],
                str(home),
                include_system=False,
            )
            self.assertEqual(matched, ["profile"])

        for cmd in ("clean-system", "update-packages", "update-environment", "update-all"):
            with self.subTest(cmd=cmd):
                self.assertIn(f"Uso: {cmd}", lifecycle.render_help(cmd))
        with self.assertRaises(ValueError):
            lifecycle.render_help("nope")


class TestCliDispatcher(unittest.TestCase):
    """Smoke tests for `_sys.cli.main` dispatch and error handling."""

    def test_dispatch_success_and_errors(self) -> None:
        """Verify valid dispatch, unknown groups, and missing arguments."""
        code, out, _ = _run_cli(["wifi", "normalize-type", "--", "wpa3"])
        self.assertEqual((code, out), (0, "WPA3"))

        code, out, _ = _run_cli(["firewall", "valid-unban", "--", "999.999.999.999"])
        self.assertEqual(code, 1)
        self.assertEqual(out, "")

        code, _, err = _run_cli(["unknown"])
        self.assertEqual(code, 1)
        self.assertIn("Uso:", err)

        code, _, err = _run_cli(["unknown", "cmd"])
        self.assertEqual(code, 1)
        self.assertIn("desconhecido", err)

    def test_dispatch_tools_packages_lifecycle(self) -> None:
        """Verify CLI routing for `tools`, `packages`, and `lifecycle` subcommands."""
        self.assertEqual(_run_cli(["tools", "parse-mode", "--", "-s", "-n"])[:2], (0, "dry-run\n"))
        self.assertEqual(_run_cli(["tools", "select-zig", "--", "0", "0"])[0], 1)
        self.assertEqual(_run_cli(["tools", "select-zig", "--", "1", "1"])[:2], (0, "zvm\n"))
        code, out, _ = _run_cli(["tools", "help", "--", "uv"])
        self.assertEqual(code, 0)
        self.assertIn("update-uv", out)

        self.assertEqual(
            _run_cli(["packages", "quote-tokens"], stdin_text="a\n-bad\nb\na\n")[:2],
            (0, "a b\n"),
        )
        code, out, _ = _run_cli(["packages", "filter-args", "--", "_u", "-y", "quarterly"])
        self.assertEqual(code, 0)
        self.assertIn("_u_mode=update", out)
        self.assertIn("_u_pbranch=quarterly", out)
        self.assertEqual(_run_cli(["packages", "filter-args", "--", "bad", "-y"])[0], 1)
        self.assertEqual(_run_cli(["packages", "filter-args", "--", "_é", "-y"])[0], 1)
        self.assertEqual(_run_cli(["packages", "filter-args", "--", "_x;id", "-y"])[0], 1)

        code, out, _ = _run_cli(["lifecycle", "clean-plan", "--", "arch", "linux", "pacman flatpak"])
        self.assertEqual(code, 0)
        self.assertEqual(len(out.splitlines()), 2)
        code, out, _ = _run_cli(["lifecycle", "extra-managers", "--", "macos", "brew mas"])
        self.assertEqual(code, 0)
        self.assertIn("update-mas", out)
        self.assertNotIn("update-brew", out)
        self.assertEqual(_run_cli(["lifecycle", "env-components", "--", "/nonexistent", "", "0"])[:2], (0, ""))
        self.assertEqual(_run_cli(["tools", "nope"])[0], 1)
        self.assertEqual(_run_cli(["packages", "nope"])[0], 1)
        self.assertEqual(_run_cli(["lifecycle", "nope"])[0], 1)


if __name__ == "__main__":
    unittest.main()


class TestGemUpdateCheck(unittest.TestCase):
    """Verify RubyGems output inspection catches rescued build errors."""

    def test_clean_output_passes(self) -> None:
        """Clean gem update output reports no errors."""
        has_err, failed = tools.analyze_gem_update_output(
            "Updating installed gems\nNothing to update\n"
        )
        self.assertFalse(has_err)
        self.assertEqual(failed, ())

    def test_rescued_native_extension_failure_detected(self) -> None:
        """Native extension BuildError lines fail loudly with gem name."""
        sample = (
            "Updating installed gems\n"
            "Updating psych\n"
            "Building native extensions. This could take a while...\n"
            "ERROR:  Error installing psych:\n"
            "\tERROR: Failed to build gem native extension.\n"
            "ERROR:  While executing gem ... (Gem::Ext::BuildError)\n"
            "Gems updated: foo\n"
        )
        has_err, failed = tools.analyze_gem_update_output(sample)
        self.assertTrue(has_err)
        self.assertEqual(failed, ("psych",))

    def test_cli_tools_gem_check(self) -> None:
        """CLI `tools gem-check` routes clean and failed stdin streams."""
        buf_ok = io.StringIO()
        with mock.patch(
            "sys.stdin", io.StringIO("Updating installed gems\nNothing to update\n")
        ), contextlib.redirect_stdout(buf_ok):
            rc = cli.main(["tools", "gem-check"])
        self.assertEqual(rc, 0)
        self.assertEqual(buf_ok.getvalue().strip(), "")

        buf_err = io.StringIO()
        sample = (
            "Updating psych\n"
            "ERROR:  Error installing psych:\n"
            "\tERROR: Failed to build gem native extension.\n"
        )
        with mock.patch("sys.stdin", io.StringIO(sample)), contextlib.redirect_stdout(
            buf_err
        ):
            rc = cli.main(["tools", "gem-check"])
        self.assertEqual(rc, 1)
        self.assertEqual(buf_err.getvalue().strip(), "psych")
