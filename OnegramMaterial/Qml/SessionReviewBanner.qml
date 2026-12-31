import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: root

    property var review

    signal confirmed
    signal rejected

    readonly property bool shown: (review?.title ?? "").length > 0

    objectName: "sessionReviewBanner"

    implicitHeight: shown ? content.implicitHeight + 16 : 0
    visible: implicitHeight > 0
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
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 8
        spacing: 4

        MD.Text {
            Layout.fillWidth: true
            text: root.review?.title ?? ""
            typescale: MD.Token.typescale.title_small
            color: MD.Token.color.on_surface
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }

        MD.Text {
            Layout.fillWidth: true
            text: root.review?.text ?? ""
            typescale: MD.Token.typescale.body_medium
            color: MD.Token.color.on_surface_variant
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }

        Flow {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: parent.width
            spacing: 8

            MD.Button {
                objectName: "confirmSession"
                mdState.type: MD.Enum.BtFilledTonal
                text: root.review?.confirm ?? ""
                onClicked: root.confirmed()
            }

            MD.Button {
                objectName: "rejectSession"
                mdState.type: MD.Enum.BtText
                mdState.textColor: MD.Token.color.error
                text: root.review?.reject ?? ""
                onClicked: root.rejected()
            }
        }
    }
}
