// core/MediaService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Mpris

Singleton {
    id: root

    // =========================================================================
    // 1. MPRIS PLAYER STATE TRACKING & STACK ORDER
    // =========================================================================
    // Ordered stack of valid players: index 0 is the active/top player.
    // Pausing the active player never demotes or switches it.
    property var playerStack: []
    readonly property var allPlayers: Mpris.players.values
    readonly property var activePlayer: playerStack.length > 0 ? playerStack[0] : null
    readonly property var players: playerStack
    readonly property bool hasMultiplePlayers: playerStack.length > 1

    function isPlayerValid(p) {
        return p !== null && p !== undefined && (p.isPlaying || (p.trackTitle && p.trackTitle.length > 0));
    }

    function syncPlayers(newlyPlayingPlayer) {
        let rawList = Mpris.players.values || [];
        let validList = [];
        for (let i = 0; i < rawList.length; i++) {
            let p = rawList[i];
            if (isPlayerValid(p)) {
                validList.push(p);
            }
        }

        if (validList.length === 0) {
            if (playerStack.length !== 0) {
                playerStack = [];
            }
            return;
        }

        // Preserve existing stack order for all still-valid players
        let nextStack = [];
        for (let i = 0; i < playerStack.length; i++) {
            let existing = playerStack[i];
            if (validList.indexOf(existing) !== -1) {
                nextStack.push(existing);
            }
        }

        // Collect newly appeared valid players
        let added = [];
        for (let i = 0; i < validList.length; i++) {
            let p = validList[i];
            if (nextStack.indexOf(p) === -1) {
                added.push(p);
            }
        }

        if (nextStack.length === 0) {
            // Initial population or recovery after all previous players closed: prefer playing first
            let playing = [];
            let paused = [];
            for (let i = 0; i < added.length; i++) {
                if (added[i].isPlaying)
                    playing.push(added[i]);
                else
                    paused.push(added[i]);
            }
            nextStack = playing.concat(paused);
        } else {
            let activeIsPlaying = nextStack[0].isPlaying;
            for (let i = 0; i < added.length; i++) {
                let p = added[i];
                if (!activeIsPlaying && p.isPlaying) {
                    nextStack.unshift(p);
                    activeIsPlaying = true;
                } else {
                    nextStack.push(p);
                }
            }
        }

        // If a background player just transitioned false -> true while the active player is not playing, promote it
        if (newlyPlayingPlayer && nextStack.length > 1) {
            let idx = nextStack.indexOf(newlyPlayingPlayer);
            if (idx > 0 && !nextStack[0].isPlaying) {
                nextStack.splice(idx, 1);
                nextStack.unshift(newlyPlayingPlayer);
            }
        }

        let changed = nextStack.length !== playerStack.length;
        if (!changed) {
            for (let i = 0; i < nextStack.length; i++) {
                if (nextStack[i] !== playerStack[i]) {
                    changed = true;
                    break;
                }
            }
        }
        if (changed) {
            playerStack = nextStack;
        }
    }

    function selectPlayer(player) {
        if (!player)
            return;
        let idx = playerStack.indexOf(player);
        if (idx <= 0)
            return;
        let nextStack = playerStack.slice();
        nextStack.splice(idx, 1);
        nextStack.unshift(player);
        playerStack = nextStack;
    }

    Connections {
        target: Mpris.players
        ignoreUnknownSignals: true
        function onValuesChanged() {
            root.syncPlayers(null);
        }
    }

    Instantiator {
        model: Mpris.players.values
        delegate: QtObject {
            required property var modelData
            property bool wasPlaying: modelData ? modelData.isPlaying : false

            readonly property Connections _conn: Connections {
                target: modelData ?? null
                ignoreUnknownSignals: true
                function onIsPlayingChanged() {
                    let nowPlaying = modelData ? modelData.isPlaying : false;
                    let justStarted = !wasPlaying && nowPlaying;
                    wasPlaying = nowPlaying;
                    root.syncPlayers(justStarted ? modelData : null);
                }
                function onTrackTitleChanged() {
                    root.syncPlayers(null);
                }
            }
        }
        onObjectAdded: (index, object) => root.syncPlayers(null)
        onObjectRemoved: (index, object) => root.syncPlayers(null)
    }

    readonly property bool isPlaying: activePlayer?.isPlaying ?? false
    readonly property bool hasActiveTrack: activePlayer !== null && (activePlayer.isPlaying || (activePlayer.trackTitle && activePlayer.trackTitle.length > 0))
    readonly property string title: activePlayer?.trackTitle || "No Media"
    readonly property string artist: activePlayer?.trackArtist || ""
    readonly property string album: activePlayer?.trackAlbum || (activePlayer?.identity || "")
    readonly property string artUrl: activePlayer?.trackArtUrl || ""
    readonly property real length: activePlayer?.length || 0
    readonly property bool canSeek: activePlayer?.canSeek ?? false

    // Position tracking with smooth interpolation
    property real currentPosition: activePlayer?.position ?? 0

    Connections {
        target: root.activePlayer
        function onPositionChanged() {
            if (root.activePlayer && Math.abs(root.activePlayer.position - root.currentPosition) > 1.0) {
                root.currentPosition = root.activePlayer.position;
            }
        }
        function onPlaybackStateChanged() {
            if (root.activePlayer)
                root.currentPosition = root.activePlayer.position ?? 0;
        }
        function onTrackTitleChanged() {
            if (root.activePlayer)
                root.currentPosition = root.activePlayer.position ?? 0;
        }
    }

    onActivePlayerChanged: {
        root.currentPosition = root.activePlayer?.position ?? 0;
        resetCava();
    }

    Timer {
        id: progressTimer
        interval: 250
        running: root.isPlaying
        repeat: true
        onTriggered: {
            if (!root.activePlayer)
                return;
            let len = root.length;
            let pPos = root.activePlayer.position;
            if (pPos !== undefined && Math.abs(pPos - root.currentPosition) > 2.0) {
                root.currentPosition = pPos;
            } else {
                let nextPos = root.currentPosition + 0.25;
                if (len > 0 && nextPos > len)
                    nextPos = len;
                root.currentPosition = nextPos;
            }
        }
    }

    // =========================================================================
    // 2. ALBUM ART ACCENT COLOR & CACHE
    // =========================================================================
    property var accentColorCache: ({})
    property color accentColor: "#ffffff"
    readonly property color accentHoverColor: Qt.lighter(accentColor, 1.18)
    readonly property color accentPressedColor: Qt.darker(accentColor, 1.2)

    readonly property bool useDarkPlayIcon: {
        let r = accentColor.r;
        let g = accentColor.g;
        let b = accentColor.b;
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b;
        return luminance > 0.45;
    }

    Process {
        id: accentProc
        property string pendingUrl: ""
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                let col = data.trim();
                if (col.length > 0 && col.startsWith("#")) {
                    let url = accentProc.pendingUrl;
                    if (url) {
                        let c = root.accentColorCache;
                        c[url] = col;
                        root.accentColorCache = c;
                    }
                    if (url === root.artUrl || !root.artUrl) {
                        root.accentColor = col;
                    }
                }
            }
        }
    }

    function updateAccentColor() {
        let url = root.artUrl;
        if (!url || url.length === 0) {
            root.accentColor = "#ffffff";
            return;
        }
        if (root.accentColorCache && root.accentColorCache[url]) {
            root.accentColor = root.accentColorCache[url];
            return;
        }
        accentProc.pendingUrl = url;
        accentProc.command = [
            Quickshell.shellDir + "/core/.quickbar-helper",
            "accent",
            url,
            "#ffffff"
        ];
        accentProc.running = true;
    }

    onArtUrlChanged: updateAccentColor()
    Component.onCompleted: {
        syncPlayers(null);
        updateAccentColor();
    }

    // =========================================================================
    // 3. PERSISTENT CAVA VISUALIZER CONNECTION
    // =========================================================================
    // Stays open continuously while music is playing
    property bool cavaConnected: false
    property var cavaValues: [4.0, 4.0, 4.0, 4.0, 4.0, 4.0]
    property var cavaBars: []

    Process {
        id: cavaProc
        running: root.isPlaying
        command: [
            Quickshell.shellDir + "/core/.cava-fast/bin/cava",
            "-p",
            Quickshell.shellDir + "/core/cava.conf"
        ]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                let line = data.trim();
                if (!line)
                    return;
                let parts = line.split(";");
                let arr = [];
                let total = parts.length;
                for (let i = 0; i < total; i++) {
                    if (parts[i].length > 0) {
                        let v = parseInt(parts[i]);
                        arr.push(isNaN(v) ? 0 : v);
                    }
                }
                if (arr.length > 0) {
                    root.cavaBars = arr;
                    let vals = [];
                    let len = arr.length - 1;
                    for (let b = 0; b < 6; b++) {
                        let idx = Math.floor(b * len / 5);
                        let v = arr[idx] || 0;
                        let h = Math.max(3.5, Math.min(18.0, 3.5 + (v / 100.0) * 14.5));
                        vals.push(h);
                    }
                    root.cavaValues = vals;
                    if (!root.cavaConnected) {
                        root.cavaConnected = true;
                    }
                }
            }
        }
    }

    function resetCava() {
        cavaConnected = false;
        cavaValues = [4.0, 4.0, 4.0, 4.0, 4.0, 4.0];
        cavaBars = [];
    }

    onIsPlayingChanged: {
        resetCava();
    }


    // =========================================================================
    // 4. PLAYBACK CONTROLS & UTILITIES
    // =========================================================================
    function togglePlaying() {
        root.activePlayer?.togglePlaying();
    }

    function previous() {
        root.activePlayer?.previous();
    }

    function next() {
        root.activePlayer?.next();
    }

    function seek(targetSeconds) {
        if (root.activePlayer && root.activePlayer.canSeek) {
            root.activePlayer.position = targetSeconds;
        }
        root.currentPosition = targetSeconds;
    }

    function formatTime(seconds) {
        if (!seconds || isNaN(seconds) || seconds < 0)
            return "0:00";
        let total = Math.floor(seconds);
        let h = Math.floor(total / 3600);
        let m = Math.floor((total % 3600) / 60);
        let s = total % 60;
        let sStr = s < 10 ? "0" + s : "" + s;
        if (h > 0) {
            let mStr = m < 10 ? "0" + m : "" + m;
            return h + ":" + mStr + ":" + sStr;
        }
        return m + ":" + sStr;
    }

    // =========================================================================
    // 5. OPEN / FOCUS ACTIVE MEDIA APPLICATION (WITH BACK-AND-FORTH TOGGLE)
    // =========================================================================
    signal playerAppOpened()
    property var previousFocusState: null

    Process {
        id: hyprNoWarpProc
    }

    function dispatchNoWarp(commands) {
        if (!commands || commands.length === 0)
            return;
        let batch = "keyword cursor:no_warps true ; "
            + commands.map(c => "dispatch " + c).join(" ; ")
            + " ; keyword cursor:no_warps false";
        hyprNoWarpProc.running = false;
        hyprNoWarpProc.command = ["hyprctl", "--batch", batch];
        hyprNoWarpProc.running = true;
    }

    function formatHyprAddress(addr) {
        if (!addr)
            return "";
        let s = String(addr);
        return s.startsWith("0x") ? s : ("0x" + s);
    }

    function closeSpecialWorkspaceCmd(specialWsName) {
        if (!specialWsName || specialWsName.length === 0)
            return "";
        let shortName = specialWsName.startsWith("special:")
            ? specialWsName.substring("special:".length)
            : specialWsName;
        return shortName.length > 0 ? ("togglespecialworkspace " + shortName) : "togglespecialworkspace";
    }

    function openActivePlayer() {
        if (!activePlayer)
            return;

        // 1. Identify candidate keys to match in Hyprland
        let de = (activePlayer.desktopEntry || "").toLowerCase();
        let id = (activePlayer.identity || "").toLowerCase();
        let dbus = (activePlayer.dbusName || "").toLowerCase();

        let dbusBase = "";
        if (dbus.startsWith("org.mpris.mediaplayer2.")) {
            let parts = dbus.substring("org.mpris.mediaplayer2.".length).split(".");
            if (parts.length > 0)
                dbusBase = parts[0];
        }

        let searchKeys = [];
        if (de.length > 0) searchKeys.push(de);
        if (id.length > 0) searchKeys.push(id);
        if (dbusBase.length > 0) searchKeys.push(dbusBase);

        if (dbus.includes("spotify") || id.includes("spotify")) {
            searchKeys.push("spotify");
        }

        let targetToplevel = null;
        let toplevelList = (Hyprland.toplevels && Hyprland.toplevels.values) ? Hyprland.toplevels.values : [];

        for (let i = 0; i < toplevelList.length; i++) {
            let tl = toplevelList[i];
            if (!tl) continue;

            let tlClass = ((tl.lastIpcObject && tl.lastIpcObject.class) || (tl.wayland && tl.wayland.appId) || "").toLowerCase();
            let tlInitialClass = ((tl.lastIpcObject && tl.lastIpcObject.initialClass) || "").toLowerCase();
            let tlTitle = (tl.title || "").toLowerCase();

            for (let k = 0; k < searchKeys.length; k++) {
                let key = searchKeys[k];
                if (!key) continue;
                if (tlClass.includes(key) || tlInitialClass.includes(key) || key.includes(tlClass)) {
                    targetToplevel = tl;
                    break;
                }
            }
            if (targetToplevel) break;

            if (root.title && root.title !== "No Media" && tlTitle.includes(root.title.toLowerCase())) {
                targetToplevel = tl;
                break;
            }
        }

        // 2. Capture current Hyprland position
        let currentSpecial = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.lastIpcObject && Hyprland.focusedMonitor.lastIpcObject.specialWorkspace)
            ? (Hyprland.focusedMonitor.lastIpcObject.specialWorkspace.name || "")
            : "";
        let currentWorkspace = (Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace && Hyprland.focusedMonitor.activeWorkspace.name)
            ? Hyprland.focusedMonitor.activeWorkspace.name
            : ((Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.name) ? Hyprland.focusedWorkspace.name : "");
        let currentAddress = (Hyprland.activeToplevel && Hyprland.activeToplevel.address)
            ? String(Hyprland.activeToplevel.address)
            : "";

        let targetWs = (targetToplevel && targetToplevel.workspace && targetToplevel.workspace.name)
            ? targetToplevel.workspace.name
            : "";
        let targetAddr = (targetToplevel && targetToplevel.address)
            ? String(targetToplevel.address)
            : "";

        // 3. If already at the media source and we have a saved previous position, navigate back
        let isAtTarget = false;
        if (root.previousFocusState && targetToplevel) {
            let onTargetWs = targetWs.startsWith("special:")
                ? (currentSpecial === targetWs)
                : (currentSpecial.length === 0 && currentWorkspace === targetWs);
            if ((targetAddr.length > 0 && currentAddress === targetAddr) ||
                (onTargetWs && root.previousFocusState.targetAddress === targetAddr)) {
                isAtTarget = true;
            }
        }

        if (isAtTarget) {
            let prev = root.previousFocusState;
            root.previousFocusState = null;
            let cmds = [];

            if (prev.specialWorkspace && prev.specialWorkspace.length > 0) {
                if (prev.workspaceName && prev.workspaceName.length > 0 && currentWorkspace !== prev.workspaceName) {
                    cmds.push("workspace " + prev.workspaceName);
                }
                if (currentSpecial !== prev.specialWorkspace) {
                    let prevSpecialShort = prev.specialWorkspace.startsWith("special:")
                        ? prev.specialWorkspace.substring("special:".length)
                        : prev.specialWorkspace;
                    cmds.push(prevSpecialShort.length > 0 ? ("togglespecialworkspace " + prevSpecialShort) : "togglespecialworkspace");
                }
            } else {
                // Returning to a normal workspace: leave any currently open special workspace
                if (currentSpecial.length > 0) {
                    let closeCmd = closeSpecialWorkspaceCmd(currentSpecial);
                    if (closeCmd.length > 0) cmds.push(closeCmd);
                }
                if (prev.workspaceName && prev.workspaceName.length > 0 && currentWorkspace !== prev.workspaceName) {
                    cmds.push("workspace " + prev.workspaceName);
                }
            }

            if (prev.windowAddress && prev.windowAddress.length > 0) {
                let exists = false;
                for (let i = 0; i < toplevelList.length; i++) {
                    if (toplevelList[i] && String(toplevelList[i].address) === prev.windowAddress) {
                        exists = true;
                        break;
                    }
                }
                if (exists) {
                    cmds.push("focuswindow address:" + formatHyprAddress(prev.windowAddress));
                }
            }

            dispatchNoWarp(cmds);
            MenuService.close();
            root.playerAppOpened();
            return;
        }

        // 4. Navigating TO the media source: remember current position
        root.previousFocusState = {
            workspaceName: currentWorkspace,
            specialWorkspace: currentSpecial,
            windowAddress: currentAddress,
            targetAddress: targetAddr
        };

        let cmds = [];

        if (targetToplevel) {
            if (targetWs.startsWith("special:")) {
                let specialName = targetWs.substring("special:".length);
                if (currentSpecial !== targetWs) {
                    cmds.push(specialName.length > 0 ? ("togglespecialworkspace " + specialName) : "togglespecialworkspace");
                }
            } else {
                // Target is on a normal workspace: leave any currently open special workspace
                if (currentSpecial.length > 0) {
                    let closeCmd = closeSpecialWorkspaceCmd(currentSpecial);
                    if (closeCmd.length > 0) cmds.push(closeCmd);
                }
                if (targetWs.length > 0) {
                    cmds.push("workspace " + targetWs);
                }
            }
            if (targetAddr.length > 0) {
                cmds.push("focuswindow address:" + formatHyprAddress(targetAddr));
            }
        } else {
            // Fallback: try MPRIS raise and Hyprland class match
            if (activePlayer.canRaise && typeof activePlayer.raise === "function") {
                try {
                    activePlayer.raise();
                } catch (e) {}
            }
            if (currentSpecial.length > 0) {
                let closeCmd = closeSpecialWorkspaceCmd(currentSpecial);
                if (closeCmd.length > 0) cmds.push(closeCmd);
            }
            let fallback = de || id || dbusBase;
            if (fallback.length > 0) {
                cmds.push("focuswindow " + fallback);
            }
        }

        dispatchNoWarp(cmds);
        MenuService.close();
        root.playerAppOpened();
    }
}
