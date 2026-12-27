// core/LockService.qml
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import "."

Singleton {
    id: root

    property bool locked: false
    // "confirm" | "scanning" | "password" | "success" | "failed"
    property string state: "confirm"
    property string statusMessage: "Click lock for Face ID or enter password"
    property int attempts: 0
    property string pendingPassword: ""

    readonly property string username: Quickshell.env("USER") || "ss-pro"
    readonly property bool isBusy: pam.active && state === "scanning"

    PamContext {
        id: pam
        config: "quicklock"
        user: root.username

        onPamMessage: {
            if (pam.message && pam.message.length > 0) {
                root.statusMessage = pam.message;
            }
            if (pam.responseRequired) {
                if (root.pendingPassword.length > 0) {
                    let pwd = root.pendingPassword;
                    root.pendingPassword = "";
                    root.statusMessage = "Verifying...";
                    pam.respond(pwd);
                } else {
                    root.state = "password";
                    if (!pam.message) {
                        root.statusMessage = "Enter password";
                    }
                }
            }
        }

        onCompleted: result => {
            root.pendingPassword = "";
            if (result === PamResult.Success) {
                root.attempts = 0;
                root.state = "success";
                root.statusMessage = "Unlocked";
                unlockDelayTimer.restart();
            } else {
                root.attempts += 1;
                root.state = "failed";
                root.statusMessage = pam.message || "Authentication failed";
                retryResetTimer.restart();
            }
        }

        onError: err => {
            root.pendingPassword = "";
            root.state = "failed";
            root.statusMessage = "PAM error: " + PamError.toString(err);
            retryResetTimer.restart();
        }
    }

    Timer {
        id: unlockDelayTimer
        interval: 620
        repeat: false
        onTriggered: {
            root.locked = false;
            root.state = "confirm";
            root.statusMessage = "Click lock for Face ID or enter password";
        }
    }

    Timer {
        id: retryResetTimer
        interval: 1400
        repeat: false
        onTriggered: {
            if (root.locked && root.state === "failed") {
                root.state = "confirm";
                root.statusMessage = "Click lock for Face ID or enter password";
            }
        }
    }

    function lock() {
        if (root.locked)
            return;
        unlockDelayTimer.stop();
        retryResetTimer.stop();
        if (pam.active) {
            pam.abort();
        }
        WallpaperService.refresh();
        root.attempts = 0;
        root.pendingPassword = "";
        root.state = "confirm";
        root.statusMessage = "Click lock for Face ID or enter password";
        root.locked = true;
    }

    function startFaceScan() {
        if (!root.locked || root.state === "success")
            return;
        retryResetTimer.stop();
        root.pendingPassword = "";
        if (pam.active) {
            pam.abort();
        }
        root.state = "scanning";
        root.statusMessage = "Scanning face...";
        pam.start();
    }

    function submitPassword(password) {
        if (!root.locked || !password || root.state === "success")
            return;
        retryResetTimer.stop();
        if (pam.active && pam.responseRequired) {
            root.statusMessage = "Verifying...";
            pam.respond(password);
        } else {
            root.pendingPassword = password;
            if (!pam.active) {
                root.state = "scanning";
                root.statusMessage = "Authenticating...";
                pam.start();
            }
        }
    }

    IpcHandler {
        target: "lock"
        function lock(): void {
            root.lock();
        }
        function isLocked(): bool {
            return root.locked;
        }
    }
}
