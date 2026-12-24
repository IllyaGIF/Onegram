import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

TouchRow {
    id: root

    property var host
    property var entry: ({})
    property bool first: true
    property bool last: true

    readonly property string entryKey: entry.key ?? ""
    readonly property string entryIcon: entry.icon ?? ""
    readonly property string entryValue: entry.value ?? ""
    readonly property bool destructive: entry.destructive ?? false

    objectName: "settingsRow_" + entryKey
    verticalPadding: 6
    leftPadding: 16
    rightPadding: 16
    corners: MD.Util.corners(first ? 24 : 4, first ? 24 : 4, last ? 24 : 4, last ? 24 : 4)
    containerColor: MD.Token.color.surface_container

    onClicked: host.shell.trigger("openSettingsItem", { "key": root.entryKey })

    contentItem: RowLayout {
        implicitHeight: 40
        spacing: 16

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            width: 36
            height: 36
            radius: 18
            color: root.destructive ? MD.Token.color.error_container : MD.Token.color.secondary_container

            RowIcon {
                anchors.centerIn: parent
                text: MD.Token.icon[root.entryIcon] ?? MD.Token.icon.settings
                size: 20
                color: root.destructive ? MD.Token.color.on_error_container : MD.Token.color.on_secondary_container
            }
        }

        MD.Text {
            Layout.fillWidth: true
            text: root.entry.title ?? ""
            typescale: MD.Token.typescale.body_large
            color: root.destructive ? MD.Token.color.error : MD.Token.color.on_surface
            maximumLineCount: 1
            wrapMode: Text.NoWrap
        }

        MD.Text {
            visible: root.entryValue.length > 0
            Layout.maximumWidth: root.width * 0.4
            text: root.entryValue
            typescale: MD.Token.typescale.body_medium
            color: MD.Token.color.on_surface_variant
            maximumLineCount: 1
            wrapMode: Text.NoWrap
        }

        RowIcon {
            text: MD.Token.icon.chevron_right
            size: 20
            color: MD.Token.color.on_surface_variant
        }
    }
}
