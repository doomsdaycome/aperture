//@ pragma Env QSG_RENDER_LOOP=threaded
//@ pragma Env QT_MEDIA_BACKEND=ffmpeg

import QtQuick
import Quickshell
import Quickshell.Io
import "common/ApertureConfiguration.js" as ApertureConfiguration

/*
 * Standalone background renderer used when Aperture selects a preferred GPU
 * that DMS is not already using.
 *
 * ApertureDaemon starts this file through `dms qs -p` with a target-specific
 * environment and writes the current validated configuration to
 * APERTURE_RENDERER_CONFIG. Quickshell uses this file's directory (`modules/`)
 * as the config root, so the standalone renderer loads the same rendering
 * components and shared helpers as the in-process daemon without a symlink or
 * duplicate source.
 *
 * Running the renderer in its own process keeps only the wallpaper surfaces on
 * the selected GPU while the rest of DMS remains on the default GPU. Video
 * decoding uses whatever environment the daemon passes, with software decoding
 * as the fallback when unavailable.
 */
ShellRoot {
    id: root

    property var configuration: ApertureConfiguration.defaultConfig()
    property string _lastConfigText: ""
    property string _lastLoggedErrors: ""

    readonly property string configPath: Quickshell.env("APERTURE_RENDERER_CONFIG") || ""

    function loadConfiguration() {
        if (configFile.path.length === 0)
            return;

        var text = configFile.text();
        if (!text || text === root._lastConfigText)
            return;

        root._lastConfigText = text;
        var result = ApertureConfiguration.parseConfig(text);
        root.configuration = result.config;

        var signature = JSON.stringify(result.errors);
        if (signature !== root._lastLoggedErrors) {
            root._lastLoggedErrors = signature;
            for (var i = 0; i < result.errors.length; ++i)
                console.warn("[aperture] renderer configuration: " + result.errors[i]);
        }
    }

    FileView {
        id: configFile

        path: root.configPath
        preload: true
        blockLoading: true
        watchChanges: true
        printErrors: false

        onLoaded: root.loadConfiguration()
        onFileChanged: reload()
        onLoadFailed: function (error) {
            console.warn("[aperture] renderer could not read configuration: " + root.configPath);
        }
    }

    ApertureBackground {
        configuration: root.configuration
    }

    Component.onCompleted: {
        console.log("[aperture] separate GPU renderer starting");
    }

    Component.onDestruction: {
        console.log("[aperture] separate GPU renderer stopped");
    }
}
