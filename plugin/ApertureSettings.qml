pragma ComponentBehavior: Bound

import QtQuick
import qs.Common
import qs.Widgets
import qs.DCommon.Widgets
import qs.Modules.Plugins
import "modules/ApertureConfiguration.js" as ApertureConfiguration

/*
 * Native DMS settings page for Aperture.
 *
 * Layered settings are stored as flat plugin-data keys (layer_<n>_<field>) so
 * every control can use the official DMS setting components while the daemon
 * reconstructs and validates the canonical nested configuration.
 */
PluginSettings {
    id: root

    pluginId: "aperture"

    property int layerCount: ApertureConfiguration.DEFAULT_LAYER_COUNT
    property var validationErrors: []

    readonly property var fitOptions: [
        { label: "Cover (fill, crop edges)", value: "cover" },
        { label: "Contain (fit fully)", value: "contain" },
        { label: "Fit Width", value: "fit_width" },
        { label: "Fit Height", value: "fit_height" },
        { label: "Original Size", value: "original" },
        { label: "Stretch (distort)", value: "stretch" }
    ]

    readonly property var easingOptions: {
        var options = [];
        for (var i = 0; i < ApertureConfiguration.VALID_EASINGS.length; ++i) {
            var name = ApertureConfiguration.VALID_EASINGS[i];
            var label = name.replace(/([a-z])([A-Z])/g, "$1 $2");
            options.push({ label: label, value: name });
        }
        return options;
    }

    readonly property var layerFieldDefaults: ({
        path: "",
        fit: ApertureConfiguration.DEFAULT_FIT,
        scale: 100,
        parallax: ApertureConfiguration.DEFAULT_PARALLAX,
        offsetX: "0",
        offsetY: "0",
        loop: true,
        active: true
    })

    function initialize() {
        if (!root.pluginService)
            return;
        root.loadLayerCount();
        root.refreshValidation();
    }

    function loadLayerCount() {
        if (!root.pluginService)
            return;
        var value = Number(root.loadValue("layerCount", ApertureConfiguration.DEFAULT_LAYER_COUNT));
        if (!isFinite(value) || value < 1)
            value = ApertureConfiguration.DEFAULT_LAYER_COUNT;
        root.layerCount = Math.floor(value);
    }

    function snapshotData() {
        var data = {
            layerCount: root.layerCount,
            maxWorkspace: root.loadValue("maxWorkspace", ApertureConfiguration.DEFAULT_MAX_WORKSPACE),
            maxWorkspaceGroup: root.loadValue("maxWorkspaceGroup", ApertureConfiguration.DEFAULT_MAX_WORKSPACE_GROUP),
            animated: root.loadValue("animated", true),
            animationDuration: root.loadValue("animationDuration", ApertureConfiguration.DEFAULT_ANIMATION_DURATION),
            animationEasing: root.loadValue("animationEasing", ApertureConfiguration.DEFAULT_ANIMATION_EASING)
        };

        for (var i = 0; i < root.layerCount; ++i) {
            var prefix = "layer_" + i + "_";
            for (var key in root.layerFieldDefaults)
                data[prefix + key] = root.loadValue(prefix + key, root.layerFieldDefaults[key]);
        }

        return data;
    }

    function refreshValidation() {
        if (!root.pluginService)
            return;
        root.validationErrors = ApertureConfiguration.settingsToConfig(root.snapshotData()).errors;
    }

    function saveRawSetting(key, value) {
        if (root.pluginService)
            root.pluginService.savePluginData(root.pluginId, key, value);
    }

    function addLayer() {
        var index = root.layerCount;
        for (var key in root.layerFieldDefaults)
            root.saveRawSetting("layer_" + index + "_" + key, root.layerFieldDefaults[key]);

        root.layerCount = index + 1;
        root.saveValue("layerCount", root.layerCount);
    }

    function removeLayer(index) {
        if (root.layerCount <= 1 || index < 0 || index >= root.layerCount)
            return;

        for (var i = index; i < root.layerCount - 1; ++i) {
            for (var key in root.layerFieldDefaults) {
                var value = root.loadValue("layer_" + (i + 1) + "_" + key, root.layerFieldDefaults[key]);
                root.saveRawSetting("layer_" + i + "_" + key, value);
            }
        }

        root.layerCount -= 1;
        root.saveValue("layerCount", root.layerCount);
    }

    Component.onCompleted: {
        Qt.callLater(root.initialize);
    }

    onPluginServiceChanged: {
        Qt.callLater(root.initialize);
    }

    onSettingChanged: {
        Qt.callLater(root.refreshValidation);
    }

    StyledText {
        width: parent.width
        text: "Aperture"
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
    }

    StyledText {
        width: parent.width
        text: "Multi-layer image and video wallpapers with workspace parallax. Layers are drawn from first (background) to last (foreground)."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }

    StyledText {
        width: parent.width
        visible: root.validationErrors.length > 0
        text: root.validationErrors.length > 0
            ? "Configuration warnings (invalid values fall back to defaults):\n• " + root.validationErrors.join("\n• ")
            : ""
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.error
        wrapMode: Text.WordWrap
    }

    StyledText {
        width: parent.width
        text: "Wallpaper Layers (" + root.layerCount + ")"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
    }

    Column {
        id: layersColumn

        width: parent.width
        spacing: Theme.spacingL

        Connections {
            target: root.pluginService

            function onPluginDataChanged(changedPluginId) {
                if (changedPluginId !== root.pluginId)
                    return;
                Qt.callLater(() => {
                    root.loadLayerCount();
                    root.refreshValidation();
                });
            }
        }

        Repeater {
            model: root.layerCount

            delegate: Column {
                id: layerEditor

                required property int index
                readonly property int layerIndex: index

                width: parent ? parent.width : 0
                spacing: Theme.spacingS

                StyledText {
                    width: parent.width
                    text: "Layer " + (layerEditor.layerIndex + 1)
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Theme.fontWeightMedium
                    color: Theme.primary
                }

                StringSetting {
                    settingKey: "layer_" + layerEditor.layerIndex + "_path"
                    label: "Image or Video Path"
                    description: "Absolute path, ~ path, file:// URL, or a path relative to the plugin directory. Leave empty to skip this layer."
                    placeholder: "~/Pictures/wallpaper.jpg"
                    defaultValue: ""
                }

                SelectionSetting {
                    settingKey: "layer_" + layerEditor.layerIndex + "_fit"
                    label: "Fit"
                    description: "How the media is fitted into the screen before scale is applied."
                    options: root.fitOptions
                    defaultValue: ApertureConfiguration.DEFAULT_FIT
                }

                SliderSetting {
                    settingKey: "layer_" + layerEditor.layerIndex + "_scale"
                    label: "Scale"
                    description: "Image scale percentage. 100% = 1.0x; values above 100% add overflow for parallax and are clamped to 1000%."
                    defaultValue: 100
                    minimum: 100
                    maximum: 1000
                    unit: "%"
                }

                ToggleSetting {
                    settingKey: "layer_" + layerEditor.layerIndex + "_parallax"
                    label: "Parallax"
                    description: "Move this layer with workspace changes using its rendered overflow."
                    defaultValue: ApertureConfiguration.DEFAULT_PARALLAX
                }

                StringSetting {
                    settingKey: "layer_" + layerEditor.layerIndex + "_offsetX"
                    label: "Horizontal Offset (px)"
                    description: "Final horizontal translation in viewport pixels. Negative values move left."
                    placeholder: "0"
                    defaultValue: "0"
                }

                StringSetting {
                    settingKey: "layer_" + layerEditor.layerIndex + "_offsetY"
                    label: "Vertical Offset (px)"
                    description: "Final vertical translation in viewport pixels. Negative values move up."
                    placeholder: "0"
                    defaultValue: "0"
                }

                ToggleSetting {
                    settingKey: "layer_" + layerEditor.layerIndex + "_loop"
                    label: "Loop Video"
                    description: "Restart a video layer continuously."
                    defaultValue: true
                }

                ToggleSetting {
                    settingKey: "layer_" + layerEditor.layerIndex + "_active"
                    label: "Play Video"
                    description: "Allow a video layer to play; disable to keep it paused."
                    defaultValue: true
                }

                DButton {
                    text: I18n.tr("Remove Layer")
                    iconName: "delete"
                    danger: true
                    variant: "outlined"
                    enabled: root.layerCount > 1
                    onClicked: root.removeLayer(layerEditor.layerIndex)
                }
            }
        }

        DButton {
            text: I18n.tr("Add Layer")
            iconName: "add"
            variant: "tonal"
            onClicked: root.addLayer()
        }
    }

    StyledText {
        width: parent.width
        text: "Workspace Parallax"
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Theme.fontWeightMedium
        color: Theme.surfaceText
    }

    SliderSetting {
        settingKey: "maxWorkspace"
        label: "Horizontal Workspaces per Row"
        description: "Hyprland workspace grid width used for horizontal parallax. Set to 1 to disable horizontal movement."
        defaultValue: ApertureConfiguration.DEFAULT_MAX_WORKSPACE
        minimum: 1
        maximum: 100
        unit: " cols"
    }

    SliderSetting {
        settingKey: "maxWorkspaceGroup"
        label: "Workspace Rows"
        description: "Number of vertical workspace groups. Set to 1 to disable vertical movement."
        defaultValue: ApertureConfiguration.DEFAULT_MAX_WORKSPACE_GROUP
        minimum: 1
        maximum: 100
        unit: " rows"
    }

    ToggleSetting {
        settingKey: "animated"
        label: "Animate Parallax"
        description: "Animate layers between workspace positions instead of jumping."
        defaultValue: true
    }

    SliderSetting {
        settingKey: "animationDuration"
        label: "Animation Duration"
        description: "Parallax transition duration in milliseconds."
        defaultValue: ApertureConfiguration.DEFAULT_ANIMATION_DURATION
        minimum: 0
        maximum: 10000
        unit: " ms"
    }

    SelectionSetting {
        settingKey: "animationEasing"
        label: "Animation Easing"
        description: "Easing curve used for parallax transitions."
        options: root.easingOptions
        defaultValue: ApertureConfiguration.DEFAULT_ANIMATION_EASING
    }

    StyledText {
        width: parent.width
        text: "Parallax requires Hyprland workspace data. Aperture draws behind regular windows and desktop widgets. Leave the DMS wallpaper at a plain dark color or an unused image so the surfaces do not compete visually. Changes apply automatically after a short debounce."
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        wrapMode: Text.WordWrap
    }
}
