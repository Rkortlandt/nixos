// greeter/greeter.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd
import "core"

ShellRoot {
    id: root

    property string username: "ss-pro"
    // "confirm" | "scanning" | "password" | "success" | "failed"
    property string authState: "password"
    property string statusMessage: "Enter password to sign in"
    property bool echoResponse: false
    property string currentTimeStr: Qt.formatTime(new Date(), "HH:mm")
    property string currentDateStr: Qt.formatDate(new Date(), "dddd, MMMM d")
    property string syncedWallpaperUrl: ""

    readonly property string fallbackWallpaperUrl: "file://" + Quickshell.shellDir + "/assets/Wallpaper.jpg"
    readonly property string activeWallpaperUrl: syncedWallpaperUrl.length > 0 ? syncedWallpaperUrl : fallbackWallpaperUrl

    // Check if WallpaperService synced a wallpaper to /var/cache/quickbar-greeter/wallpaper
    Process {
        id: wpCheckProc
        running: true
        command: ["sh", "-c", "if [ -r /var/cache/quickbar-greeter/wallpaper ]; then echo /var/cache/quickbar-greeter/wallpaper; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                let p = this.text.trim();
                if (p.length > 0) {
                    root.syncedWallpaperUrl = "file://" + p;
                }
            }
        }
    }

    Process {
        id: rebootProc
        command: ["systemctl", "reboot"]
    }

    Process {
        id: poweroffProc
        command: ["systemctl", "poweroff"]
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            let now = new Date();
            root.currentTimeStr = Qt.formatTime(now, "HH:mm");
            root.currentDateStr = Qt.formatDate(now, "dddd, MMMM d");
        }
    }

    Timer {
        id: launchTimer
        interval: 520
        repeat: false
        onTriggered: {
            Greetd.launch(["start-hyprland"], [], true);
        }
    }

    Timer {
        id: restartSessionTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (Greetd.available && root.authState === "failed") {
                root.startGreetdSession();
            }
        }
    }

    function startGreetdSession() {
        if (!Greetd.available)
            return;
        root.authState = "password";
        root.statusMessage = "Enter password to sign in";
        if (Greetd.state !== GreetdState.Inactive) {
            Greetd.cancelSession();
        }
        Greetd.createSession(root.username);
    }

    function submitCredentials(pwd) {
        if (!Greetd.available || !pwd || root.authState === "success")
            return;
        root.statusMessage = "Verifying...";
        root.authState = "scanning";
        Greetd.respond(pwd);
    }

    Connections {
        target: Greetd

        function onAuthMessage(message, error, responseRequired, echo) {
            root.echoResponse = echo;
            if (error) {
                root.authState = "failed";
                root.statusMessage = message || "Authentication error";
            } else if (responseRequired) {
                root.authState = "password";
                root.statusMessage = message || "Enter password to sign in";
            } else if (message) {
                root.statusMessage = message;
            }
        }

        function onAuthFailure(message) {
            root.authState = "failed";
            root.statusMessage = message || "Incorrect password";
            restartSessionTimer.restart();
        }

        function onReadyToLaunch() {
            root.authState = "success";
            root.statusMessage = "Welcome back, " + root.username;
            launchTimer.restart();
        }

        function onError(err) {
            root.authState = "failed";
            root.statusMessage = err || "Greeter error";
            restartSessionTimer.restart();
        }
    }

    Component.onCompleted: {
        if (Greetd.available) {
            Greetd.createSession(root.username);
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: win
                required property var modelData
                screen: modelData

                readonly property bool isPrimary: {
                    let screens = Quickshell.screens;
                    if (!screens || screens.length === 0)
                        return true;
                    for (let i = 0; i < screens.length; i++) {
                        if (screens[i].name === "eDP-1") {
                            return win.screen === screens[i];
                        }
                    }
                    return win.screen === screens[0];
                }

                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: isPrimary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
                exclusionMode: ExclusionMode.Ignore
                color: "#09090b"

                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                // Background wallpaper (synced from WallpaperService or bundled fallback)
                Image {
                    anchors.fill: parent
                    source: root.activeWallpaperUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    mipmap: true
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#55000000" }
                        GradientStop { position: 0.45; color: "#44000000" }
                        GradientStop { position: 1.0; color: "#b8000000" }
                    }
                }

                // Hero Clock & Date
                ColumnLayout {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: parent.height * 0.14
                    spacing: 6

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.currentTimeStr
                        font.family: Theme.fontFamily
                        font.pixelSize: 92
                        font.bold: true
                        color: "#ffffff"
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.currentDateStr
                        font.family: Theme.fontFamily
                        font.pixelSize: 20
                        font.weight: Font.Medium
                        color: "#d4d4d8"
                    }
                }

                // Center Login Card (Primary Monitor)
                Rectangle {
                    visible: win.isPrimary
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 84
                    width: 380
                    height: loginLayout.implicitHeight + 36
                    radius: 24
                    color: "#d4000000"
                    border.width: 1
                    border.color: {
                        if (root.authState === "success")
                            return Theme.accentBg;
                        if (root.authState === "failed")
                            return "#ef4444";
                        if (root.authState === "scanning")
                            return "#38bdf8";
                        return Theme.cardBorder;
                    }

                    ColumnLayout {
                        id: loginLayout
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 22
                        anchors.rightMargin: 22
                        spacing: 14

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 64
                            height: 64
                            radius: 20
                            color: root.authState === "success" ? "#0d281f" : Theme.cardBg
                            border.width: 1
                            border.color: root.authState === "success" ? Theme.accentBorder : Theme.cardBorder

                            FaceIdIndicator {
                                anchors.centerIn: parent
                                size: 40
                                state: root.authState
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.username
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                                font.bold: true
                                color: Theme.normalText
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: root.statusMessage
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                color: {
                                    if (root.authState === "success")
                                        return Theme.accentBorder;
                                    if (root.authState === "failed")
                                        return "#ef4444";
                                    if (root.authState === "scanning")
                                        return "#38bdf8";
                                    return "#a1a1aa";
                                }
                                elide: Text.ElideRight
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 40
                                radius: 12
                                color: Theme.itemBg
                                border.width: 1
                                border.color: greeterPwd.activeFocus ? Theme.accentBg : Theme.itemBorder

                                TextInput {
                                    id: greeterPwd
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.normalText
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    echoMode: root.echoResponse ? TextInput.Normal : TextInput.Password
                                    clip: true
                                    focus: win.isPrimary
                                    enabled: root.authState !== "success"

                                    Component.onCompleted: {
                                        if (win.isPrimary) {
                                            forceActiveFocus();
                                        }
                                    }

                                    onAccepted: {
                                        if (text.length > 0) {
                                            let p = text;
                                            text = "";
                                            root.submitCredentials(p);
                                        }
                                    }

                                    Text {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        text: "Password"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: "#666666"
                                        visible: greeterPwd.text.length === 0
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 40
                                Layout.preferredHeight: 40
                                radius: 12
                                color: submitArea.containsMouse ? Theme.accentHoverBg : Theme.accentBg
                                border.width: 1
                                border.color: Theme.accentBorder

                                Image {
                                    anchors.centerIn: parent
                                    width: 16
                                    height: 16
                                    source: "file://" + Quickshell.shellDir + "/assets/icons/Locked.svg"
                                    sourceSize.width: 32
                                    sourceSize.height: 32
                                    smooth: true
                                }

                                MouseArea {
                                    id: submitArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (greeterPwd.text.length > 0) {
                                            let p = greeterPwd.text;
                                            greeterPwd.text = "";
                                            root.submitCredentials(p);
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Session: Hyprland (start-hyprland)"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            color: "#71717a"
                        }
                    }
                }

                // Bottom-Right Power Controls
                RowLayout {
                    visible: win.isPrimary
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: 24
                    anchors.bottomMargin: 24
                    spacing: 10

                    Rectangle {
                        width: 40
                        height: 40
                        radius: 12
                        color: rebootArea.containsMouse ? Theme.cardHoverBg : "#cc000000"
                        border.width: 1
                        border.color: Theme.cardBorder

                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: "file://" + Quickshell.shellDir + "/assets/icons/Reboot.svg"
                            sourceSize.width: 32
                            sourceSize.height: 32
                            smooth: true
                        }

                        MouseArea {
                            id: rebootArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: rebootProc.running = true
                        }
                    }

                    Rectangle {
                        width: 40
                        height: 40
                        radius: 12
                        color: powerArea.containsMouse ? "#3a1515" : "#cc000000"
                        border.width: 1
                        border.color: powerArea.containsMouse ? "#ef4444" : Theme.cardBorder

                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: "file://" + Quickshell.shellDir + "/assets/icons/Shutdown.svg"
                            sourceSize.width: 32
                            sourceSize.height: 32
                            smooth: true
                        }

                        MouseArea {
                            id: powerArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: poweroffProc.running = true
                        }
                    }
                }
            }
        }
    }
}
