.pragma library

function niriOffCommand(quotedInir) {
    return "'" + quotedInir + "' brightness sleepBegin"
}

function niriResumeCommand(quotedInir) {
    return "'" + quotedInir + "' brightness restoreAfterWake"
}

function commandUsesDrmPowerOff(command) {
    return /power-off-monitors|power-on-monitors|PowerOffMonitors|PowerOnMonitors/.test(command)
}

function jayInterval(inhibit, seconds) {
    const timeout = Number(seconds)
    return inhibit || !Number.isFinite(timeout) || timeout <= 0
        ? "disabled" : `${Math.floor(timeout)}s`
}
