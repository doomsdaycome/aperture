import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services
import qs.Modules.Plugins
import "modules"
import "modules/ApertureConfiguration.js" as ApertureConfiguration

/*
 * DMS daemon surface for Aperture.
 *
 * The daemon reads the plugin's DMS settings, validates them through the same
 * ApertureConfiguration.js parser used by the original Quickshell app, and passes the
 * resulting configuration to ApertureBackground.qml, which owns the full-screen
 * wlr-layer-shell surface for each monitor.
 *
 * On first enable, an existing legacy ApertureLegacyConfiguration.json file next to this file is
 * imported into DMS plugin settings once. After that, DMS settings are the
 * source of truth; ApertureLegacyConfiguration.json is only read again when explicitly requested
 * through the `importLegacy` IPC command.
 */
PluginComponent {
    id: root

    readonly property var log: Log.scoped("Aperture")

    property var configuration: ApertureConfiguration.defaultConfig()
    property var configErrors: []
    readonly property bool hasContent: ApertureConfiguration.hasWallpaperPath(configuration)

    property bool _initialized: false
    property bool _migrating: false
    property string _lastLoggedErrors: ""

    signal configurationApplied

    function setting(key, fallback) {
        if (!root.pluginService || !root.pluginId)
            return fallback;
        return root.pluginService.loadPluginData(root.pluginId, key, fallback);
    }

    function readSettings() {
        var data = {
            layerCount: root.setting("layerCount", ApertureConfiguration.DEFAULT_LAYER_COUNT),
            maxWorkspace: root.setting("maxWorkspace", ApertureConfiguration.DEFAULT_MAX_WORKSPACE),
            maxWorkspaceGroup: root.setting("maxWorkspaceGroup", ApertureConfiguration.DEFAULT_MAX_WORKSPACE_GROUP),
            animated: root.setting("animated", true),
            animationDuration: root.setting("animationDuration", ApertureConfiguration.DEFAULT_ANIMATION_DURATION),
            animationEasing: root.setting("animationEasing", ApertureConfiguration.DEFAULT_ANIMATION_EASING)
        };

        var count = ApertureConfiguration.integerAtLeast(data.layerCount, 1, ApertureConfiguration.DEFAULT_LAYER_COUNT);

        for (var i = 0; i < count; ++i) {
            var prefix = "layer_" + i + "_";
            data[prefix + "path"] = root.setting(prefix + "path", "");
            data[prefix + "fit"] = root.setting(prefix + "fit", ApertureConfiguration.DEFAULT_FIT);
            data[prefix + "scale"] = root.setting(prefix + "scale", 100);
            data[prefix + "parallax"] = root.setting(prefix + "parallax", ApertureConfiguration.DEFAULT_PARALLAX);
            data[prefix + "offsetX"] = root.setting(prefix + "offsetX", "0");
            data[prefix + "offsetY"] = root.setting(prefix + "offsetY", "0");
            data[prefix + "loop"] = root.setting(prefix + "loop", true);
            data[prefix + "active"] = root.setting(prefix + "active", true);
        }

        return data;
    }

    function loadLegacyImported() {
        if (!root.pluginService || !root.pluginId || !root.pluginService.loadPluginState)
            return false;
        return root.pluginService.loadPluginState(root.pluginId, "legacyImported", false) === true;
    }

    function saveLegacyImported() {
        if (root.pluginService && root.pluginId && root.pluginService.savePluginState)
            root.pluginService.savePluginState(root.pluginId, "legacyImported", true);
    }

    function hasStoredSettings() {
        if (!root.pluginService || !root.pluginId)
            return false;
        var keys = [
            "layerCount", "maxWorkspace", "maxWorkspaceGroup", "animated",
            "animationDuration", "animationEasing", "layer_0_path"
        ];
        for (var i = 0; i < keys.length; ++i) {
            if (root.pluginService.loadPluginData(root.pluginId, keys[i], null) !== null)
                return true;
        }
        return false;
    }

    function applyPluginData() {
        if (!root.pluginService || !root.pluginId)
            return;

        var result = ApertureConfiguration.settingsToConfig(root.readSettings());
        root.configuration = result.config;
        root.configErrors = result.errors;

        var signature = JSON.stringify(result.errors);
        if (signature !== root._lastLoggedErrors) {
            root._lastLoggedErrors = signature;
            for (var i = 0; i < result.errors.length; ++i)
                root.log.warn("configuration:", result.errors[i]);
            if (result.errors.length > 0)
                root.log.warn("Invalid Aperture settings were replaced with defaults.");
        }

        root.configurationApplied();
    }

    function scheduleReload() {
        if (root._migrating)
            return;
        reloadTimer.restart();
    }

    function importLegacyText(text) {
        var result = ApertureConfiguration.parseConfig(text);
        for (var i = 0; i < result.errors.length; ++i)
            root.log.warn("ApertureLegacyConfiguration.json:", result.errors[i]);

        var settings = ApertureConfiguration.configToSettings(result.config);
        for (var key in settings)
            root.pluginService.savePluginData(root.pluginId, key, settings[key]);
    }

    function importLegacyFromDisk(initial) {
        if (!root.pluginService || !root.pluginId || root._migrating)
            return;

        root._migrating = true;
        root.readLegacyConfig(function (text) {
            if (text !== null) {
                root.importLegacyText(text);
                root.log.info("Imported legacy ApertureLegacyConfiguration.json into Aperture plugin settings.");
            } else {
                root.log.info(initial
                    ? "No legacy ApertureLegacyConfiguration.json found; using Aperture defaults."
                    : "No legacy ApertureLegacyConfiguration.json found; keeping current Aperture settings.");
            }

            root._migrating = false;
            root.saveLegacyImported();
            root.applyPluginData();
        });
    }

    function readLegacyConfig(callback) {
        var reader = legacyConfigReader.createObject(root, {
            callback: callback,
            path: ApertureConfiguration.pathFromUrl(Qt.resolvedUrl("ApertureLegacyConfiguration.json"))
        });
        if (!reader) {
            root.log.warn("could not create the legacy config reader");
            callback(null);
        }
    }

    function initialize() {
        if (root._initialized || !root.pluginService || !root.pluginId)
            return;
        root._initialized = true;

        var alreadyImported = root.loadLegacyImported();

        if (alreadyImported || root.hasStoredSettings()) {
            if (!alreadyImported)
                root.saveLegacyImported();
            root.applyPluginData();
            return;
        }

        root.importLegacyFromDisk(true);
    }

    Component.onCompleted: {
        root.log.info("Aperture daemon starting");
        Qt.callLater(root.initialize);
    }

    Component.onDestruction: {
        root.log.info("Aperture daemon stopped");
    }

    onPluginServiceChanged: {
        if (root.pluginService && !root._initialized)
            Qt.callLater(root.initialize);
    }

    Timer {
        id: reloadTimer
        interval: 60
        repeat: false
        onTriggered: root.applyPluginData()
    }

    Connections {
        target: root.pluginService
        function onPluginDataChanged(changedPluginId) {
            if (changedPluginId === root.pluginId)
                root.scheduleReload();
        }
    }

    Component {
        id: legacyConfigReader

        FileView {
            id: legacyFile

            property var callback: null

            preload: true
            printErrors: false

            onLoaded: {
                var done = legacyFile.callback;
                var text = legacyFile.text();
                legacyFile.callback = null;
                legacyFile.destroy();
                if (done)
                    done(text);
            }

            onLoadFailed: {
                var done = legacyFile.callback;
                legacyFile.callback = null;
                legacyFile.destroy();
                if (done)
                    done(null);
            }
        }
    }

    IpcHandler {
        target: "aperture"

        function reload(): string {
            if (!root.pluginService)
                return "plugin service unavailable";
            root.applyPluginData();
            return "reloaded " + root.configuration.wallpaper.layers.length + " layer(s)";
        }

        function importLegacy(): string {
            if (!root.pluginService)
                return "plugin service unavailable";
            if (root._migrating)
                return "import already in progress";
            root.importLegacyFromDisk(false);
            return "reading ApertureLegacyConfiguration.json";
        }

        function status(): string {
            return JSON.stringify({
                hasContent: root.hasContent,
                layers: root.configuration.wallpaper.layers,
                system: root.configuration.system,
                errors: root.configErrors
            });
        }
    }

    ApertureBackground {
        configuration: root.configuration
    }
}
