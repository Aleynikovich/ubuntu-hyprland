#!/usr/bin/env bash
# Overlay for the end-4 shell: two sidebar quick toggles for the GPU passthrough setup (docs/windows-vm.md).
#   vmGpu        "Windows VM"    one button: start/stop the win11 VM on the RTX 4070; from the HDMI monitor session it restarts the desktop once
#   gpuSession   "HDMI monitor"  switch between the HDMI monitor session and the iGPU-only session (the same restart, windows come back)
# Copies the QML files over ~/.config/quickshell/ii and registers the types (chooser entries + availableToggleTypes). Idempotent;
# the two patched shell files are saved once as *.orig next to them. They then show up unused in the sidebar's edit mode.
# Also replaces upstream's GameModeToggle.qml (adds: drop the custom blur/translucency rule, performance power profile),
# adds services/LiteMode.qml (game mode: Wallpaper Engine and syncthing stopped; power-saver: Wallpaper Engine frozen; both: opaque panels; power-saver also turns blur and
# animations off; started from shell.qml, Appearance.qml gets a liteMode switch)
# and fixes the venv shebang of two dots scripts for dash (see below).
# Rollback: restore the *.orig files and delete the new .qml files.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
QS="${QS_DIR:-$HOME/.config/quickshell/ii}"
# Replaced upstream files are saved once as *.orig before the copy. bar/Workspaces.qml: every app on a workspace gets its icon
# (the workspace grows by one icon per distinct app) instead of only the biggest window's. regionSelector/RegionSelector.qml: the
# screenshot/region selector opens on the monitor under the cursor, not on every monitor.
for f in modules/ii/bar/Workspaces.qml modules/ii/regionSelector/RegionSelector.qml services/Network.qml services/BluetoothStatus.qml services/Updates.qml modules/ii/sidebarRight/bluetoothDevices/BluetoothDeviceItem.qml modules/ii/sidebarRight/calendar/CalendarWidget.qml modules/ii/sidebarRight/calendar/CalendarDayButton.qml; do
  [ -e "$QS/$f" ] && [ ! -e "$QS/$f.orig" ] && cp -p "$QS/$f" "$QS/$f.orig"
done
cp -r "$HERE/modules" "$QS/"
cp -r "$HERE/services" "$QS/"   # Network.qml (non-blocking Wi-Fi scan, debounced status), BluetoothStatus.qml (settled device list), LiteMode.qml
# Updates button (bar/UpdatesButton.qml, services/Updates.qml, bin/pc-update): last in the bar's row of utility buttons.
# pc-update is linked, not copied: it finds maintenance/update.sh through the link.
mkdir -p "$HOME/.local/bin"; ln -sfn "$(cd "$HERE/../.." && pwd)/bin/pc-update" "$HOME/.local/bin/pc-update"
python3 - "$QS/modules/ii/bar/UtilButtons.qml" <<'PY'
import sys, os
p = sys.argv[1]; s = open(p).read()
if "UpdatesButton" not in s:
    end = "        }\n    }\n}\n"
    assert s.endswith(end), "UtilButtons.qml: end of the button row not found (the shell was updated?)"
    if not os.path.exists(p + ".orig"): open(p + ".orig", "w").write(s)
    open(p, "w").write(s[:-len("    }\n}\n")] + "\n        UpdatesButton {\n            Layout.alignment: Qt.AlignVCenter\n        }\n    }\n}\n")
    print("UtilButtons.qml patched: updates button")
PY
# LiteMode is a singleton, created on first use: start it with the shell so it works without any panel referencing it.
python3 - "$QS/shell.qml" <<'PY'
import sys, os
p = sys.argv[1]; s = open(p).read()
if "LiteMode.load()" not in s:
    anchor = "        Updates.load()\n"
    assert s.count(anchor) == 1, "shell.qml: Updates.load() anchor not found (the shell was updated?)"
    if not os.path.exists(p + ".orig"): open(p + ".orig", "w").write(s)
    open(p, "w").write(s.replace(anchor, anchor + "        LiteMode.load()\n", 1)); print("shell.qml patched: LiteMode starts with the shell")
