pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.shared.overlay
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    function dismiss() {
        if (OverlayContext.recorderSelectionAction.length > 0)
            OverlayContext.recorderSelectionAction = ""
        GlobalStates.regionSelectorOpen = false
    }

    readonly property var action: GlobalStates.regionSelectorAction
    readonly property var selectionMode: GlobalStates.regionSelectorMode
    
    Variants {
        model: Quickshell.screens
        delegate: Loader {
            id: regionSelectorLoader
            required property var modelData
            active: GlobalStates.regionSelectorOpen
                && (!GlobalStates.regionSelectorWholeScreen || regionSelectorLoader.modelData === GlobalStates.focusedScreen)

            sourceComponent: RegionSelection {
                screen: regionSelectorLoader.modelData
                onDismiss: root.dismiss()
                action: root.action
                selectionMode: root.selectionMode
            }
        }
    }

    // Native annotation editor (Edit action). Lives in this Scope so it survives
    // the selection overlay dismissing.
    Loader {
        active: GlobalStates.annotationEditorOpen
        sourceComponent: AnnotationEditor {}
    }

}
