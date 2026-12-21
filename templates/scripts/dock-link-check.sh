#!/usr/bin/env bash
# Odyssey: retrain a degraded DisplayPort link through the USB-C dock, then hand over to desk-layout.sh (modes, 240 Hz on HDMI 2.1, placement).
# Why: booting with the dock plugged in sometimes trains the link at a lower rate; the NVIDIA driver then drops every mode that no longer
#   fits (seen 2026-12-01: only 3840x1080@60 and 2560x1440@120, no 5120x1440). Re-plugging the dock fixes it. This tries the software
#   equivalent once (output off, config reload turns it back on) and, if 5120x1440 is still missing, asks for a re-plug.
# Not when another external monitor is connected (the ZOWIE, 2026-12-21): the dock then splits one DisplayPort link between them (MST) and
#   offers the Odyssey at most 3840x1080@120. A retrain cannot change that, so it only says so, once, and points at the laptop's HDMI port.
# Run by custom/execs.lua at login, on every monitor.added and on config.reloaded. Log: journalctl --user -t dock-link-check
set -u
DESC="Samsung Electric Company Odyssey G93SC"
WANT="5120x1440"
STAMP="${XDG_RUNTIME_DIR:-/tmp}/dock-link-check.last"
SHARED="${XDG_RUNTIME_DIR:-/tmp}/dock-link-check.shared"   # present while the "shares the dock" notice has been shown
LAYOUT="$HOME/.config/hypr/custom/scripts/desk-layout.sh"
log() { logger -t dock-link-check "$*"; }

state() {   # absent | ok | degraded
  hyprctl monitors all -j | jq -r --arg d "$DESC" --arg w "$WANT" '
    map(select(.description | startswith($d))) | if length == 0 then "absent"
    elif (.[0].availableModes | map(startswith($w + "@")) | any) then "ok" else "degraded" end'
}

others() {   # other real external monitors (not the laptop panel, not virtual outputs without make/model)
  hyprctl monitors all -j | jq --arg d "$DESC" '[.[] | select((.name | startswith("eDP") | not) and (.description | startswith($d) | not)
    and (.make // "") != "" and (.model // "") != "")] | length'
}

sleep 3   # let the mode list settle after a hotplug
s=$(state)
[ "$s" = ok ] && rm -f "$SHARED"   # not on "absent": the Odyssey drops off the bus in DPMS standby, and every wake would notify again

if [ "$s" = degraded ] && [ "$(others)" -gt 0 ]; then
  if [ ! -e "$SHARED" ]; then
    touch "$SHARED"
    log "Odyssey without $WANT while another external monitor is connected (shared dock link), no retrain"
    notify-send -a "Display" -i video-display "Odyssey at reduced resolution" \
      "It shares the dock's DisplayPort link with the other monitor, which leaves it 3840x1080 at most. For 5120x1440, plug the Odyssey into the laptop's HDMI port."
  fi
elif [ "$s" = degraded ]; then
  # Once per minute at most: the retrain itself fires monitor.added again.
  now=$(date +%s); last=$(cat "$STAMP" 2>/dev/null || echo 0)
  if [ $((now - last)) -ge 60 ]; then
    echo "$now" > "$STAMP"
    log "Odyssey up without $WANT, retraining (off, config reload)"
    hyprctl eval "hl.monitor({ output = \"desc:$DESC\", disabled = true })" >/dev/null
    sleep 2
    hyprctl reload >/dev/null   # config.reloaded runs this script again, which places the monitors
    sleep 4
    if [ "$(state)" = degraded ]; then
      log "still degraded after retrain"
      notify-send -a "Display" -i video-display "Odyssey link degraded" "The dock only offers a reduced resolution. Re-plug the dock's USB-C cable at the laptop."
    else
      log "retrain ok"
    fi
  fi
fi

exec "$LAYOUT"
