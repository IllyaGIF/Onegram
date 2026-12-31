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

    Connections {
        target: page.host

        function onTabReselected(tab) {
            if (tab === 2)
                startAnimation.restart();
        }
    }

    NumberAnimation {
        id: startAnimation
        target: flickable
        property: "contentY"
        to: 0
        duration: 250
        easing.type: Easing.OutCubic
    }

    Flickable {
        id: flickable
        onMovementStarted: startAnimation.stop()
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

            TouchRow {
                objectName: "settingsSearch"
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                verticalPadding: 4
                leftPadding: 16
                rightPadding: 16
                corners: MD.Util.corners(24, 24, 24, 24)
                containerColor: MD.Token.color.surface_container_high
                onClicked: page.host.shell.trigger("openSettingsSearch", {})

                contentItem: RowLayout {
                    implicitHeight: 40
                    spacing: 16

                    RowIcon {
                        text: MD.Token.icon.search
                        size: 24
                        color: MD.Token.color.on_surface_variant
                    }

                    MD.Text {
                        Layout.fillWidth: true
                        text: page.host.tr("Common.Search", "Search")
                        typescale: MD.Token.typescale.body_large
                        color: MD.Token.color.on_surface_variant
                        maximumLineCount: 1
                        wrapMode: Text.NoWrap
                    }
                }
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
