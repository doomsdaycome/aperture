# Configuration

Configuration lives in DMS plugin data and is edited through Aperture's native settings page. The daemon validates stored settings with [`plugin/modules/ApertureConfiguration.js`](../plugin/modules/ApertureConfiguration.js) and passes the normalized configuration to the renderer.

Open **DMS Settings → Plugins → Aperture**. Changes are saved to DMS plugin settings (`~/.config/dms/plugin_settings.json`); the daemon reloads automatically after a short debounce. Invalid values fall back to defaults, appear as warnings in the settings page, and are logged.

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
| Horizontal Workspaces per Row | `maxWorkspace` | Hyprland workspace grid width, 1–100. `1` centers layers horizontally. |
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
- `layer_<n>_path`, `layer_<n>_fit`, `layer_<n>_scale`, `layer_<n>_parallax`, `layer_<n>_offsetX`, `layer_<n>_offsetY`, `layer_<n>_loop`, `layer_<n>_active`

The daemon reconstructs the canonical nested configuration from these keys and validates it through the shared parser. `status` IPC output exposes the canonical configuration and any validation errors.

## Legacy JSON format

The legacy format is preserved for import and schema validation:

- [`plugin/ApertureLegacyConfiguration.json`](../plugin/ApertureLegacyConfiguration.json): automatically imported once on first enable when no stored settings exist.
- [`plugin/ApertureExampleConfiguration.json`](../plugin/ApertureExampleConfiguration.json): multi-layer example.
- [`plugin/ApertureConfigurationSchema.json`](../plugin/ApertureConfigurationSchema.json): JSON Schema describing legacy format keys, ranges, and defaults.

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
