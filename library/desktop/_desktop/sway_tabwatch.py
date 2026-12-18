# ----------------------------------------------------------------
# Module: Sway Kiosk Auto-Tabbing Layout Watcher
# ----------------------------------------------------------------
"""Watch Sway IPC events and switch the focused workspace to tabbed layout."""

from __future__ import annotations

import json
import os
import socket
import subprocess
import time
from typing import Any

IGNORED_APP_NAMES: frozenset[str] = frozenset({"wwm-bar", "xgui-tabbar"})
TABBED_CMD = "[workspace=__focused__] layout tabbed, border normal 2"
SINGLE_CMD = "[workspace=__focused__] layout splith, border pixel 2"
LayoutKey = tuple[Any, str, int]


def wait_swaysock(timeout: float = 5.0) -> bool:
    """Poll until the active Sway IPC socket accepts connections or replies.

    Args:
        timeout: Maximum wait duration in seconds.

    Returns:
        `True` once Sway responds within TIMEOUT, otherwise `False`.
    """
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        sock_path = os.environ.get("SWAYSOCK", "")
        if sock_path and os.path.exists(sock_path) and hasattr(socket, "AF_UNIX"):
            try:
                with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as conn:
                    conn.settimeout(0.2)
                    conn.connect(sock_path)
                return True
            except OSError:
                pass
        else:
            try:
                res = subprocess.run(
                    ["swaymsg", "-t", "get_version"],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=0.3,
                )
                if res.returncode == 0:
                    return True
            except (OSError, subprocess.SubprocessError):
                pass
        time.sleep(0.05)
    return False


def has_focus(node: dict[str, Any]) -> bool:
    """Return `True` when NODE or any nested tiled/floating child is focused.

    Args:
        node: Sway IPC tree node dictionary.

    Returns:
        Whether focus resides within NODE's subtree.
    """
    if node.get("focused"):
        return True
    children = list(node.get("nodes", [])) + list(node.get("floating_nodes", []))
    return any(has_focus(child) for child in children)


def count_leaves(node: dict[str, Any]) -> int:
    """Count non-bar tiled client leaf windows under NODE.

    Args:
        node: Sway IPC tree node dictionary.

    Returns:
        Number of eligible tiled client windows.
    """
    children = node.get("nodes", [])
    if not children:
        app_id = node.get("app_id") or ""
        name = node.get("name") or ""
        if app_id in IGNORED_APP_NAMES or name in IGNORED_APP_NAMES:
            return 0
        if node.get("pid") or node.get("app_id") or node.get("window"):
            return 1
        return 0
    return sum(count_leaves(child) for child in children)


def find_focused_workspace(node: dict[str, Any]) -> dict[str, Any] | None:
    """Locate the focused non-scratchpad workspace inside a Sway IPC tree.

    Args:
        node: Root or intermediate Sway IPC tree node dictionary.

    Returns:
        Matching workspace node dictionary, or `None` when absent.
    """
    if node.get("type") == "workspace" and node.get("name") != "__i3_scratch":
        if has_focus(node):
            return node
    for child in node.get("nodes", []):
        found = find_focused_workspace(child)
        if found is not None:
            return found
    return None


def compute_layout_command(
    tree: dict[str, Any],
    previous_key: LayoutKey | None,
) -> tuple[str | None, LayoutKey | None]:
    """Decide whether the focused workspace needs a layout update command.

    Args:
        tree: Parsed JSON output from `swaymsg -t get_tree`.
        previous_key: Last applied `(workspace_id, mode, leaf_count)` tuple.

    Returns:
        Pair `(command, next_key)` where `command` is `None` when no update is
        needed.
    """
    workspace = find_focused_workspace(tree)
    if workspace is None:
        return None, previous_key
    count = count_leaves(workspace)
    if count > 1:
        mode = "tabbed"
        command = TABBED_CMD
    elif count == 1:
        mode = "single"
        command = SINGLE_CMD
    else:
        return None, previous_key

    key: LayoutKey = (workspace.get("id", 0), mode, count)
    current_layout = workspace.get("layout")
    need_converge = (mode == "tabbed" and current_layout != "tabbed") or (
        mode == "single" and current_layout == "tabbed"
    )
    if key != previous_key or need_converge:
        return command, key
    return None, previous_key


def _fetch_tree() -> dict[str, Any] | None:
    """Query and parse the current Sway IPC layout tree.

    Returns:
        Parsed JSON tree dictionary, or `None` on command or decode failure.
    """
    try:
        res = subprocess.run(
            ["swaymsg", "-t", "get_tree"],
            capture_output=True,
            text=True,
            timeout=1.0,
        )
        if res.returncode != 0 or not res.stdout:
            return None
        parsed = json.loads(res.stdout)
        return parsed if isinstance(parsed, dict) else None
    except (OSError, subprocess.SubprocessError, ValueError):
        return None


def sync_layout(previous_key: LayoutKey | None) -> LayoutKey | None:
    """Fetch the Sway tree and apply a tabbed/single layout transition if needed.

    Args:
        previous_key: Last applied `(workspace_id, mode, leaf_count)` tuple.

    Returns:
        Updated state key when a command was dispatched, else PREVIOUS_KEY.
    """
    tree = _fetch_tree()
    if tree is None:
        return previous_key
    command, next_key = compute_layout_command(tree, previous_key)
    if command is None:
        return next_key
    try:
        subprocess.run(
            ["swaymsg", command],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=1.0,
        )
    except (OSError, subprocess.SubprocessError):
        return previous_key
    return next_key


def main() -> int:
    """Run the Sway window/workspace event loop until IPC closes or interrupts.

    Returns:
        Process exit status `0`.
    """
    wait_swaysock()
    state = sync_layout(None)
    try:
        proc = subprocess.Popen(
            ["swaymsg", "-t", "subscribe", "-m", '["window","workspace"]'],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
        )
    except OSError:
        return 0

    state = sync_layout(state)
    try:
        if proc.stdout is not None:
            while proc.stdout.readline():
                state = sync_layout(state)
    except (KeyboardInterrupt, BrokenPipeError, OSError):
        pass
    finally:
        try:
            proc.terminate()
        except OSError:
            pass
        try:
            proc.wait(timeout=1.0)
        except (OSError, subprocess.SubprocessError):
            pass
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
