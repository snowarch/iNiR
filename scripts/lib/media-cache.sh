# Source and output identity for derived video files. Never use the cache
# creation time: a replacement source may have an older modification time.
# Numeric identities are shared with the Rust batch validator; retain
# nanoseconds without relying on locale or timezone-specific date strings.
media_source_stamp() {
    local data core modified changed
    data=$(LC_ALL=C stat -Lc '%d:%i:%s:%Y:%Z|%y|%z' -- "$1") || return 1
    IFS='|' read -r core modified changed <<< "$data"
    modified=${modified#*.}; changed=${changed#*.}
    printf '%s:%s:%s\n' "$core" "${modified%% *}" "${changed%% *}"
}

media_output_stamp() {
    local data core modified
    data=$(LC_ALL=C stat -c '%d:%i:%s:%Y|%y' -- "$1") || return 1
    IFS='|' read -r core modified <<< "$data"
    modified=${modified#*.}
    printf '%s:%s\n' "$core" "${modified%% *}"
}

media_cache_current() {
    local out=$1 source_stamp=$2 recipe=$3 output_stamp recorded
    [[ -s "$out" && -f "$out.inir-cache" ]] || return 1
    output_stamp=$(media_output_stamp "$out") || return 1
    recorded=$(<"$out.inir-cache")
    [[ "$recorded" == "$recipe"$'\n'"$source_stamp"$'\n'"$output_stamp" ]]
}

# The identity of the temporary output survives rename (unlike ctime).
# Concurrent writers can leave a mismatched record, never a valid record
# for another writer's pixels. Only complete files are published.
media_cache_publish() {
    local src=$1 out=$2 tmp=$3 stamp=$4 recipe=$5 output_stamp record
    [[ -s "$tmp" && "$(media_source_stamp "$src")" == "$stamp" ]] || return 1
    output_stamp=$(media_output_stamp "$tmp") || return 1
    record="$tmp.inir-cache"
    printf '%s\n%s\n%s\n' "$recipe" "$stamp" "$output_stamp" > "$record" || return 1
    mv -Tf -- "$tmp" "$out" && mv -Tf -- "$record" "$out.inir-cache"
}
