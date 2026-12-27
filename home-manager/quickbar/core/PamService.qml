// core/PamService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import "."

Singleton {
    id: root

    // Unified OSD state: "idle" | "confirm" | "scanning" | "password" | "success" | "failed"
    property string state: "idle"
    property string title: ""
    property string statusText: ""
    property string inputPrompt: "Password"
    property bool responseVisible: false
    property bool isInteractive: false // true for Polkit requests, false for passive sudo/IR scans
    property bool isTestMode: false

    readonly property bool isActive: state !== "idle"
    readonly property var currentFlow: polkitAgent.flow

    signal authStateUpdated(string newState)

    // Native Quickshell Polkit Authentication Agent
    PolkitAgent {
        id: polkitAgent

        onAuthenticationRequestStarted: {
            dismissTimer.stop();
            passiveScanTimeoutTimer.stop();
            root.isTestMode = false;
            root.isInteractive = true;
            let f = polkitAgent.flow;
            root.title = (f && f.message && f.message.length > 0) ? f.message : "Authentication Required";
            if (f && f.isResponseRequired) {
                root.inputPrompt = f.inputPrompt || "Password";
                root.responseVisible = f.responseVisible;
                root.statusText = f.supplementaryMessage || "Enter password";
                root.state = "password";
            } else {
                root.inputPrompt = "Password";
                root.responseVisible = false;
                root.statusText = "Scanning face...";
                root.state = "scanning";
            }
            root.authStateUpdated(root.state);
        }

        onIsActiveChanged: {
            if (!polkitAgent.isActive && root.isInteractive && !root.isTestMode) {
                if (root.state !== "success" && root.state !== "failed") {
                    root.resetToIdle();
                }
            }
        }
    }

    Connections {
        target: polkitAgent.flow ?? null
        ignoreUnknownSignals: true

        function onSupplementaryMessageChanged() {
            let f = polkitAgent.flow;
            if (!f || !f.supplementaryMessage)
                return;
            root.statusText = f.supplementaryMessage;
            if (f.supplementaryIsError) {
                root.state = "failed";
                root.authStateUpdated(root.state);
            }
        }

        function onIsResponseRequiredChanged() {
            let f = polkitAgent.flow;
            if (!f)
                return;
            if (f.isResponseRequired) {
                root.inputPrompt = f.inputPrompt || "Password";
                root.responseVisible = f.responseVisible;
                root.statusText = f.supplementaryMessage || "Enter password";
                root.state = "password";
                root.authStateUpdated(root.state);
            }
        }

        function onAuthenticationSucceeded() {
            root.statusText = "Unlocked";
            root.state = "success";
            root.authStateUpdated(root.state);
            dismissTimer.interval = 1100;
            dismissTimer.restart();
        }

        function onAuthenticationFailed() {
            root.statusText = (polkitAgent.flow && polkitAgent.flow.supplementaryMessage) || "Authentication failed";
            root.state = "failed";
            root.authStateUpdated(root.state);
            dismissTimer.interval = 1800;
            dismissTimer.restart();
        }

        function onAuthenticationRequestCancelled() {
            root.resetToIdle();
        }
    }

    // Passive PAM / IR camera monitor (for sudo, etc.)
    Process {
        id: pamWatcherProc
        running: true
        command: [Quickshell.shellDir + "/core/.quickbar-helper", "pam"]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                let line = data.trim();
                if (!line)
                    return;
                let parts = line.split(" ");
                let ev = parts[0];
                let src = parts.length > 1 ? parts[1] : "pam";

                // Ignore passive events while LockScreen is locked or an interactive Polkit flow owns the OSD
                if (LockService.locked)
                    return;
                if (root.isInteractive)
                    return;

                if (ev === "SCANNING") {
                    dismissTimer.stop();
                    root.isTestMode = false;
                    root.title = src === "sudo" ? "sudo" : "Face ID";
                    root.statusText = "Scanning face...";
                    root.state = "scanning";
                    root.authStateUpdated(root.state);
                    passiveScanTimeoutTimer.restart();
                } else if (ev === "SUCCESS") {
                    passiveScanTimeoutTimer.stop();
                    root.statusText = "Unlocked";
                    root.state = "success";
                    root.authStateUpdated(root.state);
                    dismissTimer.interval = 1100;
                    dismissTimer.restart();
                } else if (ev === "FAILED") {
                    passiveScanTimeoutTimer.stop();
                    root.statusText = "Face not recognized";
                    root.state = "failed";
                    root.authStateUpdated(root.state);
                    dismissTimer.interval = 1500;
                    dismissTimer.restart();
                } else if (ev === "IDLE") {
                    passiveScanTimeoutTimer.stop();
                    if (root.state === "scanning") {
                        root.resetToIdle();
                    }
                }
            }
        }
    }

    Timer {
        id: dismissTimer
        interval: 1100
        repeat: false
        onTriggered: root.resetToIdle()
    }

    Timer {
        id: passiveScanTimeoutTimer
        interval: 12000
        repeat: false
        onTriggered: {
            if (!root.isInteractive && !root.isTestMode && root.state === "scanning") {
                root.resetToIdle();
            }
        }
    }

    Timer {
        id: testScanTimer
        interval: 1600
        repeat: false
        onTriggered: {
            if (root.isTestMode && root.state === "scanning") {
                root.statusText = "Unlocked";
                root.state = "success";
                root.authStateUpdated(root.state);
                dismissTimer.interval = 1100;
                dismissTimer.restart();
            }
        }
    }

    // Called when the user clicks the Lock button in AuthOsd
    function confirmAuth() {
        if (root.isTestMode) {
            root.statusText = "Scanning face...";
            root.state = "scanning";
            root.authStateUpdated(root.state);
            testScanTimer.restart();
            return;
        }
        let f = polkitAgent.flow;
        if (!f)
            return;
        root.statusText = "Scanning face...";
        root.state = "scanning";
        root.authStateUpdated(root.state);
        if (f.identities && f.identities.length > 0) {
            f.selectedIdentity = f.identities[0];
        }
    }

    function submitPassword(password) {
        if (root.isTestMode) {
            root.statusText = "Unlocked";
            root.state = "success";
            root.authStateUpdated(root.state);
            dismissTimer.interval = 1100;
            dismissTimer.restart();
            return;
        }
        let f = polkitAgent.flow;
        if (!f)
            return;
        root.statusText = "Verifying...";
        f.submit(password);
    }

    function cancelAuth() {
        dismissTimer.stop();
        testScanTimer.stop();
        if (!root.isTestMode && polkitAgent.flow) {
            polkitAgent.flow.cancelAuthenticationRequest();
        }
        root.resetToIdle();
    }

    function resetToIdle() {
        dismissTimer.stop();
        passiveScanTimeoutTimer.stop();
        testScanTimer.stop();
        root.isInteractive = false;
        root.isTestMode = false;
        root.title = "";
        root.statusText = "";
        root.state = "idle";
        root.authStateUpdated(root.state);
    }

    IpcHandler {
        target: "pam"
        function testConfirm(): void {
            dismissTimer.stop();
            root.isTestMode = true;
            root.isInteractive = true;
            root.title = "Authenticate to unlock Bitwarden";
            root.statusText = "Click lock to scan Face ID";
            root.state = "confirm";
            root.authStateUpdated(root.state);
        }
        function testScan(): void {
            dismissTimer.stop();
            root.isTestMode = true;
            root.isInteractive = false;
            root.title = "Face ID";
            root.statusText = "Scanning face...";
            root.state = "scanning";
            root.authStateUpdated(root.state);
            testScanTimer.restart();
        }
        function cancel(): void {
            root.cancelAuth();
        }
    }
}
