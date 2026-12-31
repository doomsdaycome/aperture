# Development and tests

## Repository layout

Aperture separates the installable plugin package from tests and documentation:

- `aperture/`: complete DMS plugin package copied to `~/.config/dms/plugins/aperture`. It contains `plugin.json`, its component/settings paths, the `modules/ApertureRenderer.qml` entry point, QML files, JSON files, `scripts/aperture-gpu-probe.sh`, and the `modules/common/` JavaScript helpers. Keep this folder self-contained; it is the install boundary.
- `tests/`: standalone QML tests run with Qt's QML runtime.
- `docs/`: user and maintainer documentation.
- [`README.md`](../README.md): concise repository entry point.

## Local validation

Run the configuration/geometry/GPU test suite from the repository root:

```bash
QT_QPA_PLATFORM=offscreen qml6 tests/TestApertureConfiguration.qml
```

The tests cover defaults, valid multi-layer parsing, flat plugin-data conversion and round trips, GPU settings staying out of the canonical config, preference normalization/migration, GPU probe parsing, in-process/external GPU plan selection (single GPU, hybrid Mesa/NVIDIA, missing EGL/GPU fallback), lossless renderer config serialization, legacy single-layer conversion, validation fallback for invalid settings, content detection, UTF-8 BOM handling, unknown-key reporting, video extension detection, workspace coordinates, and parallax math. The process exits `0` when all checks pass and `1` on failure.

Parse-check QML/JavaScript files with Qt's formatter parser:

```bash
for file in $(find aperture tests -name '*.qml' -o -name '*.js'); do
    /usr/lib/qt6/bin/qmlformat --ignore-settings "$file" >/dev/null || exit 1
done
```

Validate JSON files, manifest paths, package entry points, and the absence of symlinks with Python:

```bash
python3 - <<'PY'
import json
from pathlib import Path

package = Path("aperture")
manifest = json.loads((package / "plugin.json").read_text())
assert manifest["id"] == "aperture"
assert manifest["type"] == "daemon"
assert (package / manifest["component"]).is_file()
assert (package / manifest["settings"]).is_file()
assert (package / "modules" / "ApertureRenderer.qml").is_file()
assert (package / "scripts" / "aperture-gpu-probe.sh").is_file()
for name in ("ApertureConfiguration.js", "ApertureGeometry.js", "ApertureGpu.js"):
    assert (package / "modules" / "common" / name).is_file()
assert not (package / "renderer").exists()
assert not [path for path in package.rglob("*") if path.is_symlink()]
for path in package.glob("*.json"):
    json.loads(path.read_text())
    print("ok", path)
PY
```

`qmllint` can additionally check QML files, but DMS runtime imports (`qs.*`, `Quickshell.*`) are only available in the DMS runtime or its type stubs. Use it for syntax/type issues on individual files when those imports resolve, or rely on `qmlformat` plus a live DMS load check.

## Live load check

After installing into `~/.config/dms/plugins/aperture` (see [Installation](installation.md)):

```bash
dms plugins list
dms ipc call plugins status aperture
dms ipc call aperture status
```

Then inspect DMS logs for plugin/component errors and `[aperture]` messages, check `hyprctl layers` for a single `aperture` background surface per screen, and verify wallpaper rendering and workspace parallax on the active session.

For a separate GPU renderer:

1. Confirm the probe output matches the machine with `sh aperture/scripts/aperture-gpu-probe.sh`. Select the desired **Wallpaper GPU** in Aperture settings (or set `gpuPreference` in `plugin_settings.json` and restart DMS). The legacy `useDiscreteGpu` boolean is migrated to `gpuPreference` (`true` -> `secondary`).
2. When the choice requires a separate process, confirm `aperture status` reports `renderer: "external"` (or `"stopping"` during a handoff) and a non-null `rendererPid`. `hyprctl layers` shows exactly one `aperture` background surface per screen owned by that PID.
3. With `QSG_INFO=1` in a manual renderer run, verify that `OpenGL VENDOR`/`OpenGL RENDERER` matches the selected target. Mesa targets should select the target GPU through `DRI_PRIME` and decode through VAAPI when available; NVIDIA targets should select NVIDIA through PRIME/glvnd and decode through CUDA/NVDEC, without `vaExportSurfaceHandle`/`failed to get textures` warnings.
4. Choosing **Automatic** (or a primary GPU already used by DMS) should return to `renderer: "in-process"`, with no extra child process and the main DMS process owning the layer(s).
5. Verify that changing the GPU preference stops/restarts the child with the new environment, that **Reload** retries a failed renderer, and that disabling the plugin or clearing all paths exits the child.
6. On a single-GPU system, verify `secondary` reports `in-process-fallback` with a clear `rendererError` while still rendering in-process, and `auto`/`primary` stay in-process without errors.

## Design constraints to preserve

- Keep the plugin as one DMS daemon `PluginComponent` plus one `PluginSettings` page.
- Do not require a separate `qs -c background` process or per-layer helper processes. Preferred-GPU rendering intentionally uses at most one dedicated Aperture renderer process for all screens/layers when DMS is not already using the chosen GPU, and the daemon must remove its in-process surfaces before the child renders so surfaces never duplicate.
- Preserve DMS external-manager behavior: Aperture must not rewrite user `screenPreferences`; coordinate with DMS by rendering on its own `aperture` background namespace.
- Keep layer content in one `Repeater` per screen window with `z: index`; do not create separate layer-shell surfaces per layer.
- Keep plugin-data keys, IPC target/functions, plugin id, renderer config path contract, and legacy config keys compatible unless intentionally migrating them. `gpuPreference` (with legacy alias `useDiscreteGpu`) is an additive flat plugin-data key and stays outside the canonical renderer configuration.
- Keep the package self-contained with `ApertureRenderer.qml` under `modules/` and one authoritative copy of shared code under `modules/`; do not add symlinks or duplicate shared modules.
- Keep the shared JavaScript modules stateless and importable by the tests.

## Related documentation

- [Architecture](architecture.md)
- [Configuration](configuration.md)
- [Installation](installation.md)
- [Troubleshooting](troubleshooting.md)
