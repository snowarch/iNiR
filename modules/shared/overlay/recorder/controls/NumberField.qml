import QtQuick
import QtQuick.Layouts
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
    property string localError: ""

    readonly property real d: OverlayLook.d
    readonly property bool isInt: !!(root.entry && root.entry.type === "int")
    readonly property real step: root.entry && typeof root.entry.step === "number" && root.entry.step > 0
        ? root.entry.step : (root.isInt ? 1 : 0.1)
    readonly property real minValue: root.entry && typeof root.entry.min === "number" ? root.entry.min : -Infinity
    readonly property real maxValue: root.entry && typeof root.entry.max === "number" ? root.entry.max : Infinity

    label: root.entry ? String(root.entry.label ?? "") : ""
    error: root.localError

    function textFor(v: var): string {
        return View.formatNumber(v, root.isInt, root.step);
    }
    function rangeMessage(): string {
        var lo = isFinite(root.minValue) ? String(root.minValue) : "…";
        var hi = isFinite(root.maxValue) ? String(root.maxValue) : "…";
        return Translation.tr("Allowed range: %1–%2").arg(lo).arg(hi);
    }
    function parseInput(raw: string): var {
        var s = String(raw ?? "").trim();
        if (!s) return { ok: false, message: Translation.tr("Enter a number") };
        if (root.isInt && !/^-?\d+$/.test(s)) return { ok: false, message: Translation.tr("Enter a whole number") };
        if (!root.isInt && !/^-?(?:\d+\.?\d*|\.\d+)$/.test(s)) return { ok: false, message: Translation.tr("Enter a number") };
        var n = Number(s);
        if (!isFinite(n)) return { ok: false, message: Translation.tr("Enter a number") };
        if (root.isInt) n = Math.round(n);
        if (n < root.minValue || n > root.maxValue) return { ok: false, message: root.rangeMessage() };
        return { ok: true, value: n };
    }
    function roundValue(n: number): real {
        return Number(n.toFixed(View.decimalsForStep(root.step)));
    }
    function emitIfChanged(next: real): void {
        if (next !== Number(root.value)) root.edited(next);
    }
    function commitLive(): void {
        var parsed = root.parseInput(input.text);
        if (!parsed.ok) {
            root.localError = parsed.message;
            return;
        }
        root.localError = "";
        root.emitIfChanged(root.roundValue(parsed.value));
    }
    function commitOnBlur(): void {
        editTimer.stop();
        var raw = String(input.text ?? "").trim();
        var parsed = root.parseInput(raw);
        if (!parsed.ok) {
            var n = Number(raw);
            if (!raw || !isFinite(n)) {
                input.text = root.textFor(root.value);
                root.localError = "";
                return;
            }
            var clamped = Math.min(root.maxValue, Math.max(root.minValue, n));
            if (root.isInt) clamped = Math.round(clamped);
            clamped = root.roundValue(clamped);
            input.text = root.textFor(clamped);
            root.localError = "";
            root.emitIfChanged(clamped);
            return;
        }
        var next = root.roundValue(parsed.value);
        input.text = root.textFor(next);
        root.localError = "";
        root.emitIfChanged(next);
    }
    function stepBy(direction: int): void {
        editTimer.stop();
        var base = Number(root.value);
        if (!isFinite(base)) base = isFinite(root.minValue) ? root.minValue : 0;
        var next = base + direction * root.step;
        next = Math.min(root.maxValue, Math.max(root.minValue, next));
        if (root.isInt) next = Math.round(next);
        next = root.roundValue(next);
        input.text = root.textFor(next);
        root.localError = "";
        root.emitIfChanged(next);
    }

    onValueChanged: {
        if (!input.activeFocus) {
            input.text = root.textFor(root.value);
            root.localError = "";
        }
    }

    Item {
        implicitWidth: Math.round(116 * root.d)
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
            spacing: 0

            OverlayButton {
                Layout.alignment: Qt.AlignVCenter
                size: Math.round(26 * root.d)
                glyphSize: Math.round(16 * root.d)
                glyph: "remove"
                tip: Translation.tr("Decrease")
                quiet: true
                Accessible.name: Translation.tr("Decrease %1").arg(root.label)
                onClicked: root.stepBy(-1)
            }
            TextInput {
                id: input
                Layout.fillWidth: true
                Layout.fillHeight: true
                text: root.textFor(root.value)
                color: OverlayLook.colOnLayer1
                selectionColor: OverlayLook.colPrimary
                selectedTextColor: OverlayLook.colOnPrimary
                font.family: OverlayLook.fontNumbers
                font.features: ({ "tnum": 1 })
                font.pixelSize: OverlayLook.typeBody
                horizontalAlignment: TextInput.AlignHCenter
                verticalAlignment: TextInput.AlignVCenter
                inputMethodHints: root.isInt ? Qt.ImhDigitsOnly : Qt.ImhFormattedNumbersOnly
                selectByMouse: true
                clip: true
                Accessible.name: root.label
                onTextEdited: {
                    root.localError = "";
                    editTimer.restart();
                }
                onEditingFinished: root.commitOnBlur()
            }
            OverlayButton {
                Layout.alignment: Qt.AlignVCenter
                size: Math.round(26 * root.d)
                glyphSize: Math.round(16 * root.d)
                glyph: "add"
                tip: Translation.tr("Increase")
                quiet: true
                Accessible.name: Translation.tr("Increase %1").arg(root.label)
                onClicked: root.stepBy(1)
            }
        }
    }

    Timer {
        id: editTimer
        interval: 300
        onTriggered: root.commitLive()
    }
}
