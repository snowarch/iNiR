import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: view
    objectName: "testFileView"
    property string path: ""
    property bool watchChanges: false
    property bool printErrors: false
    property var adapter: null
    property bool preload: true
    property bool blockWrites: false
    property bool atomicWrites: false
    property bool blockLoading: false
    property bool blockAllReads: false

    property string _text: "{}"
    property int writeAdapterCalls: 0
    property int setTextCalls: 0
    property int reloadCalls: 0
    property var writeSnapshots: []
    property var setTextHistory: []
    property var reloadHistory: []

    signal loaded()
    signal loadFailed(int error)
    signal fileChanged()
    signal saved()
    signal saveFailed(int error)
    signal adapterUpdated()
    signal writeAdapterStarted()

    function text() { return _text }
    function writeAdapter() {
        view.writeAdapterCalls += 1
        view.writeAdapterStarted()
    }
    function setText(json) {
        view.setTextCalls += 1
        view.setTextHistory.push(json)
        view._text = json
        view.saved()
    }
    function reload() {
        view.reloadCalls += 1
        view.reloadHistory.push(view._text)
        view.loaded()
    }
    function completeSave(json) {
        view.writeSnapshots.push(json)
        view._text = json
        view.saved()
    }
    function failSave(error) {
        view.saveFailed(error)
    }
}
