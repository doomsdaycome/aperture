.pragma library

/*
 * Stateless helpers shared by the background components.
 *
 * Keep this file free of QML state and imports so it can be tested with the
 * Qt QML runtime (see tests/ApertureConfigurationTests.qml at the repository root).
 */

var DEFAULT_MAX_WORKSPACE = 10;
var DEFAULT_MAX_WORKSPACE_GROUP = 1;
var DEFAULT_ANIMATION_DURATION = 650;
var DEFAULT_ANIMATION_EASING = "OutCubic";
var DEFAULT_FIT = "cover";
var DEFAULT_SCALE = 1.0;
var DEFAULT_PARALLAX = true;

var MAX_WORKSPACE = 100;
var MAX_WORKSPACE_GROUP = 100;
var MAX_ANIMATION_DURATION = 60000;
var MAX_SCALE = 10;
var DEFAULT_LAYER_COUNT = 1;
var SCALE_PERCENT_MIN = 100;
var SCALE_PERCENT_MAX = 1000;

var VALID_FITS = ["cover", "contain", "fit_width", "fit_height", "original", "stretch"];
var VIDEO_EXTENSIONS = [
    "mp4", "m4v", "mkv", "webm", "mov", "avi", "ogv", "ogg",
    "flv", "wmv", "mpg", "mpeg", "ts", "m2ts", "3gp"
];
var VALID_EASINGS = [
    "Linear",
    "InQuad", "OutQuad", "InOutQuad",
    "InCubic", "OutCubic", "InOutCubic",
    "InQuart", "OutQuart", "InOutQuart",
    "InQuint", "OutQuint", "InOutQuint",
    "InSine", "OutSine", "InOutSine",
    "InExpo", "OutExpo", "InOutExpo",
    "InCirc", "OutCirc", "InOutCirc",
    "InElastic", "OutElastic", "InOutElastic",
    "InBack", "OutBack", "InOutBack",
    "InBounce", "OutBounce", "InOutBounce"
];

/*
 * Fresh copies of the default configuration. Each call returns new objects so
 * callers can never accidentally share or mutate the defaults.
 */
function defaultOffset() {
    return {
        x: 0,
        y: 0
    };
}

function defaultLayerConfig() {
    return {
        path: "",
        fit: DEFAULT_FIT,
        scale: DEFAULT_SCALE,
        parallax: DEFAULT_PARALLAX,
        offset: defaultOffset(),
        loop: true,
        active: true
    };
}

function defaultWallpaperConfig() {
    var wallpaper = defaultLayerConfig();
    wallpaper.layers = [defaultLayerConfig()];
    return wallpaper;
}

function defaultSystemConfig() {
    return {
        maxWorkspace: DEFAULT_MAX_WORKSPACE,
        maxWorkspaceGroup: DEFAULT_MAX_WORKSPACE_GROUP,
        animated: true,
        animationDuration: DEFAULT_ANIMATION_DURATION,
        animationEasing: DEFAULT_ANIMATION_EASING
    };
}

function defaultConfig() {
    return {
        wallpaper: defaultWallpaperConfig(),
        system: defaultSystemConfig()
    };
}

function defaultSettings() {
    var config = defaultConfig();
    return configToSettings(config);
}

/*
 * Converts the flat plugin-data keys used by the DMS settings UI into the
 * canonical configuration shape. Percent-based scale keys are converted to
 * the 1..10 scale used by the renderer. Invalid values are passed through to
 * normalizeConfig so they are reported and replaced by defaults in one place.
 */
