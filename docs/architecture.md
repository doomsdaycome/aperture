# Architecture

Aperture is a single DMS `daemon` plugin. DMS discovers `plugin.json` in the installed package, constructs the daemon `PluginComponent` inside the main DMS Quickshell process, and mounts the settings page as a `PluginSettings` component when requested.

Normally all layers render inside the main DMS Quickshell process on the default GPU. When **Wallpaper GPU** (`gpuPreference`, default `auto`) selects a primary or secondary GPU that DMS is not already using and at least one layer path is configured, the daemon starts exactly one standalone Aperture renderer process with `dms qs -p <installed-package>/modules/ApertureRenderer.qml` and target-specific environment-based GPU selection. Only the wallpaper layers move to the selected GPU; the rest of DMS remains on the default GPU. Aperture never creates per-layer processes or additional layer-shell surfaces: in both modes there is one `PanelWindow` per screen with all layers in one `Repeater`.

## Repository layout

```text
.
├── README.md
├── LICENSE
├── aperture/                                # Installable DMS plugin package (copy this folder)
│   ├── plugin.json                          # DMS manifest (daemon, settings, permissions)
│   ├── ApertureDaemon.qml                   # Daemon entry point, settings/state, IPC, renderer lifecycle
│   ├── ApertureSettings.qml                 # Native DMS PluginSettings UI
│   ├── ApertureConfigurationSchema.json     # Legacy JSON schema
│   ├── ApertureExampleConfiguration.json    # Legacy multi-layer example
│   ├── ApertureLegacyConfiguration.json     # Legacy seed imported once on first enable
│   ├── modules/
│   │   ├── ApertureBackground.qml                  # One PanelWindow per screen
│   │   ├── ApertureBackgroundConfiguration.qml     # Per-screen layer stack and parallax host
│   │   ├── ApertureBackgroundParallax.qml          # Hyprland workspace tracking/animation
│   │   ├── ApertureBackgroundLayer.qml             # Static vs. video renderer selection
│   │   ├── ApertureBackgroundSurface.qml           # Fit/scale/parallax/offset geometry
│   │   ├── ApertureBackgroundImage.qml             # Static image renderer
│   │   ├── ApertureBackgroundVideo.qml             # QtMultimedia video renderer
│   │   ├── ApertureRenderer.qml                    # Standalone preferred-GPU renderer entry point
│   │   └── shared/
│   │       ├── ApertureConfiguration.js            # Config defaults, schema, and flat-key conversion
│   │       ├── ApertureGeometry.js                 # Fit, scaling, workspace, and parallax math
│   │       └── ApertureGpu.js                      # GPU preference parsing, probe parsing, and planning
│   └── scripts/
│       └── aperture-gpu-probe.sh             # DRM/glvnd GPU inventory probe
├── docs/
│   ├── README.md
│   ├── architecture.md
│   ├── configuration.md
│   ├── development.md
│   ├── installation.md
│   ├── ipc-commands.md
│   └── troubleshooting.md
└── tests/
    └── TestApertureConfiguration.qml         # Offscreen QML/JS tests
```

`aperture/` is the entire install boundary. DMS loads `ApertureDaemon.qml` from the package root with its `modules/` directory import. The standalone renderer entry is `modules/ApertureRenderer.qml`; Quickshell uses that entry file's directory (`modules/`) as the config root, so the renderer loads the same rendering components and `common/` helpers directly. There is no `renderer/` directory, no symlink, and no duplicate copy of the common modules.

`scripts/aperture-gpu-probe.sh` emits tab-separated DRM/glvnd metadata consumed by the shared GPU planner in `ApertureGpu.js`. The pure JavaScript helpers are split by responsibility so configuration parsing, rendering geometry, and GPU selection can evolve and be tested independently.

## Runtime flow

1. DMS loads the installed `plugin.json` and instantiates the manifest component `./ApertureDaemon.qml`.
2. `ApertureDaemon` initializes against `pluginService` and `pluginId = "aperture"`.
   - If the state flag `legacyImported` is already set or any stored setting exists, it loads DMS plugin data and applies it.
   - Otherwise it reads `ApertureLegacyConfiguration.json` from the plugin package root through `FileView`, validates it with `ApertureConfiguration.parseConfig`, writes flat plugin-data keys, and saves `legacyImported = true` in DMS plugin state (`~/.local/state/dms/plugins/aperture_state.json`).
   - Later changes to plugin data trigger a 60 ms reload timer that rereads stored settings, validates them, logs warnings, and updates the canonical configuration.
