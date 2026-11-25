#!/usr/bin/env bash
# Some laptop firmware (seen on a Lenovo Legion 7 16IRX9) reports "Charging" whenever a charger is attached and gives power_now without a sign, so on a
# charger that can't keep up the end-4 battery tooltip says "Charging: 20W" while the battery drains. This makes the shell measure the real direction
# from the trend of the battery's stored energy (energy_now, least-squares over 45 s) and take the size from power_now:
#   - the tooltip shows Charging +x W / Draining −x W / Holding steady, time to full/empty from that rate, and a "charger can't keep up" line;
#   - the bolt icon (bar, vertical bar, lock screen, overlay, waffle) and the low-battery colour follow the measured state;
#   - low/critical alerts and auto-suspend fire when draining while plugged in (alerts repeat at most every 5 minutes).
# Applies battery-measured-power.patch. Idempotent; all or nothing (if the shell was updated upstream and a hunk no longer fits, nothing is written).
# Each touched file is saved once as <file>.orig.   Rollback: patch -R -p1 -d ~/.config/quickshell/ii < battery-measured-power.patch
# Test: QS_DIR=/some/copy ./fix_battery_power.sh
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
QS="${QS_DIR:-$HOME/.config/quickshell/ii}"
PATCH="$HERE/battery-measured-power.patch"
cd "$QS"
if patch -p1 -R --dry-run -s -f < "$PATCH" >/dev/null 2>&1; then
    echo "already fixed"; exit 0
fi
if ! patch -p1 --dry-run -s -f < "$PATCH" >/dev/null 2>&1; then
    echo "fix_battery_power.sh: NOT patching, the battery files don't match (the shell was updated?)" >&2; exit 1
fi
for f in $(grep '^+++ b/' "$PATCH" | cut -c7-); do
    [ -e "$f.orig" ] || cp "$f" "$f.orig"
done
patch -p1 -s -f --no-backup-if-mismatch < "$PATCH"
echo "patched: the battery tooltip, icons and alerts now follow the measured charge direction"
