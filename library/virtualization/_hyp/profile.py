# ----------------------------------------------------------------
# Module: Provisioning Profile & CLI Flag Parsing
# ----------------------------------------------------------------
"""Modular provisioning profile state, flag extraction, and shell emission."""

from __future__ import annotations

import shlex
from dataclasses import dataclass
from typing import TYPE_CHECKING

import _compat

from . import defaults

if TYPE_CHECKING:
    from collections.abc import Mapping

CONTAINER_RECIPES_ORDERED = (
    "base",
    "server",
    "dev",
    "icpc",
    "contest",
    "ai",
    "security",
    "workspace",
)

VALID_SETUP_PROFILES = (
    "base",
    "shells",
    "server",
    "desktop",
    "dev",
    "dev-host",
    "icpc",
    "contest",
    "ai",
    "security",
    "workspace",
    "virtualization",
    "host",
)

_RECIPE_ALIASES: Mapping[str, str] = _compat.frozen_mapping({
    "dev-host": "dev",
})

VALID_EDITORS = ("emacs", "helix", "neovim", "vim")

_EDITOR_ALIASES: Mapping[str, str] = _compat.frozen_mapping({
    "0": "all",
    "1": "emacs",
    "2": "helix",
    "3": "neovim",
    "4": "vim",
    "nvim": "neovim",
    "hx": "helix",
})


def normalize_setup_profiles(spec: str) -> str:
    """Validate and normalize a container Setup recipe spec (number, name, or CSV)."""
    raw = spec.strip().lower()
    if not raw or raw in ("0", "none", "nenhuma", "no", "nao", "não"):
        return ""
    num_map = {str(i + 1): name for i, name in enumerate(CONTAINER_RECIPES_ORDERED)}
    picked: list[str] = []
    for tok in raw.split(","):
        t = tok.strip()
        if not t or t in ("0", "none", "nenhuma"):
            continue
        item = num_map.get(t, _RECIPE_ALIASES.get(t, t))
        if item not in VALID_SETUP_PROFILES:
            raise ValueError(
                f"Perfil de setup inválido: '{tok}' "
                "(use base, server, dev, icpc, contest, ai, security, workspace ou shells)."
            )
        if item not in picked:
            picked.append(item)
    return ",".join(picked)


def normalize_editors(spec: str) -> str:
    """Validate and normalize an editors specification ('all', number, name, or CSV)."""
    raw = spec.strip().lower()
    if not raw or raw in ("none", "nenhum", "no", "nao", "não"):
        return ""
    if raw in ("0", "all"):
        return "all"
    picked: list[str] = []
    for tok in raw.split(","):
        item = _EDITOR_ALIASES.get(tok.strip(), tok.strip())
        if not item:
            continue
        if item == "all":
            return "all"
        if item not in VALID_EDITORS:
            raise ValueError(
                f"Editor inválido: '{tok}' "
                "(use 0/all, 1/emacs, 2/helix, 3/neovim ou 4/vim)."
            )
        if item not in picked:
            picked.append(item)
    return ",".join(picked)


@dataclass
class ProvisionProfile:
    """Mutable container representing parsed `_hyp_prov_*` flags and layers."""

    explicit: int = 0
    shell: int = 1
    profile: int = 1
    setup_clone: int = 1
    setup_run: str = ""
    editors: str = ""
    agents: str = ""
    vault: int = 0
    distro: str = ""
    share: int = 0
    share_mode: str = "rw"
    share_dir: str = ""
    user: str = ""
    dry_run: int = 0


def valid_setup_profile(name: str) -> bool:
    """Return True when NAME is a supported `Setup` profile or CSV."""
    try:
        normalize_setup_profiles(name)
        return True
    except ValueError:
        return False


def _require_setup_profile(name: str) -> str:
    """Validate and normalize NAME against `VALID_SETUP_PROFILES` or raise `ValueError`."""
    return normalize_setup_profiles(name)


def clear_layers(target: ProvisionProfile) -> ProvisionProfile:
    """Disable all provisioning layers on TARGET."""
    target.shell = 0
    target.profile = 0
    target.setup_clone = 0
    target.setup_run = ""
    target.editors = ""
    target.agents = ""
    target.vault = 0
    return target


def apply_setup(target: ProvisionProfile, setup_name: str) -> ProvisionProfile:
    """Enable Setup clone and optional recipe execution on TARGET."""
    if not setup_name or setup_name in ("none", "nenhuma"):
        target.setup_clone = 1
        target.setup_run = ""
        return target
    validated = _require_setup_profile(setup_name)
    target.setup_clone = 1
    target.setup_run = validated
    return target


