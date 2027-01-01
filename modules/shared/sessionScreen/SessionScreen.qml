pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.deferred
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Leaving, in Material: one sheet over the blurred wallpaper. The ways out are shapes with their names under them, and the
// chosen one takes the accent; the two that are not ways out wait at the foot, beside how long the computer has been up.
Scope {
    id: root

    property bool closing: false
    // The first frame builds the page and its picture; it starts to move once that one is drawn.
    property bool drawn: false
    readonly property bool shown: GlobalStates.sessionOpen && root.drawn
    property int current: 0

    readonly property var ways: [
        { icon: "lock", label: Translation.tr("Lock[L]"), run: () => Session.lock() },
        { icon: "dark_mode", label: Translation.tr("Sleep[Shift+S]"), run: () => Session.suspend() }
    ].concat(Session.showHibernateAction ? [{ icon: "mode_cool", label: Translation.tr("Hibernate"), run: () => Session.hibernate() }] : [], [
        { icon: "logout", label: Translation.tr("Logout[Shift+L]"), run: () => Session.logout() },
        { icon: "restart_alt", label: Translation.tr("Reboot[R]"), run: () => Session.reboot() },
        { icon: "power_settings_new", label: Translation.tr("Shutdown[S]"), run: () => Session.poweroff() }
    ])
    readonly property var others: [
        { icon: "browse_activity", label: Translation.tr("Task Manager"), run: () => Session.launchTaskManager() },
        { icon: "settings_applications", label: Translation.tr("Reboot to firmware settings"), run: () => Session.rebootToFirmware() }
    ]
    readonly property int count: root.ways.length + root.others.length
    readonly property string warning: SessionWarnings.packageManagerRunning ? Translation.tr("Your package manager is running")
        : SessionWarnings.downloadRunning ? Translation.tr("There might be a download in progress") : ""

    function hide(): void { GlobalStates.sessionOpen = false }
    function choose(index: int): void {
        const action = root.ways.concat(root.others)[index]
        // Once chosen it fades out: a second click or Enter in that time must not run it again.
        if (!action || !root.shown) return
        action.run()
        root.hide()
    }
    function present(): void {
        closeTimer.stop()
        root.closing = false
        root.current = 0
        SessionWarnings.refresh()
    }

    Component.onCompleted: if (GlobalStates.sessionOpen) root.present()
    Connections {
        target: GlobalStates
        function onSessionOpenChanged(): void {
            if (GlobalStates.sessionOpen) root.present()
            else {
                root.closing = true
                closeTimer.restart()
            }
        }
        function onScreenLockedChanged(): void { if (GlobalStates.screenLocked) root.hide() }
    }
    Timer {
        id: closeTimer
        interval: 250
        onTriggered: root.closing = false
    }

    Loader {
        active: GlobalStates.sessionOpen || root.closing
        onActiveChanged: if (!active) root.drawn = false
        sourceComponent: PanelWindow {
            id: win
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:session"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: PolkitService.active ? WlrKeyboardFocus.None
                : GlobalStates.sessionOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }

            Item {
                id: page
                anchors.fill: parent
                focus: true

                // A pointer resting where the sheet opens leaves the keys' choice alone.
                property bool pointed: false
                property point rest: Qt.point(-1, -1)
                HoverHandler {
                    onPointChanged: {
                        const at = point.scenePosition
                        if (page.pointed || !hovered) return
                        if (page.rest.x < 0) page.rest = at
                        else if (Math.abs(at.x - page.rest.x) + Math.abs(at.y - page.rest.y) > 2) page.pointed = true
                    }
                }

                Connections {
                    target: page.Window.window
                    enabled: !root.drawn
                    function onFrameSwapped(): void { if (backdrop.ready) root.drawn = true }
                }
                // Without a wallpaper there is no picture to wait for.
                Timer { interval: 160; running: !root.drawn; onTriggered: root.drawn = true }

                Keys.onPressed: event => {
                    const first = root.ways.length
                    const step = by => { root.current = (root.current + by + root.count) % root.count }
                    if (event.key === Qt.Key_Escape) root.hide()
                    else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) step(1)
                    else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) step(-1)
                    else if (event.key === Qt.Key_Down && root.current < first)
                        root.current = first + (root.current < first / 2 ? 0 : 1)
                    else if (event.key === Qt.Key_Up && root.current >= first)
                        root.current = root.current === first ? 0 : first - 1
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) root.choose(root.current)

                    else if (event.key === Qt.Key_L && (event.modifiers & Qt.ShiftModifier)) root.choose(root.ways.length - 3)  // log out
                    else if (event.key === Qt.Key_S && (event.modifiers & Qt.ShiftModifier)) root.choose(1)                     // sleep
                    else if (event.key === Qt.Key_L) root.choose(0)                      // lock
                    else if (event.key === Qt.Key_S) root.choose(root.ways.length - 1)   // shutdown
                    else if (event.key === Qt.Key_R) root.choose(root.ways.length - 2)   // reboot

                    else return
                    event.accepted = true
                }

                Item {
                    anchors.fill: parent
                    opacity: root.shown ? 1 : root.drawn ? 0 : 0.004
                    Behavior on opacity {
                        enabled: Appearance.animationsEnabled
                        NumberAnimation { duration: root.shown ? 260 : 200; easing.type: Easing.OutCubic }
                    }
                    WallpaperFrostView {
                        id: backdrop
                        anchors.fill: parent
                    }
                    Rectangle {
                        anchors.fill: parent
                        color: Appearance.zzzEverywhere ? ColorUtils.applyAlpha(Appearance.zzz.bg0, 0.62)
                            : ColorUtils.applyAlpha(Appearance.m3colors.m3scrim, Appearance.m3colors.darkmode ? 0.4 : 0.2)
                    }
                    Loader {
                        anchors.fill: parent
                        active: Appearance.zzzEverywhere
                        sourceComponent: Item {
                            ZzzGhostMark {
                                anchors.centerIn: parent
                                width: Math.min(parent.width * 0.72, 980)
                                height: width * 0.42
                            }
                            ZzzBurst {
                                anchors { right: parent.right; bottom: parent.bottom; margins: 96 }
                                width: 220
                                height: 220
                            }
                            ZzzTechFrame {
                                anchors.fill: parent
                                label: "SESSION"
                                index: "SYS"
                                accentColor: Appearance.zzz.secondary
                                margin: 42
                                showTicks: true
                            }
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.hide()
                }

                Item {
                    id: sheet
                    readonly property int pad: 28
                    width: body.width + 2 * pad
                    height: body.implicitHeight + 2 * pad
                    x: Math.round((page.width - width) / 2)
                    y: Math.round((page.height - height) / 2) + (root.shown ? 0 : 28)
                    opacity: root.shown ? 1 : root.drawn ? 0 : 0.004
                    Behavior on y {
                        enabled: Appearance.animationsEnabled && root.shown
                        NumberAnimation { duration: Appearance.animation.elementMoveEnter.duration; easing.type: Appearance.animation.elementMoveEnter.type; easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve }
                    }
                    Behavior on opacity {
                        enabled: Appearance.animationsEnabled
                        NumberAnimation { duration: Appearance.animation.elementMoveFast.duration; easing.type: Appearance.animation.elementMoveFast.type; easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve }
                    }

                    MascotImage {
                        anchors.bottom: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 110
                        height: 110
                        surface: "session"
                        pose: "goodbye-wave"
                    }
                    PanelSurface {
                        anchors.fill: parent
                        elevation: 1
                        wallpaperBackdrop: true
                        radiusOverride: Appearance.angelEverywhere ? -1 : Appearance.rounding.extralarge
                    }
                    MouseArea { anchors.fill: parent }

                    Column {
                        id: body
                        anchors.centerIn: parent
                        spacing: 20

                        Grid {
                            id: tiles
                            anchors.horizontalCenter: parent.horizontalCenter
                            readonly property int room: page.width - 2 * sheet.pad - 32
                            readonly property int cell: 120
                            columns: tiles.room >= root.ways.length * (tiles.cell + spacing) ? root.ways.length : Math.ceil(root.ways.length / 2)
                            spacing: 8
                            Repeater {
                                model: root.ways
                                SessionActionButton {
                                    required property var modelData
                                    required property int index
                                    width: tiles.cell
                                    icon: modelData.icon
                                    label: modelData.label
                                    chosen: root.current === index
                                    onPointed: if (page.pointed) root.current = index
                                    onClicked: root.choose(index)
                                }
                            }
                        }

                        RowLayout {
                            width: Math.min(tiles.room, Math.max(tiles.width, implicitWidth))
                            spacing: 4
                            MaterialSymbol {
                                visible: root.warning.length > 0
                                Layout.leftMargin: 8
                                text: "warning"
                                fill: 1
                                iconSize: Appearance.font.pixelSize.larger
                                color: Appearance.colors.colError
                            }
                            StyledText {
                                Layout.fillWidth: true
                                Layout.leftMargin: root.warning.length > 0 ? 2 : 8
                                text: root.warning || Translation.tr("Up %1").arg(DateTime.uptimeDisplay ?? DateTime.uptime)
                                color: root.warning ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant
                                font.pixelSize: Appearance.font.pixelSize.small
                                elide: Text.ElideRight
                            }
                            Repeater {
                                model: root.others
                                RippleButton {
                                    id: other
                                    required property var modelData
                                    required property int index
                                    readonly property int slot: root.ways.length + index
                                    readonly property bool chosen: root.current === other.slot
                                    readonly property color ink: other.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurfaceVariant
                                    focusPolicy: Qt.NoFocus
                                    implicitHeight: 36
                                    implicitWidth: said.implicitWidth + 24
                                    buttonRadius: Appearance.rounding.full
                                    colBackground: other.chosen ? Appearance.colors.colPrimary : "transparent"
                                    colBackgroundHover: other.chosen ? Appearance.colors.colPrimary : Appearance.colors.colLayer2Hover
                                    Accessible.name: other.modelData.label
                                    onHoveredChanged: if (hovered && page.pointed) root.current = other.slot
                                    onClicked: root.choose(other.slot)
                                    contentItem: Item {
                                        Row {
                                            id: said
                                            anchors.centerIn: parent
                                            spacing: 6
                                            MaterialSymbol {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: other.modelData.icon
                                                iconSize: Appearance.font.pixelSize.larger
                                                color: other.ink
                                            }
                                            StyledText {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: other.modelData.label
                                                font.pixelSize: Appearance.font.pixelSize.small
                                                color: other.ink
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
