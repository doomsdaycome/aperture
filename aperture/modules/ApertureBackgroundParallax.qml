import QtQuick
import Quickshell
import Quickshell.Hyprland
import "common/ApertureConfiguration.js" as ApertureConfiguration
import "common/ApertureGeometry.js" as ApertureGeometry

/*
 * Tracks the active Hyprland workspace and exposes normalized parallax
 * progress for each axis.
 *
 * The controller no longer scales or translates the whole wallpaper stack.
 * Each layer receives `horizontalProgress` and `verticalProgress` and applies
 * them to its own rendered overflow, so every layer has the correct movement
 * range for its fit mode, source dimensions and scale. Keeping the animation
 * here means all layers share a single animation per axis.
 *
 * Progress is derived from the current workspace coordinates on every update,
 * so repeatedly switching workspaces cannot accumulate drift.
 */
Item {
    id: root

    default property alias content: container.data

    property bool active: true
    property int maxWorkspace: ApertureConfiguration.DEFAULT_MAX_WORKSPACE
    property int maxWorkspaceGroup: ApertureConfiguration.DEFAULT_MAX_WORKSPACE_GROUP
    property bool animated: true
    property int animationDuration: ApertureConfiguration.DEFAULT_ANIMATION_DURATION
    property int animationEasing: Easing.OutCubic

    anchors.fill: parent
    clip: true

    readonly property var monitor: active && QsWindow.window ? Hyprland.monitorFor(QsWindow.window.screen) : null
    readonly property int currentWorkspaceId: monitor?.activeWorkspace?.id ?? 0

    property int workspaceId: 1
    property bool initialized: false

    readonly property int effectiveMaxWorkspace: ApertureGeometry.integerAtLeast(
        maxWorkspace, 1, ApertureConfiguration.DEFAULT_MAX_WORKSPACE)
    readonly property int effectiveMaxWorkspaceGroup: ApertureGeometry.integerAtLeast(
        maxWorkspaceGroup, 1, ApertureConfiguration.DEFAULT_MAX_WORKSPACE_GROUP)
    readonly property int effectiveAnimationDuration: ApertureGeometry.integerAtLeast(
        animationDuration, 0, ApertureConfiguration.DEFAULT_ANIMATION_DURATION)

    readonly property var workspaceCoordinates: ApertureGeometry.workspaceCoordinates(
        workspaceId, effectiveMaxWorkspace, effectiveMaxWorkspaceGroup)
    readonly property int horizontalIndex: workspaceCoordinates.horizontal
    readonly property int verticalIndex: workspaceCoordinates.vertical

    // 0 = first workspace, 1 = last workspace, 0.5 = centered (single step).
    property real horizontalProgress: ApertureGeometry.workspaceProgress(
        horizontalIndex, effectiveMaxWorkspace)
    property real verticalProgress: ApertureGeometry.workspaceProgress(
        verticalIndex, effectiveMaxWorkspaceGroup)

    Behavior on horizontalProgress {
        enabled: root.active && root.initialized && root.animated && root.effectiveAnimationDuration > 0
        NumberAnimation {
            duration: root.effectiveAnimationDuration
            easing.type: root.animationEasing
        }
    }

    Behavior on verticalProgress {
        enabled: root.active && root.initialized && root.animated && root.effectiveAnimationDuration > 0
        NumberAnimation {
            duration: root.effectiveAnimationDuration
            easing.type: root.animationEasing
        }
    }

    onActiveChanged: {
        initialized = false;
        if (active)
            updateWorkspace();
        else
            workspaceId = 1;
    }

    onMonitorChanged: {
        initialized = false;
        updateWorkspace();
    }

    onCurrentWorkspaceIdChanged: updateWorkspace()
    Component.onCompleted: updateWorkspace()

    function updateWorkspace() {
        if (!active || !monitor || currentWorkspaceId <= 0)
            return;
        if (initialized && workspaceId === currentWorkspaceId)
            return;

        workspaceId = currentWorkspaceId;
        initialized = true;
    }

    Item {
        id: container

        anchors.fill: parent
    }
}
