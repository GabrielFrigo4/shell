# ----------------------------------------------------------------
# Module: Unit Tests for Hypervisor Python Core (_hyp)
# ----------------------------------------------------------------
"""Unit tests covering the standalone `_hyp` hypervisor package."""

from __future__ import annotations

import contextlib
import io
import os
import stat
import sys
import tempfile
import unittest
from datetime import datetime
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
_HYP_PARENT = str(
    Path(__file__).resolve().parent.parent / "library" / "virtualization"
)
if _HYP_PARENT not in sys.path:
    sys.path.insert(0, _HYP_PARENT)

from _hyp import cli, cpu, defaults, help_text, images, listing, ops, profile


class _FakeHttpClient:
    """In-memory `HttpClient` stub for deterministic image resolution tests."""

    def __init__(
        self,
        bodies: dict[str, str] | None = None,
        reachable: set[str] | None = None,
    ) -> None:
        """Initialize stubbed GET response bodies and reachable HEAD URLs.

        Args:
            bodies: Mapping from exact URL to response body text.
            reachable: Set of exact URLs returning True for HEAD probes.
        """
        self._bodies = dict(bodies or {})
        self._reachable = set(reachable or set())

    def fetch_text(self, url: str, timeout: int = 8) -> str:
        """Return the stubbed response text for URL, or empty string.

        Args:
            url: Requested URL.
            timeout: Unused timeout parameter matching `HttpClient`.

        Returns:
            Configured body string or empty string when absent.
        """
        _ = timeout
        return self._bodies.get(url, "")

    def head_ok(self, url: str, timeout: int = 6) -> bool:
        """Return True when URL is present in the reachable set.

        Args:
            url: Requested URL.
            timeout: Unused timeout parameter matching `HttpClient`.

        Returns:
            True if URL was marked reachable, else False.
        """
        _ = timeout
        return url in self._reachable


def _run_cli(
    argv: list[str],
    stdin_text: str = "",
    env: dict[str, str] | None = None,
) -> tuple[int, str, str]:
    """Invoke `_hyp.cli.main` capturing exit status, stdout, and stderr.

    Args:
        argv: Command arguments excluding the program name.
        stdin_text: Optional text fed to `sys.stdin`.
        env: Optional replacement environment mapping for the invocation.

    Returns:
        Tuple `(exit_code, stdout_text, stderr_text)`.
    """
    out_buf = io.StringIO()
    err_buf = io.StringIO()
    in_buf = io.StringIO(stdin_text)
    with contextlib.ExitStack() as stack:
        stack.enter_context(contextlib.redirect_stdout(out_buf))
        stack.enter_context(contextlib.redirect_stderr(err_buf))
        stack.enter_context(mock.patch.object(sys, "stdin", in_buf))
        if env is not None:
            stack.enter_context(mock.patch.dict(os.environ, env, clear=True))
        code = cli.main(argv)
    return code, out_buf.getvalue(), err_buf.getvalue()


