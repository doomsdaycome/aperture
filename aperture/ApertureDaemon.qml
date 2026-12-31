import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services
import qs.Modules.Plugins
import "modules"
import "modules/common/ApertureConfiguration.js" as ApertureConfiguration
import "modules/common/ApertureGeometry.js" as ApertureGeometry
import "modules/common/ApertureGpu.js" as ApertureGpu

/*
 * DMS daemon surface for Aperture.
 *
 * The daemon reads the plugin's DMS settings, validates them through the shared
 * configuration module, and passes the resulting configuration to
 * ApertureBackground.qml, which owns the full-screen wlr-layer-shell surface for
 * each monitor.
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

    property string gpuPreference: ApertureGpu.DEFAULT_GPU_PREFERENCE
    property var gpuInventory: ({ gpus: [], eglVendors: [] })
    property bool _gpuProbeReady: false
    property bool _gpuPreferenceMigrated: false
    readonly property var inheritedGpuEnvironment: {
        var keys = [
            "__NV_PRIME_RENDER_OFFLOAD",
            "__GLX_VENDOR_LIBRARY_NAME",
            "__VK_LAYER_NV_optimus",
            "__EGL_VENDOR_LIBRARY_FILENAMES",
            "DRI_PRIME",
            "QT_FFMPEG_DECODING_HW_DEVICE_TYPES"
        ];
        var environment = {};
        for (var i = 0; i < keys.length; ++i) {
            var value = Quickshell.env(keys[i]);
            if (value !== undefined && value !== null && String(value).length > 0)
                environment[keys[i]] = String(value);
        }
        return environment;
    }
    readonly property var gpuPlan: ApertureGpu.buildGpuPlan(
        root.gpuInventory, root.gpuPreference, root.inheritedGpuEnvironment)

    property bool _externalRendererActive: false
    property bool _rendererStopping: false
    property bool _rendererFailed: false
    property string _rendererFailureReason: ""
    property string _startedRendererSignature: ""
    property string _rendererConfigText: ""
    property string _appliedConfigText: ""
    property string _configErrorsSignature: ""

    readonly property string rendererConfigPath: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (!runtimeDir)
            return "";
        return String(runtimeDir).replace(/\/+$/, "") + "/aperture-renderer.json";
    }
    readonly property string pluginDirectory: ApertureConfiguration.pathFromUrl(Qt.resolvedUrl("."))
    readonly property string rendererEntry: ApertureConfiguration.pathFromUrl(Qt.resolvedUrl("modules/ApertureRenderer.qml"))
    readonly property string gpuProbeScript: ApertureConfiguration.pathFromUrl(Qt.resolvedUrl("scripts/aperture-gpu-probe.sh"))
    readonly property string dmsExecutable: Quickshell.env("DMS_EXECUTABLE") || "dms"
    readonly property bool canUseExternalRenderer: rendererConfigPath.length > 0
        && rendererEntry.length > 0
        && pluginDirectory.length > 0
        && dmsExecutable.length > 0
    readonly property var rendererEnvironment: {
        var environment = {};
        var planEnvironment = root.gpuPlan && root.gpuPlan.environment
            ? root.gpuPlan.environment : {};
        for (var key in planEnvironment)
            environment[key] = planEnvironment[key];
        environment["APERTURE_RENDERER_CONFIG"] = root.rendererConfigPath;
        return environment;
    }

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

        var count = ApertureGeometry.integerAtLeast(data.layerCount, 1, ApertureConfiguration.DEFAULT_LAYER_COUNT);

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
            "animationDuration", "animationEasing", "gpuPreference",
            "useDiscreteGpu", "layer_0_path"
        ];
        for (var i = 0; i < keys.length; ++i) {
            if (root.pluginService.loadPluginData(root.pluginId, keys[i], null) !== null)
                return true;
        }
        return false;
    }

    function migrateGpuPreference() {
        if (root._gpuPreferenceMigrated || !root.pluginService || !root.pluginId)
            return;
        root._gpuPreferenceMigrated = true;
        if (!root.pluginService.savePluginData || !root.pluginService.loadPluginData)
            return;
        var storedPreference = root.pluginService.loadPluginData(root.pluginId, "gpuPreference", null);
        var legacy = root.pluginService.loadPluginData(root.pluginId, "useDiscreteGpu", null);
        if (storedPreference === null && legacy !== null) {
            root.pluginService.savePluginData(root.pluginId, "gpuPreference",
                ApertureGpu.normalizeGpuPreference(null, legacy === true));
        }
    }

    function finishGpuProbe(text) {
        if (root._gpuProbeReady)
            return;
        root.gpuInventory = ApertureGpu.parseGpuProbe(text);
        root._gpuProbeReady = true;
        if (root.pluginService && root.pluginId)
            root.syncRendererMode();
    }

    function writeRendererConfig() {
        if (!root.canUseExternalRenderer)
            return false;

        var text = JSON.stringify(root.configuration);
        if (text === root._rendererConfigText)
            return true;

        var wrote = rendererConfigWriter.setText(text);
        // FileView.setText() returns false both for write failures and when the
        // file already has identical content (for example after a previous
        // DMS session left the runtime config in place). Only treat it as a
        // failure if the loaded file does not already match.
        if (wrote === false && rendererConfigWriter.text() !== text) {
            root.log.warn("could not write separate GPU renderer config:", root.rendererConfigPath);
            return false;
        }

        root._rendererConfigText = text;
        return true;
    }

    function gpuPlanSignature(plan) {
        if (!plan || plan.mode !== "external")
            return "";
        return JSON.stringify({
            target: plan.target,
            environment: plan.environment
        });
    }

    function failExternalRenderer(reason) {
        root._rendererFailed = true;
        root._externalRendererActive = false;
        root._rendererFailureReason = reason
            || "Separate GPU renderer is unavailable; using the in-process renderer.";
        root.log.warn(root._rendererFailureReason);
    }

    function syncRendererMode() {
        if (!root.pluginService || !root.pluginId)
            return;
        // Wait for the one-time GPU probe before acting on an explicit GPU
        // preference so startup does not flash a fallback error.
        if (!root._gpuProbeReady && root.gpuPreference !== "auto")
            return;

        var plan = root.gpuPlan;

        if (!root.hasContent || (plan.mode === "in-process" && plan.error.length === 0)) {
            root._rendererFailed = false;
            root._rendererFailureReason = "";
            if (externalRenderer.running) {
                root._rendererStopping = true;
                root.log.info("Stopping separate GPU renderer");
                externalRenderer.running = false;
                return;
            }
            if (!root._rendererStopping)
                root._externalRendererActive = false;
            return;
        }

        if (plan.mode === "in-process") {
            if (externalRenderer.running) {
                root._rendererFailed = true;
                root._rendererFailureReason = plan.error;
                root._rendererStopping = true;
                root.log.warn(plan.error);
                externalRenderer.running = false;
                return;
            }
            if (!root._rendererFailed) {
                root.failExternalRenderer(plan.error);
            } else {
                root._externalRendererActive = false;
                root._rendererFailureReason = plan.error;
            }
            return;
        }

        if (root._rendererStopping || root._rendererFailed)
            return;

        if (!root.canUseExternalRenderer) {
            var unavailable = "Separate GPU renderer runtime paths are unavailable; using the in-process renderer.";
            if (externalRenderer.running) {
                root._rendererFailed = true;
                root._rendererFailureReason = unavailable;
                root._rendererStopping = true;
                root.log.info("Stopping separate GPU renderer because its runtime paths are unavailable");
                externalRenderer.running = false;
            } else {
                root.failExternalRenderer(unavailable);
            }
            return;
        }

        var signature = root.gpuPlanSignature(plan);
        if (externalRenderer.running && root._startedRendererSignature !== signature) {
            root._rendererStopping = true;
            root.log.info("Restarting separate GPU renderer for changed GPU selection");
            externalRenderer.running = false;
            return;
        }

        if (!root.writeRendererConfig()) {
            var writeFailure = "Could not write the renderer configuration; using the in-process renderer.";
            if (externalRenderer.running) {
                root._rendererFailed = true;
                root._rendererFailureReason = writeFailure;
                root._rendererStopping = true;
                root.log.info("Stopping separate GPU renderer after configuration write failure");
                externalRenderer.running = false;
            } else {
                root.failExternalRenderer(writeFailure);
            }
            return;
        }

        // Mark the external renderer active before spawning it so the
        // in-process surface is removed first and layers never duplicate.
        root._externalRendererActive = true;
        if (!externalRenderer.running) {
            root.log.info("Starting separate GPU renderer:",
                plan.target.role, plan.target.kind);
            root._startedRendererSignature = signature;
            rendererStartGuard.restart();
            externalRenderer.running = true;
        }
    }

    function applyPluginData() {
        if (!root.pluginService || !root.pluginId)
            return;

        var result = ApertureConfiguration.settingsToConfig(root.readSettings());
        var errorsSignature = JSON.stringify(result.errors);
        var configText = JSON.stringify(result.config);
        root.migrateGpuPreference();
        var preference = ApertureGpu.normalizeGpuPreference(
            root.setting("gpuPreference", null),
            root.setting("useDiscreteGpu", false) === true);
        if (preference !== root.gpuPreference) {
            root._rendererFailed = false;
            root._rendererFailureReason = "";
        }
        root.gpuPreference = preference;

        if (errorsSignature !== root._lastLoggedErrors) {
            root._lastLoggedErrors = errorsSignature;
            for (var i = 0; i < result.errors.length; ++i)
                root.log.warn("configuration:", result.errors[i]);
            if (result.errors.length > 0)
                root.log.warn("Invalid Aperture settings were replaced with defaults.");
        }
        if (errorsSignature !== root._configErrorsSignature) {
            root._configErrorsSignature = errorsSignature;
            root.configErrors = result.errors;
        }

        // Skip re-propagating an identical configuration so a GPU-only toggle or
        // unrelated plugin-data write does not rebuild media layers.
        if (configText !== root._appliedConfigText) {
            root._appliedConfigText = configText;
            root.configuration = result.config;
            root.syncRendererMode();
            root.configurationApplied();
            return;
        }

        root.syncRendererMode();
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
        rendererStartGuard.stop();
        if (externalRenderer.running) {
            root._rendererStopping = true;
            externalRenderer.running = false;
        }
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

    FileView {
        id: rendererConfigWriter

        path: root.rendererConfigPath
        blockLoading: true
        blockWrites: false
        atomicWrites: true
        printErrors: false
    }

    Process {
        id: gpuProbe

        running: true
        command: ["/bin/sh", root.gpuProbeScript]

        stdout: StdioCollector {
            onStreamFinished: root.finishGpuProbe(text)
        }

        onExited: function (exitCode, exitStatus) {
            Qt.callLater(function () {
                if (!root._gpuProbeReady)
                    root.finishGpuProbe("");
            });
        }
    }

    Timer {
        id: rendererStartGuard

        interval: 2000
        repeat: false

        onTriggered: {
            if (!root._externalRendererActive || root._rendererStopping || externalRenderer.running)
                return;
            root._rendererFailed = true;
            root._externalRendererActive = false;
            root._rendererFailureReason =
                "Separate GPU renderer failed to start; using the in-process renderer.";
            root.log.warn(root._rendererFailureReason);
        }
    }

    Process {
        id: externalRenderer

        running: false
        command: [root.dmsExecutable, "qs", "-p", root.rendererEntry]
        // The GPU probe builds a target-specific offload environment. The
        // runtime config path is added here for the renderer.
        environment: root.rendererEnvironment

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => root.log.info("[renderer]", String(data).trim())
        }

        stderr: SplitParser {
            splitMarker: "\n"
            onRead: data => root.log.warn("[renderer]", String(data).trim())
        }

        onStarted: rendererStartGuard.stop()

        onExited: function (exitCode, exitStatus) {
            rendererStartGuard.stop();
            var wasStopping = root._rendererStopping;
            root._rendererStopping = false;
            root._startedRendererSignature = "";
            // Ensure the next start rewrites the config in case the runtime
            // file was removed while no renderer was running.
            root._rendererConfigText = "";

            if (wasStopping) {
                root.log.info("Separate GPU renderer stopped");
            } else {
                root._externalRendererActive = false;
                root._rendererFailed = true;
                root._rendererFailureReason = "Separate GPU renderer exited with code "
                    + exitCode + "; using the in-process renderer.";
                root.log.warn(root._rendererFailureReason);
            }

            // If the setting changed while the old renderer was stopping,
            // apply the new desired state now that the child is gone.
            Qt.callLater(root.syncRendererMode);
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
            // Explicit reload retries a renderer that previously failed or is
            // currently stopping because of an unavailable GPU selection.
            if (!root._rendererStopping) {
                root._rendererFailed = false;
                root._rendererFailureReason = "";
            }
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
            var rendererState = root._externalRendererActive
                ? (root._rendererStopping ? "stopping" : "external")
                : (root._rendererFailed ? "in-process-fallback" : "in-process");
            var activePlan = root.gpuPlan && root.gpuPlan.mode === "external"
                ? root.gpuPlan : null;
            return JSON.stringify({
                hasContent: root.hasContent,
                layers: root.configuration.wallpaper.layers,
                system: root.configuration.system,
                errors: root.configErrors,
                gpuPreference: root.gpuPreference,
                useDiscreteGpu: root.gpuPreference === "secondary",
                gpuTarget: root.gpuPlan ? root.gpuPlan.target : null,
                renderer: rendererState,
                rendererPid: root._externalRendererActive && externalRenderer.running
                    ? externalRenderer.processId : null,
                rendererTarget: (rendererState === "external" || rendererState === "stopping")
                    && activePlan ? activePlan.target : null,
                rendererError: root._rendererFailed
                    ? root._rendererFailureReason : ""
            });
        }
    }

    ApertureBackground {
        configuration: root.configuration
        renderActive: !root._externalRendererActive
    }
}
