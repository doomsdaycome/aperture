# Architecture

Aperture is a single DMS `daemon` plugin. DMS discovers `plugin/plugin.json`, constructs the daemon `PluginComponent` inside the main DMS Quickshell process, and mounts the settings page as a `PluginSettings` component when requested.

Aperture does not spawn a separate Quickshell instance, a `qs -c background` process, or external wallpaper helper processes. All layers render on the plugin daemon's surface per screen.

## Repository layout

```text
.
├── README.md
├── LICENSE
├── docs/
│   ├── README.md
│   ├── architecture.md
│   ├── configuration.md
│   ├── development.md
│   ├── installation.md
│   ├── ipc-commands.md
│   └── troubleshooting.md
├── plugin/
│   ├── plugin.json                         # DMS manifest (daemon, settings, permissions)
│   ├── ApertureDaemon.qml                  # Daemon entry point, settings/state, IPC, background host
│   ├── ApertureSettings.qml                # Native DMS PluginSettings UI
│   ├── ApertureConfigurationSchema.json    # Legacy JSON schema
│   ├── ApertureExampleConfiguration.json   # Legacy multi-layer example
│   ├── ApertureLegacyConfiguration.json    # Legacy seed imported once on first enable
│   └── modules/
│       ├── ApertureBackground.qml                  # One PanelWindow per screen
│       ├── ApertureBackgroundConfiguration.qml     # Per-screen layer stack and parallax host
│       ├── ApertureBackgroundParallax.qml          # Hyprland workspace tracking/animation
│       ├── ApertureBackgroundLayer.qml             # Static vs. video renderer selection
│       ├── ApertureBackgroundSurface.qml           # Fit/scale/parallax/offset geometry
│       ├── ApertureBackgroundImage.qml             # Static image renderer
│       ├── ApertureBackgroundVideo.qml             # QtMultimedia video renderer
│       └── ApertureConfiguration.js                # Stateless config/geometry helpers
└── tests/
    └── ApertureConfigurationTests.qml              # Offscreen QML/JS tests
```

## Runtime flow

1. DMS loads `plugin/plugin.json` and invokes `_createDaemonInstance()` for the manifest component `./ApertureDaemon.qml`.
2. `ApertureDaemon` initializes against `pluginService` and `pluginId = "aperture"`.
   - If the state flag `legacyImported` is already set or any stored setting exists, it loads DMS plugin data and applies it.
   - Otherwise it reads `ApertureLegacyConfiguration.json` from the plugin directory through `FileView`, validates it with `ApertureConfiguration.parseConfig`, writes flat plugin-data keys, and saves `legacyImported = true` in DMS plugin state (`~/.local/state/dms/plugins/aperture_state.json`).
   - Later changes to plugin data trigger a 60 ms reload timer that rereads stored settings, validates them, logs warnings, and passes the canonical configuration to `ApertureBackground`.
3. `ApertureSettings` edits the same flat plugin-data keys through DMS settings controls and recomputes validation warnings locally with the same shared JS parser.
4. `ApertureBackground` creates no surface while every layer path is empty. When content exists, it creates one `PanelWindow` per target screen (`Quickshell.screens`; optional `screenNames` filter) with:
   - `WlrLayershell.layer: WlrLayer.Background`
   - `WlrLayershell.exclusionMode: ExclusionMode.Ignore`
   - `WlrLayershell.keyboardFocus: WlrKeyboardFocus.None`
   - `WlrLayershell.namespace: "aperture"`
   - full-screen anchors, `focusable: false`, black fallback color
   - an empty `Region` input mask so pointer and keyboard input pass through to windows and the desktop underneath
5. Each screen's `ApertureBackgroundConfiguration` hosts `ApertureBackgroundParallax` and one `Repeater`. The model is the layer count; each `ApertureBackgroundLayer` reads its layer object through a binding and sets `z: index`, so layers paint in configured order. Using a count model preserves delegates and media instances during slider edits instead of recreating them for every configuration change.
6. `ApertureBackgroundLayer` uses a `Loader` to choose `ApertureBackgroundImage` or `ApertureBackgroundVideo` based on the path extension. Empty paths do not load a renderer. The video renderer file imports `QtMultimedia` separately so a missing multimedia module fails the video loader (and logs an `[aperture]` warning) instead of preventing the daemon or image layers from loading.
7. `ApertureBackgroundSurface` computes geometry from source size, viewport size, fit, scale, overflow, parallax progress, and offset. Image and video renderers only position and size their content to the resulting rectangle.
8. `ApertureBackgroundParallax` reads the active workspace of the screen's Hyprland monitor, derives horizontal/vertical progress from the configured grid, and animates both values with shared `Behavior` animations. Each layer independently applies that progress within its own overflow.

## Layering and DMS external-manager integration

Aperture draws on the wlr-layer-shell `Background` layer and does not create its own wallpaper manager process or modify DMS wallpaper settings.

DMS's built-in `WallpaperBackground` draws its own `Background`-layer windows for screens returned by `SettingsData.getFilteredScreens("wallpaper")`. When DMS's **Use external manager** toggle is enabled, DMS writes `screenPreferences.wallpaper = []`; `getFilteredScreens("wallpaper")` returns `[]` for that value, so no built-in wallpaper windows are created and Aperture's `aperture` namespace surfaces are the only background layer from DMS.

This external-manager setting is user-managed DMS configuration. Installing or updating Aperture leaves `screenPreferences` untouched. If it is not enabled, both DMS wallpaper windows and Aperture surfaces can exist on the same layer; compositor map order decides which is visible, and DMS windows recreated after output changes can end up above Aperture. Also note that DMS hosts its desktop right-click menu on its wallpaper window, so external-manager mode can remove that menu on empty desktop areas while Aperture's click-through surface is active.

## Settings and validation

`ApertureConfiguration.js` is stateless (`.pragma library`) and shared by the daemon, settings page, and tests. It provides:

- defaults and fresh copies for layers, wallpaper, system, and full config
- `settingsToConfig` / `configToSettings` conversion between flat plugin-data keys and canonical nested config
- legacy JSON parsing and validation (`parseConfig`, `normalizeConfig`) with unknown-key reporting and default fallback
- path/URL resolution, video extension detection
- fit/scale/offset geometry and workspace/parallax math

Layer scale is stored in plugin data as an integer percent (`100`–`1000`) so the DMS integer slider can represent fractional scales without losing decimal precision; conversion to the legacy ratio (`1`–`10`) happens in `settingsToConfig`.

## Runtime identifiers and integration contracts

The following identifiers are part of the DMS/plugin integration and are intentionally stable:

- Manifest id `aperture`, daemon component `./ApertureDaemon.qml`, settings component `./ApertureSettings.qml`
- IPC target `aperture` with functions `status`, `reload`, `importLegacy`
- Plugin data keys `layerCount`, `maxWorkspace`, `maxWorkspaceGroup`, `animated`, `animationDuration`, `animationEasing`, and `layer_<n>_*`
- Plugin state key `legacyImported`
- Layer-shell namespace `aperture`
- Legacy JSON keys under `wallpaper` and `system`

## Related documentation

- [Configuration](configuration.md)
- [IPC commands](ipc-commands.md)
- [Development and tests](development.md)
- [Troubleshooting](troubleshooting.md)