class TestDefaults(unittest.TestCase):
    """Tests for `_hyp.defaults` guest metadata, paths, and quoting."""

    def test_state_dirs_honor_xdg_and_home(self) -> None:
        """Verify XDG_STATE_HOME precedence and HOME fallback for state dirs."""
        env_xdg = {"HOME": "/u/demo", "XDG_STATE_HOME": "/var/state/demo"}
        self.assertEqual(
            defaults.state_vms_dir(env_xdg), Path("/var/state/demo/shell/vms")
        )
        self.assertEqual(
            defaults.state_containers_dir(env_xdg),
            Path("/var/state/demo/shell/containers"),
        )
        env_home = {"HOME": "/u/demo"}
        self.assertEqual(
            defaults.state_vms_dir(env_home),
            Path("/u/demo/.local/state/shell/vms"),
        )

    def test_default_names_and_users_with_overrides(self) -> None:
        """Verify canonical VM names, users (`wn`/`mx`), and env overrides."""
        self.assertEqual(defaults.default_vm_name("lx", {}), "debian")
        self.assertEqual(defaults.default_vm_name("ix", {}), "omnios")
        self.assertEqual(defaults.default_vm_name("custom", {}), "custom")
        self.assertEqual(
            defaults.default_vm_name("fb", {"FREEBSD_VM_NAME": "fbsd15"}),
            "fbsd15",
        )
        self.assertEqual(defaults.default_vm_user("wn", {}), "windows")
        self.assertEqual(defaults.default_vm_user("mx", {}), "macos")
        self.assertEqual(
            defaults.default_vm_user("fb", {"FREEBSD_USER": "bsd"}), "bsd"
        )
        self.assertEqual(
            defaults.default_vm_user(
                "fb", {"FREEBSD_HOST_USER": "primary", "FREEBSD_USER": "bsd"}
            ),
            "primary",
        )
        self.assertEqual(defaults.default_vm_user("zz", {"USER": "op"}), "op")
        self.assertEqual(defaults.default_vm_user("zz", {}), "root")

    def test_default_ip_and_state_resolution(self) -> None:
        """Verify static IP fallbacks, overrides, and `.env` state reads."""
        self.assertEqual(defaults.default_vm_ip("lx", "freebsd", {}), "192.168.8.2")
        self.assertEqual(defaults.default_vm_ip("ix", "illumos", {}), "192.168.8.6")
        self.assertEqual(defaults.default_vm_ip("lx", "illumos", {}), "")
        self.assertEqual(defaults.default_vm_ip("lx", "macos", {}), "127.0.0.1")
        self.assertEqual(defaults.default_vm_ip("fb", "netbsd", {}), "127.0.0.1")
        self.assertEqual(defaults.default_vm_ip("lx", "linux", {}), "")
        self.assertEqual(
            defaults.default_vm_ip("lx", "linux", {"LINUX_HOST_IP": "10.0.0.9"}),
            "10.0.0.9",
        )
        self.assertEqual(defaults.default_vm_ip("unknown", "freebsd", {}), "")
        self.assertEqual(defaults.vm_state_read("", "VM_IP", {}), "")

        with tempfile.TemporaryDirectory() as tmp:
            vms = Path(tmp) / "shell" / "vms"
            vms.mkdir(parents=True)
            (vms / "lab.env").write_text(
                "VM_IP=10.20.0.5\nVM_USER=dev\nVM_GUEST_ID=fb\nEXTRA=a=b\n",
                encoding="utf-8",
            )
            env = {"XDG_STATE_HOME": tmp}
            self.assertEqual(defaults.vm_state_read("lab", "EXTRA", env), "a=b")
            self.assertEqual(defaults.vm_state_read("lab", "MISSING", env), "")
            self.assertEqual(
                defaults.resolve_vm_ip("lx", "lab", "linux", env), "10.20.0.5"
            )
            self.assertEqual(defaults.resolve_vm_user("lx", "lab", env), "dev")
            self.assertEqual(defaults.resolve_vm_user("lx", "rocky", env), "rocky")
            self.assertEqual(defaults.resolve_vm_user("lx", "alpine", env), "alpine")
            self.assertEqual(defaults.guess_vm_type("lab", env), "fb")

    def test_resolve_lx_target_and_guess_vm_type(self) -> None:
        """Verify Linux target resolution and guest type inference."""
        self.assertEqual(
            defaults.resolve_lx_target("", "", "freebsd", {}),
            ("debian", "debian", "192.168.8.2"),
        )
        self.assertEqual(
            defaults.resolve_lx_target("", "rocky", "freebsd", {}),
            ("rocky", "rocky", "192.168.8.2"),
        )
        self.assertEqual(
            defaults.resolve_lx_target("rk1", "rocky", "linux", {}),
            ("rk1", "rocky", ""),
        )
        self.assertEqual(
            defaults.resolve_lx_target("", "alpine", "freebsd", {}),
            ("alpine", "alpine", "192.168.8.2"),
        )
        self.assertEqual(
            defaults.resolve_lx_target("a1", "alpine", "linux", {}),
            ("a1", "alpine", ""),
        )
        self.assertEqual(
            defaults.resolve_lx_target(
                "",
                "alpine",
                "linux",
                {"ALPINE_VM_NAME": "alpbox", "ALPINE_HOST_USER": "alpops"},
            ),
            ("alpbox", "alpops", ""),
        )
        self.assertIn("alpine", help_text._VM_EXTRA_OPTS["lx"])
        with self.assertRaises(ValueError):
            defaults.resolve_lx_target("", "nonexistent-distro", "linux", {})

        self.assertEqual(defaults.guess_vm_type("my-Ubuntu-box", {}), "lx")
        self.assertEqual(defaults.guess_vm_type("lx-dev", {}), "lx")
        self.assertEqual(defaults.guess_vm_type("fb_test", {}), "fb")
        self.assertEqual(defaults.guess_vm_type("DarwinVM", {}), "mx")
        self.assertEqual(defaults.guess_vm_type("omnios-prod", {}), "ix")
        self.assertEqual(defaults.guess_vm_type("alpine-lab", {}), "lx")
        self.assertEqual(defaults.guess_vm_type("devuan-box", {}), "lx")
        self.assertEqual(defaults.guess_vm_type("mystery", {}), "vm")

    def test_validate_share_dir_and_quoting(self) -> None:
        """Verify root share-dir safety checks and quoting/cd helpers."""
        env = {"HOME": "/u/demo"}
        self.assertEqual(defaults.validate_share_dir("", "rw", env), "/u/demo")
        self.assertEqual(defaults.validate_share_dir("/data///", "rw", env), "/data")
        self.assertEqual(defaults.validate_share_dir("/", "ro", env), "/")
        with self.assertRaises(ValueError):
            defaults.validate_share_dir("/", "rw", env)
        with self.assertRaises(ValueError):
            defaults.validate_share_dir("///", "rw", env)

        self.assertEqual(defaults.shell_quote_args([]), "")
        self.assertEqual(
            defaults.shell_quote_args(["echo", "a b", "it's"]),
            "echo 'a b' 'it'\"'\"'s'",
        )
        self.assertEqual(defaults.bhyve_cd_prefix("/etc", env), "")
        self.assertEqual(
            defaults.bhyve_cd_prefix("/u/demo/my dir", env),
            "cd -- '/u/demo/my dir' 2> \"/dev/null\" || true; ",
        )
        self.assertEqual(
            defaults.cd_prefix_if_under("/tmp/x", "/"),
            'cd -- /tmp/x 2> "/dev/null" || true; ',
        )

    def test_container_pwd_cd_and_bhyve_ssh_env(self) -> None:
        """Verify container share-based cd prefix and bhyve SSH env modes."""
        with tempfile.TemporaryDirectory() as tmp:
            cdir = Path(tmp) / "shell" / "containers"
            cdir.mkdir(parents=True)
            (cdir / "incus-app.share").write_text("/u/demo/proj\n", encoding="utf-8")
            env = {"XDG_STATE_HOME": tmp, "HOME": "/u/demo"}
            self.assertIn(
                "/u/demo/proj/sub",
                defaults.container_pwd_cd("incus", "app", "/u/demo/proj/sub", env),
            )
            self.assertEqual(
                defaults.container_pwd_cd("incus", "app", "/u/demo/other", env), ""
            )
            self.assertEqual(
                defaults.container_pwd_cd("incus", "none", "/u/demo/proj", env), ""
            )

        res_skip = defaults.bhyve_ssh_env("/u/demo/a", True, False, False, {"HOME": "/u/demo"})
        self.assertEqual(res_skip["_bhyve_tty"], "")
        self.assertIn("cd ~", res_skip["_bhyve_cd_cmd"])

        res_wd = defaults.bhyve_ssh_env(
            "/other",
            False,
            True,
            False,
            {"HOME": "/u/demo", "BHYVE_LINUX_WORKDIR": "/u/demo/ws/"},
        )
        self.assertEqual(res_wd["_bhyve_target_dir"], "/u/demo/ws/")
        self.assertEqual(res_wd["_bhyve_tty"], "-t")

        res_raw = defaults.bhyve_ssh_env(
            "/u/demo", False, True, True, {"HOME": "/u/demo", "TERM": "linux"}
        )
        self.assertEqual(res_raw["_bhyve_tty_term"], "")
        self.assertIn("unset COLORTERM", res_raw["_bhyve_tty_env"])
        self.assertIn("LC_RAW_TTY=1", res_raw["_bhyve_ssh_opts"])

        res_linux = defaults.bhyve_ssh_env(
            "/u/demo", False, True, False, {"HOME": "/u/demo", "TERM": "linux"}
        )
        self.assertIn("COLORTERM", res_linux["_bhyve_tty_term"])
        self.assertNotIn("xterm-256color", res_linux["_bhyve_tty_term"])

        res_emacs = defaults.bhyve_ssh_env(
            "/u/demo",
            False,
            True,
            False,
            {"HOME": "/u/demo", "TERM": "dumb", "INSIDE_EMACS": "1"},
        )
        self.assertIn("xterm-256color", res_emacs["_bhyve_tty_term"])

    def test_discovery_and_jail_helpers(self) -> None:
        """Verify Setup/Vault/debootstrap discovery and jail IP helpers."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            setup = root / "setup"
            (setup / "common" / "vm").mkdir(parents=True)
            (setup / "common" / "cli").mkdir(parents=True)
            tool = setup / "common" / "vm" / "linux.sh"
            pyrt = setup / "common" / "cli" / "python-runtime.sh"
            tool.write_text("", encoding="utf-8")
            pyrt.write_text("", encoding="utf-8")

            vault = root / "vault"
            vault.mkdir()
            (vault / ".git").write_text("gitdir: ../mods/vault\n", encoding="utf-8")
            vkey = root / "vault.key"
            vkey.write_text("placeholder", encoding="utf-8")

            bin_dir = root / "bin"
            bin_dir.mkdir()
            fake_pwsh = bin_dir / ("pwsh.cmd" if os.name == "nt" else "pwsh")
            fake_pwsh.write_text("@echo off\r\n" if os.name == "nt" else "#!/bin/sh\n", encoding="utf-8")
            if os.name != "nt":
                fake_pwsh.chmod(0o755)

            env = {
                "HOME": str(root / "empty_home"),
                "SETUP_DIR": str(setup),
                "VAULT_DIR": str(vault),
                "VAULT_KEY_PATH": str(vkey),
                "PATH": str(bin_dir),
            }
            self.assertEqual(defaults.find_setup_vm_tool("linux.sh", "", env), str(tool))
            self.assertEqual(defaults.find_setup_python_runtime("", env), str(pyrt))
            self.assertEqual(defaults.find_vault_dir(env), str(vault))
            self.assertEqual(defaults.find_vault_key(env), str(vkey))
            self.assertEqual(defaults.find_pwsh("", env), "pwsh")

            db_dir = root / "debootstrap"
            db_dir.mkdir()
            sid = db_dir / "sid"
            sid.write_text("", encoding="utf-8")
            self.assertEqual(
                defaults.find_debootstrap_script("excalibur", (str(db_dir),)),
                str(sid),
            )
            self.assertEqual(defaults.find_debootstrap_script("x", (str(root / "no"),)), "")

            bastille = root / "bastille"
            (bastille / "j1").mkdir(parents=True)
            (bastille / "j1" / "jail.conf").write_text(
                "  ip4.addr = bastille0|192.168.10.10/24;\n", encoding="utf-8"
            )
            (bastille / "j2").mkdir(parents=True)
            (bastille / "j2" / "jail.conf").write_text(
                "  ip4.addr = 192.168.10.10;\n", encoding="utf-8"
            )
            ljails = root / "linux-jails"
            (ljails / "l1").mkdir(parents=True)
            (ljails / "l1" / ".lxc-ip").write_text("192.168.10.11\n", encoding="utf-8")
            self.assertEqual(defaults.read_jail_ip("j2", str(bastille)), "192.168.10.10")
            self.assertEqual(defaults.read_jail_ip("missing", str(bastille)), "")
            allocated = defaults.alloc_jail_ip(
                target_name="freebsd",
                jls_output="192.168.10.12\n",
                bastille_root=str(bastille),
                linux_jails_root=str(ljails),
                env={},
            )
            self.assertEqual(allocated, "192.168.10.13")
            self.assertEqual(
                defaults.alloc_jail_ip(
                    "freebsd", "", str(root / "nb"), str(root / "nl"), {}
                ),
                "192.168.10.10",
            )

        self.assertEqual(defaults.resolve_vm_dir("", "", {"VM_ROOT": "/srv/vm"}), "/srv/vm")
        self.assertEqual(defaults.resolve_vm_dir("zfs:zroot/vm", "/mnt/vm", {}), "/mnt/vm")
        self.assertEqual(defaults.resolve_vm_dir("zfs:zroot/vm", "none", {}), "/zroot/vm")
        self.assertEqual(defaults.resolve_vm_dir("/data/vm", "", {}), "/data/vm")
        self.assertEqual(defaults.resolve_vm_dir("", "", {}), "/zroot/vm")


class TestCpu(unittest.TestCase):
    """Tests for `_hyp.cpu` microarchitecture detection and overrides."""

    def test_v3_support_matrix(self) -> None:
        """Verify x86-64-v3 detection for arm64, empty, v2, and v3 overrides."""
        self.assertTrue(
            cpu.cpu_supports_x86_64_v3({"HYP_CPU_ARCH_OVERRIDE": "aarch64"})
        )
        self.assertTrue(
            cpu.cpu_supports_x86_64_v3(
                {"HYP_CPU_ARCH_OVERRIDE": "x86_64", "HYP_CPU_FLAGS_OVERRIDE": ""}
            )
        )
        self.assertFalse(
            cpu.cpu_supports_x86_64_v3(
                {
                    "HYP_CPU_ARCH_OVERRIDE": "x86_64",
                    "HYP_CPU_FLAGS_OVERRIDE": "sse4_2 popcnt cx16 avx",
                }
            )
        )
        self.assertTrue(
            cpu.cpu_supports_x86_64_v3(
                {
                    "HYP_CPU_ARCH_OVERRIDE": "amd64",
                    "HYP_CPU_FLAGS_OVERRIDE": "SSE3,LAHF_LM,CX16,POPCNT,SSE4.1,SSE4.2,SSSE3,AVX,AVX2,BMI1,bmi2\tfma lzcnt movbe f16c osxsave",
                }
            )
        )


class TestProfile(unittest.TestCase):
    """Tests for `_hyp.profile` presets, flag parsing, and shell emission."""

    def test_presets_setup_and_with(self) -> None:
        """Verify composable `apply_setup`, `apply_with`, `normalize_editors`, and errors."""
        self.assertTrue(profile.valid_setup_profile("dev-host"))
        self.assertFalse(profile.valid_setup_profile("invalid"))
        self.assertEqual(profile.normalize_editors("nvim,vim"), "neovim,vim")

        prof = profile.clear_layers(profile.ProvisionProfile())
        self.assertEqual((prof.shell, prof.setup_clone, prof.editors), (0, 0, ""))

        prof = profile.apply_setup(prof, "server")
        self.assertEqual((prof.setup_clone, prof.setup_run), (1, "server"))

        prof = profile.apply_with(prof, "shell,setup:icpc,editors:emacs,vault,share,")
        self.assertEqual(
            (prof.shell, prof.profile, prof.setup_run, prof.editors, prof.vault),
            (1, 0, "icpc", "emacs", 1),
        )
        prof = profile.apply_with(prof, "all")
        self.assertEqual((prof.setup_run, prof.editors, prof.vault), ("dev", "all", 1))
        prof = profile.apply_with(prof, "none")
        self.assertEqual((prof.shell, prof.editors, prof.vault), (0, "", 0))

        with self.assertRaises(ValueError):
            profile.normalize_editors("bogus")
        with self.assertRaises(ValueError):
            profile.apply_with(prof, "unknown")

    def test_parse_args_and_extractors(self) -> None:
        """Verify argument parsing, leading flag extraction, and destroy args."""
        prof, pos = profile.parse_args(
            [
                "box1",
                "--setup=dev",
                "--editors=neovim,vim",
                "--distro=alpine",
                "--vault",
                "--share-ro",
                "/",
                "p2",
                "p3",
                "ignored",
            ],
            {"HOME": "/u/demo"},
        )
        self.assertEqual(pos, ("box1", "p2", "p3"))
        self.assertEqual((prof.setup_run, prof.editors, prof.explicit, prof.distro, prof.vault), ("dev", "neovim,vim", 1, "alpine", 1))
        self.assertEqual((prof.share, prof.share_mode, prof.share_dir), (1, "ro", "/"))

        prof2, _ = profile.parse_args(["--setup", "--no-share"], {"HOME": "/u/demo"})
        self.assertEqual((prof2.setup_clone, prof2.setup_run, prof2.share), (1, "", 0))

        for bad in (["--editors=bad"], ["--distro"], ["--with"], ["--bogus"], ["--share", "/"]):
            with self.assertRaises(ValueError):
                profile.parse_args(bad, {"HOME": "/u/demo"})

        self.assertEqual(profile.extract_name_flag(["-n", "web", "ssh"]), ("web", 2))
        self.assertEqual(profile.extract_name_flag(["--name=web"]), ("web", 1))
        self.assertEqual(profile.extract_name_flag(["ssh"]), ("", 0))
        with self.assertRaises(ValueError):
            profile.extract_name_flag(["--name="])

        self.assertEqual(
            profile.extract_leading_flags(["--distro", "rocky", "-n", "rk", "create"]),
            ("rk", "rocky", 4),
        )
        with self.assertRaises(ValueError):
            profile.extract_leading_flags(["--distro="])

        self.assertEqual(profile.parse_destroy_args(["--force", "c1"], "def"), ("c1", 1, 1))
        self.assertEqual(profile.parse_destroy_args(["-f"], "def"), ("def", 1, 0))
        emitted = profile.profile_assignments(prof, include_all=True, positionals=pos)
        self.assertIn("_hyp_prov_setup_run=dev", emitted)
        self.assertIn("_hyp_prov_editors=neovim,vim", emitted)
        self.assertIn("_hyp_prov_agents=''", emitted)
        self.assertIn("_hyp_pos_1=box1", emitted)

    def test_agents_flags_and_assignments(self) -> None:
        """Verify `--agents`, `--agents=all`, `--no-agents`, `--with agents*`, and `_hyp_prov_agents`."""
        prof_default, _ = profile.parse_args(["--agents"], {"HOME": "/u/demo"})
        self.assertEqual((prof_default.agents, prof_default.explicit), ("antigravity", 1))
        self.assertIn(
            "_hyp_prov_agents=antigravity",
            profile.profile_assignments(prof_default),
        )

        prof_all, _ = profile.parse_args(["--agents=all"], {"HOME": "/u/demo"})
        self.assertEqual((prof_all.agents, prof_all.explicit), ("all", 1))
        self.assertIn("_hyp_prov_agents=all", profile.profile_assignments(prof_all))

        prof_two_arg, _ = profile.parse_args(["--agents", "all"], {"HOME": "/u/demo"})
        self.assertEqual(prof_two_arg.agents, "all")

        prof_empty_eq, _ = profile.parse_args(["--agents="], {"HOME": "/u/demo"})
        self.assertEqual(prof_empty_eq.agents, "antigravity")

        prof_none_agents, _ = profile.parse_args(
            ["--none", "--agents"], {"HOME": "/u/demo"}
        )
        self.assertEqual(
            (
                prof_none_agents.shell,
                prof_none_agents.profile,
                prof_none_agents.setup_clone,
                prof_none_agents.editors,
                prof_none_agents.vault,
                prof_none_agents.agents,
                prof_none_agents.explicit,
            ),
            (0, 0, 0, "", 0, "antigravity", 1),
        )
        emitted_none_agents = profile.profile_assignments(prof_none_agents)
        self.assertIn("_hyp_prov_shell=0", emitted_none_agents)
        self.assertIn("_hyp_prov_agents=antigravity", emitted_none_agents)

        prof_no, _ = profile.parse_args(
            ["--agents=all", "--no-agents"], {"HOME": "/u/demo"}
        )
        self.assertEqual((prof_no.agents, prof_no.explicit), ("", 1))
        self.assertIn("_hyp_prov_agents=''", profile.profile_assignments(prof_no))

        prof_with, _ = profile.parse_args(
            ["--with", "shell,editors:vim,agents:antigravity"], {"HOME": "/u/demo"}
        )
        self.assertEqual(
            (prof_with.shell, prof_with.profile, prof_with.editors, prof_with.agents),
            (1, 0, "vim", "antigravity"),
        )
        self.assertIn(
            "_hyp_prov_agents=antigravity",
            profile.profile_assignments(prof_with, include_all=True),
        )

        prof_with_default, _ = profile.parse_args(
            ["--with=agents"], {"HOME": "/u/demo"}
        )
        self.assertEqual(
            (prof_with_default.shell, prof_with_default.agents),
            (0, "all"),
        )

        prof_mut = profile.ProvisionProfile()
        profile.apply_with(prof_mut, "agents:")
        self.assertEqual(prof_mut.agents, "all")
        profile.apply_with(prof_mut, "all")
        self.assertEqual(prof_mut.agents, "")
        profile.apply_with(prof_mut, "agents:antigravity")
        self.assertEqual(prof_mut.agents, "antigravity")
        profile.apply_with(prof_mut, "none")
        self.assertEqual(prof_mut.agents, "")

        code, out, err = _run_cli(["profile", "parse", "--", "--none", "--agents"])
        self.assertEqual((code, err), (0, ""))
        self.assertIn("_hyp_prov_agents=antigravity", out)
        self.assertIn("_hyp_prov_shell=0", out)


class TestOps(unittest.TestCase):
    """Tests for `_hyp.ops` copy, snapshot, forward, resize, env, and prune."""

    def test_copy_snapshot_forward_resize_and_android(self) -> None:
        """Verify pure operation normalizers and validation error paths."""
        self.assertEqual(
            ops.resolve_copy_op("cp", "./a", ":/tmp/"),
            {"_mode": "push", "_src": "./a", "_dst": "/tmp/"},
        )
        self.assertEqual(
            ops.resolve_copy_op("cp", ":/tmp/a", "."),
            {"_mode": "pull", "_src": "/tmp/a", "_dst": "."},
        )
        ct = ops.resolve_copy_op("push", "./a", "/b", True, "bastille", "j1")
        self.assertEqual(ct["_root"], "/usr/local/bastille/jails/j1/root")
        self.assertEqual(
            ops.resolve_copy_op("pull", "/a", ".", True, "incus", "c1")["_root"], ""
        )
        self.assertEqual(
            ops.resolve_copy_op("push", "a", "b", True, "linuxulator", "l1")["_root"],
            "/compat/linux-jails/l1",
        )
        self.assertEqual(
            ops.resolve_copy_op("push", "a", "b", True, "zone", "z1")["_root"],
            "/zones/z1/root",
        )
        with self.assertRaises(ValueError):
            ops.resolve_copy_op("cp", "", "b")
        with self.assertRaises(ValueError):
            ops.resolve_copy_op("cp", "a", "b")
        with self.assertRaises(ValueError):
            ops.resolve_copy_op("push", "a", "b", True, "podman", "p1")

        fixed = datetime(2026, 12, 16, 1, 2, 3)
        self.assertEqual(ops.normalize_snapshot("create", "", fixed), ("create", "snap-20261216-010203"))
        self.assertEqual(ops.normalize_snapshot("before", "", fixed), ("create", "before"))
        self.assertEqual(ops.normalize_snapshot("list", ""), ("list", ""))
        with self.assertRaises(ValueError):
            ops.normalize_snapshot("restore", "")

        self.assertEqual(ops.parse_forward_spec("8080"), ("8080", "8080"))
        self.assertEqual(ops.parse_forward_spec("8080:80"), ("8080", "80"))
        with self.assertRaises(ValueError):
            ops.parse_forward_spec("")

        self.assertEqual(ops.parse_resize_args(["--ram", "4G", "--cpus", "2"]), ("4G", "2", ""))
        with self.assertRaises(ValueError):
            ops.parse_resize_args(["--ram"])
        with self.assertRaises(ValueError):
            ops.parse_resize_args(["--unknown", "1"])

        self.assertEqual(ops.normalize_android_action(""), ("status", ""))
        self.assertEqual(ops.normalize_android_action("--gui"), ("create", "--gui"))
        self.assertEqual(ops.normalize_android_action("--cli"), ("create", "--cli"))
        self.assertEqual(ops.normalize_android_action("rm"), ("destroy", ""))

    def test_update_env_file_and_prune_all(self) -> None:
        """Verify atomic env updates without `.bak` and selective `prune_all`."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            env_file = root / "vm.env"
            env_file.write_text('VM_RAM="2G"\nVM_CPUS="2"\nKEEP=1\n', encoding="utf-8")
            self.assertFalse(ops.update_env_file(str(root / "absent.env"), {"A": "1"}))
            self.assertTrue(ops.update_env_file(str(env_file), {"VM_RAM": "4G", "EMPTY": ""}))
            self.assertEqual(
                env_file.read_text(encoding="utf-8"),
                'VM_RAM="4G"\nVM_CPUS="2"\nKEEP=1\n',
            )
            self.assertEqual([p.name for p in root.iterdir()], ["vm.env"])

            cache_imgs = root / "cache" / "vm-images"
            (cache_imgs / "sub").mkdir(parents=True)
            (cache_imgs / "img.qcow2").write_text("x", encoding="utf-8")
            shell_vms = root / "state" / "shell" / "vms"
            (shell_vms / "nested").mkdir(parents=True)
            (shell_vms / "a.env").write_text("VM_IP=1.2.3.4\n", encoding="utf-8")
            (shell_vms / "nested" / "b.env").write_text("VM_IP=1.2.3.5\n", encoding="utf-8")
            (shell_vms / "notes.txt").write_text("keep", encoding="utf-8")
            setup_vms = root / "state" / "setup" / "vms"
            setup_vms.mkdir(parents=True)
            (setup_vms / "keep.env").write_text("keep", encoding="utf-8")

            removed_c, removed_s = ops.prune_all(
                {"XDG_CACHE_HOME": str(root / "cache"), "XDG_STATE_HOME": str(root / "state")}
            )
            self.assertEqual((removed_c, removed_s), (2, 2))
            self.assertFalse(cache_imgs.exists())
            self.assertTrue((shell_vms / "notes.txt").is_file())
            self.assertTrue((setup_vms / "keep.env").is_file())


