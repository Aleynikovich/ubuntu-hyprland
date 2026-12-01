#!/usr/bin/env bash
# Restart WE Manager when a monitor appears that Wallpaper Engine is not drawing on.
# Why: linux-wallpaperengine gets its outputs (--screen-root NAME) once at start and does not follow hotplug; the Odyssey is DP-1 on the
#   USB-C dock and HDMI-A-1 direct, so switching cables left it without a wallpaper (2026-12-01). WE Manager's "*" assignment covers every
#   output connected when it starts, so a restart is enough.
# Run by custom/execs.lua on every monitor.added. Log: journalctl --user -t wallpaper-follow-outputs
set -u
log() { logger -t wallpaper-follow-outputs "$*"; }

sleep 4   # let the output settle (and dock-link-check finish a retrain)
engine=$(ps -eo args | grep '[l]inux-wallpaperengine.bin')
[ -n "$engine" ] || exit 0   # no engine running (WE Manager not used, or still starting): nothing to follow

# Physical outputs only: virtual ones (no make/model) are skipped, as in hypr-sync-workspaces.
missing=$(hyprctl monitors -j | jq -r '.[] | select(.make != "" or .model != "") | .name' | while read -r n; do
  grep -q -- "--screen-root $n\( \|$\)" <<<"$engine" || echo "$n"
done)
[ -n "$missing" ] || [ -n "${FORCE:-}" ] || exit 0   # FORCE=1: restart anyway (testing)

log "no wallpaper on: $missing; restarting WE Manager"
pkill -x we-manager
for _ in $(seq 20); do pgrep -x we-manager >/dev/null || break; sleep 0.5; done
pkill -f '[l]inux-wallpaperengine.bin' 2>/dev/null
setsid -f "$HOME/.local/bin/ii-wallpaper-start" >/dev/null 2>&1
