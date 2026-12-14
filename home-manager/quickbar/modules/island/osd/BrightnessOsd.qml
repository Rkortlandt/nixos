import QtQuick
import Quickshell
import "../../../core"

Row {
    id: root
    spacing: 10

    property real brightnessPercent: 100
    signal interaction

    IconImage {
        implicitSize: 22
        source: BacklightService.getBrightnessIcon(root.brightnessPercent, BacklightService.isHighRefreshRate)
        anchors.verticalCenter: parent.verticalCenter
    }

    Slider {
        id: brightnessSlider
        implicitWidth: 160
        implicitHeight: 8
        anchors.verticalCenter: parent.verticalCenter
        value: root.brightnessPercent / 100.0
        onValueModified: val => {
            BacklightService.setScreenPercent(val * 100);
            root.interaction();
        }
    }

    StablePercentText {
        value: Math.round(root.brightnessPercent)
        font.pixelSize: Theme.fontSize
        font.bold: Theme.fontBold
        color: Theme.normalText
        anchors.verticalCenter: parent.verticalCenter
    }
}
