pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "common/ApertureConfiguration.js" as ApertureConfiguration

/*
 * Creates the full-screen background surfaces for every screen.
 *
 * The main DMS wallpaper uses the Background layer without a namespace. This
 * surface is mapped later by the plugin daemon, so it paints above that
 * wallpaper, while an empty input mask keeps desktop right-clicks and input
 * working through to the DMS wallpaper / desktop menu underneath.
 *
 * No surface is created while the configuration has no wallpaper path, which
 * leaves the regular DMS wallpaper untouched until Aperture is configured.
 */
Scope {
    id: root

    property var configuration: ApertureConfiguration.defaultConfig()
    property var screenNames: []
    property color color: "black"
    property bool renderActive: true

    readonly property bool hasContent: renderActive && ApertureConfiguration.hasWallpaperPath(configuration)
    readonly property var targetScreens: hasContent
        ? (screenNames.length > 0
            ? Quickshell.screens.filter(s => screenNames.includes(s.name))
            : Quickshell.screens)
        : []

    Variants {
        model: root.targetScreens

        PanelWindow {
            required property var modelData

            screen: modelData
            color: root.color
            focusable: false

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "aperture"

            Region {
                id: emptyRegion
            }

            mask: emptyRegion

            ApertureBackgroundConfiguration {
                anchors.fill: parent
                configuration: root.configuration
            }
        }
    }
}
