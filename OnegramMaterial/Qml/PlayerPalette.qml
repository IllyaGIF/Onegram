import QtQuick
import "PlayerColor.js" as PlayerColor

Item {
    id: palette

    property var source
    property bool animated: false

    property var origin: source
    property var target: source
    property real progress: 1

    visible: false

    onSourceChanged: {
        transition.stop()
        if (!animated || target === undefined) {
            origin = source
            target = source
            progress = 1
            return
        }
        origin = {
            "surface": surface,
            "surfaceLow": surfaceLow,
            "surfaceContainer": surfaceContainer,
            "surfaceHigh": surfaceHigh,
            "onSurface": on_surface,
            "onSurfaceVariant": on_surface_variant,
            "outlineVariant": outlineVariant,
            "primary": primary,
            "onPrimary": on_primary,
            "primaryContainer": primaryContainer,
            "onPrimaryContainer": on_primary_container,
            "secondaryContainer": secondaryContainer,
            "onSecondaryContainer": on_secondary_container
        }
        target = source
        progress = 0
        transition.start()
    }

    readonly property color surface: PlayerColor.mix(origin.surface, target.surface, progress)
    readonly property color surfaceLow: PlayerColor.mix(origin.surfaceLow, target.surfaceLow, progress)
    readonly property color surfaceContainer: PlayerColor.mix(origin.surfaceContainer, target.surfaceContainer, progress)
    readonly property color surfaceHigh: PlayerColor.mix(origin.surfaceHigh, target.surfaceHigh, progress)
    readonly property color on_surface: PlayerColor.mix(origin.onSurface, target.onSurface, progress)
    readonly property color on_surface_variant: PlayerColor.mix(origin.onSurfaceVariant, target.onSurfaceVariant, progress)
    readonly property color outlineVariant: PlayerColor.mix(origin.outlineVariant, target.outlineVariant, progress)
    readonly property color primary: PlayerColor.mix(origin.primary, target.primary, progress)
    readonly property color on_primary: PlayerColor.mix(origin.onPrimary, target.onPrimary, progress)
    readonly property color primaryContainer: PlayerColor.mix(origin.primaryContainer, target.primaryContainer, progress)
    readonly property color on_primary_container: PlayerColor.mix(origin.onPrimaryContainer, target.onPrimaryContainer, progress)
    readonly property color secondaryContainer: PlayerColor.mix(origin.secondaryContainer, target.secondaryContainer, progress)
    readonly property color on_secondary_container: PlayerColor.mix(origin.onSecondaryContainer, target.onSecondaryContainer, progress)
    readonly property bool dark: target.dark
    readonly property color shadow: dark ? "black" : PlayerColor.mix(primary, "black", 0.4)

    NumberAnimation {
        id: transition
        target: palette
        property: "progress"
        from: 0
        to: 1
        duration: 600
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.2, 0, 0, 1, 1, 1]
    }
}
