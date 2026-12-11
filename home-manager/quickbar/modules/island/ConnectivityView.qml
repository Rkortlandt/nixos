// modules/island/ConnectivityView.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import "../../core"

FocusScope {
    id: root

    focus: ConnectivityService.isOpen

    Keys.onEscapePressed: event => {
        ConnectivityService.close();
        event.accepted = true;
    }

    // Catch clicks inside connectivity view so they do not fall through to the dismissal backdrop
    MouseArea {
        anchors.fill: parent
        onClicked: {}
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // =====================================================================
        // HEADER ROW: BACK, TABS & CLOSE BUTTON
        // =====================================================================
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Square Back Button to Main Menu
            IconButton {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                customRadius: 6
                buttonStyle: Button.Style.Normal
                backgroundColor: Theme.cardBg
                hoverColor: Theme.cardHoverBg
                iconSize: 18
                source: Quickshell.shellDir + "/assets/icons/Back.svg"
                onClicked: {
                    MenuService.open();
                }
            }

            // Tab Switcher Container with sliding pill indicator
            Rectangle {
                id: tabContainer
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: 16
                color: Theme.cardBg
                border.color: Theme.cardBorder
                border.width: 1

                readonly property real tabWidth: (width - 4) / 2

                // Smooth Sliding Active Pill
                Rectangle {
                    id: selectionPill
                    property real tabProgress: ConnectivityService.activeTab === "wifi" ? 0.0 : 1.0

                    Behavior on tabProgress {
                        enabled: ConnectivityService.isOpen
                        NumberAnimation {
                            duration: 260
                            easing.type: Easing.OutCubic
                        }
                    }

                    y: 2
                    height: parent.height - 4
                    width: Math.max(0, tabContainer.tabWidth)
                    radius: 14
                    color: Theme.primaryBg
                    x: 2 + tabProgress * Math.max(0, parent.width - width - 4)
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: 2
                    spacing: 0

                    // Wi-Fi Tab Button Touch Target
                    Item {
                        width: tabContainer.tabWidth
                        height: parent.height

                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: tabWifiMouse.containsMouse && ConnectivityService.activeTab !== "wifi" ? "#18ffffff" : "transparent"
                        }

                        MouseArea {
                            id: tabWifiMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ConnectivityService.open("wifi")
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            IconImage {
                                implicitSize: 20
                                source: Quickshell.shellDir + "/assets/icons/Wifi-High.svg"
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: "Wi-Fi"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                                font.bold: true
                                color: Theme.normalText
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }

                    // Bluetooth Tab Button Touch Target
                    Item {
                        width: tabContainer.tabWidth
                        height: parent.height

                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: tabBtMouse.containsMouse && ConnectivityService.activeTab !== "bluetooth" ? "#18ffffff" : "transparent"
                        }

                        MouseArea {
                            id: tabBtMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ConnectivityService.open("bluetooth")
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 6

                            IconImage {
                                implicitSize: 20
                                source: ConnectivityService.btPowered
                                    ? (ConnectivityService.btHasConnectedDevice ? (Quickshell.shellDir + "/assets/icons/Bluetooth-Connected.svg") : (Quickshell.shellDir + "/assets/icons/Bluetooth.svg"))
                                    : (Quickshell.shellDir + "/assets/icons/Bluetooth-Disabled.svg")
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: "Bluetooth"
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                                font.bold: true
                                color: Theme.normalText
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }
            }

            // Square Close Button
            IconButton {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                customRadius: 6
                buttonStyle: Button.Style.Normal
                backgroundColor: Theme.cardBg
                hoverColor: Theme.cardHoverBg
                iconSize: 22
                source: Quickshell.shellDir + "/assets/icons/Close.svg"
                onClicked: ConnectivityService.close()
            }
        }

        // =====================================================================
        // CONTENT AREA (LEFT CONTROLS + WI-FI / BLUETOOTH LIST + RIGHT MARGIN)
        // =====================================================================
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            // Left Margin Controls (aligned vertically under Back button)
            ColumnLayout {
                Layout.preferredWidth: 32
                Layout.fillHeight: true
                spacing: 8

                readonly property bool isWifi: ConnectivityService.activeTab === "wifi"
                readonly property bool isPowered: isWifi ? ConnectivityService.wifiEnabled : ConnectivityService.btPowered
                readonly property bool isScanning: isWifi ? ConnectivityService.wifiScanning : ConnectivityService.btScanning

                // Power Toggle Button
                IconButton {
                    id: powerToggleBtn
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    customRadius: 6
                    buttonStyle: parent.isPowered ? Button.Style.Primary : Button.Style.Normal
                    backgroundColor: parent.isPowered ? Theme.primaryBg : Theme.cardBg
                    hoverColor: parent.isPowered ? Theme.primaryBg : Theme.cardHoverBg
                    iconSize: 18
                    source: {
                        if (parent.isWifi) {
                            return ConnectivityService.wifiEnabled
                                ? (Quickshell.shellDir + "/assets/icons/Wifi-High.svg")
                                : (Quickshell.shellDir + "/assets/icons/Wifi-Disabled.svg");
                        }
                        if (!ConnectivityService.btPowered) {
                            return Quickshell.shellDir + "/assets/icons/Bluetooth-Disabled.svg";
                        }
                        return ConnectivityService.btHasConnectedDevice
                            ? (Quickshell.shellDir + "/assets/icons/Bluetooth-Connected.svg")
                            : (Quickshell.shellDir + "/assets/icons/Bluetooth.svg");
                    }
                    onClicked: {
                        if (parent.isWifi) {
                            ConnectivityService.toggleWifi();
                        } else {
                            ConnectivityService.toggleBt();
                        }
                    }
                }

                // Scan / Refresh Button
                IconButton {
                    id: scanBtn
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    visible: parent.isPowered
                    customRadius: 6
                    buttonStyle: parent.isScanning ? Button.Style.Accent : Button.Style.Normal
                    backgroundColor: parent.isScanning ? Theme.accentBg : Theme.cardBg
                    hoverColor: parent.isScanning ? Theme.accentHoverBg : Theme.cardHoverBg
                    iconSize: 24
                    source: Quickshell.shellDir + "/assets/icons/Loading.svg"
                    onClicked: {
                        if (parent.isWifi) {
                            ConnectivityService.scanWifi();
                        } else {
                            ConnectivityService.toggleBtDiscovery();
                        }
                    }

                    RotationAnimation {
                        target: scanBtn.icon
                        property: "rotation"
                        running: scanBtn.visible && (ConnectivityService.activeTab === "wifi" ? ConnectivityService.wifiScanning : ConnectivityService.btScanning)
                        from: 0
                        to: 360
                        loops: Animation.Infinite
                        duration: 800
                    }
                }

                Item {
                    Layout.fillHeight: true
                }
            }

            // Main Content (aligned with tab switcher)
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                Loader {
                    id: tabContentLoader
                    anchors.fill: parent
                    source: ConnectivityService.activeTab === "wifi" ? "WifiView.qml" : "BluetoothView.qml"
                }
            }

            // Right Margin Spacer (aligned under Close button)
            Item {
                Layout.preferredWidth: 32
                Layout.fillHeight: true
            }
        }
    }
}
