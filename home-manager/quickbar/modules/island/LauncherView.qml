// modules/island/LauncherView.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../../core"

FocusScope {
    id: root
    anchors.fill: parent
    focus: LauncherService.isOpen

    Keys.onEscapePressed: event => {
        LauncherService.close();
        event.accepted = true;
    }

    // Catch clicks inside launcher card so they do not fall through to the dismissal backdrop
    MouseArea {
        anchors.fill: parent
        onClicked: {}
    }

    property int selectedIndex: 0
    property int appsVersion: 0
    readonly property string activeMode: LauncherService.activeMode
    readonly property bool isWallpaperMode: activeMode === "wallpapers"
    readonly property bool isCalcMode: activeMode === "calc"
    readonly property var modes: [
        { id: "apps", label: "APPS" },
        { id: "wallpapers", label: "WALLPAPERS" },
        { id: "calc", label: "CALC" }
    ]

    // Qalculate state
    property string calcExprPending: ""
    property string calcResult: ""
    property string calcFullOutput: ""
    property bool calcCopied: false
    property var calcHistory: []

    Timer {
        id: calcDebounceTimer
        interval: 120
        repeat: false
        onTriggered: root.evaluateCalc()
    }

    Timer {
        id: calcCopiedTimer
        interval: 1200
        repeat: false
        onTriggered: root.calcCopied = false
    }

    Process {
        id: calcProc
        command: [
            "sh", "-c",
            "res=$(qalc -t \"$1\" 2>/dev/null | tail -n1); " +
            "full=$(qalc \"$1\" 2>/dev/null | tail -n1); " +
            "printf 'RES:%s\\nFULL:%s\\n' \"$res\" \"$full\"",
            "sh", root.calcExprPending
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = (this.text || "").split("\n");
                let res = "";
                let full = "";
                for (let i = 0; i < lines.length; i++) {
                    if (lines[i].startsWith("RES:")) {
                        res = lines[i].slice(4).trim();
                    } else if (lines[i].startsWith("FULL:")) {
                        full = lines[i].slice(5).trim();
                    }
                }
                root.calcResult = res;
                root.calcFullOutput = full;
            }
        }
    }

    Process {
        id: copyProc
        property string textToCopy: ""
        command: ["wl-copy", "--", copyProc.textToCopy]
    }

    function evaluateCalc() {
        let q = (searchInput.text || "").trim();
        if (!q) {
            root.calcResult = "";
            root.calcFullOutput = "";
            return;
        }
        root.calcExprPending = q;
        if (calcProc.running) {
            calcProc.running = false;
        }
        calcProc.running = true;
    }

    function copyCalcResult(val, exprToSave = "") {
        if (!val)
            return;
        copyProc.textToCopy = val;
        if (copyProc.running) {
            copyProc.running = false;
        }
        copyProc.running = true;
        root.calcCopied = true;
        calcCopiedTimer.restart();

        if (exprToSave) {
            let next = root.calcHistory.slice();
            if (next.length === 0 || next[0].expr !== exprToSave || next[0].result !== val) {
                next.unshift({ expr: exprToSave, result: val });
                if (next.length > 8)
                    next = next.slice(0, 8);
                root.calcHistory = next;
            }
        }
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root.appsVersion++;
        }
    }

    Connections {
        target: DesktopEntries.applications ?? null
        ignoreUnknownSignals: true
        function onValuesChanged() {
            root.appsVersion++;
        }
    }

    readonly property var rawApps: {
        let dummy = root.appsVersion;
        return (DesktopEntries.applications && DesktopEntries.applications.values) ? DesktopEntries.applications.values : [];
    }

    readonly property var filteredApps: {
        let usageTick = LauncherService.usageVersion;
        let list = [];
        let q = (searchInput.text || "").toLowerCase().trim();
        for (let i = 0; i < rawApps.length; i++) {
            let app = rawApps[i];
            if (!app || app.noDisplay)
                continue;
            let name = (app.name || "").toLowerCase();
            let gen = (app.genericName || "").toLowerCase();
            let com = (app.comment || "").toLowerCase();
            if (q.length === 0 || name.includes(q) || gen.includes(q) || com.includes(q)) {
                list.push(app);
            }
        }
        list.sort((a, b) => {
            let countDiff = LauncherService.getUsageCount(b) - LauncherService.getUsageCount(a);
            if (countDiff !== 0)
                return countDiff;
            if (q.length > 0) {
                let aStarts = (a.name || "").toLowerCase().startsWith(q) ? 1 : 0;
                let bStarts = (b.name || "").toLowerCase().startsWith(q) ? 1 : 0;
                if (bStarts !== aStarts)
                    return bStarts - aStarts;
            }
            return (a.name || "").localeCompare(b.name || "", undefined, {
                sensitivity: 'base'
            });
        });
        return list;
    }

    readonly property var filteredWallpapers: {
        let raw = WallpaperService.wallpapers || [];
        let q = (searchInput.text || "").toLowerCase().trim();
        if (q.length === 0)
            return raw;
        let list = [];
        for (let i = 0; i < raw.length; i++) {
            let wp = raw[i];
            if (!wp)
                continue;
            let name = (wp.name || "").toLowerCase();
            let file = (wp.fileName || "").toLowerCase();
            if (name.includes(q) || file.includes(q)) {
                list.push(wp);
            }
        }
        return list;
    }

    onFilteredAppsChanged: {
        if (!root.isWallpaperMode) {
            root.selectedIndex = 0;
            listView.contentY = 0;
        }
    }

    onFilteredWallpapersChanged: {
        if (root.isWallpaperMode) {
            root.selectActiveWallpaper();
        }
    }

    onActiveModeChanged: {
        if (root.isWallpaperMode) {
            root.selectActiveWallpaper();
        } else if (root.isCalcMode) {
            root.selectedIndex = 0;
            root.calcCopied = false;
            root.evaluateCalc();
        } else {
            root.selectedIndex = 0;
            listView.contentY = 0;
        }
        searchInput.forceActiveFocus();
    }

    function selectActiveWallpaper() {
        let activeIdx = 0;
        let cur = WallpaperService.currentWallpaper;
        if (cur) {
            for (let i = 0; i < root.filteredWallpapers.length; i++) {
                if (root.filteredWallpapers[i].path === cur) {
                    activeIdx = i;
                    break;
                }
            }
        }
        root.selectedIndex = activeIdx;
        if (wpGridView.count > 0) {
            wpGridView.positionViewAtIndex(root.selectedIndex, GridView.Contain);
        }
    }

    function launchApp(app) {
        if (!app)
            return;
        LauncherService.recordLaunch(app);
        LauncherService.close();
        app.execute();
    }

    function applyWallpaper(wp) {
        if (!wp || !wp.path)
            return;
        WallpaperService.setWallpaper(wp.path);
    }

    function switchModeByDelta(delta) {
        let idx = 0;
        for (let i = 0; i < root.modes.length; i++) {
            if (root.modes[i].id === root.activeMode) {
                idx = i;
                break;
            }
        }
        let nextIdx = (idx + delta + root.modes.length) % root.modes.length;
        LauncherService.setMode(root.modes[nextIdx].id);
    }

    function resetAndFocus() {
        searchInput.text = "";
        root.calcResult = "";
        root.calcFullOutput = "";
        root.calcCopied = false;
        if (root.isWallpaperMode) {
            root.selectActiveWallpaper();
        } else {
            root.selectedIndex = 0;
            listView.contentY = 0;
        }
        root.forceActiveFocus();
        focusTimer.restart();
    }

    Timer {
        id: focusTimer
        interval: 30
        repeat: false
        onTriggered: {
            root.forceActiveFocus();
            searchInput.forceActiveFocus();
        }
    }

    onActiveFocusChanged: {
        if (activeFocus && LauncherService.isOpen) {
            searchInput.forceActiveFocus();
        }
    }

    Connections {
        target: LauncherService
        function onIsOpenChanged() {
            if (LauncherService.isOpen) {
                root.resetAndFocus();
            }
        }
    }

    Component.onCompleted: {
        if (LauncherService.isOpen) {
            root.resetAndFocus();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 12
        anchors.bottomMargin: 8
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 0

        // =====================================================================
        // 1. SEAMLESS TOP SEARCH BAR WITH BOX CURSOR + MODE TABS ABOVE DIVIDER
        // =====================================================================
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: 32
            Layout.maximumHeight: 32
            spacing: 10

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                TextInput {
                    id: searchInput
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.normalText
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.bold: true
                    selectByMouse: true
                    clip: true
                    focus: true

                    onTextChanged: {
                        if (root.isCalcMode) {
                            root.calcCopied = false;
                            if ((text || "").trim().length === 0) {
                                calcDebounceTimer.stop();
                                root.calcResult = "";
                                root.calcFullOutput = "";
                            } else {
                                calcDebounceTimer.restart();
                            }
                        }
                    }

                    cursorDelegate: Component {
                        Rectangle {
                            width: 8
                            height: Math.max(15, searchInput.cursorRectangle.height)
                            radius: 1.5
                            color: Theme.normalText
                            visible: searchInput.cursorVisible

                            SequentialAnimation on opacity {
                                running: searchInput.activeFocus
                                loops: Animation.Infinite
                                NumberAnimation { to: 1.0; duration: 0 }
                                PauseAnimation { duration: 530 }
                                NumberAnimation { to: 0.15; duration: 120 }
                                PauseAnimation { duration: 420 }
                                NumberAnimation { to: 1.0; duration: 120 }
                            }
                        }
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: "type to search"
                        color: "#555555"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.bold: true
                        visible: !searchInput.text && !searchInput.inputMethodComposing
                    }

                    Keys.onLeftPressed: event => {
                        if (searchInput.text.length === 0) {
                            root.switchModeByDelta(-1);
                            event.accepted = true;
                        }
                    }

                    Keys.onRightPressed: event => {
                        if (searchInput.text.length === 0) {
                            root.switchModeByDelta(1);
                            event.accepted = true;
                        }
                    }

                    Keys.onDownPressed: event => {
                        let count = root.isWallpaperMode ? root.filteredWallpapers.length : root.filteredApps.length;
                        if (root.selectedIndex + 1 < count) {
                            root.selectedIndex++;
                            if (root.isWallpaperMode) {
                                wpGridView.positionViewAtIndex(root.selectedIndex, GridView.Contain);
                            } else {
                                listView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                            }
                        }
                        event.accepted = true;
                    }

                    Keys.onUpPressed: event => {
                        if (root.selectedIndex - 1 >= 0) {
                            root.selectedIndex--;
                            if (root.isWallpaperMode) {
                                wpGridView.positionViewAtIndex(root.selectedIndex, GridView.Contain);
                            } else {
                                listView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                            }
                        }
                        event.accepted = true;
                    }

                    Keys.onReturnPressed: event => {
                        if (root.isCalcMode) {
                            if (root.calcResult.length > 0) {
                                root.copyCalcResult(root.calcResult, (searchInput.text || "").trim());
                            } else {
                                root.evaluateCalc();
                            }
                        } else if (root.isWallpaperMode) {
                            if (root.filteredWallpapers.length > 0 && root.selectedIndex >= 0 && root.selectedIndex < root.filteredWallpapers.length) {
                                root.applyWallpaper(root.filteredWallpapers[root.selectedIndex]);
                            }
                        } else {
                            if (root.filteredApps.length > 0 && root.selectedIndex >= 0 && root.selectedIndex < root.filteredApps.length) {
                                root.launchApp(root.filteredApps[root.selectedIndex]);
                            }
                        }
                        event.accepted = true;
                    }

                    Keys.onEnterPressed: event => {
                        if (root.isCalcMode) {
                            if (root.calcResult.length > 0) {
                                root.copyCalcResult(root.calcResult, (searchInput.text || "").trim());
                            } else {
                                root.evaluateCalc();
                            }
                        } else if (root.isWallpaperMode) {
                            if (root.filteredWallpapers.length > 0 && root.selectedIndex >= 0 && root.selectedIndex < root.filteredWallpapers.length) {
                                root.applyWallpaper(root.filteredWallpapers[root.selectedIndex]);
                            }
                        } else {
                            if (root.filteredApps.length > 0 && root.selectedIndex >= 0 && root.selectedIndex < root.filteredApps.length) {
                                root.launchApp(root.filteredApps[root.selectedIndex]);
                            }
                        }
                        event.accepted = true;
                    }

                    Keys.onEscapePressed: event => {
                        if (searchInput.text.length > 0) {
                            searchInput.text = "";
                        } else {
                            LauncherService.close();
                        }
                        event.accepted = true;
                    }

                    Keys.onPressed: event => {
                        let count = root.isWallpaperMode ? root.filteredWallpapers.length : root.filteredApps.length;
                        let step = root.isWallpaperMode ? 4 : 6;
                        if (event.key === Qt.Key_PageDown) {
                            let next = Math.min(count - 1, root.selectedIndex + step);
                            if (next >= 0) {
                                root.selectedIndex = next;
                                if (root.isWallpaperMode) {
                                    wpGridView.positionViewAtIndex(root.selectedIndex, GridView.Contain);
                                } else {
                                    listView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                                }
                            }
                            event.accepted = true;
                        } else if (event.key === Qt.Key_PageUp) {
                            let prev = Math.max(0, root.selectedIndex - step);
                            root.selectedIndex = prev;
                            if (root.isWallpaperMode) {
                                wpGridView.positionViewAtIndex(root.selectedIndex, GridView.Contain);
                            } else {
                                listView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        }
                    }
                }
            }

            // Mode Tabs sitting directly above the horizontal divider
            Row {
                Layout.fillHeight: true
                spacing: 12

                Repeater {
                    model: root.modes

                    Item {
                        id: modeTab
                        readonly property bool isCurrent: root.activeMode === modelData.id
                        width: modeLabel.implicitWidth
                        height: parent.height

                        Text {
                            id: modeLabel
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: modeTab.isCurrent ? "#ffffff" : (modeMouse.containsMouse ? "#999999" : "#555555")

                            Behavior on color {
                                ColorAnimation { duration: 120 }
                            }
                        }

                        // Active mode underline resting directly on the horizontal divider
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 2
                            radius: 1
                            color: "#ffffff"
                            opacity: modeTab.isCurrent ? 1.0 : 0.0

                            Behavior on opacity {
                                NumberAnimation { duration: 140 }
                            }
                        }

                        MouseArea {
                            id: modeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: LauncherService.setMode(modelData.id)
                        }
                    }
                }
            }
        }

        // Divider line separating search & modes from content
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.bottomMargin: 4
            color: Theme.cardBorder
        }

        // =====================================================================
        // 2. CONTENT AREA (APPS TIMELINE LIST / WALLPAPERS GRID)
        // =====================================================================
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // --- APPS MODE ---
            Item {
                anchors.fill: parent
                visible: !root.isWallpaperMode && !root.isCalcMode

                // Empty state message
                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    visible: root.filteredApps.length === 0

                    IconImage {
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitSize: 32
                        source: Quickshell.shellDir + "/assets/icons/Apps.svg"
                        opacity: 0.35
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: searchInput.text.length > 0 ? "No applications found" : "Loading applications..."
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                        color: "#666666"
                    }
                }

                // Full-height vertical timeline baseline along the left edge
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: "#2a2a2a"
                    visible: root.filteredApps.length > 0
                }

                ListView {
                    id: listView
                    anchors.fill: parent
                    clip: true
                    visible: root.filteredApps.length > 0
                    orientation: ListView.Vertical
                    spacing: 0
                    boundsBehavior: Flickable.StopAtBounds

                    model: root.filteredApps

                    WheelHandler {
                        orientation: Qt.Vertical
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            let scrollDelta = 0;
                            if (event.pixelDelta.y !== 0) {
                                scrollDelta = event.pixelDelta.y * 4.5;
                            } else if (event.angleDelta.y !== 0) {
                                scrollDelta = (event.angleDelta.y / 120.0) * 120;
                            }
                            let maxScroll = Math.max(0, listView.contentHeight - listView.height);
                            listView.contentY = Math.max(0, Math.min(maxScroll, listView.contentY - scrollDelta));
                        }
                    }

                    delegate: Item {
                        id: appDelegate
                        width: listView.width
                        height: 36

                        readonly property var app: modelData
                        readonly property bool isSelected: index === root.selectedIndex
                        readonly property bool isActive: isSelected || rowMouse.containsMouse

                        // Timeline minor ticks along the left baseline (evenly spaced at 0, 9, 27; major tick at 18)
                        Rectangle {
                            anchors.left: parent.left
                            y: 0
                            width: 5
                            height: 1
                            color: "#333333"
                        }

                        Rectangle {
                            anchors.left: parent.left
                            y: Math.round(parent.height * 0.25)
                            width: 5
                            height: 1
                            color: "#333333"
                        }

                        Rectangle {
                            anchors.left: parent.left
                            y: Math.round(parent.height * 0.75)
                            width: 5
                            height: 1
                            color: "#333333"
                        }

                        // Major tick mark centered vertically on this element
                        Rectangle {
                            id: majorTick
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: appDelegate.isSelected ? 13 : 10
                            height: appDelegate.isSelected ? 2 : 1.5
                            radius: 0.75
                            color: appDelegate.isSelected ? "#ffffff" : (rowMouse.containsMouse ? "#999999" : "#555555")

                            Behavior on width {
                                NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                            }
                            Behavior on color {
                                ColorAnimation { duration: 120 }
                            }
                        }

                        // Row content: [small icon] [app name]
                        RowLayout {
                            anchors.left: parent.left
                            anchors.leftMargin: 22
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10

                            Item {
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                Layout.alignment: Qt.AlignVCenter
                                opacity: appDelegate.isActive ? 1.0 : 0.75
                                scale: appDelegate.isSelected ? 1.08 : 1.0

                                Behavior on opacity {
                                    NumberAnimation { duration: 120 }
                                }
                                Behavior on scale {
                                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                                }

                                Image {
                                    id: appIcon
                                    anchors.fill: parent
                                    source: Quickshell.iconPath(app.icon || "", "application-x-executable")
                                    sourceSize.width: 40
                                    sourceSize.height: 40
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    mipmap: true
                                    asynchronous: true
                                }

                                IconImage {
                                    anchors.fill: parent
                                    visible: appIcon.status === Image.Error || !app.icon
                                    source: Quickshell.shellDir + "/assets/icons/Apps.svg"
                                    implicitSize: 18
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: app.name || "App"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.bold: true
                                color: Theme.normalText
                                opacity: appDelegate.isSelected ? 1.0 : (rowMouse.containsMouse ? 0.9 : 0.62)
                                elide: Text.ElideRight
                                maximumLineCount: 1

                                Behavior on opacity {
                                    NumberAnimation { duration: 120 }
                                }
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.launchApp(app);
                            }
                            onEntered: {
                                root.selectedIndex = index;
                            }
                        }
                    }
                }
            }

            // --- WALLPAPERS MODE ---
            Item {
                anchors.fill: parent
                visible: root.isWallpaperMode

                // Empty state message
                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    visible: root.filteredWallpapers.length === 0

                    IconImage {
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitSize: 32
                        source: Quickshell.shellDir + "/assets/icons/Wallpaper.svg"
                        opacity: 0.35
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: searchInput.text.length > 0 ? "No wallpapers found" : "Loading wallpapers..."
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                        color: "#666666"
                    }
                }

                GridView {
                    id: wpGridView
                    anchors.fill: parent
                    anchors.topMargin: 4
                    clip: true
                    visible: root.filteredWallpapers.length > 0

                    cellWidth: Math.floor(width / 2)
                    cellHeight: 118
                    boundsBehavior: Flickable.StopAtBounds

                    model: root.filteredWallpapers

                    WheelHandler {
                        orientation: Qt.Vertical
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            let scrollDelta = 0;
                            if (event.pixelDelta.y !== 0) {
                                scrollDelta = event.pixelDelta.y * 4.5;
                            } else if (event.angleDelta.y !== 0) {
                                scrollDelta = (event.angleDelta.y / 120.0) * 120;
                            }
                            let maxScroll = Math.max(0, wpGridView.contentHeight - wpGridView.height);
                            wpGridView.contentY = Math.max(0, Math.min(maxScroll, wpGridView.contentY - scrollDelta));
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 1
                        width: 3
                        radius: 1.5
                        color: "#44ffffff"
                        visible: wpGridView.contentHeight > wpGridView.height
                        height: Math.max(24, (wpGridView.height / Math.max(1, wpGridView.contentHeight)) * wpGridView.height)
                        y: (wpGridView.contentY / Math.max(1, wpGridView.contentHeight - wpGridView.height)) * (wpGridView.height - height)
                    }

                    delegate: Item {
                        id: wpDelegate
                        width: wpGridView.cellWidth
                        height: wpGridView.cellHeight

                        readonly property var wp: modelData
                        readonly property bool isActive: wp && wp.path === WallpaperService.currentWallpaper
                        readonly property bool isSelected: index === root.selectedIndex

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: 12
                            color: Theme.cardBg
                            border.color: wpDelegate.isActive ? Theme.accentBorder : (wpDelegate.isSelected ? Theme.primaryBorder : (wpMouse.containsMouse ? "#444444" : Theme.cardBorder))
                            border.width: (wpDelegate.isActive || wpDelegate.isSelected) ? 2 : 1

                            Behavior on border.color {
                                ColorAnimation { duration: 120 }
                            }

                            ClippingRectangle {
                                anchors.fill: parent
                                anchors.margins: 2
                                radius: 10
                                color: "#111111"

                                Image {
                                    anchors.fill: parent
                                    source: wpDelegate.wp ? wpDelegate.wp.url : ""
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: 380
                                    sourceSize.height: 230
                                    asynchronous: true
                                    cache: true
                                    smooth: true
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 24
                                    color: "#cc0a0a0a"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 6
                                        spacing: 4

                                        Text {
                                            Layout.fillWidth: true
                                            text: wpDelegate.wp ? wpDelegate.wp.name : ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: Theme.normalText
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            visible: wpDelegate.isActive
                                            Layout.preferredHeight: 14
                                            Layout.preferredWidth: wpActiveLabel.implicitWidth + 8
                                            radius: 7
                                            color: Theme.accentBg
                                            border.color: Theme.accentBorder
                                            border.width: 1

                                            Text {
                                                id: wpActiveLabel
                                                anchors.centerIn: parent
                                                text: "ACTIVE"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 7
                                                font.bold: true
                                                color: "#ffffff"
                                            }
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: wpMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selectedIndex = index;
                                    root.applyWallpaper(wpDelegate.wp);
                                }
                                onEntered: {
                                    root.selectedIndex = index;
                                }
                            }
                        }
                    }
                }
            }

            // --- CALC MODE (Qalculate) ---
            Item {
                anchors.fill: parent
                visible: root.isCalcMode

                // Empty state
                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    visible: root.calcResult.length === 0 && root.calcHistory.length === 0

                    IconImage {
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitSize: 30
                        source: Quickshell.shellDir + "/assets/icons/Calculator.svg"
                        opacity: 0.35
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Type an expression (e.g. 24 * 60, 50 usd to eur)"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: "#555555"
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.topMargin: 8
                    spacing: 10
                    visible: root.calcResult.length > 0 || root.calcHistory.length > 0

                    // Live Result Display
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 68
                        visible: root.calcResult.length > 0

                        MouseArea {
                            id: calcResMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.copyCalcResult(root.calcResult, (searchInput.text || "").trim())
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    Layout.fillWidth: true
                                    text: root.calcFullOutput || searchInput.text
                                    font.family: Theme.fontFamily
                                    font.features: { "tnum": 1 }
                                    font.pixelSize: 11
                                    color: "#777777"
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: root.calcCopied ? "Copied" : "Enter to copy"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: root.calcCopied ? "#34d399" : (calcResMouse.containsMouse ? "#aaaaaa" : "#555555")

                                    Behavior on color { ColorAnimation { duration: 120 } }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.calcResult
                                font.family: Theme.fontFamily
                                font.features: { "tnum": 1 }
                                font.pixelSize: 26
                                font.bold: true
                                color: "#ffffff"
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Divider above history
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Theme.cardBorder
                        visible: root.calcResult.length > 0 && root.calcHistory.length > 0
                    }

                    // Recent calculations with timeline ticks
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: root.calcHistory.length > 0

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 1
                            color: "#2a2a2a"
                        }

                        ListView {
                            id: calcHistoryList
                            anchors.fill: parent
                            clip: true
                            spacing: 0
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.calcHistory

                            delegate: Item {
                                width: calcHistoryList.width
                                height: 36

                                Rectangle { anchors.left: parent.left; y: 0; width: 5; height: 1; color: "#333333" }
                                Rectangle { anchors.left: parent.left; y: 9; width: 5; height: 1; color: "#333333" }
                                Rectangle { anchors.left: parent.left; y: 27; width: 5; height: 1; color: "#333333" }
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: histMouse.containsMouse ? 12 : 10
                                    height: 1.5
                                    radius: 0.75
                                    color: histMouse.containsMouse ? "#ffffff" : "#555555"
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                }

                                RowLayout {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 20
                                    anchors.right: parent.right
                                    anchors.rightMargin: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.expr
                                        font.family: Theme.fontFamily
                                        font.features: { "tnum": 1 }
                                        font.pixelSize: 11
                                        color: histMouse.containsMouse ? "#cccccc" : "#777777"
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: modelData.result
                                        font.family: Theme.fontFamily
                                        font.features: { "tnum": 1 }
                                        font.pixelSize: 12
                                        font.bold: true
                                        color: histMouse.containsMouse ? "#34d399" : "#ffffff"
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                    }
                                }

                                MouseArea {
                                    id: histMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.copyCalcResult(modelData.result)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
