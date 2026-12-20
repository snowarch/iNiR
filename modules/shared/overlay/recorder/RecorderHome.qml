import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.shared.overlay
import qs.services
import "recorderView.js" as View

// Quick capture, instant replay, and mode settings share the native Recorder face.
// Backend-free: emits logical GSR actions, folder opens and mode requests for the host.
Item {
    id: root

    // Contract: live GSR state { record, replay, stream, idle, paused? }, status word, parsed config_ui.
    property var state: ({})
    property string statusText: ""
    property var config: ({})
    // Verified duration of the buffer currently running, in seconds. 0 = unknown; never guess from config.
    property real runningBufferSeconds: 0

    signal action(string logicalName)
    signal settingsRequested(string group)
    signal openFolder(string path)

    readonly property real d: OverlayLook.d
    readonly property bool recording: root.state !== null && root.state !== undefined && root.state.record === true
    readonly property bool replaying: root.state !== null && root.state !== undefined && root.state.replay === true
    readonly property bool streaming: root.state !== null && root.state !== undefined && root.state.stream === true
    readonly property bool paused: root.state !== null && root.state !== undefined && root.state.paused === true

    // Configured duration is shown only while replay is off; an active buffer uses verified running data when given.
    readonly property string configuredBufferText: {
        var seconds = View.replayDuration(root.config);
        return seconds > 0 ? Translation.tr("%1 s buffer").arg(seconds) : "";
    }
    readonly property real verifiedBufferSeconds: Number(root.runningBufferSeconds) > 0
        ? Number(root.runningBufferSeconds) : 0
    readonly property string runningBufferText: root.verifiedBufferSeconds > 0
        ? Translation.tr("%1 s buffer").arg(Math.round(root.verifiedBufferSeconds)) : ""
    readonly property string saveLabel: root.verifiedBufferSeconds > 0
        ? Translation.tr("Save last %1 s").arg(Math.round(root.verifiedBufferSeconds))
        : Translation.tr("Save replay")
    // A verified 60 s running buffer already matches Save 1 min; keep only the non-duplicate preset.
    readonly property bool hideOneMinutePreset: root.replaying && root.verifiedBufferSeconds > 0
        && Math.abs(root.verifiedBufferSeconds - 60) < 1
    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string recordingsPath: View.recordingsDirectory(root.config, { record: true }, root.homeDir)
    readonly property string recordAudioLabel: root.audioDetailLabel(View.audioSummary(root.config, { record: true }))
    property string diskFree: ""

    // Real word + dot; colour is never the only cue. Host statusText wins unless it is a bare generic word.
    readonly property string statusWord: {
        if (root.paused && (root.recording || root.replaying || root.streaming)) return Translation.tr("Paused");
        if (root.recording) return Translation.tr("Recording");
        if (root.replaying) return Translation.tr("Replay active");
        if (root.streaming) return Translation.tr("Livestreaming");
        var raw = String(root.statusText ?? "").trim();
        if (raw.length > 0 && !/^(off|idle|stopped|ready)$/i.test(raw)) return raw;
        return Translation.tr("Replay off");
    }
    readonly property string statusLine: {
        if (root.replaying && root.runningBufferText.length > 0)
            return Translation.tr("%1 · %2").arg(root.statusWord).arg(root.runningBufferText);
        return root.statusWord;
    }
    readonly property color statusColor: root.paused ? OverlayLook.colPrimary
        : (root.recording ? OverlayLook.colError
        : (root.replaying || root.streaming) ? OverlayLook.colSuccess : OverlayLook.colSubtext)

    readonly property var modeRows: [
        { id: "record", label: Translation.tr("Record"), glyph: "screen_record",
            meta: root.recordAudioLabel },
        { id: "replay", label: Translation.tr("Instant Replay"), glyph: "replay",
            meta: root.configuredBufferText.length > 0
                ? Translation.tr("Configured %1").arg(root.configuredBufferText)
                : Translation.tr("Replay buffer and save options") },
        { id: "stream", label: Translation.tr("Livestream"), glyph: "live_tv",
            meta: Translation.tr("Platform and stream key") },
        { id: "screenshot", label: Translation.tr("Screenshot"), glyph: "screenshot_region",
            meta: root.screenshotMeta() },
        { id: "general", label: Translation.tr("General"), glyph: "tune",
            meta: Translation.tr("Metadata") },
        { id: "hotkeys", label: Translation.tr("Hotkeys"), glyph: "keyboard",
            meta: Translation.tr("Keyboard shortcuts") }
    ]

    implicitWidth: Math.round(340 * root.d)
    implicitHeight: homeColumn.implicitHeight
    width: parent ? parent.width : implicitWidth
    height: parent ? parent.height : implicitHeight

    function audioDetailLabel(summary: string): string {
        switch (summary) {
        case "Both": return Translation.tr("System + mic");
        case "System": return Translation.tr("System audio");
        case "Mic": return Translation.tr("Microphone");
        case "Applications": return Translation.tr("Applications");
        case "Audio": return Translation.tr("Audio");
        case "No audio": return Translation.tr("No audio");
        default: return summary;
        }
    }
    function screenshotMeta(): string {
        var format = root.config && root.config.screenshot ? String(root.config.screenshot.image_format ?? "") : "";
        return format.length > 0 ? Translation.tr("Format: %1").arg(format) : Translation.tr("Screen, region and window");
    }
    function refreshDisk(): void {
        if (root.recordingsPath.length > 0 && !diskProc.running)
            diskProc.running = true;
    }

    onRecordingsPathChanged: {
        root.diskFree = "";
        diskTimer.restart();
    }

    Timer {
        id: diskTimer
        interval: 10000
        repeat: true
        triggeredOnStart: true
        running: root.visible && root.recordingsPath.length > 0
        onTriggered: root.refreshDisk()
    }

    Process {
        id: diskProc
        command: ["df", "-BG", "--output=avail", root.recordingsPath]
        stdout: StdioCollector {
            onStreamFinished: {
                var parsed = View.parseDiskFree(text);
                if (parsed.length > 0) root.diskFree = parsed;
            }
        }
        stderr: StdioCollector {}
        onExited: (exitCode) => {
            if (exitCode !== 0) root.diskFree = "";
        }
    }

    ColumnLayout {
        id: homeColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Math.round(8 * root.d)

        // ---------------------------------------------------------------- status: real word + dot, storage fact
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(20 * root.d)
            spacing: Math.round(7 * root.d)

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Math.round(8 * root.d)
                implicitHeight: implicitWidth
                radius: width / 2
                color: root.statusColor
            }
            StyledText {
                Layout.fillWidth: true
                text: root.statusLine
                elide: Text.ElideRight
                color: OverlayLook.colOnLayer1
                font.family: OverlayLook.fontMain
                font.pixelSize: OverlayLook.typeMeta
                font.weight: Font.DemiBold
            }
            RowLayout {
                visible: root.diskFree.length > 0
                spacing: Math.round(5 * root.d)
                MaterialSymbol {
                    Layout.alignment: Qt.AlignVCenter
                    text: "storage"
                    iconSize: Math.round(14 * root.d)
                    color: OverlayLook.colSubtext
                }
                StyledText {
                    text: Translation.tr("%1 free").arg(root.diskFree)
                    color: OverlayLook.colSubtext
                    font.family: OverlayLook.fontNumbers
                    font.features: ({ "tnum": 1 })
                    font.pixelSize: OverlayLook.typeMeta
                }
            }
        }

        // ---------------------------------------------------------------- primary capture: two-by-two, one click each
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Math.round(8 * root.d)

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(80 * root.d)
                spacing: Math.round(8 * root.d)

                OverlayCaptureTile {
                    glyph: "screen_record"
                    label: Translation.tr("Record region")
                    detail: root.recordAudioLabel
                    onClicked: root.action("recordRegion")
                }
                OverlayCaptureTile {
                    glyph: "capture"
                    label: Translation.tr("Record screen")
                    detail: root.recordAudioLabel
                    onClicked: root.action("recordScreen")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 * root.d)

                OverlayButton {
                    Layout.fillWidth: true
                    filled: true
                    size: Math.round(36 * root.d)
                    glyphSize: Math.round(18 * root.d)
                    glyph: "screenshot_region"
                    label: Translation.tr("Screenshot")
                    tip: Translation.tr("Screenshot region")
                    onClicked: root.action("screenshotQuick")
                }
                OverlayButton {
                    Layout.fillWidth: true
                    filled: true
                    size: Math.round(36 * root.d)
                    glyphSize: Math.round(18 * root.d)
                    glyph: "content_copy"
                    label: Translation.tr("Copy screen")
                    tip: Translation.tr("Clipboard only")
                    onClicked: root.action("copyScreen")
                }
            }
        }

        // ---------------------------------------------------------------- replay console
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Math.round(6 * root.d)

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 * root.d)

                MaterialSymbol {
                    Layout.alignment: Qt.AlignVCenter
                    text: "replay"
                    iconSize: Math.round(18 * root.d)
                    color: root.replaying ? OverlayLook.colSuccess : OverlayLook.colSubtext
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        text: Translation.tr("Instant replay")
                        elide: Text.ElideRight
                        color: OverlayLook.colOnLayer1
                        font.family: OverlayLook.fontMain
                        font.pixelSize: OverlayLook.typeBody
                        font.weight: Font.DemiBold
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.replaying
                            ? (root.runningBufferText.length > 0
                                ? Translation.tr("Buffer running")
                                : Translation.tr("Buffer active"))
                            : (root.configuredBufferText.length > 0
                                ? Translation.tr("Configured %1").arg(root.configuredBufferText)
                                : Translation.tr("Off"))
                        elide: Text.ElideRight
                        color: OverlayLook.colSubtext
                        font.family: OverlayLook.fontMain
                        font.pixelSize: OverlayLook.typeMeta
                    }
                }
                OverlaySwitch {
                    Layout.alignment: Qt.AlignVCenter
                    checked: root.replaying
                    name: Translation.tr("Instant replay")
                    onToggled: root.action("replay")
                }
            }

            SaveLeadButton {
                label: root.saveLabel
                active: root.replaying
                onActivated: root.action("replaySave")
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(6 * root.d)

                OverlayButton {
                    Layout.fillWidth: true
                    size: Math.round(32 * root.d)
                    label: Translation.tr("Save 1 min")
                    glyph: "history"
                    filled: true
                    visible: !root.hideOneMinutePreset
                    enabled: root.replaying
                    tip: Translation.tr("Save replay of the last 1 minute")
                    onClicked: root.action("replaySave1Min")
                }
                OverlayButton {
                    Layout.fillWidth: true
                    size: Math.round(32 * root.d)
                    label: Translation.tr("Save 10 min")
                    glyph: "history"
                    filled: true
                    enabled: root.replaying
                    tip: Translation.tr("Save replay of the last 10 minutes")
                    onClicked: root.action("replaySave10Min")
                }
            }
        }

        // Mode settings index.
        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: Math.round(2 * root.d)
            implicitHeight: 1
            color: OverlayLook.colHairline
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Math.round(1 * root.d)

            Repeater {
                model: root.modeRows
                delegate: RippleButton {
                    id: modeRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: Math.round(40 * root.d)
                    padding: 0
                    rippleEnabled: !OverlayLook.own && !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
                    buttonRadius: OverlayLook.roundingSmall
                    colBackground: "transparent"
                    colBackgroundHover: OverlayLook.colLayer2Hover
                    colRipple: OverlayLook.colLayer2Active
                    Accessible.name: Translation.tr("%1 settings").arg(modeRow.modelData.label)
                    onClicked: root.settingsRequested(String(modeRow.modelData.id))

                    contentItem: Item {
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Math.round(6 * root.d)
                            anchors.rightMargin: Math.round(6 * root.d)
                            spacing: Math.round(9 * root.d)

                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: Math.round(28 * root.d)
                                implicitHeight: Math.round(28 * root.d)
                                radius: OverlayLook.roundingSmall
                                color: OverlayLook.colLayer2

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: String(modeRow.modelData.glyph)
                                    iconSize: Math.round(17 * root.d)
                                    color: OverlayLook.colPrimary
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    text: String(modeRow.modelData.label)
                                    elide: Text.ElideRight
                                    color: OverlayLook.colOnLayer1
                                    font.family: OverlayLook.fontMain
                                    font.pixelSize: OverlayLook.typeBody
                                    font.weight: Font.DemiBold
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: String(modeRow.modelData.meta)
                                    elide: Text.ElideRight
                                    color: OverlayLook.colSubtext
                                    font.family: OverlayLook.fontMain
                                    font.pixelSize: OverlayLook.typeFootnote
                                }
                            }

                            MaterialSymbol {
                                Layout.alignment: Qt.AlignVCenter
                                text: "chevron_right"
                                iconSize: Math.round(18 * root.d)
                                color: OverlayLook.colSubtext
                            }
                        }
                    }
                }
            }
        }
    }

    // The replay console's one lead action: filled accent while replay is on, resting plate while off.
    component SaveLeadButton: RippleButton {
        id: lead
        property string label
        property bool active: false
        signal activated()

        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(40 * OverlayLook.d)
        enabled: lead.active
        opacity: 1
        padding: 0
        rippleEnabled: !OverlayLook.own && !Appearance.regaliaEverywhere && !Appearance.editorialEverywhere
        buttonRadius: OverlayLook.roundingSmall
        Accessible.name: lead.label
        Accessible.description: lead.active ? lead.label : Translation.tr("Turn instant replay on to save")
        onClicked: lead.activated()

        background: Rectangle {
            radius: OverlayLook.roundingSmall
            color: !lead.enabled ? OverlayLook.colRecessed
                : lead.buttonHovered ? Qt.darker(OverlayLook.colPrimary, 1.12) : OverlayLook.colPrimary
        }
        contentItem: Item {
            Row {
                anchors.centerIn: parent
                spacing: Math.round(6 * OverlayLook.d)
                MaterialSymbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "save"
                    iconSize: Math.round(18 * OverlayLook.d)
                    fill: 1
                    color: lead.enabled ? OverlayLook.colOnPrimary : OverlayLook.colFaint
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: lead.label
                    color: lead.enabled ? OverlayLook.colOnPrimary : OverlayLook.colFaint
                    font.family: OverlayLook.fontMain
                    font.pixelSize: OverlayLook.typeBody
                    font.weight: lead.enabled ? Font.DemiBold : Font.Medium
                }
            }
        }
        StyledToolTip {
            text: lead.enabled ? lead.label : Translation.tr("Turn instant replay on to save")
        }
    }
}
