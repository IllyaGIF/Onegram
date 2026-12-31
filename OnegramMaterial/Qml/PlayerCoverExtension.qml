import QtQuick
import QtQuick.Effects
import "PlayerColor.js" as PlayerColor

Item {
    id: root

    property string cover
    property real coverHeight: 0
    property color shadeColor: "black"

    readonly property real below: Math.max(0, height - coverHeight)
    readonly property real mirrored: Math.max(1, Math.min(below, coverHeight / 2))
    readonly property real fadeHeight: Math.min(coverHeight * 0.22, 120)
    readonly property bool ready: reflection.ready

    Item {
        id: seam
        y: root.coverHeight - root.fadeHeight
        width: root.width
        height: root.fadeHeight
        clip: true
        visible: false
        layer.enabled: true

        PlayerBackdrop {
            y: root.fadeHeight - root.coverHeight
            width: root.width
            height: root.coverHeight
            cover: root.cover
        }
    }

    Rectangle {
        id: seamMask
        anchors.fill: seam
        visible: false
        layer.enabled: true
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: "black" }
        }
    }

    MultiEffect {
        anchors.fill: seam
        visible: root.ready
        source: seam
        maskEnabled: true
        maskSource: seamMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
        autoPaddingEnabled: false
    }

    Item {
        y: root.coverHeight
        width: root.width
        height: root.below
        clip: true
        visible: root.ready

        PlayerBackdrop {
            id: reflection
            width: root.width
            height: root.coverHeight
            cover: root.cover
            mirrorVertically: true
            transform: Scale { yScale: root.below / root.mirrored }
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: PlayerColor.alpha(root.shadeColor, 0) }
                GradientStop { position: 0.33; color: PlayerColor.alpha(root.shadeColor, 0.3) }
                GradientStop { position: 0.66; color: PlayerColor.alpha(root.shadeColor, 0.65) }
                GradientStop { position: 1; color: PlayerColor.alpha(root.shadeColor, 0.8) }
            }
        }
    }
}
