import QtQuick
import QtMultimedia
import Quickshell

/*
 * Animated video wallpaper.
 *
 * The VideoOutput is sized to the shared rendered geometry instead of filling
 * the viewport with a fixed crop mode, so every fit mode, scale, parallax and
 * offset works the same way as for static image layers.
 */
ApertureBackgroundSurface {
    id: root

    property bool loop: true
    property bool active: true

    readonly property bool windowVisible: QsWindow.window ? QsWindow.window.visible : true
    readonly property bool shouldPlay: active && windowVisible && path.length > 0

    sourceWidth: video.sourceRect.width
    sourceHeight: video.sourceRect.height

    onShouldPlayChanged: syncPlayback()
    onResolvedSourceChanged: Qt.callLater(syncPlayback)
    Component.onCompleted: syncPlayback()

    function syncPlayback() {
        if (shouldPlay) {
            // play() is a no-op while already playing and resumes after a
            // source change or a stop caused by a temporary error.
            if (player.playbackState !== MediaPlayer.PlayingState)
                player.play();
        } else if (player.playbackState === MediaPlayer.PlayingState) {
            player.pause();
        }
    }

    MediaPlayer {
        id: player

        source: root.resolvedSource
        videoOutput: video
        loops: root.loop ? MediaPlayer.Infinite : 1
        autoPlay: false

        onErrorOccurred: function (error, errorString) {
            console.warn("[aperture] video wallpaper error (" + error + "): " + errorString + " [" + root.path + "]");
        }
    }

    VideoOutput {
        id: video

        x: root.contentX
        y: root.contentY
        width: root.contentWidth
        height: root.contentHeight
        fillMode: VideoOutput.Stretch
    }
}
