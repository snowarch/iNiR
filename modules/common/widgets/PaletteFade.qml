import QtQuick

/**
 * PaletteFade - kept for families released before Recolour carried the colours themselves: it once covered a window with a
 * picture of its old colours and faded it out. It draws nothing.
 */
Item {
    property Item target: null
    property real radius: 0
    property bool active: false
    visible: false
}
