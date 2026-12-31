pragma ComponentBehavior: Bound
import QtQuick
import Qcm.Material as MD

Item {
    id: root

    required property var shell

    readonly property var pageState: shell.state
    readonly property bool editing: pageState.editing ?? false
    readonly property real insetTop: pageState.insetTop ?? 0
    readonly property real insetBottom: pageState.insetBottom ?? 0
    readonly property real insetLeft: pageState.insetLeft ?? 0
    readonly property real insetRight: pageState.insetRight ?? 0
    readonly property bool reportsDisplay: pageState.reportsDisplay ?? false
    readonly property string searchHint: pageState.searchHint ?? ""
    readonly property string emptyText: pageState.emptyText ?? ""
    readonly property string emptyIcon: pageState.emptyIcon ?? ""
    readonly property string emptyComment: pageState.emptyComment ?? ""
    readonly property var chips: pageState.chips ?? []
    readonly property string bottomAction: pageState.bottomAction ?? ""
    readonly property bool fastScroll: pageState.fastScroll ?? false
    readonly property var searchCommand: pageState.searchCommand ?? ({})
    readonly property var tabs: pageState.tabs ?? []
    readonly property int selectedTab: pageState.selectedTab ?? 0
    readonly property bool loading: pageState.loading ?? false
    readonly property var reveal: pageState.reveal ?? ({})
    readonly property var pan: pageState.pan ?? ({})

    property bool panning: false
    readonly property bool scrolling: list.moving || panning

    onScrollingChanged: {
        root.shell.moving = scrolling;
        root.shell.trigger(scrolling ? "scrollStarted" : "scrollEnded", {});
    }

    readonly property bool compact: root.height <= 568
    property real headerBottom: -1
    readonly property bool headerVisible: headerBottom >= 0 && list.count > 0 && headerBottom - list.contentY > 8

    onHeaderVisibleChanged: root.shell.trigger("headerVisible", { "visible": headerVisible })

    property real turn: 0
    readonly property real avatarAngle: Math.round(turn * 2) / 2

    NumberAnimation on turn {
        from: 0
        to: 360
        duration: 20000
        loops: Animation.Infinite
        running: (root.pageState.avatarRotation ?? false) && (root.pageState.active ?? false) && root.headerVisible
        paused: running && (root.scrolling || rowsSettling.running)
    }

    Timer {
        id: rowsSettling
        interval: 500
    }

    function rowCreated() {
        rowsSettling.restart();
    }

    signal highlighted(string key)

    property var nativeItems: ({})
    property int nativeCount: 0
    property bool nativeLayoutPending: false

    property string dragKey
    property real dragPosition: 0
    property real dragOffset: 0
    property real dragPointer: 0

    function toneColor(tone, fallback) {
        switch (tone) {
        case "accent":
            return MD.Token.color.primary;
        case "error":
            return MD.Token.color.error;
        case "muted":
            return MD.Token.color.on_surface_variant;
        default:
            return fallback;
        }
    }

    function itemRect(item) {
        const origin = item.mapToItem(root, 0, 0);
        return {
            "x": origin.x,
            "y": origin.y,
            "width": item.width,
            "height": item.height
        };
    }

    function activate(cell, action, extra) {
        const payload = {
            "key": cell.key,
            "frame": root.itemRect(cell)
        };
        for (const name in extra ?? {})
            payload[name] = extra[name];
        root.shell.trigger(action, payload);
    }

    function adjust(cell, value, finished) {
        root.shell.trigger("adjust", {
            "key": cell.key,
            "value": value,
            "finished": finished
        });
    }

    function registerNative(key, item) {
        root.nativeItems[key] = item;
        root.nativeCount = Object.keys(root.nativeItems).length;
        root.scheduleNativeLayout();
    }

    function unregisterNative(key, item) {
        if (root.nativeItems[key] === item)
            delete root.nativeItems[key];
        root.nativeCount = Object.keys(root.nativeItems).length;
        root.scheduleNativeLayout();
    }

    function scheduleNativeLayout() {
        if (root.nativeLayoutPending)
            return;
        root.nativeLayoutPending = true;
        Qt.callLater(root.layoutNative);
    }

    function layoutNative() {
        root.nativeLayoutPending = false;
        const frames = [];
        for (const key in root.nativeItems) {
            const frame = root.itemRect(root.nativeItems[key]);
            frame.y += list.contentY;
            frame.key = key;
            frames.push(frame);
        }
        root.shell.trigger("nativeLayout", { "frames": frames, "offset": list.contentY });
    }

    function beginDrag(cell, offset) {
        root.dragOffset = offset;
        root.dragPosition = cell.y;
        root.dragPointer = cell.y - list.contentY + list.y + offset;
        root.dragKey = cell.key;
    }

    function updateDrag(pointer) {
        if (root.dragKey.length === 0)
            return;
        root.dragPointer = pointer;
        const position = pointer - list.y + list.contentY;
        root.dragPosition = position - root.dragOffset;
        const target = list.itemAt(list.width / 2, position) as FormRow;
        if (target === null || target.key === root.dragKey || !target.movable)
            return;
        const source = list.model.indexOfKey(root.dragKey);
        const middle = target.y + target.height / 2;
        if ((target.index > source && position > middle) || (target.index < source && position < middle)) {
            root.shell.trigger("move", {
                "key": root.dragKey,
                "target": target.key
            });
        }
    }

    function endDrag() {
        if (root.dragKey.length === 0)
            return;
        const key = root.dragKey;
        root.dragKey = "";
        root.shell.trigger("moveFinished", { "key": key });
    }

    function dismissKeyboard() {
        root.forceActiveFocus();
        Qt.inputMethod.hide();
    }

    onSearchCommandChanged: {
        if (searchCommand.clear ?? false)
            searchBar.searchText = "";
        if (searchCommand.focus ?? false)
            searchBar.focusInput();
    }

    onRevealChanged: {
        const row = list.model.indexOfKey(reveal.key ?? "");
        if (row >= 0)
            list.positionViewAtIndex(row, reveal.top ? ListView.Beginning : reveal.highlighted ? ListView.Center : ListView.Contain);
        else if (reveal.top ?? false)
            list.positionViewAtBeginning();
        if (row >= 0 && (reveal.highlighted ?? false))
            Qt.callLater(root.highlighted, reveal.key);
    }

    onPanChanged: {
        if (pan.finished ?? false) {
            if (Math.abs(pan.velocity ?? 0) > 100)
                list.flick(0, pan.velocity);
            else
                list.returnToBounds();
            panning = false;
            return;
        }
        panning = pan.delta !== undefined;
        const minimum = list.originY - list.topMargin;
        const maximum = Math.max(minimum, list.originY + list.contentHeight + list.bottomMargin - list.height);
        list.contentY = Math.max(minimum, Math.min(maximum, list.contentY - (pan.delta ?? 0)));
    }

    onWidthChanged: scheduleNativeLayout()
    onHeightChanged: scheduleNativeLayout()

    MD.MProp.textColor: MD.MProp.color.on_surface
    MD.MProp.backgroundColor: MD.MProp.color.surface

    property PageTheme pageTheme: PageTheme {
        pageState: root.pageState
    }

    Rectangle {
        anchors.fill: parent
        color: MD.Token.color.surface
    }

    Column {
        id: tools
        x: root.insetLeft
        y: root.insetTop
        width: root.width - root.insetLeft - root.insetRight

        Item {
            width: parent.width
            height: visible ? searchBar.implicitHeight + 12 : 0
            visible: root.searchHint.length > 0

            SearchField {
                id: searchBar
                objectName: "formSearch"
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 8
                hint: root.searchHint
                onSearchTextChanged: root.shell.trigger("query", { "text": searchText })
            }
        }

        FormChips {
            width: parent.width
            chips: root.chips
            onRemoved: key => root.shell.trigger("chip", { "key": key })
        }

        FormTabs {
            width: parent.width
            tabs: root.tabs
            selectedTab: root.selectedTab
            onActivated: index => root.shell.trigger("tab", { "index": index })
        }
    }

    ListView {
        id: list
        objectName: "formList"
        anchors.fill: parent
        anchors.topMargin: root.insetTop + tools.height
        anchors.leftMargin: root.insetLeft
        anchors.rightMargin: root.insetRight
        clip: true
        topMargin: root.headerBottom >= 0 ? 0 : 8
        bottomMargin: root.insetBottom + (root.bottomAction.length > 0 ? 104 : 24)
        cacheBuffer: 3200
        interactive: root.dragKey.length === 0
        boundsBehavior: Flickable.DragAndOvershootBounds
        model: root.shell.list("rows")
        section.property: "section"

        delegate: FormRow {
            page: root
            width: list.width
        }

        readonly property bool nearEnd: contentY + height * 2 > originY + contentHeight

        displaced: root.dragKey.length > 0 ? dragShift : null

        property Transition dragTransition: Transition {
            id: dragShift

            NumberAnimation {
                properties: "y"
                duration: MD.Token.duration.short4
                easing: MD.Token.easing.standard
            }
        }

        onContentYChanged: {
            if (root.nativeCount > 0)
                root.shell.trigger("nativeScroll", { "offset": contentY });
        }
        onNearEndChanged: Qt.callLater(root.requestMore)
        onMovementEnded: root.requestMore()
        onMovementStarted: root.dismissKeyboard()
        onCountChanged: Qt.callLater(root.requestMore)
    }

    MD.CircularIndicator {
        anchors.horizontalCenter: list.horizontalCenter
        y: list.y + (list.height - root.insetBottom - height) / 2
        visible: root.loading && list.count === 0
        running: visible
    }

    EmptyState {
        anchors.horizontalCenter: list.horizontalCenter
        y: list.y + Math.max(24, (list.height - root.insetBottom - height) / 2)
        width: Math.min(320, list.width - 64)
        visible: !root.loading && list.count === 0 && root.emptyText.length > 0
        icon: root.emptyIcon
        title: root.emptyText
        subtitle: root.emptyComment
    }

    FormFastScroller {
        anchors.right: list.right
        y: list.y + 8
        height: list.height - root.insetBottom - 16
        view: list
        active: root.fastScroll
        onEngaged: root.dismissKeyboard()
    }

    MD.Button {
        id: bottomButton

        property string title

        objectName: "formBottomAction"
        anchors.horizontalCenter: list.horizontalCenter
        width: Math.min(list.width - 32, 420)
        height: 56
        y: root.height - (root.bottomAction.length > 0 ? root.insetBottom + 16 + height : 0)
        visible: y < root.height
        mdState.type: MD.Enum.BtFilled
        text: title
        onClicked: root.shell.trigger("bottomAction", {})

        Behavior on y {
            NumberAnimation {
                duration: MD.Token.duration.medium1
                easing: MD.Token.easing.standard
            }
        }

        Binding on title {
            when: root.bottomAction.length > 0
            value: root.bottomAction
            restoreMode: Binding.RestoreNone
        }
    }

    function requestMore() {
        if (list.count > 0 && list.contentY + list.height * 2 > list.originY + list.contentHeight)
            root.shell.trigger("loadMore", {});
    }

    Timer {
        interval: 16
        repeat: true
        running: root.dragKey.length > 0
        onTriggered: {
            const edge = 56;
            const top = root.dragPointer - list.y;
            const bottom = list.y + list.height - root.insetBottom - root.dragPointer;
            const minimum = list.originY - list.topMargin;
            const maximum = Math.max(minimum, list.originY + list.contentHeight + list.bottomMargin - list.height);
            let step = 0;
            if (top < edge)
                step = -Math.min(8, (edge - top) / 6);
            else if (bottom < edge)
                step = Math.min(8, (edge - bottom) / 6);
            if (step === 0)
                return;
            list.contentY = Math.max(minimum, Math.min(maximum, list.contentY + step));
            root.updateDrag(root.dragPointer);
        }
    }
}
