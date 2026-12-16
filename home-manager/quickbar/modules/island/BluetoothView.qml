// modules/island/BluetoothView.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import "../../core"

Item {
    id: root
    anchors.fill: parent

    function getDeviceBatteryText(dev) {
        if (!dev || !dev.connected)
            return "";
        if (dev.batteryAvailable && dev.battery !== undefined && dev.battery >= 0) {
            let pct = dev.battery <= 1.0 ? Math.round(dev.battery * 100) : Math.round(dev.battery);
            return pct + "%";
        }
        if (dev.address && UPower.devices && UPower.devices.values) {
            let macNorm = dev.address.replace(/:/g, "_").toUpperCase();
            let uDevs = UPower.devices.values;
            for (let i = 0; i < uDevs.length; i++) {
                let u = uDevs[i];
                if (u && u.nativePath && u.nativePath.toUpperCase().indexOf(macNorm) !== -1 && u.percentage >= 0) {
                    return Math.round(u.percentage * 100) + "%";
                }
            }
        }
        return "";
    }

    // --- Disabled State ---
    ColumnLayout {
        anchors.centerIn: parent
        spacing: 12
        visible: !ConnectivityService.btPowered

        IconImage {
            implicitSize: 48
            source: Quickshell.shellDir + "/assets/icons/Bluetooth-Disabled.svg"
            opacity: 0.5
            Layout.alignment: Qt.AlignHCenter
        }

        Text {
            text: "Bluetooth is Disabled"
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
            onClicked: ConnectivityService.toggleBt()

            Text {
                anchors.centerIn: parent
                text: "Turn On Bluetooth"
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
        visible: ConnectivityService.btPowered

        // Full-height vertical timeline baseline along the left edge
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 1
            color: "#2a2a2a"
            visible: btCol.pairedList.length > 0 || btCol.availableList.length > 0
        }

        // Devices Scroll Area
        Flickable {
            id: btFlickable
            anchors.fill: parent
            clip: true
            contentWidth: width
            contentHeight: btCol.implicitHeight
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
                    let maxScroll = Math.max(0, btFlickable.contentHeight - btFlickable.height);
                    btFlickable.contentY = Math.max(0, Math.min(maxScroll, btFlickable.contentY - scrollDelta));
                }
            }

            ColumnLayout {
                id: btCol
                width: parent.width
                spacing: 0

                function isRealName(dev) {
                    if (!dev)
                        return false;
                    let n = (dev.name || "").trim();
                    let a = (dev.alias || "").trim();
                    let isMac = /^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$/;
                    if (a.length > 0 && !isMac.test(a))
                        return true;
                    if (n.length > 0 && !isMac.test(n))
                        return true;
                    return false;
                }

                function getDeviceLabel(dev) {
                    if (!dev)
                        return "";
                    let n = (dev.name || "").trim();
                    let a = (dev.alias || "").trim();
                    let isMac = /^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$/;
                    if (a.length > 0 && !isMac.test(a))
                        return a;
                    if (n.length > 0 && !isMac.test(n))
                        return n;
                    return dev.address || a || n || "";
                }

                readonly property var allDevices: (ConnectivityService.btAdapter && ConnectivityService.btAdapter.devices) ? ConnectivityService.btAdapter.devices.values : []
                readonly property var pairedList: {
                    let paired = allDevices.filter(d => d.paired);
                    return paired.slice().sort((a, b) => {
                        if (a.connected && !b.connected)
                            return -1;
                        if (!a.connected && b.connected)
                            return 1;

                        let hasNameA = btCol.isRealName(a);
                        let hasNameB = btCol.isRealName(b);

                        if (hasNameA && !hasNameB)
                            return -1;
                        if (!hasNameA && hasNameB)
                            return 1;

                        let labelA = btCol.getDeviceLabel(a);
                        let labelB = btCol.getDeviceLabel(b);
                        return labelA.localeCompare(labelB, undefined, {
                            sensitivity: 'base'
                        });
                    });
                }
                readonly property var availableList: {
                    let unpair = allDevices.filter(d => !d.paired);
                    return unpair.slice().sort((a, b) => {
                        let hasNameA = btCol.isRealName(a);
                        let hasNameB = btCol.isRealName(b);

                        if (hasNameA && !hasNameB)
                            return -1;
                        if (!hasNameA && hasNameB)
                            return 1;

                        let labelA = btCol.getDeviceLabel(a);
                        let labelB = btCol.getDeviceLabel(b);
                        return labelA.localeCompare(labelB, undefined, {
                            sensitivity: 'base'
                        });
                    });
                }

                // --- PAIRED DEVICES SECTION ---
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    visible: btCol.pairedList.length > 0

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
                            text: "PAIRED DEVICES"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: "#888888"
                        }
                    }

                    Repeater {
                        model: btCol.pairedList

                        Item {
                            id: pairedDelegate
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36

                            readonly property var dev: modelData
                            readonly property bool isDevConnecting: ConnectivityService.btConnectingAddr === dev.address

                            // Minor ticks at 0, 9, 27
                            Rectangle { anchors.left: parent.left; y: 0; width: 5; height: 1; color: "#333333" }
                            Rectangle { anchors.left: parent.left; y: 9; width: 5; height: 1; color: "#333333" }
                            Rectangle { anchors.left: parent.left; y: 27; width: 5; height: 1; color: "#333333" }

                            // Major tick centered at y = 18
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: dev.connected ? 13 : 10
                                height: dev.connected ? 2 : 1.5
                                radius: 0.75
                                color: dev.connected ? "#ffffff" : (devMouse.containsMouse ? "#999999" : "#555555")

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
                                    id: devMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (dev.connected) {
                                            ConnectivityService.disconnectBt(dev.address);
                                        } else {
                                            ConnectivityService.connectBt(dev.address);
                                        }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 4
                                    anchors.rightMargin: 2
                                    spacing: 10

                                    IconImage {
                                        implicitSize: 18
                                        source: dev.connected ? (Quickshell.shellDir + "/assets/icons/Bluetooth-Connected.svg") : (Quickshell.shellDir + "/assets/icons/Bluetooth.svg")
                                        opacity: (dev.connected || devMouse.containsMouse) ? 1.0 : 0.72
                                        Layout.alignment: Qt.AlignVCenter
                                        Behavior on opacity { NumberAnimation { duration: 120 } }
                                    }

                                    Text {
                                        text: btCol.getDeviceLabel(dev)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        font.bold: dev.connected
                                        color: Theme.normalText
                                        opacity: dev.connected ? 1.0 : (devMouse.containsMouse ? 0.92 : 0.68)
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignLeft
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        Behavior on opacity { NumberAnimation { duration: 120 } }
                                    }

                                    Text {
                                        text: root.getDeviceBatteryText(dev)
                                        font.family: Theme.fontFamily
                                        font.features: { "tnum": 1 }
                                        font.pixelSize: 11
                                        color: "#aaaaaa"
                                        visible: text.length > 0
                                        Layout.alignment: Qt.AlignVCenter
                                    }

                                    Text {
                                        text: "Connecting..."
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        color: Theme.accentText
                                        visible: pairedDelegate.isDevConnecting
                                        Layout.alignment: Qt.AlignVCenter
                                    }

                                    // Forget/Unpair Button (inside row)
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
                                        onClicked: ConnectivityService.unpairBt(dev.address)
                                    }
                                }
                            }
                        }
                    }
                }

                // --- AVAILABLE DEVICES SECTION ---
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    visible: btCol.availableList.length > 0

                    // Section Title Row (27px when preceded by Paired Devices, else 18px)
                    Item {
                        Layout.fillWidth: true
                        readonly property bool hasPrevSection: btCol.pairedList.length > 0
                        Layout.preferredHeight: hasPrevSection ? 27 : 18

                        Rectangle { anchors.left: parent.left; y: 0; width: 5; height: 1; color: "#333333" }
                        Rectangle { anchors.left: parent.left; y: 9; width: parent.hasPrevSection ? 5 : 7; height: 1; color: parent.hasPrevSection ? "#333333" : "#444444" }
                        Rectangle { anchors.left: parent.left; y: 18; width: 7; height: 1; color: "#444444"; visible: parent.hasPrevSection }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 18
                            y: (parent.hasPrevSection ? 18 : 9) - Math.round(implicitHeight / 2)
                            text: "AVAILABLE DEVICES"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: "#888888"
                        }
                    }

                    Repeater {
                        model: btCol.availableList

                        Item {
                            id: availDelegate
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36

                            readonly property var dev: modelData
                            readonly property bool isPairing: ConnectivityService.btPairingAddr === dev.address

                            // Minor ticks at 0, 9, 27
                            Rectangle { anchors.left: parent.left; y: 0; width: 5; height: 1; color: "#333333" }
                            Rectangle { anchors.left: parent.left; y: 9; width: 5; height: 1; color: "#333333" }
                            Rectangle { anchors.left: parent.left; y: 27; width: 5; height: 1; color: "#333333" }

                            // Major tick centered at y = 18
                            Rectangle {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 10
                                height: 1.5
                                radius: 0.75
                                color: availMouse.containsMouse ? "#999999" : "#555555"

                                Behavior on color { ColorAnimation { duration: 120 } }
                            }

                            Item {
                                anchors.left: parent.left
                                anchors.leftMargin: 18
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: 32

                                MouseArea {
                                    id: availMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ConnectivityService.pairBt(dev.address)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 4
                                    anchors.rightMargin: 6
                                    spacing: 10

                                    IconImage {
                                        implicitSize: 12
                                        source: Quickshell.shellDir + "/assets/icons/Bluetooth.svg"
                                        opacity: availMouse.containsMouse ? 1.0 : 0.72
                                        Layout.alignment: Qt.AlignVCenter
                                        Behavior on opacity { NumberAnimation { duration: 120 } }
                                    }

                                    Text {
                                        text: btCol.getDeviceLabel(dev)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        color: Theme.normalText
                                        opacity: availMouse.containsMouse ? 0.95 : 0.68
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignLeft
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        Behavior on opacity { NumberAnimation { duration: 120 } }
                                    }

                                    Text {
                                        text: availDelegate.isPairing ? "Pairing..." : "Pair"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.bold: true
                                        color: Theme.accentText
                                        Layout.alignment: Qt.AlignVCenter
                                    }
                                }
                            }
                        }
                    }
                }

                // Empty search state
                Text {
                    text: "Searching for nearby devices..."
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: "#888888"
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 12
                    visible: ConnectivityService.btScanning && btCol.availableList.length === 0
                }
            }
        }
    }
}
