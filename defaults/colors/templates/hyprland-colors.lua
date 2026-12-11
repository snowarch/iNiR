-- Written by iNiR from the theme on every colour change; edits here are lost. Your own: config.d/90-user-extra.lua.
hl.config({
    general = { col = { active_border = "${primary_ff}", inactive_border = "${outline_variant_ff}" } },
    group = {
        col = {
            border_active = "${primary_ff}", border_inactive = "${outline_variant_ff}",
            border_locked_active = "${tertiary_ff}", border_locked_inactive = "${outline_variant_ff}",
        },
        groupbar = {
            col = {
                active = "${primary_ff}", inactive = "${surface_container_highest_ff}",
                locked_active = "${tertiary_ff}", locked_inactive = "${surface_container_highest_ff}",
            },
            text_color = "${on_primary_ff}", text_color_inactive = "${on_surface_ff}",
        },
    },
    misc = { background_color = "${surface_ff}" },
})
