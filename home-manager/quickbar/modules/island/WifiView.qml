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
    Item {
        anchors.fill: parent
        visible: ConnectivityService.wifiEnabled

        // Full-height vertical timeline baseline along the left edge
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 1
            color: "#2a2a2a"
            visible: ConnectivityService.wifiList.length > 0 || ConnectivityService.knownWifiList.length > 0
        }

        // Scrollable Networks Area
        Flickable {
            id: wifiFlickable
            anchors.fill: parent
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
                spacing: 0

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
                    spacing: 0
                    visible: ConnectivityService.wifiList.length > 0

                    // Section Title Row (18px = 2 x 9px tick intervals)
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18

                        Rectangle { anchors.left: parent.left; y: 0; width: 5; height: 1; color: "#333333" }
                        Rectangle { anchors.left: parent.left; y: 9; width: 7; height: 1; color: "#444444" }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 18
                            y: 9 - Math.round(implicitHeight / 2)
                            text: "NEARBY NETWORKS"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: "#888888"
                        }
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
                                spacing: 0

                                // Main Network Item (36px = 4 x 9px tick intervals)
                                Item {
                                    width: parent.width
                                    height: 36

                                    // Minor ticks at 0, 9, 27
                                    Rectangle { anchors.left: parent.left; y: 0; width: 5; height: 1; color: "#333333" }
                                    Rectangle { anchors.left: parent.left; y: 9; width: 5; height: 1; color: "#333333" }
                                    Rectangle { anchors.left: parent.left; y: 27; width: 5; height: 1; color: "#333333" }

                                    // Major tick centered at y = 18
                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: apData.inUse ? 13 : 10
                                        height: apData.inUse ? 2 : 1.5
                                        radius: 0.75
                                        color: apData.inUse ? "#ffffff" : (apMouse.containsMouse ? "#999999" : "#555555")

                                        Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                    }

                                    // Tree stem connector starting right below the Wi-Fi icon (for connected network)
                                    Rectangle {
                                        visible: apData.inUse
                                        x: 18 + 4 + Math.floor(apWifiIcon.width / 2) - 1
                                        y: 28
                                        width: 1
                                        height: 8
                                        color: "#3a3a3a"
                                    }

                                    Item {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 18
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 32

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
                                            anchors.leftMargin: 4
                                            anchors.rightMargin: 6
                                            spacing: 10

                                            IconImage {
                                                id: apWifiIcon
                                                implicitSize: 16
                                                source: wifiCol.getSignalIcon(apData.signal)
                                                opacity: (apData.inUse || apMouse.containsMouse) ? 1.0 : 0.72
                                                Layout.alignment: Qt.AlignVCenter
                                                Behavior on opacity { NumberAnimation { duration: 120 } }
                                            }

                                            Text {
                                                text: apData.ssid
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontSize
                                                font.bold: apData.inUse
                                                color: Theme.normalText
                                                opacity: apData.inUse ? 1.0 : (apMouse.containsMouse ? 0.92 : 0.68)
                                                elide: Text.ElideRight
                                                horizontalAlignment: Text.AlignLeft
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignVCenter
                                                Behavior on opacity { NumberAnimation { duration: 120 } }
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
                                }

                                // Connected Network Details (36px = 4 x 9px tick intervals, plain colored text + tree lines)
                                Item {
                                    id: detailsBlock
                                    width: parent.width
                                    height: apData.inUse ? 36 : 0
                                    visible: apData.inUse
                                    clip: true

                                    readonly property bool hasRow2: (ConnectivityService.wifiActiveIp && ConnectivityService.wifiActiveIp.length > 0) || (apData.security && apData.security.length > 0)
                                    readonly property int stemX: 18 + 4 + Math.floor(apWifiIcon.width / 2) - 1

                                    // Left timeline minor ticks at 0, 9, 18, 27
                                    Rectangle { anchors.left: parent.left; y: 0; width: 5; height: 1; color: "#333333" }
                                    Rectangle { anchors.left: parent.left; y: 9; width: 5; height: 1; color: "#333333" }
                                    Rectangle { anchors.left: parent.left; y: 18; width: 5; height: 1; color: "#333333" }
                                    Rectangle { anchors.left: parent.left; y: 27; width: 5; height: 1; color: "#333333" }

                                    // File-tree vertical stem aligned directly under Wi-Fi icon center
                                    Rectangle {
                                        x: detailsBlock.stemX
                                        y: 0
                                        width: 1
                                        height: detailsBlock.hasRow2 ? 25 : 9
                                        color: "#3a3a3a"
                                    }

                                    // Tree branch 1 (├──)
                                    Rectangle {
                                        x: detailsBlock.stemX
                                        y: 9
                                        width: 12
                                        height: 1
                                        color: "#3a3a3a"
                                    }

                                    // Tree branch 2 (└──)
                                    Rectangle {
                                        x: detailsBlock.stemX
                                        y: 25
                                        width: 12
                                        height: 1
                                        color: "#3a3a3a"
                                        visible: detailsBlock.hasRow2
                                    }

                                    // Row 1: Signal, Band, Link Rate (y = 4..16, center = 10)
                                    Row {
                                        x: detailsBlock.stemX + 16
                                        y: 4
                                        height: 12
                                        spacing: 10

                                        Text {
                                            text: apData.signal + "%"
                                            font.family: Theme.fontFamily
                                            font.features: { "tnum": 1 }
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: "#34d399"
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            visible: !!(apData.band && apData.band.length > 0)
                                            text: apData.band || ""
                                            font.family: Theme.fontFamily
                                            font.features: { "tnum": 1 }
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: "#60a5fa"
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            visible: !!(apData.rate && apData.rate.length > 0)
                                            text: apData.rate || ""
                                            font.family: Theme.fontFamily
                                            font.features: { "tnum": 1 }
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: "#a78bfa"
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    // Row 2: IP Address, Security (y = 20..32, center = 26, bottom padding = 4)
                                    Row {
                                        x: detailsBlock.stemX + 16
                                        y: 20
                                        height: 12
                                        spacing: 10
                                        visible: detailsBlock.hasRow2

                                        Text {
                                            visible: !!(ConnectivityService.wifiActiveIp && ConnectivityService.wifiActiveIp.length > 0)
                                            text: ConnectivityService.wifiActiveIp || ""
                                            font.family: Theme.fontFamily
                                            font.features: { "tnum": 1 }
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: "#d4d4d8"
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            visible: !!(apData.security && apData.security.length > 0)
                                            text: apData.security || ""
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.bold: true
                                            color: "#fbbf24"
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }

                                // Password Prompt Dropdown (36px = 4 x 9px tick intervals when open)
                                Item {
                                    width: parent.width
                                    height: apDelegate.isPrompting ? 36 : 0
                                    visible: apDelegate.isPrompting
                                    clip: true

                                    Behavior on height {
                                        NumberAnimation {
                                            duration: 180
                                            easing.type: Easing.OutCubic
                                        }
                                    }

                                    Rectangle { anchors.left: parent.left; y: 0; width: 5; height: 1; color: "#333333" }
                                    Rectangle { anchors.left: parent.left; y: 9; width: 5; height: 1; color: "#333333" }
                                    Rectangle { anchors.left: parent.left; y: 18; width: 5; height: 1; color: "#333333" }
                                    Rectangle { anchors.left: parent.left; y: 27; width: 5; height: 1; color: "#333333" }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 18
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 32
                                        radius: 8
                                        color: Theme.cardBg
                                        border.color: Theme.cardBorder
                                        border.width: 1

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
                }

                // --- KNOWN NETWORKS SECTION ---
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    visible: ConnectivityService.knownWifiList.length > 0

                    // Section Title Row (27px when preceded by Nearby Networks, else 18px)
                    Item {
                        Layout.fillWidth: true
                        readonly property bool hasPrevSection: ConnectivityService.wifiList.length > 0
                        Layout.preferredHeight: hasPrevSection ? 27 : 18

                        Rectangle { anchors.left: parent.left; y: 0; width: 5; height: 1; color: "#333333" }
                        Rectangle { anchors.left: parent.left; y: 9; width: parent.hasPrevSection ? 5 : 7; height: 1; color: parent.hasPrevSection ? "#333333" : "#444444" }
                        Rectangle { anchors.left: parent.left; y: 18; width: 7; height: 1; color: "#444444"; visible: parent.hasPrevSection }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 18
                            y: (parent.hasPrevSection ? 18 : 9) - Math.round(implicitHeight / 2)
                            text: "KNOWN NETWORKS"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: "#888888"
                        }
                    }

                    Repeater {
                        model: ConnectivityService.knownWifiList

                        Item {
                            id: knownDelegate
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36

                            readonly property var knownData: modelData
                            readonly property bool isConnecting: ConnectivityService.connectingSsid === knownData.name

                            // Minor ticks at 0, 9, 27
                            Rectangle { anchors.left: parent.left; y: 0; width: 5; height: 1; color: "#333333" }
                            Rectangle { anchors.left: parent.left; y: 9; width: 5; height: 1; color: "#333333" }
                            Rectangle { anchors.left: parent.left; y: 27; width: 5; height: 1; color: "#333333" }

                            // Major tick centered at y = 18
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: knownData.active ? 13 : 10
                                height: knownData.active ? 2 : 1.5
                                radius: 0.75
                                color: knownData.active ? "#ffffff" : (knownMouse.containsMouse ? "#999999" : "#555555")

                                Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }

                            Item {
                                anchors.left: parent.left
                                anchors.leftMargin: 18
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: 32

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
                                    anchors.leftMargin: 4
                                    anchors.rightMargin: 2
                                    spacing: 10

                                    IconImage {
                                        implicitSize: 16
                                        source: knownData.active
                                            ? (Quickshell.shellDir + "/assets/icons/Wifi-High.svg")
                                            : (Quickshell.shellDir + "/assets/icons/Wifi-Zero.svg")
                                        opacity: (knownData.active || knownMouse.containsMouse) ? 1.0 : 0.72
                                        Layout.alignment: Qt.AlignVCenter
                                        Behavior on opacity { NumberAnimation { duration: 120 } }
                                    }

                                    Text {
                                        text: knownData.name
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        font.bold: knownData.active
                                        color: Theme.normalText
                                        opacity: knownData.active ? 1.0 : (knownMouse.containsMouse ? 0.92 : 0.68)
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignLeft
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        Behavior on opacity { NumberAnimation { duration: 120 } }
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
                                        source: Quickshell.shellDir + "/assets/icons/Trash.svg"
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
}
