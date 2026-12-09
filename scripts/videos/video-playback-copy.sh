#!/usr/bin/env bash
# Usage: video-playback-copy.sh [--check|--again] <source> <output> <height> [max-fps] [glyph]
#
# Writes <output>: <source> scaled down to <height> (and to max-fps) for playback, or a
# symlink to <source> when it is already that small. --check only reports whether <output>
# is current (exit 0) or needs building (exit 1); --again builds it even if it looks current.
set -uo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/accel.sh"
if [[ -z "${INIR_MEDIA_LEGACY:-}" && -x "$INIR_ACCEL" ]] &&
    [[ "$("$INIR_ACCEL" video-playback-native --capability 2>/dev/null)" == video-playback-native-v1 ]]; then
    exec "$INIR_ACCEL" video-playback-native "$@"
fi
source "$(dirname -- "${BASH_SOURCE[0]}")/../lib/media-cache.sh"

check=0
force=0
case "${1:-}" in
    --check) check=1; shift ;;
    --again) force=1; shift ;;
esac
src="${1:-}" out="${2:-}" height="${3:-0}" max_fps="${4:-0}" profile="${5:-}"
[[ -f "$src" && -n "$out" && "$height" =~ ^[1-9][0-9]*$ && "$max_fps" =~ ^(0|[1-9][0-9]*)$ ]] || exit 2
[[ "$src" == /* ]] || src="$PWD/$src"
[[ "$out" == /* ]] || out="$PWD/$out"
stamp=$(media_source_stamp "$src") || exit 2
recipe="playback-v1:$height:$max_fps"
[[ -z "$profile" || "$profile" == glyph ]] || exit 2
[[ "$profile" == glyph ]] && recipe="playback-glyph-v1:$height:$max_fps"
if (( ! force )) && media_cache_current "$out" "$stamp" "$recipe"; then
    touch -- "$out.inir-cache"
    exit 0
fi
(( check )) && exit 1

command -v ffprobe >/dev/null && command -v ffmpeg >/dev/null || exit 3
dims="$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height,avg_frame_rate -of csv=p=0 "$src")" || exit 4
IFS=, read -r src_w src_h rate <<< "$dims"
rate="${rate:-0/1}"
[[ "$rate" =~ ^[0-9]+/[1-9][0-9]*$ ]] || rate=0/1
[[ "$src_w" =~ ^[0-9]+$ && "$src_h" =~ ^[0-9]+$ && "$src_h" -gt 0 ]] || exit 4

dir="$(dirname "$out")"
mkdir -p -- "$dir" || exit 5
tmp=$(mktemp -- "$out.tmp.XXXXXXXX.mp4") || exit 5
trap 'rm -f -- "$tmp" "$tmp.inir-cache" "$tmp.log"' EXIT
# Keep the newest published copies only. Records carry last-use time;
# temporary outputs, unrelated files and another decoder's work do not count.
prune_cache() {
    find "$dir" -maxdepth 1 -name '*.mp4.inir-cache' ! -name '*.tmp.*' -printf '%T@ %p\0' |
        sort -znr | tail -z -n +13 | while IFS= read -r -d '' entry; do
            record="${entry#* }"
            [[ "$record" == "$out.inir-cache" ]] || rm -f -- "${record%.inir-cache}" "$record"
        done
}
fps_filter=""
(( max_fps > 0 && ${rate%%/*} > max_fps * ${rate##*/} )) && fps_filter="fps=$max_fps,"
if (( src_h <= height * 115 / 100 )) && [[ -z "$fps_filter" ]]; then
    ln -sfn -- "$src" "$tmp" || exit 5
    media_cache_publish "$src" "$out" "$tmp" "$stamp" "$recipe" || exit 5
    prune_cache
    exit 0
fi

# FPS-only optimization must not upscale a smaller source.
height=$(( src_h < height ? src_h : height ))
height=$(( height >= 2 ? height / 2 * 2 : 2 ))
width=$(( (src_w * height / src_h + 1) / 2 * 2 ))
(( width >= 2 )) || width=2
qp=$(( height >= 720 ? 16 : 22 ))
# The glyph grid discards high-frequency texture. Preserve colour and
# edges with moderate quantization, not near-lossless playback copies.
if [[ "$profile" == glyph ]]; then qp=24; fi
run() { timeout -k 5 1800 nice -n 19 ionice -c 3 ffmpeg -nostdin -hide_banner -loglevel error -y "$@" 2>"$tmp.log"; }
common=(-map 0:v:0 -an -sn -dn -fps_mode passthrough -g 60 -movflags +faststart)
render="$(ls /dev/dri/renderD* 2>/dev/null | head -1)"

built=0
if [[ -n "$render" ]]; then
    run -hwaccel vaapi -hwaccel_device "$render" -hwaccel_output_format vaapi -i "$src" \
        -vf "${fps_filter}scale_vaapi=w=$width:h=$height:format=nv12" -c:v h264_vaapi -qp "$qp" "${common[@]}" "$tmp" && built=1
    (( built )) || run -vaapi_device "$render" -i "$src" \
        -vf "${fps_filter}format=nv12,hwupload,scale_vaapi=w=$width:h=$height" -c:v h264_vaapi -qp "$qp" "${common[@]}" "$tmp" && built=1
fi
(( built )) || run -i "$src" -vf "${fps_filter}scale=$width:$height:flags=lanczos,format=yuv420p" \
    -c:v libx264 -preset veryfast -crf $(( qp + 1 )) "${common[@]}" "$tmp" && built=1
if (( ! built )); then cat "$tmp.log" >&2; exit 5; fi
media_cache_publish "$src" "$out" "$tmp" "$stamp" "$recipe" || exit 5
prune_cache
exit 0
