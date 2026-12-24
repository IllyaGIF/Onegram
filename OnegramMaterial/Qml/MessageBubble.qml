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

    signal nearHistoryEnd

    readonly property bool service: kind === "service"
    readonly property bool hasDay: day.length > 0
    readonly property bool hasAuthor: showAuthor && author.length > 0
    readonly property bool hasReply: replyAuthor.length > 0 || replyText.length > 0
    readonly property bool hasThumb: thumb.length > 0
    readonly property bool hasMedia: media.length > 0
    readonly property bool hasText: text.length > 0
    readonly property bool overlaysMeta: hasThumb && !hasText
    readonly property bool showsTicks: outgoing && delivery.length > 0

    readonly property real sideMargin: 8
    readonly property real bubblePadding: 12
    readonly property real largeRadius: 17
    readonly property real smallRadius: 5
    readonly property real maxBubbleWidth: Math.min(Math.round(width * 0.82), 480)
    readonly property real contentLimit: maxBubbleWidth - bubblePadding * 2

    readonly property real thumbBoxWidth: hasThumb ? Math.min(maxBubbleWidth, Math.max(thumbWidth, hasText || hasReply || hasAuthor ? 200 : 0)) : 0
    readonly property real thumbBoxHeight: hasThumb && thumbWidth > 0 ? Math.min(320, Math.round(thumbHeight * thumbBoxWidth / thumbWidth)) : 0
    readonly property real textLimit: hasThumb ? thumbBoxWidth - bubblePadding * 2 : contentLimit

    readonly property real authorY: hasThumb && !hasAuthor && !hasReply ? 0 : 7
    readonly property real replyY: authorY + (hasAuthor ? 20 : 0)
    readonly property real thumbY: replyY + (hasReply ? 44 : 0)
    readonly property real mediaY: thumbY + (hasThumb ? thumbBoxHeight + 6 : 0)
    readonly property real bodyY: mediaY + (hasMedia ? 44 : 0)

    readonly property real topLeftRadius: outgoing || head ? largeRadius : smallRadius
    readonly property real topRightRadius: !outgoing || head ? largeRadius : smallRadius
    readonly property real bottomLeftRadius: outgoing ? largeRadius : smallRadius
    readonly property real bottomRightRadius: outgoing ? smallRadius : largeRadius
    readonly property real photoTopLeftRadius: thumbY > 0 ? 0 : topLeftRadius
    readonly property real photoTopRightRadius: thumbY > 0 ? 0 : topRightRadius
    readonly property real photoBottomLeftRadius: overlaysMeta ? bottomLeftRadius : 0
    readonly property real photoBottomRightRadius: overlaysMeta ? bottomRightRadius : 0
    readonly property bool photoCoversBubble: overlaysMeta && thumbY === 0 && (photoPart.item?.ready ?? false)

    readonly property var authorColors: ["#e17076", "#faa774", "#a695e7", "#7bc862", "#6ec9cb", "#65aadd", "#ee7aae"]
    readonly property color bubbleTextColor: outgoing ? MD.Token.color.on_primary_container : MD.Token.color.on_surface
    readonly property color bubbleMetaColor: outgoing ? Qt.alpha(MD.Token.color.on_primary_container, 0.7) : MD.Token.color.on_surface_variant
    readonly property color bubbleAccentColor: outgoing ? MD.Token.color.on_primary_container : MD.Token.color.primary
    readonly property color metaColor: overlaysMeta ? "#ffffff" : bubbleMetaColor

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
    ListView.onReused: checkHistoryEnd()

    implicitHeight: (hasDay ? 36 : 0) + (service ? serviceChip.height + 8 : bubble.height) + (tail ? 8 : 2)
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
        y: root.hasDay ? 40 : 4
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
        x: root.outgoing ? root.width - width - root.sideMargin : root.sideMargin
        y: root.hasDay ? 36 : 0
        width: root.hasThumb ? root.thumbBoxWidth : root.bubblePadding * 2 + Math.max(body.implicitWidth, root.hasAuthor ? Math.min(Math.ceil(authorPart.implicitWidth), root.contentLimit) : 0, root.hasReply ? Math.min(replyPart.implicitWidth, root.contentLimit) : 0, root.hasMedia ? Math.min(mediaPart.implicitWidth, root.contentLimit) : 0)
        height: root.overlaysMeta ? root.thumbY + root.thumbBoxHeight : root.bodyY + body.implicitHeight + 7
        color: root.photoCoversBubble ? "transparent" : (root.outgoing ? MD.Token.color.primary_container : MD.Token.color.surface_container_high)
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
                    visible: !thumbBox.ready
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
                    visible: root.video
                    anchors.centerIn: parent
                    width: 44
                    height: 44
                    radius: 22
                    color: Qt.rgba(0, 0, 0, 0.45)

                    RowIcon {
                        anchors.centerIn: parent
                        text: MD.Token.icon.play_arrow
                        fill: true
                        size: 28
                        color: "#ffffff"
                    }
                }

                Rectangle {
                    visible: root.video && root.duration.length > 0
                    x: 6
                    y: 6
                    width: durationLabel.implicitWidth + 12
                    height: 18
                    radius: 9
                    color: Qt.rgba(0, 0, 0, 0.45)

                    Text {
                        id: durationLabel
                        anchors.centerIn: parent
                        text: root.duration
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
                implicitWidth: Math.ceil(mediaTitle.implicitWidth) + 50

                Rectangle {
                    width: 40
                    height: 40
                    radius: 20
                    color: root.outgoing ? MD.Token.color.primary : MD.Token.color.secondary_container

                    RowIcon {
                        anchors.centerIn: parent
                        text: MD.Token.icon[root.mediaIcon] ?? MD.Token.icon.attach_file
                        size: 22
                        color: root.outgoing ? MD.Token.color.on_primary : MD.Token.color.on_secondary_container
                    }
                }

                Text {
                    id: mediaTitle
                    x: 50
                    width: parent.width - 50
                    height: 40
                    text: root.media
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    color: root.bubbleTextColor
                    verticalAlignment: Text.AlignVCenter
                    textFormat: Text.PlainText
                    maximumLineCount: 1
                    elide: Text.ElideRight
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
            y: bubble.height - height - (root.overlaysMeta ? 10 : 6)
            width: Math.ceil(metaText.implicitWidth) + (root.showsTicks ? 18 : 0)
            height: 14

            Text {
                id: metaText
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
            onClicked: {
                if (root.hasMedia || root.hasThumb)
                    root.host.shell.trigger("openMessage", { "key": root.key });
            }
            onPressAndHold: {
                const rect = root.host.sourceRect(bubble);
                rect.key = root.key;
                root.host.shell.trigger("messageActions", rect);
            }
        }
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
