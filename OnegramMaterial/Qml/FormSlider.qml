import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: root

    required property var cell
    required property var page

    function valueForPosition(position) {
        return root.cell.reversed ? root.cell.minimum + root.cell.maximum - position : position;
    }

    implicitHeight: content.implicitHeight + 24

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            MD.Text {
                Layout.fillWidth: true
                text: root.cell.title
                typescale: MD.Token.typescale.body_large
                color: MD.Token.color.on_surface
                maximumLineCount: 2
                wrapMode: Text.Wrap
            }

            MD.Text {
                text: root.cell.value
                typescale: MD.Token.typescale.label_large
                color: MD.Token.color.primary
                wrapMode: Text.NoWrap
            }
        }

        MD.Slider {
            objectName: "formSlider_" + root.cell.key
            Layout.fillWidth: true
            from: root.cell.minimum
            to: root.cell.maximum
            stepSize: Math.max(1, root.cell.step)
            labelBehavior: MD.Enum.SliderLabelGone
            tickVisibilityMode: MD.Enum.SliderTickNone

            value: root.valueForPosition(root.cell.amount)
            onValueChangeRequested: value => root.page.adjust(root.cell, root.valueForPosition(Math.round(value)), false)
            onInteractionFinished: root.page.adjust(root.cell, root.valueForPosition(Math.round(previewValue)), true)
        }
    }
}
