import QtQuick

/*
 * Static image wallpaper.
 *
 * The image is positioned and sized from the shared surface geometry so fit,
 * scale, parallax and offset behave identically to video layers.
 */
ApertureBackgroundSurface {
    id: root

    sourceWidth: image.implicitWidth
    sourceHeight: image.implicitHeight

    Image {
        id: image

        source: root.resolvedSource
        x: root.contentX
        y: root.contentY
        width: root.contentWidth
        height: root.contentHeight
        fillMode: Image.Stretch

        asynchronous: true
        smooth: true

        cache: false

        onStatusChanged: {
            if (status === Image.Error)
                console.warn("[aperture] failed to load image wallpaper: " + root.path);
        }
    }
}
