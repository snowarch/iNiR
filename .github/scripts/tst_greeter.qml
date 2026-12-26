import QtQuick
import QtTest

// Exercise the real theme with an inert SDDM adapter. No system login or PAM.
Item {
    id: screen
    width: 1280
    height: 720
    Loader {
        id: view
        anchors.fill: parent
        property var config: ({rehearsal:true, miniature:true, accountView:true, draft:{}, symbolFont:"Sans", background:""})
        property var userModel: ({count:0, lastIndex:0, lastUser:"Guest"})
        property var sessionModel: ({count:0, lastIndex:0})
        property var keyboard: ({layouts:[], currentLayout:0, capsLock:false})
        property var greeterStrings: ({password:"Password", loginFailed:"login-failed", capslockWarning:"Caps"})
        property QtObject sddm: QtObject {
            property bool canSuspend: true
            property bool canReboot: true
            property bool canPowerOff: true
            property string hostName: "test"
            signal loginFailed()
            signal loginSucceeded()
            signal informationMessage(string message)
            function login(user, pass, session) { informationMessage("Touch the fingerprint reader") }
        }
    }
    TestCase {
        name: "Greeter"
        when: windowShown
        function shows(item, message) {
            if (!item.visible || item.opacity === 0) return false
            if (item.text === message && item.width > 0 && item.height > 0) return true
            for (const child of item.children) {
                if (shows(child, message)) return true
            }
            return false
        }
        function test_login_data() {
            return ["ClassicLogin","LoginCover","LoginFrame","LoginLens","WaffleLogin","NihilLogin","AnsiLogin"].map(name => ({tag:name}))
        }
        function test_login(data) {
            // SDDM can create Classic before assigning the screen size (#408).
            if (data.tag === "ClassicLogin") {
                screen.width = 0
                screen.height = 0
            }
            view.source = Qt.resolvedUrl("../../dots/sddm/pixel/" + data.tag + ".qml")
            tryCompare(view, "status", Loader.Ready)
            const page = view.item
            if (data.tag === "ClassicLogin") {
                const field = page.editableParts.password
                waitForRendering(page, 500)
                screen.width = 1280
                screen.height = 720
                tryCompare(field, "width", 320, 1000)
                compare(field.height, 54)
                tryVerify(() => shows(field, "Password"))
                waitForRendering(page)
                const p = field.mapToItem(page, field.width - 20, 27)
                const pixels = grabImage(page)
                verify(Qt.colorEqual(pixels.pixel(p.x, p.y), page.colPrimary), "Submit button was not painted")
            }
            if (page.core) page.core.signIn()
            else page.attemptLogin()
            const prompt = "Touch the fingerprint reader"
            tryVerify(() => shows(page, prompt), 1500)
            view.sddm.loginFailed()
            verify(!shows(page, prompt))
        }
        function cleanup() { view.source = "" }
    }
}
