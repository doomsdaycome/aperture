pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "utils/UtilsBackground.js" as Utils

/*
 * Loads the single JSON configuration file and builds the background.
 *
 * The file is optional. When it is missing or empty the built-in defaults are
 * used. Invalid JSON or invalid values are reported in the log and replaced by
 * defaults instead of stopping the background.
 */
Item {
    id: root

    anchors.fill: parent

    readonly property string configPath: Utils.pathFromUrl(Qt.resolvedUrl("../config.json"))

    property string appliedText: ""
    property var configuration: Utils.defaultConfig()

    readonly property var wallpaper: configuration.wallpaper
    readonly property var system: configuration.system
    readonly property int animationEasing: easingValue(system.animationEasing)

    function easingValue(name) {
        var value = Easing[name];
        return value === undefined ? Easing[Utils.DEFAULT_ANIMATION_EASING] : value;
    }

    function applyConfiguration(text) {
        var source = text === undefined || text === null ? "" : String(text);
        if (source === appliedText)
            return;

        appliedText = source;

        var result = Utils.parseConfig(source);
        configuration = result.config;

        for (let i = 0; i < result.errors.length; ++i)
            console.warn("[aperture] configuration: " + result.errors[i]);

        if (!hasWallpaperPath(result.config))
            console.info("[aperture] no wallpaper path configured; copy config.example.json to config.json and set a wallpaper path");
    }

    function hasWallpaperPath(config) {
        var layers = config.wallpaper.layers;

        for (let i = 0; i < layers.length; ++i) {
            if (layers[i].path.length > 0)
                return true;
        }

        return false;
    }

    FileView {
        id: configFile

        path: root.configPath
        preload: true
        printErrors: false

        onLoaded: root.applyConfiguration(configFile.text())
        onLoadFailed: console.info("[aperture] could not load " + root.configPath + "; using defaults")
    }

    Component.onCompleted: root.applyConfiguration(configFile.text())

    BackgroundParallax {
        id: parallaxController

        maxWorkspace: root.system.maxWorkspace
        maxWorkspaceGroup: root.system.maxWorkspaceGroup
        animated: root.system.animated
        animationDuration: root.system.animationDuration
        animationEasing: root.animationEasing

        Repeater {
            // Layers are listed from background to foreground. Later
            // delegates are declared later and therefore paint on top.
            model: root.wallpaper.layers

            delegate: BackgroundLayer {
                required property var modelData
                required property int index

                path: modelData.path
                fit: modelData.fit
                layerScale: modelData.scale
                parallax: modelData.parallax
                offset: modelData.offset
                loop: modelData.loop
                active: modelData.active
                horizontalProgress: parallaxController.horizontalProgress
                verticalProgress: parallaxController.verticalProgress
                z: index
            }
        }
    }
}