function settingsToConfig(data) {
    var errors = [];
    var source = isPlainObject(data) ? data : {};
    var countValue = source.layerCount === undefined ? DEFAULT_LAYER_COUNT : source.layerCount;
    var count = countValue;

    if (typeof count === "string" && count.trim() !== "") {
        var parsedCount = Number(count);
        count = isFinite(parsedCount) ? parsedCount : count;
    }

    if (typeof count !== "number" || !isFinite(count) || Math.floor(count) !== count || count < 1) {
        errors.push("\"layerCount\" must be a whole number of at least 1; using the default value.");
        count = DEFAULT_LAYER_COUNT;
    }

    var layers = [];

    for (var i = 0; i < count; ++i) {
        var prefix = "layer_" + i + "_";
        var scaleValue = source[prefix + "scale"];

        layers.push({
            path: source[prefix + "path"] !== undefined ? source[prefix + "path"] : "",
            fit: source[prefix + "fit"] !== undefined ? source[prefix + "fit"] : DEFAULT_FIT,
            scale: scaleValue === undefined ? DEFAULT_SCALE : scalePercentToScale(scaleValue),
            parallax: source[prefix + "parallax"] !== undefined
                ? source[prefix + "parallax"] : DEFAULT_PARALLAX,
            offset: {
                x: scaleOffsetValue(source[prefix + "offsetX"]),
                y: scaleOffsetValue(source[prefix + "offsetY"])
            },
            loop: source[prefix + "loop"] !== undefined ? source[prefix + "loop"] : true,
            active: source[prefix + "active"] !== undefined ? source[prefix + "active"] : true
        });
    }

    var raw = {
        wallpaper: {
            layers: layers
        },
        system: {
            maxWorkspace: source.maxWorkspace !== undefined
                ? source.maxWorkspace : DEFAULT_MAX_WORKSPACE,
            maxWorkspaceGroup: source.maxWorkspaceGroup !== undefined
                ? source.maxWorkspaceGroup : DEFAULT_MAX_WORKSPACE_GROUP,
            animated: source.animated !== undefined ? source.animated : true,
            animationDuration: source.animationDuration !== undefined
                ? source.animationDuration : DEFAULT_ANIMATION_DURATION,
            animationEasing: source.animationEasing !== undefined
                ? source.animationEasing : DEFAULT_ANIMATION_EASING
        }
    };

    return {
        config: normalizeConfig(raw, errors),
        errors: errors
    };
}

/*
 * Flattens a validated configuration into plugin-data keys. Layer scale is
 * stored as an integer percentage (100 = 1.0x) so the DMS SliderSetting can
 * edit fractional scales without losing the decimal value.
 */
function configToSettings(config) {
    var normalized = normalizeConfig(config, []);
    var layers = normalized.wallpaper.layers;
    var result = {
        layerCount: layers.length,
        maxWorkspace: normalized.system.maxWorkspace,
        maxWorkspaceGroup: normalized.system.maxWorkspaceGroup,
        animated: normalized.system.animated,
        animationDuration: normalized.system.animationDuration,
        animationEasing: normalized.system.animationEasing
    };

    for (var i = 0; i < layers.length; ++i) {
        var layer = layers[i];
        var prefix = "layer_" + i + "_";

        result[prefix + "path"] = layer.path;
        result[prefix + "fit"] = layer.fit;
        result[prefix + "scale"] = scaleToPercent(layer.scale);
        result[prefix + "parallax"] = layer.parallax;
        result[prefix + "offsetX"] = String(layer.offset.x);
        result[prefix + "offsetY"] = String(layer.offset.y);
        result[prefix + "loop"] = layer.loop;
        result[prefix + "active"] = layer.active;
    }

    return result;
}

function scalePercentToScale(value) {
    if (typeof value === "number")
        return isFinite(value) ? value / 100 : value;

    if (typeof value === "string") {
        var text = value.trim();
        if (text === "")
            return DEFAULT_SCALE;

        var number = Number(text);
        return isFinite(number) ? number / 100 : value;
    }

    return value;
}

function scaleToPercent(scale) {
    var value = effectiveScale(scale);
    var percent = Math.round(value * 100);
    return Math.max(SCALE_PERCENT_MIN, Math.min(SCALE_PERCENT_MAX, percent));
}

function scaleOffsetValue(value) {
    if (value === undefined || value === null)
        return 0;

    if (typeof value === "string") {
        var text = value.trim();
        if (text === "")
            return 0;

        var number = Number(text);
        if (isFinite(number))
            return number;

        return value;
    }

    return value;
}

function hasWallpaperPath(config) {
    if (!config || !isPlainObject(config.wallpaper) || !Array.isArray(config.wallpaper.layers))
        return false;

    for (var i = 0; i < config.wallpaper.layers.length; ++i) {
        var path = config.wallpaper.layers[i] && config.wallpaper.layers[i].path;
        if (typeof path === "string" && path.length > 0)
            return true;
    }

    return false;
}

function isPlainObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
}

/*
 * Parses and validates a JSON configuration document.
 *
 * Returns { config, errors }:
 * - config always contains a complete, usable configuration.
 * - errors is a list of human readable problems. Invalid values fall back to
 *   their defaults so a single mistake cannot break the whole background.
 * - Empty or missing text is treated as "no configuration" and returns the
 *   defaults without an error.
 */
function parseConfig(text) {
    var result = {
        config: defaultConfig(),
        errors: []
    };

    if (text === undefined || text === null)
        return result;

    var source = String(text);
    if (source.charCodeAt(0) === 0xFEFF)
        source = source.slice(1);

    if (source.trim().length === 0)
        return result;

    var raw;
    try {
        raw = JSON.parse(source);
    } catch (error) {
        result.errors.push("Invalid JSON: " + (error && error.message ? error.message : String(error)));
        return result;
    }

    if (!isPlainObject(raw)) {
        result.errors.push("The configuration root must be a JSON object.");
        return result;
    }

    result.config = normalizeConfig(raw, result.errors);
    return result;
}

function normalizeConfig(raw, errors) {
    var config = defaultConfig();

    checkUnknownKeys(raw, ["$schema", "wallpaper", "system"], "", errors);

    if (raw.wallpaper !== undefined) {
        if (!isPlainObject(raw.wallpaper)) {
            errors.push("\"wallpaper\" must be an object; using wallpaper defaults.");
        } else {
            normalizeWallpaperConfig(raw.wallpaper, config.wallpaper, errors);
        }
    }

    if (raw.system !== undefined) {
        if (!isPlainObject(raw.system)) {
            errors.push("\"system\" must be an object; using system defaults.");
        } else {
            normalizeSystemConfig(raw.system, config.system, errors);
        }
    }

    return config;
}

function normalizeWallpaperConfig(raw, target, errors) {
    checkUnknownKeys(raw, [
        "path",
        "fit",
        "scale",
        "parallax",
        "offset",
        "loop",
        "active",
        "layers"
    ], "wallpaper.", errors);

    if (raw.path !== undefined)
        target.path = stringValue(raw.path, "wallpaper.path", target.path, errors);

    if (raw.fit !== undefined)
        target.fit = enumValue(raw.fit, "wallpaper.fit", VALID_FITS, target.fit, errors);

    if (raw.scale !== undefined)
        target.scale = numberInRange(
            raw.scale, "wallpaper.scale", 1, MAX_SCALE, target.scale, errors);

    if (raw.parallax !== undefined)
        target.parallax = booleanValue(
            raw.parallax, "wallpaper.parallax", target.parallax, errors);

    if (raw.offset !== undefined)
        target.offset = normalizeOffsetConfig(
            raw.offset, "wallpaper.offset", target.offset, errors);

    if (raw.loop !== undefined)
        target.loop = booleanValue(raw.loop, "wallpaper.loop", target.loop, errors);

    if (raw.active !== undefined)
        target.active = booleanValue(raw.active, "wallpaper.active", target.active, errors);

    var layers = null;

    if (raw.layers !== undefined) {
        if (!Array.isArray(raw.layers)) {
            errors.push("\"wallpaper.layers\" must be an array; using the single-layer settings.");
        } else if (raw.layers.length > 0) {
            layers = [];

            for (var i = 0; i < raw.layers.length; ++i) {
                var label = "wallpaper.layers[" + i + "]";

                if (!isPlainObject(raw.layers[i])) {
                    errors.push("\"" + label + "\" must be an object; layer ignored.");
                    continue;
                }

                var layer = defaultLayerConfig();
                normalizeLayerConfig(raw.layers[i], layer, label + ".", errors);
                layers.push(layer);
            }
        }
    }

    // Configurations written before layers existed use the top-level wallpaper
    // object as their only layer. An empty or fully invalid layers array also
    // falls back to that single layer.
    target.layers = layers && layers.length > 0 ? layers : [layerFromWallpaper(target)];
}

