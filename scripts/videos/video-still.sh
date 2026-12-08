#!/usr/bin/env bash
# One representative JPEG shared by the shell and the wallpaper palette.
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/accel.sh"
if [[ -z "${INIR_MEDIA_LEGACY:-}" && -x "$INIR_ACCEL" ]] &&
    [[ "$("$INIR_ACCEL" video-still-native --capability 2>/dev/null)" == video-still-native-v1 ]]; then
    exec "$INIR_ACCEL" video-still-native "$@"
fi
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/media-cache.sh"
force=0
if [[ "${1:-}" == --again ]]; then force=1; shift; fi
src="${1:-}" out="${2:-}"
[[ -f "$src" && -s "$src" && -n "$out" ]] || exit 2
stamp=$(media_source_stamp "$src") || exit 2
recipe=still-v1
if (( ! force )) && media_cache_current "$out" "$stamp" "$recipe"; then exit 0; fi
mkdir -p -- "$(dirname -- "$out")" || exit 1
tmp=$(mktemp -- "${out}.tmp.XXXXXXXX.jpg") || exit 1
trap 'rm -f -- "$tmp" "$tmp.inir-cache"' EXIT
frame() {
    timeout -k 2 20 ffmpeg -nostdin -hide_banner -loglevel error -y "$@" -frames:v 1 -update 1 -q:v 2 "$tmp"
}
case "${src,,}" in
    *.mp4|*.webm|*.mkv|*.avi|*.mov)
        if ! frame -ss 1 -i "$src" -vf thumbnail=n=30 || [[ ! -s "$tmp" ]]; then
            : > "$tmp"
            frame -i "$src" || exit 1
        fi
        ;;
    *)
        if ! timeout -k 2 20 magick "$src[0]" -quality 95 "$tmp" 2>/dev/null || [[ ! -s "$tmp" ]]; then
            : > "$tmp"
            frame -i "$src" || exit 1
        fi
        ;;
esac
media_cache_publish "$src" "$out" "$tmp" "$stamp" "$recipe" || exit 1
