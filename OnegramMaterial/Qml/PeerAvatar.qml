pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import Qcm.Material as MD

Item {
    id: root

    property string uri
    property string initials
    property int colorIndex: 0
    property bool saved: false
    property bool online: false
    property int size: 52

    readonly property var placeholderColors: ["#e17076", "#faa774", "#a695e7", "#7bc862", "#6ec9cb", "#65aadd", "#ee7aae"]
    readonly property color placeholderColor: {
        const base = Qt.color(placeholderColors[Math.abs(colorIndex) % placeholderColors.length]);
        return MD.Token.isDarkTheme ? Qt.darker(base, 1.2) : base;
    }

    implicitWidth: size
    implicitHeight: size

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.saved ? MD.Token.color.primary : root.placeholderColor
        visible: avatarImage.status !== Image.Ready

        MD.Text {
            anchors.centerIn: parent
            visible: !root.saved
            text: root.initials
            color: "#ffffff"
            typescale: root.size >= 48 ? MD.Token.typescale.title_medium : MD.Token.typescale.label_large
            prominent: true
            wrapMode: Text.NoWrap
            elide: Text.ElideNone
        }

        Loader {
            anchors.centerIn: parent
            active: root.saved
            sourceComponent: RowIcon {
                text: MD.Token.icon.bookmark
                fill: true
                size: Math.round(root.size * 0.46)
                color: MD.Token.color.on_primary
            }
        }
    }

    Image {
        id: avatarImage
        anchors.fill: parent
        visible: root.uri.length > 0 && !root.saved
        asynchronous: true
        cache: true
        smooth: true
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(Math.ceil(root.size * Screen.devicePixelRatio), Math.ceil(root.size * Screen.devicePixelRatio))
        source: visible ? MaterialImages.avatar(root.uri) : ""
    }

    Loader {
        readonly property int dotSize: Math.max(10, Math.round(root.size * 0.26))
        active: root.online
        x: root.size - dotSize + 1
        y: root.size - dotSize + 1
        sourceComponent: Rectangle {
            width: Math.max(10, Math.round(root.size * 0.26))
            height: width
            radius: width / 2
            color: MD.Token.color.primary
            border.width: 2
            border.color: MD.Token.color.surface
        }
    }
}
