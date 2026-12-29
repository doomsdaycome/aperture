import QtQuick
import "../plugin/modules/ApertureConfiguration.js" as ApertureConfiguration

Item {
    id: root
    visible: false

    property int failures: 0

    function check(condition, message) {
        if (condition)
            return;
        failures += 1;
        console.error("FAIL: " + message);
    }

    Component.onCompleted: {
        var defaults = ApertureConfiguration.defaultConfig();
        check(defaults.wallpaper.layers.length === 1, "default config has one layer");
        check(defaults.wallpaper.fit === "cover", "default fit is cover");
        check(defaults.system.maxWorkspace === 10, "default maxWorkspace is 10");

        var parsed = ApertureConfiguration.parseConfig(JSON.stringify({
            wallpaper: {
                layers: [
                    { path: "/tmp/first.jpg", fit: "contain", scale: 1.25, offset: { x: -10, y: 4 } },
                    { path: "/tmp/second.mp4", parallax: false, loop: false, active: false }
                ]
            },
            system: {
                maxWorkspace: 4,
                maxWorkspaceGroup: 2,
                animationEasing: "OutQuad"
            }
        }));
        check(parsed.errors.length === 0, "valid JSON has no errors");
        check(parsed.config.wallpaper.layers.length === 2, "two layers parsed");
        check(parsed.config.wallpaper.layers[0].scale === 1.25, "scale preserved");
        check(parsed.config.wallpaper.layers[1].parallax === false, "parallax preserved");
        check(parsed.config.system.maxWorkspace === 4, "system maxWorkspace parsed");

        var flat = ApertureConfiguration.configToSettings(parsed.config);
        check(flat.layerCount === 2, "configToSettings layerCount");
        check(flat.layer_0_scale === 125, "scale stored as percent");
        check(flat.layer_0_offsetX === "-10", "offset stored as string");

        var rebuilt = ApertureConfiguration.settingsToConfig(flat);
        check(rebuilt.errors.length === 0, "settings round-trip has no errors");
        check(rebuilt.config.wallpaper.layers[0].scale === 1.25, "settings round-trip scale");
        check(rebuilt.config.wallpaper.layers[1].active === false, "settings round-trip active");
        check(rebuilt.config.system.animationEasing === "OutQuad", "settings round-trip easing");

        var legacy = ApertureConfiguration.parseConfig(JSON.stringify({
            wallpaper: { path: "~/legacy.mp4", scale: 1.1 }
        }));
        var legacyFlat = ApertureConfiguration.configToSettings(legacy.config);
        check(legacyFlat.layerCount === 1, "legacy single layer converted");
        check(legacyFlat.layer_0_path === "~/legacy.mp4", "legacy path converted");
        check(legacyFlat.layer_0_scale === 110, "legacy scale converted to percent");

        var invalidSettings = ApertureConfiguration.settingsToConfig({
            layerCount: 1,
            "layer_0_path": "/tmp/test.jpg",
            "layer_0_scale": 50,
            "layer_0_offsetX": "not-a-number",
            maxWorkspace: 0
        });
        check(invalidSettings.errors.length >= 3, "invalid settings reported");
        check(invalidSettings.config.wallpaper.layers[0].scale === 1, "invalid scale falls back");
        check(invalidSettings.config.wallpaper.layers[0].offset.x === 0, "invalid offset falls back");
        check(invalidSettings.config.system.maxWorkspace === 10, "invalid maxWorkspace falls back");

        check(!ApertureConfiguration.hasWallpaperPath(defaults), "default config has no content");
        check(ApertureConfiguration.hasWallpaperPath(rebuilt.config), "configured config has content");

        var bomParsed = ApertureConfiguration.parseConfig("\uFEFF{\"wallpaper\":{\"path\":\"/tmp/bom.jpg\"}}");
        check(bomParsed.errors.length === 0, "UTF-8 BOM is ignored");
        check(bomParsed.config.wallpaper.layers[0].path === "/tmp/bom.jpg", "BOM config parsed");

        var unknownParsed = ApertureConfiguration.parseConfig(JSON.stringify({
            wallpaper: { path: "/tmp/ok.jpg", typo: 1 },
            extra: true
        }));
        check(unknownParsed.errors.length === 2, "unknown keys are reported");
        check(unknownParsed.config.wallpaper.layers[0].path === "/tmp/ok.jpg", "unknown keys do not discard valid values");

        check(ApertureConfiguration.isVideoPath("clip.MP4"), "video detection is case-insensitive");
        check(!ApertureConfiguration.isVideoPath("image.png"), "image is not video");
        check(ApertureConfiguration.workspaceCoordinates(1, 10, 2).horizontal === 0, "workspace 1 horizontal");
        check(ApertureConfiguration.workspaceCoordinates(11, 10, 2).vertical === 1, "workspace 11 vertical");
        check(Math.abs(ApertureConfiguration.parallaxShift(0, 100) - 50) < 0.0001, "parallax leading edge");
        check(Math.abs(ApertureConfiguration.parallaxShift(1, 100) + 50) < 0.0001, "parallax trailing edge");
        check(Math.abs(ApertureConfiguration.parallaxShift(0.5, 100)) < 0.0001, "parallax centered");

        if (failures > 0) {
            console.error("Aperture configuration tests failed: " + failures);
            Qt.exit(1);
        } else {
            console.log("Aperture configuration tests passed");
            Qt.exit(0);
        }
    }
}
