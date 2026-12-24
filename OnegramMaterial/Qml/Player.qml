import QtQuick
import "PlayerIcons.js" as Icons

Item {
    id: root

    required property QtObject player

    readonly property var playerState: player.state

    readonly property real insetTop: playerState.insetTop
    readonly property real insetBottom: playerState.insetBottom
    readonly property real padLeft: 24 + playerState.insetLeft
    readonly property real padRight: 24 + playerState.insetRight
    readonly property real contentWidth: Math.max(0, width - padLeft - padRight)
    readonly property bool landscape: width > height && height < 600
    readonly property bool compact: !landscape && height < 560
    readonly property real gapScale: landscape ? (landscapeCramped ? 0.3 : 0.6) : (compact ? 0.6 : 1)
    readonly property real headerHeight: compact ? 48 : 56
    readonly property real headerBottom: insetTop + headerHeight
    readonly property real stageTopGap: compact ? 8 : 16
    readonly property real titleGap: compact ? 16 : 26
    readonly property real bottomMargin: compact ? 16 : 28
    readonly property real coverScale: 1
    readonly property real coverRadius: 28

    readonly property real split: padLeft + Math.round(contentWidth * 0.46)
    readonly property real columnLeft: landscape ? split + 28 : padLeft
    readonly property real columnWidth: landscape ? Math.max(0, width - padRight - columnLeft) : contentWidth
    readonly property real stageLeft: padLeft
    readonly property real stageWidth: landscape ? Math.max(0, split - padLeft) : contentWidth

    readonly property real progressGap: Math.round(6 * gapScale)
    readonly property real controlsGap: Math.round(12 * gapScale)
    readonly property real progressHeight: 40 + timeRow.height
    readonly property real lowerHeight: progressGap + progressHeight + controlsGap + controls.height
    readonly property real titleHeight: titleBlock.height

    readonly property real landscapeAreaTop: headerBottom
    readonly property real landscapeAreaHeight: Math.max(0, height - insetBottom - 16 - landscapeAreaTop)
    readonly property bool landscapeCramped: titleHeight + 40 + timeRow.height + controls.height + Math.round(6 * 0.6) + Math.round(12 * 0.6) > landscapeAreaHeight

    readonly property real bottomY: height - insetBottom - bottomMargin
    readonly property real portraitAvailable: bottomY - headerBottom - lowerHeight
    readonly property real portraitCoverSize: Math.max(96, Math.min(Math.round(contentWidth * coverScale), portraitAvailable - stageTopGap - titleGap - titleHeight))
    readonly property real portraitStageHeight: stageTopGap + portraitCoverSize + titleGap + titleHeight
    readonly property real portraitStageTop: headerBottom + Math.max(0, Math.floor((portraitAvailable - portraitStageHeight) / 2))

    readonly property real landscapeCoverSize: Math.max(96, Math.round(Math.min(landscapeAreaHeight, stageWidth) * coverScale))

    readonly property real coverSize: landscape ? landscapeCoverSize : portraitCoverSize
    readonly property real coverX: landscape ? stageLeft + Math.floor((stageWidth - coverSize) / 2) : padLeft + Math.floor((contentWidth - coverSize) / 2)
    readonly property real coverY: landscape ? landscapeAreaTop + Math.floor((landscapeAreaHeight - coverSize) / 2) : portraitStageTop + stageTopGap
    readonly property real titleY: landscape
        ? landscapeAreaTop + Math.max(0, Math.floor((landscapeAreaHeight - titleHeight - lowerHeight) / 2))
        : coverY + coverSize + titleGap
    readonly property real lowerTop: landscape ? titleY + titleHeight : Math.max(portraitStageTop + portraitStageHeight, bottomY - lowerHeight)
    readonly property real seekTop: lowerTop + progressGap
    readonly property real controlsTop: seekTop + progressHeight + controlsGap

    readonly property real duration: Math.max(0, playerState.duration)
    property real now: Date.now() / 1000
    property real pendingSeek: -1
    readonly property real hostStamp: playerState.positionTimestamp
    onHostStampChanged: {
        pendingSeek = -1
        now = Date.now() / 1000
    }

    readonly property real livePosition: {
        if (pendingSeek >= 0)
            return pendingSeek * duration
        var elapsed = playerState.playing ? Math.max(0, now - playerState.positionTimestamp) * playerState.rate : 0
        return Math.max(0, Math.min(duration, playerState.position + elapsed))
    }
    readonly property real liveProgress: duration > 0 ? livePosition / duration : 0
    readonly property real shownPosition: seekBar.dragging ? seekBar.dragProgress * duration : livePosition

    function formatTime(value) {
        var seconds = Math.max(0, Math.floor(value))
        var minutes = Math.floor(seconds / 60)
        var rest = seconds % 60
        if (seconds >= 3600)
            return Math.floor(seconds / 3600) + ":" + (minutes % 60 < 10 ? "0" : "") + (minutes % 60) + ":" + (rest < 10 ? "0" : "") + rest
        return minutes + ":" + (rest < 10 ? "0" : "") + rest
    }

    function sheetDragAllowedAt(x, y) {
        var blocked = [collapseButton, moreButton, seekBar, controls]
        if (formatButton.visible) blocked.push(formatButton)
        if (downloadButton.visible) blocked.push(downloadButton)
        for (var index = 0; index < blocked.length; ++index) {
            var item = blocked[index]
            var local = item.mapFromItem(root, x, y)
            if (local.x >= 0 && local.y >= 0 && local.x <= item.width && local.y <= item.height)
                return false
        }
        return true
    }

    Timer {
        interval: Math.max(16, Math.min(100, 500 * root.duration / Math.max(1, seekBar.width)))
        repeat: true
        triggeredOnStart: true
        running: root.playerState.playing && root.visible && root.Window.visibility !== Window.Hidden
        onTriggered: root.now = Date.now() / 1000
    }

    PlayerPalette {
        id: colors
        source: root.player.palette
        animated: root.playerState.presented
    }

    Rectangle {
        anchors.fill: parent
        color: colors.surface
    }

    Item {
        id: header
        x: root.padLeft - 12
        y: root.insetTop
        width: root.contentWidth + 24
        height: root.headerHeight

        PlayerHeaderButton {
            id: collapseButton
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            iconStroke: Icons.chevronDown
            iconColor: colors.on_surface
            rippleColor: colors.on_surface
            onClicked: root.player.trigger("close", {})
        }

        PlayerHeaderButton {
            id: moreButton
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            iconFill: Icons.more
            iconColor: colors.on_surface
            rippleColor: colors.on_surface
            onClicked: {
                var origin = moreButton.mapToItem(root, 0, 0)
                root.player.trigger("more", { "x": origin.x, "y": origin.y, "width": moreButton.width, "height": moreButton.height })
            }
        }

        PlayerHeaderButton {
            id: downloadButton
            anchors.right: moreButton.left
            anchors.verticalCenter: parent.verticalCenter
            visible: root.playerState.trackDownload.length > 0
            iconStroke: root.playerState.trackDownload === "saving" ? "M7 7L17 17M7 17L17 7" : "M12 3v13M7 11l5 5 5-5M5 20h14"
            iconColor: colors.on_surface
            rippleColor: colors.on_surface
            onClicked: root.player.trigger("download", {})
        }

        Item {
            id: formatButton
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: downloadButton.visible ? -downloadButton.width / 2 : 0
            width: Math.min(parent.width - 112 - (downloadButton.visible ? downloadButton.width : 0), formatText.implicitWidth + 30)
            height: 44
            visible: root.playerState.audioFormat.length > 0
            PlayerText {
                id: formatText
                anchors.centerIn: parent
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.playerState.audioFormat + "  ▾"
                color: colors.primary
                size: 14
                font.weight: Font.Medium
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    var origin = formatButton.mapToItem(root, 0, 0)
                    root.player.trigger("versions", { "x": origin.x, "y": origin.y, "width": formatButton.width, "height": formatButton.height })
                }
            }
        }

        Column {
            visible: !formatButton.visible
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 56
            anchors.rightMargin: 56
            anchors.verticalCenter: parent.verticalCenter

            PlayerText {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, parent.width)
                size: 12
                font.letterSpacing: 12 * 0.08
                text: String(root.playerState.sourceLabel).toUpperCase()
                color: colors.on_surface_variant
                horizontalAlignment: Text.AlignHCenter
            }

            Item { width: 1; height: 2 }

            PlayerText {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, parent.width)
                size: 15
                font.weight: Font.Medium
                text: root.playerState.sourceTitle
                color: colors.on_surface
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    PlayerCover {
        id: cover
        x: root.coverX
        y: root.coverY
        width: root.coverSize
        height: root.coverSize
        radius: root.coverRadius
        source: root.player.cover
        placeholderColor: colors.primaryContainer
        noteColor: colors.on_primary_container
        shadowColor: colors.shadow
    }

    Column {
        id: titleBlock
        x: root.columnLeft
        y: root.titleY
        width: root.columnWidth

        PlayerText {
            width: parent.width
            size: root.compact ? 22 : 26
            font.weight: Font.Medium
            text: root.playerState.title
            color: colors.on_surface
        }

        Item { width: 1; height: 4 }

        PlayerText {
            width: parent.width
            size: root.compact ? 15 : 16
            text: root.playerState.performer
            color: colors.on_surface_variant
        }
    }

    PlayerSeekBar {
        id: seekBar
        x: root.columnLeft
        y: root.seekTop
        width: root.columnWidth
        height: 40
        progress: root.liveProgress
        playing: root.playerState.playing
        activeColor: colors.primary
        inactiveColor: colors.secondaryContainer
        onSeekStarted: bubble.shown = true
        onSeekEnded: function(value, commit) {
            bubble.shown = false
            if (!commit)
                return
            root.pendingSeek = value
            root.player.trigger("seek", { "progress": value })
        }
    }

    Item {
        id: timeRow
        x: root.columnLeft
        y: root.seekTop + 40
        width: root.columnWidth
        height: timeNow.height

        PlayerText {
            id: timeNow
            anchors.left: parent.left
            size: 13
            font.features: { "tnum": 1 }
            text: root.formatTime(root.shownPosition)
            color: colors.on_surface_variant
        }

        PlayerText {
            anchors.right: parent.right
            size: 13
            font.features: { "tnum": 1 }
            text: "−" + root.formatTime(Math.max(0, Math.floor(root.duration) - Math.floor(root.shownPosition)))
            color: colors.on_surface_variant
            horizontalAlignment: Text.AlignRight
        }
    }

    PlayerControlsRow {
        id: controls
        x: root.columnLeft
        y: root.controlsTop
        width: root.columnWidth
        height: implicitHeight
        scheme: colors
        playing: root.playerState.playing
        shuffleOn: root.playerState.shuffle || root.playerState.reversed
        reversed: root.playerState.reversed
        repeatOn: root.playerState.repeat || root.playerState.repeatOne
        repeatOne: root.playerState.repeatOne
        onShuffleClicked: root.player.trigger("shuffle", {})
        onPreviousClicked: root.player.trigger("previous", {})
        onPlayClicked: root.player.trigger("playPause", {})
        onNextClicked: root.player.trigger("next", {})
        onRepeatClicked: root.player.trigger("repeat", {})
    }

    Rectangle {
        id: bubble
        property bool shown: false
        readonly property real anchorX: seekBar.x + seekBar.thumbX
        x: Math.max(8, Math.min(root.width - width - 8, anchorX - width / 2))
        y: root.seekTop - 36
        width: bubbleLabel.implicitWidth + 24
        height: bubbleLabel.implicitHeight + 12
        radius: 16
        color: colors.on_surface
        opacity: shown ? 1 : 0
        scale: shown ? 1 : 0.8
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        Behavior on scale { NumberAnimation { duration: 150 } }

        PlayerText {
            id: bubbleLabel
            anchors.centerIn: parent
            size: 14
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
            text: timeNow.text
            color: colors.surface
        }
    }
}
