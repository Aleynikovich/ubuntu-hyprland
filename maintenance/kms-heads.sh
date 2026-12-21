#!/usr/bin/env bash
# Which display head (CRTC) drives which connector, read straight from the kernel. No root, changes nothing.
# The sign of stuck heads (docs/hyprland-desktop.md, "Taking a monitor off the shared dock"): a connector with
# status=disconnected that still has a CRTC_ID, while the CRTC is active. Run it twice: an fb= that changes means
# that head is being redrawn; a frozen fb= on an external that Hyprland reports at 0x0 means a frozen picture.
# Usage: maintenance/kms-heads.sh [/dev/dri/cardN]   (default: the card with an eDP connector)
set -euo pipefail
BIN="${XDG_CACHE_HOME:-$HOME/.cache}/hii/kms-heads"
SRC="$BIN.c"
mkdir -p "${BIN%/*}"
cat > "$SRC.new" <<'EOF'
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <xf86drm.h>
#include <xf86drmMode.h>

static const char *ctype(uint32_t t) {
    switch (t) {
    case DRM_MODE_CONNECTOR_DisplayPort: return "DP";
    case DRM_MODE_CONNECTOR_HDMIA: return "HDMI-A";
    case DRM_MODE_CONNECTOR_eDP: return "eDP";
    default: return "other";
    }
}

static long prop(int fd, uint32_t obj, uint32_t type, const char *name) {
    long val = -1;
    drmModeObjectProperties *p = drmModeObjectGetProperties(fd, obj, type);
    for (unsigned j = 0; p && j < p->count_props; j++) {
        drmModePropertyRes *pr = drmModeGetProperty(fd, p->props[j]);
        if (pr && !strcmp(pr->name, name))
            val = (long)p->prop_values[j];
        drmModeFreeProperty(pr);
    }
    drmModeFreeObjectProperties(p);
    return val;
}

int main(int argc, char **argv) {
    int fd = open(argv[1], O_RDWR | O_CLOEXEC);
    if (fd < 0) { perror(argv[1]); return 1; }
    drmSetClientCap(fd, DRM_CLIENT_CAP_ATOMIC, 1);
    drmSetClientCap(fd, DRM_CLIENT_CAP_UNIVERSAL_PLANES, 1);
    drmModeRes *r = drmModeGetResources(fd);
    if (!r) { perror("drmModeGetResources"); return 1; }
    printf("Heads:\n");
    for (int i = 0; i < r->count_crtcs; i++) {
        drmModeCrtc *c = drmModeGetCrtc(fd, r->crtcs[i]);
        printf("  crtc %u active=%ld %s fb=%u\n", c->crtc_id, prop(fd, c->crtc_id, DRM_MODE_OBJECT_CRTC, "ACTIVE"),
               c->mode_valid ? c->mode.name : "-", c->buffer_id);
        drmModeFreeCrtc(c);
    }
    printf("Connectors:\n");
    for (int i = 0; i < r->count_connectors; i++) {
        drmModeConnector *c = drmModeGetConnector(fd, r->connectors[i]);
        if (!c) continue;
        long crtc = prop(fd, c->connector_id, DRM_MODE_OBJECT_CONNECTOR, "CRTC_ID");
        const char *st = c->connection == DRM_MODE_CONNECTED ? "connected" : c->connection == DRM_MODE_DISCONNECTED ? "disconnected" : "unknown";
        printf("  %s-%u (id %u) %s CRTC_ID=%ld modes=%d%s\n", ctype(c->connector_type), c->connector_type_id, c->connector_id, st, crtc,
               c->count_modes, (c->connection == DRM_MODE_DISCONNECTED && crtc > 0) ? "   <-- stuck: disconnected but still holds a head" : "");
        drmModeFreeConnector(c);
    }
    return 0;
}
EOF
if ! cmp -s "$SRC.new" "$SRC" 2>/dev/null || [ ! -x "$BIN" ]; then
  mv "$SRC.new" "$SRC"
  gcc -O1 -o "$BIN" "$SRC" -I/usr/include/libdrm -ldrm
else
  rm -f "$SRC.new"
fi
card=${1:-}
if [ -z "$card" ]; then
  for c in /sys/class/drm/card*-eDP-*; do card=/dev/dri/$(basename "${c%%-eDP-*}"); break; done
fi
[ -n "$card" ] || { echo "No card with an eDP connector; pass /dev/dri/cardN" >&2; exit 1; }
exec "$BIN" "$card"
