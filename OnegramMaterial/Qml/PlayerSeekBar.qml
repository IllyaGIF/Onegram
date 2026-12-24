import QtQuick

Item {
    id: root

    property real progress: 0
    property bool playing: false
    property bool wavy: true
    property color activeColor: "black"
    property color inactiveColor: "gray"
    property real maxAmplitude: 4

    property bool dragging: false
    property real dragProgress: 0
    readonly property real displayProgress: dragging ? dragProgress : progress

    signal seekStarted()
    signal seekMoved(real value)
    signal seekEnded(real value, bool commit)

    implicitHeight: 40

    property real amplitude: 0
    property real phase: 0
    readonly property real targetAmplitude: playing && wavy ? maxAmplitude : 0
    readonly property real wavelength: 34
    readonly property real tau: 2 * Math.PI

    readonly property real edgeLeft: 3
    readonly property real edgeRight: width - 3
    readonly property real thumbWidth: dragging ? 3 : 5
    readonly property real thumbX: edgeLeft + displayProgress * (edgeRight - edgeLeft)
    readonly property real gapWidth: 6
    readonly property real waveEnd: thumbX - gapWidth - thumbWidth / 2
    readonly property real stopX: edgeRight - 1
    readonly property real restX: Math.min(stopX, thumbX + thumbWidth / 2 + gapWidth)
    readonly property real centerY: height / 2

    function waveY(x) {
        return centerY + amplitude * Math.sin(tau * x / wavelength + phase)
    }

    function progressAt(x) {
        var span = edgeRight - edgeLeft
        if (span <= 0)
            return 0
        return Math.max(0, Math.min(1, (x - edgeLeft) / span))
    }

    FrameAnimation {
        running: root.visible && root.Window.visibility !== Window.Hidden && (root.amplitude > 0 || root.amplitude !== root.targetAmplitude)
        onTriggered: {
            var dt = Math.min(0.05, frameTime > 0 ? frameTime : 0.016)
            var next = root.amplitude + (root.targetAmplitude - root.amplitude) * (1 - Math.pow(0.85, dt / 0.04))
            if (Math.abs(next - root.targetAmplitude) < 0.05)
                next = root.targetAmplitude
            root.amplitude = next
            if (next > 0)
                root.phase = (root.phase + 6 * dt) % root.tau
        }
    }

    WavyLine {
        anchors.fill: parent
        visible: root.waveEnd > root.edgeLeft
        color: root.activeColor
        strokeWidth: 4
        amplitude: root.amplitude
        wavelength: root.wavelength
        phase: root.phase
        step: 2
        startX: root.edgeLeft
        endX: root.waveEnd
    }

    Rectangle {
        visible: root.waveEnd > root.edgeLeft
        width: 4
        height: 4
        radius: 2
        color: root.activeColor
        x: root.edgeLeft - 2
        y: root.waveY(root.edgeLeft) - 2
    }

    Rectangle {
        visible: root.waveEnd > root.edgeLeft
        width: 4
        height: 4
        radius: 2
        color: root.activeColor
        x: root.waveEnd - 2
        y: root.waveY(root.waveEnd) - 2
    }

    Rectangle {
        visible: root.restX < root.stopX
        x: root.restX - 2
        width: root.stopX - root.restX + 4
        height: 4
        radius: 2
        y: root.centerY - 2
        color: root.inactiveColor
    }

    Rectangle {
        width: 4
        height: 4
        radius: 2
        x: root.stopX - 2
        y: root.centerY - 2
        color: root.activeColor
    }

    Rectangle {
        x: root.thumbX - root.thumbWidth / 2
        y: root.centerY - 14
        width: root.thumbWidth
        height: 28
        radius: 1.5
        color: root.activeColor
    }

    MouseArea {
        anchors.fill: parent
        preventStealing: true
        onPressed: function(mouse) {
            root.dragging = true
            root.dragProgress = root.progressAt(mouse.x)
            root.seekStarted()
            root.seekMoved(root.dragProgress)
        }
        onPositionChanged: function(mouse) {
            if (!root.dragging)
                return
            root.dragProgress = root.progressAt(mouse.x)
            root.seekMoved(root.dragProgress)
        }
        onReleased: {
            if (!root.dragging)
                return
            root.dragging = false
            root.seekEnded(root.dragProgress, true)
        }
        onCanceled: {
            if (!root.dragging)
                return
            root.dragging = false
            root.seekEnded(root.progress, false)
        }
    }
}
