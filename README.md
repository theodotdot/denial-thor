# Denial Thor shell

An AYN Thor two-panel shell plugin for [Denial](https://github.com/denialwm/denial).

The plugin package is at the repository root. It needs a Denial core with the
dual-panel support in
[theodotdot/denial@dual-panel-core](https://github.com/theodotdot/denial/tree/dual-panel-core).
Hardware integration files (InputPlumber profiles, shortcut defaults, default
output layout and watcher) are under [`packaging/thor`](packaging/thor).

## Install

```sh
denial-plugins add https://github.com/theodotdot/denial-thor
denial-plugins apply
```

For local development, point the plugin manager at a checkout instead:

```sh
denial-plugins add /path/to/denial-thor
denial-plugins apply
```

See [`packaging/thor/README.md`](packaging/thor/README.md) for the InputPlumber
profiles, display layout and other per-user integration.

## License

GPL-3.0-or-later, matching Denial. See [LICENSE](LICENSE).