function normalizeLayerConfig(raw, target, prefix, errors) {
    checkUnknownKeys(raw, [
        "path",
        "fit",
        "scale",
        "parallax",
        "offset",
        "loop",
        "active"
    ], prefix, errors);

    if (raw.path !== undefined)
        target.path = stringValue(raw.path, prefix + "path", target.path, errors);

    if (raw.fit !== undefined)
        target.fit = enumValue(raw.fit, prefix + "fit", VALID_FITS, target.fit, errors);

    if (raw.scale !== undefined)
        target.scale = numberInRange(
            raw.scale, prefix + "scale", 1, MAX_SCALE, target.scale, errors);

    if (raw.parallax !== undefined)
        target.parallax = booleanValue(
            raw.parallax, prefix + "parallax", target.parallax, errors);

    if (raw.offset !== undefined)
        target.offset = normalizeOffsetConfig(
            raw.offset, prefix + "offset", target.offset, errors);

    if (raw.loop !== undefined)
        target.loop = booleanValue(raw.loop, prefix + "loop", target.loop, errors);

    if (raw.active !== undefined)
        target.active = booleanValue(raw.active, prefix + "active", target.active, errors);
}

function normalizeOffsetConfig(raw, label, fallback, errors) {
    var offset = defaultOffset();

    if (isPlainObject(fallback)) {
        var fallbackX = finiteNumber(fallback.x);
        var fallbackY = finiteNumber(fallback.y);
        offset.x = isFinite(fallbackX) ? fallbackX : 0;
        offset.y = isFinite(fallbackY) ? fallbackY : 0;
    }

    if (!isPlainObject(raw)) {
        errors.push("\"" + label + "\" must be an object with x and y numbers; using the default value.");
        return offset;
    }

    checkUnknownKeys(raw, ["x", "y"], label + ".", errors);

    if (raw.x !== undefined)
        offset.x = numberValue(raw.x, label + ".x", offset.x, errors);

    if (raw.y !== undefined)
        offset.y = numberValue(raw.y, label + ".y", offset.y, errors);

    return offset;
}

/*
 * Returns an independent copy of the legacy top-level wallpaper settings in
 * the shape used by the layer renderer.
 */
function layerFromWallpaper(wallpaper) {
    return {
        path: wallpaper.path,
        fit: wallpaper.fit,
        scale: wallpaper.scale,
        parallax: wallpaper.parallax,
        offset: {
            x: wallpaper.offset.x,
            y: wallpaper.offset.y
        },
        loop: wallpaper.loop,
        active: wallpaper.active
    };
}

function normalizeSystemConfig(raw, target, errors) {
    checkUnknownKeys(raw, [
        "maxWorkspace",
        "maxWorkspaceGroup",
        "animated",
        "animationDuration",
        "animationEasing"
    ], "system.", errors);

    if (raw.maxWorkspace !== undefined)
        target.maxWorkspace = integerInRange(
            raw.maxWorkspace, "system.maxWorkspace", 1, MAX_WORKSPACE, target.maxWorkspace, errors);

    if (raw.maxWorkspaceGroup !== undefined)
        target.maxWorkspaceGroup = integerInRange(
            raw.maxWorkspaceGroup, "system.maxWorkspaceGroup",
            1, MAX_WORKSPACE_GROUP, target.maxWorkspaceGroup, errors);

    if (raw.animated !== undefined)
        target.animated = booleanValue(raw.animated, "system.animated", target.animated, errors);

    if (raw.animationDuration !== undefined)
        target.animationDuration = integerInRange(
            raw.animationDuration, "system.animationDuration",
            0, MAX_ANIMATION_DURATION, target.animationDuration, errors);

    if (raw.animationEasing !== undefined)
        target.animationEasing = enumValue(
            raw.animationEasing, "system.animationEasing",
            VALID_EASINGS, target.animationEasing, errors);
}

function checkUnknownKeys(object, allowedKeys, prefix, errors) {
    var keys = Object.keys(object);

    for (var i = 0; i < keys.length; ++i) {
        if (allowedKeys.indexOf(keys[i]) < 0)
            errors.push("Unknown setting \"" + prefix + keys[i] + "\" was ignored.");
    }
}

