pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property alias states: persistentStatesJsonAdapter
    property string fileDir: Directories.statePath
    property string fileName: "states.json"
    property string filePath: Directories.persistentStatesPath

    property bool ready: false
    property string previousHyprlandInstanceSignature: ""
    property bool isNewHyprlandInstance: previousHyprlandInstanceSignature !== states.hyprlandInstanceSignature

    onReadyChanged: {
        root.previousHyprlandInstanceSignature = root.states.hyprlandInstanceSignature
        root.states.hyprlandInstanceSignature = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""
    }

    // writeAdapter() is async; suppress reloads triggered by our own write
    // so reload() doesn't drop the in-flight write operation. FileView also echoes
    // the written snapshot back into the adapter when a save lands, so changes made
    // while a save is in flight must be captured and written again afterwards.
    property bool _writeInFlight: false
    property bool _pendingReload: false
    property string _pendingWriteJson: ""

    function _snapshotJson(): string {
        return JSON.stringify(root.states, (key, value) => key === "objectName" ? undefined : value) ?? "{}"
    }
    function _finishWrite(): void {
        root._writeInFlight = false;
        if (root._pendingReload) {
            root._pendingReload = false;
            fileReloadTimer.restart();
        }
    }
    function _beginWrite(pending: bool): void {
        root._writeInFlight = true;
        fileReloadTimer.stop();
        if (pending) {
            const json = root._pendingWriteJson;
            root._pendingWriteJson = "";
            if (persistentStatesFileView.text() === json) {
                root._finishWrite();
                return;
            }
            persistentStatesFileView.setText(json);
            return;
        }
        persistentStatesFileView.writeAdapter();
    }
    function _completeWrite(): void {
        if (root._pendingWriteJson.length > 0) {
            root._beginWrite(true);
            return;
        }
        root._finishWrite();
    }

    Timer {
        id: fileReloadTimer
        interval: 100
        repeat: false
        onTriggered: {
            if (root._writeInFlight) {
                root._pendingReload = true;
                return;
            }
            persistentStatesFileView.reload()
        }
    }

    Timer {
        id: fileWriteTimer
        interval: 100
        repeat: false
        onTriggered: {
            if (root._writeInFlight) return;
            root._beginWrite(false);
        }
    }

    FileView {
        id: persistentStatesFileView
        path: root.filePath
        printErrors: false

        watchChanges: true
        onFileChanged: fileReloadTimer.restart()
        onAdapterUpdated: {
            if (root._writeInFlight) root._pendingWriteJson = root._snapshotJson();
            else fileWriteTimer.restart();
        }
        onSaved: root._completeWrite()
        onSaveFailed: error => {
            console.warn("[Persistent] Save failed:", error);
            root._completeWrite();
        }
        onLoaded: root.ready = true
        onLoadFailed: error => {
            console.log("Failed to load persistent states file:", error);
            if (error == FileViewError.FileNotFound) {
                console.log("[Persistent] File not found, creating new file.")
                // Ensure parent directory exists
                const parentDir = root.filePath.substring(0, root.filePath.lastIndexOf('/'))
                Quickshell.execDetached(["mkdir", "-p", parentDir])
                fileWriteTimer.restart();
            }
        }

        adapter: JsonAdapter {
            id: persistentStatesJsonAdapter

            property string hyprlandInstanceSignature: ""

            property JsonObject ai: JsonObject {
                property string model: "gemini-2.5-flash"
                property real temperature: 0.5
                property string promptName: ""
            }

            property JsonObject cheatsheet: JsonObject {
                property int tabIndex: 0
            }

            property JsonObject sidebar: JsonObject {
                property JsonObject bottomGroup: JsonObject {
                    property bool collapsed: false
                    property int tab: 0
                }
                property JsonObject compactGroup: JsonObject {
                    property int tab: 0
                }
            }

            property JsonObject booru: JsonObject {
                property bool allowNsfw: false
                property bool showTagsOnHover: true
                property string provider: "yandere"
            }

            property JsonObject idle: JsonObject {
                property bool inhibit: false
            }

            property JsonObject gameMode: JsonObject {
                property bool manualActive: false
            }

            property JsonObject orbit: JsonObject {
                property list<string> stashEntries: []
            }

            property JsonObject overlay: JsonObject {
                property list<string> open: ["recorder", "volumeMixer", "resources"]
                // x/y below 0: never placed, the tool takes the first free spot; 0 size: its natural size;
                // background below 0: the bench's own opacity once pinned.
                property JsonObject crosshair: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: true
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject floatingImage: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: true
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject fpsLimiter: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: false
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject recorder: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: false
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                    property string provider: ""
                }
                property JsonObject resources: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: true
                    property int tabIndex: 0
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject gamePerformance: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: true
                    property bool detailed: false
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject volumeMixer: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: false
                    property int tabIndex: 0
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject notes: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: true
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject discord: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: false
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject notifications: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: false
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject clock: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: true
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject timer: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: false
                    property int tabIndex: 0
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
                property JsonObject network: JsonObject {
                    property bool pinned: false
                    property bool clickthrough: true
                    property real x: -1
                    property real y: -1
                    property real width: 0
                    property real height: 0
                    property real background: -1
                }
            }

            property JsonObject timer: JsonObject {
                property bool pinnedToBar: false
                property int tab: 0
                property JsonObject pomodoro: JsonObject {
                    property bool running: false
                    property bool paused: false
                    property int start: 0
                    property int pausedAt: 0
                    property bool isBreak: false
                    property int cycle: 0
                }
                property JsonObject stopwatch: JsonObject {
                    property bool running: false
                    property bool paused: false
                    property int start: 0
                    property int pausedAt: 0
                    property list<var> laps: []
                }
                property JsonObject countdown: JsonObject {
                    property bool running: false
                    property bool paused: false
                    property int start: 0
                    property int pausedAt: 0
                    property int duration: 60
                    // Minutes on the iRiS Timers dials, adjusted in place.
                    property list<int> presets: [5, 15, 30]
                }
            }

            // Settings workspace state is not user configuration. Keeping it
            // here lets page delegates unload while navigation and active editor
            // context survive page switches and standalone-window recreation.
            property JsonObject settings: JsonObject {
                property int iiPage: 0
                property int wafflePage: 0
                property int themeTab: 0
                property string themeTag: ""
                property string gowallFormat: "png"
                property string gowallTheme: ""
                property string gowallEffect: "grayscale"
            }

            // Desktop-widget editor workspace state. This is transient UI
            // continuity, not user widget configuration: reopening the manager
            // should restore the tool where the user left it without adding
            // editor geometry to config.json.
            property JsonObject desktopWidgets: JsonObject {
                property real managerXRatio: 0.68
                property real managerYRatio: 0.48
                property int managerWidth: 600
                property int managerHeight: 700
                property string managerFilter: "all"
            }

            property JsonObject screenCast: JsonObject {
                property bool active: false
            }

            // The song that played last, so Now Playing at rest shows it instead of an empty platter.
            property JsonObject lastPlayed: JsonObject {
                property string title: ""
                property string artist: ""
                property string source: ""
                property string art: ""
                // The player's desktop entry, so a tap at rest can open it again.
                property string entry: ""
                property real at: 0
            }
        }
    }
}
