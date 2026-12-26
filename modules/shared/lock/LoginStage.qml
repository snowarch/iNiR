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
    readonly property var greeterStrings: ({login:Translation.tr("Sign in"),password:Translation.tr("Password"),suspend:Translation.tr("Sleep"),reboot:Translation.tr("Restart"),shutdown:Translation.tr("Shut down"),loginFailed:"",capslockWarning:""})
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
    readonly property var irisType: Plugins.setting("iris","loginType",({}))
    readonly property var irisScene: Plugins.setting("iris","loginScene",({}))
    readonly property var irisSession: Plugins.setting("iris","loginSession",({}))
    readonly property var ansiLook: Plugins.setting("ansi","loginLook",({}))
    readonly property var waffleClock: Plugins.setting("waffle","loginClock",({}))
    readonly property var waffleBlur: Plugins.setting("waffle","loginBlur",({}))
    readonly property var waffleDim: Plugins.setting("waffle","loginDim",({}))
    property var config: ({
        rehearsal:true, miniature:stage.miniature, draft:stage.draft, accountView:stage.accountView,
        background:Wallpapers.stillUrlFor(Wallpapers.currentFamilyWallpaperPath(Plugins.active)),
        studioPicture:stage.customPicture, symbolFont:Appearance.font.family.iconMaterial,
        primaryColor:FamilyStyle.accent, onPrimaryColor:FamilyStyle.inkOnAccent,
        surfaceColor:FamilyStyle.surface, surfaceContainerColor:FamilyStyle.surfaceHigh,
        backgroundColor:FamilyStyle.surface, onSurfaceColor:FamilyStyle.text, onSurfaceVariantColor:FamilyStyle.textSecondary,
        irisAccent:FamilyStyle.accent, irisSurface:FamilyStyle.surface, irisFontMain:Plugins.setting("iris","font",undefined),
        irisFontClock:stage.irisType.clockFont === "main" ? Plugins.setting("iris","font",undefined)
            : stage.irisType.clockFont === "title" ? Plugins.setting("iris","loginTitleFont",undefined)
            : Plugins.setting("iris","loginNumbersFont",undefined),
        irisClockFormat:stage.irisType.clockFormat,
        irisDateFormat:stage.irisType.dateFormat, irisTypeScale:stage.irisType.scale,
        irisSceneSource:stage.irisScene.source,
        irisPicture:stage.irisScene.source === "custom" ? Wallpapers.stillUrlFor(stage.irisScene.path || "") : "",
        irisName:stage.irisSession.name, irisAvatar:stage.irisSession.avatar,
        waffleFont:Plugins.setting("waffle","font",undefined), waffleFontScale:Plugins.setting("waffle","loginFontScale",undefined),
        waffleClockStyle:stage.waffleClock.style, waffleClockPosition:stage.waffleClock.position,
        waffleBlur:stage.waffleBlur.enable, waffleBlurRadius:stage.waffleBlur.radius,
        waffleDim:stage.waffleDim.enable ? stage.waffleDim.opacity : 0,
        irisHint:stage.irisSession.hint,
        ansiFont:stage.ansiLook.font, ansiFrame:stage.ansiLook.frame, ansiDigits:stage.ansiLook.digits, ansiCase:stage.ansiLook.letterCase,
        materialShapeChars:Config.options?.lock?.materialShapeChars
    })
    source: Qt.resolvedUrl("../../../dots/sddm/pixel/"+Layout.file(stage.look,stage.style))
}
