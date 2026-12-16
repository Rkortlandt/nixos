// modules/DynamicIsland.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import Quickshell.Bluetooth
import "../core"
import "island"
import "island/osd"
import "island/menu"

PanelWindow {
    id: root

    readonly property bool isAnyModalOpen: ConnectivityService.isOpen || MenuService.isOpen || LauncherService.isOpen || NotificationService.isOpen

    // Force Overlay layer so it renders above fullscreen windows
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (LauncherService.isOpen || (root.activeOsdMode === 7 && PamService.state === "password")) ? WlrKeyboardFocus.Exclusive : (root.isAnyModalOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)

    anchors {
        top: true
    }
    margins {
        top: 4
    }
    exclusionMode: ExclusionMode.Ignore

    implicitWidth: 660
    implicitHeight: 520

    property bool isScreenFocused: true
    visible: root.isScreenFocused

    // Hyprland fullscreen tracking: check workspace and active toplevel window
    readonly property bool isWorkspaceFullscreen: (Hyprland.focusedWorkspace?.hasFullscreen ?? false) || (Hyprland.activeToplevel?.wayland?.fullscreen ?? false)
    readonly property bool hideInFullscreen: root.isWorkspaceFullscreen && !root.isAnyModalOpen && !root.isOsdActive

    // Listen to Hyprland raw IPC events to guarantee instantaneous refresh on fullscreen transitions
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!event)
                return;
            if (event.name === "fullscreen" || event.name === "changefloatingmode" || event.name === "workspace") {
                Hyprland.refreshWorkspaces();
                Hyprland.refreshToplevels();
            }
        }
    }

    color: "transparent"

    // Wayland input mask: only the visible island pill (and left switcher when a modal is open) capture pointer input
    mask: Region {
        Region {
            item: root.hideInFullscreen ? null : islandPill
        }
        Region {
            item: (root.hideInFullscreen || !root.isAnyModalOpen) ? null : switcherPill
        }
    }

    // Separate full-screen click-to-dismiss backdrop window (unmapped / 0 GPU when no modal is open)
    PanelWindow {
        id: modalBackdropWindow
        screen: root.screen
        visible: root.isScreenFocused && root.isAnyModalOpen
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        margins {
            top: Theme.defaultHeight + 8
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        MouseArea {
            anchors.fill: parent
            onClicked: {
                ConnectivityService.close();
                MenuService.close();
                LauncherService.close();
                NotificationService.close();
            }
        }
    }

    // =========================================================================
    // OSD STATE MANAGEMENT & EVENT DISPATCHER
    // =========================================================================
    // 0: Idle (DateView / MediaView)
    // 1: Volume
    // 2: Screen Brightness
    // 3: Keyboard Backlight
    // 4: Wi-Fi
    // 5: Bluetooth
    // 6: Notification
    // 7: PAM / Polkit Face ID Auth
    property int activeOsdMode: 0
    readonly property bool isOsdActive: activeOsdMode !== 0

    // -------------------------------------------------------------------------
    // MPRIS Active Media Player Tracking (via MediaService)
    // -------------------------------------------------------------------------
    readonly property var activePlayer: MediaService.activePlayer
    readonly property bool hasActiveTrack: MediaService.hasActiveTrack

    property bool isMediaExpanded: false
    property bool isIslandHovered: false

    Connections {
        target: MediaService
        function onPlayerAppOpened() {
            root.isMediaExpanded = false;
        }
    }

    function triggerOsd(mode, duration = 1800) {
        // Do not let lower-priority OSDs interrupt an active PAM/Polkit auth prompt
        if (activeOsdMode === 7 && PamService.isActive && mode !== 7) {
            return;
        }
        isMediaExpanded = false;
        activeOsdMode = mode;
        if (mode === 7) {
            osdDismissTimer.stop();
        } else {
            osdDismissTimer.interval = duration;
            osdDismissTimer.restart();
        }
    }

    Timer {
        id: osdDismissTimer
        interval: 1800
        onTriggered: root.activeOsdMode = 0
    }

    // -------------------------------------------------------------------------
    // 1. Audio Sink (Volume) Tracking
    // -------------------------------------------------------------------------
    readonly property var audioSink: Pipewire.defaultAudioSink
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }
    Connections {
        target: Pipewire.defaultAudioSink?.audio ?? null
        ignoreUnknownSignals: true
        function onVolumeChanged() {
            root.triggerOsd(1);
        }
        function onMutedChanged() {
            root.triggerOsd(1);
        }
    }

    // -------------------------------------------------------------------------
    // 2. Main Screen & Keyboard Backlight Tracking (via fast BacklightService)
    // -------------------------------------------------------------------------
    Connections {
        target: BacklightService
        function onScreenAdjusted() {
            root.triggerOsd(2);
        }
        function onKbdAdjusted() {
            root.triggerOsd(3);
        }
    }

    // -------------------------------------------------------------------------
    // 4. Wi-Fi Tracking & Change Detection (Event-driven via ConnectivityService)
    // -------------------------------------------------------------------------
    readonly property string wifiSsid: ConnectivityService.wifiActiveSsid
    readonly property int wifiSignal: ConnectivityService.wifiActiveSignal
    property string lastWifiSsid: ""
    property bool wifiInitialized: false

    Connections {
        target: ConnectivityService
        function onWifiActiveSsidChanged() {
            let ssid = ConnectivityService.wifiActiveSsid;
            if (!root.wifiInitialized) {
                root.lastWifiSsid = ssid;
                root.wifiInitialized = true;
                return;
            }
            if (root.lastWifiSsid !== ssid) {
                root.lastWifiSsid = ssid;
                if (!ConnectivityService.isOpen) {
                    root.triggerOsd(4, 2500);
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // 5. Bluetooth Connection / Disconnection Events
    // -------------------------------------------------------------------------
    property string btDeviceName: ""
    property bool btDeviceConnected: false

    Repeater {
        model: (ConnectivityService.btAdapter && ConnectivityService.btAdapter.devices) ? ConnectivityService.btAdapter.devices.values : []
        Item {
            readonly property var dev: modelData
            Connections {
                target: dev ?? null
                ignoreUnknownSignals: true
                function onConnectedChanged() {
                    if (!dev)
                        return;
                    root.btDeviceName = dev.alias || dev.deviceName || dev.name || dev.address || "Device";
                    root.btDeviceConnected = dev.connected;
                    root.triggerOsd(5, 2500);
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // 6. Notification Events (via NotificationService)
    // -------------------------------------------------------------------------
    Connections {
        target: NotificationService
        function onNotificationReceived(notif) {
            if (!NotificationService.isOpen) {
                root.triggerOsd(6, (notif && notif.urgency === 2) ? 6500 : 5000);
            }
        }
    }

    // -------------------------------------------------------------------------
    // 7. PAM / Polkit Face ID Auth Events (via PamService)
    // -------------------------------------------------------------------------
    Connections {
        target: PamService
        function onAuthStateUpdated(newState) {
            if (newState === "idle") {
                if (root.activeOsdMode === 7) {
                    root.activeOsdMode = 0;
                }
            } else {
                // Close any open modal if an interactive Polkit request arrives
                if (PamService.isInteractive && root.isAnyModalOpen) {
                    ConnectivityService.close();
                    MenuService.close();
                    LauncherService.close();
                    NotificationService.close();
                }
                root.triggerOsd(7);
            }
        }
    }

    // =========================================================================
    // LEFT SWITCHER MENU (Resizes with Dynamic Island & switches views)
    // =========================================================================
    Rectangle {
        id: switcherPill
        z: 2
        anchors.right: islandPill.left
        anchors.rightMargin: 8
        anchors.top: islandPill.top
        width: 44
        height: Math.min(islandPill.height, 268)
        radius: Math.min(20, width / 2)
        color: Theme.normalBg
        clip: true

        opacity: (root.isAnyModalOpen && !root.hideInFullscreen) ? 1.0 : 0.0
        scale: root.isAnyModalOpen ? 1.0 : 0.88
        visible: opacity > 0.01

        Behavior on opacity {
            NumberAnimation {
                duration: 220
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: 260
                easing.type: Easing.OutBack
                easing.overshoot: 1.05
            }
        }

        // Prevent clicks on empty switcher space from falling through
        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 0

            // 1. Home (Main Menu)
            IconButton {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 32
                implicitHeight: 32
                customRadius: 10
                buttonStyle: Button.Style.Normal
                backgroundColor: MenuService.isOpen ? Theme.primaryBg : "transparent"
                hoverColor: MenuService.isOpen ? Theme.primaryHoverBg : "#1a1a1a"
                bordered: false
                iconSize: 15
                source: Quickshell.shellDir + "/assets/icons/Home.svg"
                onClicked: MenuService.open()
            }

            Item { Layout.fillHeight: true }

            // 2. Connectivity (Wi-Fi / Bluetooth)
            IconButton {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 32
                implicitHeight: 32
                customRadius: 10
                buttonStyle: Button.Style.Normal
                backgroundColor: ConnectivityService.isOpen ? Theme.primaryBg : "transparent"
                hoverColor: ConnectivityService.isOpen ? Theme.primaryHoverBg : "#1a1a1a"
                bordered: false
                iconSize: 16
                source: Quickshell.shellDir + "/assets/icons/Connectivity.svg"
                onClicked: ConnectivityService.open("wifi")
            }

            Item { Layout.fillHeight: true }

            // 3. App Launcher
            IconButton {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 32
                implicitHeight: 32
                customRadius: 10
                buttonStyle: Button.Style.Normal
                backgroundColor: LauncherService.isOpen ? Theme.primaryBg : "transparent"
                hoverColor: LauncherService.isOpen ? Theme.primaryHoverBg : "#1a1a1a"
                bordered: false
                iconSize: 15
                source: Quickshell.shellDir + "/assets/icons/App-Menu.svg"
                onClicked: LauncherService.open()
            }

            Item { Layout.fillHeight: true }

            // 4. Notifications
            IconButton {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 32
                implicitHeight: 32
                customRadius: 10
                buttonStyle: Button.Style.Normal
                backgroundColor: NotificationService.isOpen ? Theme.primaryBg : "transparent"
                hoverColor: NotificationService.isOpen ? Theme.primaryHoverBg : "#1a1a1a"
                bordered: false
                iconSize: 15
                source: Quickshell.shellDir + "/assets/icons/Notification.svg"
                onClicked: NotificationService.open()
            }
        }
    }

    // =========================================================================
    // MORPHING CAPSULE (GPU rendered, sub-pixel smooth)
    // =========================================================================
    Rectangle {
        id: islandPill
        z: 2
        anchors.horizontalCenter: parent.horizontalCenter

        readonly property bool effectiveMediaExpanded: root.hasActiveTrack && !root.isOsdActive && !root.isAnyModalOpen && (root.isIslandHovered || root.isMediaExpanded)
        readonly property bool shouldShowIsland: root.isScreenFocused

        readonly property real currentContentWidth: {
            if (root.isAnyModalOpen) {
                return 420;
            }
            if (root.isOsdActive) {
                switch (root.activeOsdMode) {
                case 1:
                    return volumeItem.implicitWidth;
                case 2:
                    return brightnessItem.implicitWidth;
                case 3:
                    return kbdItem.implicitWidth;
                case 4:
                    return wifiItem.implicitWidth;
                case 5:
                    return btItem.implicitWidth;
                case 6:
                    return 420;
                case 7:
                    return authOsdItem.implicitWidth;
                }
            }
            if (root.hasActiveTrack) {
                return effectiveMediaExpanded ? 420 : mediaItem.implicitWidth;
            }
            return dateItem.implicitWidth;
        }

        readonly property real targetWidth: {
            if (root.isAnyModalOpen || effectiveMediaExpanded || root.activeOsdMode === 6 || (root.activeOsdMode === 7 && PamService.isInteractive)) {
                return 420;
            }
            return currentContentWidth + 24;
        }

        readonly property real targetHeight: {
            if (LauncherService.isOpen) {
                return 360;
            }
            if (MenuService.isOpen) {
                return 268;
            }
            if (NotificationService.isOpen || ConnectivityService.isOpen) {
                return 320;
            }
            if (root.activeOsdMode === 7) {
                if (PamService.isInteractive) {
                    return PamService.state === "password" ? 116 : 74;
                }
                return 36;
            }
            if (root.activeOsdMode === 6) {
                let notif = NotificationService.latestNotification;
                if (notif && notif.actions && notif.actions.length > 0) {
                    return 114;
                }
                if (notif && notif.body && notif.body.length > 0) {
                    return 88;
                }
                return 72;
            }
            if (root.isOsdActive) {
                return 36;
            }
            if (effectiveMediaExpanded) {
                return 124;
            }
            return Theme.defaultHeight;
        }

        readonly property real targetRadius: {
            if (root.isAnyModalOpen || effectiveMediaExpanded || root.activeOsdMode === 6 || (root.activeOsdMode === 7 && PamService.isInteractive)) {
                return 20;
            }
            return targetHeight / 2;
        }

        width: targetWidth
        height: targetHeight
        y: 0
        radius: targetRadius

        opacity: root.hideInFullscreen ? 0.0 : 1.0
        visible: opacity > 0.01

        Behavior on opacity {
            NumberAnimation {
                duration: 150
                easing.type: Easing.OutCubic
            }
        }

        color: Theme.normalBg

        Behavior on width {
            NumberAnimation {
                duration: 320
                easing.type: Easing.OutBack
                easing.overshoot: 1.08
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: 280
                easing.type: Easing.OutBack
                easing.overshoot: 1.05
            }
        }
        Behavior on radius {
            NumberAnimation {
                duration: 280
                easing.type: Easing.OutCubic
            }
        }

        HoverHandler {
            id: pillHoverHandler
            onHoveredChanged: {
                root.isIslandHovered = hovered;
                if (!hovered && !root.isAnyModalOpen) {
                    root.isMediaExpanded = false;
                }
            }
        }

        clip: true

        // -------------------------------------------------------------
        // ITEM 0A: Idle Date View (when no track is playing)
        // -------------------------------------------------------------
        DateView {
            id: dateItem
            anchors.centerIn: parent
            opacity: (!root.isAnyModalOpen && !root.isOsdActive && !root.hasActiveTrack) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: (!root.isOsdActive && !root.hasActiveTrack) ? 250 : 100
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 0B: Default Media View (when song is active)
        // -------------------------------------------------------------
        MediaView {
            id: mediaItem
            anchors.fill: parent
            player: root.activePlayer
            isExpanded: islandPill.effectiveMediaExpanded
            opacity: (!root.isAnyModalOpen && !root.isOsdActive && root.hasActiveTrack) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01
            onToggleExpand: root.isMediaExpanded = !root.isMediaExpanded

            Behavior on opacity {
                NumberAnimation {
                    duration: 250
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 1: Volume OSD View
        // -------------------------------------------------------------
        VolumeOsd {
            id: volumeItem
            anchors.centerIn: parent
            opacity: (!root.isAnyModalOpen && root.activeOsdMode === 1) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01
            onInteraction: root.triggerOsd(1)

            Behavior on opacity {
                NumberAnimation {
                    duration: root.activeOsdMode === 1 ? 250 : 100
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 2: Screen Brightness OSD View
        // -------------------------------------------------------------
        BrightnessOsd {
            id: brightnessItem
            anchors.centerIn: parent
            brightnessPercent: BacklightService.screenPercent
            opacity: (!root.isAnyModalOpen && root.activeOsdMode === 2) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01
            onInteraction: root.triggerOsd(2)

            Behavior on opacity {
                NumberAnimation {
                    duration: root.activeOsdMode === 2 ? 250 : 100
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 3: Keyboard Backlight OSD View
        // -------------------------------------------------------------
        KbdBacklightOsd {
            id: kbdItem
            anchors.centerIn: parent
            kbdBrightness: BacklightService.kbdBrightness
            kbdMaxBrightness: BacklightService.kbdMaxBrightness
            kbdIsOn: BacklightService.kbdBrightness > 0
            opacity: (!root.isAnyModalOpen && root.activeOsdMode === 3) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: root.activeOsdMode === 3 ? 250 : 100
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 4: Wi-Fi OSD View
        // -------------------------------------------------------------
        WifiOsd {
            id: wifiItem
            anchors.centerIn: parent
            ssid: root.wifiSsid
            signalStrength: root.wifiSignal
            opacity: (!root.isAnyModalOpen && root.activeOsdMode === 4) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: root.activeOsdMode === 4 ? 250 : 100
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 5: Bluetooth OSD View
        // -------------------------------------------------------------
        BluetoothOsd {
            id: btItem
            anchors.centerIn: parent
            deviceName: root.btDeviceName
            connected: root.btDeviceConnected
            opacity: (!root.isAnyModalOpen && root.activeOsdMode === 5) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: root.activeOsdMode === 5 ? 250 : 100
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 6: Notification OSD View
        // -------------------------------------------------------------
        NotificationOsd {
            id: notifOsdItem
            anchors.fill: parent
            notification: NotificationService.latestNotification
            opacity: (!root.isAnyModalOpen && root.activeOsdMode === 6) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: root.activeOsdMode === 6 ? 250 : 100
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 6B: PAM / Polkit Face ID Auth OSD View
        // -------------------------------------------------------------
        AuthOsd {
            id: authOsdItem
            anchors.fill: PamService.isInteractive ? parent : undefined
            anchors.centerIn: PamService.isInteractive ? undefined : parent
            focus: !root.isAnyModalOpen && root.activeOsdMode === 7 && PamService.state === "password"
            opacity: (!root.isAnyModalOpen && root.activeOsdMode === 7) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: root.activeOsdMode === 7 ? 250 : 100
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 7: Connectivity (Wi-Fi & Bluetooth) Management Page
        // -------------------------------------------------------------
        Loader {
            id: connectivityLoader
            anchors.fill: parent
            focus: ConnectivityService.isOpen
            active: ConnectivityService.isOpen || opacity > 0.01
            sourceComponent: Component {
                ConnectivityView {
                    id: connectivityItem
                }
            }
            opacity: (!MenuService.isOpen && !LauncherService.isOpen && !NotificationService.isOpen && ConnectivityService.isOpen) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: 250
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 8: Main Menu / Dashboard Page
        // -------------------------------------------------------------
        Loader {
            id: mainMenuLoader
            anchors.fill: parent
            focus: MenuService.isOpen
            active: MenuService.isOpen || opacity > 0.01
            sourceComponent: Component {
                MainMenuView {
                    id: mainMenuItem
                }
            }
            opacity: (!LauncherService.isOpen && !NotificationService.isOpen && MenuService.isOpen) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: 250
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 9: App Launcher Page
        // -------------------------------------------------------------
        Loader {
            id: launcherLoader
            anchors.fill: parent
            focus: LauncherService.isOpen
            active: LauncherService.isOpen || opacity > 0.01
            sourceComponent: Component {
                LauncherView {
                    id: launcherViewItem
                }
            }
            onLoaded: {
                if (LauncherService.isOpen && item) {
                    item.resetAndFocus();
                }
            }
            opacity: (!NotificationService.isOpen && LauncherService.isOpen) ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: 250
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }

        // -------------------------------------------------------------
        // ITEM 10: Notification Center Page
        // -------------------------------------------------------------
        Loader {
            id: notificationLoader
            anchors.fill: parent
            focus: NotificationService.isOpen
            active: NotificationService.isOpen || opacity > 0.01
            sourceComponent: Component {
                NotificationView {
                    id: notificationViewItem
                }
            }
            opacity: NotificationService.isOpen ? 1.0 : 0.0
            scale: opacity > 0 ? 1.0 : 0.90
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: 250
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 280
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.05
                }
            }
        }
    }
}
