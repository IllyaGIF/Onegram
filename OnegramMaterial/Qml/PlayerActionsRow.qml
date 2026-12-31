import QtQuick
import "PlayerIcons.js" as Icons

Item {
    id: root

    property var scheme
    property string lyricsLabel
    property string queueLabel
    property real rate: 1
    property bool lyricsShown: false
    property bool queueShown: false
    property bool island: false
    property bool compact: false

    signal speedClicked()
    signal lyricsClicked()
    signal queueClicked()

    readonly property real gap: 4
    readonly property real cellWidth: Math.max(1, (width - gap * 2) / 3)
    readonly property real outerRadius: 26
    readonly property real innerRadius: 8
    readonly property string rateText: String(Number(rate.toFixed(2))).replace(".", Qt.locale().decimalPoint) + "×"
    readonly property real islandPadding: 6
    readonly property real islandButtonSide: height - islandPadding * 2
    readonly property real islandGap: 4

    implicitHeight: 52

    Item {
        anchors.fill: parent
        visible: !root.island

        PlayerMorphButton {
            targetWidth: root.cellWidth
            baseHeight: root.height
            iconStroke: Icons.speed
            iconSize: root.compact ? 17 : 20
            textSize: root.compact ? 13 : 15
            text: root.rateText
            radiusLeft: root.outerRadius
            radiusRight: root.innerRadius
            backgroundColor: root.scheme.surfaceHigh
            foregroundColor: root.scheme.on_surface
            onClicked: root.speedClicked()
        }

        PlayerMorphButton {
            x: root.cellWidth + root.gap
            targetWidth: root.cellWidth
            baseHeight: root.height
            iconStroke: Icons.lyrics
            iconSize: root.compact ? 17 : 20
            textSize: root.compact ? 13 : 15
            text: root.lyricsLabel
            activeOn: root.lyricsShown
            radiusLeft: root.lyricsShown ? root.outerRadius : root.innerRadius
            backgroundColor: root.scheme.surfaceHigh
            foregroundColor: root.scheme.on_surface
            activeBackgroundColor: root.scheme.primary
            activeForegroundColor: root.scheme.on_primary
            onClicked: root.lyricsClicked()
        }

        PlayerMorphButton {
            x: (root.cellWidth + root.gap) * 2
            targetWidth: root.cellWidth
            baseHeight: root.height
            iconStroke: Icons.queue
            iconSize: root.compact ? 17 : 20
            textSize: root.compact ? 13 : 15
            text: root.queueLabel
            activeOn: root.queueShown
            radiusLeft: root.queueShown ? root.outerRadius : root.innerRadius
            radiusRight: root.outerRadius
            backgroundColor: root.scheme.surfaceHigh
            foregroundColor: root.scheme.on_surface
            activeBackgroundColor: root.scheme.primary
            activeForegroundColor: root.scheme.on_primary
            onClicked: root.queueClicked()
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.island
        width: root.islandButtonSide * 3 + root.islandGap * 2 + root.islandPadding * 2
        height: root.height
        radius: height / 2
        color: root.scheme.surfaceHigh

        PlayerMorphButton {
            x: root.islandPadding
            y: root.islandPadding
            targetWidth: root.islandButtonSide
            baseHeight: root.islandButtonSide
            iconStroke: Icons.speed
            iconSize: 22
            radiusLeft: root.outerRadius
            foregroundColor: root.scheme.on_surface_variant
            badgeOn: Math.abs(root.rate - 1) > 0.01
            badgeText: root.rateText
            badgeBackground: root.scheme.primary
            badgeForeground: root.scheme.on_primary
            onClicked: root.speedClicked()
        }

        PlayerMorphButton {
            x: root.islandPadding + root.islandButtonSide + root.islandGap
            y: root.islandPadding
            targetWidth: root.islandButtonSide
            baseHeight: root.islandButtonSide
            iconStroke: Icons.lyrics
            iconSize: 22
            radiusLeft: root.outerRadius
            activeOn: root.lyricsShown
            foregroundColor: root.scheme.on_surface_variant
            activeBackgroundColor: root.scheme.primary
            activeForegroundColor: root.scheme.on_primary
            onClicked: root.lyricsClicked()
        }

        PlayerMorphButton {
            x: root.islandPadding + (root.islandButtonSide + root.islandGap) * 2
            y: root.islandPadding
            targetWidth: root.islandButtonSide
            baseHeight: root.islandButtonSide
            iconStroke: Icons.queue
            iconSize: 22
            radiusLeft: root.outerRadius
            activeOn: root.queueShown
            foregroundColor: root.scheme.on_surface_variant
            activeBackgroundColor: root.scheme.primary
            activeForegroundColor: root.scheme.on_primary
            onClicked: root.queueClicked()
        }
    }
}
