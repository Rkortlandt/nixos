// modules/island/osd/AuthOsd.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../core"

FocusScope {
    id: root

    readonly property bool isInteractive: PamService.isInteractive
    readonly property string authState: PamService.state
    readonly property bool isPasswordMode: authState === "password"

    implicitWidth: isInteractive ? 420 : compactRow.implicitWidth + 16
    implicitHeight: isInteractive ? (isPasswordMode ? 116 : 74) : 36

    onIsPasswordModeChanged: {
        if (isPasswordMode) {
            pwdInput.text = "";
            pwdFocusTimer.restart();
        }
    }

    Timer {
        id: pwdFocusTimer
        interval: 40
        repeat: false
        onTriggered: pwdInput.forceActiveFocus()
    }

    Keys.onEscapePressed: event => {
        if (root.isInteractive) {
            PamService.cancelAuth();
            event.accepted = true;
        }
    }

    // =========================================================================
    // 1. COMPACT PASSIVE MODE (sudo / background IR scan)
    // =========================================================================
    RowLayout {
        id: compactRow
        anchors.centerIn: parent
        visible: !root.isInteractive
        spacing: 10

        FaceIdIndicator {
            size: 24
            state: root.authState
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            text: PamService.title || "Face ID"
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.bold: true
            color: Theme.normalText
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            text: "•"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            color: "#555555"
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            text: PamService.statusText || "Scanning..."
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.bold: root.authState === "success"
            color: root.authState === "success" ? Theme.accentBorder : (root.authState === "failed" ? "#ef4444" : "#cbd5e1")
            Layout.alignment: Qt.AlignVCenter
        }
    }

    // =========================================================================
    // 2. INTERACTIVE POLKIT MODE (Bitwarden / pkexec)
    // =========================================================================
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 12
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        spacing: 8
        visible: root.isInteractive

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            // Clickable Face ID / Lock indicator tile
            Rectangle {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                Layout.alignment: Qt.AlignVCenter
                radius: 13
                color: root.authState === "confirm" ? "#0d281f" : Theme.cardBg
                border.width: 1
                border.color: {
                    if (root.authState === "success")
                        return Theme.accentBg;
                    if (root.authState === "failed")
                        return "#ef4444";
                    if (root.authState === "scanning")
                        return "#38bdf8";
                    if (root.authState === "confirm")
                        return Theme.accentBorder;
                    return Theme.cardBorder;
                }

                FaceIdIndicator {
                    anchors.centerIn: parent
                    size: 30
                    state: root.authState
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: (root.authState === "confirm" || root.authState === "failed") ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        if (root.authState === "confirm" || root.authState === "failed") {
                            PamService.confirmAuth();
                        }
                    }
                }
            }

            // Title & live PAM status
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: PamService.title || "Authentication Required"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.bold: true
                    color: Theme.normalText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    Layout.fillWidth: true
                    text: PamService.statusText || "Click lock to scan Face ID"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: {
                        if (root.authState === "success")
                            return Theme.accentBorder;
                        if (root.authState === "failed")
                            return "#ef4444";
                        if (root.authState === "scanning")
                            return "#38bdf8";
                        return "#aaaaaa";
                    }
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }

            // Lock confirm / submit button
            IconButton {
                visible: root.authState === "confirm" || root.authState === "failed" || root.authState === "password"
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                implicitWidth: 34
                implicitHeight: 34
                Layout.alignment: Qt.AlignVCenter
                customRadius: 11
                buttonStyle: Button.Style.Normal
                backgroundColor: Theme.accentBg
                hoverColor: Theme.accentHoverBg
                pressedColor: Theme.accentPressedBg
                bordered: true
                borderColor: Theme.accentBorder
                iconSize: 16
                source: Quickshell.shellDir + "/assets/icons/Locked.svg"
                onClicked: {
                    if (root.isPasswordMode) {
                        PamService.submitPassword(pwdInput.text);
                        pwdInput.text = "";
                    } else {
                        PamService.confirmAuth();
                    }
                }
            }

            // Cancel button
            IconButton {
                visible: root.authState !== "success"
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                implicitWidth: 28
                implicitHeight: 28
                Layout.alignment: Qt.AlignVCenter
                customRadius: 14
                buttonStyle: Button.Style.Normal
                backgroundColor: "transparent"
                hoverColor: "#2a2a2a"
                iconSize: 12
                source: Quickshell.shellDir + "/assets/icons/Close.svg"
                onClicked: PamService.cancelAuth()
            }
        }

        // Inline Password Fallback Field (shown when PAM requests password)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            visible: root.isPasswordMode
            radius: 10
            color: Theme.itemBg
            border.width: 1
            border.color: pwdInput.activeFocus ? Theme.accentBg : Theme.itemBorder

            TextInput {
                id: pwdInput
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.normalText
                font.family: Theme.fontFamily
                font.pixelSize: 12
                echoMode: PamService.responseVisible ? TextInput.Normal : TextInput.Password
                clip: true

                onAccepted: {
                    if (text.length > 0) {
                        PamService.submitPassword(text);
                        text = "";
                    }
                }

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: PamService.inputPrompt || "Enter password..."
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: "#666666"
                    visible: pwdInput.text.length === 0
                }
            }
        }
    }
}
