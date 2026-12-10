#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_ROOT="${INIR_SHELL:-$(cd "$SCRIPT_DIR/../.." && pwd)}"
COLORS_ROOT="$SHELL_ROOT/defaults/colors"
ACCEL="${INIR_ACCEL:-${XDG_DATA_HOME:-$HOME/.local/share}/inir/accel/current/inir-accel}"

if [ ! -x "$ACCEL" ]; then
    echo "inir-accel not found: $ACCEL" >&2
    exit 127
fi

exec "$ACCEL" apply-targets-native "$COLORS_ROOT" "$@"
