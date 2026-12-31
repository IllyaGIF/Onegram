import QtQuick
import "PlayerIcons.js" as Icons

Item {
    id: root

    property var scheme
    property bool playing: false
    property bool shuffleOn: false
    property bool reversed: false
    property bool repeatOn: false
    property bool repeatOne: false
    property bool playOnce: false
    property bool modesVisible: true
    property real userScale: 1

    signal shuffleClicked()
    signal previousClicked()
    signal playClicked()
    signal nextClicked()
    signal repeatClicked()
    signal modesHeld()

    property bool resizing: false
    readonly property real targetFactor: Math.min(userScale, (width - 16) / (modesVisible ? 312 : 232))
    property real factor: targetFactor
    implicitHeight: Math.round(88 * targetFactor)

    Behavior on factor {
        enabled: root.resizing
        NumberAnimation { duration: 380; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.2, 0, 0, 1, 1, 1] }
    }

    property Item pressedButton: null

    function pressChanged(button) {
        if (button.pressed)
            pressedButton = button
        else if (pressedButton === button)
            pressedButton = null
    }

    readonly property int visibleCount: modesVisible ? 5 : 3
    readonly property real totalWidth: (modesVisible ? shuffleButton.width + repeatButton.width : 0) + previousButton.width + playButton.width + nextButton.width
    readonly property real gap: modesVisible
        ? (width - totalWidth) / Math.max(1, visibleCount - 1)
        : Math.min(28 * factor, (width - totalWidth) / Math.max(1, visibleCount - 1))
    readonly property real startX: modesVisible ? 0 : (width - totalWidth - gap * (visibleCount - 1)) / 2

    PlayerMorphButton {
        id: shuffleButton
        visible: root.modesVisible
        x: Math.round(root.startX)
        y: Math.round((root.height - height) / 2)
        factor: root.factor
        targetWidth: 48
        baseHeight: 48
        iconStroke: Icons.shuffle
        altStroke: Icons.reverse
        iconSize: 22
        radiusLeft: root.shuffleOn ? 14 : 24
        altOn: root.reversed
        activeOn: root.shuffleOn
        backgroundColor: "transparent"
        foregroundColor: root.scheme.on_surface_variant
        activeBackgroundColor: root.scheme.secondaryContainer
        activeForegroundColor: root.scheme.on_secondary_container
        onPressedChanged: root.pressChanged(shuffleButton)
        holdable: true
        onClicked: root.shuffleClicked()
        onHeld: root.modesHeld()
    }

    PlayerMorphButton {
        id: previousButton
        x: Math.round(root.modesVisible ? shuffleButton.x + shuffleButton.width + root.gap : root.startX)
        y: Math.round((root.height - height) / 2)
        factor: root.factor
        targetWidth: root.pressedButton === previousButton ? 76 : root.pressedButton === playButton ? 58 : 64
        baseHeight: 64
        iconFill: Icons.previous
        iconSize: 28
        radiusLeft: root.pressedButton === previousButton ? 18 : 32
        backgroundColor: root.scheme.primaryContainer
        foregroundColor: root.scheme.on_primary_container
        onPressedChanged: root.pressChanged(previousButton)
        onClicked: root.previousClicked()
    }

    PlayerMorphButton {
        id: playButton
        x: Math.round(previousButton.x + previousButton.width + root.gap)
        y: Math.round((root.height - height) / 2)
        factor: root.factor
        targetWidth: root.pressedButton === playButton ? 100 : (root.pressedButton === previousButton || root.pressedButton === nextButton) ? 80 : 88
        baseHeight: 88
        iconFill: Icons.play
        altFill: Icons.pause
        iconSize: 36
        altOn: root.playing
        radiusLeft: root.pressedButton === playButton ? 20 : root.playing ? 28 : 44
        backgroundColor: root.scheme.primary
        foregroundColor: root.scheme.on_primary
        onPressedChanged: root.pressChanged(playButton)
        onClicked: root.playClicked()
    }

    PlayerMorphButton {
        id: nextButton
        x: Math.round(playButton.x + playButton.width + root.gap)
        y: Math.round((root.height - height) / 2)
        factor: root.factor
        targetWidth: root.pressedButton === nextButton ? 76 : root.pressedButton === playButton ? 58 : 64
        baseHeight: 64
        iconFill: Icons.next
        iconSize: 28
        radiusLeft: root.pressedButton === nextButton ? 18 : 32
        backgroundColor: root.scheme.primaryContainer
        foregroundColor: root.scheme.on_primary_container
        onPressedChanged: root.pressChanged(nextButton)
        onClicked: root.nextClicked()
    }

    PlayerMorphButton {
        id: repeatButton
        visible: root.modesVisible
        x: Math.round(nextButton.x + nextButton.width + root.gap)
        y: Math.round((root.height - height) / 2)
        factor: root.factor
        targetWidth: 48
        baseHeight: 48
        iconStroke: Icons.repeat
        altStroke: Icons.once
        altOn: root.playOnce
        iconSize: 22
        radiusLeft: root.repeatOn ? 14 : 24
        activeOn: root.repeatOn
        badgeOn: root.repeatOne
        badgeText: "1"
        backgroundColor: "transparent"
        foregroundColor: root.scheme.on_surface_variant
        activeBackgroundColor: root.scheme.secondaryContainer
        activeForegroundColor: root.scheme.on_secondary_container
        badgeBackground: root.scheme.primary
        badgeForeground: root.scheme.on_primary
        onPressedChanged: root.pressChanged(repeatButton)
        holdable: true
        onClicked: root.repeatClicked()
        onHeld: root.modesHeld()
    }
}
