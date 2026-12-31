import QtQuick
import Qcm.Material as MD

Rectangle {
    id: root

    property bool checked: false
    property bool locked: false

    readonly property real fillOpacity: enabled ? 1 : MD.Token.state.disabled_container
    readonly property real travel: width - height

    implicitWidth: 52
    implicitHeight: 32
    radius: height / 2
    color: MD.Util.transparent(!enabled ? MD.Token.color.on_surface : checked ? MD.Token.color.primary : MD.Token.color.surface_container_highest, fillOpacity)
    border.width: 2
    border.color: MD.Util.transparent(MD.Token.color.outline, fillOpacity)

    Behavior on color {
        ColorAnimation {
            duration: MD.Token.duration.short4
        }
    }

    MD.SpringMotion {
        id: position
        targetValue: root.checked ? 1 : 0
        spec: MD.Token.motion.spring.standard.fastSpatial
        enabled: root.visible && root.enabled
    }

    Rectangle {
        readonly property real restingSide: root.locked ? 24 : 16

        x: root.height / 2 + position.value * root.travel - width / 2
        y: (root.height - height) / 2
        width: restingSide + (24 - restingSide) * position.value
        height: width
        radius: width / 2
        opacity: root.enabled ? 1 : MD.Token.state.disabled_content
        color: root.checked ? MD.Token.color.on_primary : MD.Token.color.outline

        Behavior on color {
            ColorAnimation {
                duration: MD.Token.duration.short4
            }
        }

        Loader {
            anchors.centerIn: parent
            active: root.locked
            sourceComponent: RowIcon {
                text: MD.Token.icon.lock
                size: 16
                color: !root.enabled ? MD.Token.color.on_surface : root.checked ? MD.Token.color.on_primary_container : MD.Token.color.surface_container_highest
            }
        }
    }
}
