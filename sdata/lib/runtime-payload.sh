# shellcheck shell=bash
# What the installed shell is, one policy for setup, update, make and nix: the root files and folders in
# sdata/runtime-root-files.txt and runtime-payload-dirs.txt, minus sdata/runtime-exclusions.json. Every link is
# checked before anything is written.
#   runtime_payload manifest --root DIR                  path:sha256 (code files only), sorted
#   runtime_payload filters --root DIR [--subdir REL]    rsync --exclude rules for one folder of the payload
#   runtime_payload filter-installed --root DIR          stdin paths minus what is not the payload's to clean
#   runtime_payload copy --root DIR --target DIR [--delete] [--out-format FMT]
#   runtime_payload retire-checkout --root DIR --target DIR

INIR_PAYLOAD_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"

source "$INIR_PAYLOAD_ROOT/sdata/lib/native-cli.sh"

runtime_payload() {
  local cli status=0
  cli="$(inir_native_find runtime-payload v2)" || {
    echo 'runtime payload: the inir binary of this version is needed (INIR_CLI names one)' >&2
    return 127
  }
  "$cli" cli runtime-payload "${1:-}" --root "$INIR_PAYLOAD_ROOT" "${@:2}" || status=$?
  [[ "$status" != 127 ]] || status=126
  return "$status"
}
