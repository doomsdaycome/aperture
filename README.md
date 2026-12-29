# Aperture

Aperture is a Dux Modular Shell (DMS) plugin that renders static image and video wallpapers in ordered, independently configured layers with Hyprland workspace parallax. It is packaged as one `daemon` plugin (`id: "aperture"`) with a native DMS settings page.

Aperture runs inside the main DMS Quickshell process. It does not launch a separate `qs -c background` instance, and it does not start wallpaper helper processes. It draws on the wlr-layer-shell `Background` layer using one click-through surface per screen, intended to be paired with DMS's **Use external manager** wallpaper setting.

## Quick start

From the repository root:

```bash
mkdir -p ~/.config/dms/plugins/aperture
rsync -a --delete plugin/ ~/.config/dms/plugins/aperture/
dms restart
dms ipc call plugins enable aperture
```

Then open **DMS Settings → Plugins → Aperture** and set at least one layer path. Enable **Use external manager** in DMS wallpaper settings so DMS does not draw its own wallpaper surfaces underneath. Existing plugin settings and the current DMS wallpaper setting are not changed by the copy step.

## Documentation

- [Documentation index](docs/README.md)
- [Installation and updating](docs/installation.md)
- [Configuration and legacy format](docs/configuration.md)
- [Architecture](docs/architecture.md)
- [IPC commands](docs/ipc-commands.md)
- [Development and tests](docs/development.md)
- [Troubleshooting](docs/troubleshooting.md)

## Requirements

- DMS `>= 2.2.0`
- Qt 6 / Quickshell as shipped with DMS
- QtMultimedia for video layers (image layers work without it)
- Hyprland for workspace parallax updates

## License

MIT. See [LICENSE](LICENSE).