class TestImages(unittest.TestCase):
    """Tests for `_hyp.images` version sorting and release resolution."""

    def test_version_key_and_resolvers(self) -> None:
        """Verify natural version keys, overrides, fallback mirrors, and errors."""
        ordered = sorted(["1.10", "1.2", "1.2.1", "1.09"], key=images.version_key)
        self.assertEqual(ordered, ["1.2", "1.2.1", "1.09", "1.10"])
        self.assertEqual(images.alpine_arch("arm64"), "aarch64")
        self.assertEqual(images.alpine_arch("x86_64"), "x86_64")

        client = _FakeHttpClient(
            bodies={
                "https://pkgmaster.devuan.org/merged/dists/stable/Release": "Origin: Devuan\nCodename: excalibur\n",
                images.DEBIAN_STABLE_RELEASE_URL: "Suite: stable\nVersion: 13.1\n",
                images.ROCKY_BASE_URL: '<a href="9/">9</a><a href="10/">10</a>',
                f"{images.ALPINE_RELEASES_BASE}/x86_64/": (
                    "alpine-minirootfs-3.9.0-x86_64.tar.gz "
                    "alpine-minirootfs-3.21.2-x86_64.tar.gz "
                    "alpine-minirootfs-3.21.10-x86_64.tar.gz"
                ),
            },
            reachable={"https://pkgmaster.devuan.org/merged/dists/excalibur/Release"},
        )
        self.assertEqual(images.resolve_devuan_suite(client, {}), "excalibur")
        self.assertEqual(
            images.resolve_devuan_suite(client, {"DEVUAN_SUITE": "daedalus"}),
            "daedalus",
        )
        self.assertEqual(
            images.resolve_devuan_mirror("excalibur", client),
            "https://pkgmaster.devuan.org/merged",
        )
        self.assertEqual(
            images.resolve_devuan_mirror("missing", client),
            images.DEVUAN_MIRRORS[0],
        )
        self.assertEqual(
            images.resolve_debian_stable_image(client, {}), "images:debian/13"
        )
        self.assertEqual(
            images.resolve_debian_stable_image(
                client, {"DEBIAN_CONTAINER_IMAGE": "images:debian/sid"}
            ),
            "images:debian/sid",
        )
        v3_env = {
            "HYP_CPU_ARCH_OVERRIDE": "x86_64",
            "HYP_CPU_FLAGS_OVERRIDE": "sse3 lahf_lm cx16 popcnt sse4_1 sse4_2 ssse3 avx avx2 bmi1 bmi2 f16c fma lzcnt movbe osxsave",
        }
        v2_env = {
            "HYP_CPU_ARCH_OVERRIDE": "x86_64",
            "HYP_CPU_FLAGS_OVERRIDE": "sse4_2",
        }
        self.assertEqual(
            images.resolve_rocky_stable_image(client, v3_env), "images:rockylinux/10"
        )
        with self.assertRaisesRegex(RuntimeError, "x86-64-v3"):
            images.resolve_rocky_stable_image(client, v2_env)
        self.assertEqual(
            images.resolve_rocky_stable_image(
                client, {**v2_env, "ROCKY_CONTAINER_IMAGE": "images:rockylinux/9"}
            ),
            "images:rockylinux/9",
        )
        base, tgz = images.resolve_alpine_minirootfs("x86_64", client)
        self.assertEqual(base, f"{images.ALPINE_RELEASES_BASE}/x86_64")
        self.assertEqual(tgz, "alpine-minirootfs-3.21.10-x86_64.tar.gz")

        empty = _FakeHttpClient()
        with self.assertRaises(RuntimeError):
            images.resolve_devuan_suite(empty, {})
        with self.assertRaises(RuntimeError):
            images.resolve_debian_stable_image(empty, {})
        with self.assertRaises(RuntimeError):
            images.resolve_rocky_stable_image(empty, {})
        with self.assertRaises(RuntimeError):
            images.resolve_alpine_minirootfs("x86_64", empty)


