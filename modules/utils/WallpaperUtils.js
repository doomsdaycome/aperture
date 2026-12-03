.pragma library

/*
 * Stateless helpers shared by the wallpaper components.
 *
 * Keep this file free of QML state and imports so it can be unit tested with
 * qmltestrunner (see tests/tst_wallpaper_utils.qml).
 */

/*
 * Resolves a configured wallpaper path to a URL.
 *
 * - Absolute URLs (file://, https://, qrc:, ...) are returned unchanged.
 * - Absolute filesystem paths become file:// URLs.
 * - "~" and "~/..." are expanded when a home directory is supplied.
 * - Anything else is returned unchanged and resolved by Qt.
 */
function sourceUrl(path, home) {
    if (!path)
        return "";

    // Already an absolute URL with a scheme.
    if (/^[A-Za-z][A-Za-z0-9+.-]*:/.test(path))
        return path;

    if (home && (path === "~" || path.indexOf("~/") === 0)) {
        var base = String(home).replace(/\/+$/, "");
        return "file://" + base + path.slice(1);
    }

    if (path.charAt(0) === "/")
        return "file://" + path;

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

    switch (fit) {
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
 * Clamps an index to a fixed-size list. Returns -1 for an empty list.
 */
function clampIndex(index, count) {
    if (!(count > 0))
        return -1;

    var value = Math.floor(Number(index));
    if (!isFinite(value))
        value = 0;

    return Math.min(Math.max(value, 0), count - 1);
}

/*
 * Converts a 1-based Hyprland workspace id to a zero-based parallax step,
 * clamped to workspaceLimit.
 */
function workspaceIndex(workspaceId, workspaceLimit) {
    var limit = Math.floor(Number(workspaceLimit));
    if (!isFinite(limit) || limit < 1)
        limit = 1;

    var id = Math.floor(Number(workspaceId));
    if (!isFinite(id) || id < 1)
        id = 1;

    return Math.min(id, limit) - 1;
}

/*
 * Returns the scale needed to keep the wallpaper covering the viewport at the
 * maximum parallax shift, without shrinking below scaleFactor or 1.
 *
 * One extra pixel is added as a safety margin so fractional item sizes cannot
 * expose a seam at the screen edge.
 */
function parallaxScale(scaleFactor, shiftWidth, workspaceLimit, viewportSize) {
    var limit = Math.floor(Number(workspaceLimit));
    if (!isFinite(limit) || limit < 1)
        limit = 1;

    var steps = limit - 1;
    var shift = Math.max(0, Number(shiftWidth) || 0);
    var scale = Number(scaleFactor);
    if (!isFinite(scale))
        scale = 1;

    if (!(viewportSize > 0))
        return Math.max(1, scale);

    var totalShift = shift * steps;
    var required = 1 + (totalShift > 0 ? (totalShift + 1) / viewportSize : 0);
    return Math.max(1, scale, required);
}
