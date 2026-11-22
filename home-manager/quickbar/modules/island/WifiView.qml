// modules/island/WifiView.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"

Item {
    id: root
    anchors.fill: parent

    // --- Disabled State ---
    ColumnLayout {
        anchors.centerIn: parent
        spacing: 12
        visible: !ConnectivityService.wifiEnabled

        IconImage {
            implicitSize: 48
            source: Quickshell.shellDir + "/assets/icons/Wifi-Disabled.svg"
            opacity: 0.5
            Layout.alignment: Qt.AlignHCenter
        }

        Text {
            text: "Wi-Fi is Disabled"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.bold: true
            color: Theme.normalText
            opacity: 0.7
            Layout.alignment: Qt.AlignHCenter
        }

        Button {
            buttonStyle: Button.Style.Primary
            paddingHorizontal: 16
            implicitHeight: 32
            customRadius: 16
            Layout.alignment: Qt.AlignHCenter
            onClicked: ConnectivityService.toggleWifi()

            Text {
                anchors.centerIn: parent
                text: "Turn On Wi-Fi"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
                color: Theme.primaryText
            }
        }
    }

    // --- Enabled State ---
    ColumnLayout {
        anchors.fill: parent
        spacing: 8
        visible: ConnectivityService.wifiEnabled

        // Scrollable Networks Area
        Flickable {
            id: wifiFlickable
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: wifiCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickDeceleration: 5000
            maximumFlickVelocity: 4000
            pixelAligned: true

            WheelHandler {
                orientation: Qt.Vertical
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    let scrollDelta = 0;
                    if (event.pixelDelta.y !== 0) {
                        scrollDelta = event.pixelDelta.y * 4.5;
                    } else if (event.angleDelta.y !== 0) {
                        scrollDelta = (event.angleDelta.y / 120.0) * 140;
                    }
                    let maxScroll = Math.max(0, wifiFlickable.contentHeight - wifiFlickable.height);
                    wifiFlickable.contentY = Math.max(0, Math.min(maxScroll, wifiFlickable.contentY - scrollDelta));
                }
            }

            ColumnLayout {
                id: wifiCol
                width: parent.width
                spacing: 8

                function getSignalIcon(sig) {
                    if (sig >= 75)
                        return Quickshell.shellDir + "/assets/icons/Wifi-High.svg";
                    if (sig >= 50)
                        return Quickshell.shellDir + "/assets/icons/Wifi-Mid.svg";
                    if (sig >= 25)
                        return Quickshell.shellDir + "/assets/icons/Wifi-Low.svg";
                    return Quickshell.shellDir + "/assets/icons/Wifi-Zero.svg";
                }

                // --- NEARBY NETWORKS SECTION ---
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    visible: ConnectivityService.wifiList.length > 0

                    Text {
                        text: "NEARBY NETWORKS"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        color: "#888888"
                        horizontalAlignment: Text.AlignLeft
                        Layout.leftMargin: 4
                    }

                    Repeater {
                        model: ConnectivityService.wifiList

                        Item {
                            id: apDelegate
                            Layout.fillWidth: true
                            Layout.preferredHeight: colLayout.implicitHeight

                            readonly property var apData: modelData
                            readonly property bool isConnecting: ConnectivityService.connectingSsid === apData.ssid
                            readonly property bool isPrompting: ConnectivityService.passwordPromptSsid === apData.ssid

                Column {
                    id: colLayout
                    width: parent.width
                    spacing: 4

                    // Main Network Item (Left-to-Right aligned)
                    Rectangle {
                        width: parent.width
                        height: 36
                        radius: 8
                        color: apData.inUse ? Theme.primaryBg : (apMouse.containsMouse ? Theme.itemHoverBg : Theme.itemBg)
                        border.color: apData.inUse ? Theme.primaryBorder : "transparent"
                        border.width: apData.inUse ? 1 : 0

                        Behavior on color {
                            ColorAnimation {
                                duration: 150
                            }
                        }

                        MouseArea {
                            id: apMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (apData.inUse) {
                                    ConnectivityService.disconnectWifi(apData.ssid);
                                } else {
                                    ConnectivityService.connectWifi(apData.ssid, "", apData.requiresPassword);
                                }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            IconImage {
                                implicitSize: 16
                                source: wifiCol.getSignalIcon(apData.signal)
                                Layout.alignment: Qt.AlignVCenter
                            }

                            Text {
                                text: apData.ssid
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                                font.bold: apData.inUse
                                color: Theme.normalText
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignLeft
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                            }

                            IconImage {
                                implicitSize: 11
                                source: Quickshell.shellDir + "/assets/icons/Locked.svg"
                                iconSize: 16
                                visible: apData.requiresPassword
                                opacity: 0.6
                                Layout.alignment: Qt.AlignVCenter
                            }

                            Text {
                                text: "Connecting..."
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                color: Theme.accentText
                                visible: apDelegate.isConnecting
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }
                    }

                    // Password Prompt Dropdown
                    Rectangle {
                        width: parent.width
                        height: apDelegate.isPrompting ? 36 : 0
                        visible: apDelegate.isPrompting
                        clip: true
                        radius: 8
                        color: Theme.cardBg
                        border.color: Theme.cardBorder
                        border.width: 1

                        Behavior on height {
                            NumberAnimation {
                                duration: 180
                                easing.type: Easing.OutCubic
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 4
                            spacing: 6

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                TextInput {
                                    id: passInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: TextInput.Password
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    color: Theme.normalText
                                    clip: true
                                    focus: apDelegate.isPrompting

                                    onAccepted: {
                                        ConnectivityService.connectWifi(apData.ssid, text);
                                        text = "";
                                        ConnectivityService.passwordPromptSsid = "";
                                    }

                                    Text {
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        text: "Enter password..."
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        color: "#666666"
                                        visible: !passInput.text && !passInput.activeFocus
                                    }
                                }
                            }

                            Button {
                                Layout.preferredWidth: 56
                                Layout.fillHeight: true
                                customRadius: 6
                                buttonStyle: Button.Style.Accent
                                onClicked: {
                                    ConnectivityService.connectWifi(apData.ssid, passInput.text);
                                    passInput.text = "";
                                    ConnectivityService.passwordPromptSsid = "";
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: "Join"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: Theme.accentText
                                }
                            }

                            IconButton {
                                Layout.preferredWidth: 28
                                Layout.fillHeight: true
                                customRadius: 6
                                buttonStyle: Button.Style.Normal
                                backgroundColor: "transparent"
                                hoverColor: "#333333"
                                iconSize: 18
                                source: Quickshell.shellDir + "/assets/icons/Close.svg"
                                onClicked: ConnectivityService.passwordPromptSsid = ""
                            }
                        }
                    }
                }
            }
                    }
                }

                // --- KNOWN NETWORKS SECTION ---
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    visible: ConnectivityService.knownWifiList.length > 0

                    Text {
                        text: "KNOWN NETWORKS"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        color: "#888888"
                        horizontalAlignment: Text.AlignLeft
                        Layout.leftMargin: 4
                    }

                    Repeater {
                        model: ConnectivityService.knownWifiList

                        Rectangle {
                            id: knownDelegate
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: 8
                            color: knownData.active ? Theme.primaryBg : (knownMouse.containsMouse ? Theme.itemHoverBg : Theme.itemBg)
                            border.color: knownData.active ? Theme.primaryBorder : "transparent"
                            border.width: knownData.active ? 1 : 0

                            readonly property var knownData: modelData
                            readonly property bool isConnecting: ConnectivityService.connectingSsid === knownData.name

                            Behavior on color {
                                ColorAnimation {
                                    duration: 150
                                }
                            }

                            MouseArea {
                                id: knownMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (knownData.active) {
                                        ConnectivityService.disconnectWifi(knownData.name);
                                    } else {
                                        ConnectivityService.connectWifi(knownData.name, "", false);
                                    }
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 5
                                spacing: 10

                                IconImage {
                                    implicitSize: 16
                                    source: knownData.active
                                        ? (Quickshell.shellDir + "/assets/icons/Wifi-High.svg")
                                        : (Quickshell.shellDir + "/assets/icons/Wifi-Zero.svg")
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Text {
                                    text: knownData.name
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize
                                    font.bold: knownData.active
                                    color: Theme.normalText
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignLeft
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Text {
                                    text: "Connecting..."
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.accentText
                                    visible: knownDelegate.isConnecting
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                // Forget Network Button (inside row)
                                IconButton {
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    Layout.alignment: Qt.AlignVCenter
                                    customRadius: 6
                                    buttonStyle: Button.Style.Normal
                                    backgroundColor: "transparent"
                                    hoverColor: Theme.cardHoverBg
                                    iconSize: 16
                                    source: Quickshell.shellDir + "/assets/icons/Close.svg"
                                    onClicked: ConnectivityService.forgetWifi(knownData.name)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
