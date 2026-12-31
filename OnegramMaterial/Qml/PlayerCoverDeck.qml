import QtQuick

Item {
    id: root

    property string source
    property real radius: 28
    property color placeholderColor: "gray"
    property color noteColor: "black"
    property color shadowColor: "black"
    property color holeColor: "white"
    property bool framed: true
    property bool disc: false
    property bool spinning: false
    property bool swipeEnabled: true
    property int trackGeneration: 0
    property bool active: false
    property bool playing: true
    property real travel: width

    signal nextRequested()
    signal previousRequested()

    readonly property real dragThreshold: 8
    readonly property real commitDistance: 70
    readonly property real tiltDistance: 40
    readonly property var emphasizedCurve: [0.2, 0, 0, 1, 1, 1]
    readonly property var accelerateCurve: [0.42, 0, 1, 1, 1, 1]

    property real offset: 0
    property real tilt: 0
    property real fade: 1
    property int direction: 0
    property bool leaving: false
    property bool trackArrived: false
    property bool coverArrived: false

    onActiveChanged: {
        if (!active)
            settle()
    }

    onFramedChanged: settle()

    onTrackGenerationChanged: {
        if (direction === 0)
            return
        trackArrived = true
        coverArrived = false
    }

    onSourceChanged: {
        if (direction === 0 || !trackArrived)
            return
        coverArrived = true
        deliverWhenReady()
    }

    function settle() {
        motion.stop()
        patience.stop()
        direction = 0
        leaving = false
        offset = 0
        tilt = 0
        fade = 1
    }

    function move(toOffset, toTilt, toFade, duration, emphasized) {
        motion.stop()
        motion.toOffset = toOffset
        motion.toTilt = toTilt
        motion.toFade = toFade
        motion.duration = duration
        motion.emphasized = emphasized
        motion.start()
    }

    function drag(distance) {
        offset = distance
        tilt = disc ? 0 : distance / tiltDistance
        fade = 1 - Math.min(Math.abs(distance) / 420, 0.4)
    }

    function finishDrag(distance) {
        if (Math.abs(distance) < commitDistance) {
            move(0, 0, 1, 450, true)
            return
        }
        direction = distance < 0 ? -1 : 1
        leaving = true
        trackArrived = false
        coverArrived = false
        move(direction * travel, disc ? 0 : direction * travel / tiltDistance / 4, 0, 180, false)
    }

    function requestTrack() {
        leaving = false
        patience.restart()
        if (direction < 0)
            nextRequested()
        else
            previousRequested()
    }

    function deliverWhenReady() {
        if (direction !== 0 && !leaving && trackArrived && coverArrived && cover.settled)
            deliver()
    }

    function deliver() {
        patience.stop()
        offset = -direction * travel * 0.35
        tilt = 0
        fade = 0
        direction = 0
        move(0, 0, 1, 450, true)
    }

    ParallelAnimation {
        id: motion

        property real toOffset: 0
        property real toTilt: 0
        property real toFade: 1
        property int duration: 0
        property bool emphasized: false
        readonly property var curve: emphasized ? root.emphasizedCurve : root.accelerateCurve

        NumberAnimation { target: root; property: "offset"; to: motion.toOffset; duration: motion.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: motion.curve }
        NumberAnimation { target: root; property: "tilt"; to: motion.toTilt; duration: motion.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: motion.curve }
        NumberAnimation { target: root; property: "fade"; to: motion.toFade; duration: motion.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: motion.curve }

        onFinished: {
            if (root.leaving)
                root.requestTrack()
        }
    }

    Timer {
        id: patience
        interval: 300
        onTriggered: root.deliver()
    }

    PlayerCover {
        id: cover
        x: root.offset
        width: root.width
        height: root.height
        radius: root.radius
        source: root.source
        placeholderColor: root.placeholderColor
        noteColor: root.noteColor
        shadowColor: root.shadowColor
        shadowVisible: root.framed
        holeColor: root.holeColor
        disc: root.disc
        spinning: root.spinning && root.playing && root.active
        rotation: root.tilt
        opacity: root.fade
        scale: root.playing || !root.framed ? 1 : 0.92
        onSettledChanged: root.deliverWhenReady()

        Behavior on scale {
            enabled: root.active
            NumberAnimation { duration: 450; easing.type: Easing.BezierSpline; easing.bezierCurve: root.emphasizedCurve }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.direction === 0 && root.framed && root.swipeEnabled

        property bool tracking: false
        property bool dragging: false
        property real originX: 0
        property real originY: 0

        onPressed: function(mouse) {
            tracking = true
            dragging = false
            originX = mouse.x
            originY = mouse.y
        }

        onPositionChanged: function(mouse) {
            if (!tracking)
                return
            var distanceX = Math.abs(mouse.x - originX)
            var distanceY = Math.abs(mouse.y - originY)
            if (!dragging) {
                if (distanceX > root.dragThreshold && distanceX > distanceY * 1.2) {
                    dragging = true
                    motion.stop()
                    originX = mouse.x
                } else {
                    if (distanceY > root.dragThreshold)
                        tracking = false
                    return
                }
            }
            root.drag(mouse.x - originX)
        }

        onReleased: function(mouse) {
            if (dragging)
                root.finishDrag(mouse.x - originX)
            tracking = false
            dragging = false
        }

        onCanceled: {
            if (dragging)
                root.finishDrag(0)
            tracking = false
            dragging = false
        }
    }
}