PY
# Appearance.liteMode (set by LiteMode): blur is off in game mode and power-saver, so panels drop their transparency instead of
# showing the windows behind them. A property here rather than an import, since qs.services already imports qs.modules.common.
python3 - "$QS/modules/common/Appearance.qml" <<'PY'
import sys, os
p = sys.argv[1]; s = open(p).read()
if "liteMode" not in s:
    bg = "    property real backgroundTransparency: "
    ct = "    property real contentTransparency: "
    assert s.count(bg) == 1 and s.count(ct) == 1, "Appearance.qml: transparency anchors not found (the shell was updated?)"
    if not os.path.exists(p + ".orig"): open(p + ".orig", "w").write(s)
    s = s.replace(bg, "    property bool liteMode: false // services/LiteMode.qml: blur is off, so panels are drawn opaque\n" + bg + "liteMode ? 0 : ", 1)
    s = s.replace(ct, ct + "liteMode ? 0 : ", 1)
    open(p, "w").write(s); print("Appearance.qml patched: opaque panels while blur is off")
PY
TQ="$QS/modules/ii/sidebarRight/quickToggles"
python3 - "$TQ" <<'PY'
import sys, re, os
tq = sys.argv[1]
chooser = f"{tq}/androidStyle/AndroidToggleDelegateChooser.qml"
panel = f"{tq}/AndroidQuickPanel.qml"
block = '''    DelegateChoice { roleValue: "%s"; %s {
        required property int index
        required property var modelData
        buttonIndex: root.startingIndex + index
        buttonData: modelData
        editMode: root.editMode
        expandedSize: modelData.size > 1
        baseCellWidth: root.baseCellWidth
        baseCellHeight: root.baseCellHeight
        cellSpacing: root.spacing
        cellSize: modelData.size
    } }

'''
s = open(chooser).read()
TYPES = [("vmGpu", "AndroidVmGpuToggle"), ("gpuSession", "AndroidGpuSessionToggle"), ("metered", "AndroidMeteredToggle"), ("vpn", "AndroidVpnToggle"), ("tailscale", "AndroidTailscaleToggle")]
todo = [(r, c) for r, c in TYPES if 'roleValue: "%s"' % r not in s]
if todo:
    if not os.path.exists(chooser + ".orig"): open(chooser + ".orig", "w").write(s)
    anchor = '    DelegateChoice { roleValue: "gameMode"'
    assert anchor in s
    s = s.replace(anchor, "".join(block % t for t in todo) + anchor, 1)
    open(chooser, "w").write(s); print("chooser patched")
p = open(panel).read()
missing = [r for r, _ in TYPES if '"%s"' % r not in p]
if missing:
    if not os.path.exists(panel + ".orig"): open(panel + ".orig", "w").write(p)
    m = re.search(r'availableToggleTypes[^\[]*\[([^\]]*)\]', p)
    assert m
    p = p[:m.end(1)] + "".join(', "%s"' % r for r in missing) + p[m.end(1):]
    open(panel, "w").write(p); print("types patched")
PY
# Ubuntu's /bin/sh is dash, which has no `source`: the dots' venv shebang (`/bin/sh -c "source <venv>/bin/activate && exec
# python ..."`) dies with "source: not found". That broke HyprlandConfig (game mode never applied its keywords) and the
# material color generator. Use POSIX `.` instead; the originals are saved once as *.orig.
for f in "$QS/scripts/hyprland/hyprconfigurator.py" "$QS/scripts/colors/generate_colors_material.py"; do
  [ -f "$f" ] || continue
  if head -1 "$f" | grep -q '"source\\_'; then
    [ -e "$f.orig" ] || cp -p "$f" "$f.orig"
    sed -i '1s/"source\\_/".\\_/' "$f"; echo "shebang fixed (dash): $f"
  fi
done
# Brightness keys with hold acceleration (phase 96): add `adjustBrightness(percent)` + IPC `brightness adjust <percent>` to the shell's
# Brightness service; the original is saved once as *.orig. The key script is scripts/brightness-accel.sh.
python3 - "$QS/services/Brightness.qml" <<'PY'
import sys, os
p = sys.argv[1]; s = open(p).read()
if "adjustBrightness" not in s:
    if not os.path.exists(p + ".orig"): open(p + ".orig", "w").write(s)
    fn = '''    // Hold-acceleration: signed percent step from the brightness keys (scripts/brightness-accel.sh)
    function adjustBrightness(percent: int): void {
        if (percent > 0) {
            if (Hyprsunset.gamma !== 100) {
                Hyprsunset.setGamma(Math.min(100, Hyprsunset.gamma + percent));
                return;
            }
            const focusedName = Hyprland.focusedMonitor.name;
            const monitor = monitors.find(m => focusedName === m.screen.name);
            if (monitor)
                monitor.setBrightness(monitor.brightness + percent / 100);
        } else if (percent < 0) {
            const focusedName = Hyprland.focusedMonitor.name;
            const monitor = monitors.find(m => focusedName === m.screen.name);
            if (monitor && monitor.brightness > 0)
                monitor.setBrightness(monitor.brightness + percent / 100);
            else
                Hyprsunset.setGamma(Hyprsunset.gamma + percent);
        }
    }

'''
    s = s.replace("    // External trigger points\n", fn + "    // External trigger points\n", 1)
    s = s.replace("        function decrement() {", "        function adjust(percent: int): void {\n            root.adjustBrightness(percent);\n        }\n\n        function decrement() {", 1)
    open(p, "w").write(s); print("Brightness.qml patched")
