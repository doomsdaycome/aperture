.pragma library

/*
 * Geometry, workspace, and parallax calculations shared by the rendering
 * components and tests. All functions are pure and stateless.
 */

var DEFAULT_MAX_WORKSPACE = 10;
var DEFAULT_MAX_WORKSPACE_GROUP = 1;
var VALID_FITS = ["cover", "contain", "fit_width", "fit_height", "original", "stretch"];

/*
 * Returns a supported fit mode, falling back to "cover".
 */
function normalizeFit(value) {
    return VALID_FITS.indexOf(value) >= 0 ? value : "cover";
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
