pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: root

    required property var cell
    required property var page

    readonly property int count: cell.actions.length
    readonly property int buttonHeight: page.compact ? 48 : 56

    implicitHeight: grid.implicitHeight

    GridLayout {
        id: grid
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        columns: Math.max(1, root.count > 5 ? Math.ceil(root.count / 2) : root.count)
        columnSpacing: 8
        rowSpacing: 12
        uniformCellWidths: true

        Repeater {
            model: root.cell.actions

            Column {
                id: action

                required property var modelData
                required property int index
                readonly property bool destructive: modelData.destructive ?? false
                readonly property bool leading: index === 0 && !destructive
                readonly property color containerColor: destructive ? MD.Token.color.error_container : (leading ? MD.Token.color.primary : MD.Token.color.surface_container_high)
                readonly property color contentColor: destructive ? MD.Token.color.on_error_container : (leading ? MD.Token.color.on_primary : MD.Token.color.on_surface)

                objectName: "formAction_" + modelData.key
                Layout.fillWidth: true
                spacing: 6

                TouchRow {
                    width: parent.width
                    height: root.buttonHeight
                    corners: MD.Util.corners(action.leading ? height / 2 : 20)
                    containerColor: action.containerColor
                    onClicked: root.page.activate(root.cell, "action", { "action": action.modelData.key })

                    contentItem: Item {
                        RowIcon {
                            anchors.centerIn: parent
                            text: MD.Token.icon[action.modelData.icon] ?? MD.Token.icon.more_horiz
                            fill: true
                            size: 24
                            color: action.contentColor
                        }
                    }
                }

                MD.Text {
                    width: parent.width
                    text: action.modelData.title ?? ""
                    typescale: MD.Token.typescale.label_medium
                    color: action.destructive ? MD.Token.color.error : MD.Token.color.on_surface_variant
                    horizontalAlignment: Text.AlignHCenter
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
            }
        }
    }
}