function stringValue(value, label, fallback, errors) {
    if (typeof value === "string")
        return value;

    errors.push("\"" + label + "\" must be a string; using the default value.");
    return fallback;
}

function booleanValue(value, label, fallback, errors) {
    if (typeof value === "boolean")
        return value;

    errors.push("\"" + label + "\" must be true or false; using the default value.");
    return fallback;
}

function numberValue(value, label, fallback, errors) {
    if (typeof value !== "number" || !isFinite(value)) {
        errors.push("\"" + label + "\" must be a number; using the default value.");
        return fallback;
    }

    return value;
}

function numberInRange(value, label, minimum, maximum, fallback, errors) {
    if (typeof value !== "number" || !isFinite(value)) {
        errors.push("\"" + label + "\" must be a number; using the default value.");
        return fallback;
    }

    if (value < minimum || value > maximum) {
        errors.push("\"" + label + "\" must be between " + minimum + " and " + maximum
                    + "; using the default value.");
        return fallback;
    }

    return value;
}

function integerInRange(value, label, minimum, maximum, fallback, errors) {
    if (typeof value !== "number" || !isFinite(value) || Math.floor(value) !== value) {
        errors.push("\"" + label + "\" must be a whole number; using the default value.");
        return fallback;
    }

    if (value < minimum || value > maximum) {
        errors.push("\"" + label + "\" must be between " + minimum + " and " + maximum
                    + "; using the default value.");
        return fallback;
    }

    return value;
}

function enumValue(value, label, allowedValues, fallback, errors) {
    if (typeof value === "string" && allowedValues.indexOf(value) >= 0)
        return value;

    errors.push("\"" + label + "\" must be one of: " + allowedValues.join(", ")
                + "; using the default value.");
    return fallback;
}

/*
 * Converts a Qt file URL into a local filesystem path for FileView.
 */
function pathFromUrl(url) {
    if (!url)
        return "";

    var text = String(url);
    if (text.indexOf("file://") !== 0)
        return text;

    var path = text.slice("file://".length);
    try {
        path = decodeURIComponent(path);
    } catch (error) {
        // Keep the original text if it is not valid percent-encoding.
    }

    return path;
}

/*
 * Resolves a configured wallpaper path to a URL.
 *
 * - Absolute URLs (file://, https://, qrc:, ...) are returned unchanged.
 * - "~" and "~/..." are expanded when a home directory is supplied.
 * - Absolute filesystem paths become file:// URLs.
 * - Relative paths are resolved against baseDirectory when one is supplied.
 * - Anything else is returned unchanged and resolved by Qt.
 */
function sourceUrl(path, home, baseDirectory) {
    if (!path)
        return "";

    // Already an absolute URL with a scheme.
    if (/^[A-Za-z][A-Za-z0-9+.-]*:/.test(path))
        return path;

    if (home && (path === "~" || path.indexOf("~/") === 0)) {
        var homeBase = String(home).replace(/\/+$/, "");
        return "file://" + homeBase + path.slice(1);
    }

    if (path.charAt(0) === "/")
        return "file://" + path;

    if (baseDirectory) {
        var directory = String(baseDirectory).replace(/\/+$/, "");
        return "file://" + directory + "/" + path;
    }

    return path;
}

/*
 * Returns the factor used to scale a source of sourceWidth x sourceHeight
 * into a targetWidth x targetHeight viewport.
 *
 * "cover" (and unknown values) fills the viewport while preserving aspect
 * ratio, "contain" fits inside it, and the "fit_*"/"original" modes match the
 * names used by the wallpaper components. "stretch" is handled by the caller
 * because it does not preserve the source aspect ratio.
 */
function fitScale(fit, sourceWidth, sourceHeight, targetWidth, targetHeight) {
    if (!(sourceWidth > 0) || !(sourceHeight > 0) || !(targetWidth > 0) || !(targetHeight > 0))
        return 1;

    var sx = targetWidth / sourceWidth;
    var sy = targetHeight / sourceHeight;

    switch (normalizeFit(fit)) {
    case "contain":
        return Math.min(sx, sy);
    case "fit_width":
        return sx;
    case "fit_height":
        return sy;
    case "original":
        return 1;
    case "stretch":
        return 1;
    default:
        return Math.max(sx, sy);
    }
}