def apply_with(target: ProvisionProfile, spec: str) -> ProvisionProfile:
    """Replace TARGET layers with the comma-separated list in SPEC."""
    clear_layers(target)
    for token in spec.split(","):
        if not token:
            continue
        if token in ("none", "vanilla"):
            clear_layers(target)
        elif token == "shell":
            target.shell = 1
        elif token == "profile":
            target.profile = 1
        elif token == "setup":
            target.setup_clone = 1
        elif token.startswith("setup:"):
            setup_name = _require_setup_profile(token[6:])
            target.setup_clone = 1
            target.setup_run = setup_name
        elif token == "editors":
            target.editors = "all"
        elif token.startswith("editors:"):
            target.editors = normalize_editors(token[8:])
        elif token == "agents":
            target.agents = "all"
        elif token.startswith("agents:"):
            target.agents = token[7:] or "all"
        elif token == "vault":
            target.vault = 1
        elif token in ("nfs", "share"):
            continue
        elif token == "all":
            target.shell = 1
            target.profile = 1
            target.setup_clone = 1
            target.setup_run = "dev"
            target.editors = "all"
            target.vault = 1
        else:
            raise ValueError(f"Camada inválida em --with: '{token}'")
    return target


def parse_args(
    args: list[str], env: Mapping[str, str] | None = None
) -> tuple[ProvisionProfile, tuple[str, str, str]]:
    """Parse container `create`/`bootstrap` flags and up to 3 positionals.

    Args:
        args: Raw argument vector after the subcommand.
        env: Optional environment mapping overriding `os.environ`.

    Returns:
        Tuple `(profile, (pos_1, pos_2, pos_3))`.

    Raises:
        ValueError: On unknown options, missing required flag values, invalid
            presets/layers, or forbidden writable root share mounts.
    """
    prof = ProvisionProfile()
    positionals: list[str] = ["", "", ""]
    pos_index = 0
    idx = 0
    total = len(args)

    def _next_is_value(position: int) -> bool:
        """Return True when ARGS contains a non-flag token after POSITION.

        Args:
            position: Index of the flag token currently being processed.

        Returns:
            True if `position + 1` exists and does not start with `"-"`.
        """
        return position + 1 < total and not args[position + 1].startswith("-")

    while idx < total:
        arg = args[idx]
        if arg in ("--none", "--vanilla"):
            clear_layers(prof)
            prof.explicit = 1
            idx += 1
        elif arg == "--shell":
            prof.shell = 1
            prof.explicit = 1
            idx += 1
        elif arg == "--no-shell":
            prof.shell = 0
            prof.explicit = 1
            idx += 1
        elif arg == "--profile":
            prof.profile = 1
            prof.explicit = 1
            idx += 1
        elif arg == "--no-profile":
            prof.profile = 0
            prof.explicit = 1
            idx += 1
        elif arg == "--distro":
            if idx + 1 >= total:
                raise ValueError("Faltou valor para --distro")
            prof.distro = args[idx + 1]
            idx += 2
        elif arg.startswith("--distro="):
            prof.distro = arg.split("=", 1)[1]
            idx += 1
        elif arg == "--setup":
            if _next_is_value(idx):
                apply_setup(prof, args[idx + 1])
                idx += 2
            else:
                apply_setup(prof, "")
                idx += 1
            prof.explicit = 1
        elif arg.startswith("--setup="):
            apply_setup(prof, arg.split("=", 1)[1])
            prof.explicit = 1
            idx += 1
        elif arg == "--no-setup":
            prof.setup_clone = 0
            prof.setup_run = ""
            prof.explicit = 1
            idx += 1
        elif arg == "--editors":
            if _next_is_value(idx):
                prof.editors = normalize_editors(args[idx + 1])
                idx += 2
            else:
                prof.editors = "all"
                idx += 1
            prof.explicit = 1
        elif arg.startswith("--editors="):
            prof.editors = normalize_editors(arg.split("=", 1)[1])
            prof.explicit = 1
            idx += 1
        elif arg == "--no-editors":
            prof.editors = ""
            prof.explicit = 1
            idx += 1
        elif arg == "--agents":
            if _next_is_value(idx):
                prof.agents = args[idx + 1]
                idx += 2
            else:
                prof.agents = "antigravity"
                idx += 1
            prof.explicit = 1
        elif arg.startswith("--agents="):
            prof.agents = arg.split("=", 1)[1] or "antigravity"
            prof.explicit = 1
            idx += 1
        elif arg == "--no-agents":
            prof.agents = ""
            prof.explicit = 1
            idx += 1
        elif arg == "--with":
            if idx + 1 >= total:
                raise ValueError("Faltou lista de camadas para --with")
            apply_with(prof, args[idx + 1])
            prof.explicit = 1
            idx += 2
        elif arg.startswith("--with="):
            apply_with(prof, arg.split("=", 1)[1])
            prof.explicit = 1
            idx += 1
        elif arg == "--vault":
            prof.vault = 1
            idx += 1
        elif arg == "--no-vault":
            prof.vault = 0
            idx += 1
        elif arg in ("--nfs", "--share", "--share-ro"):
            mode = "ro" if arg == "--share-ro" else "rw"
            prof.share = 1
            prof.share_mode = mode
            if _next_is_value(idx):
                prof.share_dir = defaults.validate_share_dir(
                    args[idx + 1], mode, env
                )
                idx += 2
            else:
                prof.share_dir = defaults.validate_share_dir("", mode, env)
                idx += 1
        elif arg in ("--no-nfs", "--no-share"):
            prof.share = 0
            prof.share_dir = ""
            idx += 1
        elif arg == "--dry-run":
            prof.dry_run = 1
            idx += 1
        elif arg == "--root":
            prof.user = "root"
            idx += 1
        elif arg in ("-u", "--user"):
            if idx + 1 >= total:
                raise ValueError(f"Faltou valor para {arg}")
            prof.user = args[idx + 1]
            idx += 2
        elif arg.startswith("--user="):
            value = arg.split("=", 1)[1]
            if not value:
                raise ValueError("Faltou valor para --user=")
            prof.user = value
            idx += 1
        elif arg.startswith("-"):
            raise ValueError(f"Opção desconhecida: {arg}")
        else:
            if pos_index < 3:
                positionals[pos_index] = arg
            pos_index += 1
            idx += 1

    return prof, (positionals[0], positionals[1], positionals[2])


