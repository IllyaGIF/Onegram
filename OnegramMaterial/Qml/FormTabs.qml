pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

ListView {
    id: root

    property var tabs: []
    property int selectedTab: 0

    signal activated(int index)

    height: visible ? 48 : 0
    visible: tabs.length > 0
    orientation: ListView.Horizontal
    spacing: 8
    leftMargin: 16
    rightMargin: 16
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: tabs
    highlightFollowsCurrentItem: false

    onSelectedTabChanged: positionViewAtIndex(selectedTab, ListView.Contain)
    onTabsChanged: Qt.callLater(positionViewAtIndex, selectedTab, ListView.Contain)

    delegate: Item {
        id: cell

        required property string modelData
        required property int index

        width: chip.implicitWidth
        height: root.height

        MD.FilterChip {
            id: chip
            objectName: "formTab" + cell.index
            anchors.verticalCenter: parent.verticalCenter
            text: cell.modelData
            selected: root.selectedTab === cell.index
            onSelectionRequested: root.activated(cell.index)
        }
    }
}
