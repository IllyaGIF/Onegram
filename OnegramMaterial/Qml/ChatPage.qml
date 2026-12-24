pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

Item {
    id: root

    required property var shell

    readonly property var pageState: shell.state
    readonly property var peer: pageState.peer ?? ({})
    readonly property var reply: pageState.reply ?? ({})
    readonly property real insetTop: pageState.insetTop ?? 0
    readonly property real insetBottom: pageState.insetBottom ?? 0
    readonly property bool canSend: pageState.canSend ?? true
    readonly property int appBarHeight: pageState.appBarHeight ?? 56
    readonly property real playerHeight: pageState.playerHeight ?? 0

    function tr(key, fallback) {
        const strings = root.pageState.strings;
        const value = strings ? strings[key] : undefined;
        return value !== undefined && value !== null && value !== "" ? value : fallback;
    }

    function sourceRect(item) {
        const origin = item.mapToItem(null, 0, 0);
        return {
            "x": origin.x,
            "y": origin.y,
            "width": item.width,
            "height": item.height
        };
    }

    function requestEarlier() {
        root.shell.trigger("loadEarlier", {});
    }

    MD.MProp.textColor: MD.MProp.color.on_surface
    MD.MProp.backgroundColor: MD.MProp.color.surface

    property PageTheme pageTheme: PageTheme {
        pageState: root.pageState
    }

    Rectangle {
        anchors.fill: parent
        color: MD.Token.color.surface
    }

    ListView {
        id: messageList
        objectName: "chatMessages"
        anchors.top: appBar.bottom
        anchors.topMargin: root.playerHeight
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: bottomArea.top
        clip: true
        verticalLayoutDirection: ListView.BottomToTop
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        cacheBuffer: 320
        topMargin: 4
        bottomMargin: 8
        model: root.shell.list("messages")

        delegate: MessageBubble {
            width: messageList.width
            host: root
            onNearHistoryEnd: Qt.callLater(root.requestEarlier)
        }

        footer: Item {
            width: messageList.width
            height: (root.pageState.loadingEarlier ?? false) ? 56 : 0
            visible: height > 0

            MD.CircularIndicator {
                anchors.centerIn: parent
                indeterminate: true
                running: parent.visible
            }
        }
    }

    EmptyState {
        anchors.centerIn: messageList
        width: messageList.width - 64
        visible: messageList.count === 0 && !(root.pageState.loadingEarlier ?? false)
        icon: MD.Token.icon.chat
        title: root.tr("Conversation.EmptyPlaceholder", "No messages here yet")
        subtitle: ""
    }

    MD.FAB {
        objectName: "chatScrollDown"
        anchors.right: parent.right
        anchors.bottom: bottomArea.top
        anchors.rightMargin: 12
        anchors.bottomMargin: 12
        mdState.type: MD.Enum.FABSmall
        color: MD.Enum.FABColorSurface
        visible: !messageList.atYEnd && messageList.count > 0
        icon.name: MD.Token.icon.keyboard_arrow_down
        onClicked: messageList.positionViewAtBeginning()
    }

    Rectangle {
        id: appBar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.appBarHeight + root.insetTop
        color: root.pageTheme.appBar
        MD.MProp.backgroundColor: color

        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.appBarHeight

            MD.IconButton {
                id: backButton
                objectName: "chatBack"
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                icon.name: MD.Token.icon.arrow_back
                icon.color: root.pageTheme.appBarText
                onClicked: root.shell.trigger("back", {})
            }

            TouchRow {
                id: titleArea
                objectName: "chatTitle"
                anchors.left: backButton.right
                anchors.right: moreButton.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                leftPadding: 4
                rightPadding: 8
                verticalPadding: 0
                onClicked: root.shell.trigger("openProfile", {})

                contentItem: Row {
                    spacing: 12

                    PeerAvatar {
                        anchors.verticalCenter: parent.verticalCenter
                        size: 40
                        uri: root.peer.avatar ?? ""
                        initials: root.peer.initials ?? ""
                        colorIndex: root.peer.colorIndex ?? 0
                        saved: root.peer.kind === "saved"
                        online: false
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: titleArea.availableWidth - 52
                        spacing: 0

                        MD.Text {
                            width: parent.width
                            text: root.peer.title ?? ""
                            typescale: MD.Token.typescale.title_medium
                            color: root.pageTheme.appBarText
                            maximumLineCount: 1
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }

                        MD.Text {
                            width: parent.width
                            visible: text.length > 0
                            text: root.peer.subtitle ?? ""
                            typescale: MD.Token.typescale.body_small
                            color: root.pageTheme.appBarText
                            opacity: (root.peer.subtitleAccent ?? false) ? 1 : 0.7
                            maximumLineCount: 1
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            MD.IconButton {
                id: moreButton
                objectName: "chatMore"
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                icon.name: MD.Token.icon.more_vert
                icon.color: root.pageTheme.appBarText
                onClicked: root.shell.trigger("more", root.sourceRect(moreButton))
            }
        }
    }

    Rectangle {
        id: bottomArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: bottomColumn.implicitHeight + root.insetBottom
        color: MD.Token.color.surface
        MD.MProp.backgroundColor: color

        Column {
            id: bottomColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top

            Item {
                width: parent.width
                height: 48
                visible: (root.reply.text ?? "").length > 0 || (root.reply.author ?? "").length > 0

                MD.Icon {
                    id: replyIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    name: (root.reply.editing ?? false) ? MD.Token.icon.edit : MD.Token.icon.reply
                    size: 24
                    color: MD.Token.color.primary
                }

                Rectangle {
                    id: replyStripe
                    anchors.left: replyIcon.right
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 36
                    radius: 1.5
                    color: MD.Token.color.primary
                }

                Column {
                    anchors.left: replyStripe.right
                    anchors.leftMargin: 10
                    anchors.right: replyClose.left
                    anchors.verticalCenter: parent.verticalCenter

                    MD.Text {
                        width: parent.width
                        text: root.reply.author ?? ""
                        typescale: MD.Token.typescale.label_large
                        color: MD.Token.color.primary
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }

                    MD.Text {
                        width: parent.width
                        text: root.reply.text ?? ""
                        typescale: MD.Token.typescale.body_medium
                        color: MD.Token.color.on_surface_variant
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }
                }

                MD.IconButton {
                    id: replyClose
                    objectName: "chatReplyClose"
                    focusPolicy: Qt.NoFocus
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    icon.name: MD.Token.icon.close
                    onClicked: root.shell.trigger("cancelReply", {})
                }
            }

            ChatComposer {
                id: composer
                width: parent.width
                visible: root.canSend
                host: root
                canAttach: root.pageState.canAttach ?? false
                editing: root.reply.editing ?? false
            }

            Item {
                width: parent.width
                height: 56
                visible: !root.canSend

                MD.Text {
                    anchors.centerIn: parent
                    width: parent.width - 32
                    horizontalAlignment: Text.AlignHCenter
                    text: root.pageState.readOnlyTitle ?? ""
                    typescale: MD.Token.typescale.label_large
                    color: MD.Token.color.on_surface_variant
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
            }
        }
    }

    property int composerRevision: pageState.composerRevision ?? 0
    property int scrollRevision: pageState.scrollRevision ?? 0

    onComposerRevisionChanged: composer.setText(root.pageState.composerText ?? "")
    onScrollRevisionChanged: messageList.positionViewAtBeginning()
}
