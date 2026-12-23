// Classic follows the two-stage Material lock screen, using the distribution Qt.
import QtQuick 2.15
import QtQuick.Layouts 1.15
import Qt5Compat.GraphicalEffects
import "."
import "StudioLayout.js" as Design

MouseArea {
    id: root
    readonly property bool software: GraphicsInfo.api === GraphicsInfo.Software
    readonly property var design: Design.read(config)
    readonly property alias clockBlock: clockGroup
    readonly property alias accountBlock: loginContent
    readonly property var editableParts: ({date:dateText, avatar:avatarPart, name:namePart, password:passwordPill, controls:powerPart})
    property date now: new Date()
    Timer {
        interval: root.design.seconds ? 1000 : Math.max(1000, (60 - root.now.getSeconds()) * 1000)
        running: clockView.visible
        repeat: true
        onTriggered: root.now = new Date()
    }
    function clockString() {
        const date = root.now
        return Qt.formatTime(date, (design.twelve ? "h:mm" : "HH:mm") + (design.seconds ? ":ss" : "") + (design.twelve ? " AP" : ""))
    }
    focus: config.rehearsal !== true; hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    // ── SDDM state ─────────────────────────────────────────────────────────
    property int currentSessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property int currentUserIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property bool loginInProgress: false
    property string notice: ""
    property bool loginFailed: false
    property bool keyboardOpen: false
    property bool sessionPopupOpen: false
    property string currentView: config.rehearsal === true && config.accountView ? "login" : "clock"
    property bool showLoginView: currentView === "login"

    // User/session data — Qt.DisplayRole is undefined in sddm-greeter;
    // use explicit SDDM role numbers (verified via diagnostic dump):
    //   UserModel:    NameRole = UserRole+1, RealNameRole = UserRole+2
    //   SessionModel: NameRole = UserRole+4
    readonly property int _nameRole:     Qt.UserRole + 1
    readonly property int _realNameRole: Qt.UserRole + 2
    readonly property int _iconRole:     Qt.UserRole + 4
    readonly property int _sessNameRole: Qt.UserRole + 4   // session display name

    readonly property string currentUserLogin: {
        if (userModel.count <= 0) return userModel.lastUser || ""
        var v = userModel.data(userModel.index(root.currentUserIndex, 0), root._nameRole)
        return (v !== undefined && v !== null) ? String(v) : (userModel.lastUser || "")
    }
    readonly property string currentUserName: {
        if (userModel.count <= 0) return root.currentUserLogin
        var v = userModel.data(userModel.index(root.currentUserIndex, 0), root._realNameRole)
        var s = (v !== undefined && v !== null) ? String(v) : ""
        return s.length > 0 ? s : root.currentUserLogin
    }
    readonly property bool multiUser: userModel.count > 1
    readonly property string currentUserIcon: {
        if (userModel.count <= 0) return ""
        var v = userModel.data(userModel.index(root.currentUserIndex, 0), root._iconRole)
        return (v !== undefined && v !== null) ? String(v) : ""
    }

    readonly property string currentSessionName: {
        if (sessionModel.count <= 0) return "Desktop"
        var v = sessionModel.data(sessionModel.index(root.currentSessionIndex, 0), root._sessNameRole)
        return (v !== undefined && v !== null && String(v).length > 0) ? String(v) : "Desktop"
    }

    // ── Theme (synced from matugen by inir-accel sddm-sync) ──────────────────
    readonly property color colPrimary:          root.design.accent || config.primaryColor          || "#cba6f7"
    readonly property color colOnPrimary:        config.onPrimaryColor        || "#1e1e2e"
    readonly property color colSurface:          config.surfaceColor          || "#1e1e2e"
    readonly property color colSurfaceContainer: config.surfaceContainerColor || "#181825"
    readonly property color colOnSurface:        config.onSurfaceColor        || "#cdd6f4"
    readonly property color colOnSurfaceVariant: config.onSurfaceVariantColor || "#9399b2"
    readonly property color colBackground:       config.backgroundColor       || "#1e1e2e"
    readonly property color colError:            config.errorColor            || "#f38ba8"
    readonly property real  blurRadius:          design.blur !== undefined ? design.blur*0.64 : isNaN(Number(config.blurRadius)) ? 64 : Number(config.blurRadius)
    readonly property bool materialShapeChars:   String(config.materialShapeChars || "false").toLowerCase() === "true"
    // What sits under text follows the text: dark washes and shadows under light text, light ones under dark text
    // (a light-mode palette), or the dark text drowns in its own smoke.
    readonly property bool lightText: (0.2126 * colOnSurface.r + 0.7152 * colOnSurface.g + 0.0722 * colOnSurface.b) > 0.5
    function wash(alpha) { return lightText ? Qt.rgba(0, 0, 0, alpha) : Qt.rgba(1, 1, 1, alpha) }

    function symFont(): string {
        return config.rehearsal === true ? config.symbolFont : materialSymbolsFont.status === FontLoader.Ready ? materialSymbolsFont.name : ""
    }

    function makeFileUrl(p): string {
        if (config.rehearsal === true) return ""
        if (!p || p.length === 0) return ""
        return p.startsWith("file://") ? p : "file://" + p
    }

    // Let SDDM resolve the selected user's avatar. Its UserModel already
    // applies FacesDir / ~/.face.icon / AccountsService policy and exposes a
    // greeter-ready URL through the `icon` role. The bundled copy remains a
    // fallback for systems where the model has no user-specific icon.
    readonly property string _avatarPath0: root.currentUserIcon
    readonly property string _avatarPath1: Qt.resolvedUrl("assets/user-face.png")
    readonly property string _avatarPath2: ""
    readonly property string _avatarPath3: ""

    function switchToLogin(captureChar) {
        root.currentView = "login"
        Qt.callLater(function() {
            passwordBox.forceActiveFocus()
            if (captureChar && captureChar.length === 1 && captureChar.charCodeAt(0) >= 32)
                passwordBox.text += captureChar
        })
    }

    function attemptLogin() {
        if (root.loginInProgress) return
        root.notice = ""
        root.loginInProgress = true
        root.loginFailed = false
        sddm.login(root.currentUserLogin, passwordBox.text, root.currentSessionIndex)
    }

    FontLoader { id: materialSymbolsFont; source: config.rehearsal === true ? "" : "fonts/MaterialSymbolsRounded.ttf" }

    Connections {
        target: sddm
        function onLoginSucceeded() { unlockFadeAnim.start() }
        function onInformationMessage(message) {
            if (root.loginInProgress) root.notice = String(message || "")
        }
        function onLoginFailed() {
            root.loginInProgress = false
            root.notice = ""
            passwordBox.text = ""
            root.loginFailed = true
            shakeAnim.restart()
        }
    }

    // ── BACKGROUND ─────────────────────────────────────────────────────────
    Rectangle { anchors.fill: parent; color: root.design.picture === 1 && root.design.backgroundColor ? root.design.backgroundColor : root.colBackground; z: -1 }

    LoginPicture {
        id: wallpaper
        anchors.fill: parent
        design: root.design; source: Design.picture(root.design, config, config.background || "")
        layer.enabled: !root.software && (root.showLoginView || root.design.blur > 0)
        layer.effect: FastBlur {
            radius: root.showLoginView || root.design.blur > 0 ? root.blurRadius : 0
            Behavior on radius { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        }
        transform: Scale {
            origin.x: wallpaper.width / 2; origin.y: wallpaper.height / 2
            xScale: root.showLoginView ? 1.06 : 1.0; yScale: root.showLoginView ? 1.06 : 1.0
            Behavior on xScale { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
            Behavior on yScale { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
        }
    }


    // Light text over a light picture gets the even veil the sync measured for it (`irisLift`); dark text needs none.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, root.design.dim !== undefined ? root.design.dim/100 : root.lightText ? Math.max(0, Math.min(0.5, Number(config.irisLift) || 0)) : 0)
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.wash(0.1) }
            GradientStop { position: 0.5; color: root.wash(0.05) }
            GradientStop { position: 1.0; color: root.wash(0.3) }
        }
    }

    Rectangle {
        id: smokeOverlay; anchors.fill: parent; color: root.wash(root.lightText ? 0.24 : 0.42)
        opacity: root.showLoginView ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
    }

    Rectangle {
        id: unlockOverlay; anchors.fill: parent; color: root.colBackground; opacity: 0; z: 100
        NumberAnimation { id: unlockFadeAnim; target: unlockOverlay; property: "opacity"
            from: 0; to: 1; duration: 300; easing.type: Easing.InQuad }
    }

    // ── CLOCK VIEW ─────────────────────────────────────────────────────────
    Item {
        id: clockView
        anchors.fill: parent
        opacity: root.showLoginView ? 0 : 1
        visible: opacity > 0
        onVisibleChanged: if (visible) root.now = new Date()
        scale: root.showLoginView ? 0.96 : 1
        Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: 450; easing.type: Easing.OutBack } }

        ColumnLayout {
            id: clockGroup
            x: Design.position(root.design.cx,root.width,width,(root.width-width)/2)
            y: Design.position(root.design.cy,root.height,height,root.height * 0.37 - height / 2)
            spacing: 8

            Text {
                id: clockText
                Layout.alignment: Qt.AlignHCenter
                text: root.clockString()
                readonly property int figureSize: Design.size(root.design, Math.min(196, Math.max(104, root.height * 0.158)), root.width / (root.design.seconds ? 6.5 : 4.8))
                font.pixelSize: figureSize
                font.weight: (root.design.weight || 55) * 10
                font.family: Design.face(root.design, "Roboto")
                font.letterSpacing: -Math.round(figureSize * 0.035)
                font.features: ({ "tnum": 1 })
                color: root.colOnSurface
                layer.enabled: !root.software
                layer.effect: DropShadow { horizontalOffset: 0; verticalOffset: 3; radius: 16; samples: 33; color: root.wash(0.5) }
            }

            Text {
                id: dateText
                transform: StudioOffset { part: dateText; canvas: root; design: root.design; key: "date" }
                visible: root.design.date !== 0
                Layout.alignment: Qt.AlignHCenter
                readonly property string dateLabel: Qt.locale().toString(root.now, root.design.date === 2 ? "ddd d MMM" : "dddd, d MMMM")
                text: dateLabel.charAt(0).toUpperCase() + dateLabel.slice(1)
                font.pixelSize: Math.max(19, Math.min(30, Math.round(root.height / 42)))
                font.weight: Font.Medium
                color: root.colOnSurface
                layer.enabled: !root.software
                layer.effect: DropShadow { horizontalOffset: 0; verticalOffset: 1; radius: 8; samples: 17; color: root.wash(0.4) }
            }
        }

        Text {
            id: hintText
            anchors.bottom: parent.bottom; anchors.bottomMargin: 40
            anchors.horizontalCenter: parent.horizontalCenter
            text: greeterStrings.login || greeterStrings.password
            font.pixelSize: 15; color: root.colOnSurface
            opacity: hintOpacity
            property real hintOpacity: 0.92
            layer.enabled: !root.software
            layer.effect: DropShadow { horizontalOffset: 0; verticalOffset: 1; radius: 4; samples: 9; color: root.wash(0.3) }
            Behavior on hintOpacity { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
            Timer { interval: 4000; running: clockView.visible; onTriggered: hintText.hintOpacity = 0 }
            Connections {
                target: clockView
                function onVisibleChanged() {
                    if (clockView.visible) { hintText.hintOpacity = 0.92 }
                }
            }
        }
    }

    // ── LOGIN VIEW ─────────────────────────────────────────────────────────
    Item {
        id: loginView
        anchors.fill: parent
        opacity: root.showLoginView ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }

        ColumnLayout {
            id: loginContent
            x: Design.position(root.design.ux,root.width,width,(root.width-width)/2)
            y: Design.position(root.design.uy,root.height,height,(root.height-height)/2)
            spacing: 16
            property real animProgress: root.showLoginView ? 1 : 0
            Behavior on animProgress { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }

            // Avatar (100×100 + accent ring) — matches LockSurface exactly
            Item {
                id: avatarPart
                transform: StudioOffset { part: avatarPart; canvas: root; design: root.design; key: "avatar" }
                Layout.alignment: Qt.AlignHCenter
                visible: root.design.avatar !== 0
                width: 100; height: 100
                opacity: Math.min(1, loginContent.animProgress * 3)
                scale: 0.8 + 0.2 * Math.min(1, loginContent.animProgress * 3)
                Behavior on scale { NumberAnimation { duration: 350; easing.type: Easing.OutBack } }

                Rectangle {
                    anchors.centerIn: parent; width: 108; height: 108; radius: width / 2
                    color: "transparent"; border.color: root.colPrimary; border.width: 3; opacity: 0.8
                    layer.enabled: !root.software
                    layer.effect: DropShadow { horizontalOffset: 0; verticalOffset: 4; radius: 16; samples: 33; color: Qt.rgba(0,0,0,0.4) }
                }

                Rectangle {
                    id: avatarCircle
                    anchors.fill: parent; radius: width / 2
                    color: root.colPrimary

                    // Avatar images (hidden, rendered via layer mask)
                    Image {
                        id: avatarImg0
                        anchors.fill: parent; fillMode: Image.PreserveAspectCrop
                        asynchronous: true; cache: true; smooth: true; mipmap: true
                        sourceSize.width: 200; sourceSize.height: 200
                        source: root.makeFileUrl(root._avatarPath0)
                        visible: false
                    }
                    Image {
                        id: avatarImg1
                        anchors.fill: parent; fillMode: Image.PreserveAspectCrop
                        asynchronous: true; cache: true; smooth: true; mipmap: true
                        sourceSize.width: 200; sourceSize.height: 200
                        source: avatarImg0.status !== Image.Ready ? root.makeFileUrl(root._avatarPath1) : ""
                        visible: false
                    }
                    Image {
                        id: avatarImg2
                        anchors.fill: parent; fillMode: Image.PreserveAspectCrop
                        asynchronous: true; cache: true; smooth: true; mipmap: true
                        sourceSize.width: 200; sourceSize.height: 200
                        source: avatarImg0.status !== Image.Ready && avatarImg1.status !== Image.Ready ? root.makeFileUrl(root._avatarPath2) : ""
                        visible: false
                    }
                    Image {
                        id: avatarImg3
                        anchors.fill: parent; fillMode: Image.PreserveAspectCrop
                        asynchronous: true; cache: true; smooth: true; mipmap: true
                        sourceSize.width: 200; sourceSize.height: 200
                        source: avatarImg0.status !== Image.Ready && avatarImg1.status !== Image.Ready && avatarImg2.status !== Image.Ready
                            ? root.makeFileUrl(root._avatarPath3) : ""
                        visible: false
                    }

                    // Circular mask for avatar - Qt5 compatible
                    Item {
                        id: avatarMasked
                        anchors.fill: parent
                        visible: !root.software && (avatarImg0.status === Image.Ready || avatarImg1.status === Image.Ready || avatarImg2.status === Image.Ready || avatarImg3.status === Image.Ready)
                        layer.enabled: !root.software
                        layer.effect: OpacityMask {
                            maskSource: Rectangle { width: avatarCircle.width; height: avatarCircle.height; radius: width / 2 }
                        }
                        Image {
                            anchors.fill: parent; fillMode: Image.PreserveAspectCrop
                            source: avatarImg0.status === Image.Ready ? avatarImg0.source
                                  : avatarImg1.status === Image.Ready ? avatarImg1.source
                                  : avatarImg2.status === Image.Ready ? avatarImg2.source
                                  : avatarImg3.source
                            asynchronous: true; cache: true; smooth: true; mipmap: true
                            sourceSize.width: 200; sourceSize.height: 200
                        }
                    }

                    // Fallback: initial letter
                    Text {
                        anchors.centerIn: parent
                        text: (root.currentUserName || root.currentUserLogin || "?").charAt(0).toUpperCase()
                        font.pixelSize: 40; font.weight: Font.Medium; color: root.colOnPrimary
                        visible: !avatarMasked.visible
                    }
                }
            }

            // Username with stagger Y + user switcher (clickable when multi-user)
            Item {
                id: namePart
                Layout.alignment: Qt.AlignHCenter; Layout.topMargin: 8
                visible: root.multiUser || root.design.name !== 0
                width: userNameRow.implicitWidth + 16; height: userNameRow.implicitHeight + 8
                opacity: Math.min(1, Math.max(0, loginContent.animProgress * 3 - 0.3))
                transform: [Translate { y: (1 - Math.min(1, Math.max(0, loginContent.animProgress * 3 - 0.3))) * 15 }, StudioOffset { part: namePart; canvas: root; design: root.design; key: "name" }]

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: root.multiUser
                    cursorShape: root.multiUser ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (root.multiUser) {
                        root.currentUserIndex = (root.currentUserIndex + 1) % userModel.count
                        passwordBox.text = ""
                    }

                    Rectangle {
                        anchors.fill: parent; radius: 8
                        color: parent.pressed ? Qt.rgba(1,1,1,0.15) : parent.containsMouse ? Qt.rgba(1,1,1,0.08) : "transparent"
                        visible: root.multiUser
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    Row {
                        id: userNameRow
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            width: Math.min(implicitWidth, root.width * 0.65)
                            elide: Text.ElideRight
                            text: root.currentUserName || root.currentUserLogin
                            font.pixelSize: 22; font.weight: Font.Medium; color: root.colOnSurface
                            anchors.verticalCenter: parent.verticalCenter
                            layer.enabled: !root.software
                            layer.effect: DropShadow { horizontalOffset: 0; verticalOffset: 1; radius: 6; samples: 13; color: root.wash(0.4) }
                        }
                        MSymbol {
                            text: "swap_horiz"; iconSize: 18; iconColor: root.colOnSurfaceVariant
                            symFont: root.symFont()
                            visible: root.multiUser
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            // Keep the password field centred through entry and failure.
            Rectangle {
                id: passwordPill
                Layout.alignment: Qt.AlignHCenter; Layout.topMargin: 12
                Layout.preferredWidth: Math.min(root.width - 48, Math.max(320, Math.min(416, root.height * 0.36)))
                Layout.preferredHeight: 54
                radius: height / 2
                color: Qt.rgba(root.colSurface.r, root.colSurface.g, root.colSurface.b, 0.85)
                border.color: root.loginFailed ? root.colError
                    : (passwordBox.activeFocus ? root.colPrimary
                    : Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.3))
                border.width: passwordBox.activeFocus ? 2 : 1
                opacity: Math.min(1, Math.max(0, loginContent.animProgress * 3 - 0.5))
                property real staggerY: (1 - Math.min(1, Math.max(0, loginContent.animProgress * 3 - 0.5))) * 20
                property real shakeOffset: 0
                transform: [Translate { x: passwordPill.shakeOffset; y: passwordPill.staggerY }, StudioOffset { part: passwordPill; canvas: root; design: root.design; key: "password" }]
                layer.enabled: !root.software
                layer.effect: DropShadow { horizontalOffset: 0; verticalOffset: 4; radius: 12; samples: 25; color: Qt.rgba(0,0,0,0.3) }

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: passwordPill; property: "shakeOffset"; to: -20; duration: 50 }
                    NumberAnimation { target: passwordPill; property: "shakeOffset"; to:  20; duration: 50 }
                    NumberAnimation { target: passwordPill; property: "shakeOffset"; to: -10; duration: 40 }
                    NumberAnimation { target: passwordPill; property: "shakeOffset"; to:  10; duration: 40 }
                    NumberAnimation { target: passwordPill; property: "shakeOffset"; to:   0; duration: 30 }
                }

                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 8; spacing: 8

                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            text: root.notice || (root.loginFailed ? greeterStrings.loginFailed : greeterStrings.password)
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            font.pixelSize: root.notice ? 14 : 16
                            color: root.loginFailed ? root.colError : root.colOnSurfaceVariant
                            visible: passwordBox.text.length === 0 || root.notice.length > 0
                        }

                        PixelDots {
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                            dotCount: passwordBox.text.length
                            dotColor: root.colOnSurface; animColor: root.colPrimary
                            visible: root.materialShapeChars && passwordBox.text.length > 0 && !root.notice
                        }

                        TextInput {
                            id: passwordBox
                            anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                            echoMode: TextInput.Password
                            color: root.materialShapeChars || root.notice ? "transparent" : root.colOnSurface
                            selectionColor: root.colPrimary
                            selectedTextColor: root.colOnPrimary
                            cursorVisible: false
                            cursorDelegate: Item {}
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoAutoUppercase
                            enabled: !root.loginInProgress; focus: config.rehearsal !== true
                            font.pixelSize: 16
                            onTextChanged: root.loginFailed = false
                            onActiveFocusChanged: if (activeFocus && Qt.inputMethod.visible) Qt.inputMethod.hide()
                            Keys.onReturnPressed: root.attemptLogin()
                            Keys.onEnterPressed:  root.attemptLogin()
                            Keys.onEscapePressed: {
                                if (passwordBox.text.length > 0) passwordBox.text = ""
                                else root.currentView = "clock"
                            }
                        }
                    }

                    Rectangle {
                        id: submitButton
                        Layout.preferredWidth: 36; Layout.preferredHeight: 36
                        Layout.alignment: Qt.AlignVCenter
                        radius: width / 2
                        color: submitMouse.pressed ? Qt.darker(root.colPrimary, 1.2)
                             : submitMouse.containsMouse ? Qt.lighter(root.colPrimary, 1.1)
                             : root.colPrimary
                        Behavior on color { ColorAnimation { duration: 120 } }

                        MSymbol {
                            anchors.centerIn: parent
                            text: root.loginInProgress ? "progress_activity" : "arrow_forward"
                            iconSize: 20; iconColor: root.colOnPrimary; symFont: root.symFont()
                            RotationAnimation on rotation {
                                running: root.loginInProgress; loops: Animation.Infinite
                                from: 0; to: 360; duration: 1000
                            }
                        }
                        MouseArea {
                            id: submitMouse; anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor; enabled: !root.loginInProgress
                            onClicked: root.attemptLogin()
                        }
                    }
                }
            }
        }

    }

    // ── BOTTOM-RIGHT: power buttons (ALWAYS visible, outside loginView) ──────
    Row {
        id: powerPart
        transform: StudioOffset { part: powerPart; canvas: root; design: root.design; key: "controls" }
        anchors.bottom: parent.bottom; anchors.right: parent.right
        anchors.bottomMargin: 24; anchors.rightMargin: 24
        spacing: 8; z: 10

        LockIconButton { icon: "keyboard"; tooltip: "Virtual keyboard"; toggled: root.keyboardOpen
            onClicked: root.keyboardOpen = !root.keyboardOpen }
        LockIconButton { icon: "dark_mode";          tooltip: "Sleep";      enabled: sddm.canSuspend;  onClicked: sddm.suspend() }
        LockIconButton { icon: "power_settings_new"; tooltip: "Shut down";  enabled: sddm.canPowerOff; onClicked: sddm.powerOff() }
        LockIconButton { icon: "restart_alt";        tooltip: "Restart";    enabled: sddm.canReboot;   onClicked: sddm.reboot() }
    }

    // ── BOTTOM-LEFT: session selector with popup ──────────────────────────────

    // Dismiss overlay — closes popup when clicking outside
    MouseArea {
        anchors.fill: parent
        z: 14
        visible: root.sessionPopupOpen
        enabled: root.sessionPopupOpen
        onClicked: root.sessionPopupOpen = false
    }

    // Trigger button
    MouseArea {
        id: sessionTrigger
        anchors.bottom: parent.bottom; anchors.left: parent.left
        anchors.bottomMargin: 24; anchors.leftMargin: 24
        visible: sessionModel.count > 0; z: 15
        width: sessionRow.implicitWidth + 16; height: sessionRow.implicitHeight + 16
        hoverEnabled: true
        cursorShape: sessionModel.count > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (sessionModel.count > 1)
                root.sessionPopupOpen = !root.sessionPopupOpen
        }

        Rectangle {
            anchors.fill: parent; radius: 8
            color: root.sessionPopupOpen ? Qt.rgba(1,1,1,0.15)
                 : parent.pressed ? Qt.rgba(1,1,1,0.15)
                 : parent.containsMouse ? Qt.rgba(1,1,1,0.08) : "transparent"
            Behavior on color { ColorAnimation { duration: 150 } }
        }

        Row {
            id: sessionRow
            anchors.centerIn: parent
            spacing: 6
            MSymbol { text: "desktop_windows"; iconSize: 18; iconColor: root.colOnSurface; symFont: root.symFont() }
            Text {
                text: root.currentSessionName
                font.pixelSize: 14; color: root.colOnSurface
                anchors.verticalCenter: parent.verticalCenter
            }
            MSymbol {
                text: root.sessionPopupOpen ? "expand_less" : "expand_more"
                iconSize: 16; iconColor: root.colOnSurfaceVariant
                symFont: root.symFont()
                visible: sessionModel.count > 1
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // Session popup list — fixed width to avoid Column↔Rectangle polish() cycle
    Rectangle {
        id: sessionPopup
        anchors.bottom: sessionTrigger.top; anchors.bottomMargin: 8
        anchors.left: sessionTrigger.left
        z: 16
        width: 220
        height: sessionPopupCol.height + 16
        radius: 12
        color: Qt.rgba(root.colSurfaceContainer.r, root.colSurfaceContainer.g, root.colSurfaceContainer.b, 0.95)
        border.color: Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.12)
        border.width: 1
        visible: root.sessionPopupOpen
        opacity: root.sessionPopupOpen ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        layer.enabled: !root.software
        layer.effect: DropShadow {
            horizontalOffset: 0; verticalOffset: -4; radius: 16; samples: 33
            color: Qt.rgba(0, 0, 0, 0.4)
        }

        Column {
            id: sessionPopupCol
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 16
            spacing: 2

            Repeater {
                model: sessionModel.count
                delegate: MouseArea {
                    id: sessDel
                    width: sessionPopupCol.width; height: 38
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    property bool isCurrent: index === root.currentSessionIndex
                    property string sessName: {
                        var v = sessionModel.data(sessionModel.index(index, 0), root._sessNameRole)
                        return (v !== undefined && v !== null && String(v).length > 0) ? String(v) : ("Session " + index)
                    }

                    Rectangle {
                        anchors.fill: parent; radius: 8
                        color: sessDel.isCurrent ? Qt.rgba(root.colPrimary.r, root.colPrimary.g, root.colPrimary.b, 0.2)
                             : sessDel.pressed ? Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.15)
                             : sessDel.containsMouse ? Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.08)
                             : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        spacing: 8

                        MSymbol {
                            text: "check"; iconSize: 18
                            iconColor: root.colPrimary; symFont: root.symFont()
                            visible: sessDel.isCurrent
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Item {
                            width: 18; height: 18
                            visible: !sessDel.isCurrent
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: sessDel.sessName
                            font.pixelSize: 14
                            font.weight: sessDel.isCurrent ? Font.Medium : Font.Normal
                            color: sessDel.isCurrent ? root.colPrimary : root.colOnSurface
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    onClicked: {
                        root.currentSessionIndex = index
                        root.sessionPopupOpen = false
                    }
                }
            }
        }
    }

    // ── VIRTUAL KEYBOARD ───────────────────────────────────────────────────
    VirtualKeyboard {
        id: virtualKeyboard
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
        anchors.bottomMargin: 8; anchors.leftMargin: 24; anchors.rightMargin: 24
        z: 20
        visible: root.keyboardOpen
        bgColor: root.colSurfaceContainer
        btnColor: Qt.lighter(root.colSurfaceContainer, 1.3)
        funcBgColor: root.colSurface
        accentColor: root.colPrimary
        accentTextColor: root.colOnPrimary
        textColor: root.colOnSurface
        onKeyClicked: function(key) { passwordBox.text += key; passwordBox.forceActiveFocus() }
        onBackspaceClicked: { if (passwordBox.text.length > 0) passwordBox.text = passwordBox.text.slice(0, -1); passwordBox.forceActiveFocus() }
        onEnterClicked: root.attemptLogin()
        onCloseRequested: root.keyboardOpen = false
    }

    // ── INPUT HANDLING — matches LockSurface logic exactly ─────────────────
    onClicked: function(mouse) {
        if (!root.showLoginView) root.switchToLogin(null)
        else passwordBox.forceActiveFocus()
    }
    onPositionChanged: { if (root.showLoginView) passwordBox.forceActiveFocus() }

    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
            if (root.sessionPopupOpen) { root.sessionPopupOpen = false; return }
            if (root.keyboardOpen) { root.keyboardOpen = false; return }
            if (passwordBox.text.length > 0) passwordBox.text = ""
            else if (root.showLoginView) root.currentView = "clock"
            return
        }
        if (!root.showLoginView) {
            root.switchToLogin(event.text)
            event.accepted = true
            return
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.attemptLogin()
            event.accepted = true
            return
        }
        if (!passwordBox.activeFocus) passwordBox.forceActiveFocus()
    }

    // Suppress Qt's built-in VirtualKeyboard if qtvirtualkeyboard plugin is loaded.
    // We have our own VirtualKeyboard.qml — Qt's must never appear.
    Connections {
        target: config.rehearsal === true ? null : Qt.inputMethod
        function onVisibleChanged() { if (Qt.inputMethod.visible) Qt.inputMethod.hide() }
    }

    Component.onCompleted: {
        if (config.rehearsal === true) return
        root.currentView = "clock"
        Qt.callLater(function() { root.forceActiveFocus() })
    }

    // ── LockIconButton — matches LockSurface component exactly ─────────────
    component LockIconButton: Rectangle {
        id: lockBtn
        required property string icon
        property string tooltip: ""
        property bool toggled: false
        signal clicked()

        width: 44; height: 44; radius: 12
        color: {
            if (!enabled) return Qt.rgba(root.colSurface.r, root.colSurface.g, root.colSurface.b, 0.2)
            if (toggled)  return root.colPrimary
            if (lockBtnMouse.pressed)       return Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.3)
            if (lockBtnMouse.containsMouse) return Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.15)
            return Qt.rgba(root.colSurface.r, root.colSurface.g, root.colSurface.b, 0.3)
        }
        opacity: enabled ? 1 : 0.4
        Behavior on color { ColorAnimation { duration: 150 } }
        layer.enabled: !root.software
        layer.effect: DropShadow { horizontalOffset: 0; verticalOffset: 2; radius: 8; samples: 17; color: Qt.rgba(0,0,0,0.3) }

        MSymbol {
            anchors.centerIn: parent; text: lockBtn.icon; iconSize: 22
            iconColor: lockBtn.toggled ? root.colOnPrimary : root.colOnSurface
            symFont: root.symFont()
        }
        MouseArea {
            id: lockBtnMouse; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor; onClicked: lockBtn.clicked()
        }
        Rectangle {
            visible: lockBtnMouse.containsMouse && lockBtn.tooltip.length > 0
            anchors.bottom: parent.top; anchors.bottomMargin: 6
            anchors.horizontalCenter: parent.horizontalCenter
            color: Qt.rgba(root.colSurface.r, root.colSurface.g, root.colSurface.b, 0.95)
            border.color: Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.2)
            border.width: 1; radius: 6
            width: tipLabel.implicitWidth + 16; height: tipLabel.implicitHeight + 10
            z: 99
            Text { id: tipLabel; anchors.centerIn: parent; text: lockBtn.tooltip
                font.pixelSize: 12; color: root.colOnSurface }
        }
    }
}
