import QtQuick
import "PlayerColor.js" as PlayerColor

Item {
    id: root

    property string iconStroke
    property string iconFill
    property string altStroke
    property string altFill
    property real iconSize: 24
    property string text
    property real textSize: 15
    property string badgeText
    property real factor: 1
    property real targetWidth: 48
    property real baseHeight: 48
    property real radiusLeft: 24
    property real radiusRight: radiusLeft
    property bool altOn: false
    property bool activeOn: false
    property bool badgeOn: false
    property color backgroundColor: "transparent"
    property color foregroundColor: "black"
    property color activeBackgroundColor: backgroundColor
    property color activeForegroundColor: foregroundColor
    property color badgeBackground: "black"
    property color badgeForeground: "white"
    readonly property alias pressed: area.pressed
    readonly property bool hasAlt: altStroke.length > 0 || altFill.length > 0
    readonly property real springWidth: widthSpring.value

    property bool holdable: false

    signal clicked()
    signal held()

    width: Math.max(1, Math.round(widthSpring.value * factor))
    height: Math.max(1, Math.round(baseHeight * factor))

    PlayerSpring { id: widthSpring; stiffness: 700; dampingRatio: 1; epsilon: 0.5 }
    PlayerSpring { id: leftSpring; stiffness: 520; dampingRatio: 0.55; epsilon: 0.3 }
    PlayerSpring { id: rightSpring; stiffness: 520; dampingRatio: 0.55; epsilon: 0.3 }
    PlayerSpring { id: altSpring; stiffness: 520; dampingRatio: 0.6; epsilon: 0.002 }
    PlayerSpring { id: activeSpring; stiffness: 600; dampingRatio: 1; epsilon: 0.002 }
    PlayerSpring { id: badgeSpring; stiffness: 600; dampingRatio: 1; epsilon: 0.002 }

    property bool ready: false

    function drive(spring, value) {
        if (ready)
            spring.animateTo(value)
        else
            spring.snap(value)
    }

    onTargetWidthChanged: drive(widthSpring, targetWidth)
    onRadiusLeftChanged: drive(leftSpring, radiusLeft)
    onRadiusRightChanged: drive(rightSpring, radiusRight)
    onAltOnChanged: drive(altSpring, altOn ? 1 : 0)
    onActiveOnChanged: drive(activeSpring, activeOn ? 1 : 0)
    onBadgeOnChanged: drive(badgeSpring, badgeOn ? 1 : 0)

    Component.onCompleted: {
        widthSpring.snap(targetWidth)
        leftSpring.snap(radiusLeft)
        rightSpring.snap(radiusRight)
        altSpring.snap(altOn ? 1 : 0)
        activeSpring.snap(activeOn ? 1 : 0)
        badgeSpring.snap(badgeOn ? 1 : 0)
        ready = true
    }

    readonly property real activeProgress: Math.max(0, Math.min(1, activeSpring.value))
    readonly property color currentBackground: PlayerColor.mix(backgroundColor, activeBackgroundColor, activeProgress)
    readonly property color currentForeground: PlayerColor.mix(foregroundColor, activeForegroundColor, activeProgress)
    readonly property real halfSide: Math.min(width, height) / 2
    readonly property real cornerLeft: Math.max(0, Math.min(halfSide, leftSpring.value * factor))
    readonly property real cornerRight: Math.max(0, Math.min(halfSide, rightSpring.value * factor))

    Rectangle {
        anchors.fill: parent
        visible: root.currentBackground.a > 0
        color: root.currentBackground
        topLeftRadius: root.cornerLeft
        bottomLeftRadius: root.cornerLeft
        topRightRadius: root.cornerRight
        bottomRightRadius: root.cornerRight
    }

    Text {
        id: label
        visible: root.text.length > 0
        text: root.text
        color: root.currentForeground
        font.family: "Roboto"
        font.weight: Font.Medium
        font.pixelSize: root.textSize
        font.features: { "tnum": 1 }
        anchors.verticalCenter: parent.verticalCenter
        x: root.iconCenterX + root.iconSize / 2 + 8
    }

    readonly property real contentWidth: text.length > 0 ? iconSize + 8 + label.implicitWidth : 0
    readonly property real iconCenterX: text.length > 0 ? (width - contentWidth) / 2 + iconSize / 2 : width / 2

    PlayerIcon {
        id: icon
        size: root.iconSize
        x: root.iconCenterX - width / 2
        y: (root.height - height) / 2
        strokePath: root.iconStroke
        fillPath: root.iconFill
        color: root.currentForeground
        opacity: root.hasAlt ? Math.max(0, Math.min(1, 1 - altSpring.value)) : 1
        scale: (root.hasAlt ? 1 - 0.4 * altSpring.value : 1) * root.factor
        visible: opacity > 0
    }

    PlayerIcon {
        visible: root.hasAlt && opacity > 0
        size: root.iconSize
        x: root.iconCenterX - width / 2
        y: (root.height - height) / 2
        strokePath: root.altStroke
        fillPath: root.altFill
        color: root.currentForeground
        opacity: Math.max(0, Math.min(1, altSpring.value))
        scale: (0.6 + 0.4 * altSpring.value) * root.factor
    }

    Item {
        id: badge
        readonly property real progress: Math.max(0, Math.min(1, badgeSpring.value))
        readonly property real halfWidth: Math.max(7.5, badgeLabel.implicitWidth / 2 + 4)
        visible: progress > 0 && root.badgeText.length > 0
        x: root.width - 3 - 2 * halfWidth
        y: 3
        width: 2 * halfWidth
        height: 15
        scale: 0.6 + 0.4 * progress
        opacity: progress

        Rectangle {
            anchors.fill: parent
            radius: 7.5
            color: root.badgeBackground
        }

        Text {
            id: badgeLabel
            anchors.centerIn: parent
            text: root.badgeText
            color: root.badgeForeground
            font.family: "Roboto"
            font.weight: Font.Medium
            font.pixelSize: 10
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: root.clicked()
        onPressAndHold: function(mouse) {
            mouse.accepted = root.holdable
            if (root.holdable)
                root.held()
        }
    }
}
