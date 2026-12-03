import QtQuick
import "utils/WallpaperUtils.js" as WallpaperUtils

Item {
    id: root

    anchors.fill: parent

    property int index: 0

    property list<Component> wallpapers: [
        Component {
            BackgroundParallax {
                scaleFactor: 1.07
                shiftWidth: 16.5
                animationDuration: 650

                BackgroundLiveWallpaper {
                    path: "/home/jacobkolinski/Videos/Wallpapers/爱弥斯雨天窗外-预合成 6-0000647.mp4"
                    fit: "cover"
                }
            }
        }
    ]

    readonly property int effectiveIndex: WallpaperUtils.clampIndex(index, wallpapers.length)

    Component.onCompleted: validateSelection()
    onIndexChanged: validateSelection()
    onWallpapersChanged: validateSelection()

    function validateSelection() {
        if (wallpapers.length === 0) {
            console.warn("[aperture] BackgroundConfig.wallpapers is empty; no wallpaper will be shown");
            return;
        }

        if (index < 0 || index >= wallpapers.length)
            console.warn("[aperture] BackgroundConfig.index " + index + " is out of range; using " + effectiveIndex);
    }

    Loader {
        anchors.fill: parent
        sourceComponent: root.effectiveIndex >= 0 ? root.wallpapers[root.effectiveIndex] : null
    }
}
