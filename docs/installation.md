# Installation and updating

Aperture requires DMS 2.2.0 or newer. The installable DMS plugin package is [`aperture/`](../aperture/). The repository root is not a DMS plugin directory; only the contents of `aperture/` are copied into the DMS plugin directory.

## Requirements

- Dux Modular Shell `>= 2.2.0` (uses `PluginComponent`, `PluginSettings`, plugin data, and plugin state APIs).
- Qt 6 and Quickshell as shipped with DMS.
- QtMultimedia QML module for video layers. Static image layers work without it.
- Hyprland for workspace parallax updates. Other compositors render layers statically.
- The manifest declares `settings_read` and `settings_write` permissions.
- Optional **Wallpaper GPU** selection: a Linux single-GPU or multi-GPU setup with DRM sysfs (`/sys/class/drm/card*/device`) and glvnd EGL vendor definitions (usually `/usr/share/glvnd/egl_vendor.d/*.json`). Aperture sets environment-based GPU selection for its renderer process (Mesa `DRI_PRIME` or NVIDIA PRIME/glvnd), so no `prime-run` wrapper is needed. Video decoding follows the selected target when available (VAAPI for Mesa, CUDA/NVDEC for NVIDIA) and falls back to software otherwise. Aperture does not start a second DMS shell and leaves the rest of DMS on the default GPU.

## Install or update

The DMS user plugin directory is `~/.config/dms/plugins/aperture`. Copy the self-contained package there:

```bash
mkdir -p ~/.config/dms/plugins/aperture
rsync -a --delete aperture/ ~/.config/dms/plugins/aperture/
dms restart
```

The package includes the renderer entry point, shared modules, and the executable GPU probe script, so there are no symlinks to preserve. `rsync --delete` also removes stale files left by older layouts inside `~/.config/dms/plugins/aperture`, such as the old `renderer/` directory or `modules/ApertureConfiguration.js`. If `rsync` is not installed, copy `aperture/.` with a regular recursive copy and remove obsolete files from the target manually.

`rsync --delete` only affects `~/.config/dms/plugins/aperture`; it does not touch other plugins, DMS settings, plugin settings, or plugin state. The existing workflow uses `dms restart` after replacing the files.

## Enable and configure

1. Enable the plugin in **DMS Settings → Plugins → Aperture**, or run:

   ```bash
   dms ipc call plugins enable aperture
   ```

   On a fresh machine the plugin starts with defaults and no wallpaper path, so Aperture does not create a background surface until a layer path is set.

2. Open Aperture's settings page in **DMS Settings → Plugins → Aperture** and set at least one image or video path. See [Configuration](configuration.md). Optionally choose **Wallpaper GPU** under **Graphics**; the default is **Automatic**, which renders in-process like earlier versions.

3. Turn on **Use external manager** in DMS wallpaper settings (the **Wallpaper layer** card in **DMS Settings → Wallpaper**). In DMS this sets `screenPreferences.wallpaper = []` in `~/.config/dms/settings.json`, which makes DMS create no built-in wallpaper windows on any display. Aperture does not change this setting itself.

   If you prefer Aperture to run without disabling DMS's wallpaper windows, Aperture still renders on the `Background` layer when a layer path exists, but DMS's own background can compete with it or land above it after output changes. Using external-manager mode is the supported setup.

4. Check that the plugin is loaded:

   ```bash
   dms ipc call plugins status aperture
   dms ipc call aperture status
   hyprctl layers
   ```

   A working setup shows `loaded` for the plugin, JSON configuration from `aperture status`, and one `background` layer named `aperture` per screen.

   - With **Automatic** (or when `primary` already matches the GPU DMS uses), the `aperture` layer owner is the main DMS Quickshell process and `status` shows `"renderer": "in-process"`, `"rendererPid": null`.
   - With an explicit primary or secondary choice that needs a different GPU and a layer path configured, `status` shows `"renderer": "external"` and a non-null `rendererPid`; the `aperture` layer owner is that child PID. The renderer's scene graph selects the requested GPU through the environment in `rendererTarget`/status and logs, while the rest of DMS remains on the default GPU.
   - If the choice is unavailable (for example `secondary` on a single-GPU machine) or the renderer cannot start, `status` reports `"renderer": "in-process-fallback"` with `rendererError`, and the main DMS process owns the layer. Change the preference or run `dms ipc call aperture reload` to retry.

5. Optional logs check while troubleshooting:

   ```bash
   journalctl --user -b --no-pager | grep -iE 'aperture|renderer'
   ```

## Legacy settings import

On first enable, Aperture imports `ApertureLegacyConfiguration.json` from the plugin package into DMS plugin data if no plugin settings exist and the state flag `legacyImported` is not set. The state flag is stored in `~/.local/state/dms/plugins/aperture_state.json`. The shipped file contains the existing workspace video wallpaper setting; replace or remove it before distributing the plugin if you do not want to ship a personal path.

After import, DMS plugin settings in `~/.config/dms/plugin_settings.json` are the source of truth. Editing the legacy JSON file has no effect unless you explicitly run `dms ipc call aperture importLegacy`, which re-imports the file and overwrites the stored canonical settings while leaving GPU preference settings (`gpuPreference`/legacy `useDiscreteGpu`) unchanged.

## Related documentation

- [Configuration](configuration.md)
- [Architecture](architecture.md)
- [Troubleshooting](troubleshooting.md)
- [IPC commands](ipc-commands.md)
