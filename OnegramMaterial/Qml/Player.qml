import QtQuick
import "PlayerColor.js" as PlayerColor
import "PlayerIcons.js" as Icons

Item {
    id: root

    required property QtObject player

    readonly property var playerState: player.state

    readonly property real insetTop: playerState.insetTop
    readonly property real insetBottom: playerState.insetBottom
    readonly property real maximumContentWidth: 600
    readonly property real sideMargin: landscape ? 24 : Math.max(24, Math.floor((width - playerState.insetLeft - playerState.insetRight - maximumContentWidth) / 2))
    readonly property real padLeft: sideMargin + playerState.insetLeft
    readonly property real padRight: sideMargin + playerState.insetRight
    readonly property real contentWidth: Math.max(0, width - padLeft - padRight)
    readonly property bool landscape: width > height && height < 600
    readonly property bool compact: !landscape && height < 600
    readonly property real gapScale: landscape ? (landscapeCramped ? 0.3 : 0.6) : (compact ? 0.5 : 1)
    readonly property real headerHeight: compact ? 44 : 56
    readonly property real headerBottom: insetTop + headerHeight
    readonly property real stageTopGap: compact ? 4 : 16
    readonly property real titleGap: compact ? 12 : 26
    readonly property real bottomMargin: compact ? 12 : 28

    property var style: playerState.style
    property bool styleMoving: false
    readonly property var requestedStyle: playerState.style
    readonly property int coverStyle: style.cover
    readonly property bool wide: coverStyle === 1
    readonly property bool full: coverStyle === 2
    readonly property bool disc: coverStyle === 3
    readonly property bool framed: !wide && !full
    readonly property bool titleAbove: framed && !landscape && style.titleAbove > 0
    readonly property bool titleCentered: style.titleAlign === 1
    readonly property bool likeVisible: playerState.likeAvailable && style.showLike > 0
    readonly property bool island: style.actionsStyle === 1
    readonly property bool blurred: style.background === 2
    readonly property bool extended: wide && !landscape && (style.coverExtend > 0 || blurred) && player.cover.length > 0
    readonly property real coverScale: style.coverSize / 100
    readonly property var titleSizes: compact ? [19, 22, 26] : [22, 26, 31]
    readonly property var performerSizes: compact ? [14, 15, 16] : [15, 16, 17]

    onRequestedStyleChanged: {
        styleMoving = playerState.presented
        style = requestedStyle
        if (styleMoving)
            styleTimer.restart()
    }
    Component.onCompleted: style = playerState.style

    Timer {
        id: styleTimer
        interval: 380
        onTriggered: root.styleMoving = false
    }

    component StyleMotion: NumberAnimation {
        duration: 380
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.2, 0, 0, 1, 1, 1]
    }

    readonly property real split: padLeft + Math.round(contentWidth * 0.46)
    readonly property real columnLeft: landscape ? split + 28 : padLeft
    readonly property real columnWidth: landscape ? Math.max(0, width - padRight - columnLeft) : contentWidth
    readonly property real stageLeft: padLeft
    readonly property real stageWidth: landscape ? Math.max(0, split - padLeft) : contentWidth

    readonly property int progressBlock: 0
    readonly property int controlsBlock: 1
    readonly property int actionsBlock: 2
    readonly property var blocks: {
        var visible = []
        for (var index = 0; index < style.order.length; ++index) {
            if (style.order[index] !== actionsBlock || style.showActions > 0)
                visible.push(style.order[index])
        }
        return visible
    }
    readonly property real seekHeight: compact ? 32 : 40
    readonly property real progressHeight: seekHeight + timeRow.height
    readonly property real actionsHeight: compact ? (island ? 46 : 38) : (island ? 56 : 52)
    readonly property var controlsScales: compact ? [0.62, 0.72, 0.8] : [0.84, 1, 1.14]

    function blockGap(block, scale) {
        return Math.round((block === progressBlock ? 6 : block === controlsBlock ? 12 : 16) * scale)
    }

    function blockHeight(block) {
        return block === progressBlock ? progressHeight : block === controlsBlock ? controls.height : actionsHeight
    }

    function blocksHeight(count, scale) {
        var total = 0
        for (var index = 0; index < count; ++index)
            total += blockGap(blocks[index], scale) + blockHeight(blocks[index])
        return total
    }

    function blockTop(block) {
        var index = blocks.indexOf(block)
        return index < 0 ? lowerTop + lowerHeight : lowerTop + blocksHeight(index, gapScale) + blockGap(block, gapScale)
    }

    readonly property real lowerHeight: blocksHeight(blocks.length, gapScale)
    readonly property real titleHeight: titleBlock.height

    readonly property real landscapeAreaTop: headerBottom
    readonly property real landscapeAreaHeight: Math.max(0, height - insetBottom - 16 - landscapeAreaTop)
    readonly property bool landscapeCramped: titleHeight + blocksHeight(blocks.length, 0.6) > landscapeAreaHeight

    readonly property real bottomY: height - insetBottom - bottomMargin
    readonly property real portraitAvailable: bottomY - headerBottom - lowerHeight
    readonly property real coverTitleGap: titleAbove ? (compact ? 10 : 22) : titleGap
    readonly property real stageBottomGap: titleAbove ? stageTopGap : 0
    readonly property real portraitCoverLimit: Math.min(contentWidth, portraitAvailable - stageTopGap - coverTitleGap - titleHeight - stageBottomGap)
    readonly property real portraitCoverSize: Math.max(96, Math.round(portraitCoverLimit * coverScale))
    readonly property real framedStageHeight: stageTopGap + portraitCoverSize + coverTitleGap + titleHeight + stageBottomGap
    readonly property real framedStageTop: headerBottom + Math.max(0, Math.floor((portraitAvailable - framedStageHeight) / 2))
    readonly property real framedTitleY: titleAbove ? framedStageTop + stageTopGap : framedStageTop + stageTopGap + portraitCoverSize + coverTitleGap
    readonly property real framedCoverY: titleAbove ? framedTitleY + titleHeight + coverTitleGap : framedStageTop + stageTopGap

    readonly property real wideCoverHeight: Math.round(Math.max(Math.min(width, 180), Math.min(width * 1.2, bottomY - lowerHeight - titleHeight - 4)))
    readonly property real wideTitleY: Math.max(wideCoverHeight + 4, bottomY - lowerHeight - titleHeight)
    readonly property real fullTitleY: bottomY - lowerHeight - Math.round(16 * gapScale) - titleHeight

    readonly property real landscapeCoverSize: Math.max(96, Math.round(Math.min(landscapeAreaHeight, stageWidth) * coverScale))
    readonly property real framedCoverSize: landscape ? landscapeCoverSize : portraitCoverSize

    readonly property rect coverFrame: {
        if (full)
            return Qt.rect(0, 0, width, height)
        if (wide)
            return landscape ? Qt.rect(0, 0, split, height) : Qt.rect(0, 0, width, wideCoverHeight)
        if (landscape)
            return Qt.rect(stageLeft + Math.floor((stageWidth - landscapeCoverSize) / 2), landscapeAreaTop + Math.floor((landscapeAreaHeight - landscapeCoverSize) / 2), landscapeCoverSize, landscapeCoverSize)
        return Qt.rect(padLeft + Math.floor((contentWidth - portraitCoverSize) / 2), framedCoverY, portraitCoverSize, portraitCoverSize)
    }
    readonly property real coverRadius: disc ? framedCoverSize / 2 : framed ? Math.min(style.coverRadius, framedCoverSize / 2) : 0

    readonly property real titleY: landscape
        ? landscapeAreaTop + Math.max(0, Math.floor((landscapeAreaHeight - titleHeight - lowerHeight) / 2))
        : wide ? wideTitleY : full ? fullTitleY : framedTitleY
    readonly property real lowerTop: landscape || wide
        ? titleY + titleHeight
        : full ? bottomY - lowerHeight : Math.max(framedStageTop + framedStageHeight, bottomY - lowerHeight)

    readonly property real portraitStageTop: framed ? framedStageTop : headerBottom
    readonly property real portraitStageHeight: framed ? framedStageHeight : Math.max(0, lowerTop - headerBottom)

    readonly property bool lyricsShown: playerState.lyricsShown
    readonly property rect lyricsFrame: landscape
        ? Qt.rect(stageLeft, landscapeAreaTop, stageWidth, landscapeAreaHeight)
        : Qt.rect(stageLeft, portraitStageTop, stageWidth, portraitStageHeight)
    property real lyricsFraction: lyricsShown ? 1 : 0
    readonly property real stageOpacity: Math.max(0, 1 - lyricsFraction * 1.6)
    readonly property real stageShift: -24 * lyricsFraction
    Behavior on lyricsFraction {
        enabled: root.playerState.presented
        NumberAnimation { duration: 360; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
    }
    onLyricsFrameChanged: Qt.callLater(reportLyricsFrame)
    onLyricsShownChanged: Qt.callLater(reportLyricsFrame)

    function reportLyricsFrame() {
        if (lyricsShown)
            player.trigger("lyricsFrame", { "x": lyricsFrame.x, "y": lyricsFrame.y, "width": lyricsFrame.width, "height": lyricsFrame.height })
    }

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
        if (actionsRow.visible) blocked.push(actionsRow)
        if (formatButton.visible) blocked.push(formatButton)
        if (downloadButton.visible) blocked.push(downloadButton)
        if (likeButton.visible) blocked.push(likeButton)
        if (shareButton.visible) blocked.push(shareButton)
        for (var index = 0; index < blocked.length; ++index) {
            if (itemContains(blocked[index], x, y))
                return false
        }
        return true
    }

    function itemContains(item, x, y) {
        var local = item.mapFromItem(root, x, y)
        return local.x >= 0 && local.y >= 0 && local.x <= item.width && local.y <= item.height
    }

    function elementAt(x, y) {
        if (actionsRow.visible && itemContains(actionsRow, x, y))
            return "actions"
        if (itemContains(controls, x, y))
            return "controls"
        if (itemContains(seekBar, x, y) || itemContains(timeRow, x, y))
            return "progress"
        if (y >= titleBlock.y && y <= titleBlock.y + titleBlock.height && x >= columnLeft && x <= columnLeft + columnWidth)
            return "title"
        return itemContains(coverDeck, x, y) ? "cover" : ""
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

    Rectangle {
        width: parent.width
        height: parent.height * 0.7
        opacity: root.style.background === 1 && !root.full && (root.landscape || !root.wide) ? 1 : 0
        visible: opacity > 0
        gradient: Gradient {
            GradientStop { position: 0; color: PlayerColor.alpha(colors.primaryContainer, 0.85) }
            GradientStop { position: 1; color: PlayerColor.alpha(colors.primaryContainer, 0) }
        }
        Behavior on opacity { enabled: root.styleMoving; StyleMotion {} }
    }

    Loader {
        anchors.fill: parent
        active: root.blurred && !root.full && (root.landscape || !root.wide)
        sourceComponent: PlayerBackdrop {
            cover: root.player.cover

            Rectangle {
                anchors.fill: parent
                visible: parent.ready
                color: PlayerColor.alpha(colors.surface, colors.dark ? 0.66 : 0.7)
            }
        }
    }

    PlayerCoverDeck {
        id: coverDeck
        x: root.coverFrame.x
        y: root.coverFrame.y + (root.framed ? root.stageShift : 0)
        width: root.coverFrame.width
        height: root.coverFrame.height
        radius: root.coverRadius
        framed: root.framed
        disc: root.disc
        spinning: root.style.discSpin > 0
        swipeEnabled: root.style.coverSwipe > 0
        source: root.player.cover
        holeColor: colors.surface
        placeholderColor: colors.primaryContainer
        noteColor: colors.on_primary_container
        shadowColor: colors.shadow
        trackGeneration: root.playerState.trackGeneration
        active: root.playerState.presented
        travel: root.width
        playing: root.playerState.playing
        enabled: !root.lyricsShown
        opacity: root.full ? 1 : root.stageOpacity
        visible: opacity > 0
        onNextRequested: root.player.trigger("next", {})
        onPreviousRequested: root.player.trigger("previous", {})
        Behavior on x { enabled: root.styleMoving; StyleMotion {} }
        Behavior on y { enabled: root.styleMoving; StyleMotion {} }
        Behavior on width { enabled: root.styleMoving; StyleMotion {} }
        Behavior on height { enabled: root.styleMoving; StyleMotion {} }
        Behavior on radius { enabled: root.styleMoving; StyleMotion {} }
    }

    Loader {
        anchors.fill: parent
        active: root.extended
        opacity: root.stageOpacity
        visible: opacity > 0
        sourceComponent: PlayerCoverExtension {
            cover: root.player.cover
            coverHeight: coverDeck.height
            shadeColor: colors.surface
        }
    }

    Rectangle {
        anchors.fill: coverDeck
        visible: root.wide && root.stageOpacity > 0
        opacity: root.stageOpacity
        gradient: Gradient {
            GradientStop { position: 0; color: PlayerColor.alpha(colors.surface, 0.55) }
            GradientStop { position: 0.26; color: PlayerColor.alpha(colors.surface, 0) }
            GradientStop { position: 0.62; color: PlayerColor.alpha(colors.surface, 0) }
            GradientStop { position: 1; color: PlayerColor.alpha(colors.surface, root.extended || root.landscape ? 0 : 1) }
        }
    }

    Rectangle {
        anchors.fill: coverDeck
        visible: root.wide && root.landscape && root.style.background === 0 && root.stageOpacity > 0
        opacity: root.stageOpacity
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.55; color: PlayerColor.alpha(colors.surface, 0) }
            GradientStop { position: 1; color: colors.surface }
        }
    }

    Rectangle {
        anchors.fill: coverDeck
        visible: root.full && !root.landscape
        gradient: Gradient {
            GradientStop { position: 0; color: PlayerColor.alpha(colors.surface, 0.6) }
            GradientStop { position: 0.2; color: PlayerColor.alpha(colors.surface, 0) }
            GradientStop { position: 0.36; color: PlayerColor.alpha(colors.surface, 0) }
            GradientStop { position: 0.7; color: PlayerColor.alpha(colors.surface, 0.9) }
            GradientStop { position: 1; color: colors.surface }
        }
    }

    Rectangle {
        anchors.fill: coverDeck
        visible: root.full && root.landscape
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: PlayerColor.alpha(colors.surface, 0.3) }
            GradientStop { position: 0.5; color: PlayerColor.alpha(colors.surface, 0.75) }
            GradientStop { position: 1; color: PlayerColor.alpha(colors.surface, 0.95) }
        }
    }

    Rectangle {
        anchors.fill: coverDeck
        visible: root.full && root.lyricsFraction > 0
        color: PlayerColor.alpha(colors.surface, 0.72 * root.lyricsFraction)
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
            width: Math.min(parent.width - 112 - (downloadButton.visible ? downloadButton.width * 2 : 0), formatText.implicitWidth + 30)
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
            visible: !formatButton.visible && root.style.showSource > 0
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

    PlayerMorphButton {
        id: likeButton
        x: root.columnLeft + root.columnWidth - width
        y: root.titleY + root.stageShift + (root.titleHeight - height) / 2
        visible: root.likeVisible && root.stageOpacity > 0
        enabled: !root.lyricsShown
        opacity: root.stageOpacity
        iconStroke: Icons.heart
        iconFill: root.playerState.liked ? Icons.heart : ""
        activeOn: root.playerState.liked
        radiusLeft: root.playerState.liked ? 14 : 24
        foregroundColor: colors.on_surface_variant
        activeBackgroundColor: colors.primaryContainer
        activeForegroundColor: colors.on_primary_container
        onClicked: root.player.trigger("like", {})
        Behavior on y { enabled: root.styleMoving; StyleMotion {} }
    }

    PlayerMorphButton {
        id: shareButton
        x: root.titleCentered ? root.columnLeft : (root.likeVisible ? likeButton.x : root.columnLeft + root.columnWidth) - width
        y: root.titleY + root.stageShift + (root.titleHeight - height) / 2
        visible: root.stageOpacity > 0
        enabled: !root.lyricsShown
        opacity: root.stageOpacity
        iconStroke: Icons.share
        foregroundColor: colors.on_surface_variant
        onClicked: {
            var origin = shareButton.mapToItem(root, 0, 0)
            root.player.trigger("share", { "x": origin.x, "y": origin.y, "width": shareButton.width, "height": shareButton.height })
        }
        Behavior on y { enabled: root.styleMoving; StyleMotion {} }
    }

    Column {
        id: titleBlock
        readonly property real buttonsSpace: shareButton.width + (root.likeVisible && !root.titleCentered ? likeButton.width : 0) + 12
        x: root.columnLeft + (root.titleCentered ? buttonsSpace : 0)
        y: root.titleY + root.stageShift
        width: Math.max(0, root.columnWidth - buttonsSpace * (root.titleCentered ? 2 : 1))
        opacity: root.stageOpacity

        PlayerText {
            width: parent.width
            size: root.titleSizes[root.style.titleSize]
            horizontalAlignment: root.titleCentered ? Text.AlignHCenter : Text.AlignLeft
            font.weight: Font.Medium
            text: root.playerState.title
            color: colors.on_surface
        }

        Item { width: 1; height: 4 }

        PlayerText {
            width: parent.width
            size: root.performerSizes[root.style.titleSize]
            horizontalAlignment: root.titleCentered ? Text.AlignHCenter : Text.AlignLeft
            text: root.playerState.performer
            color: colors.on_surface_variant
        }

        Behavior on y { enabled: root.styleMoving; StyleMotion {} }
    }

    PlayerSeekBar {
        id: seekBar
        x: root.columnLeft
        y: root.blockTop(root.progressBlock)
        width: root.columnWidth
        height: root.seekHeight
        wavy: root.style.wavy > 0
        Behavior on y { enabled: root.styleMoving; StyleMotion {} }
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
        y: seekBar.y + root.seekHeight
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
        y: root.blockTop(root.controlsBlock)
        width: root.columnWidth
        userScale: root.controlsScales[root.style.controlsSize]
        modesVisible: root.style.showModes > 0
        resizing: root.styleMoving
        Behavior on y { enabled: root.styleMoving; StyleMotion {} }
        height: implicitHeight
        scheme: colors
        playing: root.playerState.playing
        shuffleOn: root.playerState.shuffle || root.playerState.reversed
        reversed: root.playerState.reversed
        repeatOn: root.playerState.repeat || root.playerState.repeatOne || root.playerState.playOnce
        repeatOne: root.playerState.repeatOne
        playOnce: root.playerState.playOnce
        onShuffleClicked: root.player.trigger("shuffle", {})
        onPreviousClicked: root.player.trigger("previous", {})
        onPlayClicked: root.player.trigger("playPause", {})
        onNextClicked: root.player.trigger("next", {})
        onRepeatClicked: root.player.trigger("repeat", {})
        onModesHeld: root.player.trigger("order", {})
    }

    PlayerActionsRow {
        id: actionsRow
        x: root.columnLeft
        y: root.blockTop(root.actionsBlock)
        width: root.columnWidth
        height: root.actionsHeight
        compact: root.compact
        visible: root.style.showActions > 0
        island: root.island
        Behavior on y { enabled: root.styleMoving; StyleMotion {} }
        scheme: colors
        rate: root.playerState.rate
        lyricsShown: root.lyricsShown
        queueShown: root.playerState.queueShown
        lyricsLabel: root.playerState.lyricsLabel
        queueLabel: root.playerState.queueLabel
        onSpeedClicked: root.player.trigger("speed", {})
        onLyricsClicked: root.player.trigger("lyrics", {})
        onQueueClicked: root.player.trigger("queue", {})
    }

    Rectangle {
        id: bubble
        property bool shown: false
        readonly property real anchorX: seekBar.x + seekBar.thumbX
        x: Math.max(8, Math.min(root.width - width - 8, anchorX - width / 2))
        y: seekBar.y - 36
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