PY
# Desk app icons (phase 55): Vivaldi app windows have classes like vivaldi-linear.app__<path>-Default, which the icon guesser can't
# place, so the bar's workspaces showed a generic icon. Map each desk app's class to its desk-<app> icon (installed by phase 55).
# Hosts as in scripts/desk-app.sh. The original is saved once as *.orig.
python3 - "$QS/services/AppSearch.qml" <<'PY'
import sys, os
p = sys.argv[1]; s = open(p).read()
if "desk-app.sh" in s and os.path.exists(p + ".orig"): s = open(p + ".orig").read()   # re-patch when the list changes
if "desk-app.sh" not in s:
    if not os.path.exists(p + ".orig"): open(p + ".orig", "w").write(s)
    apps = [("app\\.slack\\.com", "slack"), ("web\\.whatsapp\\.com", "whatsapp"), ("mail\\.google\\.com", "gmail"), ("calendar\\.notion\\.so", "calendar"),
            ("linear\\.app", "linear"), ("(app\\.notion\\.com|www\\.notion\\.so)", "notion")]
    block = "        // Desk apps (scripts/desk-app.sh): Vivaldi app windows -> their desk-<app> icon\n" + "".join(
        '        { "regex": /^vivaldi-%s__.*$/, "replace": "desk-%s" },\n' % a for a in apps)
    anchor = "    property var regexSubstitutions: [\n"
    assert anchor in s
    s = s.replace(anchor, anchor + block, 1)
    open(p, "w").write(s); print("AppSearch.qml patched")
PY
# Isaac Sim's window class carries the app and version ("Isaac Sim Full 6.1.0", "Isaac Sim Python ..."), so no desktop entry matches and the
# icon guesser picked a wrong one. Map every "Isaac Sim ..." class to the isaac-sim icon, copied from the local Isaac install (NVIDIA's
# image, not kept in this repo). Runs after the desk apps patch, which starts again from the *.orig. No Isaac on this machine: skipped.
ISAAC_ICON="$(find "$HOME"/apps/isaac*/exts/isaacsim.app.setup/data -name omni.isaac.sim.png 2>/dev/null | sort -V | tail -1 || true)"
if [ -n "$ISAAC_ICON" ]; then
  ICON="$HOME/.local/share/icons/hicolor/128x128/apps/isaac-sim.png"   # full path in the mapping: a running shell doesn't see new theme icons
  install -Dm644 "$ISAAC_ICON" "$ICON"
  python3 - "$QS/services/AppSearch.qml" "$ICON" <<'PY'
import sys, os
p, icon = sys.argv[1:]; s = open(p).read()
if icon not in s:
    anchor = "    property var regexSubstitutions: [\n"
    assert s.count(anchor) == 1, "AppSearch.qml: regexSubstitutions not found (the shell was updated?)"
    if not os.path.exists(p + ".orig"): open(p + ".orig", "w").write(s)
    line = '        { "regex": /^isaac[ -]?sim.*$/i, "replace": "%s" }, // the class carries app and version\n' % icon
    open(p, "w").write(s.replace(anchor, anchor + line, 1)); print("AppSearch.qml patched: Isaac Sim icon")
PY
fi
# One-line media titles: an X/Twitter video's title is the whole post, line breaks included, and the bar's media widget drew every
# line (elide only works on one line), so the text spilled above and below the bar (2026-12-21). cleanMusicTitle feeds the bar,
# the vertical bar, the media controls and the waffle panels: collapse all whitespace to single spaces there. Original saved as *.orig.
python3 - "$QS/modules/common/functions/StringUtils.qml" <<'PY'
import sys, os
p = sys.argv[1]; s = open(p).read()
if "one line: posts" not in s:
    anchor = "    function cleanMusicTitle(title) {\n        if (!title)\n            return \"\";\n"
    assert s.count(anchor) == 1, "StringUtils.qml: cleanMusicTitle anchor not found (the shell was updated?)"
    if not os.path.exists(p + ".orig"): open(p + ".orig", "w").write(s)
    line = "        title = title.replace(/\\s+/g, \" \"); // one line: posts used as titles (X) carry line breaks\n"
    open(p, "w").write(s.replace(anchor, anchor + line, 1)); print("StringUtils.qml patched: media titles on one line")
