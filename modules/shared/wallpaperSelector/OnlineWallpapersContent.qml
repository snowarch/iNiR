pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.glyph
import qs.modules.common.widgets
import qs.modules.shared.background.edit as Edit

// Material's face of the online gallery, and any family's without its own: a search bar, the sources as tabs, the
// pictures, and beside them a supporting pane that is the chosen one: large, what it is, and what to do with it.
Item {
    id: root

    required property var host
    readonly property real d: FamilyStyle.density
    readonly property int pad: Math.round(20 * root.d)
    readonly property int gap: Math.round(12 * root.d)
    readonly property bool narrow: root.width < 1000 * root.d
    readonly property color tone: FamilyStyle.p ? FamilyStyle.tintFill(FamilyStyle.accent)
        : Appearance.zzzEverywhere ? Appearance.zzz.sticker : Appearance.editorialEverywhere ? Appearance.editorial.field : Appearance.colors.colSecondaryContainer
    readonly property color toneInk: FamilyStyle.p ? FamilyStyle.accent
        : Appearance.zzzEverywhere ? Appearance.zzz.inkOnSticker : Appearance.editorialEverywhere ? Appearance.editorial.fieldInk : Appearance.colors.colOnSecondaryContainer
    // A pill, but in the styles that keep their own corner.
    function pill(tall: real): real {
        if (FamilyStyle.p) return FamilyStyle.radiusRow > 0 ? tall / 2 : 0
        return Appearance.zzzEverywhere ? Appearance.zzz.controlRadius : Appearance.regaliaEverywhere ? Appearance.regalia.controlRadius
            : Appearance.editorialEverywhere ? Appearance.rounding.small : tall / 2
    }

    function focusField(): void { field.forceActiveFocus(); field.selectAll() }
    function focusPictures(): void { mosaic.forceActiveFocus() }
    function toStart(): void { mosaic.toStart() }

    StyledRectangularShadow { target: sheet; visible: FamilyStyle.p === null }
    Item {
        id: sheet
        anchors.fill: parent
        readonly property real radius: FamilyStyle.radiusSheet
        Loader {
            anchors.fill: parent
            active: FamilyStyle.p === null
            // No compositor blur reaches this layer: a glass style's fill would show what is under it sharp.
            sourceComponent: PanelSurface { elevation: 2; cardStyle: true; opaqueSurface: true; radiusOverride: FamilyStyle.radiusSheet }
        }
        Rectangle {
            anchors.fill: parent
            visible: FamilyStyle.p !== null
            radius: FamilyStyle.radiusSheet
            color: FamilyStyle.bodySurface
            border.width: 1
            border.color: FamilyStyle.border
        }
    }

    component Chip: RippleButton {
        id: chip
        property string label: ""
        implicitHeight: Math.round(32 * root.d)
        implicitWidth: Math.ceil(chipLabel.implicitWidth) + Math.round(28 * root.d)
        buttonRadius: root.pill(height)
        colBackground: FamilyStyle.fill
        colBackgroundHover: FamilyStyle.fillHover
        colBackgroundToggled: root.tone
        colBackgroundToggledHover: root.tone
        enabled: !root.host.waiting
        Accessible.name: chip.label
        contentItem: StyledText {
            id: chipLabel
            text: chip.label
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            font.pixelSize: FamilyStyle.typeMeta
            font.weight: FamilyStyle.weight(Font.Medium)
            color: chip.toggled ? root.toneInk : FamilyStyle.text
        }
    }

    ColumnLayout {
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: pane.left; margins: root.pad; rightMargin: root.pad }
        spacing: root.gap

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.round(48 * root.d)
            radius: root.pill(height)
            color: field.hovered || field.activeFocus ? FamilyStyle.fillHover : FamilyStyle.fill
            Behavior on color { enabled: FamilyStyle.motionEnabled; ColorAnimation { duration: FamilyStyle.feedbackDuration } }
            RippleButton {
                id: go
                anchors { left: parent.left; leftMargin: Math.round(6 * root.d); verticalCenter: parent.verticalCenter }
                implicitWidth: Math.round(36 * root.d)
                implicitHeight: implicitWidth
                buttonRadius: root.pill(height)
                colBackground: "transparent"
                Accessible.name: Translation.tr("Search")
                onClicked: root.host.look(field.text)
                contentItem: MaterialSymbol {
                    text: "search"
                    iconSize: Math.round(20 * root.d)
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: field.activeFocus ? FamilyStyle.accent : FamilyStyle.textSecondary
                }
            }
            C.TextField {
                id: field
                anchors { left: go.right; right: wipe.left; top: parent.top; bottom: parent.bottom }
                leftPadding: Math.round(6 * root.d)
                background: null
                enabled: !root.host.waiting
                placeholderText: Translation.tr("Search %1").arg(root.host.sourceName)
                text: root.host.typed
                color: FamilyStyle.text
                placeholderTextColor: FamilyStyle.textSecondary
                selectionColor: FamilyStyle.accent
                selectedTextColor: FamilyStyle.inkOnAccent
                font.family: FamilyStyle.fontMain
                font.pixelSize: FamilyStyle.typeLabel
                Accessible.name: placeholderText
                onTextEdited: root.host.typed = text
                onAccepted: root.host.look(text)
                Keys.onDownPressed: root.focusPictures()
            }
            RippleButton {
                id: wipe
                anchors { right: parent.right; rightMargin: Math.round(6 * root.d); verticalCenter: parent.verticalCenter }
                visible: field.text.length > 0
                implicitWidth: Math.round(36 * root.d)
                implicitHeight: implicitWidth
                buttonRadius: root.pill(height)
                colBackground: "transparent"
                Accessible.name: Translation.tr("Clear")
                onClicked: { root.host.look(""); root.focusField() }
                contentItem: MaterialSymbol {
                    text: "close"
                    iconSize: Math.round(18 * root.d)
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: FamilyStyle.textSecondary
                }
            }
        }

        // The sources, the pictures' first and then the live ones, with the line under the one on show.
        Item {
            Layout.fillWidth: true
            implicitHeight: Math.round(38 * root.d)
            ListView {
                id: tabs
                anchors.fill: parent
                orientation: ListView.Horizontal
                boundsBehavior: Flickable.StopAtBounds
                model: root.host.sources
                currentIndex: root.host.providers.indexOf(root.host.provider)
                highlightMoveDuration: FamilyStyle.moveDuration
                highlightResizeDuration: FamilyStyle.moveDuration
                highlightFollowsCurrentItem: true
                // The source on show is always in sight, with the ones beside it.
                function show(): void {
                    const from = tabs.contentX
                    slide.stop()
                    tabs.positionViewAtIndex(tabs.currentIndex, ListView.Center)
                    slide.to = tabs.contentX
                    if (from === slide.to || !FamilyStyle.motionEnabled) return
                    tabs.contentX = from
                    slide.restart()
                }
                onCurrentIndexChanged: Qt.callLater(tabs.show)
                onWidthChanged: Qt.callLater(tabs.show)
                onContentWidthChanged: Qt.callLater(tabs.show)
                NumberAnimation { id: slide; target: tabs; property: "contentX"; duration: FamilyStyle.moveDuration; easing.type: Easing.OutCubic }
                activeFocusOnTab: true
                Keys.onLeftPressed: root.host.nextSource(-1)
                Keys.onRightPressed: root.host.nextSource(1)
                layer.enabled: tabsEdge.active
                layer.effect: EdgeMask { maskSource: tabsEdge.mask }
                highlight: Item {
                    Rectangle {
                        anchors { bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: Math.round(11 * root.d); rightMargin: Math.round(11 * root.d) }
                        height: Math.round(3 * root.d)
                        topLeftRadius: Math.min(height, root.pill(2 * height))
                        topRightRadius: topLeftRadius
                        color: FamilyStyle.accent
                    }
                }
                delegate: MouseArea {
                    id: tab
                    required property var modelData
                    required property int index
                    readonly property bool buttonHovered: tab.containsMouse
                    readonly property bool on: tab.index === tabs.currentIndex
                    width: Math.ceil(tabRow.implicitWidth) + Math.round(22 * root.d)
                    height: tabs.height
                    hoverEnabled: true
                    enabled: !root.host.waiting
                    cursorShape: Qt.PointingHandCursor
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: tab.modelData.label
                    Accessible.checked: tab.on
                    onClicked: root.host.chooseSource(tab.modelData.value)
                    onWheel: wheel => tabs.contentX = Math.max(0, Math.min(tabs.contentWidth - tabs.width, tabs.contentX - (wheel.angleDelta.y || wheel.angleDelta.x)))
                    Rectangle {
                        anchors { fill: parent; bottomMargin: Math.round(4 * root.d) }
                        radius: FamilyStyle.radiusRow
                        color: tab.containsMouse || (tab.on && tabs.activeFocus) ? FamilyStyle.fillHover : "transparent"
                        Behavior on color { enabled: FamilyStyle.motionEnabled; ColorAnimation { duration: FamilyStyle.feedbackDuration } }
                    }
                    Row {
                        id: tabRow
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -Math.round(2 * root.d)
                        spacing: Math.round(6 * root.d)
                        MaterialSymbol {
                            visible: tab.modelData.live
                            anchors.verticalCenter: parent.verticalCenter
                            text: "motion_photos_on"
                            iconSize: Math.round(15 * root.d)
                            fill: tab.on ? 1 : 0
                            color: tabName.color
                        }
                        StyledText {
                            id: tabName
                            anchors.verticalCenter: parent.verticalCenter
                            text: tab.modelData.label
                            font.pixelSize: FamilyStyle.typeLabel
                            font.weight: FamilyStyle.weight(Font.Medium)
                            color: tab.on ? FamilyStyle.accent : FamilyStyle.textSecondary
                        }
                        // The ones the quick picker lists too.
                        Rectangle {
                            visible: tab.modelData.picked
                            width: Math.round(4 * root.d)
                            height: width
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: tab.on ? FamilyStyle.accent : FamilyStyle.textTertiary
                        }
                    }
                    StyledToolTip { text: Translation.tr("Every catalog. A dot marks the ones your picker lists.") }
                }
            }
            Edit.ScrollEdgeFade { id: tabsEdge; anchors.fill: tabs; flick: tabs; horizontal: true; blurs: false; reach: Math.round(40 * root.d) }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(16 * root.d)
            ListView {
                id: ideas
                Layout.fillWidth: true
                implicitHeight: Math.round(32 * root.d)
                orientation: ListView.Horizontal
                spacing: Math.round(6 * root.d)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.host.ideas
                delegate: Chip {
                    required property var modelData
                    label: modelData.label
                    toggled: modelData.value === root.host.query
                    onClicked: root.host.look(toggled ? "" : modelData.value)
                }
            }
            Row {
                spacing: Math.round(2 * root.d)
                Repeater {
                    model: root.host.fits
                    delegate: Chip {
                        id: fitChip
                        required property var modelData
                        required property int index
                        readonly property real outer: root.pill(height)
                        readonly property real inner: Math.min(outer, Math.round(6 * root.d))
                        label: modelData.label
                        toggled: root.host.fit === modelData.value
                        implicitWidth: Math.max(Math.round(48 * root.d), Math.ceil(contentItem.implicitWidth) + Math.round(24 * root.d))
                        buttonRadius: fitChip.toggled ? fitChip.outer : fitChip.inner
                        onClicked: root.host.setFit(modelData.value)
                    }
                }
            }
        }

        CatalogMosaic {
            id: mosaic
            Layout.fillWidth: true
            Layout.fillHeight: true
            enabled: !root.host.waiting
            images: root.host.images
            current: root.host.index
            loading: root.host.busy
            rowHeight: Math.round(Math.max(150, Math.min(210, root.height * 0.24)) * root.d)
            gap: Math.round(6 * root.d)
            radius: FamilyStyle.radiusRow
            inset: Math.round(7 * root.d)
            chosenRadius: FamilyStyle.radiusTile
            ground: FamilyStyle.fillQuiet
            onPicked: index => root.host.index = index
            onOpened: root.host.togglePreview()
            onEnded: root.host.more()
            // Chosen, a picture draws in and leaves its place filled around it.
            mark: Item {
                readonly property var tile: parent?.tile ?? null
                Rectangle {
                    anchors.fill: parent
                    z: -1
                    radius: FamilyStyle.radiusTile
                    color: "transparent"
                    border.width: Math.round(3 * root.d)
                    border.color: FamilyStyle.accent
                    opacity: parent.tile?.drawn ?? 0
                }
            }
            foot: Item {
                implicitHeight: root.host.busy || root.host.failed || root.host.hasMore ? Math.round(48 * root.d) : 0
                SheetButton {
                    anchors.centerIn: parent
                    visible: parent.implicitHeight > 0
                    enabled: !root.host.busy
                    label: root.host.busy ? Translation.tr("Loading…") : root.host.failed ? Translation.tr("Retry") : Translation.tr("More")
                    onClicked: root.host.failed ? root.host.retry() : root.host.more()
                }
            }
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width, Math.round(360 * root.d))
                visible: root.host.images.length === 0 && !root.host.busy
                spacing: root.gap
                LitGlyph {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.round(132 * root.d)
                    Layout.preferredHeight: Math.round(132 * root.d)
                    glyph: root.host.emptyGlyph
                    ground: "transparent"
                    paper: FamilyStyle.light
                    tint: FamilyStyle.accent
                    warmth: FamilyStyle.secondaryAccent
                    surface: "settings"
                    compact: true
                }
                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: root.host.emptyText
                    textFormat: Text.PlainText
                    font.pixelSize: FamilyStyle.typeLabel
                    color: FamilyStyle.textSecondary
                }
                SheetButton {
                    Layout.alignment: Qt.AlignHCenter
                    visible: root.host.failed
                    label: Translation.tr("Retry")
                    onClicked: root.host.retry()
                }
            }
        }
    }

    component EdgeMask: MultiEffect { maskEnabled: true; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }

    Rectangle {
        id: pane
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: Math.round(10 * root.d) }
        width: Math.round((root.narrow ? 288 : Math.min(420, root.width / root.d * 0.29)) * root.d)
        radius: FamilyStyle.concentric(FamilyStyle.radiusSheet, Math.round(10 * root.d), FamilyStyle.radiusCard)
        color: FamilyStyle.fill

        ClippingRectangle {
            id: frame
            anchors { left: parent.left; right: parent.right; top: parent.top }
            readonly property real ratio: mosaic.ratioOf(root.host.selected)
            height: Math.round(Math.max(pane.height * 0.42, Math.min(width / Math.max(0.8, frame.ratio), pane.height * 0.52)))
            Behavior on height { enabled: FamilyStyle.motionEnabled; NumberAnimation { duration: FamilyStyle.moveDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: FamilyStyle.moveCurve } }
            radius: pane.radius
            color: FamilyStyle.fillQuiet
            CatalogPicture {
                id: picture
                anchors.fill: parent
                entry: root.host.selected
                playing: !root.host.enlarged
            }
            GlyphField {
                anchors.fill: parent
                source: picture
                active: picture.ready && !picture.moving
                tint: FamilyStyle.accent
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.host.togglePreview() }
        }
        component OnPicture: RippleButton {
            id: over
            property string glyph: ""
            property string tip: ""
            implicitWidth: Math.round(36 * root.d)
            implicitHeight: implicitWidth
            buttonRadius: root.pill(height)
            colBackground: Qt.rgba(0, 0, 0, 0.5)
            colBackgroundHover: Qt.rgba(0, 0, 0, 0.68)
            Accessible.name: over.tip
            contentItem: MaterialSymbol {
                text: over.glyph
                iconSize: Math.round(20 * root.d)
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: FamilyStyle.onMedia
            }
            StyledToolTip { text: over.tip }
        }
        OnPicture {
            anchors { right: parent.right; top: parent.top; margins: Math.round(10 * root.d) }
            glyph: "close"
            tip: Translation.tr("Close")
            onClicked: root.host.dismiss()
        }
        OnPicture {
            anchors { right: frame.right; bottom: frame.bottom; margins: Math.round(10 * root.d) }
            visible: !!root.host.selected
            glyph: "open_in_full"
            tip: Translation.tr("Preview")
            onClicked: root.host.togglePreview()
        }

        Column {
            id: words
            anchors { left: parent.left; right: parent.right; top: frame.bottom; margins: Math.round(18 * root.d) }
            spacing: Math.round(6 * root.d)
            StyledText {
                width: parent.width
                text: root.host.warning || (root.host.selected ? root.host.title : Translation.tr("Online wallpapers"))
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: root.host.warning ? FamilyStyle.danger : FamilyStyle.textStrong
                font.family: FamilyStyle.fontTitle
                font.pixelSize: Math.round(FamilyStyle.typeTitle * 1.2)
                font.weight: FamilyStyle.weight(Font.DemiBold)
            }
            StyledText {
                width: parent.width
                visible: text.length > 0
                text: root.host.facts.join(" · ")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: FamilyStyle.textSecondary
                font.pixelSize: FamilyStyle.typeMeta
            }
        }
        Flow {
            anchors { left: parent.left; right: parent.right; top: words.bottom; bottom: actions.top; leftMargin: Math.round(18 * root.d); rightMargin: Math.round(18 * root.d); topMargin: Math.round(14 * root.d); bottomMargin: root.gap }
            spacing: Math.round(6 * root.d)
            clip: true
            Repeater {
                model: root.host.tags.slice(root.host.selected?.title ? 0 : 1, 9)
                delegate: Chip {
                    required property string modelData
                    label: modelData
                    visible: y + height <= (parent?.height ?? 0)
                    width: Math.min(implicitWidth, parent.width)
                    colBackground: FamilyStyle.fillQuiet
                    onClicked: root.host.look(modelData)
                }
            }
        }
        RowLayout {
            id: actions
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Math.round(14 * root.d) }
            spacing: Math.round(8 * root.d)
            SheetButton {
                visible: root.host.pageUrl.length > 0
                glyph: "open_in_new"
                tip: Translation.tr("Source")
                activeFocusOnTab: true
                onClicked: root.host.openPage()
            }
            SheetButton {
                visible: !!root.host.selected?.file_url_4k
                label: root.host.sharp ? "4K" : "HD"
                tip: Translation.tr("Resolution")
                onClicked: root.host.sharp = !root.host.sharp
            }
            RippleButton {
                id: apply
                Layout.fillWidth: true
                implicitHeight: Math.round(48 * root.d)
                enabled: root.host.canApply
                visible: root.host.selected !== null
                buttonRadius: root.pill(height)
                colBackground: FamilyStyle.accent
                colBackgroundHover: Qt.lighter(FamilyStyle.accent, 1.06)
                Accessible.name: root.host.applyText
                onClicked: root.host.download()
                contentItem: StyledText {
                    text: root.host.applyText
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    font.pixelSize: FamilyStyle.typeLabel
                    font.weight: FamilyStyle.weight(Font.DemiBold)
                    color: FamilyStyle.inkOnAccent
                }
            }
        }
    }
}
