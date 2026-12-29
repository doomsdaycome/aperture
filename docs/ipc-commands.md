# IPC commands

While the Aperture daemon is loaded, it registers an `IpcHandler` with target `aperture`.

| Function | Effect | Return value |
|---|---|---|
| `status` | Reports current state as JSON: `hasContent`, canonical `layers`, canonical `system`, and `errors`. | JSON string |
| `reload` | Re-reads DMS plugin data immediately and applies it. | `"reloaded <n> layer(s)"` or an error string if the plugin service is unavailable |
| `importLegacy` | Reads `plugin/ApertureLegacyConfiguration.json` from the installed plugin directory, validates it, and overwrites current DMS plugin data. | `"reading ApertureLegacyConfiguration.json"`, `"import already in progress"`, or `"plugin service unavailable"` |

## Examples

```bash
dms ipc call aperture status
dms ipc call aperture reload
dms ipc call aperture importLegacy
```

`status` example output:

```json
{
  "hasContent": true,
  "layers": [
    {
      "path": "~/Videos/Wallpapers/example.mp4",
      "fit": "cover",
      "scale": 1.1,
      "parallax": true,
      "offset": { "x": 0, "y": 0 },
      "loop": true,
      "active": true
    }
  ],
  "system": {
    "maxWorkspace": 10,
    "maxWorkspaceGroup": 2,
    "animated": true,
    "animationDuration": 700,
    "animationEasing": "OutCubic"
  },
  "errors": []
}
```

## Plugin management IPC

DMS also exposes generic plugin scan/management functions:

```bash
dms ipc call plugins status aperture
dms ipc call plugins enable aperture
dms ipc call plugins reload aperture
dms ipc call plugin-scan reload aperture
```

After files are replaced on disk, `dms restart` is the existing workflow in this repository. During normal use, `reload` on the `aperture` target reloads settings without restarting DMS.