/*
 * Returns a finite number, or NaN for anything that cannot be converted.
 */
function finiteNumber(value) {
    var number = Number(value);
    return isFinite(number) ? number : NaN;
}

/*
 * Normalizes an integer configuration value.
 *
 * Invalid values (NaN, infinity, empty strings) and values below minValue
 * fall back to the supplied default. Decimals are truncated.
 */
function integerAtLeast(value, minValue, fallback) {
    var number = Math.floor(finiteNumber(value));
    if (!isFinite(number) || number < minValue)
        return fallback;

    return number;
}

/*
 * Returns a usable wallpaper scale. A scale below 1 would expose the screen
 * background, so it is treated as 1.
 */
function effectiveScale(value) {
    var scale = finiteNumber(value);
    if (!isFinite(scale) || scale < 1)
        return 1;

    return scale;
}

/*
 * Returns a supported fit mode, falling back to "cover".
 */
function normalizeFit(value) {
    return VALID_FITS.indexOf(value) >= 0 ? value : DEFAULT_FIT;
}

/*
 * Returns true when the path looks like a video file. Query strings and URL
 * fragments are ignored and the extension check is case-insensitive.
 */
function isVideoPath(path) {
    if (!path)
        return false;

    var text = String(path).split(/[?#]/)[0];
    var slash = Math.max(text.lastIndexOf("/"), text.lastIndexOf("\\"));
    var name = text.slice(slash + 1);
    var dot = name.lastIndexOf(".");

    if (dot < 0 || dot === name.length - 1)
        return false;

    return VIDEO_EXTENSIONS.indexOf(name.slice(dot + 1).toLowerCase()) >= 0;
}

/*
 * Calculates the workspace coordinates used by the parallax system.
 *
 * Hyprland workspace ids are one-based while the coordinate system is
 * zero-based:
 *
 *     horizontal = (workspaceId - 1) % maxWorkspace
 *     vertical   = floor((workspaceId - 1) / maxWorkspace)
 *
 * The vertical coordinate is clamped to maxWorkspaceGroup - 1 so workspaces
 * beyond the configured grid cannot move the wallpaper past its boundary.
 * Horizontal coordinates are already bounded by the modulo operation.
 */
function workspaceCoordinates(workspaceId, maxWorkspace, maxWorkspaceGroup) {
    var columns = integerAtLeast(maxWorkspace, 1, DEFAULT_MAX_WORKSPACE);
    var rows = integerAtLeast(maxWorkspaceGroup, 1, DEFAULT_MAX_WORKSPACE_GROUP);

    var id = Math.floor(finiteNumber(workspaceId));
    if (!isFinite(id) || id < 1)
        id = 1;

    var zeroBasedWorkspace = id - 1;
    var vertical = Math.floor(zeroBasedWorkspace / columns);
    if (vertical > rows - 1)
        vertical = rows - 1;

    return {
        horizontal: zeroBasedWorkspace % columns,
        vertical: vertical
    };
}

/*
 * Returns the size of the wallpaper after applying the configured scale.
 */
function scaledDimension(viewportSize, scale) {
    var viewport = finiteNumber(viewportSize);
    if (!isFinite(viewport) || viewport < 0)
        viewport = 0;

    return viewport * effectiveScale(scale);
}

/*
 * Legacy scale-only movement boundary. It only knows about scale, so layer
 * rendering uses renderedDimensions() and availableMovement() instead: fit
 * mode, source dimensions and scale all determine the actual overflow.
 */
function movementBoundary(viewportSize, scale) {
    var viewport = finiteNumber(viewportSize);
    if (!isFinite(viewport) || viewport < 0)
        viewport = 0;

    return Math.max(0, scaledDimension(viewport, scale) - viewport);
}

/*
 * Returns a non-negative finite number, or 0 for invalid values.
 */
function nonNegativeNumber(value) {
    var number = finiteNumber(value);
    if (!isFinite(number) || number < 0)
        return 0;

    return number;
}

/*
 * Computes the final rendered size of one layer.
 *
 * The source is first fitted into the viewport with the configured fit mode
 * (using the whole viewport for "stretch"), then multiplied by the layer scale.
 * "stretch" fills the viewport, "cover" fills it while preserving aspect ratio
 * and may overflow, and the other modes fit inside or keep the source size.
 */
function renderedDimensions(fit, sourceWidth, sourceHeight, viewportWidth, viewportHeight, scale) {
    var fitName = normalizeFit(fit);
    var width = nonNegativeNumber(viewportWidth);
    var height = nonNegativeNumber(viewportHeight);
    var sourceW = nonNegativeNumber(sourceWidth);
    var sourceH = nonNegativeNumber(sourceHeight);
    var factor = effectiveScale(scale);
    var fitFactor = 1;
    var fittedWidth;
    var fittedHeight;

    if (fitName === "stretch") {
        fittedWidth = width;
        fittedHeight = height;
    } else {
        fitFactor = fitScale(fitName, sourceW, sourceH, width, height);
        fittedWidth = sourceW * fitFactor;
        fittedHeight = sourceH * fitFactor;
    }

    return {
        width: fittedWidth * factor,
        height: fittedHeight * factor,
        fittedWidth: fittedWidth,
        fittedHeight: fittedHeight,
        contentScale: fitFactor,
        scale: factor
    };
}

/*
 * Returns the part of a rendered image that lies beyond the viewport along one
 * axis. This is the total distance the image can move while still covering the
 * viewport; images smaller than the viewport have no movement range.
 */
function availableMovement(renderedSize, viewportSize) {
    var rendered = nonNegativeNumber(renderedSize);
    var viewport = nonNegativeNumber(viewportSize);
    return Math.max(0, rendered - viewport);
}

/*
 * Returns the viewport position of a centered image along one axis.
 */
function centeredPosition(renderedSize, viewportSize) {
    return (nonNegativeNumber(viewportSize) - nonNegativeNumber(renderedSize)) / 2;
}

/*
 * Maps an axis workspace coordinate to a normalized progress value in 0..1.
 *
 * With a single coordinate (steps === 0) the progress is 0.5 so the image stays
 * centered. Otherwise the first coordinate is 0 and the last is 1.
 */
function workspaceProgress(coordinate, count) {
    var steps = integerAtLeast(count, 1, 1) - 1;
    if (steps === 0)
        return 0.5;

    var position = Math.floor(finiteNumber(coordinate));
    if (!isFinite(position) || position < 0)
        position = 0;
    else if (position > steps)
        position = steps;

    return position / steps;
}

/*
 * Returns the parallax shift relative to the centered image position.
 *
 * Progress 0 moves the image to its leading edge (positive shift), progress 1
 * to its trailing edge (negative shift), and progress 0.5 stays centered. The
 * total travel is half the available overflow on each side of the center, so
 * the full movement range is 2 * (overflow / 2) = overflow.
 */
function parallaxShift(progress, overflow) {
    var travel = finiteNumber(overflow);
    if (!isFinite(travel) || travel <= 0)
        return 0;

    var value = finiteNumber(progress);
    if (!isFinite(value))
        value = 0.5;
    else if (value < 0)
        value = 0;
    else if (value > 1)
        value = 1;

    return travel * (0.5 - value);
}

/*
 * Maps a zero-based workspace coordinate to a centered parallax shift.
 *
 * The first coordinate aligns the image's leading edge with the viewport and
 * the last coordinate aligns its trailing edge. When an axis has only one
 * coordinate, the image stays centered. Offsets are always derived from the
 * current coordinate rather than accumulated; movement is deterministic across
 * workspace transitions.
 */
function parallaxOffset(coordinate, count, boundary) {
    var travel = finiteNumber(boundary);
    if (!isFinite(travel) || travel <= 0)
        return 0;

    return parallaxShift(workspaceProgress(coordinate, count), travel);
}

/*
 * Returns one component of an offset value ({x, y} or a two element array).
 * Invalid or missing components fall back to 0.
 */
function offsetComponent(offset, axis) {
    var value;
    var isY = axis === "y";

    if (Array.isArray(offset)) {
        value = offset[isY ? 1 : 0];
    } else if (offset !== null && typeof offset === "object") {
        value = isY ? offset.y : offset.x;
    }

    var number = finiteNumber(value);
    return isFinite(number) ? number : 0;
}
