.pragma library

/*
 * GPU preference, detection, and renderer-target planning helpers shared by
 * the daemon, settings page, and tests.
 *
 * The probe parser consumes the tab-separated inventory produced by
 * scripts/aperture-gpu-probe.sh. Environment values are consumed only by the
 * standalone ApertureRenderer process.
 */

var DEFAULT_GPU_PREFERENCE = "auto";
var GPU_PREFERENCES = ["auto", "primary", "secondary"];

/*
 * Normalizes the stored GPU preference. Older explicit values and the
 * original boolean useDiscreteGpu key are still honored so existing plugin
 * settings keep working after upgrading.
 */
function normalizeGpuPreference(value, legacyUseDiscreteGpu) {
    if (value === "integrated")
        value = "primary";
    else if (value === "discrete")
        value = "secondary";

    if (typeof value === "string" && GPU_PREFERENCES.indexOf(value) !== -1)
        return value;
    if (legacyUseDiscreteGpu === true)
        return "secondary";
    return DEFAULT_GPU_PREFERENCE;
}

/*
 * Parses the tab-separated GPU probe output emitted by ApertureDaemon.
 * Lines beginning with "gpu" describe DRM cards; lines beginning with "egl"
 * describe installed glvnd EGL vendor definitions.
 */
function parseGpuProbe(text) {
    var inventory = {
        gpus: [],
        eglVendors: []
    };
    if (typeof text !== "string" || text.length === 0)
        return inventory;

    var lines = text.split(/\r?\n/);
    for (var i = 0; i < lines.length; ++i) {
        if (!lines[i])
            continue;
        var parts = lines[i].split("\t");
        if (parts[0] === "gpu" && parts.length >= 6 && parts[1]) {
            inventory.gpus.push({
                card: parts[1],
                pci: parts[2] || "",
                vendor: parts[3] || "",
                bootVga: parts[4] === "1",
                driver: parts[5] || ""
            });
        } else if (parts[0] === "egl" && parts.length >= 2 && parts[1]) {
            inventory.eglVendors.push({
                path: parts[1],
                libraryPath: parts[2] || ""
            });
        }
    }
    return inventory;
}

function usesNvidiaOffload(gpu) {
    var driver = String(gpu && gpu.driver || "").toLowerCase();
    return driver === "nvidia";
}

function findEglVendor(inventory, nvidiaTarget) {
    var vendors = inventory && Array.isArray(inventory.eglVendors) ? inventory.eglVendors : [];
    var fallback = null;
    for (var i = 0; i < vendors.length; ++i) {
        var vendor = vendors[i];
        if (!vendor || !vendor.path)
            continue;
        var haystack = (String(vendor.path) + " " + String(vendor.libraryPath || "")).toLowerCase();
        if (nvidiaTarget) {
            if (haystack.indexOf("nvidia") !== -1)
                return vendor;
        } else if (haystack.indexOf("mesa") !== -1) {
            return vendor;
        } else if (!fallback && haystack.indexOf("nvidia") === -1) {
            fallback = vendor;
        }
    }
    return nvidiaTarget ? null : fallback;
}

function pciPrimeValue(pciAddress) {
    var pci = String(pciAddress || "").trim();
    if (!pci)
        return "";
    return "pci-" + pci.replace(/[:.]/g, "_");
}

function gpuTargetSummary(gpu, role, nvidia) {
    return {
        role: role,
        card: String(gpu.card || ""),
        pci: String(gpu.pci || ""),
        vendor: String(gpu.vendor || ""),
        driver: String(gpu.driver || ""),
        kind: nvidia ? "nvidia" : "mesa"
    };
}

/*
 * Decides whether the parent DMS process already uses the selected primary
 * GPU without any offload override. Keeping that choice in-process avoids a
 * second process and preserves DMS's own decode/rendering environment.
 */
