pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Every option a widget has (DesktopWidgetOptions, what Settings lists) as Material's quick controls: switches,
// choices, sliders and words. Reads and writes the same values Settings does.
ColumnLayout {
    id: root

    // The rows to draw, from `DesktopWidgetOptions.sheetRows`.
    property var specs: []
    property string outputName: ""
    function valueOf(spec: var): var {
        Config.revision
        return DesktopWidgetOptions.read(spec, root.outputName)
    }
    function label(text: var): string { return Translation.tr(String(text ?? "")) }
    function rowLabel(spec: var): string {
        const name = root.label(spec.label)
        return root.outputName && Quickshell.screens.length > 1 && !DesktopWidgetOptions.instanceOption(spec)
            ? name + " · " + Translation.tr("All monitors") : name
    }
    function write(spec: var, value: var): void { DesktopWidgetOptions.write(spec, value, root.outputName) }

    spacing: 10

    Repeater {
        model: ScriptModel { objectProp: "path"; values: root.specs.filter(spec => ["switch", "choice", "range", "text", "action", "pieces"].includes(spec.kind)) }
        delegate: RowLayout {
            id: row
            required property var modelData
            Layout.fillWidth: true
            spacing: 4
            readonly property string optionId: DesktopWidgetOptions.optionId(row.modelData, root.outputName)
            readonly property bool modified: DesktopEditHistory.optionChanged(row.optionId)
            Loader {
                id: editor
                Layout.fillWidth: true
                sourceComponent: row.modelData.kind === "switch" ? switchRow
                    : row.modelData.kind === "choice" ? choiceRow
                    : row.modelData.kind === "range" ? rangeRow : row.modelData.kind === "action" ? actionRow
                    : row.modelData.kind === "pieces" ? piecesRow : textRow
            }
            Binding {
                target: editor.item
                property: "spec"
                value: row.modelData
                when: editor.item !== null
            }
            WidgetEditAction {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 26
                implicitHeight: 26
                visible: row.modified
                compact: true
                iconSize: 16
                iconName: "undo"
                label: Translation.tr("Revert") + " · " + root.label(row.modelData.label)
                onClicked: DesktopEditHistory.revertOption(row.optionId)
            }
        }
    }

    Component {
        id: piecesRow
        WidgetQuickSection {
            id: pieces
            property var spec: ({})
            readonly property var options: DesktopWidgetOptions.choicesFor(String(pieces.spec.choicesFrom ?? ""))
            readonly property var selected: Array.from(root.valueOf(pieces.spec) ?? [])
            title: root.rowLabel(pieces.spec)
            FamilyPart {
                id: editor
                visible: editor.url.length > 0
                Layout.fillWidth: true
                part: "control.pieces"
                props: ({
                    options: pieces.options,
                    selected: pieces.selected,
                    limit: WorldClock.maxTimezones
                })
                Connections {
                    target: editor.item
                    function onChangedSelection(value: var): void { root.write(pieces.spec, value) }
                }
            }
            ColumnLayout {
                visible: editor.url.length === 0
                Layout.fillWidth: true
                WidgetQuickChoices {
                    visible: pieces.selected.length > 0
                    maxColumns: 2
                    model: pieces.selected.map(value => ({
                        value, label: pieces.options.find(option => option.value === value)?.label ?? value, icon: "close"
                    }))
                    onPicked: value => root.write(pieces.spec, pieces.selected.filter(one => one !== value))
                }
                MaterialTextField {
                    id: pieceSearch
                    Layout.fillWidth: true
                    enabled: pieces.selected.length < WorldClock.maxTimezones
                    placeholderText: Translation.tr("Search")
                }
                WidgetQuickChoices {
                    visible: pieceSearch.enabled && pieceSearch.text.trim().length > 0
                    maxColumns: 2
                    model: {
                        const query = pieceSearch.text.trim().toLowerCase()
                        return query.length === 0 ? [] : pieces.options.filter(entry => !pieces.selected.includes(entry.value)
                            && (entry.label.toLowerCase().includes(query) || entry.value.toLowerCase().includes(query))).slice(0, 8)
                    }
                    onPicked: value => {
                        if (pieces.selected.length >= WorldClock.maxTimezones) return
                        root.write(pieces.spec, pieces.selected.concat([value]))
                        pieceSearch.clear()
                    }
                }
            }
        }
    }

    Component {
        id: switchRow
        WidgetQuickToggle {
            property var spec: ({})
            iconName: String(spec.glyph ?? "")
            label: root.rowLabel(spec)
            checked: spec.invert ? !Boolean(root.valueOf(spec)) : Boolean(root.valueOf(spec))
            onToggled: root.write(spec, spec.invert ? checked : !checked)
        }
    }

    Component {
        id: choiceRow
        WidgetQuickSection {
            id: choice
            property var spec: ({})
            readonly property var picks: choice.spec.choicesFrom ? DesktopWidgetOptions.choicesFor(String(choice.spec.choicesFrom))
                : (choice.spec.choices ?? [])
            readonly property var current: root.valueOf(choice.spec)
            readonly property bool foldable: choice.picks.length > 4
            readonly property bool searchable: choice.picks.length > 12
            property bool expanded: false
            readonly property var matching: {
                const query = choice.searchable ? choiceSearch.text.trim().toLowerCase() : ""
                return query.length ? choice.picks.filter(pick =>
                    root.label(pick.label).toLowerCase().includes(query) || String(pick.value).toLowerCase().includes(query)) : choice.picks
            }
            readonly property var picked: choice.picks.find(pick => String(pick.value) === String(choice.current))
            title: root.rowLabel(choice.spec)
            detail: choice.spec.batchKey && choice.current === undefined ? Translation.tr("Mixed") : ""
            WidgetQuickChoice {
                visible: choice.foldable
                Layout.fillWidth: true
                label: choice.picked ? root.label(choice.picked.label) : Translation.tr("Choose")
                iconName: choice.expanded ? "expand_less" : "expand_more"
                onClicked: choice.expanded = !choice.expanded
            }
            MaterialTextField {
                id: choiceSearch
                visible: choice.expanded && choice.searchable
                Layout.fillWidth: true
                placeholderText: Translation.tr("Search")
            }
            WidgetQuickChoices {
                visible: !choice.foldable || choice.expanded
                maxColumns: choice.matching.some(pick => root.label(pick.label).length > 13) ? 2 : 3
                current: choice.current
                isSelected: entry => String(entry.value) === String(choice.current)
                model: visible ? choice.matching.map(pick => ({ value: pick.value, label: root.label(pick.label), icon: pick.glyph ?? "", swatch: pick.colour })) : []
                onPicked: value => {
                    root.write(choice.spec, value)
                    choice.expanded = false
                    choiceSearch.clear()
                }
            }
        }
    }

    Component {
        id: rangeRow
        WidgetQuickSlider {
            id: range
            property var spec: ({})
            readonly property real scale: Number(range.spec.scale ?? 1)
            title: root.rowLabel(range.spec)
            from: Number(range.spec.min ?? 0) * range.scale
            to: Number(range.spec.max ?? 100) * range.scale
            stepSize: Number(range.spec.step ?? 1) * range.scale
            readonly property var current: root.valueOf(range.spec)
            value: Number(range.current ?? range.spec.fallback ?? 0) * range.scale
            unit: String(range.spec.unit ?? "").replace(/^ %$/, "%")
            format: v => range.spec.batchKey && range.current === undefined && Number.isNaN(range.live) ? root.label("Mixed")
                : range.spec.lowLabel && v <= range.from ? root.label(range.spec.lowLabel)
                : range.spec.zeroLabel && Math.round(v) === 0 ? root.label(range.spec.zeroLabel)
                : Number(v.toFixed(range.stepSize < 1 ? 1 : 0)) + range.unit
            onCommitted: v => root.write(range.spec, v / range.scale)
        }
    }

    // An action: its name, what it holds now (a chosen file), and the button that does it.
    Component {
        id: actionRow
        WidgetQuickSection {
            id: action
            property var spec: ({})
            title: root.rowLabel(action.spec)
            detail: {
                Config.revision
                return DesktopWidgetOptions.captionOf(action.spec, root.outputName)
            }
            RippleButton {
                Layout.fillWidth: true
                implicitHeight: 36
                buttonRadius: Appearance.rounding.small
                colBackground: Appearance.colors.colLayer2
                onClicked: action.spec.picks ? DesktopWidgetOptions.pick(action.spec, root.outputName) : action.spec.run?.()
                contentItem: StyledText {
                    horizontalAlignment: Text.AlignHCenter
                    text: root.label(action.spec.button ?? action.spec.label)
                }
            }
        }
    }

    Component {
        id: textRow
        WidgetQuickSection {
            id: words
            property var spec: ({})
            title: root.rowLabel(words.spec)
            MaterialTextField {
                Layout.fillWidth: true
                implicitWidth: Math.round(180 * DesktopWidgetLook.look.density)
                enableSettingsSearch: false
                text: String(root.valueOf(words.spec) ?? "")
                placeholderText: root.label(words.spec.placeholder ?? "")
                onEditingFinished: if (text !== String(root.valueOf(words.spec) ?? "")) root.write(words.spec, text)
            }
        }
    }
}
