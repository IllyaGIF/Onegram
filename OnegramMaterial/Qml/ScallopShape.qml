import QtQuick
import QtQuick.Shapes

Shape {
    id: root

    property color color: "transparent"
    property Item fill: null
    property int petals: 9
    property real depth: 0.07
    property real angle: 0

    readonly property var outline: {
        const radius = Math.min(width, height) / 2;
        const points = [];
        for (let step = 0; step <= 180; ++step) {
            const angle = Math.PI * 2 * step / 180 - Math.PI / 2;
            const distance = radius * (1 - depth / 2 * (1 - Math.cos(angle * petals)));
            points.push(Qt.point(width / 2 + distance * Math.cos(angle), height / 2 + distance * Math.sin(angle)));
        }
        return points;
    }

    readonly property matrix4x4 counterRotation: {
        const matrix = Qt.matrix4x4();
        if (fill === null)
            return matrix;
        matrix.translate(Qt.vector3d(width / 2, height / 2, 0));
        matrix.rotate(-angle, Qt.vector3d(0, 0, 1));
        matrix.translate(Qt.vector3d(-width / 2, -height / 2, 0));
        return matrix;
    }

    rotation: angle
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeWidth: -1
        strokeColor: "transparent"
        fillColor: root.color
        fillItem: root.fill
        fillTransform: root.counterRotation

        PathPolyline {
            path: root.outline
        }
    }
}
