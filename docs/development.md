# Development and tests

## Repository layout

Aperture separates the installable plugin package from tests and documentation:

- `plugin/`: complete DMS plugin folder copied to `~/.config/dms/plugins/aperture`. Keep `plugin/plugin.json`, its component/settings paths, QML files, JavaScript module, and JSON files together.
- `tests/`: standalone QML tests run with Qt's QML runtime.
- `docs/`: user and maintainer documentation.
- [`README.md`](../README.md): concise repository entry point.

## Local validation

Run the configuration/geometry test suite from the repository root:

```bash
QT_QPA_PLATFORM=offscreen qml6 tests/ApertureConfigurationTests.qml
```

The tests cover defaults, valid multi-layer parsing, flat plugin-data conversion and round trips, legacy single-layer conversion, validation fallback for invalid settings, content detection, UTF-8 BOM handling, unknown-key reporting, video extension detection, workspace coordinates, and parallax math. The process exits `0` when all checks pass and `1` on failure.

Parse-check QML/JavaScript files with Qt's formatter parser:

```bash
for file in $(find plugin tests -name '*.qml' -o -name '*.js'); do
    /usr/lib/qt6/bin/qmlformat --ignore-settings "$file" >/dev/null || exit 1
done
```

Validate JSON files and the plugin manifest paths with Python:

```bash
python3 - <<'PY'
import json
from pathlib import Path

plugin = Path("plugin")
manifest = json.loads((plugin / "plugin.json").read_text())
assert manifest["id"] == "aperture"
assert manifest["type"] == "daemon"
assert (plugin / manifest["component"]).is_file()
assert (plugin / manifest["settings"]).is_file()
for path in plugin.glob("*.json"):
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

## Design constraints to preserve

- Keep the plugin as one DMS daemon `PluginComponent` plus one `PluginSettings` page.
- Do not require a separate `qs -c background` process or extra wallpaper daemon.
- Preserve DMS external-manager behavior: Aperture must not rewrite user `screenPreferences`; coordinate with DMS by rendering on its own `aperture` background namespace.
- Keep layer content in one `Repeater` per screen window with `z: index`; do not create separate layer-shell surfaces or processes per layer.
- Keep plugin-data keys, IPC target/functions, plugin id, and legacy config keys compatible unless intentionally migrating them.
- Keep `ApertureConfiguration.js` stateless and importable by the tests.

## Related documentation

- [Architecture](architecture.md)
- [Configuration](configuration.md)
- [Installation](installation.md)
- [Troubleshooting](troubleshooting.md)
