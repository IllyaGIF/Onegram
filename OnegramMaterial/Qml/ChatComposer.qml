import QtQuick
import Qcm.Material as MD

Item {
    id: root

    property var host
    property bool canAttach: false
    property bool editing: false
    readonly property var pageState: host.pageState
    readonly property string keyboard: pageState.keyboard ?? ""
    readonly property bool hasCommands: pageState.hasCommands ?? false
    readonly property bool recording: pageState.recording ?? false
    readonly property real recordingLevel: pageState.recordingLevel ?? 0
    readonly property string trimmedText: (input.text + input.preeditText).trim()
    readonly property bool canSendText: trimmedText.length > 0
    readonly property bool canRecord: (pageState.canRecord ?? false) && !editing && !canSendText
    property bool recordingLocked: false
    property int recordedSeconds: 0

    function setText(value) {
        input.text = value;
        input.cursorPosition = input.length;
        if (root.editing)
            root.focusInput();
    }

    function insertEmoji(insertion) {
        const position = input.cursorPosition;
        input.insert(position, insertion.text);
        root.host.shell.trigger("emojiInserted", {
            "documentId": insertion.documentId,
            "position": position,
            "length": insertion.text.length
        });
    }

    function activateWindow() {
        if (!root.Window.active && root.Window.window !== null)
            root.Window.window.requestActivate();
        root.host.shell.trigger("composerFocused", {});
    }

    function focusInput() {
        root.activateWindow();
        input.forceActiveFocus();
        Qt.inputMethod.show();
    }

    function send() {
        if (!root.canSendText)
            return;
        Qt.inputMethod.commit();
        root.host.shell.trigger("send", { "text": input.text });
    }

    onRecordingChanged: {
        recordedSeconds = 0;
        if (!recording)
            recordingLocked = false;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.recording
        onTriggered: root.recordedSeconds += 1
    }

    implicitHeight: field.height + 12

    Rectangle {
        id: field
        anchors.left: parent.left
        anchors.right: trailingButton.left
        anchors.leftMargin: 8
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        height: Math.max(40, flick.height + 18)
        radius: 20
        color: MD.Token.color.surface_container_high
        visible: !root.recording

        MD.IconButton {
            id: stickerButton
            objectName: "chatStickers"
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (40 - height) / 2
            focusPolicy: Qt.NoFocus
            mdState.type: MD.Enum.IBtStandard
            icon.name: root.keyboard === "stickers" ? MD.Token.icon.keyboard : MD.Token.icon.mood
            icon.color: MD.Token.color.on_surface_variant
            onClicked: root.host.shell.trigger("toggleStickers", {})
        }

        Flickable {
            id: flick
            anchors.left: stickerButton.right
            anchors.right: commandsButton.visible ? commandsButton.left : (attachButton.visible ? attachButton.left : parent.right)
            anchors.leftMargin: 2
            anchors.rightMargin: commandsButton.visible || attachButton.visible ? 0 : 16
            anchors.verticalCenter: parent.verticalCenter
            height: Math.min(input.implicitHeight, 114)
            clip: true
            contentWidth: width
            contentHeight: input.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            function ensureVisible(rect) {
                if (contentY >= rect.y)
                    contentY = rect.y;
                else if (contentY + height <= rect.y + rect.height)
                    contentY = rect.y + rect.height - height;
            }

            TextEdit {
                id: input
                objectName: "chatInput"
                width: flick.width
                font.pixelSize: 16
                color: MD.Token.color.on_surface
                selectionColor: MD.Token.color.primary
                selectedTextColor: MD.Token.color.on_primary
                cursorDelegate: MD.CursorDelegate {}
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                inputMethodHints: Qt.ImhNone
                onCursorRectangleChanged: flick.ensureVisible(cursorRectangle)
                onTextChanged: root.host.shell.trigger("composerChanged", { "text": text })

                PointHandler {
                    onActiveChanged: {
                        if (active)
                            root.activateWindow();
                    }
                }
            }
        }

        MouseArea {
            anchors.left: flick.left
            anchors.right: flick.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            z: -1
            onClicked: root.focusInput()
        }

        Text {
            anchors.left: flick.left
            anchors.right: flick.right
            anchors.verticalCenter: flick.verticalCenter
            visible: input.length === 0 && input.preeditText.length === 0
            text: root.host.tr("Conversation.InputTextPlaceholder", "Message")
            font.pixelSize: 16
            color: MD.Token.color.on_surface_variant
            maximumLineCount: 1
            elide: Text.ElideRight
        }

        MD.IconButton {
            id: commandsButton
            objectName: "chatCommands"
            anchors.right: attachButton.visible ? attachButton.left : parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (40 - height) / 2
            visible: root.hasCommands && !root.editing && !root.canSendText
            focusPolicy: Qt.NoFocus
            mdState.type: MD.Enum.IBtStandard
            icon.name: root.keyboard === "commands" ? MD.Token.icon.keyboard : MD.Token.icon.apps
            icon.color: MD.Token.color.on_surface_variant
            onClicked: root.host.shell.trigger("toggleCommands", {})
        }

        MD.IconButton {
            id: attachButton
            objectName: "chatAttach"
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (40 - height) / 2
            visible: root.canAttach && !root.editing && !root.canSendText
            mdState.type: MD.Enum.IBtStandard
            icon.name: MD.Token.icon.attach_file
            icon.color: MD.Token.color.on_surface_variant
            onClicked: root.host.shell.trigger("attach", root.host.sourceRect(attachButton))
        }
    }

    Item {
        id: recordingBar
        objectName: "chatRecording"
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.right: trailingButton.left
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        height: 40
        visible: root.recording

        Rectangle {
            id: recordingDot
            anchors.verticalCenter: parent.verticalCenter
            width: 10
            height: 10
            radius: 5
            color: MD.Token.color.error
            opacity: root.recordedSeconds % 2 === 0 ? 1 : 0.3

            Behavior on opacity {
                NumberAnimation {
                    duration: MD.Token.duration.medium2
                }
            }
        }

        Text {
            id: recordingTime
            anchors.left: recordingDot.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: Math.floor(root.recordedSeconds / 60) + ":" + String(root.recordedSeconds % 60).padStart(2, "0")
            font.pixelSize: 16
            color: MD.Token.color.on_surface
        }

        Text {
            anchors.left: recordingTime.right
            anchors.leftMargin: 16
            anchors.right: parent.right
            anchors.rightMargin: 24
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.recordingLocked
            opacity: Math.max(0, 1 + recordArea.dragX / recordArea.cancelDistance)
            text: root.host.tr("Conversation.SlideToCancel", "Slide to cancel")
            font.pixelSize: 14
            color: MD.Token.color.on_surface_variant
            horizontalAlignment: Text.AlignHCenter
            maximumLineCount: 1
            elide: Text.ElideRight
        }

        MD.Button {
            objectName: "chatRecordCancel"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.recordingLocked
            mdState.type: MD.Enum.BtText
            text: root.host.tr("Common.Cancel", "Cancel")
            onClicked: root.host.shell.trigger("recordCancel", {})
        }
    }

    Rectangle {
        anchors.centerIn: trailingButton
        width: 44
        height: 44
        radius: 22
        scale: 1 + root.recordingLevel * 0.5
        visible: root.recording
        color: Qt.alpha(MD.Token.color.primary, 0.25)

        Behavior on scale {
            NumberAnimation {
                duration: MD.Token.duration.short2
            }
        }
    }

    RowIcon {
        anchors.horizontalCenter: trailingButton.horizontalCenter
        anchors.bottom: trailingButton.top
        anchors.bottomMargin: 6
        visible: root.recording && !root.recordingLocked
        text: MD.Token.icon.lock
        size: 18
        color: MD.Token.color.on_surface_variant
    }

    Item {
        id: trailingButton

        readonly property bool shown: root.canSendText || root.canRecord || root.recording

        anchors.right: parent.right
        anchors.rightMargin: shown ? 4 : 0
        anchors.bottom: field.bottom
        anchors.bottomMargin: (40 - height) / 2
        width: shown ? sendButton.implicitWidth : 4
        height: sendButton.implicitHeight

        MD.IconButton {
            id: sendButton
            objectName: "chatSend"
            anchors.fill: parent
            visible: root.canSendText || root.recordingLocked
            focusPolicy: Qt.NoFocus
            mdState.type: MD.Enum.IBtFilled
            icon.name: root.editing ? MD.Token.icon.check : MD.Token.icon.arrow_upward
            onClicked: {
                if (root.recordingLocked)
                    root.host.shell.trigger("recordFinish", {});
                else
                    root.send();
            }
        }

        MD.IconButton {
            objectName: "chatRecord"
            anchors.fill: parent
            visible: !sendButton.visible && trailingButton.shown
            focusPolicy: Qt.NoFocus
            mdState.type: root.recording ? MD.Enum.IBtFilled : MD.Enum.IBtStandard
            icon.name: MD.Token.icon.mic
        }

        MouseArea {
            id: recordArea

            readonly property real cancelDistance: 100
            readonly property real lockDistance: 60
            property real startX: 0
            property real startY: 0
            property real dragX: 0
            property bool started: false

            anchors.fill: parent
            enabled: !sendButton.visible && trailingButton.shown
            preventStealing: true

            function finish(action) {
                holdTimer.stop();
                dragX = 0;
                if (started)
                    root.host.shell.trigger(action, {});
                started = false;
            }

            onPressed: mouse => {
                startX = mouse.x;
                startY = mouse.y;
                dragX = 0;
                started = false;
                holdTimer.restart();
            }
            onPositionChanged: mouse => {
                if (!started)
                    return;
                dragX = Math.min(0, mouse.x - startX);
                if (dragX <= -cancelDistance)
                    finish("recordCancel");
                else if (root.recording && mouse.y - startY <= -lockDistance) {
                    started = false;
                    dragX = 0;
                    root.recordingLocked = true;
                }
            }
            onReleased: {
                if (holdTimer.running) {
                    holdTimer.stop();
                    root.host.shell.trigger("recordHint", {});
                } else {
                    finish("recordFinish");
                }
            }
            onCanceled: finish("recordCancel")

            Timer {
                id: holdTimer
                interval: 200
                onTriggered: {
                    recordArea.started = true;
                    root.host.shell.trigger("recordStart", {});
                }
            }
        }
    }
}
