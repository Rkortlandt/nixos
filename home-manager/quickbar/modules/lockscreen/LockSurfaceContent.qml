// modules/lockscreen/LockSurfaceContent.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"

FocusScope {
    id: root
    anchors.fill: parent
    focus: isPrimary

    property bool isPrimary: true
    property bool showWallpaperStrip: false
    property string currentTimeStr: Qt.formatTime(new Date(), "HH:mm")
    property string currentDateStr: Qt.formatDate(new Date(), "dddd, MMMM d")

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

    onVisibleChanged: {
        if (visible && isPrimary) {
            pwdInput.text = "";
            focusTimer.restart();
        }
    }

    Timer {
        id: focusTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (root.isPrimary) {
                pwdInput.forceActiveFocus();
            }
        }
    }

    Connections {
        target: LockService
        function onStateChanged() {
            if (LockService.state === "failed" || LockService.state === "success") {
                pwdInput.text = "";
            }
            if (root.isPrimary && LockService.locked && LockService.state !== "success") {
                focusTimer.restart();
            }
        }
    }

    // =========================================================================
    // LAYER 1: BACKGROUND MANAGER (Live WallpaperService binding + scrim)
    // =========================================================================
    Rectangle {
        anchors.fill: parent
        color: "#09090b"
    }

    Image {
        id: bgImage
        anchors.fill: parent
        source: WallpaperService.currentWallpaperUrl
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        mipmap: true
        opacity: status === Image.Ready ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: 320
                easing.type: Easing.OutCubic
            }
        }
    }

    // Smooth dark gradient scrim for crisp clock & card readability
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#55000000" }
            GradientStop { position: 0.45; color: "#44000000" }
            GradientStop { position: 1.0; color: "#b8000000" }
        }
    }

    // Clicking background returns focus to password input & closes wallpaper strip
    MouseArea {
        anchors.fill: parent
        onClicked: {
            root.showWallpaperStrip = false;
            if (root.isPrimary) {
                pwdInput.forceActiveFocus();
            }
        }
    }

    // =========================================================================
    // LAYER 2: TOP STATUS STRIP (Media pill if playing)
    // =========================================================================
    Rectangle {
        visible: root.isPrimary && MediaService.hasActiveTrack
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: 28
        height: 36
        width: Math.min(360, mediaRow.implicitWidth + 28)
        radius: 18
        color: "#cc000000"
        border.width: 1
        border.color: Theme.cardBorder

        RowLayout {
            id: mediaRow
            anchors.centerIn: parent
            spacing: 8

            IconImage {
                source: Quickshell.shellDir + "/assets/icons/Music.svg"
                implicitSize: 15
            }

            Text {
                text: {
                    let p = MediaService.activePlayer;
                    if (!p) return "";
                    let t = p.trackTitle || "";
                    let a = p.trackArtist || "";
                    return a ? (t + " — " + a) : t;
                }
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.bold: true
                color: Theme.normalText
                elide: Text.ElideRight
                Layout.maximumWidth: 290
            }
        }
    }

    // =========================================================================
    // LAYER 3: HERO CLOCK & DATE (All Monitors)
    // =========================================================================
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

    // =========================================================================
    // LAYER 4: BIOMETRIC & PASSWORD AUTH CARD (Primary Monitor)
    // =========================================================================
    Rectangle {
        id: authCard
        visible: root.isPrimary
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.showWallpaperStrip ? 144 : 76
        width: 380
        height: cardLayout.implicitHeight + 36
        radius: 24
        color: "#d4000000"
        border.width: 1
        border.color: {
            if (LockService.state === "success")
                return Theme.accentBg;
            if (LockService.state === "failed")
                return "#ef4444";
            if (LockService.state === "scanning")
                return "#38bdf8";
            return Theme.cardBorder;
        }

        Behavior on anchors.bottomMargin {
            NumberAnimation {
                duration: 240
                easing.type: Easing.OutCubic
            }
        }

        Behavior on border.color {
            ColorAnimation { duration: 180 }
        }

        ColumnLayout {
            id: cardLayout
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 22
            anchors.rightMargin: 22
            spacing: 14

            // Clickable Face ID / Lock Button
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 64
                height: 64
                radius: 20
                color: {
                    if (LockService.state === "success")
                        return "#0d281f";
                    if (LockService.state === "scanning")
                        return "#0c2233";
                    if (lockBtnArea.containsMouse)
                        return Theme.cardHoverBg;
                    return Theme.cardBg;
                }
                border.width: 1
                border.color: {
                    if (LockService.state === "success")
                        return Theme.accentBorder;
                    if (LockService.state === "failed")
                        return "#ef4444";
                    if (LockService.state === "scanning")
                        return "#38bdf8";
                    return Theme.accentBg;
                }

                FaceIdIndicator {
                    anchors.centerIn: parent
                    size: 40
                    state: LockService.state
                }

                MouseArea {
                    id: lockBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (pwdInput.text.length > 0) {
                            LockService.submitPassword(pwdInput.text);
                        } else {
                            LockService.startFaceScan();
                        }
                    }
                }
            }

            // Username & Live Status
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: LockService.username
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.bold: true
                    color: Theme.normalText
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: LockService.statusMessage
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    color: {
                        if (LockService.state === "success")
                            return Theme.accentBorder;
                        if (LockService.state === "failed")
                            return "#ef4444";
                        if (LockService.state === "scanning")
                            return "#38bdf8";
                        return "#a1a1aa";
                    }
                    elide: Text.ElideRight
                }
            }

            // Password Input Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: 12
                    color: Theme.itemBg
                    border.width: 1
                    border.color: pwdInput.activeFocus ? Theme.accentBg : Theme.itemBorder

                    TextInput {
                        id: pwdInput
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.normalText
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        echoMode: TextInput.Password
                        clip: true
                        enabled: LockService.state !== "success"

                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Space && pwdInput.text.length === 0) {
                                LockService.startFaceScan();
                                event.accepted = true;
                            }
                        }

                        onAccepted: {
                            if (text.length > 0) {
                                LockService.submitPassword(text);
                            } else {
                                LockService.startFaceScan();
                            }
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Password (or click lock for Face ID)"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: "#666666"
                            visible: pwdInput.text.length === 0
                        }
                    }
                }

                IconButton {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    implicitWidth: 40
                    implicitHeight: 40
                    customRadius: 12
                    buttonStyle: Button.Style.Normal
                    backgroundColor: Theme.accentBg
                    hoverColor: Theme.accentHoverBg
                    pressedColor: Theme.accentPressedBg
                    bordered: true
                    borderColor: Theme.accentBorder
                    iconSize: 16
                    source: Quickshell.shellDir + "/assets/icons/Locked.svg"
                    onClicked: {
                        if (pwdInput.text.length > 0) {
                            LockService.submitPassword(pwdInput.text);
                        } else {
                            LockService.startFaceScan();
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // LAYER 5: BACKGROUND MANAGER STRIP & QUICK CONTROLS (Bottom)
    // =========================================================================
    Rectangle {
        visible: root.isPrimary && root.showWallpaperStrip
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        width: Math.min(parent.width - 80, 680)
        height: 98
        radius: 18
        color: "#dd000000"
        border.width: 1
        border.color: Theme.cardBorder

        ListView {
            anchors.fill: parent
            anchors.margins: 10
            orientation: ListView.Horizontal
            spacing: 10
            clip: true
            model: WallpaperService.wallpapers

            delegate: Rectangle {
                required property var modelData
                width: 124
                height: 78
                radius: 10
                color: Theme.cardBg
                border.width: (modelData.path === WallpaperService.currentWallpaper) ? 2 : 1
                border.color: (modelData.path === WallpaperService.currentWallpaper) ? Theme.accentBorder : Theme.cardBorder
                clip: true

                Image {
                    anchors.fill: parent
                    anchors.margins: 2
                    source: modelData.url
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 248
                    sourceSize.height: 156
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: WallpaperService.setWallpaper(modelData.path)
                }
            }
        }
    }

    // Bottom-right wallpaper manager quick buttons
    RowLayout {
        visible: root.isPrimary
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 24
        anchors.bottomMargin: 24
        spacing: 8

        IconButton {
            implicitWidth: 38
            implicitHeight: 38
            customRadius: 12
            buttonStyle: Button.Style.Normal
            backgroundColor: root.showWallpaperStrip ? Theme.primaryBg : "#cc000000"
            hoverColor: Theme.cardHoverBg
            bordered: true
            borderColor: root.showWallpaperStrip ? Theme.primaryBorder : Theme.cardBorder
            iconSize: 16
            source: Quickshell.shellDir + "/assets/icons/Wallpaper.svg"
            onClicked: {
                WallpaperService.refresh();
                root.showWallpaperStrip = !root.showWallpaperStrip;
            }
        }
    }
}
