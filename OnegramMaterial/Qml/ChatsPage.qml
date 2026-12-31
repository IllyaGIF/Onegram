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
    readonly property bool searching: query.length > 0
    readonly property var shellState: host.shellState
    readonly property bool archiveShown: shellState.archiveShown
    readonly property bool filtered: shellState.selectedFolder > 0 || shellState.unreadOnly
    readonly property var searchRows: host.shell.list("search")
    readonly property bool showsLocalMatches: searchRows.count === 0 && shellState.searching
    property bool fabShown: true

    onQueryChanged: host.shell.trigger("search", { "text": query })
    onArchiveShownChanged: Qt.callLater(list.positionViewAtBeginning)

    Connections {
        target: page.host

        function onTabReselected(tab) {
            if (tab === 0)
                list.scrollToStart();
        }
    }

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

        SessionReviewBanner {
            Layout.fillWidth: true
            review: page.shellState.sessionReview
            onConfirmed: page.host.shell.trigger("confirmSession", {})
            onRejected: page.host.shell.trigger("rejectSession", {})
        }

        TabList {
            id: list
            objectName: "chatList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: page.searching ? (page.showsLocalMatches ? matches : page.searchRows) : page.host.shell.dialogs
            onModelChanged: page.fabShown = true

            property real lastContentY: 0

            onContentYChanged: {
                const delta = contentY - lastContentY;
                if (Math.abs(delta) > 4) {
                    page.fabShown = delta < 0 || contentY <= originY + 4;
                    lastContentY = contentY;
                }
            }

            section.property: page.searching && !page.showsLocalMatches ? "section" : ""
            section.delegate: Item {
                id: sectionHeader
                required property string section
                width: ListView.view ? ListView.view.width : 0
                height: section.length > 0 ? 32 : 0
                visible: height > 0

                MD.Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: sectionHeader.section
                    typescale: MD.Token.typescale.title_small
                    color: MD.Token.color.primary
                    wrapMode: Text.NoWrap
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

                    TouchRow {
                        objectName: "archiveBack"
                        width: parent.width
                        height: visible ? 48 : 0
                        visible: page.archiveShown && !page.searching
                        leftPadding: 16
                        rightPadding: 16
                        onClicked: page.host.shell.trigger("closeArchive", {})

                        contentItem: Row {
                            spacing: 16

                            RowIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                text: MD.Token.icon.arrow_back
                                size: 24
                                color: MD.Token.color.on_surface
                            }

                            MD.Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: page.host.tr("OnegramChats.Archive", "Archived chats")
                                typescale: MD.Token.typescale.title_medium
                                color: MD.Token.color.on_surface
                                wrapMode: Text.NoWrap
                            }
                        }
                    }

                    FolderTabs {
                        width: parent.width
                        host: page.host
                        visible: !page.searching && !page.archiveShown && (page.shellState.folders?.length ?? 0) > 1
                    }

                    UnreadOnlyPanel {
                        width: parent.width
                        title: page.host.tr("ChatList.UnreadOnlyPanel.ShowAll", "Show All Chats")
                        subtitle: page.host.tr("ChatList.UnreadOnlyPanel.Info", "only unread chats shown")
                        shown: !page.searching && !page.archiveShown && page.shellState.unreadOnly === true
                        onClicked: page.host.shell.trigger("showAllChats", {})
                    }
                }
            }

            onAtYEndChanged: {
                if (atYEnd && count > 0 && !page.searching && !page.archiveShown)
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
                visible: page.searching ? page.shellState.searching && list.count === 0 : page.host.shell.dialogs.count === 0 && page.shellState.dialogsLoading
                indeterminate: true
                running: visible
            }

            EmptyState {
                objectName: "chatEmptyState"
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -48
                width: parent.width - 64
                visible: !page.searching && page.host.shell.dialogs.count === 0 && !page.shellState.dialogsLoading
                icon: page.filtered ? MD.Token.icon.folder : MD.Token.icon.forum
                title: page.filtered ? page.host.tr("Material.EmptyFolder", "No chats here yet") : page.host.tr("DialogList.NoMessagesTitle", "You have no conversations yet")
                subtitle: page.filtered ? "" : page.host.tr("Material.EmptyChatsText", "Start messaging by pressing the pencil button below.")
            }

            EmptyState {
                objectName: "chatSearchEmptyState"
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -48
                width: parent.width - 64
                visible: page.searching && !page.shellState.searching && list.count === 0
                icon: MD.Token.icon.search_off
                title: page.host.tr("Conversation.SearchNoResults", "No Results")
                subtitle: ""
            }
        }
    }

    MD.FAB {
        id: composeButton
        objectName: "composeButton"
        anchors.right: parent.right
        anchors.rightMargin: 16
        y: page.fabShown && !page.searching ? page.height - height - 16 : page.height + 8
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
