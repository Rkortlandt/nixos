// core/FaceIdIndicator.qml
import QtQuick
import "."

Item {
    id: root

    // "idle" | "confirm" | "scanning" | "password" | "success" | "failed"
    property string state: "confirm"
    property real size: 36
    property color idleColor: Theme.normalText
    property color scanColor: "#38bdf8"
    property color successColor: Theme.accentBg
    property color failColor: "#ef4444"

    implicitWidth: size
    implicitHeight: size
    width: implicitWidth
    height: implicitHeight

    // Animation drivers
    property real scanProgress: 0.0
    property real breathe: 0.0
    property real unlockProgress: 0.0
    property real shakeOffset: 0.0

    readonly property color activeColor: {
        if (root.state === "success")
            return root.successColor;
        if (root.state === "failed")
            return root.failColor;
        if (root.state === "scanning")
            return root.scanColor;
        if (root.state === "confirm")
            return Theme.accentBorder;
        return root.idleColor;
    }

    onStateChanged: {
        if (state === "success") {
            unlockAnim.restart();
        } else {
            unlockProgress = 0.0;
        }
        if (state === "failed") {
            shakeAnim.restart();
        } else {
            shakeOffset = 0.0;
        }
        canvas.requestPaint();
    }

    onScanProgressChanged: canvas.requestPaint()
    onBreatheChanged: canvas.requestPaint()
    onUnlockProgressChanged: canvas.requestPaint()
    onActiveColorChanged: canvas.requestPaint()

    // Sweeping horizontal IR scan beam
    SequentialAnimation on scanProgress {
        running: root.state === "scanning"
        loops: Animation.Infinite
        NumberAnimation {
            from: 0.12
            to: 0.88
            duration: 900
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            from: 0.88
            to: 0.12
            duration: 900
            easing.type: Easing.InOutSine
        }
    }

    // Gentle bracket breathing while scanning or waiting for confirm
    SequentialAnimation on breathe {
        running: root.state === "scanning" || root.state === "confirm"
        loops: Animation.Infinite
        NumberAnimation {
            from: 0.0
            to: 1.0
            duration: 850
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            from: 1.0
            to: 0.0
            duration: 850
            easing.type: Easing.InOutSine
        }
    }

    // Unlock shackle lift + pop animation on success
    NumberAnimation {
        id: unlockAnim
        target: root
        property: "unlockProgress"
        from: 0.0
        to: 1.0
        duration: 420
        easing.type: Easing.OutBack
        easing.overshoot: 1.4
    }

    // Horizontal shake on failure
    SequentialAnimation {
        id: shakeAnim
        NumberAnimation { target: root; property: "shakeOffset"; to: -5; duration: 55; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "shakeOffset"; to: 5; duration: 75; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "shakeOffset"; to: -4; duration: 70; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "shakeOffset"; to: 3; duration: 65; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "shakeOffset"; to: 0; duration: 60; easing.type: Easing.OutQuad }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        x: root.shakeOffset
        antialiasing: true

        onPaint: {
            let ctx = getContext("2d");
            let w = width;
            let h = height;
            ctx.reset();
            ctx.clearRect(0, 0, w, h);

            let strokeW = Math.max(1.8, w * 0.065);
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.strokeStyle = root.activeColor;
            ctx.fillStyle = root.activeColor;
            ctx.lineWidth = strokeW;

            if (root.state === "scanning") {
                // Face ID corner viewfinder brackets + face contour + IR scan beam
                let inset = w * (0.14 - root.breathe * 0.03);
                let arm = w * 0.22;
                let r = w * 0.08;

                let drawCorner = function(cx, cy, dx, dy) {
                    ctx.beginPath();
                    ctx.moveTo(cx + dx * arm, cy);
                    ctx.lineTo(cx + dx * r, cy);
                    ctx.quadraticCurveTo(cx, cy, cx, cy + dy * r);
                    ctx.lineTo(cx, cy + dy * arm);
                    ctx.stroke();
                };

                drawCorner(inset, inset, 1, 1);
                drawCorner(w - inset, inset, -1, 1);
                drawCorner(inset, h - inset, 1, -1);
                drawCorner(w - inset, h - inset, -1, -1);

                // Minimal Face ID eyes, nose, smile
                let eyeY = h * 0.40;
                let eyeLen = h * 0.08;
                ctx.beginPath();
                ctx.moveTo(w * 0.38, eyeY - eyeLen * 0.5);
                ctx.lineTo(w * 0.38, eyeY + eyeLen * 0.5);
                ctx.moveTo(w * 0.62, eyeY - eyeLen * 0.5);
                ctx.lineTo(w * 0.62, eyeY + eyeLen * 0.5);
                // Nose
                ctx.moveTo(w * 0.50, h * 0.41);
                ctx.lineTo(w * 0.50, h * 0.54);
                ctx.lineTo(w * 0.46, h * 0.55);
                ctx.stroke();

                // Smile arc
                ctx.beginPath();
                ctx.arc(w * 0.50, h * 0.56, w * 0.13, 0.22 * Math.PI, 0.78 * Math.PI);
                ctx.stroke();

                // Sweeping IR scan beam with glow
                let beamY = h * root.scanProgress;
                let grad = ctx.createLinearGradient(inset, beamY, w - inset, beamY);
                grad.addColorStop(0.0, "rgba(56, 189, 248, 0.0)");
                grad.addColorStop(0.5, "rgba(56, 189, 248, 0.95)");
                grad.addColorStop(1.0, "rgba(56, 189, 248, 0.0)");
                ctx.strokeStyle = grad;
                ctx.lineWidth = Math.max(2.0, strokeW * 0.9);
                ctx.beginPath();
                ctx.moveTo(inset * 0.9, beamY);
                ctx.lineTo(w - inset * 0.9, beamY);
                ctx.stroke();
            } else {
                // Padlock (closed in confirm/idle/password/failed, animated open in success)
                let bodyW = w * 0.52;
                let bodyH = h * 0.38;
                let bodyX = (w - bodyW) * 0.5;
                let bodyY = h * 0.47;
                let bodyR = w * 0.10;

                // Subtle pulse ring when waiting for user click
                if (root.state === "confirm") {
                    ctx.save();
                    ctx.globalAlpha = 0.18 + root.breathe * 0.22;
                    ctx.lineWidth = Math.max(1.2, strokeW * 0.6);
                    ctx.beginPath();
                    ctx.arc(w * 0.5, h * 0.5, w * (0.43 + root.breathe * 0.04), 0, Math.PI * 2);
                    ctx.stroke();
                    ctx.restore();
                }

                // Shackle
                let shackleR = bodyW * 0.31;
                let shackleCx = w * 0.5;
                let shackleTopY = bodyY - shackleR * 0.55;
                let lift = root.state === "success" ? (root.unlockProgress * h * 0.10) : 0;
                let openShift = root.state === "success" ? (root.unlockProgress * bodyW * 0.28) : 0;

                ctx.save();
                ctx.beginPath();
                if (root.state === "success") {
                    // Open shackle: anchored on the right leg, lifted & swung open on the left
                    let cx = shackleCx + openShift * 0.5;
                    let topY = shackleTopY - lift;
                    ctx.moveTo(cx + shackleR, bodyY);
                    ctx.lineTo(cx + shackleR, topY);
                    ctx.arc(cx, topY, shackleR, 0, Math.PI, true);
                    ctx.lineTo(cx - shackleR, topY + shackleR * 0.35);
                } else {
                    // Closed shackle
                    ctx.moveTo(shackleCx - shackleR, bodyY);
                    ctx.lineTo(shackleCx - shackleR, shackleTopY);
                    ctx.arc(shackleCx, shackleTopY, shackleR, Math.PI, 0, false);
                    ctx.lineTo(shackleCx + shackleR, bodyY);
                }
                ctx.stroke();
                ctx.restore();

                // Lock body (rounded rect)
                ctx.beginPath();
                ctx.moveTo(bodyX + bodyR, bodyY);
                ctx.lineTo(bodyX + bodyW - bodyR, bodyY);
                ctx.quadraticCurveTo(bodyX + bodyW, bodyY, bodyX + bodyW, bodyY + bodyR);
                ctx.lineTo(bodyX + bodyW, bodyY + bodyH - bodyR);
                ctx.quadraticCurveTo(bodyX + bodyW, bodyY + bodyH, bodyX + bodyW - bodyR, bodyY + bodyH);
                ctx.lineTo(bodyX + bodyR, bodyY + bodyH);
                ctx.quadraticCurveTo(bodyX, bodyY + bodyH, bodyX, bodyY + bodyH - bodyR);
                ctx.lineTo(bodyX, bodyY + bodyR);
                ctx.quadraticCurveTo(bodyX, bodyY, bodyX + bodyR, bodyY);
                ctx.closePath();
                ctx.stroke();

                // Keyhole dot (or mini checkmark inside body on success)
                if (root.state === "success" && root.unlockProgress > 0.35) {
                    ctx.beginPath();
                    ctx.moveTo(w * 0.42, bodyY + bodyH * 0.52);
                    ctx.lineTo(w * 0.48, bodyY + bodyH * 0.68);
                    ctx.lineTo(w * 0.59, bodyY + bodyH * 0.36);
                    ctx.stroke();
                } else {
                    ctx.beginPath();
                    ctx.arc(w * 0.5, bodyY + bodyH * 0.48, Math.max(1.5, w * 0.055), 0, Math.PI * 2);
                    ctx.fill();
                }
            }
        }
    }
}
