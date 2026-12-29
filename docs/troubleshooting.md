# Troubleshooting

## Plugin is not listed or will not load

- Confirm the manifest is directly under `~/.config/dms/plugins/aperture/plugin.json`, not nested in another folder.
- Check that the copied files include `ApertureDaemon.qml`, `ApertureSettings.qml`, and the full `modules/` directory.
- After replacing or renaming plugin files, restart DMS (`dms restart`). DMS/Qt can cache component load failures and file-case mismatches while the shell is running.
- Inspect load status and logs:

  ```bash
  dms plugins list
  dms ipc call plugins status aperture
  journalctl --user -b --no-pager | grep -iE 'aperture|PluginService'
  ```

- If DMS reports a QML load error, verify imports match the actual filenames in `plugin/modules/` (Linux filesystems are case-sensitive).

## No wallpaper appears

Aperture creates no background surface while all layer paths are empty.

1. Open **DMS Settings → Plugins → Aperture** and set a path. Use an absolute path, `~/...`, `file://` URL, or a path relative to the installed plugin folder. Verify the file exists and is readable.
2. Check configuration and content detection:

   ```bash
   dms ipc call aperture status
   ```

   `hasContent` must be `true` and `errors` should be empty.
3. Check surfaces:

   ```bash
   hyprctl layers
   ```

   A working Aperture surface appears on `Layer level 0 (background)` with `namespace: aperture` and the PID of the main DMS Quickshell process.
4. Check logs for `[aperture]` warnings about failed image/video loading or validation.

## Duplicate wallpaper, wrong wallpaper on top, or DMS background competes with Aperture

Enable **Use external manager** in DMS wallpaper settings (the **Wallpaper layer** card). This sets `screenPreferences.wallpaper` to `[]` so DMS stops drawing its built-in `WallpaperBackground` surfaces. Verify in `~/.config/dms/settings.json`:

```json
"screenPreferences": {
  "wallpaper": []
}
```

Installing or updating Aperture does not change this setting. If it is disabled, DMS and Aperture both use the `Background` layer and map order can change after output hotplug or DMS recreation events.

## Desktop right-click menu missing

DMS hosts its desktop context menu on its wallpaper window. With **Use external manager** enabled, DMS creates no wallpaper window, so the empty-desktop DMS right-click menu may not be available. Aperture's surface is intentionally click-through (empty input mask) and does not implement a desktop menu.

## Video layer is black or logs QtMultimedia errors

Video layers require the QtMultimedia QML module and a working multimedia backend with decoders for the file. Static images still render when the video loader fails. Check logs for messages such as:

```text
[aperture] failed to load video layer renderer: ...
[aperture] video wallpaper error (...): ... [...]
```

Also confirm the path has a recognized video extension and that `Play Video` (`layer_<n>_active`) is enabled. `Loop Video` only controls looping.

## Configuration warnings or values fall back

Invalid stored settings (wrong type, out-of-range number, invalid enum, malformed offset) fall back to defaults and are shown as warnings in the Aperture settings page and in logs. Fix the highlighted values in the settings UI. The settings UI limits animation duration to `10000` ms while the legacy parser accepts up to `60000` ms.

## Legacy `ApertureLegacyConfiguration.json` is not imported

Automatic import happens only when Aperture has no stored plugin data and `legacyImported` in `~/.local/state/dms/plugins/aperture_state.json` is not `true`. After first import, DMS plugin settings are authoritative.

To deliberately reload the legacy file and overwrite current Aperture settings:

```bash
dms ipc call aperture importLegacy
```

Malformed legacy files fall back to defaults with logged validation warnings. See [Configuration](configuration.md#legacy-json-format).

## Parallax does not move

- Parallax requires Hyprland workspace data; on other compositors layers render without workspace updates.
- `Horizontal Workspaces per Row` or `Workspace Rows` set to `1` centers that axis.
- Movement is bounded by each layer's rendered overflow beyond the screen. A layer that fits entirely inside the viewport (or has `Scale` at 100% with a `contain`-style fit) has no overflow to move within.
- Disable **Animate Parallax** to check whether movement happens without animation.

## Related documentation

- [Installation](installation.md)
- [Configuration](configuration.md)
- [Architecture](architecture.md)
- [IPC commands](ipc-commands.md)
