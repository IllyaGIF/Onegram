import QtQuick
import Qcm.Material as MD

Item {
    id: root

    property var host
    property bool canAttach: false
    property bool editing: false
    readonly property string trimmedText: (input.text + input.preeditText).trim()
    readonly property bool canSendText: trimmedText.length > 0

    function setText(value) {
        input.text = value;
        input.cursorPosition = input.length;
        if (root.editing)
            root.focusInput();
    }

    function activateWindow() {
        if (!root.Window.active && root.Window.window !== null)
            root.Window.window.requestActivate();
    }

    function focusInput() {
        root.activateWindow();
        input.forceActiveFocus();
    }

    function send() {
        if (!root.canSendText)
            return;
        Qt.inputMethod.commit();
        root.host.shell.trigger("send", { "text": input.text });
    }

    implicitHeight: field.height + 12

    Rectangle {
        id: field
        anchors.left: parent.left
        anchors.right: sendButton.visible ? sendButton.left : parent.right
        anchors.leftMargin: 8
        anchors.rightMargin: sendButton.visible ? 4 : 8
        anchors.verticalCenter: parent.verticalCenter
        height: Math.max(40, flick.height + 18)
        radius: 20
        color: MD.Token.color.surface_container_high

        Flickable {
            id: flick
            anchors.left: parent.left
            anchors.right: attachButton.visible ? attachButton.left : parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: attachButton.visible ? 0 : 16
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
            anchors.left: parent.left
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

    MD.IconButton {
        id: sendButton
        objectName: "chatSend"
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.bottom: field.bottom
        anchors.bottomMargin: (40 - height) / 2
        visible: root.canSendText
        focusPolicy: Qt.NoFocus
        mdState.type: MD.Enum.IBtFilled
        icon.name: root.editing ? MD.Token.icon.check : MD.Token.icon.arrow_upward
        onClicked: root.send()
    }
}
