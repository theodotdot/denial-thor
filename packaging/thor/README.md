# Denial Thor shell

This repository is the two-panel shell plugin for the AYN Thor (sm8550),
targeting Pocknix and other Arch Linux ARM systems with the two built-in DSI
panels. The plugin package is at the repository root; the stock Denial shell
stays the reference desktop.

The core Denial changes it uses are tracked in
[denialwm/denial#496](https://github.com/denialwm/denial/issues/496)
([branch](https://github.com/theodotdot/denial/tree/dual-panel-core)).

## What is included

- **Two independent panels:** the top panel is the primary/home surface and
  the bottom panel hosts the app grid, quick settings, notifications, lock
  keypad and on-screen keyboard. Apps fill their panel; the window menu moves
  an app to the other panel or closes it, with launch and close animations.
- **Launch defaults:** new apps open on the top panel by default. Thor Settings
  can list apps that open on the bottom panel instead; apps remain movable.
- **Input:** `inputplumber/denial.yaml` maps the Thor pad to shell keys.
  `thor-input-profile-watch.py` switches to `denial-game.yaml` for games and
  Android (Droidloom) windows, and back when the shell owns input.
- **Controller unlock:** an optional 4-12 button pattern (A B X Y U D L R S E H
  Q N) stored as an Argon2id hash in `$XDG_STATE_HOME/denial/lock-combo`.
- **Dual touch mapping and display layout:** `outputs.conf` describes the two
  rotated 2x panels and maps each touchscreen to its panel.
- **Keyboard and insets:** the software keyboard lives on the bottom panel,
  resizes only windows on that panel, and the compositor follows the shell's
  status-bar reservations instead of a fixed 48-pixel inset.
- **Plugin boundary:** this package implements `ShellApplication` and is a
  non-default plugin. The stock `denial_desktop` shell stays untouched.

## Install

1. Build and install Denial from the core branch linked in the issue above.
   The core session must run with `DENIAL_SHELL_PROFILE=mobile` and the two DSI
   outputs configured as in `outputs.conf`.

2. Install the per-user integration (InputPlumber profiles, game-profile
   watcher, default Thor output layout and Thor plugin shortcut defaults):

   ```sh
   packaging/thor/install-user.sh
   ```

   The watcher service runs as the session user and uses `busctl` against
   InputPlumber; no root access is needed. If you already have a custom
   `~/.config/denial/outputs.conf`, the script keeps it and prints the path to
   compare with `packaging/thor/outputs.conf`.

3. Add and activate the plugin in the Denial session:

   ```sh
   denial-plugins add /path/to/denial-thor
   denial-plugins apply
   ```

   With a Git checkout, use the repository URL instead. Re-run
   `denial-plugins apply` after plugin changes. To return to the stock shell,
   run `denial-plugins off`.

To uninstall, stop and disable `thor-input-profile-watch.service`, remove the
files installed by `install-user.sh`, and run `denial-plugins off`.

## Notes

- `~/.config/denial/plugin-shortcuts.json` supplies Thor's default controller
  key bindings (`F14`, `F15`, `F17`, `F18`, `F21`) without hardcoding plugin
  action IDs in the compositor. Existing user bindings are kept.
- `lib/` currently carries the shared reference UI pieces it uses; these can
  later be promoted to public SDK/shared UI APIs without changing the plugin
  boundary.
- Packaging and prebuilt distribution are not part of this repository; build
  from source with Denial.
