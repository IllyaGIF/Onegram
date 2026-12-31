import QtQuick

ListView {
    id: root

    property real lastOriginY: 0

    function scrollToStart() {
        cancelFlick();
        if (contentY - originY > height * 2)
            positionViewAtBeginning();
        else
            startAnimation.restart();
    }

    onMovementStarted: startAnimation.stop()

    NumberAnimation {
        id: startAnimation
        target: root
        property: "contentY"
        to: root.originY
        duration: 250
        easing.type: Easing.OutCubic
        onFinished: root.positionViewAtBeginning()
    }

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
