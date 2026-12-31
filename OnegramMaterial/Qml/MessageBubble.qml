pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Qcm.Material as MD

Item {
    id: root

    property var host
    required property int index
    required property string key
    required property string kind
    required property bool outgoing
    required property string text
    required property string media
    required property string mediaIcon
    required property string author
    required property int colorIndex
    required property bool showAuthor
    required property bool head
    required property bool tail
    required property string time
    required property string delivery
    required property bool edited
    required property string day
    required property string replyAuthor
    required property string replyText
    required property string thumb
    required property real thumbWidth
    required property real thumbHeight
    required property bool video
    required property string duration
    required property var formats
    required property string mediaSubtitle
    required property string mediaState
    required property string forward
    required property string replyKey
    required property var reactions
    required property string views
    required property bool sticker
    required property string unreadTitle
    required property string badge
    required property bool round
    required property var buttons
    required property var poll

    signal nearHistoryEnd

    readonly property bool service: kind === "service"
    readonly property bool hasDay: day.length > 0
    readonly property bool hasAuthor: showAuthor && author.length > 0
    readonly property bool hasUnreadTitle: unreadTitle.length > 0
    readonly property bool hasForward: forward.length > 0
    readonly property bool hasReactions: (reactions?.length ?? 0) > 0
    readonly property bool hasReply: replyAuthor.length > 0 || replyText.length > 0
    readonly property bool hasThumb: thumb.length > 0
    readonly property bool hasMedia: media.length > 0
    readonly property bool hasText: text.length > 0
    readonly property bool overlaysMeta: hasThumb && !hasText
    readonly property bool showsTicks: outgoing && delivery.length > 0
    readonly property bool bareMedia: (sticker || round) && thumbY === 0 && !hasReactions
    readonly property bool hasButtons: (buttons?.length ?? 0) > 0
    readonly property bool hasPoll: (poll?.question ?? "").length > 0
    readonly property bool selecting: host.selecting ?? false
    readonly property bool selected: selecting && host.selectedKeys[key] === true
    readonly property real dayHeight: hasDay ? 36 : 0
    readonly property real contentTop: dayHeight + (hasUnreadTitle ? 36 : 0)

    readonly property real sideMargin: 8
    readonly property real bubblePadding: 12
    readonly property real largeRadius: 17
    readonly property real smallRadius: 5
    readonly property real maxBubbleWidth: Math.min(Math.round(width * 0.82), 480)
    readonly property real contentLimit: maxBubbleWidth - bubblePadding * 2

    readonly property real thumbBoxWidth: hasThumb ? Math.min(maxBubbleWidth, Math.max(thumbWidth, hasText || hasReply || hasAuthor || hasForward || hasReactions ? 200 : 0)) : 0
    readonly property real thumbBoxHeight: hasThumb && thumbWidth > 0 ? Math.min(320, Math.round(thumbHeight * thumbBoxWidth / thumbWidth)) : 0
    readonly property real textLimit: hasThumb ? thumbBoxWidth - bubblePadding * 2 : contentLimit

    readonly property real authorY: hasThumb && !hasAuthor && !hasReply && !hasForward ? 0 : 7
    readonly property real forwardY: authorY + (hasAuthor ? 20 : 0)
    readonly property real replyY: forwardY + (hasForward ? 20 : 0)
    readonly property real thumbY: replyY + (hasReply ? 44 : 0)
    readonly property real mediaY: thumbY + (hasThumb ? thumbBoxHeight + 6 : 0)
    readonly property real pollY: mediaY + (hasMedia ? 44 : 0)
    readonly property real bodyY: pollY + (hasPoll ? pollPart.height + 4 : 0)
    readonly property real roundRadius: thumbBoxWidth / 2

    readonly property real topLeftRadius: outgoing || head ? largeRadius : smallRadius
    readonly property real topRightRadius: !outgoing || head ? largeRadius : smallRadius
    readonly property real bottomLeftRadius: outgoing ? largeRadius : smallRadius
    readonly property real bottomRightRadius: outgoing ? smallRadius : largeRadius
    readonly property real photoTopLeftRadius: round ? roundRadius : (thumbY > 0 ? 0 : topLeftRadius)
    readonly property real photoTopRightRadius: round ? roundRadius : (thumbY > 0 ? 0 : topRightRadius)
    readonly property bool photoClosesBubble: overlaysMeta && !hasReactions
    readonly property real photoBottomLeftRadius: round ? roundRadius : (photoClosesBubble ? bottomLeftRadius : 0)
    readonly property real photoBottomRightRadius: round ? roundRadius : (photoClosesBubble ? bottomRightRadius : 0)
    readonly property bool photoCoversBubble: photoClosesBubble && thumbY === 0 && (photoPart.item?.ready ?? false)

    readonly property var authorColors: ["#e17076", "#faa774", "#a695e7", "#7bc862", "#6ec9cb", "#65aadd", "#ee7aae"]
    readonly property color bubbleTextColor: outgoing ? MD.Token.color.on_primary_container : MD.Token.color.on_surface
    readonly property color bubbleMetaColor: outgoing ? Qt.alpha(MD.Token.color.on_primary_container, 0.7) : MD.Token.color.on_surface_variant
    readonly property color bubbleAccentColor: outgoing ? MD.Token.color.on_primary_container : MD.Token.color.primary
    readonly property color metaColor: overlaysMeta ? "#ffffff" : bubbleMetaColor

    readonly property string mediaSymbol: {
        switch (mediaState) {
        case "play":
            return MD.Token.icon.play_arrow;
        case "pause":
            return MD.Token.icon.pause;
        case "download":
            return MD.Token.icon.download;
        case "loading":
            return MD.Token.icon.close;
        default:
            return MD.Token.icon[mediaIcon] ?? MD.Token.icon.attach_file;
        }
    }

    function bubblePayload() {
        const payload = root.host.sourceRect(bubble);
        payload.key = root.key;
        return payload;
    }

    function linkAt(x, y) {
        return body.visible ? body.linkAt(x - body.x, y - body.y) : "";
    }

    function activate(x, y) {
        if (body.visible && body.hiddenSpoilerAt(x - body.x, y - body.y)) {
            body.spoilersRevealed = true;
            return;
        }
        const link = root.linkAt(x, y);
        if (link.length > 0)
            root.host.shell.trigger("openLink", { "key": root.key, "link": link });
        else if (root.hasReply && root.replyKey.length > 0 && y >= root.replyY && y < root.replyY + replyPart.height)
            root.host.showMessage(root.replyKey);
        else if (root.delivery === "failed")
            root.host.shell.trigger("messageActions", root.bubblePayload());
        else if (root.hasMedia || root.hasThumb)
            root.host.shell.trigger("openMessage", root.bubblePayload());
    }

    function hold(x, y) {
        const payload = root.bubblePayload();
        const link = root.linkAt(x, y);
        if (link.length > 0)
            payload.link = link;
        root.host.shell.trigger(link.length > 0 ? "holdLink" : "messageActions", payload);
    }

    property real swipeOffset: 0
    readonly property real swipeThreshold: 56

    Behavior on swipeOffset {
        enabled: !swipe.active

        NumberAnimation {
            duration: MD.Token.duration.short4
            easing.type: Easing.OutCubic
        }
    }

    DragHandler {
        id: swipe
        target: null
        enabled: !root.service && !root.selecting && (root.host.canSend ?? false)
        yAxis.enabled: false
        onTranslationChanged: {
            if (active)
                root.swipeOffset = Math.max(-72, Math.min(0, activeTranslation.x));
        }
        onActiveChanged: {
            if (active)
                return;
            const replies = root.swipeOffset <= -root.swipeThreshold;
            root.swipeOffset = 0;
            if (replies)
                root.host.shell.trigger("reply", { "key": root.key });
        }
    }

    function checkHistoryEnd() {
        const view = ListView.view;
        if (view && root.index >= view.count - 8)
            root.nearHistoryEnd();
    }

    component OptionalPart: Loader {
        property bool present: false

        active: false
        visible: present
        onPresentChanged: {
            if (present)
                active = true;
        }
        Component.onCompleted: {
            if (present)
                active = true;
        }
    }

    Component.onCompleted: checkHistoryEnd()
    onIndexChanged: checkHistoryEnd()
    ListView.onReused: {
        body.spoilersRevealed = false;
        highlightAnimation.stop();
        highlight.opacity = 0;
        checkHistoryEnd();
    }

    Connections {
        target: root.host

        function onHighlighted(key) {
            if (key === root.key)
                highlightAnimation.restart();
        }
    }

    Rectangle {
        id: highlight
        y: root.contentTop
        width: root.width
        height: root.height - y
        visible: opacity > 0
        opacity: 0
        color: MD.Token.color.primary

        SequentialAnimation {
            id: highlightAnimation

            NumberAnimation { target: highlight; property: "opacity"; to: 0.2; duration: 250 }
            PauseAnimation { duration: 700 }
            NumberAnimation { target: highlight; property: "opacity"; to: 0; duration: 600 }
        }
    }

    OptionalPart {
        x: root.width - 36
        y: bubble.y + (bubble.height - height) / 2
        width: 28
        height: 28
        opacity: Math.min(1, -root.swipeOffset / root.swipeThreshold)
        present: root.swipeOffset < 0
        sourceComponent: Rectangle {
            radius: 14
            color: MD.Token.color.secondary_container

            RowIcon {
                anchors.centerIn: parent
                text: MD.Token.icon.reply
                size: 18
                color: MD.Token.color.on_secondary_container
            }
        }
    }

    OptionalPart {
        y: root.dayHeight + 4
        width: root.width
        height: 28
        present: root.hasUnreadTitle
        sourceComponent: Rectangle {
            color: MD.Token.color.secondary_container

            Text {
                anchors.centerIn: parent
                text: root.unreadTitle
                font.pixelSize: 13
                font.weight: Font.Medium
                color: MD.Token.color.on_secondary_container
            }
        }
    }

    implicitHeight: contentTop + (service ? serviceChip.height + 8 : bubble.height) + (hasButtons ? buttonsPart.height + 4 : 0) + (tail ? 8 : 2)
    height: implicitHeight

    OptionalPart {
        width: root.width
        height: 36
        present: root.hasDay
        sourceComponent: Item {
            Rectangle {
                anchors.centerIn: parent
                width: dayText.implicitWidth + 20
                height: 24
                radius: 12
                color: MD.Token.color.surface_container

                Text {
                    id: dayText
                    anchors.centerIn: parent
                    text: root.day
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: MD.Token.color.on_surface_variant
                }
            }
        }
    }

    OptionalPart {
        id: serviceChip
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.contentTop + 4
        present: root.service
        sourceComponent: Rectangle {
            implicitWidth: serviceText.width + 20
            implicitHeight: serviceText.implicitHeight + 8
            radius: 12
            color: MD.Token.color.surface_container

            Text {
                id: serviceText
                anchors.centerIn: parent
                width: Math.min(Math.ceil(implicitWidth), root.width - 68)
                horizontalAlignment: Text.AlignHCenter
                text: root.service ? root.text : ""
                font.pixelSize: 13
                font.weight: Font.Medium
                color: MD.Token.color.on_surface_variant
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
            }
        }
    }

    Rectangle {
        id: bubble
        visible: !root.service
        readonly property real baseHeight: root.overlaysMeta ? root.thumbY + root.thumbBoxHeight : root.bodyY + body.implicitHeight + 7

        x: (root.outgoing ? root.width - width - root.sideMargin : root.sideMargin) + root.swipeOffset
        y: root.contentTop
        width: root.hasThumb ? root.thumbBoxWidth : root.bubblePadding * 2 + Math.max(body.implicitWidth, root.hasAuthor ? Math.min(Math.ceil(authorPart.implicitWidth), root.contentLimit) : 0, root.hasForward ? Math.min(Math.ceil(forwardPart.implicitWidth), root.contentLimit) : 0, root.hasReactions ? reactionsPart.usedWidth : 0, root.hasPoll ? root.contentLimit : 0, root.hasReply ? Math.min(replyPart.implicitWidth, root.contentLimit) : 0, root.hasMedia ? Math.min(mediaPart.implicitWidth, root.contentLimit) : 0)
        height: baseHeight + (root.hasReactions ? reactionsPart.height + (root.overlaysMeta ? 14 : 8) : 0)
        color: root.photoCoversBubble || root.bareMedia ? "transparent" : (root.outgoing ? MD.Token.color.primary_container : MD.Token.color.surface_container_high)
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius

        OptionalPart {
            id: authorPart
            x: root.bubblePadding
            y: root.authorY
            width: bubble.width - root.bubblePadding * 2
            height: 18
            present: root.hasAuthor
            sourceComponent: Text {
                text: root.author
                font.pixelSize: 14
                font.weight: Font.Medium
                color: root.authorColors[Math.abs(root.colorIndex) % root.authorColors.length]
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                maximumLineCount: 1
                elide: Text.ElideRight
            }
        }

        OptionalPart {
            id: forwardPart
            x: root.bubblePadding
            y: root.forwardY
            width: bubble.width - root.bubblePadding * 2
            height: 18
            present: root.hasForward
            sourceComponent: Text {
                text: root.forward
                font.pixelSize: 14
                font.weight: Font.Medium
                color: root.bubbleAccentColor
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                maximumLineCount: 1
                elide: Text.ElideRight
            }
        }

        OptionalPart {
            id: replyPart
            x: root.bubblePadding
            y: root.replyY
            width: bubble.width - root.bubblePadding * 2
            height: 40
            present: root.hasReply
            sourceComponent: Rectangle {
                implicitWidth: Math.ceil(Math.max(replyAuthorText.implicitWidth, replyBodyText.implicitWidth)) + 18
                radius: 6
                color: Qt.alpha(root.bubbleAccentColor, 0.1)

                Rectangle {
                    width: 3
                    height: parent.height
                    radius: 1.5
                    color: root.bubbleAccentColor
                }

                Text {
                    id: replyAuthorText
                    x: 10
                    y: 3
                    width: parent.width - 18
                    height: 17
                    text: root.replyAuthor
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: root.bubbleAccentColor
                    verticalAlignment: Text.AlignVCenter
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }

                Text {
                    id: replyBodyText
                    x: 10
                    y: 20
                    width: parent.width - 18
                    height: 17
                    text: root.replyText
                    font.pixelSize: 13
                    color: root.bubbleTextColor
                    verticalAlignment: Text.AlignVCenter
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }
            }
        }

        OptionalPart {
            id: photoPart
            y: root.thumbY
            width: root.thumbBoxWidth
            height: root.thumbBoxHeight
            present: root.hasThumb
            sourceComponent: Item {
                id: thumbBox

                readonly property bool ready: thumbImage.status === Image.Ready

                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: root.photoTopLeftRadius
                    topRightRadius: root.photoTopRightRadius
                    bottomLeftRadius: root.photoBottomLeftRadius
                    bottomRightRadius: root.photoBottomRightRadius
                    visible: !thumbBox.ready && !root.sticker
                    color: Qt.alpha(root.bubbleTextColor, 0.08)
                }

                Image {
                    id: thumbImage
                    anchors.fill: parent
                    asynchronous: true
                    retainWhileLoading: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(Math.ceil(root.thumbBoxWidth * Screen.devicePixelRatio), Math.ceil(root.thumbBoxHeight * Screen.devicePixelRatio))
                    source: root.hasThumb ? MaterialImages.photo(root.thumb, root.photoTopLeftRadius * Screen.devicePixelRatio, root.photoTopRightRadius * Screen.devicePixelRatio, root.photoBottomRightRadius * Screen.devicePixelRatio, root.photoBottomLeftRadius * Screen.devicePixelRatio) : ""
                }

                Rectangle {
                    visible: root.video || root.mediaState.length > 0
                    anchors.centerIn: parent
                    width: 44
                    height: 44
                    radius: 22
                    color: Qt.rgba(0, 0, 0, 0.45)

                    RowIcon {
                        anchors.centerIn: parent
                        text: root.mediaState.length > 0 ? root.mediaSymbol : MD.Token.icon.play_arrow
                        fill: true
                        size: 28
                        color: "#ffffff"
                    }
                }

                Rectangle {
                    visible: durationLabel.text.length > 0
                    x: 6
                    y: 6
                    width: durationLabel.implicitWidth + 12
                    height: 18
                    radius: 9
                    color: Qt.rgba(0, 0, 0, 0.45)

                    Text {
                        id: durationLabel
                        anchors.centerIn: parent
                        text: root.badge.length > 0 ? root.badge : (root.video ? root.duration : "")
                        font.pixelSize: 11
                        color: "#ffffff"
                    }
                }
            }
        }

        OptionalPart {
            id: mediaPart
            x: root.bubblePadding
            y: root.mediaY
            width: bubble.width - root.bubblePadding * 2
            height: 40
            present: root.hasMedia
            sourceComponent: Item {
                implicitWidth: Math.ceil(Math.max(mediaTitle.implicitWidth, mediaDetails.implicitWidth)) + 50

                Rectangle {
                    width: 40
                    height: 40
                    radius: 20
                    color: root.outgoing ? MD.Token.color.primary : MD.Token.color.secondary_container

                    RowIcon {
                        anchors.centerIn: parent
                        text: root.mediaSymbol
                        size: 22
                        color: root.outgoing ? MD.Token.color.on_primary : MD.Token.color.on_secondary_container
                    }
                }

                Text {
                    id: mediaTitle
                    x: 50
                    width: parent.width - 50
                    height: root.mediaSubtitle.length > 0 ? 22 : 40
                    text: root.media
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    color: root.bubbleTextColor
                    verticalAlignment: Text.AlignVCenter
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }

                Text {
                    id: mediaDetails
                    x: 50
                    y: 21
                    width: parent.width - 50
                    height: 18
                    text: root.mediaSubtitle
                    font.pixelSize: 13
                    color: root.bubbleMetaColor
                    verticalAlignment: Text.AlignVCenter
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
                }
            }
        }

        OptionalPart {
            id: pollPart
            z: 1
            x: root.bubblePadding
            y: root.pollY
            width: root.contentLimit
            present: root.hasPoll
            sourceComponent: MessagePoll {
                width: root.contentLimit
                poll: root.poll
                interactive: !root.selecting
                textColor: root.bubbleTextColor
                metaColor: root.bubbleMetaColor
                submitTitle: root.host.tr("MessagePoll.SubmitVote", "Vote")
                onOptionChosen: index => root.host.shell.trigger("pollOption", { "key": root.key, "index": index })
                onSubmitted: root.host.shell.trigger("pollSubmit", { "key": root.key })
            }
        }

        Flow {
            id: reactionsPart
            z: 1

            readonly property real usedWidth: childrenRect.width

            x: root.bubblePadding
            y: bubble.baseHeight + (root.overlaysMeta ? 6 : 0)
            width: root.hasThumb ? root.thumbBoxWidth - root.bubblePadding * 2 : root.contentLimit
            visible: root.hasReactions
            spacing: 6

            Repeater {
                model: root.hasReactions ? root.reactions : []

                Rectangle {
                    id: reaction

                    required property var modelData
                    readonly property color contentColor: modelData.chosen ? MD.Token.color.on_primary : root.bubbleTextColor

                    width: reactionRow.width + 16
                    height: 26
                    radius: 13
                    color: modelData.chosen ? MD.Token.color.primary : Qt.alpha(root.bubbleAccentColor, 0.12)

                    Row {
                        id: reactionRow
                        anchors.centerIn: parent
                        spacing: 4

                        RowIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: reaction.modelData.symbol.length === 0
                            text: MD.Token.icon.mood
                            size: 16
                            color: reaction.contentColor
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: reaction.modelData.symbol.length > 0
                            text: reaction.modelData.symbol
                            font.pixelSize: 15
                            color: reaction.contentColor
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: reaction.modelData.count
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: reaction.contentColor
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !root.selecting
                        pressAndHoldInterval: 400
                        onClicked: root.host.shell.trigger("toggleReaction", { "key": root.key, "reaction": reaction.modelData.reaction })
                        onPressAndHold: root.host.shell.trigger("messageActions", root.bubblePayload())
                    }
                }
            }
        }

        MessageText {
            id: body
            objectName: "messageText"
            x: root.bubblePadding
            y: root.bodyY
            width: bubble.width - root.bubblePadding * 2
            visible: !root.overlaysMeta
            text: root.service ? "" : root.text
            formats: root.formats ?? []
            linkColor: MD.Token.color.primary
            font.pixelSize: 16
            lineHeight: 20
            color: root.bubbleTextColor
            maximumWidth: root.textLimit
            trailingWidth: meta.width + 8
            trailingHeight: 14
        }

        OptionalPart {
            x: meta.x - 6
            y: meta.y - 2
            width: meta.width + 12
            height: 18
            present: root.overlaysMeta
            sourceComponent: Rectangle {
                radius: 9
                color: Qt.rgba(0, 0, 0, 0.45)
            }
        }

        Item {
            id: meta
            objectName: "messageMeta"
            x: bubble.width - width - (root.overlaysMeta ? 14 : root.bubblePadding - 1)
            y: bubble.baseHeight - height - (root.overlaysMeta ? 10 : 6)
            readonly property real viewsWidth: root.views.length > 0 ? Math.ceil(viewsText.implicitWidth) + 23 : 0

            width: viewsWidth + Math.ceil(metaText.implicitWidth) + (root.showsTicks ? 18 : 0)
            height: 14

            RowIcon {
                y: -1
                visible: root.views.length > 0
                text: MD.Token.icon.visibility
                size: 14
                color: root.metaColor
            }

            Text {
                id: viewsText
                x: 17
                height: parent.height
                visible: root.views.length > 0
                text: root.views
                font.pixelSize: 11
                color: root.metaColor
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
            }

            Text {
                id: metaText
                x: meta.viewsWidth
                height: parent.height
                text: root.edited ? root.host.tr("Conversation.MessageEditedLabel", "edited") + " " + root.time : root.time
                font.pixelSize: 11
                color: root.metaColor
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
            }

            RowIcon {
                id: ticks
                x: parent.width - width
                y: -1
                visible: root.showsTicks
                text: {
                    switch (root.delivery) {
                    case "read":
                        return MD.Token.icon.done_all;
                    case "pending":
                        return MD.Token.icon.schedule;
                    case "failed":
                        return MD.Token.icon.error;
                    default:
                        return MD.Token.icon.check;
                    }
                }
                size: 15
                color: root.delivery === "failed" ? MD.Token.color.error : root.metaColor
            }
        }

        MouseArea {
            anchors.fill: parent
            pressAndHoldInterval: 400
            onClicked: mouse => root.activate(mouse.x, mouse.y)
            onPressAndHold: mouse => root.hold(mouse.x, mouse.y)
        }
    }

    Column {
        id: buttonsPart

        readonly property real rowWidth: Math.max(bubble.width, Math.min(root.maxBubbleWidth, 240))

        x: (root.outgoing ? root.width - width - root.sideMargin : root.sideMargin) + root.swipeOffset
        y: bubble.y + bubble.height + 4
        width: rowWidth
        visible: root.hasButtons
        spacing: 4

        Repeater {
            model: root.hasButtons ? root.buttons : []

            Row {
                id: buttonRow

                required property var modelData

                spacing: 4

                Repeater {
                    model: buttonRow.modelData

                    TouchRow {
                        id: inlineButton

                        required property var modelData

                        width: (buttonsPart.rowWidth - (buttonRow.modelData.length - 1) * 4) / buttonRow.modelData.length
                        height: 40
                        leftPadding: 10
                        rightPadding: 10
                        enabled: !root.selecting
                        corners: MD.Util.corners(12)
                        containerColor: MD.Token.color.secondary_container
                        onClicked: root.host.shell.trigger("messageButton", { "key": root.key, "index": inlineButton.modelData.index })

                        contentItem: Item {
                            Text {
                                anchors.fill: parent
                                anchors.leftMargin: inlineIcon.visible ? 14 : 0
                                anchors.rightMargin: inlineIcon.visible ? 14 : 0
                                text: inlineButton.modelData.title
                                font.pixelSize: 14
                                font.weight: Font.Medium
                                color: MD.Token.color.on_secondary_container
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                textFormat: Text.PlainText
                                maximumLineCount: 1
                                elide: Text.ElideRight
                            }

                            RowIcon {
                                id: inlineIcon
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                visible: inlineButton.modelData.icon.length > 0
                                text: visible ? (MD.Token.icon[inlineButton.modelData.icon] ?? "") : ""
                                size: 14
                                color: MD.Token.color.on_secondary_container
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        y: root.contentTop
        width: root.width
        height: root.height - y
        visible: root.selected
        color: Qt.alpha(MD.Token.color.primary, 0.14)
    }

    OptionalPart {
        x: root.outgoing ? 12 : root.width - width - 12
        y: root.contentTop + (root.height - root.contentTop - height) / 2
        width: 24
        height: 24
        present: root.selecting && !root.service
        sourceComponent: RowIcon {
            text: root.selected ? MD.Token.icon.check_circle : MD.Token.icon.radio_button_unchecked
            fill: root.selected
            size: 24
            color: root.selected ? MD.Token.color.primary : MD.Token.color.on_surface_variant
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.selecting && !root.service
        visible: enabled
        onClicked: root.host.toggleSelection(root.key)
    }

    MouseArea {
        anchors.fill: serviceChip
        enabled: root.service
        pressAndHoldInterval: 400
        onPressAndHold: {
            const rect = root.host.sourceRect(serviceChip);
            rect.key = root.key;
            root.host.shell.trigger("messageActions", rect);
        }
    }
}
