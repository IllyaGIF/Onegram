import QtQuick

ListView {
    id: root

    property real lastOriginY: 0

    clip: true
    boundsBehavior: Flickable.DragAndOvershootBounds
    cacheBuffer: 240
    reuseItems: true
    headerPositioning: ListView.PullBackHeader

    onOriginYChanged: {
        const atStart = !moving && contentY <= lastOriginY + 4;
        lastOriginY = originY;
        if (atStart)
            Qt.callLater(root.positionViewAtBeginning);
    }
}
