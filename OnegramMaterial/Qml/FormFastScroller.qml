import QtQuick
import Qcm.Material as MD

Item {
    id: root

    required property ListView view
    property bool active: false

    readonly property real minimum: view.originY - view.topMargin
    readonly property real maximum: Math.max(minimum, view.originY + view.contentHeight + view.bottomMargin - view.height)
    readonly property real ratio: maximum > minimum ? Math.max(0, Math.min(1, (view.contentY - minimum) / (maximum - minimum))) : 0
    readonly property bool shown: view.moving || touch.pressed || lingering.running

    signal engaged

    function scrollTo(position) {
        const range = root.height - thumb.height;
        if (range <= 0)
            return;
        const target = Math.max(0, Math.min(1, (position - thumb.height / 2) / range));
        root.view.contentY = root.minimum + target * (root.maximum - root.minimum);
    }

    width: 24
    visible: active && view.contentHeight > view.height * 3
    opacity: shown ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: MD.Token.duration.short4
        }
    }

    Timer {
        id: lingering
        interval: 1200
    }

    Connections {
        target: root.view

        function onMovingChanged() {
            if (!root.view.moving)
                lingering.restart();
        }
    }

    Rectangle {
        id: thumb
        anchors.right: parent.right
        anchors.rightMargin: 4
        y: root.ratio * (root.height - height)
        width: touch.pressed ? 8 : 6
        height: 48
        radius: width / 2
        color: touch.pressed ? MD.Token.color.primary : MD.Token.color.outline
    }

    Rectangle {
        anchors.right: thumb.left
        anchors.rightMargin: 16
        y: Math.max(0, Math.min(root.height - height, thumb.y + (thumb.height - height) / 2))
        visible: touch.pressed && root.view.currentSection.length > 0
        width: 56
        height: 56
        radius: 28
        color: MD.Token.color.primary_container

        MD.Text {
            anchors.centerIn: parent
            text: root.view.currentSection
            typescale: MD.Token.typescale.headline_small
            color: MD.Token.color.on_primary_container
            wrapMode: Text.NoWrap
        }
    }

    MouseArea {
        id: touch
        anchors.fill: parent
        enabled: root.shown
        preventStealing: true
        onPressed: mouse => {
            root.engaged();
            root.scrollTo(mouse.y);
        }
        onPositionChanged: mouse => root.scrollTo(mouse.y)
        onReleased: lingering.restart()
        onCanceled: lingering.restart()
    }
}
