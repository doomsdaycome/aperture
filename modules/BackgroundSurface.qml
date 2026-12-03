import QtQuick
import Quickshell
import "utils/WallpaperUtils.js" as WallpaperUtils

/*
 * Shared base for wallpaper content.
 *
 * Concrete wallpapers (BackgroundWallpaper, BackgroundLiveWallpaper) provide
 * the source size and render an Image or VideoOutput using contentWidth and
 * contentHeight. This keeps source resolution and aspect-ratio fitting in one
 * place instead of duplicating it in every wallpaper type.
 */
Item {
    id: root

    property string path: ""

    // "cover", "contain", "fit_width", "fit_height", "original" or "stretch".
    property string fit: "cover"

    property real offsetX: 0
    property real offsetY: 0

    // Set by the concrete wallpaper once the decoded source size is known.
    property real sourceWidth: 0
    property real sourceHeight: 0

    readonly property url resolvedSource: WallpaperUtils.sourceUrl(path, Quickshell.env("HOME"))
    readonly property real contentScale: WallpaperUtils.fitScale(fit, sourceWidth, sourceHeight, width, height)
    readonly property real contentWidth: fit === "stretch" ? width : sourceWidth * contentScale
    readonly property real contentHeight: fit === "stretch" ? height : sourceHeight * contentScale

    anchors.fill: parent
}
