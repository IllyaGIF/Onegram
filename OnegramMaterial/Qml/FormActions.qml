pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: root

    required property var cell
    required property var page

    readonly property int count: cell.actions.length

    implicitHeight: grid.implicitHeight

    GridLayout {
        id: grid
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        columns: Math.max(1, root.count > 5 ? Math.ceil(root.count / 2) : root.count)
        columnSpacing: 8
        rowSpacing: 8
        uniformCellWidths: true

        Repeater {
            model: root.cell.actions

            TouchRow {
                id: action

                required property var modelData
                readonly property bool destructive: modelData.destructive ?? false
                readonly property color contentColor: destructive ? MD.Token.color.on_error_container : MD.Token.color.on_secondary_container

                objectName: "formAction_" + modelData.key
                Layout.fillWidth: true
                Layout.preferredHeight: 68
                leftPadding: 4
                rightPadding: 4
                verticalPadding: 10
                corners: MD.Util.corners(20)
                containerColor: destructive ? MD.Token.color.error_container : MD.Token.color.secondary_container
                onClicked: root.page.activate(root.cell, "action", { "action": modelData.key })

                contentItem: Column {
                    spacing: 4

                    RowIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: MD.Token.icon[action.modelData.icon] ?? MD.Token.icon.more_horiz
                        fill: true
                        size: 24
                        color: action.contentColor
                    }

                    MD.Text {
                        width: parent.width
                        text: action.modelData.title ?? ""
                        typescale: MD.Token.typescale.label_medium
                        color: action.contentColor
                        horizontalAlignment: Text.AlignHCenter
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
