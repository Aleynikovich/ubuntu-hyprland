# Xbox controller over Bluetooth (phase 87)

[← Back to the README](../README.md)

**Symptom:** an Xbox Series controller (firmware 5.09, model `045e:0b13`) paired and `bluetoothctl` showed it as connected. The kernel created a gamepad (`js0`) and Steam listed it, but the Xbox button kept blinking and no button or stick input reached anything. Every 30 to 45 seconds the controller dropped and reconnected as a new device. After a few minutes it switched itself off. Pairing it again from scratch failed outright.

**Two causes:**

1. **Incomplete bond.** Controllers with firmware 5.x use Bluetooth Low Energy. They expect the host to send its identity key (IRK) during pairing. BlueZ only has and sends one when LE privacy is on. Ubuntu's `main.conf` leaves `Privacy` off, so the laptop considered the pairing complete and the controller didn't. When BlueZ restarted with privacy on it logged `No IRK stored` and `Generated IRK successfully`. This matches xpadneo's [troubleshooting guide](https://github.com/atar-axis/xpadneo/blob/master/docs/TROUBLESHOOTING.md), section "Controller Keeps Blinking After Pairing".
2. **No pairing agent.** The controller pairs with "Just Works", which needs an agent (a program that answers BlueZ's pairing questions) to confirm. Plasma and GNOME bring one; the Hyprland session had none. So BlueZ refused: `No agent available for request type 2` / `device_confirm_passkey: Operation not permitted`. The controller ended up connected but not paired.

What didn't matter: kernel driver (`hid_microsoft` bound correctly), permissions (the user could read `/dev/input/event*`), Steam (it opened the device; no exclusive grab), ERTM (only affects older controller firmware, which connects over classic Bluetooth).

**What phase 87 changes:**

| Change | File |
|---|---|
| `[General]`: `Privacy = device` (the laptop gets an IRK and sends it while pairing) and `JustWorksRepairing = confirm` (a known device that pairs again is asked about instead of refused) | `/etc/bluetooth/main.conf` |
| `[LE]`: connection interval 7 to 9 (8.75 to 11.25 ms, the controller's 100 Hz), latency 0, supervision timeout 200 (2 s), per xpadneo | `/etc/bluetooth/main.conf` |
| Pairing agent: registers as BlueZ's default agent and asks **Pair / Reject** in a notification. No answer in 30 s, or closing the notification, rejects. It trusts a device once you accepted it and the bond exists, so reconnects need no further prompt | `~/.local/bin/bt-pair-agent` (from `bin/`), started from `~/.config/hypr/custom/execs.lua`; log: `journalctl --user -t bt-pair-agent` |

The agent never accepts on its own. With an agent that always says yes, anyone in range could pair a device (such as a fake keyboard) whenever the adapter is pairable. It uses the `DisplayYesNo` capability, so it never has to ask you to type a code. Devices that need a typed PIN or passkey on the laptop side are rejected; none of the devices used here need one.

The phase only calls `sudo` and restarts Bluetooth if `main.conf` actually changes. A restart briefly disconnects Bluetooth headphones.

**Pairing a controller:**

1. If it was paired before (with this laptop, or since with anything else): `bluetoothctl remove <MAC>`. A bond made before phase 87 lacks the IRK, and the controller keeps only one Bluetooth host, so pairing it with a phone or console wipes the laptop's bond.
2. Turn it on, then hold the pair button (top, next to USB-C) until the Xbox light blinks fast.
3. Pick it in the bar's Bluetooth panel, or `bluetoothctl scan on` and then `bluetoothctl pair <MAC>`.
4. Click **Pair** in the notification. The light goes steady within a few seconds.

From then on a short press of the Xbox button reconnects it. The pair button wipes the controller's bond, so don't press it unless you want to pair again.

**Check:**

```bash
bluetoothctl info <MAC> | grep -E 'Paired|Bonded|Trusted|Connected'   # all yes
journalctl -u bluetooth -b | grep -E 'IRK|hog-lib'                   # "Generated IRK" once; no "HID Information read failed"
grep -A3 'Xbox Wireless' /proc/bus/input/devices                     # exactly one controller
```

**Result** (2026-12-15): after the `main.conf` change, removing the old bond and pairing again, the light stays steady. Reading its input device showed button presses and continuous stick movement, and Steam picked the controller up. That pairing used a temporary `bluetoothctl` agent. `bt-pair-agent` itself has not been run end to end yet. To test it: pair from the Bluetooth panel and click Pair in the notification.

**Side effect of `Privacy = device`:** the laptop advertises a changing private address over LE, like phones do. Already-paired headphones kept working. If a new device ever refuses to pair, try this setting first.

**Rollback:** `sudo sed -i '/^Privacy = device$/d;/^JustWorksRepairing = confirm$/d;/^MinConnectionInterval = 7$/d;/^MaxConnectionInterval = 9$/d;/^ConnectionLatency = 0$/d;/^ConnectionSupervisionTimeout = 200$/d' /etc/bluetooth/main.conf && sudo systemctl restart bluetooth`; `pkill -f bt-pair-agent; rm ~/.local/bin/bt-pair-agent`; delete the `bt-pair-agent` block from `~/.config/hypr/custom/execs.lua`.
