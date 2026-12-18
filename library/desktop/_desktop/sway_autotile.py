# ----------------------------------------------------------------
# Module: Sway Dynamic Split Autotiling Watcher
# ----------------------------------------------------------------
"""Watch Sway window IPC events and toggle `splith`/`splitv` by aspect ratio."""

from __future__ import annotations

__lazy_modules__ = ["json", "subprocess"]

import json
import subprocess
from collections.abc import Callable
from typing import Any

IGNORED_APPS: frozenset[str] = frozenset({"wwm-bar", "rofi", "wofi", "fuzzel", "bemenu"})
CONTAINER_LAYOUTS_SKIP: frozenset[str] = frozenset({"tabbed", "stacked"})
RELEVANT_CHANGES: frozenset[str] = frozenset({"focus", "new", "move"})

SplitKey = tuple[Any, str]


def find_focused_with_parent(
    node: dict[str, Any],
    parent: dict[str, Any] | None = None,
) -> tuple[dict[str, Any], dict[str, Any] | None] | None:
    """Return `(focused_node, parent_node)` from a Sway IPC tree, or `None`.

    Args:
        node: Current Sway IPC tree node dictionary.
        parent: Parent node of NODE, or `None` at the tree root.

    Returns:
        Tuple containing the focused node and its parent, or `None`.
    """
    if node.get("focused"):
        return node, parent
    children = list(node.get("nodes", [])) + list(node.get("floating_nodes", []))
    for child in children:
        if not isinstance(child, dict):
            continue
        found = find_focused_with_parent(child, node)
        if found is not None:
            return found
    return None


def compute_split_command(
    tree: dict[str, Any],
    previous_key: SplitKey | None = None,
) -> tuple[SplitKey | None, str | None]:
    """Compute the Sway split command for the focused container in TREE.

    Args:
        tree: Parsed root dictionary from `swaymsg -t get_tree`.
        previous_key: Last applied `(container_id, split_cmd)` key, if any.

    Returns:
        Tuple `(next_key, command)` where `command` is `"splith"`, `"splitv"`,
        or `None` when no IPC dispatch is required.
    """
    found = find_focused_with_parent(tree)
    if found is None:
        return previous_key, None
    container, parent = found
    if container.get("type") != "con" or container.get("fullscreen_mode", 0) != 0:
        return previous_key, None
    app_id = str(container.get("app_id") or "").lower()
    name = str(container.get("name") or "").lower()
    if app_id in IGNORED_APPS or name in IGNORED_APPS:
        return previous_key, None
    if parent and parent.get("layout") in CONTAINER_LAYOUTS_SKIP:
        return previous_key, None
    rect = container.get("rect")
    if not isinstance(rect, dict):
        return previous_key, None
    width = rect.get("width", 0)
    height = rect.get("height", 0)
    if not isinstance(width, (int, float)) or not isinstance(height, (int, float)):
        return previous_key, None
    if width <= 0 or height <= 0:
        return previous_key, None
    split_cmd = "splith" if width >= height else "splitv"
    key: SplitKey = (container.get("id"), split_cmd)
    if key == previous_key:
        return previous_key, None
    return key, split_cmd


def _fetch_tree() -> dict[str, Any] | None:
    """Query `swaymsg -t get_tree` and return the decoded JSON object.

    Returns:
        Decoded tree dictionary, or `None` on IPC or JSON failure.
    """
    try:
        res = subprocess.run(
            ["swaymsg", "-t", "get_tree"],
            capture_output=True,
            text=True,
            timeout=1.0,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if res.returncode != 0 or not res.stdout:
        return None
    try:
        parsed = json.loads(res.stdout)
    except json.JSONDecodeError:
        return None
    return parsed if isinstance(parsed, dict) else None


def _dispatch_split(split_cmd: str) -> None:
    """Invoke `swaymsg SPLIT_CMD` discarding output and transient failures.

    Args:
        split_cmd: Either `"splith"` or `"splitv"`.
    """
    try:
        subprocess.run(
            ["swaymsg", split_cmd],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=1.0,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        pass


def sync_split(
    previous_key: SplitKey | None,
    *,
    fetch_tree: Callable[[], dict[str, Any] | None] = _fetch_tree,
    dispatch: Callable[[str], None] = _dispatch_split,
) -> SplitKey | None:
    """Synchronize the focused Sway container split orientation once.

    Args:
        previous_key: Last applied `(container_id, split_cmd)` state.
        fetch_tree: Callable returning the current Sway IPC tree.
        dispatch: Callable executing `"splith"` or `"splitv"`.

    Returns:
        Updated `(container_id, split_cmd)` state after evaluation.
    """
    tree = fetch_tree()
    if tree is None:
        return previous_key
    next_key, command = compute_split_command(tree, previous_key)
    if command is not None:
        dispatch(command)
    return next_key


def run_autotile() -> int:
    """Subscribe to Sway window events and keep split direction aligned.

    Returns:
        Exit status `0` once the IPC stream closes or Sway is unavailable.
    """
    try:
        proc = subprocess.Popen(
            ["swaymsg", "-t", "subscribe", "-m", '["window"]'],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
        )
    except OSError:
        return 0

    last_key = sync_split(None)
    try:
        stream = proc.stdout
        if stream is not None:
            while True:
                line = stream.readline()
                if not line:
                    break
                try:
                    event = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if isinstance(event, dict) and event.get("change") in RELEVANT_CHANGES:
                    last_key = sync_split(last_key)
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


def main() -> int:
    """Run the `sway_autotile` CLI entrypoint.

    Returns:
        Process exit status `0`.
    """
    return run_autotile()


if __name__ == "__main__":
    raise SystemExit(main())
