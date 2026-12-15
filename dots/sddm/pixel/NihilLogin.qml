import QtQuick
import "."

LoginSurface {
    id: root
    field: entry.input
    readonly property var card: scene.panel
    clockBlock: scene.face
    accountBlock: scene.panel
    editableParts: ({date:scene.datePart, controls:toolbar})
    NihilScene {
        id: scene
        anchors.fill: parent
        options: Object.assign({cx:50,cy:13,ux:50,uy:82,size:90,weight:30,dim:27,blur:30,
            panel:58,radius:32,zoom:100,focusX:50,focusY:50,clock:2,date:1,avatar:1,name:1,
            align:1,card:0,type:0,picture:0,tint:0,bar:1,showClock:1},root.design)
        primary: root.primary
        displayName: root.core.userName
        picture: options.picture === 2 && config.studioPicture ? config.studioPicture : config.background || ""
        surface: config.surfaceColor || root.core.surface
        accent: config.primaryColor || root.core.accent
        mainFont: root.core.fontMain
        clockFont: root.core.fontClock
        now: root.core.now
    }
    Item {
        x: root.card.x
        y: root.card.y
        width: root.card.width
        height: root.card.height
        visible: root.primary
        LoginAvatar {
            visible: !!scene.options.avatar
            x: root.card.avatarX
            y: root.card.avatarY
            width: root.card.avatarSize
            height: width
            name: root.core.userName
            icon: root.core.userIcon
            fontFamily: root.core.fontMain
        }
        MouseArea {
            visible: root.core.manyUsers && root.card.labels
            width: parent.width
            height: parent.height-root.card.pad-root.card.line
            cursorShape: Qt.PointingHandCursor
            onClicked: root.core.nextUser()
        }
        Item {
            x: root.card.pad + root.shakeX
            y: parent.height-root.card.pad-height
            width: parent.width-2*root.card.pad
            height: root.card.line
            LoginEntry {
                id: entry
                x: 15*scene.u
                width: Math.max(1,submit.x-x)
                height: parent.height
                d: root.d
                busy: root.core.signingIn
                markColour: scene.ink
                markSize: root.px(11)
                markGap: root.px(10)
                caretColour: root.core.failed ? root.core.danger : scene.hue
                caretHeight: root.px(28)
                placeholder: root.core.text.password
                placeholderColour: Qt.alpha(scene.ink,0.77)
                fontFamily: root.core.fontMain
                fontSize: Math.round(20*scene.u)
                onSubmitted: root.core.signIn()
                onEdited: root.core.typed()
            }
            LoginSubmit {
                id: submit
                x: parent.width-width-6*scene.u
                anchors.verticalCenter: parent.verticalCenter
                width: parent.height-12*scene.u
                height: width
                d: root.d
                shown: entry.count > 0
                busy: root.core.signingIn
                fill: scene.hue
                ink: scene.inkOnHue
                symbolFont: root.core.symbolFont
                onActivated: root.core.signIn()
            }
        }
    }
    component Action: LoginAction {
        d: root.d
        size: root.px(42)
        fontSize: root.type(15)
        fontFamily: root.core.fontMain
        symbolFont: root.core.symbolFont
        ink: scene.ink
    }
    Rectangle {
        id: toolbar
        transform: StudioOffset { part: toolbar; canvas: root; design: root.design; key: "controls" }
        visible: root.primary
        width: controls.implicitWidth+root.px(24)
        height: root.px(50)
        radius: height/2
        x: parent.width-width-root.px(24)
        y: scene.options.bar ? root.px(16) : parent.height-height-root.px(16)
        color: Qt.alpha(scene.paper,0.8)
        scale: Math.min(1,(parent.width-root.px(36))/width)
        transformOrigin: Item.Right
        Row {
            id: controls
            anchors.centerIn: parent
            Action { visible: root.core.manyUsers; glyph: "person"; label: scene.options.name ? "" : root.core.userLogin; onActivated: root.core.nextUser() }
            Action { visible: root.core.manySessions; glyph: "desktop_windows"; label: root.core.sessionName; onActivated: root.core.nextSession() }
            Action { visible: root.core.manyLayouts; glyph: "keyboard"; label: root.core.layoutName; onActivated: root.core.nextLayout() }
            Action { visible: sddm.canSuspend; glyph: "bedtime"; onActivated: sddm.suspend() }
            Action { visible: sddm.canReboot; glyph: "restart_alt"; onActivated: sddm.reboot() }
            Action { visible: sddm.canPowerOff; glyph: "power_settings_new"; onActivated: sddm.powerOff() }
        }
    }
    Rectangle {
        visible: root.primary && hint.text.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: scene.options.bar ? parent.height-height-root.px(16) : root.px(16)
        width: Math.min(parent.width-20, hint.implicitWidth+root.px(44))
        height: root.px(46)
        radius: height/2
        color: "#ed15161b"
        Text {
            id: hint
            anchors.centerIn: parent
            width: parent.width-root.px(28)
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            text: root.core.hint
            textFormat: Text.PlainText
            color: root.core.hintIsWarning ? root.core.danger : "#ffffff"
            font.family: root.core.fontMain
            font.pixelSize: root.type(18)
        }
    }
}
