import QtQuick

Image {
    property string cover
    property bool ready: false

    onStatusChanged: if (status === Image.Ready) ready = true
    onCoverChanged: if (cover.length === 0) ready = false

    source: cover.length > 0 ? cover + "/backdrop" : ""
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    cache: false
    smooth: true
    retainWhileLoading: true
}
