import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.overlay
import qs.services
import "../recorderView.js" as View

Item {
    id: root

    property var entry: null
    property var value: null
    // capabilities.catalog.audio { supportsAppAudio, devices, outputs, inputs, applications }
    property var audioCatalog: ({})
    property bool advancedView: false
    property bool supportApplications: true
    signal edited(var value)
    property string inputError: ""
    property int inputErrorTrack: -1

    readonly property real d: OverlayLook.d
    readonly property var tracks: View.asArray(root.value)
    readonly property bool showApplicationAudio: root.advancedView === true
        && root.supportApplications === true
        && !(root.audioCatalog && root.audioCatalog.supportsAppAudio === false)
    readonly property var catalogGroups: View.audioCatalogGroups(root.audioCatalog, root.showApplicationAudio)
    readonly property bool hasCatalogChoices: View.audioCatalogHasChoices(root.audioCatalog)

    implicitWidth: Math.round(316 * root.d)
    width: parent ? parent.width : implicitWidth
    height: implicitHeight
    implicitHeight: body.implicitHeight + Math.round(20 * root.d)

    function commit(nextTracks: var): void {
        root.inputError = "";
        root.inputErrorTrack = -1;
        root.edited(nextTracks);
    }
    function addTrack(): void {
        var next = View.cloneValue(root.tracks) || [];
        next.push({ name: "", audio_inputs: ["default_output"], application_audio_invert: false });
        root.commit(next);
    }
    function removeTrack(index: int): void {
        var next = View.cloneValue(root.tracks) || [];
        if (!next[index]) return;
        next.splice(index, 1);
        root.commit(next);
    }
    function setName(index: int, name: string): void {
        var next = View.cloneValue(root.tracks) || [];
        if (!next[index] || next[index].name === name) return;
        next[index].name = name;
        root.commit(next);
    }
    function hasInput(track: var, token: var): bool {
        var inputs = track ? View.asArray(track.audio_inputs) : [];
        var key = View.audioTokenKey(token);
        for (var i = 0; i < inputs.length; i++) {
            if (View.audioTokenKey(inputs[i]) === key) return true;
        }
        return false;
    }
    function removeInput(index: int, inputIndex: int): void {
        var next = View.cloneValue(root.tracks) || [];
        if (!next[index] || !Array.isArray(next[index].audio_inputs)) return;
        next[index].audio_inputs.splice(inputIndex, 1);
        root.commit(next);
    }
    function tokenLabel(token: var): string {
        var text = String(token ?? "");
        var opt = View.audioCatalogOption(root.audioCatalog, text);
        if (opt) return opt.label + (opt.unavailable ? " " + Translation.tr("(unavailable)") : "");
        if (text === "default_output" || text === "device:default_output") return Translation.tr("Default output");
        if (text.indexOf("device:") === 0) return Translation.tr("Device · %1").arg(text.slice(7));
        if (text.indexOf("app:") === 0) return Translation.tr("Application · %1").arg(text.slice(4));
        return text.length > 0 ? text : Translation.tr("Empty");
    }
    function addInput(index: int, raw: string): bool {
        var token = String(raw ?? "").trim();
        if (!View.isValidAudioInput(token)) {
            root.inputErrorTrack = index;
            root.inputError = Translation.tr("Use device:<name>, app:<name> or default_output");
            return false;
        }
        var known = View.audioCatalogOption(root.audioCatalog, token);
        if (known && known.unavailable) {
            root.inputErrorTrack = index;
            root.inputError = Translation.tr("This audio source is unavailable");
            return false;
        }
        var next = View.cloneValue(root.tracks) || [];
        if (!next[index]) return false;
        if (!Array.isArray(next[index].audio_inputs)) next[index].audio_inputs = [];
        if (root.hasInput(next[index], token)) {
            root.inputError = "";
            root.inputErrorTrack = -1;
            return true;
        }
        next[index].audio_inputs.push(token);
        root.commit(next);
        return true;
    }
    function setInvert(index: int, on: bool): void {
        var next = View.cloneValue(root.tracks) || [];
        if (!next[index]) return;
        next[index].application_audio_invert = on;
        root.commit(next);
    }

    ColumnLayout {
        id: body
        x: Math.round(8 * root.d)
        y: Math.round(10 * root.d)
        width: parent.width - Math.round(16 * root.d)
        spacing: Math.round(8 * root.d)

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(10 * root.d)

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Math.round(2 * root.d)

                StyledText {
                    Layout.fillWidth: true
                    text: root.entry && root.entry.label ? String(root.entry.label) : Translation.tr("Audio tracks")
                    color: OverlayLook.colOnLayer1
                    font.family: OverlayLook.fontMain
                    font.pixelSize: OverlayLook.typeBody
                    font.weight: Font.Medium
                }
                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Route devices and applications into one or more tracks.")
                    wrapMode: Text.Wrap
                    color: OverlayLook.colSubtext
                    font.family: OverlayLook.fontMain
                    font.pixelSize: OverlayLook.typeFootnote
                }
            }

            OverlayButton {
                Layout.alignment: Qt.AlignVCenter
                label: Translation.tr("Add track")
                glyph: "add"
                filled: true
                size: Math.round(30 * root.d)
                onClicked: root.addTrack()
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.tracks.length === 0
            text: Translation.tr("No audio tracks. Add a track to capture sound.")
            wrapMode: Text.Wrap
            color: OverlayLook.colSubtext
            font.family: OverlayLook.fontMain
            font.pixelSize: OverlayLook.typeMeta
        }

        Repeater {
            model: root.tracks
            delegate: Rectangle {
                id: trackBox
                required property var modelData
                required property int index
                property bool pickerOpen: false
                Layout.fillWidth: true
                implicitHeight: trackColumn.implicitHeight + Math.round(20 * root.d)
                radius: OverlayLook.roundingNormal
                color: OverlayLook.colRecessed
                clip: false

                ColumnLayout {
                    id: trackColumn
                    x: Math.round(10 * root.d)
                    y: Math.round(10 * root.d)
                    width: parent.width - Math.round(20 * root.d)
                    spacing: Math.round(6 * root.d)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Math.round(6 * root.d)

                        StyledText {
                            Layout.fillWidth: true
                            text: Translation.tr("Audio track #%1").arg(trackBox.index + 1)
                            color: OverlayLook.colSubtext
                            font.family: OverlayLook.fontMain
                            font.pixelSize: OverlayLook.typeMeta
                            font.weight: Font.DemiBold
                        }
                        OverlayButton {
                            Layout.alignment: Qt.AlignVCenter
                            size: Math.round(26 * root.d)
                            glyphSize: Math.round(16 * root.d)
                            glyph: "delete"
                            tip: Translation.tr("Remove audio track")
                            tint: OverlayLook.colError
                            quiet: true
                            Accessible.name: Translation.tr("Remove audio track %1").arg(trackBox.index + 1)
                            onClicked: root.removeTrack(trackBox.index)
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: Math.round(30 * root.d)
                        radius: OverlayLook.roundingSmall
                        color: OverlayLook.colLayer2
                        border.width: 1
                        border.color: nameInput.activeFocus ? OverlayLook.colPrimary : "transparent"

                        StyledText {
                            anchors.fill: parent
                            anchors.leftMargin: Math.round(10 * root.d)
                            anchors.rightMargin: Math.round(10 * root.d)
                            visible: nameInput.text.length === 0
                            text: Translation.tr("Track name (optional)")
                            elide: Text.ElideRight
                            color: OverlayLook.colFaint
                            font.family: OverlayLook.fontMain
                            font.pixelSize: OverlayLook.typeBody
                            verticalAlignment: Text.AlignVCenter
                        }
                        TextInput {
                            id: nameInput
                            anchors.fill: parent
                            anchors.leftMargin: Math.round(10 * root.d)
                            anchors.rightMargin: Math.round(10 * root.d)
                            text: String(trackBox.modelData.name ?? "")
                            color: OverlayLook.colOnLayer1
                            selectionColor: OverlayLook.colPrimary
                            selectedTextColor: OverlayLook.colOnPrimary
                            font.family: OverlayLook.fontMain
                            font.pixelSize: OverlayLook.typeBody
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            clip: true
                            Accessible.name: Translation.tr("Name for audio track %1").arg(trackBox.index + 1)
                            onEditingFinished: root.setName(trackBox.index, nameInput.text)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Math.round(6 * root.d)

                        StyledText {
                            Layout.fillWidth: true
                            text: Translation.tr("Audio inputs")
                            color: OverlayLook.colSubtext
                            font.family: OverlayLook.fontMain
                            font.pixelSize: OverlayLook.typeFootnote
                        }
                        RippleButton {
                            visible: root.hasCatalogChoices
                            implicitHeight: Math.round(26 * root.d)
                            implicitWidth: addSourceRow.implicitWidth + Math.round(16 * root.d)
                            padding: 0
                            toggled: trackBox.pickerOpen
                            rippleEnabled: !OverlayLook.own && !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
                            buttonRadius: OverlayLook.roundingSmall
                            colBackground: OverlayLook.colLayer2
                            colBackgroundHover: OverlayLook.colLayer2Hover
                            colRipple: OverlayLook.colLayer2Active
                            colBackgroundToggled: OverlayLook.colToggle
                            colBackgroundToggledHover: OverlayLook.colToggleHover
                            colRippleToggled: OverlayLook.colToggleHover
                            Accessible.name: Translation.tr("Add audio source to track %1").arg(trackBox.index + 1)
                            onClicked: trackBox.pickerOpen = !trackBox.pickerOpen

                            contentItem: Item {
                                RowLayout {
                                    id: addSourceRow
                                    anchors.centerIn: parent
                                    spacing: Math.round(2 * root.d)
                                    StyledText {
                                        text: Translation.tr("Add source")
                                        color: trackBox.pickerOpen ? OverlayLook.colOnToggle : OverlayLook.colOnLayer1
                                        font.family: OverlayLook.fontMain
                                        font.pixelSize: OverlayLook.typeFootnote
                                        font.weight: Font.DemiBold
                                    }
                                    MaterialSymbol {
                                        text: trackBox.pickerOpen ? "arrow_drop_up" : "arrow_drop_down"
                                        iconSize: Math.round(17 * root.d)
                                        color: trackBox.pickerOpen ? OverlayLook.colOnToggle : OverlayLook.colSubtext
                                    }
                                }
                            }
                        }
                    }

                    // Structured picker backed by capabilities.catalog.audio.
                    Rectangle {
                        visible: root.hasCatalogChoices && trackBox.pickerOpen
                        Layout.fillWidth: true
                        implicitHeight: visible ? pickerColumn.implicitHeight + Math.round(16 * root.d) : 0
                        radius: OverlayLook.roundingSmall
                        color: OverlayLook.colLayer2

                        ColumnLayout {
                            id: pickerColumn
                            x: Math.round(8 * root.d)
                            y: Math.round(8 * root.d)
                            width: parent.width - Math.round(16 * root.d)
                            spacing: Math.round(6 * root.d)

                            Repeater {
                                model: root.catalogGroups
                                delegate: ColumnLayout {
                                    id: pickerGroup
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: Math.round(4 * root.d)

                                    StyledText {
                                        text: Translation.tr(String(pickerGroup.modelData.title))
                                        color: OverlayLook.colSubtext
                                        font.family: OverlayLook.fontMain
                                        font.pixelSize: OverlayLook.typeFootnote
                                        font.weight: Font.DemiBold
                                    }
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: Math.round(4 * root.d)

                                        Repeater {
                                            model: pickerGroup.modelData.options
                                            delegate: RippleButton {
                                                id: sourceOption
                                                required property var modelData
                                                readonly property bool alreadyAdded: root.hasInput(trackBox.modelData, sourceOption.modelData.value)
                                                visible: !sourceOption.alreadyAdded
                                                implicitHeight: Math.round(26 * root.d)
                                                implicitWidth: sourceText.implicitWidth + Math.round(16 * root.d)
                                                padding: 0
                                                rippleEnabled: !OverlayLook.own && !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
                                                buttonRadius: OverlayLook.roundingSmall
                                                colBackground: OverlayLook.colLayer2Hover
                                                colBackgroundHover: OverlayLook.colToggle
                                                colRipple: OverlayLook.colLayer2Active
                                                Accessible.name: Translation.tr("Add %1").arg(sourceOption.modelData.label)
                                                onClicked: {
                                                    if (root.addInput(trackBox.index, sourceOption.modelData.value))
                                                        trackBox.pickerOpen = false;
                                                }

                                                contentItem: Item {
                                                    StyledText {
                                                        id: sourceText
                                                        anchors.centerIn: parent
                                                        text: sourceOption.modelData.label
                                                        color: OverlayLook.colOnLayer1
                                                        font.family: OverlayLook.fontMain
                                                        font.pixelSize: OverlayLook.typeFootnote
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                visible: {
                                    if (!root.hasCatalogChoices) return false;
                                    for (var g = 0; g < root.catalogGroups.length; g++) {
                                        var opts = View.asArray(root.catalogGroups[g].options);
                                        for (var o = 0; o < opts.length; o++) {
                                            if (!root.hasInput(trackBox.modelData, opts[o].value))
                                                return false;
                                        }
                                    }
                                    return true;
                                }
                                text: Translation.tr("All available sources are already added.")
                                wrapMode: Text.Wrap
                                color: OverlayLook.colSubtext
                                font.family: OverlayLook.fontMain
                                font.pixelSize: OverlayLook.typeFootnote
                            }
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: Math.round(6 * root.d)

                        Repeater {
                            model: View.asArray(trackBox.modelData.audio_inputs)
                            delegate: Rectangle {
                                id: inputChip
                                required property var modelData
                                required property int index
                                implicitHeight: Math.round(26 * root.d)
                                implicitWidth: chipRow.implicitWidth + Math.round(14 * root.d)
                                radius: height / 2
                                color: OverlayLook.colLayer2

                                RowLayout {
                                    id: chipRow
                                    x: Math.round(8 * root.d)
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: Math.round(2 * root.d)

                                    StyledText {
                                        text: root.tokenLabel(inputChip.modelData)
                                        color: OverlayLook.colOnLayer1
                                        font.family: OverlayLook.fontMain
                                        font.pixelSize: OverlayLook.typeMeta
                                    }
                                    OverlayButton {
                                        Layout.alignment: Qt.AlignVCenter
                                        size: Math.round(20 * root.d)
                                        glyphSize: Math.round(13 * root.d)
                                        glyph: "close"
                                        tip: Translation.tr("Remove audio input")
                                        quiet: true
                                        Accessible.name: Translation.tr("Remove %1").arg(root.tokenLabel(inputChip.modelData))
                                        onClicked: root.removeInput(trackBox.index, inputChip.index)
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        visible: !root.hasCatalogChoices && root.showApplicationAudio
                        Layout.fillWidth: true
                        spacing: Math.round(4 * root.d)

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Math.round(30 * root.d)
                            radius: OverlayLook.roundingSmall
                            color: OverlayLook.colLayer2
                            border.width: 1
                            border.color: addInput.activeFocus ? OverlayLook.colPrimary : "transparent"

                            StyledText {
                                anchors.fill: parent
                                anchors.leftMargin: Math.round(10 * root.d)
                                anchors.rightMargin: Math.round(10 * root.d)
                                visible: addInput.text.length === 0
                                text: root.hasCatalogChoices
                                    ? Translation.tr("Custom: device:<name> or app:<name>")
                                    : Translation.tr("device:<name> or app:<name>")
                                elide: Text.ElideRight
                                color: OverlayLook.colFaint
                                font.family: OverlayLook.fontMain
                                font.pixelSize: OverlayLook.typeBody
                                verticalAlignment: Text.AlignVCenter
                            }
                            TextInput {
                                id: addInput
                                anchors.fill: parent
                                anchors.leftMargin: Math.round(10 * root.d)
                                anchors.rightMargin: Math.round(10 * root.d)
                                color: OverlayLook.colOnLayer1
                                selectionColor: OverlayLook.colPrimary
                                selectedTextColor: OverlayLook.colOnPrimary
                                font.family: OverlayLook.fontMain
                                font.pixelSize: OverlayLook.typeBody
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true
                                clip: true
                                Accessible.name: Translation.tr("Add audio input to track %1").arg(trackBox.index + 1)
                                onTextChanged: {
                                    if (root.inputErrorTrack === trackBox.index) {
                                        root.inputError = "";
                                        root.inputErrorTrack = -1;
                                    }
                                }
                                onAccepted: {
                                    if (root.addInput(trackBox.index, addInput.text))
                                        addInput.text = "";
                                }
                            }
                        }
                        OverlayButton {
                            Layout.alignment: Qt.AlignVCenter
                            label: root.hasCatalogChoices ? Translation.tr("Custom") : Translation.tr("Add input")
                            glyph: "add"
                            filled: true
                            size: Math.round(30 * root.d)
                            onClicked: {
                                if (root.addInput(trackBox.index, addInput.text))
                                    addInput.text = "";
                            }
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: root.inputErrorTrack === trackBox.index && root.inputError.length > 0
                        text: root.inputError
                        wrapMode: Text.Wrap
                        color: OverlayLook.colError
                        font.family: OverlayLook.fontMain
                        font.pixelSize: OverlayLook.typeFootnote
                    }

                    RowLayout {
                        visible: root.showApplicationAudio
                        Layout.fillWidth: true
                        spacing: Math.round(8 * root.d)

                        StyledText {
                            Layout.fillWidth: true
                            text: Translation.tr("Record audio from all applications except the selected ones")
                            wrapMode: Text.Wrap
                            color: OverlayLook.colOnLayer1
                            font.family: OverlayLook.fontMain
                            font.pixelSize: OverlayLook.typeMeta
                        }
                        OverlaySwitch {
                            checked: trackBox.modelData.application_audio_invert === true
                            name: Translation.tr("Record audio from all applications except the selected ones")
                            onToggled: root.setInvert(trackBox.index,
                                !(trackBox.modelData.application_audio_invert === true))
                        }
                    }
                }
            }
        }
    }
}
