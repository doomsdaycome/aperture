# Troubleshooting

## Plugin is not listed or will not load

- Confirm the manifest is directly under `~/.config/dms/plugins/aperture/plugin.json`, not nested in another folder.
- Check that the copied files include `plugin.json`, `ApertureDaemon.qml`, `ApertureSettings.qml`, the full `modules/` directory (including `ApertureRenderer.qml` and `modules/common/`), and `scripts/aperture-gpu-probe.sh`.
- After replacing or renaming plugin files, restart DMS (`dms restart`). DMS/Qt can cache component load failures and file-case mismatches while the shell is running.
- Inspect load status and logs:

  ```bash
  dms plugins list
  dms ipc call plugins status aperture
  journalctl --user -b --no-pager | grep -iE 'aperture|PluginService'
  ```

- If DMS reports a QML load error, verify imports match the actual filenames in `aperture/modules/` (Linux filesystems are case-sensitive).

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

   A working Aperture surface appears on `Layer level 0 (background)` with `namespace: aperture` and the PID of the process that owns it: the main DMS Quickshell process in normal/in-process mode, or the standalone GPU renderer child when preferred-GPU selection is active.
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
- `Workspaces per Row` or `Workspace Rows` set to `1` centers that axis.
- Movement is bounded by each layer's rendered overflow beyond the screen. A layer that fits entirely inside the viewport (or has `Scale` at 100% with a `contain`-style fit) has no overflow to move within.
- Disable **Animate Parallax** to check whether movement happens without animation.

## A GPU preference is selected but the renderer stays in-process or falls back

Run `dms ipc call aperture status` and inspect `gpuPreference`, `gpuTarget`, `renderer`, `rendererPid`, and `rendererError`:

- `renderer: "in-process"` with no error: this is expected for **Automatic**, for `primary` when DMS already uses the primary GPU, when no layer path is configured (`hasContent` is `false`), or when the setting was just saved and DMS has not reloaded yet. Run `dms ipc call aperture reload` if the state seems stale.
- `renderer: "in-process-fallback"`: the explicit selection is unavailable or the child failed. Check logs for `Separate GPU renderer`/`[renderer]` messages:

  ```bash
  journalctl --user -b --no-pager | grep -iE 'aperture|renderer'
  ```

  Common causes:
  - `secondary` was selected on a single-GPU system. Aperture reports this and renders in-process.
  - No GPU metadata was detected under `/sys/class/drm/card*/device`, or the probe script is missing. Check `sh ~/.config/dms/plugins/aperture/scripts/aperture-gpu-probe.sh`.
  - No matching glvnd EGL vendor definition was found. Inspect `/usr/share/glvnd/egl_vendor.d/*.json`; Aperture looks for NVIDIA definitions for NVIDIA-driver targets and Mesa-compatible definitions for other targets.
  - `XDG_RUNTIME_DIR` is empty, so `$XDG_RUNTIME_DIR/aperture-renderer.json` cannot be written.
  - The installed plugin is missing `modules/ApertureRenderer.qml`, `modules/common/`, or `scripts/aperture-gpu-probe.sh`. Reinstall with `rsync -a --delete aperture/ ~/.config/dms/plugins/aperture/`.
  - The child exited early; its stderr is logged under `[renderer]`. Change **Wallpaper GPU** or run `dms ipc call aperture reload` to retry.

A healthy external renderer shows `renderer: "external"`, a non-null `rendererPid`, a `rendererTarget` describing the selected card/driver, and an `aperture` layer owned by that PID. The main DMS process keeps rendering the rest of the shell on its own GPU.

If you see `vaExportSurfaceHandle failed` or `failed to get textures for frame` on an NVIDIA target, those are Qt VAAPI/NVIDIA EGL import errors. Aperture's NVIDIA renderer avoids that path by using CUDA/NVDEC (`QT_FFMPEG_DECODING_HW_DEVICE_TYPES=cuda`) and falling back to software decoding; do not force `QT_FFMPEG_DECODING_HW_DEVICE_TYPES=vaapi` for an NVIDIA target. Mesa targets use VAAPI through the Mesa EGL vendor.

## GPU preference changed or the plugin was disabled and layers remain

Aperture stops its renderer child when switching back to an in-process plan, when the target changes (it then restarts with the new environment), when all layer paths are cleared, and when the plugin/daemon is destroyed. If an old child survives a crash or manual kill, update/restart DMS:

```bash
dms restart
hyprctl layers
```

Check that only one `background` layer with `namespace: aperture` exists per screen. If two remain, an old renderer process may still be running; inspect `dms ipc call aperture status`, `hyprctl layers`, and `ps` for the owning PID.

## High CPU or memory use / video stutters

- Normal/in-process video playback inherits DMS's QtMultimedia decode settings. On single-iGPU and hybrid systems, make sure DMS's default GPU path has hardware decode enabled (for example `QT_FFMPEG_DECODING_HW_DEVICE_TYPES=vaapi` for Mesa/VAAPI). Check whether hardware decode is active (for example `QT_FFMPEG_DEBUG=1` in a manual run) and that the file uses a supported codec.
- An external renderer adds one renderer process and uses GPU memory on the selected device; its video decode uses VAAPI for Mesa targets or CUDA/NVDEC for NVIDIA targets when available. If hardware decode is unavailable or the codec is unsupported, Qt falls back to software decoding, which is CPU-heavy for 4K video. Check `[renderer]` logs and prefer supported H.264/HEVC files if needed.
- **Play Video** off pauses a layer, and hidden windows are paused automatically. Empty layer paths do not load a media player. Parallax workspace tracking is disabled when no layer uses parallax or the workspace grid is 1x1.

## Related documentation

- [Installation](installation.md)
- [Configuration](configuration.md)
- [Architecture](architecture.md)
- [IPC commands](ipc-commands.md)
