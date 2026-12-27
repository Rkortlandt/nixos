// core/MediaPlayer.qml
import QtQuick
import QtQuick.Layouts
import Quickshell
import "."

Row {
    id: root

    property real artSize: 86
    property real artCornerRadius: 12
    property real artBorderWidth: 2
    property int totalBars: 28

    // Visual stack layout tuning
    property int maxVisibleCards: 4
    readonly property int visibleStackCount: Math.min(MediaService.players.length, maxVisibleCards)
    readonly property real restPeek: visibleStackCount > 3 ? 5 : 6
    readonly property real fanPeek: visibleStackCount > 3 ? 22 : 26
    readonly property real hoverPull: 14

    spacing: 14

    onVisibleChanged: {
        if (!visible) {
            unhoverTimer.stop();
            artStack.isStackHovered = false;
        }
    }

    // --- Left: Album Art Visual Stack (Hover area to fan out, hover card to pull out, click to bring to top) ---
    Item {
        id: artStack
        width: root.artSize + Math.max(0, root.visibleStackCount - 1) * root.restPeek
        height: root.artSize
        anchors.verticalCenter: parent.verticalCenter
        z: 10

        property bool isStackHovered: false

        Timer {
            id: unhoverTimer
            interval: 60
            repeat: false
            onTriggered: {
                if (!artStack.hasHoveredCard()) {
                    artStack.isStackHovered = false;
                }
            }
        }

        function hasHoveredCard() {
            for (let i = 0; i < cardRepeater.count; i++) {
                let item = cardRepeater.itemAt(i);
                if (item && item.visible && item.isHovered)
                    return true;
            }
            return false;
        }

        function syncStackHover() {
            if (hasHoveredCard()) {
                unhoverTimer.stop();
                isStackHovered = true;
            } else {
                unhoverTimer.restart();
            }
        }

        Connections {
            target: MediaService
            function onPlayerStackChanged() {
                artStack.syncStackHover();
            }
        }

        Behavior on width {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        // Empty-state fallback cover when no active media players exist
        SquircleArt {
            visible: MediaService.players.length === 0
            artUrl: ""
            artSize: root.artSize
            cornerRadius: root.artCornerRadius
            borderWidth: root.artBorderWidth
            borderColor: MediaService.accentColor
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
        }

        // Stacked album art cards keyed to stable MPRIS player objects
        // so switching smoothly animates cards without reloading textures
        Repeater {
            id: cardRepeater
            model: MediaService.allPlayers
            onItemRemoved: artStack.syncStackHover()

            delegate: SquircleArt {
                id: artCard
                required property var modelData

                readonly property int stackIndex: MediaService.playerStack.indexOf(modelData)
                readonly property bool isVisibleInStack: stackIndex >= 0 && stackIndex < root.maxVisibleCards
                readonly property bool isTop: stackIndex === 0
                readonly property bool isHovered: cardMouse.containsMouse

                onIsHoveredChanged: artStack.syncStackHover()
                onVisibleChanged: artStack.syncStackHover()

                readonly property real baseScale: isTop ? 1.0 : Math.max(0.70, 1.0 - stackIndex * 0.10)
                readonly property real targetScale: isTop ? (isHovered ? 1.04 : 1.0) : (isHovered ? Math.min(0.96, baseScale + 0.04) : baseScale)
                readonly property real scaleShrinkRight: root.artSize * (1.0 - targetScale) * 0.5
                readonly property real visualEdgeOffset: isTop
                    ? 0
                    : (stackIndex * (artStack.isStackHovered ? root.fanPeek : root.restPeek) + (isHovered ? root.hoverPull : 0))

                visible: isVisibleInStack
                z: isVisibleInStack ? (100 - stackIndex) : 0
                artUrl: modelData?.trackArtUrl || ""
                artSize: root.artSize
                cornerRadius: root.artCornerRadius
                borderWidth: isTop ? root.artBorderWidth : Math.max(1.5, root.artBorderWidth - 0.5)
                borderColor: {
                    if (isTop) {
                        return isHovered ? MediaService.accentHoverColor : MediaService.accentColor;
                    }
                    return isHovered ? "#555555" : Qt.darker("#444444", 1.2 + stackIndex * 0.2);
                }
                dimOpacity: isTop ? 0.0 : (isHovered ? 0.08 : Math.min(0.45, stackIndex * 0.22))

                x: isTop ? 0 : (visualEdgeOffset + scaleShrinkRight)
                y: 0
                scale: targetScale

                Behavior on x {
                    NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
                Behavior on borderColor {
                    ColorAnimation { duration: 150 }
                }

                MouseArea {
                    id: cardMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: mouse => {
                        mouse.accepted = true;
                        if (artCard.isTop) {
                            MediaService.openActivePlayer();
                        } else {
                            MediaService.selectPlayer(artCard.modelData);
                        }
                    }
                }
            }
        }
    }

    // --- Right: Details Column & Cava Progress Controls ---
    Column {
        id: detailsCol
        width: parent.width - artStack.width - root.spacing
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        // Top Row: Track Information + Play/Pause Button
        Row {
            width: parent.width
            spacing: 8

            // Track Details (Title, Artist, Album)
            Column {
                width: parent.width - playBtnItem.width - parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    width: parent.width
                    text: MediaService.title
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.bold: true
                    color: Theme.normalText
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: MediaService.artist || "Unknown Artist"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: false
                    color: Theme.normalText
                    opacity: 0.8
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: MediaService.album
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: false
                    color: Theme.normalText
                    opacity: 0.45
                    elide: Text.ElideRight
                }
            }

            // Play / Pause Button with Accent Color
            Item {
                id: playBtnItem
                width: 36
                height: 36
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: bigPlayMouse.containsMouse ? MediaService.accentHoverColor : MediaService.accentColor
                }

                IconImage {
                    anchors.centerIn: parent
                    implicitSize: 20
                    source: {
                        if (MediaService.isPlaying) {
                            return MediaService.useDarkPlayIcon ? (Quickshell.shellDir + "/assets/icons/Pause-Black.svg") : (Quickshell.shellDir + "/assets/icons/Pause.svg");
                        } else {
                            return MediaService.useDarkPlayIcon ? (Quickshell.shellDir + "/assets/icons/Play-Black.svg") : (Quickshell.shellDir + "/assets/icons/Play.svg");
                        }
                    }
                }

                MouseArea {
                    id: bigPlayMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true;
                        MediaService.togglePlaying();
                    }
                }
            }
        }

        // Bottom Row: [Prev] [Timestamp] [Interactive Cava Progress Bar] [Timestamp] [Next]
        Row {
            id: controlsRow
            width: parent.width
            spacing: 6
            anchors.horizontalCenter: parent.horizontalCenter

            readonly property real timeLabelWidth: Math.max(
                (MediaService.length >= 36000 || MediaService.currentPosition >= 36000) ? 44 :
                (MediaService.length >= 3600 || MediaService.currentPosition >= 3600) ? 38 : 26,
                Math.ceil(totalTimeText.implicitWidth)
            )

            // Previous Button
            Item {
                width: 26
                height: 26
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: bigPrevMouse.containsMouse ? "#2affffff" : "transparent"
                }

                IconImage {
                    anchors.centerIn: parent
                    implicitSize: 16
                    source: Quickshell.shellDir + "/assets/icons/Skip-Backward.svg"
                }

                MouseArea {
                    id: bigPrevMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true;
                        MediaService.previous();
                    }
                }
            }

            // Elapsed Time
            Text {
                id: elapsedTimeText
                text: MediaService.formatTime(MediaService.currentPosition)
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.normalText
                opacity: 0.6
                anchors.verticalCenter: parent.verticalCenter
                width: controlsRow.timeLabelWidth
            }

            // Interactive Cava Progress Bar (Grey Dots -> Active Cava Equalizer Bars)
            Item {
                id: cavaProgressBar
                width: Math.max(40, parent.width - (26 * 2) - (controlsRow.timeLabelWidth * 2) - (6 * 4))
                height: 28
                anchors.verticalCenter: parent.verticalCenter

                readonly property real progressFraction: (MediaService.length > 0)
                    ? Math.min(1.0, Math.max(0.0, MediaService.currentPosition / MediaService.length))
                    : 0.0
                readonly property bool cavaActive: root.visible && MediaService.isPlaying && MediaService.cavaConnected
                readonly property real barWidth: 2.5
                readonly property real targetPitch: 5.75
                readonly property int effectiveBars: Math.max(
                    6,
                    Math.min(root.totalBars, Math.floor((width - barWidth) / targetPitch) + 1)
                )

                Row {
                    anchors.centerIn: parent
                    spacing: (parent.width - (cavaProgressBar.effectiveBars * cavaProgressBar.barWidth)) / Math.max(1, cavaProgressBar.effectiveBars - 1)
                    anchors.verticalCenter: parent.verticalCenter

                    Repeater {
                        model: cavaProgressBar.effectiveBars

                        Rectangle {
                            id: barDot
                            readonly property real barFraction: index / Math.max(1, cavaProgressBar.effectiveBars - 1)
                            readonly property bool isPlayed: barFraction <= cavaProgressBar.progressFraction
                            readonly property real greyCavaSpan: (1.0 - cavaProgressBar.progressFraction) * 0.5
                            readonly property real cavaAmplitudeFactor: {
                                if (isPlayed)
                                    return 1.0;
                                if (greyCavaSpan <= 0.001)
                                    return 0.0;
                                let dist = barFraction - cavaProgressBar.progressFraction;
                                if (dist >= greyCavaSpan)
                                    return 0.0;
                                return Math.pow(1.0 - (dist / greyCavaSpan), 0.75);
                            }
                            readonly property int cavaIdx: (MediaService.cavaBars && MediaService.cavaBars.length > 0)
                                ? Math.min(MediaService.cavaBars.length - 1, Math.round(index * (MediaService.cavaBars.length - 1) / Math.max(1, cavaProgressBar.effectiveBars - 1)))
                                : 0
                            readonly property real rawVal: (cavaProgressBar.cavaActive && MediaService.cavaBars && MediaService.cavaBars.length > 0)
                                ? MediaService.cavaBars[cavaIdx]
                                : 0
                            readonly property real cavaHeight: (cavaProgressBar.cavaActive && cavaAmplitudeFactor > 0.0)
                                ? Math.max(3.0, Math.min(27.0, 3.0 + (rawVal / 100.0) * 24.0 * cavaAmplitudeFactor))
                                : 3.0

                            width: cavaProgressBar.barWidth
                            height: cavaHeight
                            radius: 1.5
                            color: isPlayed ? MediaService.accentColor : "#44ffffff"
                            anchors.verticalCenter: parent.verticalCenter

                            Behavior on color {
                                ColorAnimation {
                                    duration: 150
                                }
                            }
                        }
                    }
                }

                // Interactive seek MouseArea
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true

                    function seekAt(mouseX) {
                        let frac = Math.max(0.0, Math.min(1.0, mouseX / width));
                        if (MediaService.length > 0) {
                            let targetPos = frac * MediaService.length;
                            MediaService.seek(targetPos);
                        }
                    }

                    onClicked: mouse => seekAt(mouse.x)
                    onPositionChanged: mouse => {
                        if (pressed)
                            seekAt(mouse.x);
                    }
                }
            }

            // Total Length Time
            Text {
                id: totalTimeText
                text: MediaService.formatTime(MediaService.length)
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.normalText
                opacity: 0.6
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                width: controlsRow.timeLabelWidth
            }

            // Next Button
            Item {
                width: 26
                height: 26
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: bigNextMouse.containsMouse ? "#2affffff" : "transparent"
                }

                IconImage {
                    anchors.centerIn: parent
                    implicitSize: 16
                    source: Quickshell.shellDir + "/assets/icons/Skip-Forward.svg"
                }

                MouseArea {
                    id: bigNextMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        mouse.accepted = true;
                        MediaService.next();
                    }
                }
            }
        }
    }
}
