// modules/SystemInfo.qml
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "../core"

RevealerButton {
    id: root

    onRevealedChanged: {
        SystemStatsService.registerListener(root.revealed);
    }

    Component.onDestruction: {
        if (root.revealed) {
            SystemStatsService.registerListener(false);
        }
    }

    // Battery icon helper
    function getBatteryIcon(pct, state) {
        if (state === UPowerDeviceState.Charging)
            return Quickshell.shellDir + "/assets/icons/Battery-Charging.svg";
        if (pct >= 0.70)
            return Quickshell.shellDir + "/assets/icons/Battery-Full.svg";
        if (pct >= 0.20)
            return Quickshell.shellDir + "/assets/icons/Battery-Mid.svg";
        if (pct >= 0.10)
            return Quickshell.shellDir + "/assets/icons/Battery-Low.svg";
        return Quickshell.shellDir + "/assets/icons/Battery-Critical.svg";
    }

    button: IconTextButton {
        iconSource: root.getBatteryIcon(UPower.displayDevice?.percentage ?? 1, UPower.displayDevice?.state ?? UPowerDeviceState.Unknown)
        iconPosition: IconTextButton.IconPosition.TextBeforeIcon
        text: Math.round((UPower.displayDevice?.percentage ?? 1) * 100) + "%"
        buttonStyle: Button.Style.Normal
    }

    // Throttled scroll navigation across stack
    property bool sysInfoCooldown: false

    Timer {
        id: sysInfoCooldownTimer
        interval: 150
        onTriggered: root.sysInfoCooldown = false
    }

    onScrolled: wheel => {
        if (root.sysInfoCooldown)
            return;
        let dy = wheel.angleDelta?.y ?? 0;
        if (dy === 0)
            return;
        if (dy > 0) {
            sysStack.previous();
        } else {
            sysStack.next();
        }
        root.sysInfoCooldown = true;
        sysInfoCooldownTimer.restart();
    }

    Stack {
        id: sysStack
        wrap: true

        IconTextButton {
            iconSource: Quickshell.shellDir + "/assets/icons/Cpu.svg"
            text: "CPU: " + SystemStatsService.cpuUsage + "% | " + SystemStatsService.cpuTemp + "°C"
            buttonStyle: Button.Style.Normal
            onClicked: sysStack.next()
        }

        IconTextButton {
            iconSource: Quickshell.shellDir + "/assets/icons/Screen.svg"
            text: "GPU: " + SystemStatsService.gpuUsage + "% | " + SystemStatsService.gpuTemp + "°C"
            buttonStyle: Button.Style.Normal
            onClicked: sysStack.next()
        }

        IconTextButton {
            iconSource: Quickshell.shellDir + "/assets/icons/Ram.svg"
            text: "RAM: " + SystemStatsService.ramUsage + "%"
            buttonStyle: Button.Style.Normal
            onClicked: sysStack.next()
        }
    }
}
