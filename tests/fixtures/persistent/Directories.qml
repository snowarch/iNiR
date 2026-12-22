pragma Singleton
import QtQuick
import Quickshell

QtObject {
    property string statePath: Quickshell.env("PP_DIR") || "/tmp"
    property string persistentStatesPath: statePath + "/states.json"
}
