import QtQuick
import Qcm.Material as MD

MD.ItemDelegate {
    id: root

    property MD.corners corners: MD.Util.corners(0)
    property color containerColor: "transparent"

    implicitWidth: implicitContentWidth + leftPadding + rightPadding
    implicitHeight: implicitContentHeight + topPadding + bottomPadding
    padding: 0
    spacing: 0

    background: MD.Rectangle {
        corners: root.corners
        color: root.containerColor

        MD.Ripple {
            anchors.fill: parent
            corners: root.corners
            interactionSource: root.interactionSource
            color: MD.Token.color.on_surface
        }
    }
}
