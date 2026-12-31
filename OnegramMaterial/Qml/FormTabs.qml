pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

ListView {
    id: root

    property var tabs: []
    property int selectedTab: 0

    readonly property real filledWidth: tabs.length > 0 ? (width - leftMargin - rightMargin - spacing * (tabs.length - 1)) / tabs.length : 0

    signal activated(int index)

    height: visible ? 52 : 0
    visible: tabs.length > 0
    orientation: ListView.Horizontal
    spacing: 4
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
        readonly property bool selected: root.selectedTab === index

        width: Math.max(label.implicitWidth + 32, root.filledWidth)
        height: root.height

        Rectangle {
            objectName: "formTab" + cell.index
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 40
            radius: cell.selected ? 20 : 10
            color: cell.selected ? MD.Token.color.primary : MD.Token.color.surface_container

            Behavior on radius {
                NumberAnimation {
                    duration: MD.Token.duration.short4
                    easing: MD.Token.easing.standard
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: MD.Token.duration.short4
                }
            }

            MD.Text {
                id: label
                anchors.centerIn: parent
                text: cell.modelData
                typescale: MD.Token.typescale.label_large
                color: cell.selected ? MD.Token.color.on_primary : MD.Token.color.on_surface
                wrapMode: Text.NoWrap
                elide: Text.ElideNone
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.activated(cell.index)
            }
        }
    }
}
