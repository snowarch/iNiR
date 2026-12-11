pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common.functions
import qs.services
import QtCore
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // XDG Dirs, with "file://"
    readonly property string home: StandardPaths.standardLocations(StandardPaths.HomeLocation)[0]
    readonly property string config: StandardPaths.standardLocations(StandardPaths.ConfigLocation)[0]
    readonly property string state: StandardPaths.standardLocations(StandardPaths.StateLocation)[0]
    readonly property string cache: StandardPaths.standardLocations(StandardPaths.CacheLocation)[0]
    readonly property string genericCache: StandardPaths.standardLocations(StandardPaths.GenericCacheLocation)[0]
    readonly property string documents: StandardPaths.standardLocations(StandardPaths.DocumentsLocation)[0]
    readonly property string downloads: StandardPaths.standardLocations(StandardPaths.DownloadLocation)[0]
    readonly property string pictures: StandardPaths.standardLocations(StandardPaths.PicturesLocation)[0]
    readonly property string music: StandardPaths.standardLocations(StandardPaths.MusicLocation)[0]
    readonly property string videos: StandardPaths.standardLocations(StandardPaths.MoviesLocation)[0]
    readonly property string genericData: StandardPaths.standardLocations(StandardPaths.GenericDataLocation)[0]
    readonly property string homePath: FileUtils.trimFileProtocol(home)
    readonly property string configPath: FileUtils.trimFileProtocol(config)
    readonly property string statePath: FileUtils.trimFileProtocol(state)
    readonly property string cachePath: FileUtils.trimFileProtocol(cache)
    readonly property string genericCachePath: FileUtils.trimFileProtocol(genericCache)
    readonly property string documentsPath: FileUtils.trimFileProtocol(documents)
    readonly property string downloadsPath: FileUtils.trimFileProtocol(downloads)
    readonly property string picturesPath: FileUtils.trimFileProtocol(pictures)
    readonly property string musicPath: FileUtils.trimFileProtocol(music)
    readonly property string videosPath: FileUtils.trimFileProtocol(videos)

    // Other dirs used by the shell, without "file://"
    property string assetsPath: Quickshell.shellPath("assets")
    property string scriptPath: Quickshell.shellPath("scripts")
    // The inir binary (inir-cli), required (docs/adr/0007). The launcher that starts the shell names it (INIR_CLI); a
    // shell started any other way reaches it through this tree's launcher, which hands over to it.
    readonly property string inir: Quickshell.env("INIR_CLI") || Quickshell.shellPath("scripts/inir")
    property string scriptsPath: FileUtils.trimFileProtocol(scriptPath)
    property string stateUserPath: `${Directories.statePath}/user`
    property string wallpapersPath: Config.options?.wallpapers?.directory || `${Directories.picturesPath}/Wallpapers`
    property string screenshotsPath: Config.options?.regionSelector?.savePath || `${Directories.picturesPath}/Screenshots`
    // Your own sound packs, one folder each (Audio.qml)
    readonly property string soundPacksPath: `${FileUtils.trimFileProtocol(genericData)}/inir/sounds`
    property string persistentStatesPath: `${Directories.statePath}/states.json`
    // A plugin that is not a family keeps its own options here, never in config.json: removing it leaves the person's
    // settings as they were, and installing it again finds its options where it left them.
    function pluginFile(id: string): string {
        return `${Directories.configPath}/inir/plugins/${id}.json`
    }
    property string eventsPath: `${Directories.stateUserPath}/events.json`
    property string screenTimePath: `${Directories.stateUserPath}/screentime`
    property string generatedMaterialScssPath: `${Directories.stateUserPath}/generated/material_colors.scss`
    property string favicons: `${Directories.cachePath}/media/favicons`
    // User avatar paths
    property string userAvatarPathAccountsService: FileUtils.trimFileProtocol(`/var/lib/AccountsService/icons/${SystemInfo.username}`)
    property string userAvatarPathRicersAndWeirdSystems: `${Directories.homePath}/.face`
    property string userAvatarPathRicersAndWeirdSystems2: `${Directories.homePath}/.face.icon`
    property int userAvatarRevision: 0

    FileView {
        id: avatarAccountsProbe
        path: root.userAvatarPathAccountsService
        watchChanges: true
        printErrors: false
        onFileChanged: root.userAvatarRevision++
    }

    FileView {
        id: avatarFaceProbe
        path: root.userAvatarPathRicersAndWeirdSystems
        watchChanges: true
        printErrors: false
        onFileChanged: root.userAvatarRevision++
    }

    FileView {
        id: avatarFaceIconProbe
        path: root.userAvatarPathRicersAndWeirdSystems2
        watchChanges: true
        printErrors: false
        onFileChanged: root.userAvatarRevision++
    }

    readonly property var userAvatarPaths: [
        avatarAccountsProbe.loaded ? userAvatarPathAccountsService : "",
        avatarFaceProbe.loaded ? userAvatarPathRicersAndWeirdSystems : "",
        avatarFaceIconProbe.loaded ? userAvatarPathRicersAndWeirdSystems2 : ""
    ].filter(path => String(path ?? "").trim().length > 0)
    readonly property string userAvatarSourcePrimary: avatarSourceAt(0)

    onUserAvatarRevisionChanged: {
        avatarAccountsProbe.reload()
        avatarFaceProbe.reload()
        avatarFaceIconProbe.reload()
    }
    property string coverArt: `${Directories.cachePath}/media/coverart`
    property string tempImages: "/tmp/quickshell/media/images"
    property string booruPreviews: `${Directories.cachePath}/media/boorus`
    property string booruDownloads: Config.options?.booru?.downloadPath?.sfw || Directories.wallpapersPath
    property string booruDownloadsNsfw: Config.options?.booru?.downloadPath?.nsfw || `${Directories.wallpapersPath}/🌶️`
    property string latexOutput: `${Directories.cachePath}/media/latex`
    property string shellConfig: `${Directories.configPath}/illogical-impulse`
    property string shellConfigName: "config.json"
    property string shellConfigPath: `${Directories.shellConfig}/${Directories.shellConfigName}`
    property string updateLogPath: `${Directories.stateUserPath}/update.log`
    property string updateStatusPath: `${Directories.stateUserPath}/update-status`
    property string todoPath: `${Directories.stateUserPath}/todo.json`
    property string todoTxtPath: `${Directories.stateUserPath}/todo.txt`
    property string notepadPath: `${Directories.stateUserPath}/notepad.txt`
    property string notesPath: `${Directories.stateUserPath}/notes.txt`
    property string conflictCachePath: `${Directories.cachePath}/conflict-killer`
    property string notificationsPath: `${Directories.stateUserPath}/notifications.json`
    property string calendarSyncCachePath: `${Directories.stateUserPath}/calendar-sync-cache.json`
    property string weatherCachePath: `${Directories.stateUserPath}/weather-cache.json`
    property string generatedMaterialThemePath: `${Directories.stateUserPath}/generated/colors.json`
    property string generatedPalettePath: `${Directories.stateUserPath}/generated/palette.json`
    property string generatedAppPalettePath: `${Directories.stateUserPath}/generated/app-palette.json`
    property string generatedAppLookPath: `${Directories.stateUserPath}/generated/app-look.json`
    property string generatedTerminalPalettePath: `${Directories.stateUserPath}/generated/terminal.json`
    property string generatedThemeMetaPath: `${Directories.stateUserPath}/generated/theme-meta.json`
    property string generatedChromiumThemePath: `${Directories.stateUserPath}/generated/chromium.theme`
    property string generatedWallpaperCategoryPath: `${Directories.stateUserPath}/generated/wallpaper/category.txt`
    property string cliphistDecode: FileUtils.trimFileProtocol(`/tmp/quickshell/media/cliphist`)
    property string screenshotTemp: "/tmp/quickshell/media/screenshot"
    readonly property string shellRootPath: FileUtils.trimFileProtocol(Quickshell.shellPath(""))
    readonly property string colorsPath: `${shellRootPath}/defaults/colors`
    readonly property string accelPath: Quickshell.env("INIR_ACCEL") || `${FileUtils.trimFileProtocol(genericData)}/inir/accel/current/inir-accel`
    readonly property var wallpaperSwitchCommand: [accelPath, "switchwall-native", shellRootPath]
    // Compatibility for already-installed Hub components; built-in callers use the native command.
    readonly property string wallpaperSwitchScriptPath: `${scriptsPath}/lib/switchwall`
    property string defaultAiPrompts: Quickshell.shellPath("defaults/ai/prompts")
    property string userAiPrompts: FileUtils.trimFileProtocol(`${Directories.shellConfig}/ai/prompts`)
    property string userActions: FileUtils.trimFileProtocol(`${Directories.shellConfig}/actions`)
    property string aiChats: `${Directories.stateUserPath}/ai/chats`
    property string aiTranslationScriptPath: `${Directories.scriptsPath}/ai/gemini-translate.sh`
    property string recordScriptPath: `${Directories.scriptsPath}/videos/record.sh`
    readonly property var recordCommand: [Directories.inir, "__record-gsr"]
    readonly property var recorderPidsCommand: [Directories.inir, "__recorder-gsr-pids"]
    property string recorderPidsScriptPath: `${Directories.scriptsPath}/videos/recorder-pids.sh`

    function shortHomePath(path: string): string {
        const cleaned = FileUtils.trimFileProtocol(path)
        if (cleaned === root.homePath)
            return "~"
        if (cleaned.startsWith(root.homePath + "/"))
            return "~" + cleaned.slice(root.homePath.length)
        return cleaned
    }

    function avatarSourceAt(index: int): string {
        if (index < 0 || index >= userAvatarPaths.length)
            return ""

        const path = String(userAvatarPaths[index] ?? "").trim()
        return path.length > 0 ? `file://${path}?inir-avatar=${root.userAvatarRevision}` : ""
    }

    function nextAvatarSource(currentSource: string): string {
        const normalized = String(currentSource ?? "")
            .replace(/^file:\/\//, "")
            .replace(/\?inir-avatar=\d+$/, "")

        for (let i = 0; i < userAvatarPaths.length; ++i) {
            if (String(userAvatarPaths[i] ?? "") === normalized)
                return avatarSourceAt(i + 1)
        }

        return userAvatarSourcePrimary
    }
    // Cleanup on init
    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", `${shellConfig}`])
        Quickshell.execDetached(["mkdir", "-p", `${stateUserPath}`])
        Quickshell.execDetached(["mkdir", "-p", `${favicons}`])
        Quickshell.execDetached(["mkdir", "-p", `${coverArt}`])
        // Emptied and made again in one process: as two detached ones the mkdir could run before the rm, which left the
        // folder gone and every clipboard image after it blank.
        for (const dir of [booruPreviews, latexOutput, cliphistDecode])
            Quickshell.execDetached(["bash", "-c", 'rm -rf -- "$1" && mkdir -p -- "$1"', "fresh", dir])
        Quickshell.execDetached(["mkdir", "-p", `${aiChats}`])
        Quickshell.execDetached(["mkdir", "-p", `${screenTimePath}`])
        Quickshell.execDetached(["mkdir", "-p", `${userActions}`])
        Quickshell.execDetached(["rm", "-rf", `${tempImages}`])
    }
}
