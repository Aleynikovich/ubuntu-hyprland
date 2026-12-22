#!/usr/bin/env bash
# Home desk layout (docs/hyprland-desktop.md, "Monitors"): laptop panel at 0x0, the ZOWIE to its right with the tops level, the Odyssey
# above both, centred on the ZOWIE. Without the ZOWIE the Odyssey is centred on the panel. Positions come from the monitors' real sizes,
# because the Odyssey's size depends on the link: 5120x1440 on HDMI or alone on the dock, at most 3840x1080 when it shares the dock with
# the ZOWIE. Modes: each takes the best refresh its link advertises at its native size (the Odyssey up to ODYSSEY_MAX_HZ, on HDMI
# up to ODYSSEY_HDMI_MAX_HZ);
# where 5120x1440 is not offered at all the Odyssey keeps its preferred mode. Only monitors that are off target get a new rule.
# Run by dock-link-check.sh (login, monitor.added, config.reloaded) and by custom/execs.lua on monitor.removed.
# DRY=1 prints the rules instead of applying them. Log: journalctl --user -t desk-layout
set -u
PANEL="California Institute of Technology 0x1626 0x00006002"
ZOWIE="BNQ ZOWIE XL LCD EBXCN01008SL0"
ODYSSEY="Samsung Electric Company Odyssey G93SC"
ZOWIE_SCALE=1       # Aley's choice (2026-12-22), after 0.8 for a day: below 1 VS Code left part of its window empty. Same as in general.lua.
# The Odyssey keeps a 5120x1440 workspace on any link: scale 1 at its native 5120x1440, 0.75 at the 3840x1080 it gets when it shares the
# dock (at 1 that was even larger than the ZOWIE at 1, 2026-12-21). Same rule as odyssey_scale() in general.lua.
ODYSSEY_WIDTH=5120
ODYSSEY_MAX_HZ=120   # 120 is enough (Aley, 2026-12-21); HDMI 2.1 would offer 240. Same cap as odyssey_mode() in general.lua.
# On HDMI: above 60 Hz the link needs HDMI 2.1 FRL, and a failed FRL training dropped the signal for ~3 s (2026-12-21). 60 fits plain
# HDMI 2.0 (TMDS). Same as odyssey_mode() in general.lua. Raise it again once a cable proves stable.
ODYSSEY_HDMI_MAX_HZ=60

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/desk-layout.lock"
flock 9

cmds=$(hyprctl monitors -j | jq -r --arg p "$PANEL" --arg z "$ZOWIE" --arg o "$ODYSSEY" \
  --argjson zs "$ZOWIE_SCALE" --argjson ow "$ODYSSEY_WIDTH" --argjson omax "$ODYSSEY_MAX_HZ" --argjson ohdmi "$ODYSSEY_HDMI_MAX_HZ" '
  def find($d): map(select(.description | startswith($d))) | .[0];
  # Highest advertised refresh at resolution $res, or null. availableModes entries look like "1920x1080@239.96Hz".
  def best($res; $cap): [.availableModes[] | select(startswith($res + "@")) | ltrimstr($res + "@") | rtrimstr("Hz") | tonumber
    | select(. <= $cap + 0.5)] | max;
  def best($res): best($res; 100000);
  # The preferred mode: the first one listed. Not the current size: when a rule asks for a 5120x1440 the link does not offer (the config
  # rule before the Odyssey is connected), the driver refuses the commit ("Invalid argument", screen dark) and hyprctl still reports
  # 5120x1440 (seen 2026-12-21).
  def preferred: .availableModes[0] | rtrimstr("Hz") | capture("^(?<w>[0-9]+)x(?<h>[0-9]+)@(?<rr>[0-9.]+)$")
    | {w: (.w | tonumber), h: (.h | tonumber), rr: (.rr | tonumber), mode: "\(.w)x\(.h)@\(.rr)"};
  # $t: target mode in pixels (w, h, rr, mode), scale s, position x/y in logical pixels.
  def rule($desc; $t; $m):
    select($t.x != $m.x or $t.y != $m.y or (($t.s - $m.scale) | fabs) > 0.01 or ($t.rr != null
           and ($t.w != $m.width or $t.h != $m.height or (($t.rr - $m.refreshRate) | fabs) > 0.5)))
    | "hl.monitor({ output = \"desc:\($desc)\", mode = \"\($t.mode)\", position = \"\($t.x)x\($t.y)\", scale = \($t.s) })";
  find($p) as $P | find($z) as $Z | find($o) as $O
  | select($P != null)
  | ($P | (if (.transform % 2) == 1 then .height else .width end) / .scale | round) as $pw
  | (if $Z == null then null else
       ($Z | best("1920x1080")) as $rr
       | (if $rr == null then ($Z | preferred) else {w: 1920, h: 1080, rr: $rr, mode: "1920x1080@\($rr)"} end)
       | . + {s: $zs, x: ($P.x + $pw), y: $P.y} end) as $zt
  | (if $O == null then null else
       ($O | best("5120x1440"; if (.name | startswith("HDMI")) then $ohdmi else $omax end)) as $rr
       | (if $rr == null then ($O | preferred) else {w: 5120, h: 1440, rr: $rr, mode: "5120x1440@\($rr)"} end)
       | . + {s: ((.w / $ow) as $r | if $r >= 0.75 and $r < 1 then $r else 1 end)}
       | . + {x: ((if $zt != null then $zt.x + ($zt.w / $zt.s / 2) else $P.x + ($pw / 2) end) - (.w / .s / 2) | floor),
              y: ($P.y - (.h / .s | round))} end) as $ot
  | [ (if $zt != null then rule($z; $zt; $Z) else empty end),
      (if $ot != null then rule($o; $ot; $O) else empty end) ]
  | join("; ")')

[ -n "$cmds" ] || exit 0
if [ -n "${DRY:-}" ]; then echo "$cmds"; exit 0; fi
logger -t desk-layout "$cmds"
hyprctl eval "$cmds" >/dev/null
