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

    readonly property bool hasImage: (frontActive ? front : back).status === Image.Ready
    property bool frontActive: true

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
        visible: root.hasImage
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
        visible: false
        layer.enabled: true
        layer.smooth: true

        Image {
            id: front
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            sourceSize: Qt.size(Math.ceil(root.width * Screen.devicePixelRatio), Math.ceil(root.height * Screen.devicePixelRatio))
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
            sourceSize: front.sourceSize
            opacity: root.frontActive ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 150 } }
            onStatusChanged: if (status === Image.Ready && root.frontActive && source.toString() === root.source) root.swap()
        }
    }

    Shape {
        anchors.fill: parent
        visible: root.hasImage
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
}
