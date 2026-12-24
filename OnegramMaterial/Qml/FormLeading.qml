pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

Item {
    id: root

    required property var cell
    required property var page

    readonly property bool selector: cell.trailing === "radio" || cell.trailing === "checkbox"
    readonly property bool present: selector || cell.avatarVisible || cell.image.length > 0 || cell.icon.length > 0
    readonly property bool destructive: cell.tone === "error"

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
        id: row
        spacing: 16

        Loader {
            anchors.verticalCenter: parent.verticalCenter
            active: root.selector
            visible: active
            sourceComponent: Item {
                width: 24
                height: 24

                MD.RadioIndicatorShape {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    visible: root.cell.trailing === "radio"
                    color: root.cell.on ? MD.Token.color.primary : MD.Token.color.on_surface_variant
                    outlineColor: color
                    focusWidth: 0
                    fillFactor: root.cell.on ? 1 : 0

                    Behavior on fillFactor {
                        NumberAnimation {
                            duration: MD.Token.duration.short3
                        }
                    }
                }

                MD.CheckShape {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    visible: root.cell.trailing === "checkbox"
                    checkState: root.cell.on ? Qt.Checked : Qt.Unchecked
                    color: MD.Token.color.on_primary
                    backgroundColor: root.cell.on ? MD.Token.color.primary : "transparent"
                    outlineColor: root.cell.on ? MD.Token.color.primary : MD.Token.color.on_surface_variant
                }
            }
        }

        Loader {
            anchors.verticalCenter: parent.verticalCenter
            active: root.cell.avatarVisible
            visible: active
            sourceComponent: PeerAvatar {
                size: 44
                uri: root.cell.avatar
                initials: root.cell.initials
                colorIndex: root.cell.colorIndex
                saved: root.cell.saved
            }
        }

        Loader {
            anchors.verticalCenter: parent.verticalCenter
            active: root.cell.image.length > 0 && !root.cell.avatarVisible
            visible: active
            sourceComponent: Image {
                width: 40
                height: 40
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                horizontalAlignment: Image.AlignHCenter
                verticalAlignment: Image.AlignVCenter
                source: MaterialImages.avatar(root.cell.image)
            }
        }

        Loader {
            anchors.verticalCenter: parent.verticalCenter
            active: root.cell.icon.length > 0 && root.cell.image.length === 0 && !root.cell.avatarVisible
            visible: active
            sourceComponent: Rectangle {
                width: 40
                height: 40
                radius: 20
                color: root.destructive ? MD.Token.color.error_container : MD.Token.color.secondary_container

                RowIcon {
                    anchors.centerIn: parent
                    text: MD.Token.icon[root.cell.icon] ?? ""
                    size: 22
                    color: root.destructive ? MD.Token.color.on_error_container : MD.Token.color.on_secondary_container
                }
            }
        }
    }
}
