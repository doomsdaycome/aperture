# Aperture

Aperture is a Dux Modular Shell (DMS) plugin that renders static and video wallpapers in ordered, independently configured layers, with Hyprland workspace parallax. It is packaged as a single `daemon` plugin (`id: "aperture"`) with a native DMS settings page.

The repository contains one installable plugin in [`plugin/`](plugin/). Nothing in the repository root is auto-discovered as a DMS plugin; installation is a manual copy step described below.

## Features

- One full-screen wlr-layer-shell background surface per connected screen.
- Ordered multi-layer rendering: first layer at the back, last layer at the front.
- Static images and videos in the same layer stack.
- Fit modes: `cover`, `contain`, `fit_width`, `fit_height`, `original`, `stretch`.
- Per-layer scale, independent parallax toggle, pixel offset, video loop, and video play/pause.
- Hyprland workspace parallax with configurable workspace grid width/rows, animation toggle, duration, and easing.
- Native DMS settings UI for every option, including adding and removing layers.
- Canonical configuration validation through `UtilsBackground.js`: invalid JSON or invalid values fall back to defaults, unknown keys are reported, and warnings are shown in settings and logged.
- One-time import of a legacy `config.json` into DMS plugin settings on first enable.
- No external processes, network access, or extra packages required by the plugin itself.

## Repository layout

```text
.
├── plugin/                     # Installable DMS plugin folder
│   ├── plugin.json             # DMS manifest (daemon, settings, permissions)
│   ├── ApertureDaemon.qml      # Daemon surface: settings loading, legacy import, IPC, background host
│   ├── ApertureSettings.qml    # Native DMS PluginSettings UI
│   ├── config.json             # Legacy seed configuration (imported once on first enable)
│   ├── config.example.json     # Multi-layer legacy configuration example
│   ├── config.schema.json      # JSON schema for the legacy config format
│   └── modules/
│       ├── Background.qml             # Layer-shell background windows per screen
│       ├── BackgroundConfig.qml       # Per-screen validated configuration renderer
│       ├── BackgroundParallax.qml     # Hyprland workspace tracking/animation
│       ├── BackgroundLayer.qml        # Static image vs. video layer selection
│       ├── BackgroundSurface.qml      # Fit/scale/parallax/offset geometry
│       ├── BackgroundWallpaper.qml    # Static image renderer
│       ├── BackgroundLiveWallpaper.qml# QtMultimedia video renderer
│       └── utils/UtilsBackground.js   # Config schema/validation and geometry helpers
├── tests/
│   └── test_utils.qml          # Offline QML/JS tests for configuration and geometry helpers
├── LICENSE
└── README.md
```

`ApertureSettings.qml` is a native `PluginSettings` page. `ApertureDaemon.qml` is a `PluginComponent` that owns the background surfaces through `modules/Background.qml`.

## Requirements

- Dux Modular Shell `>= 2.2.0` (the plugin uses the current daemon, `PluginSettings`, `PluginComponent`, plugin data, and plugin state APIs).
- Qt 6 / Quickshell as shipped with DMS.
- QtMultimedia QML module (`QtMultimedia` / FFmpeg backend) for video wallpapers. Without it, image layers still work and video layers log a loader/playback error instead of taking down the shell.
- Hyprland for workspace parallax updates. On other compositors or without Hyprland workspace data, layers still render statically.
- `settings_read` and `settings_write` DMS permissions; both are declared in `plugin/plugin.json`.

## Manual installation

The plugin is **not installed** by this repository and is **not enabled** in any DMS configuration. To install it manually:

```bash
mkdir -p ~/.config/dms/plugins/aperture
cp -r /path/to/aperture/plugin/. ~/.config/dms/plugins/aperture/
```

In this workspace the repository itself lives under `~/.config/dms/plugins/aperture`, but `plugin.json` is inside `plugin/`, not at the repository root, so DMS does not discover it until you explicitly copy `plugin/.` into the plugin directory as shown above.

Then:

1. Restart DMS (or rescan plugins with DMS).
2. Open **DMS Settings → Plugins**, find **Aperture**, and enable it.
3. Open Aperture's settings page and set at least one layer path. A background surface is not created while all layer paths are empty, so DMS's normal wallpaper remains visible until Aperture has content.
4. Optionally set DMS's built-in wallpaper to a plain dark color or an unused image. Aperture draws on the wlr-layer-shell `Background` layer above it, but the built-in wallpaper remains active underneath.

To update, repeat the copy and reload/restart DMS. To uninstall, disable Aperture in DMS and remove `~/.config/dms/plugins/aperture/`.

## Configuration in DMS settings

Open Aperture's page in **DMS Settings → Plugins**. Settings are saved to DMS plugin data (`plugin_settings.json`) automatically; the daemon reloads after a short debounce, so changes apply without restarting DMS.

### Wallpaper layers

Layers are rendered from first (background) to last (foreground). Use **Add Layer** and **Remove Layer** (minimum one layer) to manage the stack.

| Setting | Meaning |
|---|---|
| Image or Video Path | Absolute path, `~/...` path, `file://` URL, or path relative to the plugin directory. An empty path skips that layer. Video files are detected by extension (`.mp4`, `.mkv`, `.webm`, `.mov`, etc.). |
| Fit | How the source is fitted to the screen before scale is applied: cover, contain, fit width, fit height, original size, or stretch. |
| Scale | Integer percentage from `100%` (1.0x) to `1000%` (10x). Values above 100% create overflow used by parallax. |
| Parallax | Moves this layer with workspace changes using only its rendered overflow beyond the viewport. |
| Horizontal/Vertical Offset | Final translation in viewport pixels, applied after fit, scale, and parallax. Negative moves left/up. |
| Loop Video | Restart video layers continuously. |
| Play Video | Allow video layers to play; disable to keep them paused. |

