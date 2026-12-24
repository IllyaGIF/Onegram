import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: root

    property string text

    readonly property bool shown: text.length > 0

    objectName: "connectionBanner"

    implicitHeight: shown ? content.implicitHeight + 12 : 0
    clip: true

    Behavior on implicitHeight {
        NumberAnimation {
            duration: MD.Token.duration.medium1
            easing: MD.Token.easing.emphasized_decelerate
        }
    }

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        spacing: 6
        opacity: root.shown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: MD.Token.duration.short4
                easing: MD.Token.easing.standard
            }
        }

        MD.Text {
            Layout.fillWidth: true
            text: root.text
            typescale: MD.Token.typescale.label_large
            color: MD.Token.color.primary
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.NoWrap
        }

        MD.LinearIndicator {
            Layout.fillWidth: true
            indeterminate: true
            running: root.shown
        }
    }
}
