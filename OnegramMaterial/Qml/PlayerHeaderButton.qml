import QtQuick

Item {
    id: root

    property string iconStroke
    property string iconFill
    property color iconColor: "black"
    property color rippleColor: "black"

    signal clicked()

    width: 48
    height: 48

    Rectangle {
        anchors.centerIn: parent
        width: 40
        height: 40
        radius: 20
        color: Qt.rgba(root.rippleColor.r, root.rippleColor.g, root.rippleColor.b, 0x1f / 255)
        opacity: area.pressed ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    PlayerIcon {
        anchors.centerIn: parent
        size: 24
        strokePath: root.iconStroke
        fillPath: root.iconFill
        color: root.iconColor
    }

    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
