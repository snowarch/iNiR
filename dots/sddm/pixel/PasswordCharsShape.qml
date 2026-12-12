import QtQuick

// One password mark drawn as a Material shape. The drawing is the kit's StandaloneShape, which install copies in as
// shapes/; it is loaded by URL because the shell tree compiles this folder without that copy.
Item {
    id: root

    // 0=Clover4Leaf 1=Arrow 2=Pill 3=SoftBurst 4=Diamond 5=ClamShell 6=Pentagon
    property int shapeIndex: 0
    property color shapeColor: "#cba6f7"
    property real implicitSize: 18
    width: implicitSize
    height: implicitSize

    Loader {
        source: Qt.resolvedUrl("shapes/StandaloneShape.qml")
        onLoaded: {
            item.shapeIndex = Qt.binding(() => root.shapeIndex)
            item.shapeColor = Qt.binding(() => root.shapeColor)
            item.implicitSize = Qt.binding(() => root.implicitSize)
        }
    }
}
