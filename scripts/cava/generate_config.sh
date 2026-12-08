#!/usr/bin/env bash
# Compatibility path for older accel; CavaService uses native cava-config when available.
# Keep until a compatible released pin is guaranteed.
# Usage: generate_config.sh <output_file> [framerate] [sensitivity] [bars] [stereo] [desktop_entry] [blocked_apps_json]
#
# All parameters after output_file are optional and fall back to sane defaults.
# Supports both PipeWire and PulseAudio systems.

case "$1" in
    -h|--help)
        echo "Usage: generate_config.sh <output_file> [framerate] [sensitivity] [bars] [stereo] [desktop_entry] [blocked_apps_json]"
        exit 0
        ;;
esac

OUTPUT_FILE="${1:-/tmp/cava_config.txt}"
FRAMERATE="${2:-60}"
SENSITIVITY="${3:-100}"
BARS="${4:-50}"
STEREO="${5:-false}"
DESKTOP_ENTRY="${6:-}"
BLOCKED_APPS_JSON="${7:-[]}"
export LC_ALL=C

# Detect audio backend (pipewire or pulseaudio)
get_audio_method() {
    local info
    info=$(pactl info 2>/dev/null) || return 3
    if grep -qi "PipeWire" <<< "$info"; then
        echo "pipewire"
    else
        echo "pulse"
    fi
}

# Get the default sink's monitor source
get_default_monitor() {
    local default_sink
    default_sink=$(pactl get-default-sink 2>/dev/null)
    if [[ -n "$default_sink" ]]; then
        echo "${default_sink}.monitor"
        return
    fi
    return 3
}

METHOD=$(get_audio_method) || exit 3
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/accel.sh"
RESOLVED=""
if [[ -x "$INIR_ACCEL" ]]; then
  RESOLVED=$("$INIR_ACCEL" resolve-audio-source --desktop-entry "$DESKTOP_ENTRY" --blocked-apps-json "$BLOCKED_APPS_JSON" --verified-source 2>/dev/null)
  RESOLVE_STATUS=$?
  # Exit 3 means every live playback stream is excluded by the user's filter.
  # Propagate that state to CavaService instead of silently capturing the full
  # default sink, which would defeat the filter.
  if [[ $RESOLVE_STATUS -ne 0 ]]; then
    exit 3
  fi
  if [[ "$RESOLVED" == verified:* ]]; then
    RESOLVED=${RESOLVED#verified:}
  elif [[ "$BLOCKED_APPS_JSON" != "[]" ]]; then
    # Older resolvers cannot guarantee filter isolation on every backend.
    exit 3
  fi
elif [[ "$BLOCKED_APPS_JSON" != "[]" ]]; then
  # Never defeat an explicit blocklist just because the resolver is missing.
  exit 3
fi
if [[ -n "$RESOLVED" ]]; then
  MONITOR="$RESOLVED"
else
  [[ "$BLOCKED_APPS_JSON" == "[]" ]] || exit 3
  MONITOR=$(get_default_monitor) || exit 3
fi
[[ -n "$MONITOR" && "$MONITOR" != auto ]] || exit 3
CHANNELS="mono"
[[ "$STEREO" == "true" ]] && CHANNELS="stereo"

TEMP_CONFIG=$(mktemp "${OUTPUT_FILE}.XXXXXX") || exit 1
trap 'rm -f -- "$TEMP_CONFIG"' EXIT
cat > "$TEMP_CONFIG" << EOF
[general]
framerate = ${FRAMERATE}
sensitivity = ${SENSITIVITY}
autosens = 1
bars = ${BARS}

[input]
method = ${METHOD}
source = ${MONITOR}

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
channels = ${CHANNELS}
mono_option = average

[smoothing]
noise_reduction = 20
EOF

mv -f -- "$TEMP_CONFIG" "$OUTPUT_FILE" || exit 1
cat -- "$OUTPUT_FILE"
