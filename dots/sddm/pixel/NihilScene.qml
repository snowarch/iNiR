pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

// NiHiL’s dial and frosted account plate. The entry is owned by LoginSurface.
Item {
    id: scene
    property var options: ({})
    property url picture
    property color surface: "#181b22"
    property color accent: "#abc7f4"
    property string displayName: ""
    property string mainFont: "Inter"
    property string clockFont: "Rubik"
    property date now: new Date()
    property bool primary: true
    readonly property alias panel: account
    readonly property alias face: clockFace
    readonly property alias datePart: dateLabel
    readonly property real unit: Math.max(0.03, Math.min(width / 1440, height / 900))
    readonly property bool narrow: width < height
    readonly property real scaleUnit: narrow ? Math.min(height / 1080, width / 640) : unit
    readonly property real u: Math.max(0.7, Math.min(2.6,scaleUnit))
    readonly property color hue: /^#[0-9a-fA-F]{6}$/.test(options.accent || "") ? options.accent : accent
    readonly property color onHue: 0.213*hue.r + 0.715*hue.g + 0.072*hue.b > 0.57 ? "#111217" : "#ffffff"
    readonly property color ink: options.tint===2 ? "#191a1e" : "#fafafd"
    readonly property color paper: options.tint===2 ? "#f6f6fa" : options.tint===1 ? "#101116" : Qt.darker(surface,Math.max(surface.r,surface.g,surface.b)>0.62 ? 3 : 1.1)
    readonly property bool soft: GraphicsInfo.api===GraphicsInfo.Software
    function n(k,lo,hi) { return Math.max(lo,Math.min(hi,Number(options[k])||0)) }
    function point(block,hor) {
        const size=hor ? block.width : block.height
        const space=hor ? width : height
        const key=(block===clockFace ? "c" : "u")+(hor ? "x" : "y")
        return Math.max(0,space-size)*n(key,0,100)/100
    }
    clip: true
    Rectangle { anchors.fill: parent; color: scene.options.picture === 1 ? scene.options.backgroundColor || scene.paper : scene.surface }
    Image {
        id: photograph
        width: scene.width*scene.n("zoom",100,180)/100
        height: scene.height*scene.n("zoom",100,180)/100
        x: (scene.width-width)*scene.n("focusX",0,100)/100
        y: (scene.height-height)*scene.n("focusY",0,100)/100
        source: scene.options.picture===1 ? "" : scene.picture
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: Math.ceil(scene.width * scene.n("zoom",100,180)/100)
        asynchronous: true
        cache: false
        // retainWhileLoading is Qt 6.10+; a static binding fails the whole theme on older Qt (Debian 13 ships 6.8).
        Component.onCompleted: if ("retainWhileLoading" in photograph) photograph.retainWhileLoading = true
        layer.enabled: !scene.soft && scene.options.blur>0
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 64
            blur: scene.n("blur",0,100)/100
            autoPaddingEnabled: false
        }
    }
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(scene.options.tint===2 ? "#ffffff" : "#020307",scene.n("dim",0,100)/100)
    }

    // Keep white type legible even against a bright sky at low dim levels.
    Rectangle {
        anchors.fill: parent
        visible: scene.options.picture !== 1 && !!scene.options.showClock
        rotation: scene.options.cy > 50 ? 180 : 0
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(scene.options.tint===2 ? "#ffffff" : "#050810",0.28) }
            GradientStop { position: 0.64; color: "transparent" }
        }
    }
    Item {
        id: clockFace
        visible: !!scene.options.showClock
        readonly property bool ring: scene.options.clock===2
        readonly property bool stacked: scene.options.clock===1
        readonly property real factor: scene.n("size",55,160)/100
        readonly property int align: scene.options.align===0 ? Text.AlignLeft : scene.options.align===2 ? Text.AlignRight : Text.AlignHCenter
        width: Math.min(scene.width-12,scene.u*(ring ? 392 : stacked ? 354 : scene.options.seconds ? 822 : 630)*factor, ring ? scene.height*0.64 : scene.width)
        height: ring ? width : Math.min(scene.height*0.64,scene.u*(stacked ? 354 : 235)*factor)
        x: scene.point(clockFace,true)
        y: scene.point(clockFace,false)
        Rectangle {
            visible: clockFace.ring
            anchors.fill: parent
            radius: width/2
            color: Qt.alpha(scene.paper,0.27)
        }
        Repeater {
            model: clockFace.ring ? 60 : 0
            delegate: Item {
                id: tick
                required property int index
                anchors.fill: parent
                rotation: index*6
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.max(1,2*scene.u)
                    height: parent.height*(tick.index%5===0 ? 0.053 : 0.026)
                    color: tick.index<=scene.now.getMinutes() ? scene.hue : Qt.alpha(scene.ink,0.38)
                }
            }
        }
        Column {
            anchors.centerIn: parent
            width: parent.width*(clockFace.ring ? 0.8 : 0.96)
            spacing: 4*scene.u
            Text {
                width: parent.width
                height: clockFace.height*(clockFace.ring ? 0.31 : clockFace.stacked ? 0.8 : 0.68)
                readonly property string hours: scene.options.twelve ? String((scene.now.getHours()+11)%12+1) : Qt.formatTime(scene.now,"HH")
                text: hours+(clockFace.stacked ? "\n" : ":")+Qt.formatTime(scene.now,scene.options.seconds ? "mm:ss" : "mm")
                    +(scene.options.twelve ? " "+Qt.formatTime(scene.now,"AP") : "")
                color: scene.ink
                font.family: [scene.clockFont,scene.mainFont,"serif","monospace"][scene.n("type",0,3)]
                font.pixelSize: Math.max(1,Math.round(height*(clockFace.stacked ? 0.51 : 1.1)))
                font.weight: scene.n("weight",10,90)*10
                minimumPixelSize: 6
                fontSizeMode: Text.Fit
                horizontalAlignment: clockFace.align
                verticalAlignment: Text.AlignVCenter
                style: Text.Raised
                styleColor: "#48000000"
            }
            Text {
                id: dateLabel
                transform: StudioOffset { part: dateLabel; canvas: scene; design: scene.options; key: "date" }
                visible: scene.options.date>0
                width: parent.width
                text: Qt.locale().toString(scene.now,scene.options.date===2 ? "ddd, d MMM" : "dddd d MMMM yyyy")
                horizontalAlignment: clockFace.align
                font.family: scene.mainFont
                font.pixelSize: Math.max(1,Math.round(26*scene.u*clockFace.factor))
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 5
                color: scene.ink
            }
        }
    }

    Rectangle {
        id: account
        visible: scene.primary
        readonly property bool vertical: scene.options.card===1
        readonly property bool labels: scene.options.name || scene.options.avatar
        width: Math.max(1,Math.min(scene.width-20,(vertical ? 428 : 572)*scene.u))
        height: Math.min(scene.height*0.49,(vertical ? 110+(scene.options.avatar ? 92 : 0)+(scene.options.name ? 46 : 0) : 98+(labels ? 58 : 0))*scene.u)
        x: scene.point(account,true)
        y: scene.point(account,false)
        color: Qt.alpha(scene.paper, scene.n("panel",0,100)/100)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(Qt.tint(scene.paper,Qt.alpha(scene.ink,0.12)),scene.n("panel",0,100)/100) }
            GradientStop { position: 1; color: account.color }
        }
        radius: Math.min(height/2,scene.n("radius",0,78)*scene.u)
        border.width: 1
        border.color: Qt.alpha(scene.ink,0.18)
        readonly property real line: Math.max(1,Math.min(58*scene.u,height*0.63))
        readonly property real pad: 21*scene.u
        readonly property real avatarSize: (vertical ? 78 : 43)*scene.u
        readonly property real avatarX: vertical ? (width-avatarSize)/2 : pad
        readonly property real avatarY: (vertical ? 18 : 20)*scene.u
        Text {
            visible: !!scene.options.name
            x: account.vertical ? account.pad : account.pad+(scene.options.avatar ? 59*scene.u : 0)
            y: account.vertical ? (scene.options.avatar ? 101 : 18)*scene.u : 18*scene.u
            width: Math.max(1,account.width-x-account.pad)
            height: 44*scene.u
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: account.vertical ? Text.AlignHCenter : Text.AlignLeft
            text: scene.displayName
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.family: scene.mainFont
            font.pixelSize: Math.max(1,Math.round(23*scene.u))
            font.weight: Font.DemiBold
            color: scene.ink
        }
        Rectangle {
            id: strip
            x: account.pad; y: account.height-height-account.pad
            width: Math.max(1,account.width-2*x)
            height: account.line
            radius: Math.min(height/2,account.radius*0.74)
            color: Qt.alpha(scene.ink,0.13)
            border.color: Qt.alpha(scene.ink,0.24)
        }
    }
}
