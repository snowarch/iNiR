// iNiR SDDM: picks the look theme.conf names. inir-accel sddm-sync writes it from lock.loginScreen (Classic, or the
// look a family declares: iRiS, Waffle, NiHiL, ANSi) and lock.loginStyle (iRiS's Cover, Frame or Lens), so switching needs no
// root: this directory belongs to the user who installed it. A look this theme lacks shows Classic.
import QtQuick 2.15
import SddmComponents 2.0

import "StudioLayout.js" as Layout

Item {
    Loader {
        anchors.fill: parent
        focus: true
        property TextConstants greeterStrings: TextConstants {}
        source: Layout.file(String(config.appearance || "classic"), String(config.irisLoginStyle || "lens"))
        // A login screen that fails to load locks people out: fall back to the Classic one.
        onStatusChanged: if (status === Loader.Error && String(source).indexOf("ClassicLogin.qml") < 0) source = "ClassicLogin.qml"
    }
}
