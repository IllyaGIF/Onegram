pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: page

    property var host
    property bool active: false
    readonly property var sections: host.shellState.settings ?? []

    opacity: active ? 1 : 0
    scale: active ? 1 : 0.96
    visible: opacity > 0
    enabled: active

    Behavior on opacity {
        NumberAnimation {
            duration: page.active ? MD.Token.duration.medium1 : MD.Token.duration.short3
            easing: MD.Token.easing.emphasized_decelerate
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: MD.Token.duration.medium1
            easing: MD.Token.easing.emphasized_decelerate
        }
    }

    Flickable {
        id: flickable
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: content.implicitHeight + 32
        boundsBehavior: Flickable.DragAndOvershootBounds

        ColumnLayout {
            id: content
            width: flickable.width
            spacing: 12

            ProfileCard {
                Layout.fillWidth: true
                host: page.host
            }

            Repeater {
                model: page.sections

                ColumnLayout {
                    id: section

                    required property var modelData

                    Layout.fillWidth: true
                    Layout.leftMargin: 12
                    Layout.rightMargin: 12
                    spacing: 6

                    MD.Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        visible: (section.modelData.title ?? "").length > 0
                        text: section.modelData.title ?? ""
                        typescale: MD.Token.typescale.title_small
                        color: MD.Token.color.primary
                        wrapMode: Text.NoWrap
                    }

                    Column {
                        id: rows

                        readonly property var entries: section.modelData.items ?? []

                        Layout.fillWidth: true
                        spacing: 2

                        Repeater {
                            model: rows.entries

                            SettingsRow {
                                required property var modelData
                                required property int index
                                width: rows.width
                                host: page.host
                                entry: modelData
                                first: index === 0
                                last: index === rows.entries.length - 1
                            }
                        }
                    }
                }
            }
        }
    }
}
