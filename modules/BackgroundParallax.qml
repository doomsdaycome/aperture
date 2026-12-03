import QtQuick
import Quickshell
import Quickshell.Hyprland
import "utils/WallpaperUtils.js" as WallpaperUtils

Item {
    id: root

    default property alias content: container.data

    property real scaleFactor: 1.0
    property int workspaceLimit: 10
    property real shiftWidth: 10
    property bool vertical: false
    property bool animated: true
    property int animationDuration: 100
    property int animationEasing: Easing.OutCubic

    anchors.fill: parent

    readonly property var monitor: QsWindow.window ? Hyprland.monitorFor(QsWindow.window.screen) : null
    readonly property int currentId: monitor?.activeWorkspace?.id ?? 1

    property int workspaceId: 1

    property bool initialized: false

    readonly property int index: WallpaperUtils.workspaceIndex(workspaceId, workspaceLimit)
    readonly property real effectiveShiftWidth: Math.max(0, shiftWidth)
    readonly property real shift: effectiveShiftWidth * index
    readonly property real effectiveScale: WallpaperUtils.parallaxScale(scaleFactor, effectiveShiftWidth, workspaceLimit, vertical ? height : width)

    onMonitorChanged: {
        initialized = false;
        updateWorkspace();
    }

    onCurrentIdChanged: updateWorkspace()

    Component.onCompleted: updateWorkspace()

    function updateWorkspace() {
        if (!monitor || currentId <= 0)
            return;

        workspaceId = currentId;

        initialized = true;
    }

    Item {
        id: container

        width: root.width
        height: root.height
        scale: root.effectiveScale
        transformOrigin: Item.TopLeft
        x: root.vertical ? 0 : -root.shift
        y: root.vertical ? -root.shift : 0

        Behavior on x {
            enabled: root.animated && root.initialized
            NumberAnimation {
                duration: Math.max(0, root.animationDuration)
                easing.type: root.animationEasing
            }
        }

        Behavior on y {
            enabled: root.animated && root.initialized
            NumberAnimation {
                duration: Math.max(0, root.animationDuration)
                easing.type: root.animationEasing
            }
        }
    }
}