3. `ApertureDaemon` runs the GPU probe once and parses DRM cards/glvnd vendors with `ApertureGpu.parseGpuProbe`. `applyPluginData` validates the flat keys through `ApertureConfiguration.settingsToConfig` and reads `gpuPreference` separately as a daemon control flag (migrating the legacy boolean `useDiscreteGpu`); it is not part of the canonical `wallpaper`/`system` configuration. `ApertureGpu.buildGpuPlan` combines the probe inventory, preference, and inherited GPU environment into an in-process or external-renderer plan. Identical canonical configurations are not reassigned, and unchanged validation errors are not logged again, so changing the GPU option or an unrelated plugin-data write does not rebuild media layers.
4. `ApertureSettings` edits the same flat plugin-data keys through DMS settings controls and recomputes validation warnings locally with the same shared configuration module.
5. **Normal/in-process mode (`gpuPreference` is `auto`, selected primary already matches DMS's inherited GPU environment, no layer content, or renderer unavailable/fallback):** `ApertureBackground` renders in-process with `renderActive: true`.
   - No surface is created while every layer path is empty.
   - With content, it creates one `PanelWindow` per target screen (`Quickshell.screens`; optional `screenNames` filter) with:
     - `WlrLayershell.layer: WlrLayer.Background`
     - `WlrLayershell.exclusionMode: ExclusionMode.Ignore`
     - `WlrLayershell.keyboardFocus: WlrKeyboardFocus.None`
     - `WlrLayershell.namespace: "aperture"`
     - full-screen anchors, `focusable: false`, black fallback color
     - an empty `Region` input mask so pointer and keyboard input pass through to windows and the desktop underneath
6. **Separate renderer mode (`gpuPreference` is `primary` or `secondary`, plan mode is `external`, and content exists):**
   - `ApertureGpu.buildGpuPlan` selects the boot VGA GPU for `primary` and the first other DRM card for `secondary`. It returns an in-process plan with an error for unavailable selections (no GPU info, `secondary` on a single GPU, or no matching glvnd EGL vendor), and falls back rather than spawning a broken renderer. A `primary` selection stays in-process when the inherited DMS environment already targets it (no conflicting offload variables and matching/absent EGL vendor pin).
   - For an external plan, the daemon writes the canonical JSON configuration atomically to `$XDG_RUNTIME_DIR/aperture-renderer.json` through a `FileView` writer, skipping writes when the serialized text is unchanged.
   - It marks the external renderer active before spawning the child. The in-process `ApertureBackground` receives `renderActive: false`, removing its surfaces and stopping in-process media playback before the child maps any surface, so there is never a second active Aperture layer.
   - `Process` launches `[DMS_EXECUTABLE or "dms", "qs", "-p", <installed-package>/modules/ApertureRenderer.qml]` with inherited environment plus plan-specific overrides and `APERTURE_RENDERER_CONFIG=<renderer config path>`.
   - Target-specific overrides from `ApertureGpu.buildGpuEnvironment`:
     - Mesa-backed target: `DRI_PRIME=pci-<target PCI>`, detected Mesa-compatible `__EGL_VENDOR_LIBRARY_FILENAMES`, NVIDIA offload variables cleared, `QT_FFMPEG_DECODING_HW_DEVICE_TYPES=vaapi`, `QT_FFMPEG_ENCODING_HW_DEVICE_TYPES=` (empty).
     - NVIDIA proprietary-driver target: `__NV_PRIME_RENDER_OFFLOAD=1`, `__GLX_VENDOR_LIBRARY_NAME=nvidia`, `__VK_LAYER_NV_optimus=NVIDIA_only`, detected NVIDIA `__EGL_VENDOR_LIBRARY_FILENAMES`, `DRI_PRIME` cleared, `QT_FFMPEG_DECODING_HW_DEVICE_TYPES=cuda`, `QT_FFMPEG_ENCODING_HW_DEVICE_TYPES=` (empty).
   - The EGL vendor override is required because the main DMS process may pin a different EGL vendor file; without overriding it, EGL can ignore PRIME/DRI_PRIME selection and stay on the default GPU.
   - `modules/ApertureRenderer.qml` is a standalone Quickshell `ShellRoot`. It watches `APERTURE_RENDERER_CONFIG`, reloads on atomic file replacement, parses it with the shared `ApertureConfiguration.parseConfig`, deduplicates identical text, and renders `ApertureBackground` in the renderer process. Because the renderer's config root is `modules/` and the rendering components still resolve their package root with `../`, relative layer paths use the same base-directory resolution as the in-process renderer; no extra plugin-path environment variable is needed.
   - Settings changes while the renderer is running rewrite the config file and hot reload in the renderer; changing the GPU target stops and restarts the child with the new plan. Other config edits do not restart it.
   - If the config cannot be written, the child fails to start (2 second start guard), or the child exits unexpectedly while not being stopped, the daemon logs a warning, marks `in-process-fallback`, and exposes the in-process renderer again. `status` reports the GPU preference/target, renderer state, PID, and failure reason. Changing the GPU preference or running `reload` retries the external renderer.
   - Switching back to an in-process plan, clearing all layer content, or destroying the daemon sets the child process `running` to false. The in-process renderer stays disabled while `_rendererStopping` is true, then resumes only after the child exits, preventing duplicate layers during the handoff. Quickshell terminates the child when the daemon is destroyed; the daemon also resets the cached config text on exit so the next start rewrites a deleted runtime config file.
7. Each screen's `ApertureBackgroundConfiguration` hosts `ApertureBackgroundParallax` and one `Repeater`. The model is the layer count; each `ApertureBackgroundLayer` reads its layer object through a binding and sets `z: index`, so layers paint in configured order. Using a count model preserves delegates and media instances during slider edits instead of recreating them for every configuration change.
8. `ApertureBackgroundLayer` uses a `Loader` to choose `ApertureBackgroundImage` or `ApertureBackgroundVideo` based on the path extension. Empty paths do not load a renderer. The video renderer file imports `QtMultimedia` separately so a missing multimedia module fails the video loader (and logs an `[aperture]` warning) instead of preventing the daemon or image layers from loading.
9. `ApertureBackgroundSurface` computes geometry from source size, viewport size, fit, scale, overflow, parallax progress, and offset using `ApertureGeometry.js`. Image and video renderers only position and size their content to the resulting rectangle.
10. `ApertureBackgroundParallax` reads the active workspace of the screen's Hyprland monitor, derives horizontal/vertical progress from the configured grid, and animates both values with shared `Behavior` animations. Each layer independently applies that progress within its own overflow.

## Performance behavior

- Canonical configuration and validation-error signatures are deduplicated in the daemon, preventing redundant config propagation and layer binding churn on unrelated plugin-data writes.
- In separate renderer mode the in-process surface tree is deactivated, so video decoding and image rendering happen only once, in the renderer process; the whole stack is never rendered on both GPUs simultaneously.
- Selecting `primary` when DMS already uses that GPU stays in-process, so single-iGPU and hybrid systems do not pay for a second scene graph or lose DMS's hardware decode environment. On Mesa/iGPU systems the in-process renderer inherits DMS's QtMultimedia environment (for example VAAPI when `QT_FFMPEG_DECODING_HW_DEVICE_TYPES=vaapi`), keeping 4K video decode on the GPU instead of CPU.
- `ApertureBackgroundConfiguration.parallaxActive` disables workspace tracking and parallax animation when the grid has a single row and column or no configured layer uses parallax. `ApertureBackgroundParallax` ignores workspace updates while inactive and skips updates when the workspace id is unchanged.
- Video playback is paused when a layer's **Play Video** toggle is off or its window is not visible; empty layer paths unload their `Loader` entirely. `MediaPlayer` is created with `autoPlay: false` and synchronized explicitly.
- Static images decode asynchronously without the global pixmap cache.
- The standalone renderer uses `QSG_RENDER_LOOP=threaded` and `QT_MEDIA_BACKEND=ffmpeg`. Video decoding follows the target environment: Mesa targets request VAAPI, while NVIDIA targets request CUDA/NVDEC through Qt's FFmpeg backend; both fall back to software decode when unavailable. Qt's VAAPI path is intentionally not used on NVIDIA targets: frames exported by `libva-nvidia-driver` can fail Qt's VAAPI EGL import (`vaExportSurfaceHandle failed` / `failed to get textures for frame`) and produce black video plus log spam. In normal in-process mode the renderer inherits DMS's own QtMultimedia environment, so hardware decode there follows the default GPU/DMS setup.

## Layering and DMS external-manager integration

Aperture draws on the wlr-layer-shell `Background` layer and does not create its own wallpaper manager process or modify DMS wallpaper settings. When a separate renderer is active, the only extra process is that single Aperture renderer; it owns the `aperture` surfaces instead of the main DMS process. There is still one `aperture` background surface per screen.

DMS's built-in `WallpaperBackground` draws its own `Background`-layer windows for screens returned by `SettingsData.getFilteredScreens("wallpaper")`. When DMS's **Use external manager** toggle is enabled, DMS writes `screenPreferences.wallpaper = []`; `getFilteredScreens("wallpaper")` returns `[]` for that value, so no built-in wallpaper windows are created and Aperture's `aperture` namespace surfaces are the only background layer from DMS.

This external-manager setting is user-managed DMS configuration. Installing or updating Aperture leaves `screenPreferences` untouched. If it is not enabled, both DMS wallpaper windows and Aperture surfaces can exist on the same layer; compositor map order decides which is visible, and DMS windows recreated after output changes can end up above Aperture. Also note that DMS hosts its desktop right-click menu on its wallpaper window, so external-manager mode can remove that menu on empty desktop areas while Aperture's click-through surface is active.

## Settings and validation

The modules under `modules/common/` are stateless (`.pragma library`) and used by the daemon, settings page, renderer, and tests:

- `ApertureConfiguration.js` provides defaults and fresh copies for layers, wallpaper, system, and full config; `settingsToConfig` / `configToSettings` conversion between flat plugin-data keys and canonical nested config; legacy JSON parsing and validation (`parseConfig`, `normalizeConfig`) with unknown-key reporting and default fallback; path/URL resolution; and video extension detection.
- `ApertureGeometry.js` provides fit/scale/offset geometry and workspace/parallax math.
- `ApertureGpu.js` provides GPU probe parsing (`parseGpuProbe`), preference normalization/migration, and environment/target planning (`buildGpuPlan`).

Layer scale is stored in plugin data as an integer percent (`100`–`1000`) so the DMS integer slider can represent fractional scales without losing decimal precision; conversion to the legacy ratio (`1`–`10`) happens in `settingsToConfig`.

`gpuPreference` is stored in the same flat DMS plugin data but is read separately by `ApertureDaemon`; `settingsToConfig` ignores it and `configToSettings` never writes it. The legacy `useDiscreteGpu` boolean remains recognized and is migrated to `gpuPreference` (`true` -> `secondary`). Legacy import writes only canonical settings, so it does not overwrite the user's GPU choice.

## Runtime identifiers and integration contracts

The following identifiers are part of the DMS/plugin integration and are intentionally stable:

- Manifest id `aperture`, daemon component `./ApertureDaemon.qml`, settings component `./ApertureSettings.qml`
- IPC target `aperture` with functions `status`, `reload`, `importLegacy`
- Plugin data keys `layerCount`, `maxWorkspace`, `maxWorkspaceGroup`, `animated`, `animationDuration`, `animationEasing`, `gpuPreference` (legacy alias `useDiscreteGpu`), and `layer_<n>_*`
- Plugin state key `legacyImported`
- Layer-shell namespace `aperture`
- Legacy JSON keys under `wallpaper` and `system`
- Runtime config path `$XDG_RUNTIME_DIR/aperture-renderer.json`
- Package entry points `aperture/ApertureDaemon.qml`, `aperture/ApertureSettings.qml`, `aperture/modules/ApertureRenderer.qml`, and GPU probe script `aperture/scripts/aperture-gpu-probe.sh`

## Related documentation

- [Configuration](configuration.md)
- [IPC commands](ipc-commands.md)
- [Development and tests](development.md)
- [Troubleshooting](troubleshooting.md)
