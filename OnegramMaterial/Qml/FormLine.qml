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

    readonly property bool tinted: cell.foreground.length > 0

    readonly property bool expandable: switchRow && cell.buttonTitle.length > 0
    readonly property bool decorated: cell.verified || expandable
    readonly property bool leading: cell.trailing === "radio" || cell.trailing === "checkbox" || cell.avatarVisible || cell.image.length > 0 || cell.icon.length > 0

    readonly property Component trailing: {
        switch (cell.trailing) {
        case "switch":
            return switchComponent;
        case "check":
            return cell.on ? checkComponent : null;
        case "progress":
            return progressComponent;
        case "button":
            return editing ? null : buttonComponent;
        case "accessory":
            return editing ? null : accessoryComponent;
        case "play":
            return editing ? null : playComponent;
        case "chevron":
            return editing ? null : chevronComponent;
        default:
            return null;
        }
    }

    function activate() {
        if (root.interactive)
            root.page.activate(root.cell, root.switchRow && !root.expandable ? "toggle" : "select");
    }

    implicitHeight: Math.max(cell.subtitle.length > 0 || cell.avatarVisible ? 60 : 52, content.implicitHeight + 16)

    MD.ItemDelegate {
        id: touch
        objectName: "formLine_" + root.cell.key
        anchors.fill: parent
        visible: root.interactive || root.cell.holdable
        longClickEnabled: root.cell.holdable
        contentItem: Item {}
        background: MD.Ripple {
            corners: root.cell.corners
            interactionSource: touch.interactionSource
            color: MD.Token.color.on_surface
        }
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
            sourceComponent: MD.IconButton {
                icon.name: MD.Token.icon.remove_circle
                icon.color: MD.Token.color.error
                onClicked: root.page.activate(root.cell, "remove")
            }
        }

        Loader {
            active: root.leading
            visible: active
            sourceComponent: FormLeading {
                cell: root.cell
                page: root.page
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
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
                    Layout.maximumWidth: root.decorated ? Math.ceil(implicitWidth) : -1
                    text: root.cell.title
                    typescale: MD.Token.typescale.body_large
                    color: root.tinted ? root.cell.foreground : root.page.toneColor(root.cell.tone, MD.Token.color.on_surface)
                    maximumLineCount: root.cell.avatarVisible ? 1 : 2
                    wrapMode: root.cell.avatarVisible ? Text.NoWrap : Text.Wrap
                    elide: Text.ElideRight
                    horizontalAlignment: root.cell.centered ? Text.AlignHCenter : Text.AlignLeft
                }

                Loader {
                    active: root.decorated
                    visible: active
                    Layout.fillWidth: true
                    Layout.minimumWidth: implicitWidth
                    sourceComponent: Row {
                        spacing: 4

                        RowIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.cell.verified
                            text: MD.Token.icon.verified
                            size: 18
                            color: MD.Token.color.primary
                        }

                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.expandable
                            leftPadding: 4
                            spacing: 2

                            MD.Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.cell.buttonTitle
                                typescale: MD.Token.typescale.body_large
                                color: MD.Token.color.on_surface
                                wrapMode: Text.NoWrap
                            }

                            RowIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: MD.Token.icon[root.cell.accessoryIcon] ?? ""
                                size: 20
                                color: MD.Token.color.on_surface
                            }
                        }
                    }
                }
            }

            Loader {
                active: root.cell.subtitle.length > 0
                visible: active
                Layout.fillWidth: true
                sourceComponent: MD.Text {
                    text: root.cell.subtitle
                    typescale: MD.Token.typescale.body_medium
                    color: root.tinted ? root.cell.foreground : root.page.toneColor(root.cell.subtitleTone, MD.Token.color.on_surface_variant)
                    maximumLineCount: root.cell.avatarVisible ? 2 : 6
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                }
            }
        }

        Loader {
            active: root.cell.value.length > 0
            visible: active
            Layout.maximumWidth: root.width * 0.42
            sourceComponent: MD.Text {
                text: root.cell.value
                typescale: MD.Token.typescale.body_medium
                color: root.page.toneColor(root.cell.valueTone, MD.Token.color.on_surface_variant)
                maximumLineCount: 1
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }
        }

        Loader {
            active: root.cell.valueImage.length > 0
            visible: active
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
            sourceComponent: UnreadBadge {
                size: 20
                forced: true
                label: root.cell.badge
            }
        }

        Loader {
            active: root.trailing !== null
            visible: active
            Layout.rightMargin: root.cell.trailing === "accessory" ? -8 : 0
            sourceComponent: root.trailing
        }

        Loader {
            active: root.editing && root.cell.movable
            visible: active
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

    Component {
        id: switchComponent

        FormSwitch {
            checked: root.cell.on
            locked: root.cell.locked
            enabled: root.cell.enabledRow

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (root.interactive)
                        root.page.activate(root.cell, "toggle");
                }
            }
        }
    }

    Component {
        id: checkComponent

        RowIcon {
            text: MD.Token.icon.check
            size: 24
            color: MD.Token.color.primary
        }
    }

    Component {
        id: progressComponent

        MD.CircularIndicator {
            implicitWidth: 24
            implicitHeight: 24
            running: true
        }
    }

    Component {
        id: buttonComponent

        MD.Button {
            mdState.type: MD.Enum.BtFilledTonal
            text: root.cell.buttonTitle
            onClicked: root.page.activate(root.cell, "accessory")
        }
    }

    Component {
        id: accessoryComponent

        MD.IconButton {
            icon.name: MD.Token.icon[root.cell.accessoryIcon] ?? MD.Token.icon.more_vert
            onClicked: root.page.activate(root.cell, "accessory")
        }
    }

    Component {
        id: playComponent

        RowIcon {
            text: MD.Token.icon.play_arrow
            fill: true
            size: 24
            color: root.tinted ? root.cell.foreground : MD.Token.color.primary
        }
    }

    Component {
        id: chevronComponent

        RowIcon {
            text: MD.Token.icon.chevron_right
            size: 20
            color: MD.Token.color.on_surface_variant
        }
    }
}
