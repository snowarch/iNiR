#!/usr/bin/env bash

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
CACHE_DIR="$XDG_CACHE_HOME/quickshell"
STATE_DIR="$XDG_STATE_HOME/quickshell"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_ROOT="$(cd "$SCRIPT_DIR/../.." 2>/dev/null && pwd)"

# shellcheck source=scripts/lib/config-path.sh
source "$SCRIPT_DIR/../lib/config-path.sh"
source "$SCRIPT_DIR/../lib/compositor.sh"
SHELL_CONFIG_FILE="$(inir_config_file)"
TEMPLATE_DIR="$XDG_CONFIG_HOME/matugen"
terminalscheme="$SCRIPT_DIR/terminal/scheme-base.json"

# Validate critical runtime dependencies early
if ! command -v jq &>/dev/null; then
    echo "[switchwall.sh] Missing required dependency: jq"
    if command -v xbps-install >/dev/null 2>&1; then
        echo "  Void: sudo xbps-install -S jq"
    elif command -v moss >/dev/null 2>&1; then
        echo "  AerynOS: sudo moss pkg add jq"
    elif command -v pacman >/dev/null 2>&1; then
        echo "  Arch: sudo pacman -S jq"
    else
        echo "  Install jq with your package manager."
    fi
    exit 1
fi

# Serialized config.json write — flock prevents concurrent jq writes from
# clobbering each other. QML's FileView doesn't participate in this lock;
# ThemeService uses a 100ms delay to let FileView flush before invoking us.
_config_locked_write() {
    local lockfile="$SHELL_CONFIG_FILE.lock"
    (
        flock -w 5 200 || { echo "[switchwall.sh] config lock timeout" >&2; return 1; }
        jq "$@" "$SHELL_CONFIG_FILE" > "$SHELL_CONFIG_FILE.tmp" && \
            mv "$SHELL_CONFIG_FILE.tmp" "$SHELL_CONFIG_FILE"
    ) 200>"$lockfile"
}

pre_process() {
    local mode_flag="$1"

    # Set GNOME color-scheme if mode_flag is dark or light
    if [[ "$mode_flag" == "dark" ]]; then
        gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
        gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark'
    elif [[ "$mode_flag" == "light" ]]; then
        gsettings set org.gnome.desktop.interface color-scheme 'prefer-light'
        gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3'
    fi

    if [ ! -d "$CACHE_DIR"/user/generated ]; then
        mkdir -p "$CACHE_DIR"/user/generated
    fi
    if [ ! -d "$STATE_DIR"/user/generated ]; then
        mkdir -p "$STATE_DIR"/user/generated
    fi
}

post_process() {
    local screen_width="$1"
    local screen_height="$2"
    local wallpaper_path="$3"
    # Editor theming is handled by modules/30-editors.sh via applycolor.sh.
}

write_generated_wallpaper_path() {
    local wallpaper_path="$1"
    local wallpaper_state_path="$STATE_DIR/user/generated/wallpaper/path.txt"

    mkdir -p "$(dirname "$wallpaper_state_path")"
    printf '%s\n' "$wallpaper_path" > "$wallpaper_state_path"
}

