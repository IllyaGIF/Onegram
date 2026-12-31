import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "PlayerIcons.js" as Icons

Item {
    id: root

    property string source
    property real radius: 28
    property color placeholderColor: "gray"
    property color noteColor: "black"
    property color shadowColor: "black"
    property bool shadowVisible: true
    property bool disc: false
    property bool spinning: false
    property color holeColor: "white"
    readonly property bool rounded: radius > 0
    property real angle: 0

    onDiscChanged: angle = 0

    FrameAnimation {
        running: root.disc && root.spinning && root.visible && root.Window.visibility !== Window.Hidden
        onTriggered: root.angle = (root.angle + Math.min(0.1, frameTime) * 360 / 16) % 360
    }

    readonly property bool hasImage: (frontActive ? front : back).status === Image.Ready
    property bool frontActive: true
    readonly property bool settled: {
        var active = frontActive ? front : back
        return source.length === 0 || (active.status === Image.Ready && active.source.toString() === source)
    }

    onSourceChanged: {
        var incoming = frontActive ? back : front
        incoming.source = source
        if (source.length === 0 || incoming.status === Image.Ready)
            swap()
    }

    function swap() {
        frontActive = !frontActive
    }

    RectangularShadow {
        anchors.fill: parent
        visible: root.hasImage && root.shadowVisible
        radius: root.radius
        offset.y: 6
        blur: 24
        color: Qt.rgba(root.shadowColor.r, root.shadowColor.g, root.shadowColor.b, 0.3)
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.placeholderColor
        opacity: root.hasImage ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        PlayerIcon {
            anchors.centerIn: parent
            size: 120 * Math.min(1, Math.min(root.width, root.height) / 240)
            strokePath: Icons.note
            color: root.noteColor
        }
    }

    Item {
        id: content
        anchors.fill: parent
        visible: !root.rounded
        layer.enabled: true
        layer.smooth: true

        Image {
            id: front
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            opacity: root.frontActive ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
            onStatusChanged: if (status === Image.Ready && !root.frontActive && source.toString() === root.source) root.swap()
        }

        Image {
            id: back
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            opacity: root.frontActive ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 150 } }
            onStatusChanged: if (status === Image.Ready && root.frontActive && source.toString() === root.source) root.swap()
        }
    }

    Shape {
        anchors.fill: parent
        visible: root.hasImage && root.rounded
        rotation: root.angle
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillItem: content
            PathRectangle {
                width: root.width
                height: root.height
                radius: root.radius
            }
        }
    }

    Rectangle {
        anchors.centerIn: parent
        visible: root.disc && root.hasImage
        width: parent.width * 0.32 + border.width
        height: width
        radius: width / 2
        color: "transparent"
        border.width: Math.max(1, root.width * 0.012)
        border.color: Qt.rgba(0, 0, 0, 0.2)
    }

    Rectangle {
        anchors.centerIn: parent
        visible: root.disc && root.hasImage
        width: parent.width * 0.1
        height: width
        radius: width / 2
        color: root.holeColor
    }
}
