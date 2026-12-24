pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Qcm.Material as MD

Item {
    id: page

    property var host
    property bool active: false
    property string searchText: ""
    readonly property string query: searchText.trim().toLowerCase()
    readonly property var shellState: host.shellState
    property bool fabShown: true

    opacity: active ? 1 : 0
    scale: active ? 1 : 0.96
    visible: opacity > 0
    enabled: active

    MaterialFilterModel {
        id: matches
        sourceModel: page.host.shell.dialogs
        query: page.query
    }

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

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        ConnectionBanner {
            Layout.fillWidth: true
            text: page.shellState.connectionTitle
        }

        TabList {
            id: list
            objectName: "chatList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: page.query.length > 0 ? matches : page.host.shell.dialogs

            property real lastContentY: 0

            onContentYChanged: {
                const delta = contentY - lastContentY;
                if (Math.abs(delta) > 4) {
                    page.fabShown = delta < 0 || contentY <= originY + 4;
                    lastContentY = contentY;
                }
            }

            header: Rectangle {
                width: ListView.view ? ListView.view.width : 0
                height: headerColumn.height
                z: 2
                color: MD.Token.color.surface

                Column {
                    id: headerColumn
                    width: parent.width

                    Item {
                        width: parent.width
                        height: searchBar.implicitHeight + 12

                        SearchField {
                            id: searchBar
                            objectName: "chatSearch"
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            hint: page.host.tr("Common.Search", "Search")
                            trailingReserve: 40
                            onSearchTextChanged: page.searchText = searchText
                        }

                        PeerAvatar {
                            anchors.right: searchBar.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: searchBar.verticalCenter
                            visible: searchBar.searchText.length === 0
                            size: 32
                            uri: page.shellState.account.avatar ?? ""
                            initials: page.shellState.account.initials ?? ""
                            colorIndex: page.shellState.account.colorIndex ?? 0

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -8
                                onClicked: page.host.selectTab(page.host.hasProfileTab ? 3 : 2)
                            }
                        }
                    }

                    FolderTabs {
                        width: parent.width
                        host: page.host
                        visible: page.query.length === 0 && (page.shellState.folders?.length ?? 0) > 1
                    }
                }
            }

            onAtYEndChanged: {
                if (atYEnd && count > 0 && page.query.length === 0)
                    page.host.shell.trigger("loadMore", {});
            }

            delegate: ChatRow {
                width: ListView.view.width
                host: page.host
            }

            add: Transition {
                NumberAnimation {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: MD.Token.duration.short4
                    easing: MD.Token.easing.standard
                }
            }

            displaced: Transition {
                NumberAnimation {
                    properties: "y"
                    duration: MD.Token.duration.medium2
                    easing: MD.Token.easing.emphasized_decelerate
                }
            }

            footer: Item {
                width: ListView.view ? ListView.view.width : 0
                height: 80
            }

            MD.CircularIndicator {
                objectName: "chatLoadingIndicator"
                anchors.centerIn: parent
                visible: page.host.shell.dialogs.count === 0 && page.shellState.dialogsLoading
                indeterminate: true
                running: visible
            }

            EmptyState {
                objectName: "chatEmptyState"
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -48
                width: parent.width - 64
                visible: page.host.shell.dialogs.count === 0 && !page.shellState.dialogsLoading
                icon: MD.Token.icon.forum
                title: page.host.tr("DialogList.NoMessagesTitle", "You have no conversations yet")
                subtitle: page.host.tr("Material.EmptyChatsText", "Start messaging by pressing the pencil button below.")
            }
        }
    }

    MD.FAB {
        id: composeButton
        objectName: "composeButton"
        anchors.right: parent.right
        anchors.rightMargin: 16
        y: page.fabShown ? page.height - height - 16 : page.height + 8
        icon.name: MD.Token.icon.edit

        Behavior on y {
            NumberAnimation {
                duration: MD.Token.duration.medium1
                easing: MD.Token.easing.emphasized_decelerate
            }
        }

        onClicked: page.host.shell.trigger("compose", {})
    }
}
