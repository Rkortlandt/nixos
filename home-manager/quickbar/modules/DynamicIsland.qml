// modules/DynamicIsland.qml
import QtQuick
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

    readonly property bool isAnyModalOpen: ConnectivityService.isOpen || MenuService.isOpen || LauncherService.isOpen || NotificationService.isOpen || WallpaperService.isOpen

    // Force Overlay layer so it renders above fullscreen windows
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (LauncherService.isOpen || WallpaperService.isOpen) ? WlrKeyboardFocus.Exclusive : (root.isAnyModalOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    margins {
        top: 4
    }
    exclusionMode: ExclusionMode.Ignore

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

    // Wayland input mask:
    // When closed in fullscreen, exclude islandPill so top-center clicks pass through.
    // When closed normally, ONLY the visible island pill captures mouse clicks.
    // When open, the island pill AND the backdrop below the top bar capture clicks (leaving the bar row clickable).
    mask: Region {
        Region {
            item: root.isAnyModalOpen ? backdropArea : (root.hideInFullscreen ? null : islandPill)
        }
        Region {
            item: root.hideInFullscreen ? null : islandPill
        }
    }

    // Dismissal backdrop covering everything below the top bar height
    MouseArea {
        id: backdropArea
        z: 1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.top: parent.top
        anchors.topMargin: Theme.defaultHeight + 4
        enabled: root.isAnyModalOpen
        focus: root.isAnyModalOpen
        Keys.onEscapePressed: event => {
            ConnectivityService.close();
            MenuService.close();
            LauncherService.close();
            NotificationService.close();
            WallpaperService.close();
            event.accepted = true;
        }
        onClicked: {
            ConnectivityService.close();
            MenuService.close();
            LauncherService.close();
            NotificationService.close();
            WallpaperService.close();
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
        isMediaExpanded = false;
        activeOsdMode = mode;
        osdDismissTimer.interval = duration;
        osdDismissTimer.restart();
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
            if (WallpaperService.isOpen) {
                return 500;
            }
            if (NotificationService.isOpen) {
                return 500;
            }
            if (LauncherService.isOpen) {
                return 500;
            }
            if (MenuService.isOpen) {
                return 500;
            }
            if (ConnectivityService.isOpen) {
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
                }
            }
            if (root.hasActiveTrack) {
                return effectiveMediaExpanded ? 420 : mediaItem.implicitWidth;
            }
            return dateItem.implicitWidth;
        }

        readonly property real targetWidth: {
            if (NotificationService.isOpen || LauncherService.isOpen || MenuService.isOpen || WallpaperService.isOpen) {
                return 500;
            }
            if (ConnectivityService.isOpen || effectiveMediaExpanded || root.activeOsdMode === 6) {
                return 420;
            }
            return currentContentWidth + 24;
        }

        readonly property real targetHeight: {
            if (NotificationService.isOpen || LauncherService.isOpen || WallpaperService.isOpen) {
                return 480;
            }
            if (MenuService.isOpen) {
                return 320; // was 520 with weather section
            }
            if (ConnectivityService.isOpen) {
                return 320;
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
            if (NotificationService.isOpen || LauncherService.isOpen || MenuService.isOpen || WallpaperService.isOpen) {
                return 24;
            }
            if (ConnectivityService.isOpen || effectiveMediaExpanded || root.activeOsdMode === 6) {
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
            opacity: (!MenuService.isOpen && !LauncherService.isOpen && !NotificationService.isOpen && !WallpaperService.isOpen && ConnectivityService.isOpen) ? 1.0 : 0.0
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
            opacity: (!LauncherService.isOpen && !NotificationService.isOpen && !WallpaperService.isOpen && MenuService.isOpen) ? 1.0 : 0.0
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
            opacity: (!NotificationService.isOpen && !WallpaperService.isOpen && LauncherService.isOpen) ? 1.0 : 0.0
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
            opacity: (!WallpaperService.isOpen && NotificationService.isOpen) ? 1.0 : 0.0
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
        // ITEM 11: Wallpaper Switcher Page
        // -------------------------------------------------------------
        Loader {
            id: wallpaperLoader
            anchors.fill: parent
            focus: WallpaperService.isOpen
            active: WallpaperService.isOpen || opacity > 0.01
            sourceComponent: Component {
                WallpaperView {
                    id: wallpaperViewItem
                }
            }
            onLoaded: {
                if (WallpaperService.isOpen && item) {
                    item.resetAndFocus();
                }
            }
            opacity: WallpaperService.isOpen ? 1.0 : 0.0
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
