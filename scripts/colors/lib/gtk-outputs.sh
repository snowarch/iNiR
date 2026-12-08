# GTK output ownership: the writer records its successful CSS generation
# separately from applycolor's input stamp. Never hash generated CSS into
# the input fingerprint (that would invalidate it on every write).
gtk_css_digest() {
    local css3="$XDG_CONFIG_HOME/gtk-3.0/gtk.css" css4="$XDG_CONFIG_HOME/gtk-4.0/gtk.css"
    [[ -f "$css3" && ! -L "$css3" && -f "$css4" && ! -L "$css4" ]] || return 1
    sha256sum "$css3" "$css4"
}

gtk_obsolete_module() {
    grep -Eq '^[[:space:]]*gtk-modules[[:space:]]*=[[:space:]]*([^:]*:)*[[:space:]]*colorreload-gtk-module[[:space:]]*(:|$)' "$1"
}

gtk_outputs_current() {
    local stamp="$XDG_STATE_HOME/quickshell/user/generated/gtk.outputs" actual settings
    actual="$(gtk_css_digest)" || return 1
    [[ -f "$stamp" && "$(cat "$stamp")" == "$actual" ]] || return 1
    for settings in "$XDG_CONFIG_HOME"/gtk-{3,4}.0/settings.ini; do
        [[ -f "$settings" ]] && grep -Eq '^\[Settings\][[:space:]]*$' "$settings" || return 1
        if gtk_obsolete_module "$settings"; then return 1; fi
    done
}

gtk_outputs_record() {
    local stamp="$XDG_STATE_HOME/quickshell/user/generated/gtk.outputs" actual temp
    actual="$(gtk_css_digest)" || return 1
    temp="$(mktemp "${stamp}.XXXXXX")" || return 1
    if ! printf '%s\n' "$actual" > "$temp" || ! mv -fT "$temp" "$stamp"; then
        rm -f "$temp"
        return 1
    fi
}
