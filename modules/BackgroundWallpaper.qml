import QtQuick

BackgroundSurface {
    id: root

    sourceWidth: image.implicitWidth
    sourceHeight: image.implicitHeight

    Image {
        id: image

        source: root.resolvedSource
        x: root.offsetX
        y: root.offsetY
        width: root.contentWidth
        height: root.contentHeight

        asynchronous: true
        smooth: true

        // Wallpaper-sized pixmaps should not linger in the shared image cache
        // after switching to another wallpaper.
        cache: false

        onStatusChanged: {
            if (status === Image.Error)
                console.warn("[aperture] failed to load image wallpaper: " + root.path);
        }
    }
}
