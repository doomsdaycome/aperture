# Configuration

Configuration lives in DMS plugin data and is edited through Aperture's native settings page. The daemon validates stored settings with [`aperture/modules/common/ApertureConfiguration.js`](../aperture/modules/common/ApertureConfiguration.js) and passes the normalized configuration to the renderer.

Open **DMS Settings → Plugins → Aperture**. Changes are saved to DMS plugin settings (`~/.config/dms/plugin_settings.json`); the daemon reloads automatically after a short debounce. Invalid values fall back to defaults, appear as warnings in the settings page, and are logged.

## Graphics and performance

The settings page includes a **Graphics** section.

| Setting | Key | Default | Meaning |
|---|---|---|---|
| Wallpaper GPU (`Automatic`, `Primary GPU`, `Secondary GPU`) | `gpuPreference` | `auto` | `auto` renders inside DMS on its default GPU; `primary` selects the boot/default DRM GPU; `secondary` selects another detected GPU, which is usually the dedicated GPU on hybrid laptops. |

**Automatic** preserves the original in-process behavior: layers render inside the main DMS Quickshell process and inherit DMS's media/decode environment. On a single-iGPU system, or when the selected primary GPU is already the one DMS uses, no extra process is started. Video layers then use DMS's QtMultimedia decode setup (for example VAAPI on Mesa/iGPU when `QT_FFMPEG_DECODING_HW_DEVICE_TYPES=vaapi` is set).

When an explicit GPU choice is not already satisfied by DMS's inherited environment and at least one layer path is set:

- The daemon reads DRM GPU metadata from `/sys/class/drm/card*/device` and installed glvnd EGL vendor definitions through [`aperture/scripts/aperture-gpu-probe.sh`](../aperture/scripts/aperture-gpu-probe.sh). It does not hardcode GPU identifiers or EGL vendor file paths. The boot VGA card is the **primary** GPU; the first other DRM card is **secondary**.
- It writes the validated configuration to `$XDG_RUNTIME_DIR/aperture-renderer.json` and starts one standalone Aperture renderer with `dms qs -p <installed-package>/modules/ApertureRenderer.qml`.
- The child receives environment-based GPU selection for the chosen target:
  - Mesa-backed targets (including open drivers): `DRI_PRIME=pci-...` for the target PCI address, `__EGL_VENDOR_LIBRARY_FILENAMES` set to the detected Mesa-compatible glvnd vendor file, NVIDIA offload variables cleared, and `QT_FFMPEG_DECODING_HW_DEVICE_TYPES=vaapi`.
  - NVIDIA proprietary-driver targets: `__NV_PRIME_RENDER_OFFLOAD=1`, `__GLX_VENDOR_LIBRARY_NAME=nvidia`, `__VK_LAYER_NV_optimus=NVIDIA_only`, `__EGL_VENDOR_LIBRARY_FILENAMES` set to the detected NVIDIA glvnd vendor file, `DRI_PRIME` cleared, and `QT_FFMPEG_DECODING_HW_DEVICE_TYPES=cuda`. The EGL vendor override is required because DMS may pin its own process to a Mesa-only EGL vendor file, which would otherwise keep EGL on the default GPU despite PRIME variables.
  - `QT_FFMPEG_ENCODING_HW_DEVICE_TYPES` is cleared.
- Quickshell has no per-window GPU selector, so Aperture uses one dedicated renderer process plus these environment controls rather than changing global environment variables or DMS's GPU. The rest of DMS remains on its default GPU, and the in-process Aperture surfaces are removed before the child starts so only one Aperture surface set exists per screen.
- Video decoding follows the selected target when its driver exposes the configured hardware decode path and falls back to software decoding otherwise. On the NVIDIA renderer, Qt's VAAPI EGL import path is intentionally not used because `libva-nvidia-driver` frames can fail that import and produce black video plus repeated EGL errors.
- Changing any Aperture layer/parallax setting while the renderer is active updates the runtime config file and reloads the renderer without restarting its process.
- If the choice is unavailable (for example `secondary` on a single-GPU system, missing GPU information, or missing glvnd EGL vendor definitions), the renderer cannot be written/started, or it exits unexpectedly, Aperture logs a warning and falls back to the in-process renderer. `dms ipc call aperture status` reports `renderer: "in-process-fallback"` and `rendererError`. Change the GPU preference or run `dms ipc call aperture reload` to retry. When all layer paths are empty, no renderer is started even if an explicit GPU is selected.
- Choosing a different GPU, switching back to **Automatic**, disabling the plugin, or destroying the daemon stops the renderer process; the in-process renderer resumes only after the child exits, avoiding duplicate layers.

Performance optimizations active in both modes include deduplicating identical configuration updates and repeated validation warnings, disabling parallax workspace tracking when no layer uses parallax or the workspace grid is 1x1, skipping unchanged workspace updates, pausing video layers when **Play Video** is off or the window is hidden, and not instantiating media for empty layer paths. Static images load asynchronously without the shared pixmap cache. The standalone renderer uses a threaded scene graph (`QSG_RENDER_LOOP=threaded`) and one renderer process for all screens. Keeping the primary/integrated choice in-process when DMS already uses it avoids a second scene graph and preserves hardware decode on single-iGPU and hybrid systems.

## Wallpaper layers

Layers are rendered in order from first (background) to last (foreground); the last layer paints on top. Use **Add Layer** and **Remove Layer** to manage the stack. At least one layer remains.

