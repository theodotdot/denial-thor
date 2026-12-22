#!/usr/bin/env python3
"""Switch the InputPlumber profile between Thor shell and game passthrough.

In a Denial session the controller normally drives the shell through
`denial.yaml`. A game or Android (Droidloom) window needs the physical pad as
an ordinary controller, so this watcher loads `denial-game.yaml` while such a
window is focused and returns to `denial.yaml` when the shell owns input or
another window is focused.

The shell publishes its input ownership with `$XDG_RUNTIME_DIR/denial-thor-shell-input`;
the watcher also reads Denial's focused window from `denialctl windows`.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import time

SERVICE = "org.shadowblip.InputPlumber"
IFACE = "org.shadowblip.Input.CompositeDevice"


def run(cmd: list[str], timeout: float = 4.0) -> str | None:
    try:
        result = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return None
    return result.stdout.strip() if result.returncode == 0 else None


def find_composite_device() -> str | None:
    tree = run(["busctl", "--system", "tree", SERVICE])
    if not tree:
        return None
    match = re.search(r"(/org/\S*CompositeDevice\d*)", tree)
    return match.group(1) if match else None


def get_profile(path: str) -> tuple[str, str] | None:
    name = run(
        ["busctl", "--system", "get-property", SERVICE, path, IFACE, "ProfileName"]
    )
    if name is None:
        return None
    profile_path = run(
        ["busctl", "--system", "get-property", SERVICE, path, IFACE, "ProfilePath"]
    )
    return (
        name.strip('s" '),
        profile_path.strip('s" ') if profile_path else "",
    )


def load_profile(path: str, profile_path: str) -> bool:
    return (
        run(
            [
                "busctl",
                "--system",
                "call",
                SERVICE,
                path,
                IFACE,
                "LoadProfilePath",
                "s",
                profile_path,
            ]
        )
        is not None
    )


def denial_ctl() -> str | None:
    configured = (
        os.environ.get("DENIAL_CONTROL_TOOL", "").strip()
        or os.environ.get("DENIAL_PC_CONTROL_BINARY", "").strip()
    )
    candidates = [
        configured,
        os.path.expanduser("~/.cache/denial/pc-build/rust/release/denialctl"),
        shutil.which("denialctl") or "",
    ]
    for candidate in candidates:
        if candidate and os.access(candidate, os.X_OK):
            return candidate
    return None


def denial_windows() -> dict | None:
    ctl = denial_ctl()
    if not ctl:
        return None
    out = run([ctl, "--json", "windows"], timeout=3.0)
    if not out:
        return None
    try:
        data = json.loads(out)
    except json.JSONDecodeError:
        return None
    return data if isinstance(data, dict) else None


def desktop_identities() -> tuple[set[str], set[str]]:
    """Android and game app identities advertised by installed desktop files."""
    android: set[str] = set()
    games: set[str] = set()
    directories = [
        os.path.expanduser("~/.local/share/applications"),
        "/usr/local/share/applications",
        "/usr/share/applications",
    ]
    for directory in directories:
        try:
            entries = os.listdir(directory)
        except OSError:
            continue
        for entry in entries:
            if not entry.endswith(".desktop"):
                continue
            path = os.path.join(directory, entry)
            try:
                with open(path, encoding="utf-8", errors="replace") as handle:
                    text = handle.read()
            except OSError:
                continue
            fields: dict[str, str] = {}
            for line in text.splitlines():
                if line.startswith("[") and fields:
                    break
                if "=" in line:
                    key, value = line.split("=", 1)
                    fields.setdefault(key.strip(), value.strip())
            ids = {entry[: -len(".desktop")]}
            wm_class = fields.get("StartupWMClass")
            if wm_class:
                ids.add(wm_class)
            if (
                "Android application via Droidloom" in fields.get("Comment", "")
                or entry.startswith("droidloom-")
            ):
                android.update(ids)
            if "Game" in fields.get("Categories", "").split(";"):
                games.update(ids)
    return android, games


def droidloom_pid(pid: object) -> bool:
    if not isinstance(pid, int) or pid <= 0:
        return False
    try:
        target = os.readlink(f"/proc/{pid}/exe")
    except OSError:
        return False
    return os.path.basename(target).startswith("droidloom")


def shell_marker() -> str:
    runtime = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    return os.path.join(runtime, "denial-thor-shell-input")


def focused_window(data: dict) -> dict | None:
    for window in data.get("windows", []):
        if isinstance(window, dict) and window.get("focused") and not window.get(
            "minimized"
        ):
            return window
    return None


def is_game_or_android(
    window: dict | None,
    data: dict,
    android_ids: set[str],
    game_ids: set[str],
    prefixes: tuple[str, ...],
) -> bool:
    if window is None:
        return False
    app_id = str(window.get("app_id") or "")
    title = str(window.get("title") or "")
    if droidloom_pid(window.get("pid")):
        return True
    if app_id in android_ids or app_id.startswith("droidloom-"):
        return True
    if any(app_id.startswith(prefix) or title.startswith(prefix) for prefix in prefixes):
        return True
    if app_id in game_ids or any(part in game_ids for part in title.split()):
        return True
    game = data.get("game")
    return isinstance(game, dict) and str(game.get("window")) == str(window.get("id"))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--once", action="store_true", help="print state and exit")
    ap.add_argument("--interval", type=float, default=0.35)
    ap.add_argument(
        "--game-app-id",
        action="append",
        default=None,
        help="app_id or title prefix treated as a game (repeatable)",
    )
    ap.add_argument(
        "--shell-profile",
        default=os.path.expanduser(
            "~/.config/inputplumber/profiles/denial.yaml"
        ),
    )
    ap.add_argument(
        "--game-profile",
        default=os.path.expanduser(
            "~/.config/inputplumber/profiles/denial-game.yaml"
        ),
    )
    args = ap.parse_args()

    prefixes = tuple(args.game_app_id or ["Minecraft"])
    device = find_composite_device()
    if not device:
        print("[thor-input] no InputPlumber composite device found", file=sys.stderr)
        return 2

    timeout_until = time.monotonic() + 15.0
    initial = denial_windows()
    while initial is None and time.monotonic() < timeout_until:
        time.sleep(0.5)
        initial = denial_windows()
    if initial is None:
        print("[thor-input] denial controls unavailable", file=sys.stderr)
        return 1

    marker = shell_marker()
    android_ids, game_ids = desktop_identities()
    if args.once:
        window = focused_window(initial)
        shell_owns = os.path.exists(marker)
        game = not shell_owns and is_game_or_android(
            window, initial, android_ids, game_ids, prefixes
        )
        print(
            f"[thor-input] focused={window!r} shell_owns={shell_owns} "
            f"-> {'game' if game else 'shell'} "
            f"({args.game_profile if game else args.shell_profile})"
        )
        return 0

    print(
        f"[thor-input] device={device} shell={args.shell_profile} "
        f"game={args.game_profile} marker={marker}",
        flush=True,
    )
    while True:
        data = denial_windows()
        if data is None:
            print("[thor-input] denial controls gone", file=sys.stderr, flush=True)
            return 1
        shell_owns = os.path.exists(marker)
        window = focused_window(data)
        game = not shell_owns and is_game_or_android(
            window, data, android_ids, game_ids, prefixes
        )
        desired = args.game_profile if game else args.shell_profile
        current = get_profile(device)
        if current is None:
            time.sleep(args.interval)
            continue
        _, path = current
        if os.path.realpath(path) != os.path.realpath(desired):
            if load_profile(device, desired):
                focused = window.get("app_id") if isinstance(window, dict) else None
                why = "shell owns input" if shell_owns else f"focused={focused!r}"
                print(
                    f"[thor-input] {why} -> {'game' if game else 'shell'} "
                    f"({desired})",
                    flush=True,
                )
            else:
                print(f"[thor-input] failed to load {desired}", file=sys.stderr, flush=True)
        time.sleep(args.interval)


if __name__ == "__main__":
    sys.exit(main())
