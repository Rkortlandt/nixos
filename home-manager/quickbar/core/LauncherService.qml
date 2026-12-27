// core/LauncherService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool isOpen: false
    property string activeMode: "apps" // "apps" | "wallpapers" | "calc"
    property var usageCounts: ({})
    property int usageVersion: 0

    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || ((Quickshell.env("HOME") || "/home/ss-pro") + "/.cache")) + "/quickbar"
    readonly property string usageFilePath: root.cacheDir + "/launcher-usage.json"
    property string pendingSavePayload: "{}"

    Process {
        id: loadUsageProc
        command: ["sh", "-c", "if [ -f \"$1\" ]; then cat \"$1\"; fi", "sh", root.usageFilePath]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = (this.text || "").trim();
                if (!raw)
                    return;
                try {
                    let parsed = JSON.parse(raw);
                    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                        root.usageCounts = parsed;
                        root.usageVersion++;
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: saveUsageProc
        command: [
            "sh", "-c",
            "mkdir -p \"$1\" && printf '%s' \"$3\" > \"$2.tmp\" && mv \"$2.tmp\" \"$2\"",
            "sh", root.cacheDir, root.usageFilePath, root.pendingSavePayload
        ]
    }

    function appKey(app) {
        if (!app)
            return "";
        return String(app.id || app.name || "");
    }

    function getUsageCount(app) {
        let key = appKey(app);
        if (!key)
            return 0;
        let val = root.usageCounts[key];
        return (typeof val === "number" && val > 0) ? val : 0;
    }

    function recordLaunch(app) {
        let key = appKey(app);
        if (!key)
            return;
        let next = Object.assign({}, root.usageCounts);
        next[key] = (typeof next[key] === "number" ? next[key] : 0) + 1;
        root.usageCounts = next;
        root.usageVersion++;
        root.pendingSavePayload = JSON.stringify(next);
        if (saveUsageProc.running) {
            saveUsageProc.running = false;
        }
        saveUsageProc.running = true;
    }

    function setMode(mode) {
        let next = (mode === "wallpapers" || mode === "calc") ? mode : "apps";
        activeMode = next;
        if (next === "wallpapers") {
            WallpaperService.refresh();
        }
    }

    function open(mode = "apps") {
        ConnectivityService.close();
        MenuService.close();
        NotificationService.close();
        setMode(mode);
        isOpen = true;
    }

    function close() {
        isOpen = false;
    }

    function toggle(mode = "apps") {
        if (isOpen && activeMode === mode) {
            close();
        } else {
            open(mode);
        }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void {
            root.toggle();
        }
        function open(): void {
            root.open();
        }
        function close(): void {
            root.close();
        }
    }
}
