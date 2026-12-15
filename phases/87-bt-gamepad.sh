#!/usr/bin/env bash
# Xbox controllers over Bluetooth LE: BlueZ LE privacy so the bond completes, and a pairing agent (Pair/Reject notification) in the Hyprland session
# Why (found 2026-12-15, Xbox Series controller fw 5.09, BlueZ 5.72): the pad paired and showed Connected, the kernel made a gamepad, but its light
#   kept blinking, it sent no input and it dropped/reconnected every 30-45 s. With Privacy off BlueZ has no identity key (IRK) and doesn't hand one
#   to the pad, so the pad never considers the bond complete (xpadneo docs/TROUBLESHOOTING.md, "Controller Keeps Blinking After Pairing").
#   Pairing also failed outright: the session runs no BlueZ agent, so the pad's "Just Works" confirmation got "No agent available".
# Rollback: sudo sed -i '/^Privacy = device$/d;/^JustWorksRepairing = confirm$/d;/^MinConnectionInterval = 7$/d;/^MaxConnectionInterval = 9$/d;/^ConnectionLatency = 0$/d;/^ConnectionSupervisionTimeout = 200$/d' /etc/bluetooth/main.conf && sudo systemctl restart bluetooth;
#   pkill -f bt-pair-agent; rm ~/.local/bin/bt-pair-agent; delete the "bt-pair-agent" block from ~/.config/hypr/custom/execs.lua
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

CONF=/etc/bluetooth/main.conf
EXECS="$HOME/.config/hypr/custom/execs.lua"

step "BlueZ $CONF: Privacy = device, JustWorksRepairing = confirm, LE connection interval 7-9"
[ -f "$CONF" ] || die "$CONF not found (is bluez installed?)"
new=$(mktemp); at_exit "rm -f '$new'"
# Sets each key in its section: replaces an uncommented line for that key, else inserts it under the section header. Comments untouched.
python3 -I - "$CONF" > "$new" <<'PY'
import re, sys
want = {"General": [("Privacy", "device"), ("JustWorksRepairing", "confirm")],
        "LE": [("MinConnectionInterval", "7"), ("MaxConnectionInterval", "9"),
               ("ConnectionLatency", "0"), ("ConnectionSupervisionTimeout", "200")]}
lines = open(sys.argv[1]).read().splitlines()
for section, keys in want.items():
    hdr = next((i for i, l in enumerate(lines) if l.strip() == f"[{section}]"), None)
    if hdr is None:
        lines += ["", f"[{section}]"]
        hdr = len(lines) - 1
    end = next((i for i in range(hdr + 1, len(lines)) if lines[i].lstrip().startswith("[")), len(lines))
    missing = []
    for key, val in keys:
        at = next((i for i in range(hdr + 1, end) if re.match(rf"\s*{key}\s*=", lines[i])), None)
        if at is None:
            missing.append(f"{key} = {val}")
        elif lines[at].split("=", 1)[1].strip() != val:
            lines[at] = f"{key} = {val}"
    lines[hdr + 1:hdr + 1] = missing
print("\n".join(lines))
PY
if cmp -s "$new" "$CONF"; then echo "already set"
else
  diff "$CONF" "$new" || true
  sudo install -m644 "$new" "$CONF"
  command -v etckeeper >/dev/null && sudo etckeeper commit "Phase 87: Bluetooth LE privacy for Xbox controllers" || true
  sudo systemctl restart bluetooth
  warn "Bluetooth restarted. A controller paired before this change has an incomplete bond: remove it and pair it again (see below)."
fi

step "Python D-Bus bindings for the agent"
dpkg -s python3-dbus python3-gi >/dev/null 2>&1 && echo "present" || apt_install_new_only "$SRC/apt-installed-bt-gamepad.txt" python3-dbus python3-gi

step "Pairing agent: ~/.local/bin/bt-pair-agent, started at login from $EXECS"
install -Dm755 "$REPO/bin/bt-pair-agent" ~/.local/bin/bt-pair-agent
if grep -q bt-pair-agent "$EXECS" 2>/dev/null; then echo "exec already present"; else
  cat >> "$EXECS" <<'EOF2'

-- Bluetooth pairing agent: asks Pair/Reject in a notification (bin/bt-pair-agent, installed by phase 87). Without one, BlueZ refuses Xbox controllers' pairing.
hl.on("hyprland.start", function ()
    hl.exec_cmd("test -x $HOME/.local/bin/bt-pair-agent && systemd-cat -t bt-pair-agent $HOME/.local/bin/bt-pair-agent")
end)
EOF2
fi
# Restart a running copy so it picks up the new version
pkill -f "$HOME/.local/bin/bt-pair-agent" 2>/dev/null && sleep 0.5 || true
(setsid systemd-cat -t bt-pair-agent ~/.local/bin/bt-pair-agent >/dev/null 2>&1 &)
sleep 1
journalctl --user -t bt-pair-agent -n 3 --no-pager -o cat 2>/dev/null || true

ok "Pair a controller: turn it on, hold its pair button until the light blinks fast, pick it in the bar's Bluetooth panel
  (or: bluetoothctl scan on, then bluetoothctl pair <MAC>), and click Pair in the notification. Already paired before? bluetoothctl remove <MAC> first.
  Check: the light stays steady; bluetoothctl info <MAC> shows Paired, Bonded, Trusted: yes."
