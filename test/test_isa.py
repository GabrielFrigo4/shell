# ----------------------------------------------------------------
# Tests: Pure ISA Compatibility Matrix, --dry-run & Entry Flags
# ----------------------------------------------------------------
"""Unit tests for `_hyp._isa`, dry-run flag parsing, and help coloring."""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import unittest
from pathlib import Path
from unittest import mock

_SHELL_ROOT = Path(__file__).resolve().parents[1]
_LIB_DIR = str(_SHELL_ROOT / "library")
_VIRT_DIR = str(_SHELL_ROOT / "library" / "virtualization")
for _p in (_LIB_DIR, _VIRT_DIR):
    if _p not in sys.path:
        sys.path.insert(0, _p)

from _hyp import _isa, help_text, profile

_V2_FLAGS = "sse3 lahf_lm cx16 popcnt sse4_1 sse4_2 ssse3"
_V3_FLAGS = f"{_V2_FLAGS} avx avx2 bmi1 bmi2 f16c fma lzcnt movbe osxsave"
_V4_FLAGS = f"{_V3_FLAGS} avx512f avx512bw avx512cd avx512dq avx512vl"


class TestIsaMatrix(unittest.TestCase):
    """Verify ISA ordering, host overrides, Win32 rules, and target floor checks."""

    def test_separate_debian_and_devuan_entries(self) -> None:
        self.assertIn("debian", _isa.TARGET_ISA_FLOOR)
        self.assertIn("devuan", _isa.TARGET_ISA_FLOOR)
        self.assertIn("arch", _isa.TARGET_ISA_FLOOR)
        self.assertIn("artix", _isa.TARGET_ISA_FLOOR)
        self.assertIsNot(
            _isa.TARGET_ISA_FLOOR["debian"], _isa.TARGET_ISA_FLOOR["devuan"]
        )
        self.assertIsNot(
            _isa.TARGET_ISA_FLOOR["arch"], _isa.TARGET_ISA_FLOOR["artix"]
        )
        self.assertEqual(_isa.TARGET_ISA_FLOOR["rocky"]["riscv64"], "rva20")
        self.assertEqual(_isa.TARGET_ISA_FLOOR["netbsd"]["riscv64"], "rva20")
        self.assertIsNone(_isa.TARGET_ISA_FLOOR["devuan"]["riscv64"])
        self.assertIsNone(_isa.TARGET_ISA_FLOOR["arch"]["riscv64"])
        self.assertIsNone(_isa.TARGET_ISA_FLOOR["artix"]["arm64"])
        self.assertIsNone(_isa.TARGET_ISA_FLOOR["artix"]["riscv64"])

    def test_x86_64_levels(self) -> None:
        v1 = _isa.HostISA("x86_64", "x86-64-v1", frozenset())
        v2 = _isa.HostISA("x86_64", "x86-64-v2", frozenset(_V2_FLAGS.split()))
        v3 = _isa.HostISA("x86_64", "x86-64-v3", frozenset(_V3_FLAGS.split()))
        v4 = _isa.HostISA("x86_64", "x86-64-v4", frozenset(_V4_FLAGS.split()))
        self.assertEqual(_isa.check_compat("debian", v1).status, "OK")
        self.assertEqual(_isa.check_compat("devuan", v1).status, "OK")
        self.assertEqual(_isa.check_compat("arch", v1).status, "OK")
        self.assertEqual(_isa.check_compat("artix", v1).status, "OK")
        self.assertEqual(_isa.check_compat("windows", v1).status, "INSUFFICIENT_ISA")
        self.assertEqual(_isa.check_compat("windows", v2).status, "OK")
        self.assertEqual(_isa.check_compat("rocky", v2).status, "INSUFFICIENT_ISA")
        self.assertEqual(_isa.check_compat("rocky", v3).status, "OK")
        self.assertEqual(_isa.check_compat("rocky", v4).status, "OK")

    def test_arm64_and_riscv64_floors(self) -> None:
        arm80 = _isa.HostISA("arm64", "armv8.0-a", frozenset())
        arm81 = _isa.HostISA("arm64", "armv8.1-a", frozenset({"lse", "crc32"}))
        rv20 = _isa.HostISA("riscv64", "rva20", frozenset())
        self.assertEqual(_isa.check_compat("omnios", arm80).status, "UNSUPPORTED_ARCH")
        self.assertEqual(_isa.check_compat("windows", arm80).status, "INSUFFICIENT_ISA")
        self.assertEqual(_isa.check_compat("windows", arm81).status, "OK")
        self.assertEqual(_isa.check_compat("omnios", rv20).status, "UNSUPPORTED_ARCH")
        self.assertEqual(_isa.check_compat("devuan", rv20).status, "UNSUPPORTED_ARCH")
        self.assertEqual(_isa.check_compat("windows", rv20).status, "UNSUPPORTED_ARCH")
        self.assertEqual(_isa.check_compat("rocky", rv20).status, "OK")
        self.assertEqual(_isa.check_compat("netbsd", rv20).status, "OK")
        self.assertEqual(_isa.check_compat("freebsd", rv20).status, "OK")

    def test_detect_overrides_and_arm_fp16_rule(self) -> None:
        env = {
            "SETUP_CPU_ARCH_OVERRIDE": "amd64",
            "SETUP_CPU_FLAGS_OVERRIDE": _V3_FLAGS.replace("sse4_1", "sse4.1").replace("sse4_2", "sse4.2"),
        }
        with mock.patch.dict(os.environ, env, clear=False):
            host = _isa.detect_host_isa()
        self.assertEqual(host.arch, "x86_64")
        self.assertEqual(host.level, "x86-64-v3")
        self.assertIn("sse4_1", host.flags)

        with mock.patch.dict(
            os.environ,
            {"SETUP_CPU_ARCH_OVERRIDE": "arm64", "SETUP_CPU_FLAGS_OVERRIDE": "fp16"},
            clear=False,
        ):
            self.assertEqual(_isa.detect_host_isa().level, "armv8.0-a")

        with mock.patch.dict(
            os.environ,
            {"SETUP_CPU_ARCH_OVERRIDE": "arm64", "SETUP_CPU_FLAGS_OVERRIDE": "lse crc32 fp16"},
            clear=False,
        ):
            self.assertEqual(_isa.detect_host_isa().level, "armv8.1-a")

    def test_win32_constants_no_synthesis_and_dmesg_filter(self) -> None:
        self.assertEqual(
            dict(_isa._WIN_FEATURES),
            {
                13: "sse3",
                14: "cx16",
                17: "osxsave",
                30: "aes",
                31: "crc32",
                34: "lse",
                36: "ssse3",
                37: "sse4_1",
                38: "sse4_2",
                39: "avx",
                40: "avx2",
                41: "avx512f",
                42: "erms",
                60: "bmi2",
                62: "lse2",
                67: "fp16",
            },
        )
        with (
            mock.patch.object(_isa, "_read_cpu_flags", return_value=("sse3 cx16 osxsave ssse3 sse4_1 sse4_2 avx avx2 bmi2 avx512f", True)),
            mock.patch.dict(os.environ, {"SETUP_CPU_ARCH_OVERRIDE": "x86_64"}, clear=False),
        ):
            host = _isa.detect_host_isa()
            self.assertFalse(host.known)
            for forbidden in ("popcnt", "bmi1", "fma", "movbe", "f16c", "lahf_lm", "lzcnt", "abm", "avx512bw", "avx512cd", "avx512dq", "avx512vl"):
                self.assertNotIn(forbidden, host.flags)
            self.assertEqual(_isa.check_compat("rocky", host).status, "OK")

        dmesg = "\n".join([
            "usb0: <XHCI fake_flag> on pci0",
            "cpu0: <Intel(R)> Features=0x1<SSE3,POPCNT>",
            "  AMD Features=0x2<LAHF,ABM>",
        ])
        parsed = _isa.normalize_flags(_isa._parse_dmesg_flags(dmesg))
        self.assertIn("sse3", parsed)
        self.assertIn("lahf_lm", parsed)
        self.assertNotIn("fake_flag", parsed)

    def test_dry_run_profile_flag(self) -> None:
        prof, pos = profile.parse_args(["--distro", "devuan", "--dry-run", "box1"])
        self.assertEqual(prof.dry_run, 1)
        self.assertEqual(prof.distro, "devuan")
        self.assertEqual(pos[0], "box1")
        out = profile.profile_assignments(prof, pos, include_all=True)
        self.assertIn("_hyp_prov_dry_run=1", out)

    def test_help_red_on_incompatible_target_and_plain_on_no_color(self) -> None:
        env_red = {
            "SETUP_CPU_ARCH_OVERRIDE": "arm64",
            "SETUP_CPU_FLAGS_OVERRIDE": "atomics",
        }
        with mock.patch.dict(os.environ, env_red, clear=False):
            with mock.patch("_ui.ui_tier", return_value="ansi"):
                txt = help_text.render_help("ixc")
                self.assertIn("\x1b[", txt)
                self.assertIn("indisponível em arm64", txt)
            with mock.patch("_ui.ui_tier", return_value="plain"):
                plain = help_text.render_help("ixc")
                self.assertNotIn("\x1b[", plain)

    def test_consume_entry_flags_accepts_name_after_exec(self) -> None:
        script = (
            f"SHELL_REPO_DIR='{_SHELL_ROOT}'; "
            f". '{_SHELL_ROOT}/library/virtualization/containers.sh'; "
            "_hyp_custom_user=''; _hyp_custom_name=''; "
            "set -- -n mybox --root -- uname -a; "
            "_hyp_container_consume_entry_flags \"$@\"; "
            "shift \"${_hyp_entry_shift}\"; "
            "printf '%s|%s|%s\\n' \"${_hyp_entry_name}\" \"${_hyp_entry_user}\" \"$*\""
        )
        if os.name == "nt" and not shutil.which("zsh") and not shutil.which("bash"):
            self.skipTest("No POSIX shell available on Windows host")
        shell_bin = shutil.which("zsh") or shutil.which("bash") or shutil.which("sh") or "sh"
        proc = subprocess.run(
            [shell_bin, "-c", script],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            timeout=30,
            check=True,
        )
        self.assertEqual(proc.stdout.strip(), "mybox|root|uname -a")


if __name__ == "__main__":
    unittest.main()
