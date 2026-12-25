pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root

    property bool packageManagerRunning: false
    property bool downloadRunning: false

    function refresh(): void {
        packageManagerRunning = false;
        downloadRunning = false;

        detectPackageManagerProc.running = false;
        detectPackageManagerProc.running = true;

        detectDownloadProc.running = false;
        detectDownloadProc.running = true;
    }

    Process {
        id: detectPackageManagerProc
        command: ["pidof", "pacman", "yay", "paru", "dnf", "zypper", "apt", "apx", "xbps-install", "xbps-remove", "moss", "flatpak", "snap", "apk", "yum", "epsi", "pikman"]
        onExited: (exitCode, exitStatus) => {
            root.packageManagerRunning = (exitCode === 0);
        }
    }

    Process {
        id: detectDownloadProc
        // The shell's own requests are over in a moment: only one that has been running for a while is a download.
        command: ["pgrep", "-x", "-O", "5", "curl|wget|aria2c|yt-dlp"]
        onExited: (exitCode, exitStatus) => {
            root.downloadRunning = (exitCode === 0);
        }
    }
}
