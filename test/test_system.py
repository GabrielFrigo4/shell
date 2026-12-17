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

from _sys import MIN_PYTHON, cli, firewall, network, restore, wifi  # noqa: E402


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
            pci_dev = Path(tmp) / "devices" / "pci0" / "0000:02:00.0"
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


if __name__ == "__main__":
    unittest.main()
