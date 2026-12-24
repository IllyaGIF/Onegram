import QtQuick

QtObject {
    id: spring

    property real value: 0
    property real target: 0
    property real velocity: 0
    property real stiffness: 700
    property real dampingRatio: 1
    property real epsilon: 0.5
    property bool moving: false
    readonly property real damping: 2 * dampingRatio * Math.sqrt(stiffness)

    readonly property FrameAnimation driver: FrameAnimation {
        running: spring.moving
        onTriggered: spring.moving = spring.advance(frameTime)
    }

    function snap(newValue) {
        moving = false
        velocity = 0
        target = newValue
        value = newValue
    }

    function animateTo(newValue) {
        target = newValue
        moving = !settled()
    }

    function settled() {
        return Math.abs(value - target) < epsilon && Math.abs(velocity) < epsilon * 10
    }

    function advance(dt) {
        if (settled()) {
            velocity = 0
            value = target
            return false
        }
        var currentValue = value
        var currentVelocity = velocity
        var remaining = Math.min(dt > 0 ? dt : 0.016, 0.064)
        while (remaining > 0) {
            var h = Math.min(remaining, 0.008)
            var acceleration = -stiffness * (currentValue - target) - damping * currentVelocity
            currentVelocity += acceleration * h
            currentValue += currentVelocity * h
            remaining -= h
        }
        velocity = currentVelocity
        value = currentValue
        if (settled()) {
            velocity = 0
            value = target
            return false
        }
        return true
    }
}
