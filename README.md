# Aperture

Aperture is a Dux Modular Shell (DMS) plugin that renders static image and video wallpapers in ordered, independently configured layers with Hyprland workspace parallax. It is packaged as one `daemon` plugin (`id: "aperture"`) with a native DMS settings page.

Aperture normally runs inside the main DMS Quickshell process on its default GPU. When **Wallpaper GPU** selects a GPU that DMS is not already using, Aperture starts one additional standalone renderer process (`dms qs -p .../modules/ApertureRenderer.qml`) with environment-based GPU selection (`DRI_PRIME` for Mesa targets or NVIDIA PRIME variables for NVIDIA targets), so only the wallpaper layers render on the chosen GPU while the rest of DMS stays on the default GPU. Aperture does not create per-layer processes or surfaces; it draws on the wlr-layer-shell `Background` layer using one click-through surface per screen, intended to be paired with DMS's **Use external manager** wallpaper setting.

## Quick start

From the repository root:

```bash
mkdir -p ~/.config/dms/plugins/aperture
rsync -a --delete aperture/ ~/.config/dms/plugins/aperture/
dms restart
dms ipc call plugins enable aperture
```

Then open **DMS Settings → Plugins → Aperture** and set at least one layer path. Enable **Use external manager** in DMS wallpaper settings so DMS does not draw its own wallpaper surfaces underneath. Optionally choose **Wallpaper GPU** under **Graphics** in the same Aperture settings page; **Automatic** keeps the original in-process behavior. Existing plugin settings and the current DMS wallpaper setting are not changed by the copy step.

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
- Optional preferred-GPU selection: a Linux multi-GPU setup with DRM sysfs and glvnd EGL vendor definitions; single-GPU systems continue to render in-process on the default GPU

## License

MIT. See [LICENSE](LICENSE).
