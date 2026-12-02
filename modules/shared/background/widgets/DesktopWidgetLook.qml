pragma Singleton
pragma ComponentBehavior: Bound
import Quickshell
import qs.modules.common
import qs.services

Singleton {
    id: root
    FamilyPartLoader { id: provider; part: "widgetLook" }
    WidgetLook { id: plain }
    readonly property var look: provider.item ?? plain
    readonly property string lender: DesktopWidgetDesign.faceDesigns.map(entry => String(entry.family ?? ""))
        .find(family => family.length > 0 && family !== Plugins.active) ?? ""
    FamilyPartLoader { id: lent; part: "widgetLook"; family: root.lender }
    function lookOf(family: string): var { return family.length > 0 && family !== Plugins.active ? lent.item ?? plain : root.look }
    function holds(held: var, family: string): bool {
        if (!Plugins.ready) return false
        const lending = family.length > 0 && family !== Plugins.active
        const own = Plugins.part(lending ? family : Plugins.active, "widgetLook")
        if (own.length === 0) return !lending && held === plain
        const loader = lending ? lent : provider
        return held !== plain && held === loader.item && loader.source === own
    }
}
