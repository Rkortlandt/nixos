// core/SystemStatsService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property int cpuUsage: 0
    property int ramUsage: 0
    property int cpuTemp: 0
    property int gpuUsage: 0
    property int gpuTemp: 0

    property int activeListeners: 0

    function registerListener(active) {
        if (active) {
            activeListeners++;
            refresh();
        } else {
            activeListeners = Math.max(0, activeListeners - 1);
        }
    }

    function refresh() {
        if (!statsProc.running) {
            statsProc.running = true;
        }
    }

    Process {
        id: statsProc
        command: [Quickshell.shellDir + "/core/.quickbar-helper", "stats"]
        stdout: StdioCollector {
            onStreamFinished: {
                let parts = this.text.trim().split(/\s+/);
                if (parts.length >= 5) {
                    let c = parseInt(parts[0]);
                    let r = parseInt(parts[1]);
                    let ct = parseInt(parts[2]);
                    let g = parseInt(parts[3]);
                    let gt = parseInt(parts[4]);
                    if (!isNaN(c)) root.cpuUsage = c;
                    if (!isNaN(r)) root.ramUsage = r;
                    if (!isNaN(ct)) root.cpuTemp = ct;
                    if (!isNaN(g)) root.gpuUsage = g;
                    if (!isNaN(gt)) root.gpuTemp = gt;
                }
            }
        }
    }

    // Prime CPU stat baseline on startup so the first reveal has a real delta
    Timer {
        id: primeTimer
        interval: 400
        running: true
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        interval: 2500
        running: root.activeListeners > 0
        repeat: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: root.refresh()
}
