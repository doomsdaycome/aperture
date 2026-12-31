#!/bin/sh
# Reports DRM GPUs and glvnd EGL vendor definitions for Aperture's GPU planner.
# Output is tab-separated so ApertureGpu.parseGpuProbe can parse it
# without depending on vendor names, PCI identifiers, or fixed driver paths.

for dev in /sys/class/drm/card*/device; do
    [ -r "$dev/vendor" ] || continue
    card=${dev%/device}
    card=${card##*/}
    pci=$(readlink -f "$dev" 2>/dev/null)
    pci=${pci##*/}
    IFS= read -r vendor < "$dev/vendor" || continue
    boot=0
    if [ -r "$dev/boot_vga" ]; then
        IFS= read -r boot < "$dev/boot_vga"
    fi
    driver=""
    if [ -e "$dev/driver" ]; then
        driver=$(readlink -f "$dev/driver" 2>/dev/null)
        driver=${driver##*/}
    fi
    printf 'gpu\t%s\t%s\t%s\t%s\t%s\n' "$card" "$pci" "$vendor" "$boot" "$driver"
done

for dir in /usr/share/glvnd/egl_vendor.d /etc/glvnd/egl_vendor.d; do
    for file in "$dir"/*.json; do
        [ -r "$file" ] || continue
        library=$(sed -n 's/.*"library_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$file" | head -n 1)
        printf 'egl\t%s\t%s\n' "$file" "$library"
    done
done
