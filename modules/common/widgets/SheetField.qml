// Text input for shared sheets, using the active family's metrics and focus.
import QtQuick
import QtQuick.Controls.Basic as C
import qs.modules.common

C.TextField {
    id: field
    implicitHeight: Math.max(36, contentHeight + 14)
    leftPadding: 13
    rightPadding: 13
    color: FamilyStyle.text
    placeholderTextColor: FamilyStyle.textSecondary
    selectionColor: FamilyStyle.accent
    selectedTextColor: FamilyStyle.inkOnAccent
    font.family: FamilyStyle.fontMain
    font.pixelSize: FamilyStyle.typeLabel
    Accessible.name: placeholderText
    background: Rectangle {
        radius: FamilyStyle.radiusRow
        color: field.hovered ? FamilyStyle.fillHover : FamilyStyle.fillQuiet
        border.width: field.activeFocus ? 1 : 0
        border.color: FamilyStyle.accent
    }
}
