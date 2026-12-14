pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.services
import "../../../dots/sddm/pixel/StudioLayout.js" as Layout

// Dynamic context is deliberate. On the greeter these names belong to SDDM.
Loader {
    id: stage
    required property string look
    required property string style
    required property var draft
    property bool accountView: false
    property bool miniature: false
    readonly property string customPicture: draft.picture === 2 ? Wallpapers.stillUrlFor(draft.path || "") : ""
    readonly property var greeterStrings: ({password:Translation.tr("Password"),loginFailed:"",capslockWarning:""})
    enabled: false
    focus: false
    property QtObject sddm: QtObject {
        readonly property bool canSuspend: true
        readonly property bool canReboot: true
        readonly property bool canPowerOff: true
        readonly property string hostName: "iNiR"
        signal loginFailed()
        signal loginSucceeded()
        signal informationMessage(string message)
    }
    property var userModel: ({count:0, lastIndex:0, lastUser:SystemInfo.username})
    // Expose session/layout controls in the full editor even on a machine
    // with only one installed session. The stage is non-interactive.
    property var sessionModel: ({count:stage.miniature ? 0 : 2, lastIndex:0,
        index:(row,column)=>row, data:(row,role)=>row===0 ? "Desktop" : "Alternative"})
    property var keyboard: ({layouts:stage.miniature ? [] : [{shortName:"us"},{shortName:"es"}], currentLayout:0, capsLock:false})
    property var config: ({
        rehearsal:true, miniature:stage.miniature, draft:stage.draft, accountView:stage.accountView,
        background:Wallpapers.stillUrlFor(Wallpapers.currentFamilyWallpaperPath(Plugins.active)),
        studioPicture:stage.customPicture, symbolFont:Appearance.font.family.iconMaterial,
        primaryColor:FamilyStyle.accent, onPrimaryColor:FamilyStyle.inkOnAccent,
        surfaceColor:FamilyStyle.surface, surfaceContainerColor:FamilyStyle.surfaceHigh,
        backgroundColor:FamilyStyle.surface, onSurfaceColor:FamilyStyle.text, onSurfaceVariantColor:FamilyStyle.textSecondary,
        irisAccent:FamilyStyle.accent, irisSurface:FamilyStyle.surface, irisFontMain:Config.options?.iris?.appearance?.fontFamily,
        irisFontClock:Config.options?.iris?.lock?.type?.clockFont === "main" ? Config.options.iris.appearance.fontFamily
            : Config.options?.iris?.lock?.type?.clockFont === "title" ? Config.options.iris.appearance.titleFontFamily
            : Config.options?.iris?.appearance?.numbersFontFamily,
        irisClockFormat:Config.options?.iris?.lock?.type?.clockFormat,
        irisDateFormat:Config.options?.iris?.lock?.type?.dateFormat, irisTypeScale:Config.options?.iris?.lock?.type?.scale,
        irisSceneSource:Config.options?.iris?.lock?.scene?.source,
        irisPicture:Config.options?.iris?.lock?.scene?.source === "custom" ? Wallpapers.stillUrlFor(Config.options.iris.lock.scene.path || "") : "",
        irisName:Config.options?.iris?.lock?.blocks?.session?.name, irisAvatar:Config.options?.iris?.lock?.blocks?.session?.avatar,
        waffleFont:Config.options?.waffles?.theming?.font?.family, waffleFontScale:Config.options?.waffles?.theming?.font?.scale,
        waffleClockStyle:Config.options?.waffles?.lock?.clock?.style, waffleClockPosition:Config.options?.waffles?.lock?.clock?.position,
        waffleBlur:Config.options?.waffles?.lock?.blur?.enable, waffleBlurRadius:Config.options?.waffles?.lock?.blur?.radius,
        waffleDim:Config.options?.waffles?.lock?.dim?.enable ? Config.options.waffles.lock.dim.opacity : 0,
        irisHint:Config.options?.iris?.lock?.blocks?.session?.hint,
        materialShapeChars:Config.options?.lock?.materialShapeChars
    })
    source: Qt.resolvedUrl("../../../dots/sddm/pixel/"+Layout.file(stage.look,stage.style))
}
