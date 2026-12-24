import QtQuick
import Qcm.Material as MD

Rectangle {
    id: root

    property int count: 0
    property string label: count > 999 ? Math.floor(count / 1000) + "K" : String(count)
    property bool muted: false
    property bool emphasized: false
    property int size: 16
    property bool forced: false
    property bool animated: true

    readonly property color backgroundColor: emphasized ? MD.Token.color.error : (muted ? MD.Token.color.outline : MD.Token.color.primary)
    readonly property color foregroundColor: emphasized ? MD.Token.color.on_error : (muted ? MD.Token.color.surface : MD.Token.color.on_primary)

    visible: count > 0 || forced
    height: size
    width: Math.max(size, labelText.implicitWidth + (size >= 20 ? 12 : 8))
    radius: height / 2
    color: backgroundColor

    Behavior on width {
        enabled: root.animated

        NumberAnimation {
            duration: MD.Token.duration.short3
            easing: MD.Token.easing.standard
        }
    }

    MD.Text {
        id: labelText
        anchors.centerIn: parent
        text: root.label
        typescale: root.size >= 20 ? MD.Token.typescale.label_medium : MD.Token.typescale.label_small
        prominent: true
        color: root.foregroundColor
        wrapMode: Text.NoWrap
        elide: Text.ElideNone
    }
}
