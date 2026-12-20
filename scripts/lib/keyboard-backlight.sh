#!/usr/bin/env bash
# Called at idle/suspend boundaries only. logind checks the active user and seat.
set -u
[[ -n ${XDG_RUNTIME_DIR:-} && -d $XDG_RUNTIME_DIR ]] || exit 0
case ${1:-} in off|restore) ;; *) exit 2 ;; esac
shopt -s nullglob
leds=(/sys/class/leds/*::kbd_backlight{,_[0-9]*})
(( ${#leds[@]} )) || exit 0
umask 077
state=$XDG_RUNTIME_DIR/inir-keyboard-backlight
mkdir -p -- "$state" || exit 1
exec 9>"$state/lock" || exit 1
flock -w 2 9 || exit 1

set_level() {
    if [[ -w $1/brightness ]] && printf '%s\n' "$2" > "$1/brightness"; then
        return 0
    fi
    busctl --system --timeout=1s call org.freedesktop.login1 /org/freedesktop/login1/session/auto \
        org.freedesktop.login1.Session SetBrightness ssu leds "${1##*/}" "$2"
}

for led in "${leds[@]}"; do
    read -r level < "$led/brightness" || continue
    [[ $level =~ ^[0-9]+$ ]] || continue
    saved=$state/${led##*/}
    if [[ $1 == off ]]; then
        # The second off (idle followed by suspend) must retain the original value.
        (( level > 0 )) || continue
        printf '%s\n' "$level" > "$saved" || continue
        set_level "$led" 0 || rm -f -- "$saved"
    elif [[ -f $saved ]]; then
        read -r old < "$saved" || continue
        # Firmware or a hotkey may already have chosen a new brightness.
        if (( level == 0 )) && [[ $old =~ ^[1-9][0-9]*$ ]]; then
            set_level "$led" "$old" || continue
        fi
        rm -f -- "$saved"
    fi
done
