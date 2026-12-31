pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: root

    required property int index
    required property string key
    required property string kind
    required property real gap
    required property bool card
    required property bool first
    required property bool last
    required property string title
    required property string subtitle
    required property string value
    required property string icon
    required property string image
    required property string valueImage
    required property string tone
    required property string subtitleTone
    required property string valueTone
    required property bool avatarVisible
    required property string avatar
    required property string initials
    required property int colorIndex
    required property bool saved
    required property string trailing
    required property string buttonTitle
    required property string accessoryIcon
    required property bool on
    required property bool locked
    required property bool enabledRow
    required property bool selectable
    required property bool holdable
    required property bool removable
    required property bool movable
    required property bool centered
    required property bool links
    required property string badge
    required property real minimum
    required property real maximum
    required property real step
    required property bool reversed
    required property real amount
    required property var actions
    required property real contentHeight
    required property int ring
    required property bool verified
    required property bool premium
    required property bool busy
    required property bool camera
    required property string background
    required property string foreground

    required property var page

    readonly property bool dragged: page.dragKey === key
    readonly property var corners: {
        const top = first || dragged ? 24 : 8;
        const bottom = last || dragged ? 24 : 8;
        return MD.Util.corners(top, top, bottom, bottom);
    }
    readonly property real spacing: card && !last ? 3 : 0

    implicitHeight: gap + content.implicitHeight + spacing
    height: implicitHeight
    z: dragged ? 10 : 0
    transform: Translate {
        y: root.dragged ? root.page.dragPosition - root.y : 0
    }

    ListView.onAdd: appearance.start()

    NumberAnimation {
        id: appearance
        target: root
        property: "opacity"
        from: 0
        to: 1
        duration: MD.Token.duration.short4
    }

    MD.Rectangle {
        visible: root.card
        x: 16
        y: root.gap
        width: root.width - 32
        height: content.height
        corners: root.corners
        color: root.dragged ? MD.Token.color.surface_container_highest : root.background.length > 0 ? root.background : MD.Token.color.surface_container
    }

    Loader {
        id: content
        x: root.card ? 16 : 0
        y: root.gap
        width: root.width - (root.card ? 32 : 0)
        sourceComponent: {
            switch (root.kind) {
            case "header":
                return headerComponent;
            case "comment":
                return commentComponent;
            case "text":
                return textComponent;
            case "slider":
                return sliderComponent;
            case "dialogs":
                return dialogsComponent;
            case "folders":
                return foldersComponent;
            case "actions":
                return actionsComponent;
            case "profile":
                return profileComponent;
            case "native":
                return nativeComponent;
            default:
                return lineComponent;
            }
        }
    }

    Loader {
        id: highlight
        active: false
        x: content.x
        y: root.gap
        width: content.width
        height: content.height
        sourceComponent: MD.Rectangle {
            id: highlightCard
            corners: root.corners
            color: MD.Token.color.primary
            opacity: 0

            SequentialAnimation {
                running: true
                onFinished: highlight.active = false

                NumberAnimation { target: highlightCard; property: "opacity"; to: 0.2; duration: 250 }
                PauseAnimation { duration: 700 }
                NumberAnimation { target: highlightCard; property: "opacity"; to: 0; duration: 600 }
            }
        }
    }

    Connections {
        target: root.page

        function onHighlighted(key) {
            if (key !== root.key)
                return;
            highlight.active = false;
            highlight.active = true;
        }
    }

    Component {
        id: lineComponent

        FormLine {
            cell: root
            page: root.page
        }
    }

    Component {
        id: sliderComponent

        FormSlider {
            cell: root
            page: root.page
        }
    }

    Component {
        id: dialogsComponent

        Item {
            implicitHeight: dialogs.implicitHeight

            Column {
                id: dialogs
                width: parent.width

                readonly property var previewHost: ({ "tr": (key, fallback) => fallback })

                topPadding: 8
                bottomPadding: 8

                Repeater {
                    model: root.actions

                    ChatRow {
                        required property var modelData

                        width: dialogs.width
                        host: dialogs.previewHost
                        key: modelData.key
                        kind: modelData.kind
                        title: modelData.title
                        preview: modelData.preview
                        author: modelData.author
                        date: modelData.date
                        unread: modelData.unread
                        mentions: modelData.mentions
                        unreadMark: modelData.unreadMark
                        muted: modelData.muted
                        pinned: modelData.pinned
                        verified: modelData.verified
                        delivery: modelData.delivery
                        avatar: modelData.avatar
                        initials: modelData.initials
                        colorIndex: modelData.colorIndex
                        online: modelData.online
                        typing: modelData.typing
                        draft: modelData.draft
                        secret: modelData.secret
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
            }
        }
    }

    Component {
        id: foldersComponent

        Item {
            implicitHeight: 64

            FolderTabs {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: implicitHeight
                host: ({ "shellState": { "folders": root.actions, "selectedFolder": 0 } })
            }

            MouseArea {
                anchors.fill: parent
            }
        }
    }

    Component {
        id: actionsComponent

        FormActions {
            cell: root
            page: root.page
        }
    }

    Component {
        id: profileComponent

        FormProfile {
            cell: root
            page: root.page
        }
    }

    Component {
        id: headerComponent

        Item {
            implicitHeight: headerRow.implicitHeight + 8

            RowLayout {
                id: headerRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 32
                anchors.rightMargin: 32
                spacing: 8

                MD.Text {
                    Layout.fillWidth: true
                    text: root.title
                    typescale: MD.Token.typescale.title_small
                    color: MD.Token.color.primary
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                }

                MD.Text {
                    visible: root.badge.length > 0
                    text: root.badge
                    typescale: MD.Token.typescale.label_medium
                    color: MD.Token.color.on_surface_variant
                    wrapMode: Text.NoWrap
                }
            }
        }
    }

    Component {
        id: commentComponent

        Item {
            implicitHeight: commentRow.implicitHeight + 16

            RowLayout {
                id: commentRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 8
                anchors.leftMargin: 32
                anchors.rightMargin: 32
                spacing: 12
                opacity: root.amount

                MD.CircularIndicator {
                    visible: root.busy
                    running: root.busy
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                }

                MD.Text {
                    Layout.fillWidth: true
                    text: root.title
                    textFormat: Text.StyledText
                    linkColor: MD.Token.color.primary
                    typescale: MD.Token.typescale.body_small
                    color: root.page.toneColor(root.tone, MD.Token.color.on_surface_variant)
                    horizontalAlignment: root.centered ? Text.AlignHCenter : Text.AlignLeft
                    wrapMode: Text.Wrap
                    maximumLineCount: 10000
                    elide: Text.ElideNone

                    MouseArea {
                        anchors.fill: parent
                        enabled: root.selectable
                        onClicked: root.page.activate(root, "select")
                    }
                }
            }
        }
    }

    Component {
        id: textComponent

        Item {
            implicitHeight: textColumn.implicitHeight + 24

            MouseArea {
                anchors.fill: parent
                enabled: root.selectable || root.holdable
                onClicked: {
                    if (root.selectable)
                        root.page.activate(root, "select");
                }
                onPressAndHold: {
                    if (root.holdable)
                        root.page.activate(root, "hold");
                }
            }

            Column {
                id: textColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                MD.Text {
                    id: linkedText
                    width: parent.width
                    text: root.title
                    textFormat: root.links ? Text.StyledText : Text.PlainText
                    linkColor: MD.Token.color.primary
                    typescale: MD.Token.typescale.body_large
                    color: MD.Token.color.on_surface
                    wrapMode: Text.Wrap
                    maximumLineCount: 10000
                    elide: Text.ElideNone

                    MouseArea {
                        property string heldLink

                        anchors.fill: parent
                        enabled: root.links
                        propagateComposedEvents: true
                        onPressed: mouse => {
                            heldLink = linkedText.linkAt(mouse.x, mouse.y);
                            mouse.accepted = heldLink.length > 0;
                        }
                        onClicked: root.page.activate(root, "link", { "link": heldLink })
                        onPressAndHold: root.page.activate(root, "holdLink", { "link": heldLink })
                    }
                }

                MD.Text {
                    width: parent.width
                    visible: root.subtitle.length > 0
                    text: root.subtitle
                    typescale: MD.Token.typescale.body_medium
                    color: MD.Token.color.on_surface_variant
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                }
            }
        }
    }

    Component {
        id: nativeComponent

        Item {
            id: placeholder

            implicitHeight: root.contentHeight

            Component.onCompleted: root.page.registerNative(root.key, placeholder)
            Component.onDestruction: root.page.unregisterNative(root.key, placeholder)
        }
    }

    Component.onCompleted: {
        if (page.reportsDisplay)
            page.shell.trigger("display", { "key": key });
        reportHeader();
        page.rowCreated();
    }

    onYChanged: {
        page.scheduleNativeLayout();
        reportHeader();
    }
    onHeightChanged: {
        page.scheduleNativeLayout();
        reportHeader();
    }

    function reportHeader() {
        if (kind === "profile")
            page.headerBottom = y + height - 16;
    }
}
