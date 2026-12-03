import QtQuick
import QtMultimedia
import Quickshell

BackgroundSurface {
    id: root

    property bool loop: true

    property bool active: true

    readonly property bool windowVisible: QsWindow.window ? QsWindow.window.visible : true
    readonly property bool shouldPlay: active && windowVisible && path.length > 0

    sourceWidth: video.sourceRect.width
    sourceHeight: video.sourceRect.height

    onShouldPlayChanged: syncPlayback()

    function syncPlayback() {
        if (shouldPlay)
            player.play();
        else
            player.pause();
    }

    MediaPlayer {
        id: player

        source: root.resolvedSource
        videoOutput: video
        loops: root.loop ? MediaPlayer.Infinite : 1

        onSourceChanged: root.syncPlayback()

        onErrorOccurred: function (error, errorString) {
            console.warn("[aperture] video wallpaper error (" + error + "): " + errorString + " [" + root.path + "]");
        }
    }

    VideoOutput {
        id: video

        fillMode: VideoOutput.Stretch
        x: root.offsetX
        y: root.offsetY
        width: root.contentWidth
        height: root.contentHeight
    }

    Component.onCompleted: syncPlayback()
}
