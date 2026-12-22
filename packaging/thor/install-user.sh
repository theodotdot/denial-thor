#!/usr/bin/env bash
# Install the per-user pieces of the Thor shell on Pocknix/Arch Linux ARM:
# InputPlumber profiles, the game-profile watcher, and the default dual-panel
# output layout. Build Denial first with tools/denial-pc build, then install
# the display-manager session with tools/denial-pc install-thor-session.
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-${HOME:?HOME is required}/.config}"
PROFILE_DIR="$CONFIG_HOME/inputplumber/profiles"
DENIAL_CONFIG="$CONFIG_HOME/denial/outputs.conf"
USER_SERVICE_DIR="$CONFIG_HOME/systemd/user"
WATCHER_DIR="$HOME/.local/lib/denial-thor"

install -d -m 755 "$PROFILE_DIR" "$(dirname -- "$DENIAL_CONFIG")" \
  "$USER_SERVICE_DIR" "$WATCHER_DIR"
install -m 644 "$ROOT/packaging/thor/inputplumber/denial.yaml" \
  "$PROFILE_DIR/denial.yaml"
install -m 644 "$ROOT/packaging/thor/inputplumber/denial-game.yaml" \
  "$PROFILE_DIR/denial-game.yaml"
install -m 755 "$ROOT/packaging/thor/thor-input-profile-watch.py" \
  "$WATCHER_DIR/thor-input-profile-watch.py"
install -m 644 "$ROOT/packaging/thor/thor-input-profile-watch.service" \
  "$USER_SERVICE_DIR/thor-input-profile-watch.service"
install -m 644 "$ROOT/packaging/thor/plugin-shortcuts.json" \
  "$(dirname -- "$DENIAL_CONFIG")/plugin-shortcuts.json"
if [ ! -e "$DENIAL_CONFIG" ]; then
  install -m 644 "$ROOT/packaging/thor/outputs.conf" "$DENIAL_CONFIG"
  printf 'Installed default Thor output layout: %s\n' "$DENIAL_CONFIG"
else
  printf 'Keeping existing %s; compare it with %s\n' \
    "$DENIAL_CONFIG" "$ROOT/packaging/thor/outputs.conf"
fi

systemctl --user daemon-reload
systemctl --user enable thor-input-profile-watch.service
systemctl --user restart thor-input-profile-watch.service

if command -v busctl >/dev/null 2>&1; then
  device="$(
    busctl --system tree org.shadowblip.InputPlumber 2>/dev/null \
      | grep -oE '/org/shadowblip/InputPlumber/CompositeDevice[0-9]+' \
      | head -1 || true
  )"
  if [ -n "$device" ]; then
    busctl --system call org.shadowblip.InputPlumber "$device" \
      org.shadowblip.Input.CompositeDevice LoadProfilePath s \
      "$PROFILE_DIR/denial.yaml" >/dev/null 2>&1 || true
  fi
fi

printf 'Installed Thor InputPlumber profiles and watcher.\n'
printf 'Next: log into Denial with DENIAL_SHELL_PROFILE=mobile and apply the denial_thor plugin.\n'
