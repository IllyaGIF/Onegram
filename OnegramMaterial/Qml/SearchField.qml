import QtQuick
import Qcm.Material as MD

MD.SearchBar {
    id: root

    property string hint
    property real trailingReserve: 0
    readonly property int leadingWidth: 48

    readonly property Item inputItem: {
        for (const child of root.contentItem.children) {
            if (child.cursorPosition !== undefined)
                return child;
        }
        return null;
    }

    function activateWindow() {
        if (!root.Window.active && root.Window.window !== null)
            root.Window.window.requestActivate();
    }

    function focusInput() {
        root.activateWindow();
        if (root.inputItem !== null)
            root.inputItem.forceActiveFocus();
    }

    PointHandler {
        parent: root.inputItem
        onActiveChanged: {
            if (active)
                root.activateWindow();
        }
    }

    implicitHeight: 48
    rightPadding: searchText.length > 0 ? 0 : 16 + trailingReserve

    MD.Text {
        objectName: "searchHint"
        x: root.leadingWidth
        width: root.width - x - root.rightPadding
        anchors.verticalCenter: parent.verticalCenter
        visible: root.searchText.length === 0
        text: root.hint
        typescale: MD.Token.typescale.body_large
        color: MD.Token.color.on_surface_variant
        maximumLineCount: 1
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
    }
}
