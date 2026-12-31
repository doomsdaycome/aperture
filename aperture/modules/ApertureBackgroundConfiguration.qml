pragma ComponentBehavior: Bound

import QtQuick
import "common/ApertureConfiguration.js" as ApertureConfiguration

/*
 * Renders one validated configuration for a single screen.
 *
 * The daemon component loads configuration from DMS plugin data (including a
 * one-time import of the legacy ApertureLegacyConfiguration.json file), validates it with
 * ApertureConfiguration.js, and passes the result here. This component is recreated
 * per screen by ApertureBackground.qml and contains no file IO of its own.
 */
Item {
    id: root

    anchors.fill: parent

    property var configuration: ApertureConfiguration.defaultConfig()

    readonly property var wallpaper: configuration.wallpaper
    readonly property var system: configuration.system
    readonly property int animationEasing: easingValue(system.animationEasing)
    readonly property bool parallaxActive: {
        if (system.maxWorkspace <= 1 && system.maxWorkspaceGroup <= 1)
            return false;
        var layers = wallpaper && wallpaper.layers ? wallpaper.layers : [];
        for (var i = 0; i < layers.length; ++i) {
            if (layers[i] && layers[i].path && layers[i].parallax)
                return true;
        }
        return false;
    }

    function easingValue(name) {
        var value = Easing[name];
        return value === undefined ? Easing[ApertureConfiguration.DEFAULT_ANIMATION_EASING] : value;
    }

    ApertureBackgroundParallax {
        id: parallaxController

        active: root.parallaxActive
        maxWorkspace: root.system.maxWorkspace
        maxWorkspaceGroup: root.system.maxWorkspaceGroup
        animated: root.system.animated
        animationDuration: root.system.animationDuration
        animationEasing: root.animationEasing

        Repeater {
            // Layers are listed from background to foreground. Later
            // delegates are declared later and therefore paint on top.
            //
            // The model is the layer count so delegates survive configuration
            // updates (for example while dragging a DMS settings slider). Each
            // delegate reads its layer object through a binding, which updates
            // its properties without reloading unchanged image/video sources.
            model: root.wallpaper.layers.length

            delegate: ApertureBackgroundLayer {
                required property int index

                // Do not name this property `layer`: Item already exposes a
                // final grouped property named `layer` for Qt Quick layering.
                readonly property var layerConfig: root.wallpaper.layers[index] || ApertureConfiguration.defaultLayerConfig()

                path: layerConfig.path
                fit: layerConfig.fit
                layerScale: layerConfig.scale
                parallax: layerConfig.parallax
                offset: layerConfig.offset
                loop: layerConfig.loop
                active: layerConfig.active
                horizontalProgress: parallaxController.horizontalProgress
                verticalProgress: parallaxController.verticalProgress
                z: index
            }
        }
    }
}
