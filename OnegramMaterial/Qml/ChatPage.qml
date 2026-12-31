pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

Item {
    id: root

    required property var shell

    readonly property var pageState: shell.state
    readonly property var peer: pageState.peer ?? ({})
    readonly property var reply: pageState.reply ?? ({})
    readonly property var nextChat: pageState.nextChat ?? ({})
    readonly property bool nextChatOffered: nextChat.offered ?? false
    readonly property int nextChatPullHeight: 94
    readonly property real insetTop: pageState.insetTop ?? 0
    readonly property real insetBottom: pageState.insetBottom ?? 0
    readonly property real insetLeft: pageState.insetLeft ?? 0
    readonly property real insetRight: pageState.insetRight ?? 0
    readonly property bool canSend: pageState.canSend ?? true
    readonly property var panel: pageState.panel ?? ({})
    readonly property string panelAction: panel.action ?? ""
    readonly property var pinned: pageState.pinned ?? ({})
    readonly property var position: pageState.position ?? ({})
    readonly property bool displaysBack: pageState.displaysBack ?? true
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

    readonly property var composerInsertion: pageState.composerInsertion ?? ({})
    readonly property var selectionCommand: pageState.selectionCommand ?? ({})
    property var selectedKeys: ({})
    readonly property int selectedCount: Object.keys(selectedKeys).length
    readonly property bool selecting: selectedCount > 0
    readonly property bool sharesMessages: pageState.sharesMessages ?? false

    function toggleSelection(key) {
        const keys = Object.assign({}, root.selectedKeys);
        if (keys[key])
            delete keys[key];
        else
            keys[key] = true;
        root.selectedKeys = keys;
    }

    function triggerSelection(action, item) {
        const payload = root.sourceRect(item);
        payload.keys = Object.keys(root.selectedKeys);
        root.shell.trigger(action, payload);
    }

    onSelectionCommandChanged: {
        const key = selectionCommand.key ?? "";
        root.selectedKeys = key.length > 0 ? { [key]: true } : ({});
    }
    onComposerInsertionChanged: {
        if ((composerInsertion.text ?? "").length > 0)
            composer.insertEmoji(composerInsertion);
    }

    signal highlighted(string key)

    function showMessage(key) {
        const row = messageList.model.indexOfKey(key);
        if (row < 0) {
            root.shell.trigger("showDistantMessage", { "key": key });
            return;
        }
        messageList.followsNewest = false;
        messageList.positionViewAtIndex(row, ListView.Center);
        messageList.updateUnseen();
        Qt.callLater(root.highlighted, key);
    }

    onPositionChanged: {
        const row = messageList.model.indexOfKey(position.key ?? "");
        if (row >= 0 && messageList.followsNewest)
            Qt.callLater(messageList.showFirstUnread, row);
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
        anchors.top: pinnedBar.bottom
        anchors.left: parent.left
        anchors.leftMargin: root.insetLeft
        anchors.right: parent.right
        anchors.rightMargin: root.insetRight
        anchors.bottom: bottomArea.top
        clip: true
        verticalLayoutDirection: ListView.BottomToTop
        boundsBehavior: root.nextChatOffered ? Flickable.DragOverBounds : Flickable.StopAtBounds
        reuseItems: true

        property bool followsNewest: true
        property string lastSeenKey
        property int unseenCount: 0

        function updateUnseen() {
            if (count === 0) {
                lastSeenKey = "";
                unseenCount = 0;
                return;
            }
            if (followsNewest || atYEnd)
                lastSeenKey = model.get(0).key;
            unseenCount = Math.max(0, model.indexOfKey(lastSeenKey));
        }

        function showFirstUnread(row) {
            followsNewest = false;
            positionViewAtIndex(row, ListView.End);
            followsNewest = atYEnd;
            if (!followsNewest && row + 1 < count)
                lastSeenKey = model.get(row + 1).key;
            updateUnseen();
        }

        function showNewest() {
            followsNewest = true;
            positionViewAtBeginning();
            updateUnseen();
        }

        function keepNewest() {
            if (followsNewest && !moving)
                positionViewAtBeginning();
            updateUnseen();
        }

        onMovementStarted: followsNewest = false
        onMovementEnded: {
            followsNewest = atYEnd;
            updateUnseen();
        }
        onAtYEndChanged: {
            if (atYEnd)
                updateUnseen();
        }
        onCountChanged: Qt.callLater(keepNewest)
        onHeightChanged: Qt.callLater(keepNewest)
        onOriginYChanged: Qt.callLater(keepNewest)

        property bool nextChatPulled: false

        onVerticalOvershootChanged: {
            if (dragging)
                nextChatPulled = root.nextChatOffered && verticalOvershoot >= root.nextChatPullHeight;
        }
        onDraggingChanged: {
            if (dragging)
                return;
            if (nextChatPulled)
                root.shell.trigger("openNextChat", {});
            nextChatPulled = false;
        }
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

    Item {
        id: nextChatControl
        readonly property real pull: root.nextChatOffered ? Math.max(0, messageList.verticalOvershoot) : 0
        readonly property real progress: Math.max(0.1, Math.min(1, pull / root.nextChatPullHeight))
        readonly property bool expanded: messageList.nextChatPulled
        readonly property bool hasChat: (root.nextChat.title ?? "").length > 0

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: bottomArea.top
        width: parent.width
        height: root.nextChatPullHeight
        visible: pull > 0
        opacity: Math.min(1, pull / 10)

        Rectangle {
            id: nextChatCircle
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: 56
            height: 56
            radius: (root.nextChat.folder ?? false) ? 14 : 28
            scale: nextChatControl.expanded ? 1 : nextChatControl.progress
            color: MD.Token.color.secondary_container

            Behavior on scale {
                enabled: nextChatControl.expanded
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            MD.Icon {
                anchors.centerIn: parent
                visible: !nextChatControl.expanded || !nextChatControl.hasChat
                name: nextChatControl.expanded ? MD.Token.icon.check : MD.Token.icon.arrow_upward
                size: 24
                color: MD.Token.color.on_secondary_container
            }

            PeerAvatar {
                anchors.fill: parent
                visible: nextChatControl.expanded && nextChatControl.hasChat
                size: 56
                uri: root.nextChat.avatar ?? ""
                initials: root.nextChat.initials ?? ""
                colorIndex: root.nextChat.colorIndex ?? 0
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            width: nextChatTitle.width + 24
            height: 26
            radius: 13
            visible: nextChatControl.expanded
            color: MD.Token.color.secondary_container

            MD.Text {
                id: nextChatTitle
                anchors.centerIn: parent
                width: Math.min(implicitWidth, nextChatControl.width - 80)
                text: nextChatControl.hasChat ? root.nextChat.title : (root.nextChat.emptyTitle ?? "")
                typescale: MD.Token.typescale.label_medium
                color: MD.Token.color.on_secondary_container
                maximumLineCount: 1
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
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
        id: scrollButton
        objectName: "chatScrollDown"
        anchors.right: parent.right
        anchors.bottom: bottomArea.top
        anchors.rightMargin: root.insetRight + 12
        anchors.bottomMargin: 12
        mdState.type: MD.Enum.FABSmall
        color: MD.Enum.FABColorSurface
        visible: !messageList.atYEnd && messageList.count > 0
        icon.name: MD.Token.icon.keyboard_arrow_down
        onClicked: messageList.showNewest()
    }

    UnreadBadge {
        objectName: "chatUnseenCount"
        anchors.horizontalCenter: scrollButton.horizontalCenter
        anchors.verticalCenter: scrollButton.top
        size: 20
        count: scrollButton.visible ? messageList.unseenCount : 0
    }

    Rectangle {
        id: pinnedBar
        objectName: "chatPinned"
        anchors.top: appBar.bottom
        anchors.topMargin: root.playerHeight
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? 48 : 0
        visible: (root.pinned.key ?? "").length > 0
        color: MD.Token.color.surface_container_low

        TouchRow {
            anchors.fill: parent
            anchors.leftMargin: root.insetLeft
            anchors.rightMargin: root.insetRight
            leftPadding: 16
            rightPadding: 16
            onClicked: root.showMessage(root.pinned.key)

            contentItem: Item {
                RowIcon {
                    id: pinnedIcon
                    anchors.verticalCenter: parent.verticalCenter
                    text: MD.Token.icon.push_pin
                    size: 20
                    color: MD.Token.color.primary
                }

                Column {
                    anchors.left: pinnedIcon.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter

                    MD.Text {
                        width: parent.width
                        text: root.tr("Conversation.PinnedMessage", "Pinned Message")
                        typescale: MD.Token.typescale.label_large
                        color: MD.Token.color.primary
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }

                    MD.Text {
                        width: parent.width
                        text: root.pinned.text ?? ""
                        typescale: MD.Token.typescale.body_medium
                        color: MD.Token.color.on_surface_variant
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }
                }
            }
        }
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
            anchors.leftMargin: root.insetLeft
            anchors.right: parent.right
            anchors.rightMargin: root.insetRight
            anchors.bottom: parent.bottom
            height: root.appBarHeight
            visible: !root.selecting

            MD.IconButton {
                id: backButton
                objectName: "chatBack"
                visible: root.displaysBack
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
                anchors.left: root.displaysBack ? backButton.right : parent.left
                anchors.right: moreButton.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                leftPadding: root.displaysBack ? 4 : 16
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

        Item {
            objectName: "chatSelectionBar"
            anchors.left: parent.left
            anchors.leftMargin: root.insetLeft
            anchors.right: parent.right
            anchors.rightMargin: root.insetRight
            anchors.bottom: parent.bottom
            height: root.appBarHeight
            visible: root.selecting

            MD.IconButton {
                id: selectionClose
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                icon.name: MD.Token.icon.close
                icon.color: root.pageTheme.appBarText
                onClicked: root.selectedKeys = ({})
            }

            MD.Text {
                anchors.left: selectionClose.right
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: root.selectedCount
                typescale: MD.Token.typescale.title_large
                color: root.pageTheme.appBarText
                wrapMode: Text.NoWrap
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter

                MD.IconButton {
                    id: selectionCopy
                    visible: root.sharesMessages
                    icon.name: MD.Token.icon.content_copy
                    icon.color: root.pageTheme.appBarText
                    onClicked: root.triggerSelection("copySelected", selectionCopy)
                }

                MD.IconButton {
                    id: selectionForward
                    visible: root.sharesMessages
                    icon.name: MD.Token.icon.forward
                    icon.color: root.pageTheme.appBarText
                    onClicked: root.triggerSelection("forwardSelected", selectionForward)
                }

                MD.IconButton {
                    id: selectionDelete
                    icon.name: MD.Token.icon.delete
                    icon.color: root.pageTheme.appBarText
                    onClicked: root.triggerSelection("deleteSelected", selectionDelete)
                }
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
            anchors.leftMargin: root.insetLeft
            anchors.right: parent.right
            anchors.rightMargin: root.insetRight
            anchors.top: parent.top

            Item {
                id: replyBar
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

                MouseArea {
                    anchors.fill: parent
                    enabled: !(root.reply.editing ?? false)
                    onClicked: root.shell.trigger("replyOptions", root.sourceRect(replyBar))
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
                    visible: root.panelAction.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    text: root.panel.title ?? ""
                    typescale: MD.Token.typescale.label_large
                    color: MD.Token.color.on_surface_variant
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                }

                MD.Button {
                    objectName: "chatPanelAction"
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 32, 420)
                    visible: root.panelAction.length > 0
                    mdState.type: root.panelAction === "toggleMute" ? MD.Enum.BtText : (root.panelAction === "deleteChat" ? MD.Enum.BtFilledTonal : MD.Enum.BtFilled)
                    text: root.panel.title ?? ""
                    onClicked: root.shell.trigger("panel", { "action": root.panelAction })
                }
            }
        }
    }

    property int composerRevision: pageState.composerRevision ?? 0
    property int scrollRevision: pageState.scrollRevision ?? 0
    property int focusRevision: pageState.focusRevision ?? 0

    onFocusRevisionChanged: composer.focusInput()

    onComposerRevisionChanged: composer.setText(root.pageState.composerText ?? "")
    onScrollRevisionChanged: Qt.callLater(messageList.showNewest)
}
