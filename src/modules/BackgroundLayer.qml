pragma ComponentBehavior: Bound

import QtQuick
import "utils/UtilsBackground.js" as Utils

/*
 * Renders one wallpaper layer.
 *
 * Static images and videos share the same geometry from BackgroundSurface.
 * The media component is chosen from the file extension, and a layer with an
 * empty path is not instantiated at all so unused layers cost no decoding or
 * player resources.
 */
Item {
    id: root

    property string path: ""
    property string fit: Utils.DEFAULT_FIT
    property real layerScale: Utils.DEFAULT_SCALE
    property bool parallax: Utils.DEFAULT_PARALLAX
    property var offset: Utils.defaultOffset()
    property bool loop: true
    property bool active: true
    property real horizontalProgress: 0.5
    property real verticalProgress: 0.5

    readonly property bool isVideo: Utils.isVideoPath(path)

    anchors.fill: parent

    Loader {
        anchors.fill: parent
        active: root.path.length > 0
        sourceComponent: root.isVideo ? videoComponent : imageComponent

        onStatusChanged: {
            if (status === Loader.Error) {
                console.warn("[aperture] failed to load " + (root.isVideo ? "video" : "image")
                    + " layer renderer: " + root.path);
            }
        }
    }

    Component {
        id: videoComponent

        BackgroundLiveWallpaper {
            path: root.path
            fit: root.fit
            layerScale: root.layerScale
            parallax: root.parallax
            offset: root.offset
            loop: root.loop
            active: root.active
            horizontalProgress: root.horizontalProgress
            verticalProgress: root.verticalProgress
        }
    }

    Component {
        id: imageComponent

        BackgroundWallpaper {
            path: root.path
            fit: root.fit
            layerScale: root.layerScale
            parallax: root.parallax
            offset: root.offset
            horizontalProgress: root.horizontalProgress
            verticalProgress: root.verticalProgress
        }
    }
}
