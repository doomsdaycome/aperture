# Installation and updating

Aperture requires DMS 2.2.0 or newer and is packaged as a daemon plugin in [`plugin/`](../plugin/). The repository root is not a DMS plugin directory; only the contents of `plugin/` are copied into the DMS plugin directory.

## Requirements

- Dux Modular Shell `>= 2.2.0` (uses `PluginComponent`, `PluginSettings`, plugin data, and plugin state APIs).
- Qt 6 and Quickshell as shipped with DMS.
- QtMultimedia QML module for video layers. Static image layers work without it.
- Hyprland for workspace parallax updates. Other compositors render layers statically.
- The manifest declares `settings_read` and `settings_write` permissions.

## Install or update

The DMS user plugin directory is `~/.config/dms/plugins/aperture`. Copy the plugin folder there:

```bash
mkdir -p ~/.config/dms/plugins/aperture
rsync -a --delete plugin/ ~/.config/dms/plugins/aperture/
dms restart
```

If `rsync` is not installed, replace the contents of `~/.config/dms/plugins/aperture` manually with `cp -r plugin/. ~/.config/dms/plugins/aperture/`, taking care to remove stale files from earlier versions.

`rsync --delete` only affects `~/.config/dms/plugins/aperture`; it does not touch other plugins, DMS settings, plugin settings, or plugin state. The existing workflow uses `dms restart` after replacing the files.

## Enable and configure

1. Enable the plugin in **DMS Settings → Plugins → Aperture**, or run:

   ```bash
   dms ipc call plugins enable aperture
   ```

   On a fresh machine the plugin starts with defaults and no wallpaper path, so Aperture does not create a background surface until a layer path is set.

2. Open Aperture's settings page in **DMS Settings → Plugins → Aperture** and set at least one image or video path. See [Configuration](configuration.md).

3. Turn on **Use external manager** in DMS wallpaper settings (the **Wallpaper layer** card in **DMS Settings → Wallpaper**). In DMS this sets `screenPreferences.wallpaper = []` in `~/.config/dms/settings.json`, which makes DMS create no built-in wallpaper windows on any display. Aperture does not change this setting itself.

   If you prefer Aperture to run without disabling DMS's wallpaper windows, Aperture still renders on the `Background` layer when a layer path exists, but DMS's own background can compete with it or land above it after output changes. Using external-manager mode is the supported setup.

4. Check that the plugin is loaded:

   ```bash
   dms ipc call plugins status aperture
   dms ipc call aperture status
   hyprctl layers
   ```

   A working setup shows `loaded` for the plugin, JSON configuration from `aperture status`, and one `background` layer named `aperture` per screen owned by the main DMS Quickshell process.

## Legacy settings import

On first enable, Aperture imports `plugin/ApertureLegacyConfiguration.json` into DMS plugin data if no plugin settings exist and the state flag `legacyImported` is not set. The state flag is stored in `~/.local/state/dms/plugins/aperture_state.json`. The shipped file contains the existing workspace video wallpaper setting; replace or remove it before distributing the plugin if you do not want to ship a personal path.

After import, DMS plugin settings in `~/.config/dms/plugin_settings.json` are the source of truth. Editing the legacy JSON file has no effect unless you explicitly run `dms ipc call aperture importLegacy`, which re-imports the file and overwrites the stored DMS settings.

## Related documentation

- [Configuration](configuration.md)
- [Architecture](architecture.md)
- [Troubleshooting](troubleshooting.md)
- [IPC commands](ipc-commands.md)
