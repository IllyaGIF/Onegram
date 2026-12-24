pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: root

    required property var cell
    required property var page

    readonly property var rating: cell.actions.find(action => action.key === "rating") ?? null
    readonly property var wallet: cell.actions.find(action => action.key === "wallet") ?? null
    readonly property var chipActions: cell.actions.filter(action => action.key !== "rating" && action.key !== "wallet")

    implicitHeight: content.implicitHeight + 32

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 16
        spacing: 4

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: 12
            implicitWidth: 112
            implicitHeight: 112

            Rectangle {
                anchors.fill: parent
                visible: root.cell.ring > 0
                radius: width / 2
                color: "transparent"
                border.width: 3
                border.color: root.cell.ring === 1 ? MD.Token.color.primary : MD.Token.color.outline_variant
            }

            PeerAvatar {
                objectName: "formAvatar"
                anchors.centerIn: parent
                size: root.cell.ring > 0 ? 100 : 112
                uri: root.cell.avatar
                initials: root.cell.initials
                colorIndex: root.cell.colorIndex

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.page.activate(root.cell, "avatar", { "source": root.page.itemRect(parent) })
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: root.cell.busy
                radius: width / 2
                color: "#66000000"

                MD.CircularIndicator {
                    anchors.centerIn: parent
                    running: root.cell.busy
                }
            }

            Rectangle {
                visible: root.cell.camera
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: 36
                height: 36
                radius: 18
                color: MD.Token.color.primary_container
                border.width: 2
                border.color: MD.Token.color.surface

                MD.Icon {
                    anchors.centerIn: parent
                    name: MD.Token.icon.photo_camera
                    size: 18
                    color: MD.Token.color.on_primary_container
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 6

            MD.Text {
                Layout.maximumWidth: root.width - 48 - 28 * ((root.cell.verified ? 1 : 0) + (root.cell.premium ? 1 : 0) + (root.cell.valueImage.length > 0 ? 1 : 0))
                text: root.cell.title
                typescale: MD.Token.typescale.headline_small
                color: MD.Token.color.on_surface
                horizontalAlignment: Text.AlignHCenter
                maximumLineCount: 2
                wrapMode: Text.Wrap
                elide: Text.ElideRight
            }

            MD.Icon {
                visible: root.cell.verified
                name: MD.Token.icon.verified
                fill: true
                size: 22
                color: MD.Token.color.primary
            }

            MD.Icon {
                visible: root.cell.premium
                name: MD.Token.icon.star
                fill: true
                size: 20
                color: MD.Token.color.primary
            }

            Image {
                visible: root.cell.valueImage.length > 0
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                source: visible ? MaterialImages.avatar(root.cell.valueImage) : ""
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            visible: root.rating !== null || root.cell.subtitle.length > 0
            spacing: 6

            Loader {
                Layout.alignment: Qt.AlignVCenter
                active: root.rating !== null
                visible: active
                sourceComponent: Item {
                    objectName: "formRating"
                    implicitWidth: 20
                    implicitHeight: 20

                    RowIcon {
                        text: MD.Token.icon.shield
                        fill: true
                        size: 20
                        color: MD.Token.color.primary
                    }

                    MD.Text {
                        anchors.centerIn: parent
                        text: root.rating.title
                        font.pixelSize: text.length > 2 ? 7 : (text.length > 1 ? 9 : 11)
                        font.weight: Font.Bold
                        font.letterSpacing: 0
                        color: MD.Token.color.on_primary
                        wrapMode: Text.NoWrap
                        elide: Text.ElideNone
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -12
                        onClicked: root.page.activate(root.cell, "action", { "action": "rating" })
                    }
                }
            }

            MD.Text {
                Layout.maximumWidth: root.width - 48 - (root.rating !== null ? 26 : 0)
                visible: root.cell.subtitle.length > 0
                text: root.cell.subtitle
                typescale: MD.Token.typescale.body_medium
                color: root.page.toneColor(root.cell.subtitleTone, MD.Token.color.on_surface_variant)
                horizontalAlignment: Text.AlignHCenter
                maximumLineCount: 2
                wrapMode: Text.Wrap
            }
        }

        Loader {
            Layout.alignment: Qt.AlignHCenter
            active: root.wallet !== null
            visible: active
            sourceComponent: TouchRow {
                id: walletButton
                objectName: "formWallet"
                leftPadding: 12
                rightPadding: 8
                verticalPadding: 6
                corners: MD.Util.corners(16)
                onClicked: root.page.activate(root.cell, "action", { "action": "wallet", "source": root.page.itemRect(walletButton) })

                contentItem: Row {
                    spacing: 6

                    RowIcon {
                        text: MD.Token.icon.account_balance_wallet
                        size: 18
                        color: MD.Token.color.on_surface_variant
                    }

                    MD.Text {
                        height: 18
                        text: root.wallet.title
                        typescale: MD.Token.typescale.label_large
                        color: MD.Token.color.on_surface
                        wrapMode: Text.NoWrap
                        elide: Text.ElideNone
                    }

                    RowIcon {
                        text: MD.Token.icon.chevron_right
                        size: 18
                        color: MD.Token.color.on_surface_variant
                    }
                }
            }
        }

        Flow {
            id: chips
            readonly property real contentWidth: {
                let total = 0;
                for (let i = 0; i < repeater.count; ++i)
                    total += (repeater.itemAt(i)?.implicitWidth ?? 0) + (i > 0 ? spacing : 0);
                return total;
            }

            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 8
            Layout.preferredWidth: Math.min(root.width - 32, contentWidth)
            visible: root.chipActions.length > 0
            spacing: 8

            Repeater {
                id: repeater
                model: root.chipActions

                MD.Button {
                    required property var modelData

                    objectName: "formChip_" + modelData.key
                    width: Math.min(implicitWidth, root.width - 32)
                    mdState.type: MD.Enum.BtFilledTonal
                    text: modelData.title
                    icon.name: MD.Token.icon[modelData.icon] ?? ""
                    onClicked: root.page.activate(root.cell, "action", { "action": modelData.key })
                }
            }
        }
    }
}