def extract_name_flag(args: list[str]) -> tuple[str, int]:
    """Extract an optional leading `-n`/`--name` flag from ARGS.

    Args:
        args: Raw argument vector.

    Returns:
        Tuple `(custom_name, shift_count)`.

    Raises:
        ValueError: When `-n`, `--name`, or `--name=` lacks an instance name.
    """
    if not args:
        return "", 0
    first = args[0]
    if first in ("-n", "--name"):
        if len(args) < 2:
            raise ValueError(f"Flag '{first}' exige o nome da instância.")
        return args[1], 2
    if first.startswith("--name="):
        value = first[7:]
        if not value:
            raise ValueError("Flag '--name=' exige o nome da instância.")
        return value, 1
    return "", 0


def extract_leading_flags(args: list[str]) -> tuple[str, str, int]:
    """Extract leading `-n`/`--name` and `--distro` flags from ARGS.

    Stops at the first unrecognized argument so subcommands and trailing flags
    remain untouched.

    Args:
        args: Raw argument vector.

    Returns:
        Tuple `(custom_name, custom_distro, shift_count)`.

    Raises:
        ValueError: When a matched flag is missing its required value.
    """
    custom_name = ""
    custom_distro = ""
    idx = 0
    total = len(args)
    while idx < total:
        arg = args[idx]
        if arg in ("-n", "--name"):
            if idx + 1 >= total:
                raise ValueError(f"Flag '{arg}' exige o nome da instância.")
            custom_name = args[idx + 1]
            idx += 2
        elif arg.startswith("--name="):
            value = arg[7:]
            if not value:
                raise ValueError("Flag '--name=' exige o nome da instância.")
            custom_name = value
            idx += 1
        elif arg == "--distro":
            if idx + 1 >= total:
                raise ValueError("Flag '--distro' exige o nome da distribuição.")
            custom_distro = args[idx + 1]
            idx += 2
        elif arg.startswith("--distro="):
            value = arg[9:]
            if not value:
                raise ValueError("Flag '--distro=' exige o nome da distribuição.")
            custom_distro = value
            idx += 1
        else:
            break
    return custom_name, custom_distro, idx


