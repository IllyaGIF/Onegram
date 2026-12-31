import QtQuick
import Qcm.Material as MD

Item {
    id: root

    property string title
    property string subtitle
    property bool shown: false

    signal clicked

    objectName: "unreadOnlyPanel"

    implicitHeight: shown ? 48 : 0
    visible: implicitHeight > 0
    clip: true

    Behavior on implicitHeight {
        NumberAnimation {
            duration: MD.Token.duration.medium1
            easing: MD.Token.easing.emphasized_decelerate
        }
    }

    Item {
        width: parent.width
        height: 48
        opacity: area.pressed ? 0.6 : 1

        RowIcon {
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: MD.Token.icon.mark_chat_unread
            color: MD.Token.color.on_surface
        }

        Column {
            anchors.centerIn: parent
            width: parent.width - 112

            MD.Text {
                width: parent.width
                text: root.title
                typescale: MD.Token.typescale.label_large
                color: MD.Token.color.on_surface
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }

            MD.Text {
                width: parent.width
                text: root.subtitle
                typescale: MD.Token.typescale.body_small
                color: MD.Token.color.on_surface_variant
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
