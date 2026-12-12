#!/bin/sh
# Hands a compositor session to iNiR's runit user service where no systemd user manager runs the shell (Void). Niri's
# 50-startup.kdl (setup writes the mode it chose), Umbriel's and Hyprland's startup name this path; the binary does it.
scripts="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
export INIR_RUNTIME_DIR="${INIR_RUNTIME_DIR:-${scripts%/scripts}}"
exec "$scripts/inir" __session-handoff "$@"
