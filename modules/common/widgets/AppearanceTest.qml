import QtQuick
import qs.modules.common

Rectangle {
    width: 250
    height: 150

    color: Appearance.zzzEverywhere
        ? Appearance.zzz.bg1
        : Appearance.colors.colLayer1

    radius: Appearance.zzzEverywhere
        ? 4
        : Appearance.rounding.normal

    border.width: Appearance.zzzEverywhere ? 4 : 1

    border.color: Appearance.zzzEverywhere
        ? Appearance.zzz.accent
        : Appearance.colors.colOutline

    Text {
        anchors.centerIn: parent

        text: Appearance.zzzEverywhere
            ? "ZZZ IS ACTIVE"
            : "NORMAL APPEARANCE"

        color: Appearance.zzzEverywhere
            ? Appearance.zzz.onColor
            : Appearance.colors.colOnLayer1

        font.pixelSize: 16
    }
}
