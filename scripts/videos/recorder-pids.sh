#!/usr/bin/env bash
# Compatibility entry point for installed families and user scripts.
set -euo pipefail
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
export INIR_RUNTIME_DIR="${INIR_RUNTIME_DIR:-${script_dir%/scripts}}"
exec "$script_dir/inir" __recorder-gsr-pids "$@"
