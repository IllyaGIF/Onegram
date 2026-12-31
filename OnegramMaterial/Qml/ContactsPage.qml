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

    opacity: active ? 1 : 0
    scale: active ? 1 : 0.96
    visible: opacity > 0
    enabled: active

    Connections {
        target: page.host

        function onTabReselected(tab) {
            if (tab === 1)
                list.scrollToStart();
        }
    }

    MaterialFilterModel {
        id: matches
        sourceModel: page.host.shell.contacts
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

        TabList {
            id: list
            objectName: "contactList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: page.query.length > 0 ? matches : page.host.shell.contacts

            header: Rectangle {
                width: ListView.view ? ListView.view.width : 0
                height: searchBar.implicitHeight + 12
                z: 3
                color: MD.Token.color.surface

                SearchField {
                    id: searchBar
                    objectName: "contactSearch"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    hint: page.host.tr("Common.Search", "Search")
                    onSearchTextChanged: page.searchText = searchText
                }
            }

            section.property: "section"
            section.criteria: ViewSection.FullString
            section.delegate: Item {
                id: sectionHeader
                required property string section
                width: ListView.view ? ListView.view.width : 0
                height: page.query.length === 0 && section.length > 0 ? 28 : 0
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

            delegate: ContactRow {
                width: ListView.view.width
                host: page.host
            }

            footer: Item {
                width: ListView.view ? ListView.view.width : 0
                height: 80
            }

            MD.CircularIndicator {
                anchors.centerIn: parent
                visible: page.host.shellState.contactsLoading && page.host.shell.contacts.count === 0
                indeterminate: true
                running: visible
            }

            EmptyState {
                objectName: "contactSearchEmptyState"
                anchors.centerIn: parent
                width: parent.width - 64
                visible: page.query.length > 0 && page.host.shell.contacts.count > 0 && list.count === 0
                icon: MD.Token.icon.person_search
                title: page.host.tr("Conversation.SearchNoResults", "No Results")
                subtitle: ""
            }

            EmptyState {
                anchors.centerIn: parent
                width: parent.width - 64
                visible: !page.host.shellState.contactsLoading && page.host.shell.contacts.count === 0
                icon: MD.Token.icon.contacts
                title: page.host.tr("Material.EmptyContacts", "No contacts yet")
                subtitle: ""
            }
        }
    }

    MD.FAB {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 16
        icon.name: MD.Token.icon.person_add
        onClicked: page.host.shell.trigger("addContact", {})
    }
}
