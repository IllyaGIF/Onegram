pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

Item {
    id: root

    required property var shell

    readonly property var shellState: shell.state
    readonly property int currentTab: shellState.currentTab
    readonly property real insetTop: shellState.insetTop
    readonly property real insetBottom: shellState.insetBottom
    readonly property real insetLeft: shellState.insetLeft
    readonly property real insetRight: shellState.insetRight
    readonly property int navigationHeight: height < 600 ? 56 : 64

    function tr(key, fallback) {
        const strings = root.shellState.strings;
        const value = strings ? strings[key] : undefined;
        return value !== undefined && value !== null && value !== "" ? value : fallback;
    }

    function sourceRect(item) {
        const origin = item.mapToItem(null, 0, 0);
        return {
            "x": origin.x,
            "y": origin.y,
            "width": item.width,
            "height": item.height
        };
    }

    signal tabReselected(int tab)

    function selectTab(index) {
        if (index === root.currentTab)
            root.tabReselected(index);
        else
            root.shell.trigger("selectTab", { "index": index });
    }

    component TabPage: Loader {
        id: tabPage

        required property int tab
        required property Component page
        readonly property bool selected: root.currentTab === tab

        anchors.fill: parent
        active: false
        sourceComponent: page

        onSelectedChanged: {
            if (selected)
                active = true;
        }
        Component.onCompleted: {
            if (selected)
                active = true;
        }
    }

    function reportTab() {
        root.shell.trigger("tabSelected", { "tab": root.tabKeys[root.currentTab], "navigationHeight": navigation.height });
        if (root.currentTab === 1)
            root.shell.trigger("contactsVisible", {});
        else if (root.currentTab === 2)
            root.shell.trigger("settingsVisible", {});
    }

    onCurrentTabChanged: reportTab()

    readonly property real navigationExtent: navigation.height

    onNavigationExtentChanged: root.shell.trigger("navigationHeight", { "navigationHeight": root.navigationExtent })

    readonly property var tabKeys: ["chats", "contacts", "settings", "profile"]
    readonly property var tabs: (shellState.mainTabs ?? ["chats", "contacts", "settings"]).map(key => root.tabKeys.indexOf(key)).filter(tab => tab >= 0)
    readonly property bool hasProfileTab: tabs.indexOf(3) >= 0

    onTabsChanged: {
        if (root.tabs.length > 0 && root.tabs.indexOf(root.currentTab) < 0)
            root.selectTab(root.tabs[0]);
    }

    function tabTitle(tab) {
        switch (tab) {
        case 0:
            return root.tr("DialogList.TabTitle", "Chats");
        case 1:
            return root.tr("Contacts.TabTitle", "Contacts");
        case 2:
            return root.tr("Settings.TabTitle", "Settings");
        default:
            return root.tr("OnegramProfile.TabTitle", "Profile");
        }
    }

    function tabIcon(tab) {
        switch (tab) {
        case 0:
            return MD.Token.icon.chat;
        case 1:
            return MD.Token.icon.person;
        case 2:
            return MD.Token.icon.settings;
        default:
            return MD.Token.icon.account_circle;
        }
    }

    function openProfile() {
        if (root.hasProfileTab)
            root.selectTab(3);
        else
            root.shell.trigger("openProfile", {});
    }

    MD.MProp.textColor: MD.MProp.color.on_surface
    MD.MProp.backgroundColor: MD.MProp.color.surface

    property PageTheme pageTheme: PageTheme {
        pageState: root.shellState
    }

    Rectangle {
        anchors.fill: parent
        color: MD.Token.color.surface
    }

    Item {
        id: pages
        anchors.top: parent.top
        anchors.topMargin: root.insetTop
        anchors.left: parent.left
        anchors.leftMargin: root.insetLeft
        anchors.right: parent.right
        anchors.rightMargin: root.insetRight
        anchors.bottom: navigation.top

        TabPage {
            tab: 0
            page: ChatsPage {
                host: root
                active: root.currentTab === 0
            }
        }

        TabPage {
            tab: 1
            page: ContactsPage {
                host: root
                active: root.currentTab === 1
            }
        }

        TabPage {
            tab: 2
            page: SettingsPage {
                host: root
                active: root.currentTab === 2
            }
        }
    }

    Rectangle {
        id: navigation
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.navigationHeight + root.insetBottom
        color: MD.Token.color.surface_container

        Row {
            id: navigationItems
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.leftMargin: root.insetLeft
            anchors.right: parent.right
            anchors.rightMargin: root.insetRight
            height: root.navigationHeight

            Repeater {
                model: root.tabs

                Item {
                    id: tabCell

                    required property int modelData
                    readonly property bool profile: modelData === 3

                    width: navigationItems.width / root.tabs.length
                    height: navigationItems.height

                    MD.BarItem {
                        id: barItem
                        objectName: "navigationTab" + tabCell.modelData
                        anchors.fill: parent
                        anchors.topMargin: root.navigationHeight < 64 ? 3 : 4
                        anchors.bottomMargin: root.navigationHeight < 64 ? 1 : 4
                        icon.name: root.tabIcon(tabCell.modelData)
                        text: root.tabTitle(tabCell.modelData)
                        selected: root.currentTab === tabCell.modelData
                        onSelectionRequested: {
                            if (!held || root.currentTab !== tabCell.modelData)
                                root.selectTab(tabCell.modelData);
                        }

                        property bool held: false

                        TapHandler {
                            enabled: tabCell.modelData === 0 && root.currentTab === 0
                            onPressedChanged: {
                                if (pressed)
                                    barItem.held = false;
                            }
                            onLongPressed: {
                                barItem.held = true;
                                root.shell.trigger("allChatsActions", root.sourceRect(barItem));
                            }
                        }
                    }

                    Loader {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: barItem.y + 4
                        active: tabCell.profile
                        sourceComponent: PeerAvatar {
                            size: 24
                            uri: root.shellState.account.avatar ?? ""
                            initials: root.shellState.account.initials ?? ""
                            colorIndex: root.shellState.account.colorIndex ?? 0
                        }
                    }

                    UnreadBadge {
                        x: tabCell.width / 2 + 6
                        y: 4
                        count: tabCell.modelData === 0 ? root.shellState.unreadCount : 0
                        emphasized: true
                    }
                }
            }
        }
    }
}