function gpuNeedsExternalProcess(inheritedEnvironment, role, nvidia, eglVendor) {
    if (role !== "primary")
        return true;

    var environment = inheritedEnvironment && typeof inheritedEnvironment === "object"
        ? inheritedEnvironment : {};
    var prime = String(environment["__NV_PRIME_RENDER_OFFLOAD"] || "").trim();
    var glx = String(environment["__GLX_VENDOR_LIBRARY_NAME"] || "").trim().toLowerCase();
    var driPrime = String(environment["DRI_PRIME"] || "").trim();
    var eglList = String(environment["__EGL_VENDOR_LIBRARY_FILENAMES"] || "").trim();

    if (nvidia) {
        if (driPrime.length > 0)
            return true;
        if (glx.length > 0 && glx !== "nvidia")
            return true;
        if (prime.length > 0 && prime !== "0" && prime !== "1")
            return true;
        if (eglList.length > 0 && (!eglVendor || eglList !== eglVendor.path))
            return true;
        return false;
    }

    if (prime.length > 0 && prime !== "0")
        return true;
    if (glx.length > 0 && glx !== "mesa")
        return true;
    if (driPrime.length > 0)
        return true;
    if (eglList.length > 0 && (!eglVendor || eglList !== eglVendor.path))
        return true;
    return false;
}

function buildGpuEnvironment(gpu, role, nvidia, eglVendor) {
    var environment = {};
    if (nvidia) {
        environment["__NV_PRIME_RENDER_OFFLOAD"] = "1";
        environment["__GLX_VENDOR_LIBRARY_NAME"] = "nvidia";
        environment["__VK_LAYER_NV_optimus"] = "NVIDIA_only";
        environment["__EGL_VENDOR_LIBRARY_FILENAMES"] = eglVendor.path;
        environment["DRI_PRIME"] = "";
        environment["QT_FFMPEG_DECODING_HW_DEVICE_TYPES"] = "cuda";
    } else {
        environment["__NV_PRIME_RENDER_OFFLOAD"] = "";
        environment["__GLX_VENDOR_LIBRARY_NAME"] = "";
        environment["__VK_LAYER_NV_optimus"] = "";
        environment["__EGL_VENDOR_LIBRARY_FILENAMES"] = eglVendor.path;
        environment["DRI_PRIME"] = pciPrimeValue(gpu.pci);
        environment["QT_FFMPEG_DECODING_HW_DEVICE_TYPES"] = "vaapi";
    }
    environment["QT_FFMPEG_ENCODING_HW_DEVICE_TYPES"] = "";
    return environment;
}

/*
 * Converts the detected DRM/glvnd inventory and the requested preference into
 * a renderer plan. "auto" always stays in-process on the DMS default GPU.
 * Explicit choices select the boot/default GPU ("primary") or another
 * detected GPU ("secondary"). They run in-process when they already match
 * DMS's inherited environment, or otherwise describe the environment and
 * target for one separate renderer process. Unavailable choices fall back to
 * the in-process renderer with a human-readable error instead of failing.
 */
function buildGpuPlan(inventory, preference, inheritedEnvironment) {
    var normalizedPreference = normalizeGpuPreference(preference);
    var plan = {
        preference: normalizedPreference,
        mode: "in-process",
        target: null,
        environment: {},
        error: ""
    };

    if (normalizedPreference === "auto")
        return plan;

    var gpus = inventory && Array.isArray(inventory.gpus) ? inventory.gpus.slice(0) : [];
    if (gpus.length === 0) {
        plan.error = "No GPU information was detected; using the default in-process renderer.";
        return plan;
    }

    var primaryIndex = -1;
    for (var i = 0; i < gpus.length; ++i) {
        if (gpus[i] && gpus[i].bootVga === true) {
            primaryIndex = i;
            break;
        }
    }
    if (primaryIndex < 0)
        primaryIndex = 0;
    var primary = gpus[primaryIndex];

    var role = normalizedPreference;
    var target = primary;
    if (role === "secondary") {
        target = null;
        for (var j = 0; j < gpus.length; ++j) {
            if (j !== primaryIndex && gpus[j]) {
                target = gpus[j];
                break;
            }
        }
        if (!target) {
            plan.error = "Only one GPU was detected; using it in-process instead of selecting a secondary GPU.";
            return plan;
        }
    }

    var nvidia = usesNvidiaOffload(target);
    var eglVendor = findEglVendor(inventory, nvidia);
    plan.target = gpuTargetSummary(target, role, nvidia);

    if (!gpuNeedsExternalProcess(inheritedEnvironment, role, nvidia, eglVendor))
        return plan;

    if (!eglVendor) {
        plan.target = null;
        plan.error = "No "
            + (nvidia ? "NVIDIA" : "Mesa-compatible")
            + " glvnd EGL vendor definition was found; using the default in-process renderer.";
        return plan;
    }

    plan.mode = "external";
    plan.environment = buildGpuEnvironment(target, role, nvidia, eglVendor);
    return plan;
}
