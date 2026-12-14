import QtQuick 2.15

// A clipped source for the family's effects. Moving the crop never asks the
// decoder for another image and leaves the clock and control masks in place.
Item {
    id: frame
    property var design: ({})
    property alias source: image.source
    readonly property real zoom: Math.max(1,Math.min(1.8,(design.zoom || 100)/100))
    clip: true
    Image {
        id: image
        width: frame.width*frame.zoom
        height: frame.height*frame.zoom
        x: (frame.width-width)*Math.max(0,Math.min(100,frame.design.focusX ?? 50))/100
        y: (frame.height-height)*Math.max(0,Math.min(100,frame.design.focusY ?? 50))/100
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(frame.width,frame.height)
        asynchronous: true
        cache: false
        // retainWhileLoading is Qt 6.10+; a static binding fails the whole theme on older Qt (Debian 13 ships 6.8).
        Component.onCompleted: if ("retainWhileLoading" in image) image.retainWhileLoading = true
    }
}
