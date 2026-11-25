pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.modules.common.models.hyprland

// Lite mode: while game mode is on (Quickshell toggle, Hyprland animations off) or the power profile is power-saver, the
// background extras stop drawing:
// - the Wallpaper Engine renderer (linux-wallpaperengine, started by WE Manager) is frozen with SIGSTOP and keeps its
//   last frame on screen; SIGCONT resumes it. Re-applied every 15 s so an engine that WE Manager restarts (playlist,
//   another wallpaper) is frozen too.
// - the music-reactive bar stops cava on its own (bar/BarMorph.qml checks the same two conditions).
// Started from shell.qml (LiteMode.load(), added by templates/quickshell-ii/install.sh).
Singleton {
    id: root

    readonly property bool gameMode: animOpt.value !== undefined && !animOpt.value // undefined until hyprctl answers
    readonly property bool powerSaver: PowerProfiles.profile === PowerProfile.PowerSaver
    readonly property bool active: gameMode || powerSaver

    function load() {}

    function apply() {
        // pkill matches the process name (linux-wallpaper, truncated by the kernel), never this command line
        Quickshell.execDetached(["pkill", root.active ? "-STOP" : "-CONT", "linux-wallpaper"]);
    }

    onActiveChanged: apply()
    Component.onCompleted: apply() // also resumes an engine left frozen by a previous shell instance

    HyprlandConfigOption {
        id: animOpt
        key: "animations:enabled"
    }

    Timer {
        interval: 15000
        running: root.active
        repeat: true
        onTriggered: root.apply()
    }
}
