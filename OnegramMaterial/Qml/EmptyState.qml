import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

ColumnLayout {
    id: root

    property string icon
    property string title
    property string subtitle

    spacing: 12

    Rectangle {
        Layout.alignment: Qt.AlignHCenter
        width: 96
        height: 96
        radius: 48
        color: MD.Token.color.secondary_container

        MD.Icon {
            anchors.centerIn: parent
            name: root.icon
            size: 48
            color: MD.Token.color.on_secondary_container
        }
    }

    MD.Text {
        Layout.fillWidth: true
        text: root.title
        typescale: MD.Token.typescale.title_large
        color: MD.Token.color.on_surface
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        maximumLineCount: 2
    }

    MD.Text {
        Layout.fillWidth: true
        visible: root.subtitle.length > 0
        text: root.subtitle
        typescale: MD.Token.typescale.body_medium
        color: MD.Token.color.on_surface_variant
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        maximumLineCount: 3
    }
}
