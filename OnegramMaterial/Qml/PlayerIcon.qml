import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property string strokePath
    property string fillPath
    property real size: 24
    property color color: "black"

    implicitWidth: size
    implicitHeight: size

    Shape {
        width: 24
        height: 24
        anchors.centerIn: parent
        scale: root.size / 24
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.fillPath.length > 0 ? root.color : "transparent"
            strokeColor: "transparent"
            strokeWidth: -1
            PathSvg { path: root.fillPath }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.strokePath.length > 0 ? root.color : "transparent"
            strokeWidth: 2
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.strokePath }
        }
    }
}
