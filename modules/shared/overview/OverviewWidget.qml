pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Item {
    id: root
    required property var panelWindow
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(panelWindow.screen)
    readonly property var toplevels: ToplevelManager.toplevels
    readonly property int workspacesShown: (Config.options?.overview?.rows ?? 2) * (Config.options?.overview?.columns ?? 5)
    readonly property int workspaceGroup: Math.floor((monitor.activeWorkspace?.id - 1) / workspacesShown)
    property bool monitorIsFocused: (Hyprland.focusedMonitor?.name == monitor.name)
    property var windows: HyprlandData.windowList
    property var windowByAddress: HyprlandData.windowByAddress
    property var windowAddresses: HyprlandData.addresses
    property var monitorData: HyprlandData.monitors.find(m => m.id === root.monitor?.id)
    property real scale: Config.options?.overview?.scale ?? 0.18
    property color activeBorderColor: Appearance.angelEverywhere ? Appearance.angel.colPrimary
        : Appearance.inirEverywhere ? Appearance.inir.colPrimary : Appearance.colors.colSecondary
    property bool focusAnimEnabled: Config.options?.overview?.focusAnimationEnable ?? true
    property int focusAnimDuration: Config.options?.overview?.focusAnimationDurationMs ?? 180
    property real clampedPanelWidthRatio: {
        const ov = Config.options?.overview;
        const r = ov && ov.maxPanelWidthRatio !== undefined ? ov.maxPanelWidthRatio : 1.0;
        return Math.max(0.1, Math.min(1.0, r));
    }

    property real baseWorkspaceWidth: (monitorData?.transform % 2 === 1) ?
        ((monitor.height - monitorData?.reserved[0] - monitorData?.reserved[2]) * root.scale / monitor.scale) :
        ((monitor.width - monitorData?.reserved[0] - monitorData?.reserved[2]) * root.scale / monitor.scale)
    property real baseWorkspaceHeight: (monitorData?.transform % 2 === 1) ?
        ((monitor.width - monitorData?.reserved[1] - monitorData?.reserved[3]) * root.scale / monitor.scale) :
        ((monitor.height - monitorData?.reserved[1] - monitorData?.reserved[3]) * root.scale / monitor.scale)
    property real workspaceImplicitWidth: {
        const cols = Config.options.overview.columns;
        const spacing = root.workspaceSpacing;
        const totalBase = baseWorkspaceWidth * cols + spacing * Math.max(0, cols - 1);
        const maxWidth = (panelWindow ? panelWindow.width : baseWorkspaceWidth * cols) * clampedPanelWidthRatio;
        if (cols <= 0 || totalBase <= maxWidth)
            return baseWorkspaceWidth;
        return (maxWidth - spacing * Math.max(0, cols - 1)) / cols;
    }
    property real workspaceImplicitHeight: {
        const aspect = baseWorkspaceHeight <= 0 || baseWorkspaceWidth <= 0 ? 1 : baseWorkspaceHeight / baseWorkspaceWidth;
        return workspaceImplicitWidth * aspect;
    }
    property real largeWorkspaceRadius: Appearance.angelEverywhere ? Appearance.angel.roundingNormal
        : Appearance.inirEverywhere ? Appearance.inir.roundingNormal : Appearance.rounding.large
    property real smallWorkspaceRadius: Appearance.angelEverywhere ? Appearance.angel.roundingSmall
        : Appearance.inirEverywhere ? Appearance.inir.roundingSmall : Appearance.rounding.verysmall

    property real workspaceNumberMargin: 80
    property real workspaceNumberSize: 250 * monitor.scale
    property bool showWorkspaceNumber: !Config.options.overview
                                       || Config.options.overview.showWorkspaceNumbers !== false
    property int workspaceZ: 0
    property int windowZ: 1
    property int windowDraggingZ: 99999
    property real workspaceSpacing: Config.options.overview.workspaceSpacing

    // Contador para suavizar el scroll de cambio de workspace
    property int wheelStepCounter: 0
    property int wheelStepsRequired: (Config.options.overview && Config.options.overview.scrollWorkspaceSteps !== undefined)
                                     ? Math.max(1, Config.options.overview.scrollWorkspaceSteps)
                                     : 2

    property int draggingFromWorkspace: -1
    property int draggingTargetWorkspace: -1

    implicitWidth: overviewBackground.implicitWidth + Appearance.sizes.elevationMargin * 2
    implicitHeight: overviewBackground.implicitHeight + Appearance.sizes.elevationMargin * 2

    // Scroll del mouse para subir/bajar de workspace en Hyprland
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        enabled: CompositorService.isHyprland
        onWheel: (event) => {
            let deltaY = event.angleDelta.y
            if (deltaY === 0)
                return

            if (Config.options?.interactions?.scrolling?.invertWorkspaces ?? false)
                deltaY = -deltaY

            // Requerir varios pasos de rueda antes de cambiar de workspace
            root.wheelStepCounter += 1
            if (root.wheelStepCounter < root.wheelStepsRequired)
                return
            root.wheelStepCounter = 0

            if (deltaY < 0)
                Hyprland.dispatch(`workspace r+1`)
            else if (deltaY > 0)
                Hyprland.dispatch(`workspace r-1`)
        }
    }

    property Component windowComponent: OverviewWindow {}
    property list<OverviewWindow> windowWidgets: []

    StyledRectangularShadow {
        target: overviewBackground
    }
    Rectangle { // Background
        id: overviewBackground
        readonly property bool crystal: Appearance.crystalEverywhere
        property real padding: 10 + (overviewBackground.crystal ? CrystalStyle.depth : 0)
        anchors.fill: parent
        anchors.margins: Appearance.sizes.elevationMargin

        implicitWidth: workspaceColumnLayout.implicitWidth + padding * 2
        implicitHeight: workspaceColumnLayout.implicitHeight + padding * 2
        radius: root.largeWorkspaceRadius + padding
        color: Appearance.angelEverywhere ? Appearance.angel.colGlassPopup
             : Appearance.inirEverywhere ? Appearance.inir.colLayer1
             : Appearance.auroraEverywhere ? Appearance.aurora.colPopupSurface
             : Appearance.colors.colBackgroundSurfaceContainer
        border.width: Appearance.angelEverywhere ? Appearance.angel.cardBorderWidth : 1
        border.color: Appearance.angelEverywhere ? Appearance.angel.colCardBorder
                    : Appearance.inirEverywhere ? Appearance.inir.colBorder
                    : Appearance.auroraEverywhere ? ColorUtils.transparentize(Appearance.colors.colOutlineVariant, 0.72)
                    : ColorUtils.transparentize(Appearance.colors.colOutlineVariant, 0.68)

        Loader {
            anchors.fill: parent
            active: overviewBackground.crystal && overviewBackground.visible
            sourceComponent: CrystalGlass {
                radius: overviewBackground.radius
                compositorBacked: true
                tintOpacity: 0
            }
        }

        Column { // Workspaces
            id: workspaceColumnLayout

            z: root.workspaceZ
            anchors.centerIn: parent
            spacing: workspaceSpacing
            
            Repeater {
                model: Config.options.overview.rows
                delegate: Row {
                    id: row
                    required property int index
                    spacing: workspaceSpacing

                    Repeater { // Workspace repeater
                        model: Config.options.overview.columns
                        Rectangle { // Workspace
                            id: workspace
                            required property int index
                            property int colIndex: index
                            property int workspaceValue: root.workspaceGroup * root.workspacesShown + row.index * Config.options.overview.columns + colIndex + 1
                            property color defaultWorkspaceColor: Appearance.angelEverywhere
                                ? Appearance.angel.colGlassCard
                                : Appearance.inirEverywhere 
                                    ? Appearance.inir.colLayer2 
                                    : Appearance.auroraEverywhere 
                                        ? Appearance.aurora.colSubSurface 
                                        : ColorUtils.mix(Appearance.colors.colBackgroundSurfaceContainer, Appearance.colors.colSurfaceContainerHigh, 0.8)
                            property color hoveredWorkspaceColor: ColorUtils.mix(defaultWorkspaceColor, 
                                Appearance.angelEverywhere ? Appearance.angel.colGlassCardHover
                                : Appearance.inirEverywhere ? Appearance.inir.colLayer2Hover : Appearance.colors.colLayer1Hover, 0.1)
                            property color hoveredBorderColor: Appearance.angelEverywhere ? Appearance.angel.colBorderHover
                                : Appearance.inirEverywhere ? Appearance.inir.colBorder : Appearance.colors.colLayer2Hover
                            property bool hoveredWhileDragging: false

                            implicitWidth: root.workspaceImplicitWidth
                            implicitHeight: root.workspaceImplicitHeight
                            color: hoveredWhileDragging ? hoveredWorkspaceColor : defaultWorkspaceColor
                            property bool workspaceAtLeft: colIndex === 0
                            property bool workspaceAtRight: colIndex === Config.options.overview.columns - 1
                            property bool workspaceAtTop: row.index === 0
                            property bool workspaceAtBottom: row.index === Config.options.overview.rows - 1
                            topLeftRadius: (workspaceAtLeft && workspaceAtTop) ? root.largeWorkspaceRadius : root.smallWorkspaceRadius
                            topRightRadius: (workspaceAtRight && workspaceAtTop) ? root.largeWorkspaceRadius : root.smallWorkspaceRadius
                            bottomLeftRadius: (workspaceAtLeft && workspaceAtBottom) ? root.largeWorkspaceRadius : root.smallWorkspaceRadius
                            bottomRightRadius: (workspaceAtRight && workspaceAtBottom) ? root.largeWorkspaceRadius : root.smallWorkspaceRadius
                            border.width: hoveredWhileDragging ? 2 : 1
                            border.color: hoveredWhileDragging
                                ? hoveredBorderColor
                                : (Appearance.angelEverywhere ? ColorUtils.transparentize(Appearance.angel.colCardBorder, 0.64)
                                    : Appearance.inirEverywhere ? ColorUtils.transparentize(Appearance.inir.colBorder, 0.45)
                                    : Appearance.auroraEverywhere ? ColorUtils.transparentize(Appearance.colors.colOutlineVariant, 0.78)
                                    : ColorUtils.transparentize(Appearance.colors.colOutlineVariant, 0.74))

                            StyledText {
                                anchors.centerIn: parent
                                text: workspace.workspaceValue
                                font {
                                    pixelSize: root.workspaceNumberSize * root.scale
                                    weight: Font.DemiBold
                                    family: Appearance.font.family.expressive
                                }
                                color: ColorUtils.transparentize(
                                    Appearance.angelEverywhere ? Appearance.angel.colText
                                    : Appearance.inirEverywhere ? Appearance.inir.colText
                                    : Appearance.auroraEverywhere ? Appearance.colors.colOnLayer1
                                    : Appearance.colors.colOnLayer1,
                                    0.7
                                )
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                visible: root.showWorkspaceNumber
                            }

                            MouseArea {
                                id: workspaceArea
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                onPressed: {
                                    if (root.draggingTargetWorkspace === -1) {
                                        GlobalStates.overviewOpen = false
                                        if (CompositorService.isHyprland)
                                            Hyprland.dispatch(`workspace ${workspace.workspaceValue}`)
                                    }
                                }
                            }

                            DropArea {
                                anchors.fill: parent
                                onEntered: {
                                    root.draggingTargetWorkspace = workspace.workspaceValue
                                    if (root.draggingFromWorkspace == root.draggingTargetWorkspace) return;
                                    hoveredWhileDragging = true
                                }
                                onExited: {
                                    hoveredWhileDragging = false
                                    if (root.draggingTargetWorkspace == workspace.workspaceValue) root.draggingTargetWorkspace = -1
                                }
                            }

                        }
                    }
                }
            }
        }
    }

    Item { // Windows & focused workspace indicator
        id: windowSpace
        anchors.centerIn: parent
        implicitWidth: workspaceColumnLayout.implicitWidth
        implicitHeight: workspaceColumnLayout.implicitHeight

        Repeater { // Window repeater
            model: ScriptModel {
                values: {
                    // console.log(JSON.stringify(ToplevelManager.toplevels.values.map(t => t), null, 2))
                    return [...ToplevelManager.toplevels.values.filter((toplevel) => {
                        const address = `0x${toplevel.HyprlandToplevel?.address}`
                        var win = windowByAddress[address]
                        const inWorkspaceGroup = (root.workspaceGroup * root.workspacesShown < win?.workspace?.id && win?.workspace?.id <= (root.workspaceGroup + 1) * root.workspacesShown)
                        return inWorkspaceGroup;
                    })].reverse()
                }
            }
            delegate: OverviewWindow {
                id: window
                required property var modelData
                property int monitorId: windowData?.monitor
                property var monitor: HyprlandData.monitors.find(m => m.id == monitorId)
                property var address: `0x${modelData.HyprlandToplevel.address}`
                toplevel: modelData
                monitorData: this.monitor
                scale: root.scale
                widgetMonitor: HyprlandData.monitors.find(m => m.id == root.monitor.id)
                windowData: windowByAddress[address]

                property bool atInitPosition: (initX == x && initY == y)

                // Offset on the canvas
                property int workspaceColIndex: (windowData?.workspace.id - 1) % Config.options.overview.columns
                property int workspaceRowIndex: Math.floor((windowData?.workspace.id - 1) % root.workspacesShown / Config.options.overview.columns)
                xOffset: (root.workspaceImplicitWidth + workspaceSpacing) * workspaceColIndex
                yOffset: (root.workspaceImplicitHeight + workspaceSpacing) * workspaceRowIndex
                property real xWithinWorkspaceWidget: Math.max((windowData?.at[0] - (monitor?.x ?? 0) - monitorData?.reserved[0]) * root.scale, 0)
                property real yWithinWorkspaceWidget: Math.max((windowData?.at[1] - (monitor?.y ?? 0) - monitorData?.reserved[1]) * root.scale, 0)

                // Radius
                property real minRadius: Appearance.angelEverywhere ? Appearance.angel.roundingSmall
                    : Appearance.inirEverywhere ? Appearance.inir.roundingSmall : Appearance.rounding.small
                property bool workspaceAtLeft: workspaceColIndex === 0
                property bool workspaceAtRight: workspaceColIndex === Config.options.overview.columns - 1
                property bool workspaceAtTop: workspaceRowIndex === 0
                property bool workspaceAtBottom: workspaceRowIndex === Config.options.overview.rows - 1
                property bool workspaceAtTopLeft: (workspaceAtLeft && workspaceAtTop) 
                property bool workspaceAtTopRight: (workspaceAtRight && workspaceAtTop) 
                property bool workspaceAtBottomLeft: (workspaceAtLeft && workspaceAtBottom) 
                property bool workspaceAtBottomRight: (workspaceAtRight && workspaceAtBottom) 
                property real distanceFromLeftEdge: xWithinWorkspaceWidget
                property real distanceFromRightEdge: root.workspaceImplicitWidth - (xWithinWorkspaceWidget + targetWindowWidth)
                property real distanceFromTopEdge: yWithinWorkspaceWidget
                property real distanceFromBottomEdge: root.workspaceImplicitHeight - (yWithinWorkspaceWidget + targetWindowHeight)
                property real distanceFromTopLeftCorner: Math.max(distanceFromLeftEdge, distanceFromTopEdge)
                property real distanceFromTopRightCorner: Math.max(distanceFromRightEdge, distanceFromTopEdge)
                property real distanceFromBottomLeftCorner: Math.max(distanceFromLeftEdge, distanceFromBottomEdge)
                property real distanceFromBottomRightCorner: Math.max(distanceFromRightEdge, distanceFromBottomEdge)
                topLeftRadius: Math.max((workspaceAtTopLeft ? root.largeWorkspaceRadius : root.smallWorkspaceRadius) - distanceFromTopLeftCorner, minRadius)
                topRightRadius: Math.max((workspaceAtTopRight ? root.largeWorkspaceRadius : root.smallWorkspaceRadius) - distanceFromTopRightCorner, minRadius)
                bottomLeftRadius: Math.max((workspaceAtBottomLeft ? root.largeWorkspaceRadius : root.smallWorkspaceRadius) - distanceFromBottomLeftCorner, minRadius)
                bottomRightRadius: Math.max((workspaceAtBottomRight ? root.largeWorkspaceRadius : root.smallWorkspaceRadius) - distanceFromBottomRightCorner, minRadius)

                Timer {
                    id: updateWindowPosition
                    interval: Config.options.hacks.arbitraryRaceConditionDelay
                    repeat: false
                    running: false
                    onTriggered: {
                        window.x = Math.round(xWithinWorkspaceWidget + xOffset)
                        window.y = Math.round(yWithinWorkspaceWidget + yOffset)
                    }
                }

                z: Drag.active ? root.windowDraggingZ : (root.windowZ + windowData?.floating)
                Drag.hotSpot.x: width / 2
                Drag.hotSpot.y: height / 2

                MouseArea {
                    id: dragArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: hovered = true // For hover color change
                    onExited: hovered = false // For hover color change
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    drag.target: parent
                    onPressed: (mouse) => {
                        root.draggingFromWorkspace = windowData?.workspace.id
                        window.pressed = true
                        window.Drag.active = true
                        window.Drag.source = window
                        window.Drag.hotSpot.x = mouse.x
                        window.Drag.hotSpot.y = mouse.y
                        // console.log(`[OverviewWindow] Dragging window ${windowData?.address} from position (${window.x}, ${window.y})`)
                    }
                    onReleased: {
                        if (!CompositorService.isHyprland)
                            return
                        const targetWorkspace = root.draggingTargetWorkspace
                        window.pressed = false
                        window.Drag.active = false
                        root.draggingFromWorkspace = -1
                        if (targetWorkspace !== -1 && targetWorkspace !== windowData?.workspace.id) {
                            Hyprland.dispatch(`movetoworkspacesilent ${targetWorkspace}, address:${window.windowData?.address}`)
                            updateWindowPosition.restart()
                        }
                        else {
                            if (!window.windowData.floating) {
                                updateWindowPosition.restart()
                                return
                            }
                            const percentageX = Math.round((window.x - xOffset) / root.workspaceImplicitWidth * 100)
                            const percentageY = Math.round((window.y - yOffset) / root.workspaceImplicitHeight * 100)
                            Hyprland.dispatch(`movewindowpixel exact ${percentageX}% ${percentageY}%, address:${window.windowData?.address}`)
                        }
                    }
                    onClicked: (event) => {
                        if (!windowData || !CompositorService.isHyprland) return;

                        if (event.button === Qt.LeftButton) {
                            GlobalStates.overviewOpen = false
                            Hyprland.dispatch(`focuswindow address:${windowData.address}`)
                            event.accepted = true
                        } else if (event.button === Qt.MiddleButton) {
                            Hyprland.dispatch(`closewindow address:${windowData.address}`)
                            event.accepted = true
                        }
                    }

                    StyledToolTip {
                        extraVisibleCondition: false
                        alternativeVisibleCondition: dragArea.containsMouse && !window.Drag.active
                        text: `${windowData.title}\n[${windowData.class}] ${windowData.xwayland ? "[XWayland] " : ""}`
                    }
                }

                Rectangle { // Focused workspace indicator
                    id: focusedWorkspaceIndicator
                    property int activeWorkspaceInGroup: monitor.activeWorkspace?.id - (root.workspaceGroup * root.workspacesShown)
                    property int rowIndex: Math.floor((activeWorkspaceInGroup - 1) / Config.options.overview.columns)
                    property int colIndex: (activeWorkspaceInGroup - 1) % Config.options.overview.columns

                // Pequeño inset para que el borde se alinee mejor con las esquinas redondeadas
                property real borderInset: 1

                x: (root.workspaceImplicitWidth + workspaceSpacing) * colIndex + borderInset
                y: (root.workspaceImplicitHeight + workspaceSpacing) * rowIndex + borderInset
                z: root.windowZ
                width: root.workspaceImplicitWidth - borderInset * 2
                height: root.workspaceImplicitHeight - borderInset * 2
                color: "transparent"
                property bool workspaceAtLeft: colIndex === 0
                property bool workspaceAtRight: colIndex === Config.options.overview.columns - 1
                property bool workspaceAtTop: rowIndex === 0
                property bool workspaceAtBottom: rowIndex === Config.options.overview.rows - 1
                property real baseLargeRadius: root.largeWorkspaceRadius
                property real baseSmallRadius: root.smallWorkspaceRadius
                property real largeWorkspaceRadius: Math.max(0, baseLargeRadius - borderInset)
                property real smallWorkspaceRadius: Math.max(0, baseSmallRadius - borderInset)
                topLeftRadius: (workspaceAtLeft && workspaceAtTop) ? largeWorkspaceRadius : smallWorkspaceRadius
                topRightRadius: (workspaceAtRight && workspaceAtTop) ? largeWorkspaceRadius : smallWorkspaceRadius
                bottomLeftRadius: (workspaceAtLeft && workspaceAtBottom) ? largeWorkspaceRadius : smallWorkspaceRadius
                bottomRightRadius: (workspaceAtLeft && workspaceAtBottom) ? largeWorkspaceRadius : smallWorkspaceRadius
                border.width: 2
                border.color: root.activeBorderColor
                Behavior on x {
                    enabled: root.focusAnimEnabled && Appearance.animationsEnabled
                    animation: NumberAnimation {
                        duration: root.focusAnimDuration
                        easing.type: Appearance.animation.elementMoveFast.type
                        easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                    }
                }
                Behavior on y {
                    enabled: root.focusAnimEnabled && Appearance.animationsEnabled
                    animation: NumberAnimation {
                        duration: root.focusAnimDuration
                        easing.type: Appearance.animation.elementMoveFast.type
                        easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                    }
                }
                Behavior on topLeftRadius {
                    enabled: root.focusAnimEnabled && Appearance.animationsEnabled
                    animation: NumberAnimation {
                        duration: root.focusAnimDuration
                        easing.type: Appearance.animation.elementMoveEnter.type
                        easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                    }
                }
                Behavior on topRightRadius {
                    enabled: root.focusAnimEnabled && Appearance.animationsEnabled
                    animation: NumberAnimation {
                        duration: root.focusAnimDuration
                        easing.type: Appearance.animation.elementMoveEnter.type
                        easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                    }
                }
                Behavior on bottomLeftRadius {
                    enabled: root.focusAnimEnabled && Appearance.animationsEnabled
                    animation: NumberAnimation {
                        duration: root.focusAnimDuration
                        easing.type: Appearance.animation.elementMoveEnter.type
                        easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                    }
                }
                Behavior on bottomRightRadius {
                    enabled: root.focusAnimEnabled && Appearance.animationsEnabled
                    animation: NumberAnimation {
                        duration: root.focusAnimDuration
                        easing.type: Appearance.animation.elementMoveEnter.type
                        easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                    }
                }
            }
        }
    }
    }
}
