pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

Flickable {
    id: root

    property var chips: []

    signal removed(string key)

    height: visible ? Math.min(flow.implicitHeight, 112) + 12 : 0
    visible: chips.length > 0
    contentHeight: flow.implicitHeight + 12
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    onContentHeightChanged: contentY = Math.max(0, contentHeight - height)

    Flow {
        id: flow
        x: 16
        y: 4
        width: root.width - 32
        spacing: 8

        Repeater {
            model: root.chips

            Rectangle {
                id: chip

                required property var modelData

                objectName: "formChip_" + modelData.key
                width: Math.min(flow.width, label.implicitWidth + 72)
                height: 32
                radius: 16
                color: MD.Token.color.secondary_container

                PeerAvatar {
                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    size: 24
                    uri: chip.modelData.avatar ?? ""
                    initials: (chip.modelData.initials ?? "").substring(0, 1)
                    colorIndex: chip.modelData.colorIndex ?? 0
                }

                MD.Text {
                    id: label
                    x: 36
                    width: chip.width - 72
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.modelData.title ?? ""
                    typescale: MD.Token.typescale.label_large
                    color: MD.Token.color.on_secondary_container
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }

                MD.Icon {
                    x: chip.width - width - 8
                    anchors.verticalCenter: parent.verticalCenter
                    name: MD.Token.icon.close
                    size: 18
                    color: MD.Token.color.on_secondary_container
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    onClicked: root.removed(chip.modelData.key)
                }
            }
        }
    }
}
