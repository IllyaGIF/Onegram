pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

TouchRow {
    id: root

    property var host
    required property string key
    required property string kind
    required property string title
    required property string preview
    required property string author
    required property string date
    required property int unread
    required property int mentions
    required property bool unreadMark
    required property bool muted
    required property bool pinned
    required property bool verified
    required property string delivery
    required property string avatar
    required property string initials
    required property int colorIndex
    required property bool online
    required property string typing
    required property string draft
    required property bool secret

    readonly property bool hasUnread: unread > 0 || unreadMark
    readonly property bool saved: kind === "saved"
    readonly property bool archive: kind === "archive"
    readonly property bool showsKind: secret || kind === "channel" || kind === "group"
    readonly property bool showsMentions: mentions > 0
    readonly property bool showsPin: pinned && !hasUnread && !showsMentions
    readonly property bool showsDelivery: delivery === "read" || delivery === "sent" || delivery === "pending" || delivery === "failed"

    verticalPadding: 8
    leftPadding: 16
    rightPadding: 16

    longClickEnabled: true

    onClicked: host.shell.trigger("openChat", { "key": root.key })

    onLongClicked: {
        if (root.archive)
            return;
        const origin = root.mapToItem(null, 0, 0);
        host.shell.trigger("chatActions", {
            "key": root.key,
            "x": origin.x,
            "y": origin.y,
            "width": root.width,
            "height": root.height
        });
    }

    contentItem: Item {
        id: content

        readonly property real textX: 60
        readonly property real titleX: textX + (root.showsKind ? 20 : 0)
        readonly property real titleLimit: dateText.x - (root.showsDelivery ? 20 : 0) - 6 - titleX - (root.verified ? 20 : 0) - (root.muted ? 19 : 0)
        readonly property real markersX: titleX + titleText.contentWidth + 4
        readonly property real previewLimit: {
            if (root.showsMentions)
                return mentionBadge.x - 8 - textX;
            if (root.hasUnread)
                return unreadBadge.x - 8 - textX;
            return (root.showsPin ? pinIcon.x - 8 : width) - textX;
        }

        implicitHeight: 48

        PeerAvatar {
            size: 48
            uri: root.avatar
            initials: root.initials
            colorIndex: root.colorIndex
            saved: root.saved
            archive: root.archive
            online: root.online
        }

        RowIcon {
            id: kindIcon
            x: content.textX
            y: 4
            visible: root.showsKind
            text: root.secret ? MD.Token.icon.lock : (root.kind === "channel" ? MD.Token.icon.campaign : MD.Token.icon.group)
            size: 16
            fill: root.secret
            color: root.secret ? MD.Token.color.tertiary : MD.Token.color.on_surface_variant
        }

        LineText {
            id: titleText
            objectName: "chatTitle"
            x: content.titleX
            width: Math.max(0, content.titleLimit)
            height: 24
            text: root.title
            font.pixelSize: MD.Token.typescale.title_medium.size
            font.weight: MD.Token.typescale.title_medium.weight
            font.letterSpacing: MD.Token.typescale.title_medium.tracking
            color: root.secret ? MD.Token.color.tertiary : MD.Token.color.on_surface
        }

        RowIcon {
            id: verifiedIcon
            x: content.markersX
            y: 4
            visible: root.verified
            text: MD.Token.icon.verified
            size: 16
            fill: true
            color: MD.Token.color.primary
        }

        RowIcon {
            id: mutedIcon
            x: content.markersX + (root.verified ? 20 : 0)
            y: 5
            visible: root.muted
            text: MD.Token.icon.volume_off
            size: 15
            color: MD.Token.color.outline
        }

        RowIcon {
            id: deliveryIcon
            x: dateText.x - 20
            y: 4
            visible: root.showsDelivery
            text: root.delivery === "read" ? MD.Token.icon.done_all : (root.delivery === "pending" ? MD.Token.icon.schedule : (root.delivery === "failed" ? MD.Token.icon.error : MD.Token.icon.check))
            size: 16
            color: root.delivery === "failed" ? MD.Token.color.error : MD.Token.color.primary
        }

        MD.Text {
            id: dateText
            x: content.width - width
            height: 24
            text: root.date
            typescale: MD.Token.typescale.label_medium
            color: root.hasUnread && !root.muted ? MD.Token.color.primary : MD.Token.color.on_surface_variant
            wrapMode: Text.NoWrap
            elide: Text.ElideNone
        }

        LineText {
            objectName: "chatPreview"
            x: content.textX
            y: 26
            width: Math.max(0, content.previewLimit)
            height: 20
            prefix: root.typing.length > 0 ? "" : (root.draft.length > 0 ? root.host.tr("DialogList.Draft", "Draft") + ": " : (root.author.length > 0 ? root.author + ": " : ""))
            prefixColor: root.draft.length > 0 ? MD.Token.color.error : MD.Token.color.on_surface
            text: root.typing.length > 0 ? root.typing : (root.draft.length > 0 ? root.draft : root.preview)
            font.pixelSize: MD.Token.typescale.body_medium.size
            font.weight: MD.Token.typescale.body_medium.weight
            font.letterSpacing: MD.Token.typescale.body_medium.tracking
            color: root.typing.length > 0 ? MD.Token.color.primary : MD.Token.color.on_surface_variant
        }

        Rectangle {
            id: mentionBadge
            x: (root.hasUnread ? unreadBadge.x - 8 : content.width) - width
            y: 26
            width: 20
            height: 20
            radius: 10
            visible: root.showsMentions
            color: MD.Token.color.primary

            MD.Text {
                anchors.centerIn: parent
                text: "@"
                typescale: MD.Token.typescale.label_medium
                prominent: true
                color: MD.Token.color.on_primary
                wrapMode: Text.NoWrap
                elide: Text.ElideNone
            }
        }

        UnreadBadge {
            id: unreadBadge
            x: content.width - width
            y: 26
            size: 20
            animated: false
            count: root.unread
            forced: root.unreadMark && root.unread === 0
            label: root.unread > 0 ? (root.unread > 999 ? Math.floor(root.unread / 1000) + "K" : String(root.unread)) : ""
            muted: root.muted || root.archive
        }

        RowIcon {
            id: pinIcon
            x: content.width - width
            y: 28
            visible: root.showsPin
            text: MD.Token.icon.push_pin
            size: 16
            color: MD.Token.color.outline
            rotation: 45
            renderType: Text.CurveRendering
        }
    }
}
