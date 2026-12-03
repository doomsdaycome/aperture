import QtQuick
import Quickshell
import "utils/WallpaperUtils.js" as WallpaperUtils

Item {
    id: root

    property string path: ""

    property string fit: "cover"

    property real offsetX: 0
    property real offsetY: 0

    property real sourceWidth: 0
    property real sourceHeight: 0

    readonly property url resolvedSource: WallpaperUtils.sourceUrl(path, Quickshell.env("HOME"))
    readonly property real contentScale: WallpaperUtils.fitScale(fit, sourceWidth, sourceHeight, width, height)
    readonly property real contentWidth: fit === "stretch" ? width : sourceWidth * contentScale
    readonly property real contentHeight: fit === "stretch" ? height : sourceHeight * contentScale

    anchors.fill: parent
}
