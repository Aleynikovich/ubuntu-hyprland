#!/usr/bin/env bash
# Odyssey: retrain a degraded DisplayPort link through the USB-C dock, and switch to 240 Hz where the link offers it (HDMI 2.1).
# Why: booting with the dock plugged in sometimes trains the link at a lower rate; the NVIDIA driver then drops every mode that no longer
#   fits (seen 2026-12-01: only 3840x1080@60 and 2560x1440@120, no 5120x1440). Re-plugging the dock fixes it. This tries the software
#   equivalent once (output off, config reload turns it back on) and, if 5120x1440 is still missing, asks for a re-plug.
# Run by custom/execs.lua at login and on every monitor.added. Log: journalctl --user -t dock-link-check
set -u
DESC="Samsung Electric Company Odyssey G93SC"
WANT="5120x1440"
STAMP="${XDG_RUNTIME_DIR:-/tmp}/dock-link-check.last"
log() { logger -t dock-link-check "$*"; }

state() {   # absent | ok | degraded
  hyprctl monitors all -j | jq -r --arg d "$DESC" --arg w "$WANT" '
    map(select(.description | startswith($d))) | if length == 0 then "absent"
    elif (.[0].availableModes | map(startswith($w + "@")) | any) then "ok" else "degraded" end'
}

# 240 Hz only where the link advertises it (HDMI 2.1). The config asks for 120, because a 240 request through the USB-C dock is applied
# as an unadvertised mode and the screen stays black (2026-12-01).
upgrade() {
  hyprctl monitors -j | jq -e --arg d "$DESC" --arg w "$WANT" 'map(select(.description | startswith($d)))
    | .[0] | (.availableModes | index($w + "@240.00Hz")) and .refreshRate < 200' >/dev/null || return 0
  log "link advertises $WANT@240, switching to it"
  hyprctl eval "hl.monitor({ output = \"desc:$DESC\", mode = \"$WANT@240\", position = \"auto-center-up\", scale = 1 })" >/dev/null
}

sleep 3   # let the mode list settle after a hotplug
s=$(state)
[ "$s" = ok ] && upgrade
[ "$s" = degraded ] || exit 0

# Once per minute at most: the retrain itself fires monitor.added again.
now=$(date +%s); last=$(cat "$STAMP" 2>/dev/null || echo 0)
[ $((now - last)) -ge 60 ] || exit 0
echo "$now" > "$STAMP"

log "Odyssey up without $WANT, retraining (off, config reload)"
hyprctl eval "hl.monitor({ output = \"desc:$DESC\", disabled = true })" >/dev/null
sleep 2
hyprctl reload >/dev/null
sleep 4

if [ "$(state)" = degraded ]; then
  log "still degraded after retrain"
  notify-send -a "Display" -i video-display "Odyssey link degraded" "The dock only offers a reduced resolution. Re-plug the dock's USB-C cable at the laptop."
else
  log "retrain ok"; upgrade
fi
