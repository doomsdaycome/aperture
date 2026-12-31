import QtQuick
import Quickshell
import "common/ApertureConfiguration.js" as ApertureConfiguration
import "common/ApertureGeometry.js" as ApertureGeometry

/*
 * Shared rendering surface for image and video wallpapers.
 *
 * Geometry pipeline, in order:
 *   1. Fit the source image into the viewport using `fit`.
 *   2. Apply the layer `scale` to the fitted dimensions.
 *   3. Center the rendered image in the viewport.
 *   4. Apply the parallax shift, bounded by the rendered image's actual
 *      overflow beyond the viewport along each axis.
 *   5. Apply `offset` (viewport pixels, origin top-left, positive right/down).
 *
 * `contentX`/`contentY` and `contentWidth`/`contentHeight` describe the final
 * image rectangle, with every stage included. Concrete wallpaper types only
 * need to position their Image/VideoOutput at that rectangle.
 */
Item {
    id: root

    property string path: ""
    property string fit: ApertureConfiguration.DEFAULT_FIT
    // Named layerScale because Item already exposes a `scale` transform.
    property real layerScale: ApertureConfiguration.DEFAULT_SCALE
    property bool parallax: ApertureConfiguration.DEFAULT_PARALLAX
    property var offset: ApertureConfiguration.defaultOffset()

    // Normalized workspace progress along each axis (0 = first workspace,
    // 1 = last workspace, 0.5 = centered).
    property real horizontalProgress: 0.5
    property real verticalProgress: 0.5

    property real sourceWidth: 0
    property real sourceHeight: 0

    readonly property string baseDirectory: ApertureConfiguration.pathFromUrl(Qt.resolvedUrl(".."))
    readonly property string effectiveFit: ApertureGeometry.normalizeFit(fit)
    readonly property url resolvedSource: ApertureConfiguration.sourceUrl(
        path, Quickshell.env("HOME"), baseDirectory)

    // Single geometry evaluation for fitting and layer scaling.
    readonly property var rendered: ApertureGeometry.renderedDimensions(
        effectiveFit, sourceWidth, sourceHeight, width, height, layerScale)
    readonly property real effectiveScale: rendered.scale
    readonly property real contentScale: rendered.contentScale
    readonly property real fittedWidth: rendered.fittedWidth
    readonly property real fittedHeight: rendered.fittedHeight

    // Final rendered image size after fitting and layer scaling.
    readonly property real contentWidth: rendered.width
    readonly property real contentHeight: rendered.height

    readonly property real horizontalOverflow: ApertureGeometry.availableMovement(contentWidth, width)
    readonly property real verticalOverflow: ApertureGeometry.availableMovement(contentHeight, height)

    readonly property real parallaxOffsetX: parallax
        ? ApertureGeometry.parallaxShift(horizontalProgress, horizontalOverflow)
        : 0
    readonly property real parallaxOffsetY: parallax
        ? ApertureGeometry.parallaxShift(verticalProgress, verticalOverflow)
        : 0

    readonly property real offsetX: ApertureGeometry.offsetComponent(offset, "x")
    readonly property real offsetY: ApertureGeometry.offsetComponent(offset, "y")

    readonly property real centeredX: ApertureGeometry.centeredPosition(contentWidth, width)
    readonly property real centeredY: ApertureGeometry.centeredPosition(contentHeight, height)

    // Final top-left position of the rendered image in viewport pixels.
    readonly property real contentX: centeredX + parallaxOffsetX + offsetX
    readonly property real contentY: centeredY + parallaxOffsetY + offsetY

    anchors.fill: parent
    clip: true
}
