#!/usr/bin/env bash
# Monitor audio: of the monitors on the GPU's HDMI/DP audio card, play on the one with speakers and name it after the monitor.
# Why (2026-12-21): with the ZOWIE and the Odyssey both on the dock, the NVIDIA card offered two outputs and WirePlumber took the
#   higher-priority one, "HDMI 0": the ZOWIE, which has no speakers. Which monitor gets HDMI 0 is the order the kernel saw them in
#   (dynamic PCM assignment), and the outputs vanish with DPMS and come back on wake without any Hyprland event, so this follows
#   PipeWire's card events and picks by the monitor's name (device.product.name, from the monitor's EDID/ELD).
# Choice per HDMI-only card: the first monitor of PREFER that is connected, else any connected monitor not in SKIP, else the card off.
#   Only the stereo profile of that monitor's port is used, so one output per card shows up.
# Name: $NAMES gives that card's HDMI outputs the chosen monitor's name. WirePlumber reads it only when it starts, so it is restarted
#   when the name changes (moving between desks, not on every plug or wake).
# Started by custom/execs.lua at login with --watch; without it, one pass. PW_DUMP=file uses a saved pw-dump and only prints the plan.
# Log: journalctl --user -t monitor-audio
set -u
PREFER=("Odyssey G93SC")
SKIP=("ZOWIE XL LCD")   # no speakers
NAMES="$HOME/.config/wireplumber/main.lua.d/52-monitor-audio-name.lua"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/monitor-audio/names.tsv"   # card <TAB> name, the source of $NAMES
RUN="${XDG_RUNTIME_DIR:-/tmp}"
log() { logger -t monitor-audio "$*"; }

# One line per HDMI-only card with something connected: card name, target profile, chosen monitor (or -), active profile.
plan() {
  { if [ -n "${PW_DUMP:-}" ]; then cat "$PW_DUMP"; else pw-dump; fi; } | jq -r \
    --argjson prefer "$(printf '%s\n' "${PREFER[@]}" | jq -R . | jq -sc .)" \
    --argjson skip "$(printf '%s\n' "${SKIP[@]}" | jq -R . | jq -sc .)" '
    .[] | select(.type == "PipeWire:Interface:Device" and .info.props["device.api"] == "alsa")
    | .info as $i | ($i.params.EnumProfile // []) as $profiles
    # the GPU audio: every real profile is an HDMI output (the laptop codec has analog ones)
    | select([$profiles[].name | select(. != "off" and . != "pro-audio")] | length > 0 and all(startswith("output:hdmi")))
    | [($i.params.EnumRoute // [])[] | select(.direction == "Output" and .available != "no")
        | {profiles, product: (.info as $kv | [range(1; $kv | length; 2) as $k | select($kv[$k] == "device.product.name") | $kv[$k + 1]][0])}
        | select(.product != null)] as $routes
    | select($routes | length > 0)   # nothing connected (screens off): WirePlumber has already turned the card off
    | ([$prefer[] as $p | $routes[] | select(.product == $p)] + [$routes[] | select(.product as $n | $skip | index($n) | not)] | .[0]) as $pick
    | (if $pick == null then "off"
       else [$profiles[] | select(.index as $x | $pick.profiles | index($x)) | .name | select(startswith("output:hdmi-stereo"))][0] end) as $target
    | [$i.props["device.name"], $target, ($pick.product // "-"), ($i.params.Profile[0].name // "")] | @tsv'
}

# Rewrite $NAMES from $STATE; prints "changed" when its content changed. Nothing chosen yet: leave it alone.
write_names() {
  [ -s "$STATE" ] || return 0
  local tmp; tmp=$(mktemp)
  {
    echo "-- Written by ~/.config/hypr/custom/scripts/monitor-audio.sh from $STATE: the GPU's HDMI/DP output, named after its monitor."
    while IFS=$'\t' read -r card name; do
      printf 'table.insert(alsa_monitor.rules, {\n  matches = { { { "node.name", "matches", %s } } },\n' "$(jq -Rn --arg c "alsa_output.${card#alsa_card.}.hdmi-*" '$c')"
      printf '  apply_properties = { ["node.description"] = %s, ["node.nick"] = %s },\n})\n' "$(jq -Rn --arg n "$name" '$n')" "$(jq -Rn --arg n "$name" '$n')"
    done < "$STATE"
  } > "$tmp"
  if cmp -s "$tmp" "$NAMES"; then rm -f "$tmp"; else mkdir -p "$(dirname "$NAMES")"; mv "$tmp" "$NAMES"; echo changed; fi
}

# Keep the user's choice "the default output is this card's monitor audio" when the port changes: the node name follows the port
# (hdmi-stereo, hdmi-stereo-extra1, ...), so a saved default would otherwise point at the other monitor or at nothing.
# A default on anything else (laptop speakers, Bluetooth) is left alone.
follow_default() {
  local node="alsa_output.${1#alsa_card.}.${2#output:}" cur i
  cur=$(pw-metadata -n default 0 default.configured.audio.sink 2>/dev/null | sed -n "s/.* value:'\(.*\)' type:.*/\1/p" | jq -r '.name // empty' 2>/dev/null)
  case "$cur" in "alsa_output.${1#alsa_card.}.hdmi-"*) ;; *) return 0 ;; esac
  [ "$cur" != "$node" ] || return 0
  for i in 1 2 3 4 5 6 7 8 9 10; do   # the node appears shortly after the profile switch
    pactl set-default-sink "$node" 2>/dev/null && { log "default output: $cur -> $node"; return 0; }
    sleep 0.3
  done
}

pass() (   # a subshell, so the lock is released when it ends
  exec 8>"$RUN/monitor-audio.pass.lock"; flock 8
  lines=$(plan) || exit 0
  if [ -n "${PW_DUMP:-}" ]; then echo "$lines"; exit 0; fi
  mkdir -p "$(dirname "$STATE")"; touch "$STATE"
  while IFS=$'\t' read -r card target product active; do
    [ -n "$card" ] || continue
    if [ "$product" != "-" ] && ! grep -qxF "$card"$'\t'"$product" "$STATE"; then
      { grep -v "^$card"$'\t' "$STATE"; printf '%s\t%s\n' "$card" "$product"; } > "$STATE.tmp" && mv "$STATE.tmp" "$STATE"
    fi
    if [ "$target" != "$active" ]; then
      log "$card: $active -> $target (${product/#-/no monitor with speakers})"
      pactl set-card-profile "$card" "$target"
    fi
    [ "$target" = off ] || follow_default "$card" "$target"
  done <<< "$lines"
  if [ "$(write_names)" = changed ]; then
    log "names changed ($(tr '\t\n' '= ' < "$STATE")), restarting WirePlumber"
    systemctl --user restart wireplumber.service
  fi
)

if [ "${1:-}" != --watch ]; then pass; exit 0; fi

exec 9>"$RUN/monitor-audio.watch.lock"
flock -n 9 || exit 0   # already watching
while true; do
  pass
  # Card events: a monitor's audio appearing or going (plug, DPMS), profile changes (ours too: the next pass finds nothing to do).
  pactl subscribe 2>/dev/null | while read -r line; do
    case "$line" in *" on card "*) ;; *) continue ;; esac
    while read -r -t 1 _; do :; done   # let a burst settle
    pass
  done
  sleep 2   # pipewire-pulse went away (restart); subscribe again
done