get_max_monitor_resolution() {
    local width=1920
    local height=1080
    local res
    res=$(compositor_max_resolution)
    if [[ -n "$res" ]]; then
        width=${res%x*}
        height=${res#*x}
    # Hyprland reports its own shape
    elif command -v hyprctl >/dev/null 2>&1; then
        width="$(hyprctl monitors -j 2>/dev/null | jq '([.[].width] | max)' | xargs)"
        height="$(hyprctl monitors -j 2>/dev/null | jq '([.[].height] | max)' | xargs)"
    fi
    echo "$width $height"
}

# A notification with a button waits for the answer. Bounded: when nobody answers (it expired, or the
# server keeps it in its history without closing it), the prompt gives up instead of living forever.
notify_action() {
    timeout 120 notify-send -t 60000 "$@" 2>/dev/null
}

check_and_prompt_upscale() {
    local img="$1"

    # Check if upscale notifications are disabled in config
    if [[ "$cfg_hide_upscale" == "true" ]]; then
        return
    fi

    read min_width_desired min_height_desired <<< "$(get_max_monitor_resolution)"

    if command -v identify &>/dev/null && [ -f "$img" ]; then
        local img_width img_height
        if is_video "$img"; then # Not check resolution for videos, just let em pass
            img_width=$min_width_desired
            img_height=$min_height_desired
        else
            read -r img_width img_height <<< "$(identify -format "%w %h" "${img}[0]" 2>/dev/null)"
            [[ "$img_width" =~ ^[0-9]+$ && "$img_height" =~ ^[0-9]+$ ]] || return
        fi
        if [[ "$img_width" -lt "$min_width_desired" || "$img_height" -lt "$min_height_desired" ]]; then
            action=$(notify_action "Upscale?" \
                "Image resolution (${img_width}x${img_height}) is lower than screen resolution (${min_width_desired}x${min_height_desired})" \
                -A "open_upscayl=Open Upscayl"\
                -a "Wallpaper switcher")
            if [[ "$action" == "open_upscayl" ]]; then
                if command -v upscayl &>/dev/null; then
                    nohup upscayl > /dev/null 2>&1 &
                elif command -v yay >/dev/null 2>&1 || command -v paru >/dev/null 2>&1; then
                    local aur_helper
                    aur_helper="$(command -v yay >/dev/null 2>&1 && printf yay || printf paru)"
                    action2=$(notify_action \
                        -a "Wallpaper switcher" \
                        -c "im.error" \
                        -A "install_upscayl=Install Upscayl (Arch)" \
                        "Install Upscayl?" \
                        "${aur_helper} -S upscayl-bin")
                    if [[ "$action2" == "install_upscayl" ]]; then
                        kitty -1 "$aur_helper" -S upscayl-bin
                        if command -v upscayl &>/dev/null; then
                            nohup upscayl > /dev/null 2>&1 &
                        fi
                    fi
                else
                    notify-send \
                        -a "Wallpaper switcher" \
                        -c "im.error" \
                        "Upscayl is not installed" \
                        "Install Upscayl manually for this distribution." >/dev/null
                fi
            fi
        fi
    fi
}

CUSTOM_DIR="$XDG_CACHE_HOME/quickshell"
RESTORE_SCRIPT_DIR="$CUSTOM_DIR/scripts"
RESTORE_SCRIPT="$RESTORE_SCRIPT_DIR/__restore_video_wallpaper.sh"
THUMBNAIL_DIR="$CUSTOM_DIR/video_thumbnails"

is_video() {
    local extension="${1##*.}"
    extension="${extension,,}"
    [[ "$extension" == "mp4" || "$extension" == "webm" || "$extension" == "mkv" || "$extension" == "avi" || "$extension" == "mov" ]] && return 0 || return 1
}

is_gif() {
    local extension="${1##*.}"
    [[ "${extension,,}" == "gif" ]] && return 0 || return 1
}

# The mpvpaper restore-script machinery is gone: video wallpapers are played by
# Qt Multimedia natively (CHANGELOG: "Replaced mpvpaper with Qt Multimedia"), so
# start_mpvpaper_for_all_outputs() had no callers and the script written by
# create_restore_script() was executed by nothing in the tree. Generating it was
# not harmless — it interpolated the wallpaper's file name, unescaped, into a
# chmod +x bash script, so a name like 'holiday $(cmd).mp4' embedded live shell
# code. remove_restore() now deletes that artifact instead of blanking it, so the
# file an older version left behind is cleared on upgrade.
remove_restore() {
    rm -f "$RESTORE_SCRIPT"
}

set_wallpaper_path() {
    local path="$1"
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        _config_locked_write --arg path "$path" '.background.wallpaperPath = $path'
    fi
}

set_wallpaper_path_per_monitor() {
    local path="$1"
    local monitor="$2"
    local startWs="${3:-1}"
    local endWs="${4:-10}"

    if [ -f "$SHELL_CONFIG_FILE" ]; then
        # Use jq to update wallpapersByMonitor array
        # Remove existing entry for this monitor, then add new entry
        _config_locked_write --arg monitor "$monitor" \
           --arg path "$path" \
           --argjson startWs "${startWs:-1}" \
           --argjson endWs "${endWs:-10}" \
           '.background.wallpapersByMonitor = (
               (.background.wallpapersByMonitor // []) |
               map(select(.monitor != $monitor)) +
               [{
                   "monitor": $monitor,
                   "path": $path,
                   "workspaceFirst": $startWs,
                   "workspaceLast": $endWs
               }]
           )'
    fi
}

set_thumbnail_path() {
    local path="$1"
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        _config_locked_write --arg path "$path" '.background.thumbnailPath = $path'
    fi
}

set_backdrop_thumbnail_path() {
    local path="$1"
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        _config_locked_write --arg path "$path" '.background.backdrop.thumbnailPath = $path'
    fi
}

get_focused_monitor_name() {
    compositor_focused_output
}

 resolve_effective_theming_wallpaper() {
    jq -r --arg focused_monitor "$(get_focused_monitor_name)" '
        def monitor_entry: if ((.background.multiMonitor.enable // false) and ($focused_monitor != ""))
            then ((.background.wallpapersByMonitor // []) | map(select(.monitor == $focused_monitor)) | .[0])
            else null end;
        def main_path: (monitor_entry.path // .background.wallpaperPath // "");
        def monitor_backdrop: (monitor_entry.backdropPath // "");
        def waffle_main: (if (.waffles.background.useMainWallpaper // "true") == true then main_path else (.waffles.background.wallpaperPath // main_path) end);
        if (.appearance.wallpaperTheming.useBackdropForColors // false) then
            if (.panelFamily // "ii") == "waffle" then
                (if (.waffles.background.backdrop.useMainWallpaper // "true") == true then waffle_main else (.waffles.background.backdrop.wallpaperPath // waffle_main) end)
            else
                (if monitor_backdrop != "" then monitor_backdrop else (if (.background.backdrop.useMainWallpaper // "true") == true then main_path else (.background.backdrop.wallpaperPath // main_path) end) end)
            end
        else
            if (.panelFamily // "ii") == "waffle" then waffle_main else main_path end
        end // ""
    ' "$SHELL_CONFIG_FILE" 2>/dev/null || echo ""
 }

# Match the shell's representative frame and source identity, never a
# thumbnail path left in config by a previous wallpaper.
ensure_color_preview_for_media() {
    "$SCRIPT_DIR/../videos/video-still.sh" "$1" "$2"
}

switch() {
    imgpath="$1"
    mode_flag="$2"
    type_flag="$3"
    color_flag="$4"
    color="$5"
    skip_config_write="$6"
    noswitch_flag="${7:-}"

    # Per-monitor wallpaper changes: only update config, skip color generation
    # Global theme colors should only change from global wallpaper changes
    if [[ -n "$monitor_name" && -n "$imgpath" ]]; then
        set_wallpaper_path_per_monitor "$imgpath" "$monitor_name" "$start_workspace" "$end_workspace"
        echo "[switchwall.sh] Per-monitor wallpaper set for $monitor_name, skipping global color generation"
        return
    fi

    # Start Gemini auto-categorization if enabled
    if [[ "$cfg_ai_styling" == "true" ]]; then
        "$SCRIPT_DIR/../ai/gemini-categorize-wallpaper.sh" "$imgpath" > "$STATE_DIR/user/generated/wallpaper/category.txt" 199>&- &
    fi

    # Hyprland-specific cursor/monitor math: only run if hyprctl is available.
    # On Niri or other compositors we fall back to centered defaults to avoid
    # spamming errors while still producing valid colors.
    if command -v hyprctl >/dev/null 2>&1; then
        focused_monitor_info=$(hyprctl monitors -j 2>/dev/null | jq -r '[.[] | select(.focused == true)] | first | if . == null then "" else "\(.scale) \(.x) \(.y) \(.height)" end' 2>/dev/null)
        if [[ -n "$focused_monitor_info" ]]; then
            read scale screenx screeny screensizey <<< "$focused_monitor_info"
            cursor_json=$(hyprctl cursorpos -j 2>/dev/null)
            cursorposx=$(printf '%s' "$cursor_json" | jq -r '.x // empty' 2>/dev/null)
            cursorposy=$(printf '%s' "$cursor_json" | jq -r '.y // empty' 2>/dev/null)
            if [[ -n "$cursorposx" && -n "$cursorposy" ]]; then
                cursorposx=$(awk -v c="$cursorposx" -v o="$screenx" -v s="$scale" 'BEGIN { printf "%d", (c - o) * s }')
                cursorposy=$(awk -v c="$cursorposy" -v o="$screeny" -v s="$scale" 'BEGIN { printf "%d", (c - o) * s }')
            else
                cursorposx=960
                cursorposy=540
            fi
            cursorposy_inverted=$((screensizey - cursorposy))
        else
            scale=1
            screenx=0
            screeny=0
            screensizey=1080
            cursorposx=960
            cursorposy=540
            cursorposy_inverted=$((screensizey - cursorposy))
        fi
    else
        scale=1
        screenx=0
        screeny=0
        screensizey=1080
        cursorposx=960
        cursorposy=540
        cursorposy_inverted=$((screensizey - cursorposy))
    fi

    if [[ "$color_flag" == "1" ]]; then
        # Static/custom themes keep their palette, but an explicit wallpaper
        # selection must still update the wallpaper path. Previously this branch
        # skipped set_wallpaper_path() entirely, so online "Set as wallpaper"
        # appeared to do nothing whenever appearance.theme was not "auto".
        if [[ -n "$imgpath" && -f "$imgpath" && "$skip_config_write" != "1" ]]; then
            set_wallpaper_path "$imgpath"
            set_thumbnail_path ""
            remove_restore
        fi
        generate_colors_material_args=(--color "$color")
    else
        if [[ -z "$imgpath" ]]; then
            if [[ -n "$noswitch_flag" ]]; then
                # --noswitch without --image: read current wallpaper from config for color regeneration
                imgpath=$(resolve_effective_theming_wallpaper)
                if [[ -z "$imgpath" || ! -f "$imgpath" ]]; then
                    echo "[switchwall.sh] --noswitch: No valid wallpaper path in config"
                    exit 0
                fi
                echo "[switchwall.sh] --noswitch: Using current wallpaper for color regeneration: $imgpath"
            else
                echo 'Aborted'
                exit 0
            fi
        fi

        check_and_prompt_upscale "$imgpath" 199>&- &

        if is_video "$imgpath"; then
            mkdir -p "$THUMBNAIL_DIR"

            # Only check for ffmpeg (needed for thumbnail generation)
            # mpvpaper is no longer needed - Qt Multimedia handles video playback natively
            if ! command -v ffmpeg &> /dev/null; then
                echo "Missing dependency: ffmpeg"
                if command -v xbps-install >/dev/null 2>&1; then
                    echo "Void: sudo xbps-install -S ffmpeg"
                    action=$(notify_action \
                        -a "Wallpaper switcher" \
                        -c "im.error" \
                        -A "install_void=Install (Void)" \
                        "Can't switch to video wallpaper" \
                        "Missing dependency: ffmpeg (needed for thumbnail generation)")
                    if [[ "$action" == "install_void" ]]; then
                        kitty -1 sudo xbps-install -S ffmpeg
                    fi
                elif command -v moss >/dev/null 2>&1; then
                    echo "AerynOS: sudo moss pkg add ffmpeg"
                    action=$(notify_action \
                        -a "Wallpaper switcher" \
                        -c "im.error" \
                        -A "install_aerynos=Install (AerynOS)" \
                        "Can't switch to video wallpaper" \
                        "Missing dependency: ffmpeg (needed for thumbnail generation)")
                    if [[ "$action" == "install_aerynos" ]]; then
                        kitty -1 sudo moss pkg add ffmpeg
                    fi
                elif command -v pacman >/dev/null 2>&1; then
                    echo "Arch: sudo pacman -S ffmpeg"
                    action=$(notify_action \
                        -a "Wallpaper switcher" \
                        -c "im.error" \
                        -A "install_arch=Install (Arch)" \
                        "Can't switch to video wallpaper" \
                        "Missing dependency: ffmpeg (needed for thumbnail generation)")
                    if [[ "$action" == "install_arch" ]]; then
                        kitty -1 sudo pacman -S ffmpeg
                    fi
                else
                    notify-send \
                        -a "Wallpaper switcher" \
                        -c "im.error" \
                        "Can't switch to video wallpaper" \
                        "Install ffmpeg with your package manager." >/dev/null
                fi
                if command -v ffmpeg &>/dev/null; then
                    notify-send 'Wallpaper switcher' 'Alright, try again!' -a "Wallpaper switcher"
                fi
                exit 0
            fi

            # Extract first frame for thumbnail (used for color generation)
            # Use md5sum hash of full path to avoid collisions between videos with same basename
            thumbnail="$THUMBNAIL_DIR/$(printf '%s' "$imgpath" | md5sum | cut -d' ' -f1).jpg"
            if ! ensure_color_preview_for_media "$imgpath" "$thumbnail"; then
                echo "Cannot create thumbnail for color generation"
                remove_restore
                exit 1
            fi

            # Set wallpaper path (Qt Multimedia Video component will handle playback)
            if [[ "$skip_config_write" != "1" ]]; then
                set_wallpaper_path "$imgpath"
            fi

            # Set thumbnail path (used for color generation and as fallback)
            if [[ "$skip_config_write" != "1" ]]; then
                set_thumbnail_path "$thumbnail"
            fi

            # Use thumbnail for color generation
            generate_colors_material_args=(--path "$thumbnail")
            remove_restore
        else
            color_source="$imgpath"
            if is_gif "$imgpath"; then
                color_preview="$THUMBNAIL_DIR/$(printf '%s' "$imgpath" | md5sum | cut -d' ' -f1).jpg"
                if ensure_color_preview_for_media "$imgpath" "$color_preview"; then
                    color_source="$color_preview"
                fi
            fi
            generate_colors_material_args=(--path "$color_source")
            # Update wallpaper path in config
            if [[ "$skip_config_write" != "1" ]]; then
                set_wallpaper_path "$imgpath"
            fi
            # Clear video thumbnail path (prevents stale video colors)
            if [[ "$skip_config_write" != "1" ]]; then
                set_thumbnail_path ""
            fi
            remove_restore
        fi
    fi

    # iRiS: a scheme the person chose is the system's mode (Ink is a paper light), so the shell and the apps agree.
    if [[ -z "$mode_flag" && "$cfg_panel_family" == "iris" ]]; then
        case "$cfg_iris_scheme" in
            dark) mode_flag="dark" ;;
            light|ink) mode_flag="light" ;;
        esac
    fi

    # Shell/UI colors follow the requested real mode.
    # Terminal colors may optionally force dark mode, but that must not darken the shell palette.
    # If useBackdropForColors is enabled, override color source to use backdrop wallpaper
    # Respects active panel family: ii reads from background.backdrop, waffle from waffles.background.backdrop
    if [[ "$color_flag" != "1" ]]; then
        if [[ "$cfg_use_backdrop" == "true" ]]; then
            local backdrop_use_main=""
            local backdrop_path=""

            if [[ "$cfg_panel_family" == "waffle" ]]; then
                backdrop_use_main="$cfg_waffle_backdrop_use_main"
                backdrop_path="$cfg_waffle_backdrop_path"
            else
                backdrop_use_main="$cfg_ii_backdrop_use_main"
                backdrop_path="$cfg_ii_backdrop_path"
            fi

            if [[ "$backdrop_use_main" != "true" && -n "$backdrop_path" && -f "$backdrop_path" ]]; then
                echo "[switchwall.sh] Using backdrop wallpaper for color generation ($cfg_panel_family): $backdrop_path"
                # Check if backdrop is a video - use its thumbnail instead
                if is_video "$backdrop_path"; then
                    local backdrop_thumb="$THUMBNAIL_DIR/$(printf '%s' "$backdrop_path" | md5sum | cut -d' ' -f1).jpg"
                    if ensure_color_preview_for_media "$backdrop_path" "$backdrop_thumb"; then
                        generate_colors_material_args=(--path "$backdrop_thumb")
                    fi
                else
                    generate_colors_material_args=(--path "$backdrop_path")
                fi
            fi
        fi
    fi

    # The mode comes after the source is chosen, and Auto reads the very image the palette is drawn from (a video's
    # thumbnail, the backdrop), never a different one. -alpha off: `fx:mean` averages the alpha channel in, so every
    # PNG that carries one, opaque or not, read at least half bright and turned light.
    if [[ -z "$mode_flag" && "$cfg_auto_dark_light" == "true" ]] && command -v magick >/dev/null 2>&1; then
        local lum_source="$imgpath" lum_index
        for ((lum_index = 0; lum_index < ${#generate_colors_material_args[@]} - 1; lum_index++)); do
            [[ "${generate_colors_material_args[lum_index]}" == "--path" ]] && lum_source="${generate_colors_material_args[lum_index + 1]}"
        done
        if [[ -f "$lum_source" ]]; then
            wp_lum=$(magick "${lum_source}[0]" -alpha off -resize 64x64\! -colorspace Gray -format '%[fx:mean]' info: 2>/dev/null)
            if [[ -n "$wp_lum" ]]; then
                if awk -v l="$wp_lum" 'BEGIN { exit !(l > 0.5) }'; then mode_flag="light"; else mode_flag="dark"; fi
                echo "[switchwall.sh] auto dark/light: luminance ${wp_lum} of ${lum_source} -> ${mode_flag}"
            fi
        fi
    fi
    if [[ -z "$mode_flag" ]]; then
        [[ "$cfg_preferred_darkmode" == "false" ]] && mode_flag="light" || mode_flag="dark"
    fi
    generate_colors_material_args+=(--mode "$mode_flag")
    [[ -n "$type_flag" ]] && generate_colors_material_args+=(--scheme "$type_flag")
    generate_colors_material_args+=(--termscheme "$terminalscheme" --blend_bg_fg)
    local iris_surface_snapshot=""
    if [[ "$cfg_panel_family" == "iris" && "$cfg_theme" == "auto" ]]; then
        iris_surface_file="$STATE_DIR/user/generated/iris-surface.json"
        iris_surface_snapshot="$STATE_DIR/user/generated/iris-surface.snapshot.tmp"
        # The snapshot and seed flags must be from the same document. Strip
        # disabled legacy roles so even older accelerators respect toggles.
        if [[ -s "$iris_surface_file" ]] && jq -e --arg material "$cfg_iris_material_apps" --arg accent "$cfg_iris_accent_apps" '
            if type != "object" then error("invalid handoff") else . end
            | if ($material != "true" and (.seed // "") != "") or ($accent != "true" and (.accent // "") != "")
              then if .generation then .generation = "stale" else . end else . end
            | if $material != "true" then .seed = "" | .roles = {} else . end
            | if $accent != "true" then .accent = "" else . end
        ' "$iris_surface_file" > "$iris_surface_snapshot" 2>/dev/null; then
            iris_surface_seed=$(jq -r '.seed // empty' "$iris_surface_snapshot")
            iris_accent_seed=$(jq -r '.accent // empty' "$iris_surface_snapshot")
            [[ "$iris_surface_seed" =~ ^#[0-9A-Fa-f]{6}$ ]] && generate_colors_material_args+=(--surface-seed "$iris_surface_seed")
            [[ "$iris_accent_seed" =~ ^#[0-9A-Fa-f]{6}$ ]] && generate_colors_material_args+=(--accent-seed "$iris_accent_seed")
        else
            printf '{}
' > "$iris_surface_snapshot"
        fi
        generate_colors_material_args+=(--washi-roles "$iris_surface_snapshot")
    fi
    generate_colors_material_args+=(--cache "$STATE_DIR/user/generated/color.txt")

    pre_process "$mode_flag"
    write_generated_wallpaper_path "$imgpath"

    # Check if app and shell theming is enabled in config
    local enable_apps_shell="$cfg_enable_apps_shell"
    local enable_terminal="$cfg_enable_terminal"

    # Skip entirely only if BOTH app theming AND terminal theming are disabled
    if [ "$enable_apps_shell" == "false" ] && [ "$enable_terminal" == "false" ]; then
        echo "Both app/shell and terminal theming disabled, skipping color generation"
        [[ -z "$iris_surface_snapshot" ]] || rm -f "$iris_surface_snapshot"
        exec 199>&-
        return
    fi

    # Set terminal generation properties from config (batched reads from cfg_*)
    [[ "$cfg_term_saturation" != "null" && -n "$cfg_term_saturation" ]] && generate_colors_material_args+=(--term_saturation "$cfg_term_saturation")
    [[ "$cfg_term_brightness" != "null" && -n "$cfg_term_brightness" ]] && generate_colors_material_args+=(--term_brightness "$cfg_term_brightness")
    [[ "$cfg_term_harmony" != "null" && -n "$cfg_term_harmony" ]] && generate_colors_material_args+=(--harmony "$cfg_term_harmony")
    [[ "$cfg_term_bg_brightness" != "null" && -n "$cfg_term_bg_brightness" ]] && generate_colors_material_args+=(--term_bg_brightness "$cfg_term_bg_brightness")
    [[ "$cfg_color_strength" != "null" && -n "$cfg_color_strength" ]] && generate_colors_material_args+=(--color-strength "$cfg_color_strength")
    [[ "$cfg_harmonize_threshold" != "null" && -n "$cfg_harmonize_threshold" ]] && generate_colors_material_args+=(--harmonize_threshold "$cfg_harmonize_threshold")
    [[ "$cfg_term_fg_boost" != "null" && -n "$cfg_term_fg_boost" ]] && generate_colors_material_args+=(--term_fg_boost "$cfg_term_fg_boost")
    [[ "$cfg_soften_colors" == "true" ]] && generate_colors_material_args+=(--soften)
    [[ "$cfg_color_invert" == "true" ]] && generate_colors_material_args+=(--invert-hue)

    # Generate colors and render templates in one inir-accel pass
    source "$SCRIPT_DIR/../lib/accel.sh"

    _scss_tmp="$STATE_DIR/user/generated/material_colors.scss.tmp"
    _json_tmp="$STATE_DIR/user/generated/colors.json.tmp"
    _json_out="$STATE_DIR/user/generated/colors.json"
    _palette_tmp="$STATE_DIR/user/generated/palette.json.tmp"
    _palette_out="$STATE_DIR/user/generated/palette.json"
    _app_palette_tmp="$STATE_DIR/user/generated/app-palette.json.tmp"
    _app_palette_out="$STATE_DIR/user/generated/app-palette.json"
    _terminal_tmp="$STATE_DIR/user/generated/terminal.json.tmp"
    _terminal_out="$STATE_DIR/user/generated/terminal.json"
    _meta_tmp="$STATE_DIR/user/generated/theme-meta.json.tmp"
    _meta_out="$STATE_DIR/user/generated/theme-meta.json"
    force_dark_terminal="$cfg_force_dark_terminal"
    [[ "$mode_flag" == dark ]] && force_dark_terminal=false
    local generation_ok=false

    # 1) Generate authoritative shell/UI colors.json + render app templates.
    if "$INIR_ACCEL" material-colors "${generate_colors_material_args[@]}" \
        --json-output "$_json_tmp" \
        --palette-output "$_palette_tmp" \
        --app-palette-output "$_app_palette_tmp" \
        --terminal-output "$_terminal_tmp" \
        --meta-output "$_meta_tmp" \
        --scss-output "$_scss_tmp" \
        --render-templates "$TEMPLATE_DIR" \
        > /dev/null 2>/dev/null && [[ -s "$_json_tmp" && -s "$_palette_tmp" && -s "$_app_palette_tmp" && -s "$_terminal_tmp" && -s "$_meta_tmp" && -s "$_scss_tmp" ]]; then
        generation_ok=true
    else
        echo "[switchwall] Warning: palette generation failed, keeping previous outputs" >&2
        [[ -x "$INIR_ACCEL" ]] || notify-send -a iNiR "Colours not updated" "inir-accel is missing. Run: inir update" 2>/dev/null || true
    fi

    if [[ "$generation_ok" == true && "$force_dark_terminal" == "true" ]]; then
        # A dark terminal is an independent output. Do not overwrite the
        # light shell's iris-seeds ledger or acknowledge its app generation.
        scss_generate_args=()
        for (( i=0; i < ${#generate_colors_material_args[@]}; i++ )); do
            case "${generate_colors_material_args[i]}" in
                --washi-roles|--surface-seed) ((i+=1)) ;;
                *) scss_generate_args+=("${generate_colors_material_args[i]}") ;;
            esac
        done
        for i in "${!scss_generate_args[@]}"; do
            if [[ "${scss_generate_args[$i]}" == "--mode" && $((i + 1)) -lt ${#scss_generate_args[@]} ]]; then
                scss_generate_args[$((i + 1))]="dark"
                break
            fi
        done
        _terminal_force_tmp="$STATE_DIR/user/generated/terminal.json.force.tmp"

        scss_cmd=("$INIR_ACCEL" material-colors "${scss_generate_args[@]}")
        scss_cmd+=(--terminal-output "$_terminal_force_tmp")

        if "${scss_cmd[@]}" > "$_scss_tmp" 2>/dev/null && [[ -s "$_scss_tmp" && -s "$_terminal_force_tmp" ]]; then
            mv -f "$_terminal_force_tmp" "$_terminal_tmp" || generation_ok=false
        else
            generation_ok=false
            echo "[switchwall] Warning: material_colors.scss generation failed, keeping previous SCSS" >&2
            rm -f "$_scss_tmp"
            rm -f "$_terminal_force_tmp"
        fi
    fi

    # Metadata is the commit marker and lands only after the palette and
    # terminal outputs. The loader waits for the exact requested generation.
    if [[ "$generation_ok" == true ]]; then
        if mv -f "$_palette_tmp" "$_palette_out" &&
           mv -f "$_app_palette_tmp" "$_app_palette_out" &&
           mv -f "$_terminal_tmp" "$_terminal_out" &&
           mv -f "$_scss_tmp" "$STATE_DIR/user/generated/material_colors.scss" &&
           mv -f "$_json_tmp" "$_json_out" &&
           mv -f "$_meta_tmp" "$_meta_out"; then
            :
        else
            generation_ok=false
            echo "[switchwall] Could not publish palette outputs" >&2
        fi
    fi
    rm -f "$_json_tmp" "$_palette_tmp" "$_app_palette_tmp" "$_terminal_tmp" "$_meta_tmp" "$_scss_tmp"
    [[ -z "$iris_surface_snapshot" ]] || rm -f "$iris_surface_snapshot"
    exec 199>&-
    [[ "$generation_ok" == true ]] || return 1

    # Generate Vesktop theme if enabled (only when app theming is on)
    if [ "$enable_apps_shell" != "false" ]; then
        if [[ "$cfg_enable_vesktop" != "false" ]]; then
            "$SCRIPT_DIR/system24_palette.sh"
        fi
    fi

    # Note: applycolor.sh is NOT invoked here.  The shell's MaterialThemeLoader
    # watches colors.json and runs applycolor.sh exactly once when the file
    # changes (see services/MaterialThemeLoader.qml — delayedExternalApply).
    # Running it here on top caused 2x app theming per regen and races between
    # the parallel module workers.  CLI standalone use (shell not running) can
    # invoke applycolor.sh manually if app theming is desired.
    deactivate 2>/dev/null || true

    # Pass screen width, height, and wallpaper path to post_process (only when app theming is on)
    if [ "$enable_apps_shell" != "false" ]; then
        read max_width_desired max_height_desired <<< "$(get_max_monitor_resolution)"
        post_process "$max_width_desired" "$max_height_desired" "$imgpath"
    fi
}

read_color_config() {
    _cfg=()
    # Batch-read all config values in one jq call (replaces ~20 individual spawns)
    if [[ -f "$SHELL_CONFIG_FILE" ]]; then
        mapfile -t _cfg < <(jq -r '[
            (.appearance.palette.type | tostring),
            (.appearance.palette.accentColor | tostring),
            (.appearance.theme // "auto"),
            (.background.clock.cookie.aiStyling | tostring),
            (.appearance.wallpaperTheming.useBackdropForColors // false),
            (.panelFamily // "ii"),
            (.waffles.background.backdrop.useMainWallpaper != false),
            (.waffles.background.backdrop.wallpaperPath // ""),
            (.background.backdrop.useMainWallpaper != false),
            (.background.backdrop.wallpaperPath // ""),
            (.appearance.wallpaperTheming.enableAppsAndShell != false),
            (.appearance.wallpaperTheming.enableTerminal != false),
            (.appearance.wallpaperTheming.terminalColorAdjustments.saturation // 0.65),
            (.appearance.wallpaperTheming.terminalColorAdjustments.brightness // 0.60),
            (.appearance.wallpaperTheming.terminalColorAdjustments.harmony // .appearance.wallpaperTheming.terminalGenerationProps.harmony // 0.40),
            (.appearance.wallpaperTheming.terminalColorAdjustments.backgroundBrightness // 0.50),
            (.appearance.wallpaperTheming.colorStrength // 1.0),
            (.appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold // 100),
            (.appearance.wallpaperTheming.terminalGenerationProps.termFgBoost // 0.35),
            (.appearance.softenColors | tostring),
            (.appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode // false),
            (.appearance.wallpaperTheming.enableVesktop != false),
            (.background.hideUpscaleNotification // false),
            (if .appearance.customTheme.darkmode == null then true else .appearance.customTheme.darkmode end),
            (.appearance.wallpaperTheming.autoDarkLightMode // false),
            (.appearance.colorInvert // false),
            (.iris.appearance.scheme // "auto"),
            (.iris.appearance.materialForApps != false),
            (.iris.appearance.accentForApps != false)
        ] | .[]' "$SHELL_CONFIG_FILE" 2>/dev/null)
    fi
    cfg_palette_type="${_cfg[0]:-auto}"
    cfg_accent_color="${_cfg[1]:-}"
    cfg_theme="${_cfg[2]:-auto}"
    cfg_ai_styling="${_cfg[3]:-false}"
    cfg_use_backdrop="${_cfg[4]:-false}"
    cfg_panel_family="${_cfg[5]:-ii}"
    cfg_waffle_backdrop_use_main="${_cfg[6]:-true}"
    cfg_waffle_backdrop_path="${_cfg[7]:-}"
    cfg_ii_backdrop_use_main="${_cfg[8]:-true}"
    cfg_ii_backdrop_path="${_cfg[9]:-}"
    cfg_enable_apps_shell="${_cfg[10]:-true}"
    cfg_enable_terminal="${_cfg[11]:-true}"
    cfg_term_saturation="${_cfg[12]:-0.65}"
    cfg_term_brightness="${_cfg[13]:-0.60}"
    cfg_term_harmony="${_cfg[14]:-0.40}"
    cfg_term_bg_brightness="${_cfg[15]:-0.50}"
    cfg_color_strength="${_cfg[16]:-1.0}"
    cfg_harmonize_threshold="${_cfg[17]:-100}"
    cfg_term_fg_boost="${_cfg[18]:-0.35}"
    cfg_soften_colors="${_cfg[19]:-null}"
    cfg_force_dark_terminal="${_cfg[20]:-false}"
    cfg_enable_vesktop="${_cfg[21]:-true}"
    cfg_hide_upscale="${_cfg[22]:-false}"
    cfg_preferred_darkmode="${_cfg[23]:-true}"
    cfg_auto_dark_light="${_cfg[24]:-false}"
    cfg_color_invert="${_cfg[25]:-false}"
    cfg_iris_scheme="${_cfg[26]:-auto}"
    cfg_iris_material_apps="${_cfg[27]:-true}"
    cfg_iris_accent_apps="${_cfg[28]:-true}"
}

main() {
    imgpath=""
    mode_flag=""
    type_flag=""
    color_flag=""
    color=""
    noswitch_flag=""
    skip_config_write=""
    skip_accent_write=""

    set_accent_color() {
        local color="$1"
        _config_locked_write --arg color "$color" '.appearance.palette.accentColor = $color'
    }

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --mode)
                mode_flag="$2"
                shift 2
                ;;
            --type)
                type_flag="$2"
                shift 2
                ;;
            --color)
                if [[ "$2" =~ ^#?[A-Fa-f0-9]{6}$ ]]; then
                    [[ "$skip_accent_write" != "1" ]] && set_accent_color "$2"
                    color_flag="1"
                    color="$2"
                    shift 2
                elif [[ "$2" == "clear" ]]; then
                    [[ "$skip_accent_write" != "1" ]] && set_accent_color ""
                    shift 2
                else
                    set_accent_color $(hyprpicker --no-fancy)
                    shift
                fi
                ;;
            --image)
                imgpath="$2"
                shift 2
                ;;
            --noswitch)
                noswitch_flag="1"
                skip_config_write="1"
                shift
                ;;
            --skip-config-write)
                skip_config_write="1"
                shift
                ;;
            --skip-accent-write)
                skip_accent_write="1"
                shift
                ;;
            --monitor)
                monitor_name="$2"
                shift 2
                ;;
            --start-workspace)
                start_workspace="$2"
                shift 2
                ;;
            --end-workspace)
                end_workspace="$2"
                shift 2
                ;;
            *)
                if [[ -z "$imgpath" ]]; then
                    imgpath="$1"
                fi
                shift
                ;;
        esac
    done

    # An interactive chooser must not hold the generation lock while the
    # person decides. Only this path needs a preliminary config read.
    if [[ -z "$imgpath" && -z "$color_flag" && -z "$noswitch_flag" ]]; then
        read_color_config
        if [[ "$cfg_theme" == "auto" || ! "$cfg_accent_color" =~ ^#?[A-Fa-f0-9]{6}$ ]]; then
            cd "$(xdg-user-dir PICTURES)/Wallpapers/showcase" 2>/dev/null || cd "$(xdg-user-dir PICTURES)/Wallpapers" 2>/dev/null || cd "$(xdg-user-dir PICTURES)" || return 1
            imgpath="$(kdialog --getopenfilename . --title 'Choose wallpaper')"
            [[ -n "$imgpath" ]] || return 0
        fi
    fi

    # Serialize the input snapshot as well as publication. A job waiting
    # behind another generation must not use settings read before the wait.
    mkdir -p "$STATE_DIR/user/generated"
    exec 199>"$STATE_DIR/user/generated/palette-generation.lock"
    flock -w 30 199 || { echo "[switchwall.sh] palette lock timeout" >&2; exec 199>&-; return 1; }
    read_color_config

    # If type_flag is not set, get it from config
    if [[ -z "$type_flag" ]]; then
        type_flag="$cfg_palette_type"
    fi

    # If accentColor is set in config, use it for static themes only.
    # For auto themes, colors must come from the wallpaper — a stale accentColor
    # from a previous static-theme variant would override wallpaper extraction.
    if [[ -z "$color_flag" ]]; then
        if [[ "$cfg_theme" != "auto" ]]; then
            if [[ "$cfg_accent_color" =~ ^#?[A-Fa-f0-9]{6}$ ]]; then
                color_flag="1"
                color="$cfg_accent_color"
            fi
        fi
    fi

    # Validate type_flag (allow 'auto' as well)
    allowed_types=(scheme-content scheme-expressive scheme-fidelity scheme-fruit-salad scheme-monochrome scheme-neutral scheme-rainbow scheme-tonal-spot scheme-vibrant auto)
    valid_type=0
    for t in "${allowed_types[@]}"; do
        if [[ "$type_flag" == "$t" ]]; then
            valid_type=1
            break
        fi
    done
    if [[ $valid_type -eq 0 ]]; then
        echo "[switchwall.sh] Warning: Invalid type '$type_flag', defaulting to 'auto'" >&2
        type_flag="auto"
    fi

    # --noswitch should regenerate from the current effective theming source.
    # If no explicit image was passed, force resolution now so family-specific
    # wallpapers (e.g. waffle.background.wallpaperPath) are honored.
    if [[ -z "$imgpath" && -n "$noswitch_flag" && -z "$color_flag" ]]; then
        imgpath="$(resolve_effective_theming_wallpaper)"
    fi

    # type_flag "auto" is passed directly to generate_colors_material.py which
    # auto-detects the scheme from the already-loaded resized image. This avoids
    # a separate Python+cv2 process (~600ms on high-res images).

    switch "$imgpath" "$mode_flag" "$type_flag" "$color_flag" "$color" "$skip_config_write" "$noswitch_flag"
}

main "$@"
