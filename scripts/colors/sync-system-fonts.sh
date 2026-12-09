#!/usr/bin/env bash
set -euo pipefail

# Serialize all desktop font writers with the color/theme pipeline. Both paths
# update GTK settings files and kdeglobals, so interleaving them can lose the
# newest font or palette values.

if [[ $# -ne 3 || -z "$1" || -z "$2" || ! "$3" =~ ^[1-9][0-9]*$ ]]; then
    echo "usage: sync-system-fonts.sh MAIN_FONT MONO_FONT SIZE" >&2
    exit 2
fi

colors_dir="$(cd "${BASH_SOURCE[0]%/*}" && pwd -P)"
source "$colors_dir/../lib/accel.sh"
if [[ -z "${INIR_APP_TARGETS_LEGACY:-}" && -x "$INIR_ACCEL" ]] &&
   [[ "$("$INIR_ACCEL" sync-system-fonts-native --capability 2>/dev/null)" == sync-system-fonts-native-v1 ]]; then
    exec "$INIR_ACCEL" sync-system-fonts-native "$colors_dir" "$@"
fi

main_font="$1"
mono_font="$2"
font_size="$3"
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
state_home="${XDG_STATE_HOME:-$HOME/.local/state}"
theme_lock="$state_home/quickshell/user/generated/app-theme.lock"

mkdir -p "$(dirname "$theme_lock")"
exec 9>"$theme_lock"
if ! flock -w 15 9; then
    echo "[sync-system-fonts] timed out waiting for the app-theme lock" >&2
    exit 1
fi

status=0
# The faces the shell and its plugins ship, where fontconfig looks (one owner: link-bundled-fonts.sh)
"$colors_dir/link-bundled-fonts.sh" || status=1

if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface font-name "$main_font $font_size" || status=1
    gsettings set org.gnome.desktop.interface monospace-font-name "$mono_font $font_size" || status=1
fi

gtk_font_before="$(grep -s '^gtk-font-name=' "$config_home/gtk-3.0/settings.ini" || true)"
# Every line that sets the key gets the new font; a file without one gets it at its end.
set_font_line() {
    local file="$1" tmp
    [[ -f "$file" ]] || return 0
    tmp="$(mktemp "$(dirname "$file")/.$(basename "$file").XXXXXX")" || return 1
    if PREFIX="$2" LINE="$3" awk '
        index($0, ENVIRON["PREFIX"]) == 1 { $0 = ENVIRON["LINE"]; found = 1 }
        { lines[NR] = $0 }
        END {
            n = NR
            if (!found) {
                while (n > 0 && lines[n] ~ /^[ \t\r]*$/) n--
                if (n) sub(/[ \t\r]+$/, "", lines[n])
            }
            for (i = 1; i <= n; i++) print lines[i]
            if (!found) print ENVIRON["LINE"]
        }' "$file" > "$tmp" && chmod --reference="$file" "$tmp" && mv -f "$tmp" "$file"; then
        return 0
    fi
    rm -f "$tmp"
    return 1
}

set_font_line "$config_home/gtk-3.0/settings.ini" "gtk-font-name=" "gtk-font-name=$main_font $font_size" || status=1
set_font_line "$config_home/gtk-4.0/settings.ini" "gtk-font-name=" "gtk-font-name=$main_font $font_size" || status=1
set_font_line "$config_home/xsettingsd/xsettingsd.conf" "Gtk/FontName " "Gtk/FontName \"$main_font,  $font_size\"" || status=1

if command -v kwriteconfig6 >/dev/null 2>&1; then
    main_kde="${main_font},${font_size},-1,5,50,0,0,0,0,0"
    mono_kde="${mono_font},${font_size},-1,5,50,0,0,0,0,0"
    for key in font menuFont toolBarFont; do
        kwriteconfig6 --file kdeglobals --group General --key "$key" "$main_kde" || status=1
    done
    kwriteconfig6 --file kdeglobals --group General --key fixed "$mono_kde" || status=1
fi

# Steam, Pear and Spotify carry the face in their generated themes: a new face reaches them only by running them again.
if [[ "$(grep -s '^gtk-font-name=' "$config_home/gtk-3.0/settings.ini")" != "$gtk_font_before" ]]; then
    for module in 70-steam.sh 80-pear-desktop.sh 50-spicetify.sh; do
        bash "$colors_dir/modules/$module" >/dev/null 2>&1 || true
    done
fi

exit "$status"
