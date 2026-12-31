pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

Column {
    id: root

    property var poll: ({})
    property bool interactive: true
    property color textColor
    property color metaColor
    property string submitTitle

    readonly property bool results: poll?.results ?? false
    readonly property bool votable: (poll?.votable ?? false) && !(poll?.voting ?? false)

    signal optionChosen(int index)
    signal submitted

    spacing: 6

    Text {
        width: root.width
        text: root.poll?.question ?? ""
        font.pixelSize: 16
        font.weight: Font.Medium
        color: root.textColor
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
    }

    Text {
        width: root.width
        text: root.poll?.kind ?? ""
        font.pixelSize: 13
        color: root.metaColor
        textFormat: Text.PlainText
    }

    Repeater {
        model: root.poll?.options ?? []

        Item {
            id: option

            required property var modelData
            required property int index
            readonly property bool wrong: root.results && (root.poll?.quiz ?? false) && modelData.chosen && !modelData.correct
            readonly property bool marked: modelData.chosen || ((root.poll?.quiz ?? false) && modelData.correct)
            readonly property color barColor: wrong ? MD.Token.color.error : MD.Token.color.primary

            width: root.width
            height: Math.max(36, optionText.implicitHeight + (root.results ? 18 : 12))

            RowIcon {
                anchors.verticalCenter: optionText.verticalCenter
                visible: !root.results
                text: option.modelData.selected ? MD.Token.icon.check_circle : MD.Token.icon.radio_button_unchecked
                fill: option.modelData.selected
                size: 22
                color: option.modelData.selected ? MD.Token.color.primary : root.metaColor
            }

            Text {
                width: 38
                anchors.verticalCenter: optionText.verticalCenter
                visible: root.results
                text: option.modelData.percent + "%"
                font.pixelSize: 13
                font.weight: Font.Medium
                color: root.textColor
            }

            Text {
                id: optionText
                x: root.results ? 42 : 32
                y: 6
                width: option.width - x - (resultIcon.visible ? 22 : 0)
                text: option.modelData.text
                font.pixelSize: 15
                color: root.textColor
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
            }

            RowIcon {
                id: resultIcon
                anchors.right: parent.right
                anchors.verticalCenter: optionText.verticalCenter
                visible: root.results && option.marked
                text: option.wrong ? MD.Token.icon.close : MD.Token.icon.check
                size: 18
                color: option.barColor
            }

            Rectangle {
                x: 42
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                visible: root.results
                width: Math.max(4, (option.width - x) * option.modelData.percent / 100)
                height: 4
                radius: 2
                color: option.barColor

                Behavior on width {
                    NumberAnimation {
                        duration: MD.Token.duration.medium2
                        easing.type: Easing.OutCubic
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                enabled: root.interactive && root.votable
                visible: enabled
                onClicked: root.optionChosen(option.index)
            }
        }
    }

    MD.Button {
        width: root.width
        visible: root.poll?.submittable ?? false
        enabled: root.interactive && root.votable
        mdState.type: MD.Enum.BtFilledTonal
        text: root.submitTitle
        onClicked: root.submitted()
    }

    Text {
        width: root.width
        visible: !(root.poll?.submittable ?? false)
        text: root.poll?.total ?? ""
        font.pixelSize: 13
        color: root.metaColor
        textFormat: Text.PlainText
    }
}
