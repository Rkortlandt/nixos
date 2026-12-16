// modules/LockScreen.qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "lockscreen"

Scope {
    id: root

    WlSessionLock {
        id: sessionLock
        locked: LockService.locked

        WlSessionLockSurface {
            color: "#09090b"

            LockSurfaceContent {
                isPrimary: {
                    let screens = Quickshell.screens;
                    if (!screens || screens.length === 0)
                        return true;
                    // Prefer built-in display eDP-1 if present, else first screen
                    for (let i = 0; i < screens.length; i++) {
                        if (screens[i].name === "eDP-1") {
                            return screen === screens[i];
                        }
                    }
                    return screen === screens[0];
                }
            }
        }
    }
}
