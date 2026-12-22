pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.services
import qs.modules.common
import qs.modules.shared.background.widgets.cards

// The upright strip of the card in front: shuffle, repeat, volume and mute.
// Volume moves the app's own audio stream; a player with no stream is asked over MPRIS.
Rectangle {
    id: rail
    property var player: null
    property var names: []
    property real unit: 1
    property bool compact: false

    readonly property var stream: {
        const keys = names.map(n => String(n ?? "").toLowerCase()).filter(n => n.length > 2)
        return (Audio.outputAppNodes ?? []).find(node => {
            const label = `${node.properties?.["application.name"] ?? ""} ${node.name ?? ""}`.toLowerCase()
            return keys.some(k => new RegExp("\\b" + k.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "\\b").test(label))
        }) ?? null
    }
    PwObjectTracker { objects: rail.stream ? [rail.stream] : [] }

    readonly property bool direct: !!stream?.audio
    readonly property bool adjustable: direct || ((player?.volumeSupported ?? false) && (player?.canControl ?? false))
    readonly property real volume: direct ? stream.audio.volume : Number(player?.volume ?? 0)
    property real unmuted: 1
    readonly property bool muted: direct ? stream.audio.muted : volume <= 0
    function setVolume(value: real): void {
        const v = Math.max(0, Math.min(1, value))
        if (direct) { stream.audio.muted = false; stream.audio.volume = v }
        else if (adjustable) player.volume = v
    }
    function toggleMute(): void {
        if (direct) stream.audio.muted = !stream.audio.muted
        else if (volume > 0) { unmuted = volume; setVolume(0) }
        else setVolume(unmuted)
    }

    width: (compact ? 24 : 32) * unit
    radius: width / 2
    color: Qt.alpha(FamilyStyle.inkOnLight, 0.62)

    MouseArea {
        anchors.fill: parent
        onWheel: wheel => rail.setVolume(rail.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
    }

    Column {
        id: modes
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 2 * rail.unit }
        visible: !rail.compact
        CardKey {
            unit: rail.unit
            size: 28
            visible: rail.player?.shuffleSupported ?? false
            symbol: "shuffle"
            active: rail.player?.shuffle ?? false
            onUsed: rail.player.shuffle = !rail.player.shuffle
        }
        CardKey {
            unit: rail.unit
            size: 28
            visible: rail.player?.loopSupported ?? false
            symbol: rail.player?.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
            active: !!rail.player && rail.player.loopState !== MprisLoopState.None
            onUsed: rail.player.loopState = rail.player.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                : rail.player.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
        }
    }

    Item {
        id: slider
        anchors {
            top: modes.visible ? modes.bottom : parent.top; bottom: mute.top
            left: parent.left; right: parent.right
            topMargin: 8 * rail.unit; bottomMargin: 4 * rail.unit
        }
        opacity: rail.adjustable ? 1 : 0.35
        Rectangle {
            anchors { top: parent.top; bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
            width: 4 * rail.unit
            radius: width / 2
            color: FamilyStyle.onMediaFill
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: parent.height * Math.min(1, rail.volume)
                radius: width / 2
                color: FamilyStyle.onMedia
                opacity: rail.muted ? 0.4 : 1
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: rail.adjustable
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function apply(y: real): void { rail.setVolume(1 - y / height) }
            onPressed: mouse => apply(mouse.y)
            onPositionChanged: mouse => { if (pressed) apply(mouse.y) }
            onWheel: wheel => rail.setVolume(rail.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
        }
    }

    CardKey {
        id: mute
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 2 * rail.unit }
        unit: rail.unit
        size: rail.compact ? 22 : 28
        enabled: rail.adjustable
        symbol: rail.muted ? "volume_off" : "volume_up"
        onUsed: rail.toggleMute()
    }
}