def extract_entry_flags(
    args: list[str], allow_distro: bool = False
) -> tuple[str, str, str, int]:
    """Extract leading instance name, optional distro, and user flags.

    Stops at the first unrecognized argument so subcommands and trailing flags
    remain untouched.

    Args:
        args: Raw argument vector.
        allow_distro: When True, also recognize `--distro` and `--distro=`.

    Returns:
        Tuple `(custom_name, custom_distro, custom_user, shift_count)`.

    Raises:
        ValueError: When a matched flag lacks its required value.
    """
    custom_name = ""
    custom_distro = ""
    custom_user = ""
    idx = 0
    total = len(args)
    while idx < total:
        arg = args[idx]
        if arg in ("-n", "--name"):
            if idx + 1 >= total:
                raise ValueError(f"Flag '{arg}' exige o nome da instância.")
            custom_name = args[idx + 1]
            idx += 2
        elif arg.startswith("--name="):
            value = arg[7:]
            if not value:
                raise ValueError("Flag '--name=' exige o nome da instância.")
            custom_name = value
            idx += 1
        elif allow_distro and arg == "--distro":
            if idx + 1 >= total:
                raise ValueError("Flag '--distro' exige o nome da distribuição.")
            custom_distro = args[idx + 1]
            idx += 2
        elif allow_distro and arg.startswith("--distro="):
            value = arg[9:]
            if not value:
                raise ValueError("Flag '--distro=' exige o nome da distribuição.")
            custom_distro = value
            idx += 1
        elif arg == "--root":
            custom_user = "root"
            idx += 1
        elif arg in ("-u", "--user"):
            if idx + 1 >= total:
                raise ValueError(f"Flag '{arg}' exige o nome do usuário.")
            custom_user = args[idx + 1]
            idx += 2
        elif arg.startswith("--user="):
            value = arg[7:]
            if not value:
                raise ValueError("Flag '--user=' exige o nome do usuário.")
            custom_user = value
            idx += 1
        else:
            break
    return custom_name, custom_distro, custom_user, idx


def parse_destroy_args(
    args: list[str], default_target: str
) -> tuple[str, int, int]:
    """Parse container `destroy` arguments for `--force` and positional target.

    Args:
        args: Arguments following the `destroy` subcommand.
        default_target: Target used when no positional name is supplied.

    Returns:
        Tuple `(target, force_flag, has_positional)` with integer `0`/`1` flags.
    """
    target = default_target
    force = 0
    has_pos = 0
    for arg in args:
        if arg in ("-f", "--force"):
            force = 1
        elif arg.startswith("-"):
            continue
        else:
            target = arg
            has_pos = 1
    return target, force, has_pos


def to_shell_assignments(values: Mapping[str, str | int]) -> str:
    """Format a mapping of shell variables into POSIX-quoted assignments.

    Args:
        values: Mapping from valid shell identifier names to string or integer
            values.

    Returns:
        Newline-delimited `name='value'` lines suitable for `eval`.
    """
    return "\n".join(
        f"{key}={shlex.quote(str(val))}" for key, val in values.items()
    )


def profile_assignments(
    prof: ProvisionProfile,
    include_vault: bool = False,
    include_all: bool = False,
    positionals: tuple[str, str, str] | None = None,
) -> str:
    """Serialize PROF fields to POSIX-quoted `_hyp_prov_*` shell assignments.

    Args:
        prof: Provisioning profile to emit.
        include_vault: When True, emit `_hyp_prov_vault` as well.
        include_all: When True, emit all `_hyp_prov_*` variables (including
            `explicit`, `vault`, `distro`, and `share*`).
        positionals: Optional `(pos_1, pos_2, pos_3)` tuple for `_hyp_pos_*`.

    Returns:
        Newline-delimited shell assignment text.
    """
    data: dict[str, str | int] = {
        "_hyp_prov_shell": prof.shell,
        "_hyp_prov_profile": prof.profile,
        "_hyp_prov_setup_clone": prof.setup_clone,
        "_hyp_prov_setup_run": prof.setup_run,
        "_hyp_prov_editors": prof.editors,
        "_hyp_prov_agents": prof.agents,
    }
    if include_vault or include_all:
        data["_hyp_prov_vault"] = prof.vault
    if include_all:
        data["_hyp_prov_explicit"] = prof.explicit
        data["_hyp_prov_distro"] = prof.distro
        data["_hyp_prov_share"] = prof.share
        data["_hyp_prov_share_mode"] = prof.share_mode
        data["_hyp_prov_share_dir"] = prof.share_dir
        data["_hyp_prov_user"] = prof.user
        data["_hyp_prov_dry_run"] = prof.dry_run
    if positionals is not None:
        data["_hyp_pos_1"] = positionals[0]
        data["_hyp_pos_2"] = positionals[1]
        data["_hyp_pos_3"] = positionals[2]
    return to_shell_assignments(data)
