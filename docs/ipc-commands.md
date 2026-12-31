# IPC commands

While the Aperture daemon is loaded, it registers an `IpcHandler` with target `aperture`.

| Function | Effect | Return value |
|---|---|---|
| `status` | Reports current state as JSON: content flag, canonical `layers`, canonical `system`, validation `errors`, GPU preference/target, and renderer state. | JSON string |
| `reload` | Re-reads DMS plugin data immediately, applies configuration/GPU changes, and syncs the renderer process. | `"reloaded <n> layer(s)"` or an error string if the plugin service is unavailable |
| `importLegacy` | Reads `ApertureLegacyConfiguration.json` from the installed plugin package root, validates it, and overwrites current canonical DMS plugin data. Leaves GPU preference settings (`gpuPreference`/legacy `useDiscreteGpu`) and `legacyImported` untouched. | `"reading ApertureLegacyConfiguration.json"`, `"import already in progress"`, or `"plugin service unavailable"` |

## `status` fields

| Field | Meaning |
|---|---|
| `hasContent` | `true` when at least one normalized layer has a non-empty path. |
| `layers` | Canonical validated layer array (`path`, `fit`, `scale`, `parallax`, `offset`, `loop`, `active`). |
| `system` | Canonical validated parallax settings (`maxWorkspace`, `maxWorkspaceGroup`, `animated`, `animationDuration`, `animationEasing`). |
| `errors` | Validation messages for the stored flat settings. |
| `gpuPreference` | Normalized GPU preference: `auto` (default), `primary`, or `secondary`. |
| `useDiscreteGpu` | Backward-compatible boolean alias, `true` only when `gpuPreference` is `secondary`. |
| `gpuTarget` | Resolved plan target (`role`, `card`, `pci`, `vendor`, `driver`, `kind`) or `null` for `auto`/unavailable plans. |
| `renderer` | `in-process`, `external`, `stopping`, or `in-process-fallback`. `in-process` also covers an explicit choice when there is no wallpaper content or the selected primary is already used by DMS. |
| `rendererPid` | PID of the standalone renderer while it is starting/running, otherwise `null`. |
| `rendererTarget` | Target object while an external renderer is active or stopping, otherwise `null`. |
| `rendererError` | Warning text when `renderer` is `in-process-fallback`, otherwise an empty string. |

## Examples

```bash
dms ipc call aperture status
dms ipc call aperture reload
dms ipc call aperture importLegacy
```

`status` example output (in-process mode):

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
  "errors": [],
  "gpuPreference": "auto",
  "useDiscreteGpu": false,
  "gpuTarget": null,
  "renderer": "in-process",
  "rendererPid": null,
  "rendererTarget": null,
  "rendererError": ""
}
```

When an external renderer is active, the same fields show the child process and selected target, for example:

```json
{
  "gpuPreference": "secondary",
  "useDiscreteGpu": true,
  "gpuTarget": {
    "role": "secondary",
    "card": "card0",
    "pci": "0000:01:00.0",
    "vendor": "0x10de",
    "driver": "nvidia",
    "kind": "nvidia"
  },
  "renderer": "external",
  "rendererPid": 12345,
  "rendererTarget": {
    "role": "secondary",
    "card": "card0",
    "pci": "0000:01:00.0",
    "vendor": "0x10de",
    "driver": "nvidia",
    "kind": "nvidia"
  },
  "rendererError": ""
}
```

If a choice is unavailable, the renderer cannot start, or it exits unexpectedly, `renderer` becomes `in-process-fallback`, `rendererPid` is `null`, and `rendererError` explains that Aperture fell back to the in-process renderer. Change **Wallpaper GPU** or run `dms ipc call aperture reload` to retry.

## Plugin management IPC

DMS also exposes generic plugin scan/management functions:

```bash
dms ipc call plugins status aperture
dms ipc call plugins enable aperture
dms ipc call plugins disable aperture
dms ipc call plugins reload aperture
dms ipc call plugin-scan reload aperture
```

After files are replaced on disk, `dms restart` is the existing workflow in this repository. During normal use, changing settings or invoking `aperture reload` updates configuration and renderer state without restarting DMS.
