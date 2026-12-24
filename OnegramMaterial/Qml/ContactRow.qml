import QtQuick
import Qcm.Material as MD

TouchRow {
    id: root

    property var host
    required property string key
    required property string title
    required property string status
    required property bool online
    required property string avatar
    required property string initials
    required property int colorIndex

    leftPadding: 16
    rightPadding: 16

    onClicked: host.shell.trigger("openContact", { "key": root.key })

    contentItem: Item {
        implicitHeight: 56

        PeerAvatar {
            y: 7
            size: 42
            uri: root.avatar
            initials: root.initials
            colorIndex: root.colorIndex
            online: root.online
        }

        MD.Text {
            x: 56
            y: root.status.length > 0 ? 6 : 16
            width: parent.width - x
            text: root.title
            typescale: MD.Token.typescale.body_large
            color: MD.Token.color.on_surface
            maximumLineCount: 1
            wrapMode: Text.NoWrap
        }

        MD.Text {
            x: 56
            y: 30
            width: parent.width - x
            visible: root.status.length > 0
            text: root.status
            typescale: MD.Token.typescale.body_medium
            color: root.online ? MD.Token.color.primary : MD.Token.color.on_surface_variant
            maximumLineCount: 1
            wrapMode: Text.NoWrap
        }
    }
}
