pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: root

    property var host
    readonly property var account: host.shellState.account ?? ({})

    implicitHeight: content.implicitHeight + 12

    MouseArea {
        width: parent.width
        height: content.y + identity.height
        onClicked: root.host.openProfile()
    }

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 12
        spacing: 8

        RowLayout {
            id: identity
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 8
            spacing: 0

            PeerAvatar {
                size: 64
                uri: root.account.avatar ?? ""
                initials: root.account.initials ?? ""
                colorIndex: root.account.colorIndex ?? 0
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                spacing: 0

                MD.Text {
                    Layout.fillWidth: true
                    text: root.account.title ?? ""
                    typescale: MD.Token.typescale.title_large
                    color: MD.Token.color.on_surface
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                }

                MD.Text {
                    objectName: "profilePhone"
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.account.phone ?? ""
                    typescale: MD.Token.typescale.body_medium
                    color: MD.Token.color.on_surface_variant
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                }

                MD.Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.account.username ?? ""
                    typescale: MD.Token.typescale.body_medium
                    color: MD.Token.color.on_surface_variant
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                }
            }

            MD.IconButton {
                objectName: "profileEditButton"
                visible: !root.host.hasProfileTab
                mdState.type: MD.Enum.IBtStandard
                icon.name: MD.Token.icon.edit
                onClicked: root.host.openProfile()
            }
        }

        TouchRow {
            objectName: "profileMusic"
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            visible: (root.host.shellState.profileMusic ?? "").length > 0
            leftPadding: 16
            rightPadding: 16
            verticalPadding: 8
            corners: MD.Util.corners(20)
            onClicked: root.host.shell.trigger("playProfileMusic", {})

            contentItem: RowLayout {
                spacing: 12

                RowIcon {
                    text: MD.Token.icon.music_note
                    size: 24
                    color: MD.Token.color.primary
                }

                MD.Text {
                    Layout.fillWidth: true
                    text: root.host.shellState.profileMusic ?? ""
                    typescale: MD.Token.typescale.body_medium
                    color: MD.Token.color.on_surface
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }

                RowIcon {
                    text: MD.Token.icon.play_arrow
                    size: 24
                    color: MD.Token.color.primary
                }
            }
        }
    }
}