| Setting | Key pattern | Meaning |
|---|---|---|
| Image or Video Path | `layer_<n>_path` | Absolute path, `~/...`, `file://` URL, or path relative to the installed plugin directory. An empty path skips the layer. Video files are detected by extension. |
| Fit | `layer_<n>_fit` | `cover`, `contain`, `fit_width`, `fit_height`, `original`, or `stretch`. Applied before scale. |
| Scale | `layer_<n>_scale` | Integer percentage from `100` (1.0x) to `1000` (10x). Stored as percent so DMS sliders can edit fractional legacy scales. |
| Parallax | `layer_<n>_parallax` | Moves only this layer with workspace changes, bounded by this layer's actual overflow. |
| Horizontal Offset | `layer_<n>_offsetX` | Final translation in viewport pixels applied after fit, scale, and parallax. Negative moves left. |
| Vertical Offset | `layer_<n>_offsetY` | Final vertical translation in viewport pixels. Negative moves up. |
| Loop Video | `layer_<n>_loop` | Restart a video layer continuously. |
| Play Video | `layer_<n>_active` | Allow a video layer to play; disable to keep it paused. |

Video extensions recognized by `isVideoPath`: `mp4`, `m4v`, `mkv`, `webm`, `mov`, `avi`, `ogv`, `ogg`, `flv`, `wmv`, `mpg`, `mpeg`, `ts`, `m2ts`, `3gp` (case-insensitive; query strings and fragments are ignored).

## Workspace parallax

| Setting | Key | Meaning |
|---|---|---|
| Workspaces per Row | `maxWorkspace` | Hyprland workspace grid width, 1–100. `1` centers layers horizontally. |
| Workspace Rows | `maxWorkspaceGroup` | Vertical workspace groups/rows, 1–100. `1` centers layers vertically. |
| Animate Parallax | `animated` | Animate between workspace positions instead of jumping. |
| Animation Duration | `animationDuration` | Transition duration in milliseconds; settings slider allows `0`–`10000`, legacy parser allows up to `60000`. |
| Animation Easing | `animationEasing` | Qt easing curve name. Default `OutCubic`. |

Workspace coordinates are derived from the active Hyprland workspace id and the configured grid:

```text
horizontal = (workspaceId - 1) % maxWorkspace
vertical   = min(floor((workspaceId - 1) / maxWorkspace), maxWorkspaceGroup - 1)
```

The layer receives normalized progress along each axis and moves within its own rendered overflow. Positions are recomputed from the current workspace rather than accumulated, so repeated workspace switches do not drift.

## Geometry pipeline

For each layer, rendering applies these stages in order:

1. Fit the source into the screen using `fit`.
2. Scale the fitted dimensions by the layer `scale`.
3. Center the rendered media in the screen.
4. Apply parallax movement limited to half the rendered overflow on each side of center.
5. Apply the final viewport `offset`.

## Stored settings

The settings page writes flat keys into `plugin_settings.json` under the `aperture` object:

- `layerCount`
- `maxWorkspace`, `maxWorkspaceGroup`, `animated`, `animationDuration`, `animationEasing`
- `gpuPreference`
- `layer_<n>_path`, `layer_<n>_fit`, `layer_<n>_scale`, `layer_<n>_parallax`, `layer_<n>_offsetX`, `layer_<n>_offsetY`, `layer_<n>_loop`, `layer_<n>_active`

The daemon reconstructs the canonical nested configuration from these keys and validates it through the shared parser. `gpuPreference` is read separately as a daemon control flag; it is not part of the canonical `wallpaper`/`system` configuration, is not emitted by `configToSettings`, and is left untouched by legacy import. The earlier boolean `useDiscreteGpu` key is still recognized (`true` maps to `secondary`) and is migrated to `gpuPreference` when first loaded, so existing settings keep working. `status` IPC output exposes the canonical configuration, validation errors, GPU plan/target, and renderer state.

## Legacy JSON format

The legacy format is preserved for import and schema validation:

- [`aperture/ApertureLegacyConfiguration.json`](../aperture/ApertureLegacyConfiguration.json): automatically imported once on first enable when no stored settings exist.
- [`aperture/ApertureExampleConfiguration.json`](../aperture/ApertureExampleConfiguration.json): multi-layer example.
- [`aperture/ApertureConfigurationSchema.json`](../aperture/ApertureConfigurationSchema.json): JSON Schema describing legacy format keys, ranges, and defaults.

The legacy schema keeps the original `wallpaper` and `system` keys. It supports both the single-layer properties (`wallpaper.path`, `fit`, `scale`, `parallax`, `offset`, `loop`, `active`) and an ordered `wallpaper.layers` array. A non-empty `layers` array replaces the top-level single-layer fields; an omitted or empty `layers` array uses the top-level fields as one layer. Layer scale in legacy JSON is a ratio from `1` to `10`.

Validation behavior:

- Invalid JSON or non-object roots return defaults and report an error.
- Invalid types, out-of-range numbers, invalid enum values, and unknown keys are reported; invalid values fall back to defaults.
- A UTF-8 BOM is ignored.
- Empty or missing input yields defaults without error.

To re-import the legacy file and overwrite current DMS settings, use `dms ipc call aperture importLegacy`. See [IPC commands](ipc-commands.md).

## Related documentation

- [Installation](installation.md)
- [Architecture](architecture.md)
- [Troubleshooting](troubleshooting.md)
