pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

ListView {
    id: root

    property var host

    readonly property var folders: host.shellState.folders ?? []
    readonly property int selectedFolder: host.shellState.selectedFolder

    implicitHeight: visible ? 44 : 0
    orientation: ListView.Horizontal
    spacing: 8
    leftMargin: 16
    rightMargin: 16
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: folders
    currentIndex: selectedFolder
    highlightFollowsCurrentItem: false

    onSelectedFolderChanged: positionViewAtIndex(selectedFolder, ListView.Contain)

    delegate: Item {
        id: cell

        required property var modelData
        required property int index

        width: chip.implicitWidth
        height: root.height

        MD.FilterChip {
            id: chip
            objectName: "folderChip" + cell.index
            anchors.verticalCenter: parent.verticalCenter
            text: (cell.modelData.unread ?? 0) > 0 ? cell.modelData.title + "  " + cell.modelData.unread : cell.modelData.title
            selected: root.selectedFolder === cell.index
            property bool held: false

            onSelectionRequested: {
                if (!held)
                    root.host.shell.trigger("selectFolder", { "index": cell.index });
            }

            TapHandler {
                onPressedChanged: {
                    if (pressed)
                        chip.held = false;
                }
                onLongPressed: {
                    chip.held = true;
                    const rect = root.host.sourceRect(chip);
                    rect.index = cell.index;
                    root.host.shell.trigger("folderActions", rect);
                }
            }
        }
    }
}
