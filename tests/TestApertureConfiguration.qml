import QtQuick
import "../aperture/modules/common/ApertureConfiguration.js" as ApertureConfiguration
import "../aperture/modules/common/ApertureGeometry.js" as ApertureGeometry
import "../aperture/modules/common/ApertureGpu.js" as ApertureGpu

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

        // GPU selection is daemon plugin data, not part of the canonical
        // renderer configuration. It must not produce validation warnings or
        // be written back by configToSettings.
        var withGpuSwitch = ApertureConfiguration.settingsToConfig({
            layerCount: flat.layerCount,
            gpuPreference: "secondary",
            useDiscreteGpu: true,
            maxWorkspace: flat.maxWorkspace,
            maxWorkspaceGroup: flat.maxWorkspaceGroup,
            animated: flat.animated,
            animationDuration: flat.animationDuration,
            animationEasing: flat.animationEasing,
            "layer_0_path": flat.layer_0_path,
            "layer_0_fit": flat.layer_0_fit,
            "layer_0_scale": flat.layer_0_scale,
            "layer_0_parallax": flat.layer_0_parallax,
            "layer_0_offsetX": flat.layer_0_offsetX,
            "layer_0_offsetY": flat.layer_0_offsetY,
            "layer_0_loop": flat.layer_0_loop,
            "layer_0_active": flat.layer_0_active
        });
        check(withGpuSwitch.errors.length === 0, "GPU setting does not affect canonical config validation");
        check(withGpuSwitch.config.gpuPreference === undefined, "gpuPreference is not stored in canonical config");
        check(withGpuSwitch.config.useDiscreteGpu === undefined, "legacy GPU switch is not stored in canonical config");
        check(flat.gpuPreference === undefined && flat.useDiscreteGpu === undefined,
            "configToSettings does not emit GPU keys");

        check(ApertureGpu.normalizeGpuPreference("auto") === "auto", "auto GPU preference");
        check(ApertureGpu.normalizeGpuPreference("primary") === "primary", "primary GPU preference");
        check(ApertureGpu.normalizeGpuPreference("secondary") === "secondary", "secondary GPU preference");
        check(ApertureGpu.normalizeGpuPreference("integrated") === "primary", "integrated alias maps to primary");
        check(ApertureGpu.normalizeGpuPreference("discrete") === "secondary", "discrete alias maps to secondary");
        check(ApertureGpu.normalizeGpuPreference(null, true) === "secondary", "legacy discrete toggle maps to secondary");
        check(ApertureGpu.normalizeGpuPreference(null, false) === "auto", "invalid GPU preference falls back to auto");

        var probeText = [
            "gpu\tcard0\t0000:01:00.0\t0x10de\t0\tnvidia",
            "gpu\tcard1\t0000:05:00.0\t0x1002\t1\tamdgpu",
            "egl\t/vendor/glvnd/10_nvidia.json\tlibEGL_nvidia.so.0",
            "egl\t/vendor/glvnd/50_mesa.json\tlibEGL_mesa.so.0",
            ""
        ].join("\n");
        var inventory = ApertureGpu.parseGpuProbe(probeText);
        check(inventory.gpus.length === 2, "GPU probe parses two DRM cards");
        check(inventory.gpus[1].bootVga === true, "GPU probe parses boot VGA flag");
        check(inventory.eglVendors.length === 2, "GPU probe parses glvnd vendors");

        var autoPlan = ApertureGpu.buildGpuPlan(inventory, "auto", {});
        check(autoPlan.mode === "in-process" && autoPlan.error === "", "auto GPU plan stays in-process");
        check(Object.keys(autoPlan.environment).length === 0, "auto GPU plan has no environment overrides");

        var dmsEnvironment = {
            "__EGL_VENDOR_LIBRARY_FILENAMES": "/vendor/glvnd/50_mesa.json",
            "QT_FFMPEG_DECODING_HW_DEVICE_TYPES": "vaapi"
        };
        var primaryPlan = ApertureGpu.buildGpuPlan(inventory, "primary", dmsEnvironment);
        check(primaryPlan.mode === "in-process", "primary GPU already used by DMS stays in-process");
        check(primaryPlan.target.role === "primary" && primaryPlan.target.card === "card1",
            "primary GPU plan selects boot GPU");
        check(primaryPlan.error === "", "primary GPU plan has no error");

        var conflictingPrimary = ApertureGpu.buildGpuPlan(inventory, "primary", {
            "__EGL_VENDOR_LIBRARY_FILENAMES": "/vendor/glvnd/10_nvidia.json",
            "DRI_PRIME": "pci-0000_01_00_0"
        });
        check(conflictingPrimary.mode === "external", "conflicting inherited GPU environment uses separate renderer");
        check(conflictingPrimary.environment["DRI_PRIME"] === "pci-0000_05_00_0",
            "Mesa primary plan selects target PCI");
        check(conflictingPrimary.environment["__EGL_VENDOR_LIBRARY_FILENAMES"] === "/vendor/glvnd/50_mesa.json",
            "Mesa primary plan uses detected Mesa EGL vendor");
        check(conflictingPrimary.environment["__NV_PRIME_RENDER_OFFLOAD"] === "",
            "Mesa plan clears NVIDIA offload variable");
        check(conflictingPrimary.environment["QT_FFMPEG_DECODING_HW_DEVICE_TYPES"] === "vaapi",
            "Mesa plan requests VAAPI decode");

        var secondaryPlan = ApertureGpu.buildGpuPlan(inventory, "secondary", dmsEnvironment);
        check(secondaryPlan.mode === "external", "secondary NVIDIA plan uses separate renderer");
        check(secondaryPlan.target.role === "secondary" && secondaryPlan.target.kind === "nvidia",
            "secondary plan targets non-boot NVIDIA GPU");
        check(secondaryPlan.environment["__NV_PRIME_RENDER_OFFLOAD"] === "1",
            "NVIDIA plan enables PRIME offload");
        check(secondaryPlan.environment["__EGL_VENDOR_LIBRARY_FILENAMES"] === "/vendor/glvnd/10_nvidia.json",
            "NVIDIA plan uses detected NVIDIA EGL vendor");
        check(secondaryPlan.environment["DRI_PRIME"] === "", "NVIDIA plan clears Mesa DRI_PRIME");
        check(secondaryPlan.environment["QT_FFMPEG_DECODING_HW_DEVICE_TYPES"] === "cuda",
            "NVIDIA plan requests CUDA/NVDEC decode");

        var mesaSecondaryInventory = ApertureGpu.parseGpuProbe([
            "gpu\tcard0\t0000:01:00.0\t0x10de\t1\tnvidia",
            "gpu\tcard1\t0000:05:00.0\t0x1002\t0\tamdgpu",
            "egl\t/vendor/glvnd/10_nvidia.json\tlibEGL_nvidia.so.0",
            "egl\t/vendor/glvnd/50_mesa.json\tlibEGL_mesa.so.0",
            ""
        ].join("\n"));
        var mesaSecondaryPlan = ApertureGpu.buildGpuPlan(mesaSecondaryInventory, "secondary", {});
        check(mesaSecondaryPlan.target.kind === "mesa", "Mesa secondary GPU detected without vendor assumptions");
        check(mesaSecondaryPlan.environment["DRI_PRIME"] === "pci-0000_05_00_0",
            "Mesa secondary plan selects by PCI address");
        check(mesaSecondaryPlan.environment["__NV_PRIME_RENDER_OFFLOAD"] === "",
            "Mesa secondary plan clears NVIDIA offload");

        var singleIgpuInventory = ApertureGpu.parseGpuProbe([
            "gpu\tcard0\t0000:05:00.0\t0x1002\t1\tamdgpu",
            "egl\t/vendor/glvnd/50_mesa.json\tlibEGL_mesa.so.0",
            ""
        ].join("\n"));
        var singlePrimary = ApertureGpu.buildGpuPlan(singleIgpuInventory, "primary", {});
        check(singlePrimary.mode === "in-process" && singlePrimary.error === "",
            "single iGPU primary selection stays in-process without error");
        var singleSecondary = ApertureGpu.buildGpuPlan(singleIgpuInventory, "secondary", {});
        check(singleSecondary.mode === "in-process" && singleSecondary.error.indexOf("Only one GPU") === 0,
            "secondary selection on a single GPU falls back gracefully");

        var missingEglPlan = ApertureGpu.buildGpuPlan(
            { gpus: inventory.gpus, eglVendors: [] }, "secondary", {});
        check(missingEglPlan.mode === "in-process" && missingEglPlan.error.length > 0,
            "missing EGL vendor definition falls back gracefully");
        var noGpuPlan = ApertureGpu.buildGpuPlan({ gpus: [], eglVendors: [] }, "primary", {});
        check(noGpuPlan.mode === "in-process" && noGpuPlan.error.length > 0,
            "missing GPU inventory falls back gracefully");

        // The daemon serializes the canonical config for the standalone
        // renderer process; parsing it must be lossless and warning-free.
        var rendererText = JSON.stringify(rebuilt.config);
        var rendererParsed = ApertureConfiguration.parseConfig(rendererText);
        check(rendererParsed.errors.length === 0, "renderer config payload round-trips without errors");
        check(JSON.stringify(rendererParsed.config) === rendererText, "renderer config payload is stable");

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
        check(ApertureGeometry.workspaceCoordinates(1, 10, 2).horizontal === 0, "workspace 1 horizontal");
        check(ApertureGeometry.workspaceCoordinates(11, 10, 2).vertical === 1, "workspace 11 vertical");
        check(Math.abs(ApertureGeometry.parallaxShift(0, 100) - 50) < 0.0001, "parallax leading edge");
        check(Math.abs(ApertureGeometry.parallaxShift(1, 100) + 50) < 0.0001, "parallax trailing edge");
        check(Math.abs(ApertureGeometry.parallaxShift(0.5, 100)) < 0.0001, "parallax centered");
        check(ApertureGeometry.normalizeFit("invalid") === "cover", "invalid fit normalizes to cover");
        var rendered = ApertureGeometry.renderedDimensions("cover", 1920, 1080, 1920, 1080, 1.1);
        check(Math.abs(rendered.width - 2112) < 0.0001, "rendered width includes fit and scale");
        check(Math.abs(rendered.height - 1188) < 0.0001, "rendered height includes fit and scale");
        check(Math.abs(ApertureGeometry.availableMovement(rendered.width, 1920) - 192) < 0.0001,
            "available movement uses rendered overflow");

        if (failures > 0) {
            console.error("Aperture configuration tests failed: " + failures);
            Qt.exit(1);
        } else {
            console.log("Aperture configuration tests passed");
            Qt.exit(0);
        }
    }
}