class TestListingAndHelp(unittest.TestCase):
    """Tests for `_hyp.listing` parsers, pickers, tables, and `_hyp.help_text`."""

    def test_parsers_and_predicates(self) -> None:
        """Verify backend output parsers across KVM, Bhyve, vmm, zone, and Incus."""
        self.assertEqual(listing.dedup_lines("a\n\nb\na\n"), ["a", "b"])
        virsh_raw = " Id   Name     State\n---\n 1    debian   running\n -    rocky    shut off\n 2    bare\n"
        self.assertEqual(
            listing.parse_virsh_list(virsh_raw),
            [("debian", "running"), ("rocky", "shut off"), ("bare", "")],
        )
        self.assertEqual(
            listing.parse_virsh_domifaddr("vnet0 52:54:00 ipv4 192.168.122.9/24\n"),
            "192.168.122.9",
        )
        vm_raw = (
            "NAME DATASTORE LOADER CPU MEMORY VNC AUTO STATE\n"
            "debian default uefi 2 4G - Yes Running (1234)\n"
            "freebsd default bhyveload 1 2G - No Stopped\n"
        )
        self.assertTrue(listing.vm_list_contains(vm_raw, "debian"))
        self.assertFalse(listing.vm_list_contains(vm_raw, "other"))
        self.assertTrue(listing.vm_list_state_matches(vm_raw, "debian", ("running",)))
        self.assertFalse(listing.vm_list_state_matches(vm_raw, "freebsd", ("running",)))
        self.assertEqual(listing.parse_vm_info_vnc("  vnc: 127.0.0.1:5900\n"), "127.0.0.1:5900")
        self.assertEqual(listing.zroot_dataset("zfs:zroot/vms"), "zroot/vms")
        self.assertEqual(listing.zroot_dataset(""), "zroot/vm")

        self.assertEqual(
            listing.parse_vmctl_status("ID PID VCPUS MAXMEM CURMEM TTY OWNER STATE NAME\n1 9 2 1G 512M - root running ob1\n"),
            [("ob1", "running", "2", "1G")],
        )
        self.assertEqual(listing.parse_vm_conf('vm "ob1" {\n}\nvm "ob2" {}\n'), ["ob1", "ob2"])
        self.assertEqual(listing.parse_lume_ls("NAME OS\nmx1 macos\n"), ["mx1"])
        self.assertEqual(listing.parse_tart_list("SRC NAME\nlocal mx2\n"), ["mx2"])
        self.assertTrue(listing.zadm_vm_exists("NAME STATUS BRAND\nix1 running bhyve\n", "ix1"))
        zadm_raw = "0:global:running:/::ipkg:shared\n1:ix1:running:/z/1::bhyve:excl\n2:lx1:installed:/z/2::lx:excl\n"
        self.assertTrue(listing.zoneadm_vm_exists(zadm_raw, "ix1"))
        self.assertEqual(listing.parse_zone_state("2:lx1:installed:/z/2::lx:excl\n"), "installed")
        self.assertEqual(listing.parse_hyperv_list("win1|Running\r\nwin2|Off\r\n"), [("win1", "Running"), ("win2", "Off")])

        bastille_raw = "JID IP HOSTNAME STATE IP2 REL PATH\n1 - j1 Up 192.168.10.10 15.1 /usr/local/bastille/jails/j1/root\n"
        self.assertEqual(listing.parse_bastille_names(bastille_raw), ["j1"])
        self.assertTrue(listing.bastille_exists(bastille_raw, "j1"))
        self.assertFalse(listing.bastille_exists(bastille_raw, "j2"))
        self.assertEqual(listing.parse_incus_names("deb1\nrocky1\n", "rocky"), ["rocky1"])
        self.assertEqual(
            listing.parse_incus_csv("deb1,RUNNING,10.0.0.5 (eth0)\n"),
            [("deb1", "RUNNING", "10.0.0.5")],
        )
        self.assertEqual(listing.parse_incus_ip("10.0.0.5 (eth0)\n"), "10.0.0.5")

    def test_dirs_pickers_formatting_and_help(self) -> None:
        """Verify filesystem listing, pickers, tables, mounts, and help topics."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "vm" / "a").mkdir(parents=True)
            (root / "vm" / "a" / "a.conf").write_text("", encoding="utf-8")
            (root / "vm" / ".hidden").mkdir(parents=True)
            self.assertEqual(listing.list_vm_dirs(str(root / "vm")), ["a"])

            (root / "q" / "nb1").mkdir(parents=True)
            (root / "q" / "nb1" / "disk0.qcow2").write_text("", encoding="utf-8")
            self.assertEqual(listing.list_qemu_dirs(str(root / "q")), ["nb1"])

            (root / "lj" / "alp" / "etc").mkdir(parents=True)
            (root / "lj" / "alp" / "etc" / "os-release").write_text('ID="alpine"\n', encoding="utf-8")
            (root / "lj" / "devbox").mkdir(parents=True)
            self.assertEqual(listing.read_linux_jail_distro(str(root / "lj" / "alp")), "alpine-openrc")
            self.assertEqual(listing.read_linux_jail_distro(str(root / "lj" / "devbox")), "devuan-openrc")
            self.assertEqual(listing.list_linux_jails(str(root / "lj"), "alpine"), ["alp"])

            (root / "st").mkdir()
            (root / "st" / "android-pixel.env").write_text("", encoding="utf-8")
            (root / "st" / "android-.env").write_text("", encoding="utf-8")
            self.assertEqual(listing.list_android_envs(str(root / "st")), ["pixel"])

        with tempfile.TemporaryDirectory() as stmp:
            senv = {"XDG_STATE_HOME": stmp}
            vms_dir = Path(stmp) / "shell" / "vms"
            vms_dir.mkdir(parents=True)
            (vms_dir / "prod.env").write_text(
                "VM_NAME=prod\nVM_GUEST_ID=lx\nVM_USER=gabriel\nVM_DISTRO=rocky\n",
                encoding="utf-8",
            )
            (vms_dir / "debian-old.env").write_text(
                "VM_NAME=debian-old\nVM_GUEST_ID=lx\nVM_USER=debian\nVM_DISTRO=rocky\n",
                encoding="utf-8",
            )
            self.assertTrue(listing.match_vm_candidate("lx", "prod", "rocky", senv))
            self.assertFalse(listing.match_vm_candidate("lx", "prod", "debian", senv))
            self.assertTrue(listing.match_vm_candidate("lx", "debian-old", "rocky", senv))
            self.assertFalse(listing.match_vm_candidate("lx", "debian-old", "debian", senv))
            defaults.container_state_save("incus", "app", "gabriel", "alpine", "0", senv)
            defaults.container_state_save("incus", "deb-custom", "gabriel", "alpine", "0", senv)
            self.assertEqual(
                listing.parse_incus_names("app\ndeb-custom\nrocky1\n", "alpine", senv),
                ["app", "deb-custom"],
            )
            self.assertEqual(
                listing.parse_incus_names("deb-custom\n", "debian", senv),
                [],
            )
            defaults.container_state_save("lxzone", "app", "gabriel", "alpine", "0", senv)
            with mock.patch.dict(os.environ, senv, clear=False):
                zcode, zout, zerr = _run_cli(
                    ["listing", "zoneadm-ct-names", "--", "lxzone", "alpine"],
                    stdin_text="1:app:running:/z/1::lx:excl\n2:deb1:running:/z/2::lx:excl\n",
                )
            self.assertEqual((zcode, zout, zerr), (0, "app\n", ""))
            lj = Path(stmp) / "lj"
            (lj / "custom-alp").mkdir(parents=True)
            defaults.container_state_save("linuxulator", "custom-alp", "gabriel", "alpine", "0", senv)
            self.assertEqual(listing.list_linux_jails(str(lj), "alpine", senv), ["custom-alp"])
        self.assertEqual(
            listing.filter_vm_candidates("debian\nrocky\nfreebsd\ndebian\n", "lx", "rocky", {}),
            ["rocky"],
        )
        prep = listing.pick_prepare("a\nb\na\n", "fallback")
        self.assertEqual((prep["_n"], prep["_item"], prep["_opts"]), (2, "fallback", "1:a 2:b"))
        self.assertEqual(listing.pick_prepare("only\n", "fallback")["_item"], "only")
        self.assertEqual(listing.pick_resolve("a\nb", "2"), "b")
        self.assertEqual(listing.pick_resolve("a\nb", "a"), "a")
        self.assertEqual(listing.pick_resolve("a\nb", "9"), "")

        mounts = "linprocfs on /compat/linux-jails/d/proc (linprocfs)\nnullfs on /compat/linux-jails/d/dev/shm (nullfs)\n"
        self.assertEqual(
            listing.openrc_mount_targets(mounts, "/compat/linux-jails/d"),
            ["/compat/linux-jails/d/proc", "/compat/linux-jails/d/dev/shm"],
        )

        self.assertIn("NAME", listing.table_header())
        vm_rows = listing.filter_and_format_vms(
            [("debian", "bhyve", "Running", "", "2vCPU/4G"), ("freebsd", "bhyve", "Stopped", "", "1vCPU/2G")],
            guest_filter="lx",
            host_os="freebsd",
            resolve_ip=True,
            env={},
        )
        self.assertEqual(len(vm_rows), 1)
        self.assertIn("192.168.8.2", vm_rows[0])
        ct_rows = listing.filter_and_format_containers(
            [("j1", "fbc", "bastille", "Up", "192.168.10.10", "15.1"), ("c1", "lxc", "incus", "RUNNING", "", "container")],
            kind_filter="lxc",
        )
        self.assertEqual(len(ct_rows), 1)
        self.assertIn("-", ct_rows[0])

        self.assertIn("--distro", help_text.render_help("vm", "lx", "linux", "Linux"))
        self.assertIn("--fs", help_text.render_help("vm", "fb", "freebsd", "FreeBSD"))
        for topic in ("ad", "mx", "vms", "virt", "fbc", "lxc", "ixc", "container"):
            self.assertTrue(help_text.render_help(topic).strip())
        with self.assertRaises(ValueError):
            help_text.render_help("vm", "lx", "", "Linux")
        with self.assertRaises(ValueError):
            help_text.render_help("nope")


class TestCli(unittest.TestCase):
    """End-to-end dispatcher tests for `_hyp.cli.main`."""

    def test_cli_dispatch_and_error_handling(self) -> None:
        """Verify `--` stripping, stdin handling, predicates, and stderr errors."""
        code, out, err = _run_cli(["defaults", "shell-quote", "--", "--flag", "a b"])
        self.assertEqual((code, out, err), (0, "--flag 'a b'", ""))

        code, out, err = _run_cli(
            ["cpu", "supports-v3"],
            env={"HYP_CPU_ARCH_OVERRIDE": "x86_64", "HYP_CPU_FLAGS_OVERRIDE": "sse4_2"},
        )
        self.assertEqual((code, out, err), (1, "", ""))

        code, out, err = _run_cli(["help", "--", "lxc"])
        self.assertEqual(code, 0)
        self.assertIn("lxc", out)
        self.assertEqual(err, "")

        code, out, err = _run_cli(
            ["listing", "zoneadm-ct-names", "--", "lxzone", "alp"],
            stdin_text="0:global:running:/::ipkg:shared\n1:alp1:running:/z/1::lx:excl\n2:z1:running:/z/2::lipkg:excl\n",
        )
        self.assertEqual((code, out, err), (0, "alp1\n", ""))

        code, out, err = _run_cli([])
        self.assertEqual((code, out), (1, ""))
        self.assertIn("Uso:", err)

        code, out, err = _run_cli(["bogus", "action"])
        self.assertEqual((code, out), (1, ""))
        self.assertIn("Grupo desconhecido", err)

        code, out, err = _run_cli(["defaults"])
        self.assertEqual((code, out), (1, ""))
        self.assertIn("exige uma ação", err)

        self.assertFalse(stat.S_ISDIR(Path(cli.__file__).stat().st_mode))

    def test_cli_utf8_stdio_and_subprocess(self) -> None:
        """Verify `_hyp.cli` reconfigures ASCII streams and emits valid UTF-8."""
        import io
        import subprocess
        import sys
        from unittest import mock

        raw_out = io.BytesIO()
        raw_err = io.BytesIO()
        ascii_out = io.TextIOWrapper(raw_out, encoding="ascii")
        ascii_err = io.TextIOWrapper(raw_err, encoding="ascii")
        with mock.patch.object(sys, "stdout", ascii_out), mock.patch.object(sys, "stderr", ascii_err):
            code = cli.main(["help", "--", "vm", "ob", "openbsd", "OpenBSD"])
            ascii_out.flush()
            ascii_err.flush()
        self.assertEqual(code, 0)
        decoded = raw_out.getvalue().decode("utf-8")
        self.assertIn("Orquestrador multiplataforma", decoded)
        self.assertEqual(raw_err.getvalue(), b"")

        env = dict(
            os.environ,
            PYTHONPATH=str(Path(cli.__file__).resolve().parent.parent),
            PYTHONDONTWRITEBYTECODE="1",
            PYTHONUTF8="1",
            PYTHONIOENCODING="utf-8",
        )
        proc = subprocess.run(
            [sys.executable, "-B", "-m", "_hyp.cli", "help", "--", "vm", "ob", "openbsd", "OpenBSD"],
            capture_output=True,
            env=env,
            check=False,
        )
        self.assertEqual(proc.returncode, 0)
        sub_out = proc.stdout.decode("utf-8")
        self.assertIn("Orquestrador multiplataforma", sub_out)
        self.assertEqual(proc.stderr, b"")


class TestOnda2E(unittest.TestCase):
    """Tests for container user defaults, state files, and entry user flags."""

    def test_container_user_defaults_and_state(self) -> None:
        """Verify container user resolution, env overrides, and `.env` CRUD."""
        for distro in ("freebsd", "devuan", "alpine", "debian", "rocky", "arch", "artix", "omnios"):
            self.assertEqual(defaults.default_container_user(distro, {}), distro)
        self.assertEqual(
            defaults.default_container_user("freebsd", {"FREEBSD_JAIL_USER": "bsddev"}),
            "bsddev",
        )
        self.assertEqual(
            defaults.default_container_user("devuan", {"LINUX_CONTAINER_USER": "lin"}),
            "lin",
        )
        self.assertEqual(
            defaults.default_container_user(
                "alpine",
                {"ALPINE_CONTAINER_USER": "alp", "LINUX_CONTAINER_USER": "lin"},
            ),
            "alp",
        )
        self.assertEqual(
            defaults.default_container_user("omnios", {"OMNIOS_CONTAINER_USER": "zadm"}),
            "zadm",
        )
        with tempfile.TemporaryDirectory() as tmp:
            env = {"XDG_STATE_HOME": tmp, "ALPINE_CONTAINER_NAME": "mini"}
            self.assertEqual(defaults.resolve_container_distro("bastille", "j1", "", env), "freebsd")
            self.assertEqual(defaults.resolve_container_distro("zone", "z1", "", env), "omnios")
            self.assertEqual(defaults.resolve_container_distro("linuxulator", "mini", "", env), "alpine")
            self.assertEqual(defaults.resolve_container_distro("lxzone", "box", "", env), "devuan")
            self.assertEqual(defaults.resolve_container_distro("lxzone", "artix", "", env), "artix")
            self.assertEqual(defaults.resolve_container_distro("incus", "arch", "", env), "arch")
            self.assertEqual(defaults.resolve_container_distro("incus", "artix", "", env), "artix")
            self.assertEqual(defaults.resolve_container_distro("incus", "rocky-lab", "", env), "rocky")
            self.assertEqual(defaults.resolve_container_user("incus", "rocky-lab", "", env), "rocky")

            sf = defaults.container_state_save("incus", "web", "alice", "debian", "server", env)
            if os.name != "nt":
                self.assertEqual(stat.S_IMODE(sf.stat().st_mode), 0o644)
            self.assertEqual(defaults.container_state_read("incus", "web", "CT_USER", env), "alice")
            self.assertEqual(defaults.container_state_read("incus", "web", "CT_DISTRO", env), "debian")
            self.assertEqual(defaults.container_state_read("incus", "web", "CT_SERVER", env), "1")
            self.assertEqual(defaults.resolve_container_user("incus", "web", "rocky", env), "alice")

            defaults.container_state_delete("incus", "web", env)
            self.assertEqual(defaults.container_state_read("incus", "web", "CT_USER", env), "")

            code, out, err = _run_cli(
                ["defaults", "container-state-save", "--", "bastille", "j9", "bob", "freebsd", "0"],
                env=env,
            )
            self.assertEqual((code, out, err), (0, "", ""))
            code, out, _ = _run_cli(
                ["defaults", "resolve-container-user", "--", "bastille", "j9", "freebsd"],
                env=env,
            )
            self.assertEqual((code, out.strip()), (0, "bob"))
            code, _, _ = _run_cli(
                ["defaults", "container-state-delete", "--", "bastille", "j9"],
                env=env,
            )
            self.assertEqual(code, 0)
            self.assertFalse((Path(tmp) / "shell" / "containers" / "bastille-j9.env").exists())

    def test_entry_flags_and_profile_user(self) -> None:
        """Verify `--root`, `-u`, and `--user` across `profile` and CLI."""
        self.assertEqual(
            profile.extract_entry_flags(["-n", "c1", "--root", "shell"], allow_distro=False),
            ("c1", "", "root", 3),
        )
        self.assertEqual(
            profile.extract_entry_flags(["-u", "alice", "--distro", "alpine", "exec"], allow_distro=True),
            ("", "alpine", "alice", 4),
        )
        self.assertEqual(
            profile.extract_entry_flags(["--user=bob", "id"], allow_distro=False),
            ("", "", "bob", 1),
        )
        for bad in (["-u"], ["--user"], ["--user="]):
            with self.assertRaises(ValueError):
                profile.extract_entry_flags(bad, allow_distro=False)
            with self.assertRaises(ValueError):
                profile.parse_args(bad, {"HOME": "/u/demo"})

        prof, _ = profile.parse_args(["--root", "--none"], {"HOME": "/u/demo"})
        self.assertEqual(prof.user, "root")
        self.assertIn("_hyp_prov_user=root", profile.profile_assignments(prof, include_all=True))

        prof_u, _ = profile.parse_args(["--user=dev"], {"HOME": "/u/demo"})
        self.assertEqual(prof_u.user, "dev")

        code, out, _ = _run_cli(["profile", "extract-name-flag", "--", "--root", "ssh"])
        self.assertEqual(code, 0)
        self.assertIn("_hyp_custom_user=root", out)
        code, out, _ = _run_cli(["profile", "extract-leading-flags", "--", "-u", "ops", "--distro=alpine", "create"])
        self.assertEqual(code, 0)
        self.assertIn("_hyp_custom_user=ops", out)
        self.assertIn("_hyp_custom_distro=alpine", out)

    def test_windows_qemu_and_ssh_helpers_contracts(self) -> None:
        """Verify Windows QEMU `.exe` and OpenSSH helpers in `virtualization/`."""
        virt_dir = Path(_HYP_PARENT)
        common_src = (virt_dir / "common.sh").read_text(encoding="utf-8")
        ops_src = (virt_dir / "ops.sh").read_text(encoding="utf-8")
        self.assertIn("_hyp_qemu_img_bin()", common_src)
        self.assertIn("_hyp_scp_bin()", common_src)
        self.assertIn("_hyp_ssh_key_path()", common_src)
        self.assertIn("$(_hyp_qemu_img_bin)", ops_src)
        self.assertIn("$(_hyp_scp_bin)", ops_src)


if __name__ == "__main__":
    unittest.main()
