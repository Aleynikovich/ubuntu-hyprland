pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.modules.common

// Lite mode: while game mode is on (Quickshell toggle, ~/.local/state/hypr-gamemode) or the power profile is power-saver:
// - game mode frees as much as it can for the game (or Isaac Sim): it kills WE Manager and its renderer
//   (linux-wallpaperengine, ~1.2 GB of VRAM; the desktop shows the shell's plain background meanwhile) and stops
//   syncthing.service. Each one that was running leaves a flag in ~/.local/state; leaving game mode starts exactly those
//   again (ii-wallpaper-start restores the last wallpaper). A frozen renderer still held all its VRAM: with Isaac Sim
//   using 3.6 GB of the 8 GB card, the screenshot region selector could not allocate its surface (EGL_BAD_ALLOC, 2026-12-09).
// - power-saver only freezes the renderer with SIGSTOP (it keeps its last frame on screen); SIGCONT resumes it.
// Re-applied every 15 s, so a WE Manager restarted by hand in game mode is killed again and an engine it restarts
// (playlist, another wallpaper) in power-saver is frozen too.
// - shell panels are drawn opaque (Appearance.liteMode): their translucent colours are meant to sit on blur, and with
//   blur off whatever is behind a sidebar showed through it.
// - power-saver also turns Hyprland's blur and animations off (game mode already does, with more). It creates
//   ~/.local/state/hypr-powersave so custom/rules.lua skips the 96% window translucency rule, runs `hyprctl reload` for
//   that rule, and re-applies the two settings (hyprctl eval) after every config reload. Leaving power-saver removes the flag and
//   reloads, which restores the config (and game mode's overrides, if it is on).
// - the music-reactive bar stops cava (bar/BarMorph.qml: animations off or power-saver).
// Started from shell.qml (LiteMode.load(), added by templates/quickshell-ii/install.sh).
Singleton {
    id: root

    property bool gameMode: false // from the game mode flag file, checked at start and after every Hyprland config reload
    readonly property bool powerSaver: PowerProfiles.profile === PowerProfile.PowerSaver
    readonly property bool active: gameMode || powerSaver

    readonly property string stateDir: `${Quickshell.env("HOME")}/.local/state`
    readonly property string gameFlag: `${stateDir}/hypr-gamemode`
    readonly property string saverFlag: `${stateDir}/hypr-powersave`
    property bool started: false

    function load() {}

    readonly property string weFlag: `${stateDir}/hypr-gamemode-stopped-wallpaper`
    readonly property string syncFlag: `${stateDir}/hypr-gamemode-stopped-syncthing`

    // pkill/pgrep match process names (linux-wallpaper is truncated by the kernel), never this command line
    readonly property string freeCmd: `
        if pgrep -x we-manager >/dev/null || pgrep -x linux-wallpaper >/dev/null; then
            mkdir -p "${stateDir}"; touch "${weFlag}"
            pkill -x we-manager
            pkill -CONT linux-wallpaper; pkill linux-wallpaper   # a stopped process only acts on SIGTERM once resumed
            for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x we-manager >/dev/null || pgrep -x linux-wallpaper >/dev/null || break; sleep 0.5; done
            pkill -KILL -x we-manager; pkill -KILL linux-wallpaper
        fi
        if systemctl --user -q is-active syncthing.service; then
            mkdir -p "${stateDir}"; touch "${syncFlag}"; systemctl --user stop syncthing.service
        fi`

    function restoreCmd(signal) {
        return `
        if [ -e "${weFlag}" ]; then
            rm -f "${weFlag}"
            pgrep -x we-manager >/dev/null || setsid -f "$HOME/.local/bin/ii-wallpaper-start" >/dev/null 2>&1
        fi
        if [ -e "${syncFlag}" ]; then rm -f "${syncFlag}"; systemctl --user start syncthing.service; fi
        pkill ${signal} linux-wallpaper`;
    }

    function applyWallpaper() {
        Quickshell.execDetached(["bash", "-c", root.gameMode ? root.freeCmd : root.restoreCmd(root.powerSaver ? "-STOP" : "-CONT")]);
    }

    // Lua config (Hyprland 0.56): `hyprctl keyword` is refused, runtime changes go through `hyprctl eval`, one hl.config per call
    readonly property string saverEval: `hyprctl eval 'hl.config({animations={enabled=false}})'; hyprctl eval 'hl.config({decoration={blur={enabled=false}}})'`

    function applySaverKeywords() {
        if (root.powerSaver)
            Quickshell.execDetached(["bash", "-c", root.saverEval]);
    }

    function syncPowerSaver() {
        if (!root.started) return;
        const cmd = root.powerSaver
            // entering: the flag makes rules.lua skip the translucency rule; the reload then fires configreloaded,
            // which re-applies the keywords. Already flagged (shell restart): just re-apply the keywords.
            ? `if [ -e "${root.saverFlag}" ]; then ${root.saverEval}
               else mkdir -p "${root.stateDir}" && touch "${root.saverFlag}" && hyprctl reload; fi`
            : `if [ -e "${root.saverFlag}" ]; then rm -f "${root.saverFlag}"; hyprctl reload; fi`;
        Quickshell.execDetached(["bash", "-c", cmd]);
    }

    // Switching modes can flip `active` twice in a fraction of a second (game mode on: the profile leaves power-saver before the
    // reload reveals the game flag). Two detached pkills can then land in either order, so apply once after it settles.
    onActiveChanged: wallpaperSettle.restart()
    onPowerSaverChanged: syncPowerSaver()
    Component.onCompleted: {
        gameFlagCheck.running = true;
        wallpaperSettle.restart(); // also resumes an engine left frozen by a previous shell instance
    }

    Timer {
        id: wallpaperSettle
        interval: 750
        onTriggered: root.applyWallpaper()
    }

    // Give power-profiles-daemon a moment to report the real profile before touching Hyprland at startup
    Timer {
        interval: 2000
        running: true
        onTriggered: {
            root.started = true;
            root.syncPowerSaver();
        }
    }

    Process {
        id: gameFlagCheck
        command: ["test", "-e", root.gameFlag]
        onExited: (exitCode, exitStatus) => root.gameMode = exitCode === 0
    }

    Connections {
        target: HyprlandConfig
        function onReloaded() {
            gameFlagCheck.running = true; // the game mode toggle writes/removes its flag, then reloads
            root.applySaverKeywords();    // a reload resets runtime keywords
        }
    }

    Timer {
        interval: 15000
        running: root.active
        repeat: true
        onTriggered: root.applyWallpaper()
    }

    Binding {
        target: Appearance
        property: "liteMode"
        value: root.active
    }
}