PY
# SUPER tap vs hold: releasing SUPER opened the overview even after holding it to read the workspace numbers. Only a tap shorter than
# the numbers' delay (bar.autoHide.showWhenPressingSuper.delay, at least 250 ms as in bar/Workspaces.qml) opens it now. Patched from
# the *.orig (saved once), so a changed patch replaces the old one.
python3 - "$QS/modules/ii/overview/Overview.qml" <<'PY'
import sys, os
p = sys.argv[1]; s = open(p).read()
if "superPressedAt" in s and os.path.exists(p + ".orig"): s = open(p + ".orig").read()
if "superPressedAt" not in s:
    if not os.path.exists(p + ".orig"): open(p + ".orig", "w").write(s)
    old = '''        name: "searchToggleRelease"
        description: "Toggles search on release"

        onPressed: {
            GlobalStates.superReleaseMightTrigger = true;
        }

        onReleased: {
            if (!GlobalStates.superReleaseMightTrigger) {
                GlobalStates.superReleaseMightTrigger = true;
                return;
            }
'''
    new = '''        name: "searchToggleRelease"
        description: "Toggles search on release"
        // When SUPER went down. This bind (SUPER + SUPER_L) only reports the release, so the press comes from the workspaceNumber
        // shortcut (GlobalStates.superDown), which fires on key down.
        property real superPressedAt: 0
        property bool superDown: GlobalStates.superDown
        onSuperDownChanged: if (superDown) superPressedAt = Date.now()

        onPressed: {
            GlobalStates.superReleaseMightTrigger = true;
        }

        onReleased: {
            if (!GlobalStates.superReleaseMightTrigger) {
                GlobalStates.superReleaseMightTrigger = true;
                return;
            }
            // Held long enough to show the workspace numbers: that was a look, not a tap
            const hold = Config.options?.bar.autoHide.showWhenPressingSuper;
            if (hold?.enable && superPressedAt > 0 && Date.now() - superPressedAt >= Math.max(hold.delay, 250))
                return;
'''
    assert old in s
    s = s.replace(old, new, 1)
    open(p, "w").write(s); print("Overview.qml patched")
PY
# Put the buttons in the sidebar layout (two cells each) when the layout does not have them yet; config backed up once.
CFG="$HOME/.config/illogical-impulse/config.json"
if [ -f "$CFG" ]; then
  python3 - "$CFG" <<'PY'
import json, sys, os, shutil
p = sys.argv[1]
raw = open(p).read(); c = json.loads(raw)
t = c.get("sidebar", {}).get("quickToggles", {}).get("android", {}).get("toggles")
if t is not None:
    have = {x["type"] for x in t}
    new = [x for x in ("vmGpu", "gpuSession", "metered", "vpn", "tailscale") if x not in have]
    if new:
        if not os.path.exists(p + ".pre-vmgpu"): shutil.copy2(p, p + ".pre-vmgpu")
        t.extend({"size": 2, "type": x} for x in new)
        open(p, "w").write(json.dumps(c, indent=4, ensure_ascii=False) + ("\n" if raw.endswith("\n") else ""))
        print("added to the sidebar layout:", ", ".join(new))
PY
fi
# Sidebar calendar events (read-only iCalendar feed, e.g. Google Calendar's "secret address in iCal format"): the sidebar's
# CalendarWidget/CalendarDayButton are replaced (originals saved as *.orig above), services/CalendarEvents.qml runs this script.
# Sources live in ~/.config/ii-calendar/sources (one URL/.ics path per line); the file is only created, never overwritten.
install -Dm755 "$HERE/../../bin/ii-calendar-agenda" "$HOME/.local/bin/ii-calendar-agenda"
if [ ! -e "$HOME/.config/ii-calendar/sources" ]; then
  install -Dm600 /dev/null "$HOME/.config/ii-calendar/sources"
  printf '%s\n' "# One iCalendar source per line: a URL (Google Calendar > Settings > your calendar > Integrate calendar >" \
    "# 'Secret address in iCal format') or a path to an .ics file. Keep this file private; the URL grants read access." > "$HOME/.config/ii-calendar/sources"
fi
echo "quick toggles installed in $QS"
