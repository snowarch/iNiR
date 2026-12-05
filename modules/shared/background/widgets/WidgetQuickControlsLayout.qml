pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services

// The quick-controls sheet of a widget drawn by the ii family (or a Material-design widget under
// iRiS): the widget's name and a close button, then its pages. Its width comes from its content,
// bounded by the screen.
ColumnLayout {
    id: root

    required property real availableWidth
    required property real availableHeight
    property string title: Translation.tr("Quick controls")
    property string glyph: "widgets"
    property color tint: FamilyStyle.accent
    property real regularWidth: 360
    property bool showCloseButton: true
    property bool embedded: false
    property bool navigationVisible: true
    function resetScroll(): void { viewport.contentY = 0 }
    signal closeRequested()

    readonly property var look: DesktopWidgetLook.look
    readonly property real d: root.look.density
    readonly property bool dense: availableHeight < 760
    readonly property bool wideDense: dense && availableWidth >= 480
    readonly property int optionColumns: wideDense ? 4 : 3
    readonly property int metricColumns: wideDense ? 4 : 2
    readonly property real naturalHeight: heading.implicitHeight + viewport.contentHeight + root.spacing
        + (root.navigationVisible ? navigation.implicitHeight + root.spacing : 0)
    readonly property real contentNaturalWidth: contentColumn.implicitWidth
    readonly property real resolvedWidth: {
        const safeWidth = Math.max(0, root.availableWidth)
        if (root.embedded) return safeWidth
        const natural = Math.max(Math.round(300 * root.d), root.regularWidth, root.contentNaturalWidth)
        return Math.min(safeWidth, Math.min(Math.round(440 * root.d), natural))
    }

    property alias navigationData: navigation.data
    default property alias contentData: contentColumn.data

    implicitWidth: resolvedWidth
    width: resolvedWidth
    spacing: Math.round(12 * root.d)

    RowLayout {
        id: heading
        Layout.fillWidth: true
        spacing: Math.round(8 * root.d)

        WidgetIdentityMark {
            glyph: root.glyph
            tint: root.tint
        }
        StyledText {
            Layout.fillWidth: true
            text: root.title
            elide: Text.ElideRight
            color: root.look.controlInk
            font.family: FamilyStyle.fontTitle
            font.pixelSize: root.look.sheetTitleSize
            font.weight: FamilyStyle.weight(Font.DemiBold)
        }
        WidgetEditAction {
            visible: root.showCloseButton
            iconName: "close"
            label: Translation.tr("Close")
            compact: true
            implicitHeight: Math.round(28 * root.d)
            iconSize: Math.round(16 * root.d)
            onClicked: root.closeRequested()
        }
    }

    ColumnLayout {
        id: navigation
        Layout.fillWidth: true
        visible: root.navigationVisible
    }

    Flickable {
        id: viewport
        Layout.fillWidth: true
        Layout.fillHeight: root.embedded
        Layout.preferredHeight: root.embedded ? Math.max(1, root.availableHeight) : contentColumn.implicitHeight
        interactive: root.embedded && contentHeight > height
        contentWidth: width
        contentHeight: contentColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: root.embedded
        readonly property Item focused: root.embedded && root.visible ? root.Window.activeFocusItem : null
        onFocusedChanged: {
            for (let item = viewport.focused; item; item = item.parent) {
                if (item !== contentColumn) continue
                const y = viewport.focused.mapToItem(contentColumn, 0, 0).y
                const low = y + viewport.focused.height - viewport.height
                viewport.contentY = Math.max(0, Math.min(viewport.contentHeight - viewport.height,
                    Math.max(low, Math.min(y, viewport.contentY))))
                break
            }
        }

        ColumnLayout {
            id: contentColumn
            width: viewport.width
            spacing: Math.round((root.embedded ? 12 : 14) * root.d)
        }
    }
}
