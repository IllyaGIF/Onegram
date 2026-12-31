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

    readonly property int avatarSide: page.compact ? 104 : 156
    readonly property int pictureSide: cell.ring > 0 ? avatarSide - 12 : avatarSide

    implicitHeight: content.implicitHeight + 40

    Rectangle {
        y: -1000
        width: parent.width
        height: 1000 + root.implicitHeight - 16
        radius: 40
        color: MD.Token.color.primary_container
        clip: true

        ScallopShape {
            x: -width * 0.35
            y: parent.height - height * 1.25
            width: root.avatarSide * 1.4
            height: width
            color: MD.Token.color.primary
            opacity: 0.08
            angle: -root.page.avatarAngle / 3
        }

        ScallopShape {
            x: parent.width - width * 0.6
            y: parent.height - height * 1.35
            width: root.avatarSide * 1.1
            height: width
            color: MD.Token.color.primary
            opacity: 0.08
            angle: -root.page.avatarAngle / 3
        }
    }

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 4
        spacing: 4

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: root.page.compact ? 6 : 12
            implicitWidth: root.avatarSide
            implicitHeight: root.avatarSide

            ScallopShape {
                anchors.fill: parent
                visible: root.cell.ring > 0
                color: root.cell.ring === 1 ? MD.Token.color.primary : MD.Token.color.outline_variant
                angle: root.page.avatarAngle
            }

            ScallopShape {
                anchors.centerIn: parent
                visible: root.cell.ring > 0
                width: root.pictureSide + 6
                height: width
                color: MD.Token.color.primary_container
                angle: root.page.avatarAngle
            }

            Item {
                id: picture
                anchors.centerIn: parent
                width: root.pictureSide
                height: root.pictureSide
                visible: false
                layer.enabled: true
                layer.smooth: true

                PeerAvatar {
                    objectName: "formAvatar"
                    anchors.fill: parent
                    size: root.pictureSide
                    uri: root.cell.avatar
                    initials: root.cell.initials
                    colorIndex: root.cell.colorIndex
                }
            }

            ScallopShape {
                anchors.centerIn: parent
                width: root.pictureSide
                height: root.pictureSide
                fill: picture
                angle: root.page.avatarAngle
            }

            MouseArea {
                anchors.fill: picture
                onClicked: root.page.activate(root.cell, "avatar", { "source": root.page.itemRect(picture) })
            }

            ScallopShape {
                anchors.fill: parent
                visible: root.cell.busy
                color: "#66000000"
                angle: root.page.avatarAngle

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
                color: MD.Token.color.primary

                MD.Icon {
                    anchors.centerIn: parent
                    name: MD.Token.icon.photo_camera
                    size: 18
                    color: MD.Token.color.on_primary
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 6

            MD.Text {
                Layout.maximumWidth: root.width - 48 - 28 * ((root.cell.verified ? 1 : 0) + (root.cell.premium ? 1 : 0) + (root.cell.valueImage.length > 0 ? 1 : 0))
                text: root.cell.title
                typescale: root.page.compact ? MD.Token.typescale.headline_small : MD.Token.typescale.headline_medium
                font.weight: Font.Bold
                color: MD.Token.color.on_primary_container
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
                color: root.page.toneColor(root.cell.subtitleTone === "muted" ? "" : root.cell.subtitleTone, MD.Token.color.on_primary_container)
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
                        color: MD.Token.color.on_primary_container
                    }

                    MD.Text {
                        height: 18
                        text: root.wallet.title
                        typescale: MD.Token.typescale.label_large
                        color: MD.Token.color.on_primary_container
                        wrapMode: Text.NoWrap
                        elide: Text.ElideNone
                    }

                    RowIcon {
                        text: MD.Token.icon.chevron_right
                        size: 18
                        color: MD.Token.color.on_primary_container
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