### Workspace parallax

| Setting | Meaning |
|---|---|
| Horizontal Workspaces per Row | Number of Hyprland workspaces per row (1–100). Set to 1 to keep horizontal movement centered. |
| Workspace Rows | Number of vertical workspace groups/rows (1–100). Set to 1 to keep vertical movement centered. |
| Animate Parallax | Animate between workspace positions instead of jumping. |
| Animation Duration | Transition duration in milliseconds (0–10000 in the settings UI). |
| Animation Easing | Easing curve used for parallax transitions. |

Workspace coordinates are derived from the active Hyprland workspace id and the configured grid. Movement is computed directly from workspace coordinates, so switching workspaces repeatedly cannot accumulate drift.

## Legacy `config.json` import

On first enable, if Aperture has no stored plugin data and the DMS plugin state does not mark migration as complete, the daemon reads `config.json` from the installed plugin directory (`plugin/config.json` when copied as shown above), validates it with the original `UtilsBackground.js` parser, and writes the resulting flat settings into DMS plugin data. The state flag `legacyImported` is then persisted by DMS. After that, DMS settings are the source of truth; editing `config.json` has no effect unless you explicitly re-import it or reset plugin state.

The legacy format supports both the original single-layer properties (`wallpaper.path`, `fit`, `scale`, etc.) and the ordered `wallpaper.layers` array. See `plugin/config.schema.json` and `plugin/config.example.json`. The shipped `plugin/config.json` contains this workspace's existing wallpaper configuration and will be imported on first enable. For a public distribution, replace or remove it before publishing if you do not want to include personal paths.

IPC handlers are registered under the `aperture` target while the daemon is running:

```bash
dms ipc call aperture status      # current layers, system settings, and validation errors as JSON
dms ipc call aperture reload      # re-read DMS plugin settings immediately
dms ipc call aperture importLegacy # re-import config.json into DMS settings (overwrites current values)
```

## Architecture notes

- **Plugin type:** `daemon`. A full-screen, per-monitor background surface is not a bar widget or a draggable desktop widget, so it needs a long-lived daemon component. The daemon is instantiated once by DMS and destroyed on disable/unload, which tears down its `PanelWindow`s.
- **Layer surfaces:** `modules/Background.qml` creates `PanelWindow`s with `WlrLayer.Background`, `ExclusionMode.Ignore`, `WlrKeyboardFocus.None`, namespace `aperture`, full-screen anchors, an empty input region mask for click-through, and `black` fallback color. Surfaces are only created when at least one layer has a path.
- **Settings persistence:** Flat plugin-data keys (`layerCount`, `layer_<n>_<field>`, `maxWorkspace`, etc.) let every control use official DMS settings components. Layer scale is stored as an integer percentage (`100`–`1000`) so the DMS integer slider can edit fractional scales without losing precision. The daemon reconstructs the canonical nested config and validates it through the shared JS parser.
- **Validation:** `UtilsBackground.js` remains stateless and self-contained. It validates types, ranges, enums, offsets, and unknown keys; invalid values fall back to defaults and are reported in DMS settings and logs. A UTF-8 BOM is ignored.
- **Legacy compatibility:** `config.json`, `config.example.json`, and `config.schema.json` retain the original format; existing single-layer files are normalized into a one-layer collection.
- **Optional dependency handling:** The video renderer lives in a separate `Loader` component, so a missing or incompatible `QtMultimedia` module produces a logged loader error for video layers rather than preventing the daemon or static image layers from loading. Image/video errors are logged with `[aperture]` prefixes.

## Validation and untested runtime behavior

Static validation performed locally:

- All JSON files parse and the manifest passes the official DMS `plugin.json` schema checks (required fields, patterns, component/settings paths, type, permissions).
- All QML files parse successfully with Qt 6 `qmlformat`.
- `tests/test_utils.qml` runs with `QT_QPA_PLATFORM=offscreen qml6 tests/test_utils.qml` and passes configuration defaults, validation/fallback, legacy single-layer conversion, multi-layer round-trips, settings percent conversion, unknown-key reporting, BOM handling, video extension detection, workspace coordinates, and parallax math.

Not validated in a live DMS session here (needs real runtime testing):

- Actual loading by DMS, discovery after manual copy, enable/disable lifecycle, and settings page rendering in the live theme.
- Real wlr-layer-shell map order relative to DMS's built-in wallpaper and desktop widgets, especially after monitor hotplug/recreation.
- Actual video playback, loop/pause behavior, codec support, and QtMultimedia error behavior on the target machine.
- Hyprland parallax updates on multi-monitor workspaces and workspace grid edge cases.
- Manual IPC calls through the installed DMS CLI.

Known limitations:

- Only Hyprland is supported for workspace parallax; other compositors render layers without workspace tracking.
- DMS's built-in wallpaper service is not disabled or controlled by Aperture; it continues underneath. Layer-shell surfaces on the same layer stack in map order, so if DMS recreates its background above Aperture after a monitor change, set DMS's wallpaper to a plain dark color to avoid a visible mismatch until the plugin is reloaded.
- The settings UI caps animation duration at `10000` ms to match `config.schema.json`; the legacy parser accepts up to `60000` ms.
- Very large or unsupported video files depend on the installed QtMultimedia backend and available decoders.
- Relative wallpaper paths are resolved against the installed plugin directory (`~/.config/dms/plugins/aperture` when installed as shown).

## License

MIT. See [LICENSE](LICENSE).
