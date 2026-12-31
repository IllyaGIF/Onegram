import QtQuick
import Qcm.Material as MD

QtObject {
    id: root

    required property var pageState

    readonly property var theme: Object.keys(pageState.theme ?? {}).length > 0 ? pageState.theme : {
        "accent": pageState.seedColor,
        "dark": pageState.dark
    }

    readonly property bool active: pageState.active ?? false

    readonly property color appBar: theme.appBar ?? MD.Token.color.surface
    readonly property color appBarText: theme.appBarText ?? MD.Token.color.on_surface

    function apply() {
        if (!root.active || root.theme.accent === undefined)
            return;
        const color = MD.Token.color;
        color.beginUpdate();
        color.useSysColorSM = false;
        color.useSysAccentColor = false;
        color.paletteType = MD.Enum.PaletteTonalSpot;
        color.accentColor = root.theme.accent;
        MD.Token.themeMode = root.theme.dark ? MD.Enum.Dark : MD.Enum.Light;
        color.roles = MaterialTheme.roles(root.theme);
        color.endUpdate();
    }

    onThemeChanged: apply()
    onActiveChanged: apply()
    Component.onCompleted: apply()
}
