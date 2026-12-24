import QtQuick
import Qcm.Material as MD

Text {
    property bool fill: false
    property int size: 24

    width: size
    height: size
    font.family: fill ? MD.Token.font.icon_fill_family : MD.Token.font.icon_family
    font.pixelSize: size
    font.variableAxes: MD.Token.font.is_vf_icon ? { "FILL": fill ? 1 : 0 } : ({})
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    lineHeight: size
    lineHeightMode: Text.FixedHeight
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
}
