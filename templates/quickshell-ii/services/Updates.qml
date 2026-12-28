pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * System updates (apt). Replaces upstream's Arch-only service, keeping its properties.
 * `pc-update --status` (bin/pc-update) simulates the upgrade maintenance/update.sh would do; `pc-update --notify` announces it.
 */
Singleton {
    id: root

    readonly property string tool: Quickshell.env("HOME") + "/.local/bin/pc-update"
    property bool available: false
    property alias checking: statusProc.running
    property var info: ({})
    readonly property int count: info.count ?? 0
    readonly property string restart: info.restart ?? ""
    readonly property bool bootUnsafe: info.bootUnsafe ?? false

    readonly property bool updateAdvised: available && count > Config.options.updates.adviseUpdateThreshold
    readonly property bool updateStronglyAdvised: available && count > Config.options.updates.stronglyAdviseUpdateThreshold

    function load() {}
    function refresh() {
        if (!statusProc.running)
            statusProc.running = true;
    }
    function run() {
        Quickshell.execDetached(["bash", "-c", Config.options.apps.update]);
    }

    Timer {
        interval: Config.options.updates.checkInterval * 60 * 1000
        repeat: true
        running: Config.ready && Config.options.updates.enableCheck
        onTriggered: root.refresh()
    }

    Timer { // not during login
        interval: 20000
        running: Config.ready && Config.options.updates.enableCheck
        onTriggered: root.refresh()
    }

    Process {
        id: statusProc
        command: [root.tool, "--status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(text);
                    root.available = parsed.ok;
                    if (!parsed.ok) return; // apt is broken or busy: keep the last answer
                    root.info = parsed;
                    if (parsed.count > 0 && Config.options.updates.enableCheck)
                        Quickshell.execDetached([root.tool, "--notify"]); // decides itself whether it is time for one
                } catch (e) {
                    root.available = false;
                    console.warn("[Updates] no usable answer from pc-update --status:", e);
                }
            }
        }
    }

    IpcHandler {
        target: "updates"

        function refresh(): void {
            root.refresh();
        }
    }
}
