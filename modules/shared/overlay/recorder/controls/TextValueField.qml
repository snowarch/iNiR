import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.overlay
import qs.services
import "../recorderView.js" as View

SettingRow {
    id: root

    property var entry: null
    property var value: null
    signal edited(var value)
    property bool revealed: false
    property string localError: ""

    readonly property real d: OverlayLook.d
    readonly property bool secret: !!(root.entry && root.entry.secret === true)
    readonly property bool isDir: !!(root.entry && root.entry.type === "dir")

    label: root.entry ? String(root.entry.label ?? "") : ""
    error: root.localError

    function textFor(v: var): string {
        return v === null || v === undefined ? "" : String(v);
    }
    function commitNow(revertDir: bool): void {
        var next = root.isDir ? String(input.text ?? "").trim() : String(input.text ?? "");
        if (root.isDir && next.length === 0) {
            root.localError = Translation.tr("Enter a folder path");
            return;
        }
        root.localError = "";
        if (next !== root.textFor(root.value)) root.edited(next);
        if (revertDir && root.isDir) input.text = next;
    }

    onValueChanged: {
        if (!input.activeFocus) {
            input.text = root.textFor(root.value);
            root.localError = "";
        }
    }

    Item {
        implicitWidth: Math.round((root.isDir ? 174 : 164) * root.d)
        implicitHeight: Math.round(30 * root.d)

        Rectangle {
            anchors.fill: parent
            radius: OverlayLook.roundingSmall
            color: OverlayLook.colLayer2
            border.width: 1
            border.color: input.activeFocus ? OverlayLook.colPrimary : "transparent"
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Math.round(9 * root.d)
            anchors.rightMargin: Math.round(3 * root.d)
            spacing: Math.round(2 * root.d)

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                StyledText {
                    anchors.fill: parent
                    visible: input.text.length === 0
                    text: Translation.tr("Not set")
                    elide: Text.ElideRight
                    color: OverlayLook.colFaint
                    font.family: OverlayLook.fontMain
                    font.pixelSize: OverlayLook.typeMeta
                    verticalAlignment: Text.AlignVCenter
                    z: 0
                }
                TextInput {
                    id: input
                    anchors.fill: parent
                    z: 1
                    text: root.textFor(root.value)
                    echoMode: root.secret && !root.revealed ? TextInput.Password : TextInput.Normal
                    passwordCharacter: "•"
                    color: OverlayLook.colOnLayer1
                    selectionColor: OverlayLook.colPrimary
                    selectedTextColor: OverlayLook.colOnPrimary
                    font.family: OverlayLook.fontMain
                    font.pixelSize: OverlayLook.typeMeta
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    clip: true
                    Accessible.name: root.label
                    onTextEdited: {
                        root.localError = "";
                        editTimer.restart();
                    }
                    onEditingFinished: {
                        editTimer.stop();
                        root.commitNow(true);
                    }
                    onActiveFocusChanged: {
                        if (!input.activeFocus && root.secret) root.revealed = false;
                    }
                }
            }

            OverlayButton {
                visible: root.secret
                Layout.alignment: Qt.AlignVCenter
                size: Math.round(24 * root.d)
                glyphSize: Math.round(15 * root.d)
                glyph: root.revealed ? "visibility_off" : "visibility"
                tip: root.revealed ? Translation.tr("Hide value") : Translation.tr("Show value")
                quiet: true
                Accessible.name: root.revealed ? Translation.tr("Hide %1").arg(root.label) : Translation.tr("Show %1").arg(root.label)
                onClicked: root.revealed = !root.revealed
            }
            OverlayButton {
                visible: root.isDir
                Layout.alignment: Qt.AlignVCenter
                size: Math.round(24 * root.d)
                glyphSize: Math.round(15 * root.d)
                glyph: "folder_open"
                tip: Translation.tr("Choose folder")
                quiet: true
                Accessible.name: Translation.tr("Choose folder for %1").arg(root.label)
                onClicked: folderDialog.open()
            }
        }
    }

    Timer {
        id: editTimer
        interval: 280
        onTriggered: root.commitNow(false)
    }

    FilePickerDialog {
        id: folderDialog
        selectFolder: true
        title: Translation.tr("Choose folder")
        currentFolder: "file://" + View.resolveDir(root.value, "Videos", Quickshell.env("HOME") || "")
        onAccepted: {
            var path = View.fileUrlToPath(selectedFolder);
            if (!path) return;
            input.text = path;
            root.localError = "";
            if (path !== root.textFor(root.value)) root.edited(path);
        }
    }
}
