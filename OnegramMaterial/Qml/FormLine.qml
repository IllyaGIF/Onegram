pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: root

    required property var cell
    required property var page

    readonly property bool editing: page.editing
    readonly property bool switchRow: cell.trailing === "switch"
    readonly property bool interactive: cell.enabledRow && (cell.selectable || switchRow)

    function activate() {
        if (root.interactive)
            root.page.activate(root.cell, root.switchRow ? "toggle" : "select");
    }

    implicitHeight: Math.max(cell.subtitle.length > 0 || cell.avatarVisible ? 60 : 52, content.implicitHeight + 16)

    TouchRow {
        objectName: "formLine_" + root.cell.key
        anchors.fill: parent
        visible: root.interactive || root.cell.holdable
        corners: root.cell.corners
        longClickEnabled: root.cell.holdable
        contentItem: Item {}
        onClicked: root.activate()
        onLongClicked: root.page.activate(root.cell, "hold")
    }

    RowLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 16
        opacity: root.cell.enabledRow ? 1 : 0.38

        Loader {
            active: root.editing && root.cell.removable
            visible: active
            Layout.leftMargin: -8
            Layout.rightMargin: -8
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: MD.IconButton {
                icon.name: MD.Token.icon.remove_circle
                icon.color: MD.Token.color.error
                onClicked: root.page.activate(root.cell, "remove")
            }
        }

        FormLeading {
            Layout.alignment: Qt.AlignVCenter
            visible: present
            cell: root.cell
            page: root.page
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Loader {
                    active: root.cell.locked && !root.switchRow
                    visible: active
                    sourceComponent: RowIcon {
                        text: MD.Token.icon.lock
                        size: 16
                        color: MD.Token.color.primary
                    }
                }

                MD.Text {
                    Layout.fillWidth: true
                    Layout.maximumWidth: root.cell.verified ? Math.ceil(implicitWidth) : -1
                    text: root.cell.title
                    typescale: MD.Token.typescale.body_large
                    color: root.page.toneColor(root.cell.tone, MD.Token.color.on_surface)
                    maximumLineCount: root.cell.avatarVisible ? 1 : 2
                    wrapMode: root.cell.avatarVisible ? Text.NoWrap : Text.Wrap
                    elide: Text.ElideRight
                    horizontalAlignment: root.cell.centered ? Text.AlignHCenter : Text.AlignLeft
                }

                Loader {
                    active: root.cell.verified
                    visible: active
                    sourceComponent: RowIcon {
                        text: MD.Token.icon.verified
                        size: 18
                        color: MD.Token.color.primary
                    }
                }

                Item {
                    visible: root.cell.verified
                    Layout.fillWidth: true
                }
            }

            MD.Text {
                Layout.fillWidth: true
                visible: root.cell.subtitle.length > 0
                text: root.cell.subtitle
                typescale: MD.Token.typescale.body_medium
                color: root.page.toneColor(root.cell.subtitleTone, MD.Token.color.on_surface_variant)
                maximumLineCount: root.cell.avatarVisible ? 2 : 6
                wrapMode: Text.Wrap
                elide: Text.ElideRight
            }
        }

        MD.Text {
            visible: root.cell.value.length > 0
            Layout.alignment: Qt.AlignVCenter
            Layout.maximumWidth: root.width * 0.42
            text: root.cell.value
            typescale: MD.Token.typescale.body_medium
            color: root.page.toneColor(root.cell.valueTone, MD.Token.color.on_surface_variant)
            maximumLineCount: 1
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
        }

        Loader {
            active: root.cell.valueImage.length > 0
            visible: active
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            sourceComponent: Image {
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                source: MaterialImages.avatar(root.cell.valueImage)
            }
        }

        Loader {
            active: root.cell.badge.length > 0
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: UnreadBadge {
                size: 20
                forced: true
                label: root.cell.badge
            }
        }

        Loader {
            active: root.switchRow
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: MD.Switch {
                checked: root.cell.on
                enabled: root.cell.enabledRow
                icon.name: root.cell.locked ? MD.Token.icon.lock : ""

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.activate()
                }
            }
        }

        Loader {
            active: root.cell.trailing === "check" && root.cell.on
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: RowIcon {
                text: MD.Token.icon.check
                size: 24
                color: MD.Token.color.primary
            }
        }

        Loader {
            active: root.cell.trailing === "progress"
            visible: active
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            sourceComponent: MD.CircularIndicator {
                running: true
            }
        }

        Loader {
            active: root.cell.trailing === "button" && !root.editing
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: MD.Button {
                mdState.type: MD.Enum.BtFilledTonal
                text: root.cell.buttonTitle
                onClicked: root.page.activate(root.cell, "accessory")
            }
        }

        Loader {
            active: root.cell.trailing === "accessory" && !root.editing
            visible: active
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: -8
            sourceComponent: MD.IconButton {
                icon.name: MD.Token.icon[root.cell.accessoryIcon] ?? MD.Token.icon.more_vert
                onClicked: root.page.activate(root.cell, "accessory")
            }
        }

        Loader {
            active: root.cell.trailing === "play" && !root.editing
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: RowIcon {
                text: MD.Token.icon.play_arrow
                fill: true
                size: 24
                color: MD.Token.color.primary
            }
        }

        Loader {
            active: root.cell.trailing === "chevron" && !root.editing
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: RowIcon {
                text: MD.Token.icon.chevron_right
                size: 20
                color: MD.Token.color.on_surface_variant
            }
        }

        Loader {
            active: root.editing && root.cell.movable
            visible: active
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: RowIcon {
                text: MD.Token.icon.drag_handle
                size: 24
                color: MD.Token.color.on_surface_variant

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -12
                    preventStealing: true
                    onPressed: mouse => root.page.beginDrag(root.cell, mapToItem(root.cell, mouse.x, mouse.y).y)
                    onPositionChanged: mouse => root.page.updateDrag(mapToItem(root.page, mouse.x, mouse.y).y)
                    onReleased: root.page.endDrag()
                    onCanceled: root.page.endDrag()
                }
            }
        }
    }
}
