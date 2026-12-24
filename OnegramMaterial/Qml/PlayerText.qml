import QtQuick

Text {
    property real size: 14

    font.family: "Roboto"
    font.pixelSize: size
    topPadding: size * 263 / 2048
    bottomPadding: size * 55 / 2048
    elide: Text.ElideRight
    maximumLineCount: 1
    textFormat: Text.PlainText
}
