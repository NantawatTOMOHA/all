ProjectALife = ProjectALife or {}

local Data = {
    settings = {
        releaseMs = 2500,
        changeGapMs = 8000,
        transitionGapMs = 600,
        hipTiles = 4,
        farTiles = 10,
        fidgetMinMs = 20000,
        fidgetSpanMs = 20000,
        fidgetBusyMs = 5200,
        stepGapMs = 250,
        fps = 30,
        useUpper = false,
    },
    styles = { canted = true, lowready = true, highready = true, gangster = true, relaxed = true },
    weights = {
        military = { rifle = { { "canted", 60 }, { "lowready", 40 } }, handgun = { { "lowready", 100 } } },
        police = { rifle = { { "lowready", 100 } }, handgun = { { "lowready", 100 } } },
        raider = { rifle = { { "lowready", 30 }, { "normal", 70 } }, handgun = { { "gangster", 50 }, { "relaxed", 50 } } },
        survivor = { rifle = { { "normal", 100 } }, handgun = { { "normal", 100 } } },
        default = { rifle = { { "lowready", 20 }, { "normal", 80 } }, handgun = { { "relaxed", 20 }, { "normal", 80 } } },
    },
    words = {
        low = { "base", "listen", "settle", "tucked", "watch" },
        canted = { "base", "braced", "quick", "tucked", "watch" },
        cover = { "base", "low", "scan", "tight", "wallbrace" },
        loose = { "base", "drifter", "listening", "restless", "watchful" },
    },
    base = {
        ready_rifle = { kind = "ready", class = "rifle" },
        ready_handgun = { kind = "ready", class = "handgun" },
        combat_rifle = { kind = "shot", class = "rifle" },
        combat_handgun = { kind = "shot", class = "handgun" },
        reload_rifle = { kind = "reload", class = "rifle" },
        reload_handgun = { kind = "reload", class = "handgun" },
        draw_holster = { kind = "draw", class = "handgun" },
        draw_belt_right = { kind = "draw", class = "handgun" },
        draw_belt_left = { kind = "draw", class = "handgun" },
    },
    kindRow = { ready = "anim4_hold", shot = "anim4_hold", trans = "anim4_hold", fidget = "anim4_hold",
        reload = "anim4_weapon", draw = "anim4_weapon", holster = "anim4_weapon" },
    aim = {
        rifle = { canted = "a4_canted_hold", highready = "a4_highready_rifle" },
        handgun = { gangster = "a4_1haim_gangster_hold", relaxed = "a4_1haim_onehand_hold", highready = "a4_highready_handgun" },
    },
    shot = {
        rifle = { canted = "a4_canted_shot" },
        handgun = {
            gangster = { far = "a4_1haim_gangster_shot", a = "a4_pistol_recoil_gangster_a", b = "a4_pistol_recoil_gangster_b" },
            relaxed = { far = "a4_1haim_onehand_shot", a = "a4_pistol_recoil_onehand_a", b = "a4_pistol_recoil_onehand_b" },
        },
        hip = "a4_loose_shot_hip",
        run = { a = "a4_loose_shot_runa", b = "a4_loose_shot_runb" },
    },
    trans = {
        rifle = { lower = "a4_aim_transition_rifle_%s_%s", upper = "a4_aim_transition_rifle_%s_upper" },
        canted = { raise = "a4_canted_raise", lower = "a4_canted_lower", lowerMove = "a4_aim_transition_canted_%s_%s",
            upper = "a4_aim_transition_canted_%s_upper" },
        handgun = { raise = "a4_aim_transition_handgun_raise_%s", lower = "a4_aim_transition_handgun_lower_%s" },
    },
    reload = {
        rifle = { cover = "a4_reload_riflecover_%s_full", low = "a4_reload_riflelow_%s_full" },
        handgun = { cover = "a4_reload_handguncover_%s_full", low = "a4_reload_handgunlow_%s_full",
            plain = "a4_reload_plain_%s_upper", sideways = "a4_reload_sideways_%s_upper" },
    },
    draw = {
        walk = "a4_draw_walk_%s_%s",
        cover = "a4_draw_cover_%s_full",
        waist = "a4_draw_waist_%s_upper",
        sideways = "a4_draw_sideways_%s_upper",
        attach = { walk = 6.72, cover = 5.88, waist = 9, sideways = 9 },
    },
    holster = "a4_holster_walk_%s",
    fidget = {
        a = "a4_lowready_fidget_regrip",
        b = "a4_lowready_fidget_roll",
        c = "a4_lowready_fidget_shift",
    },
    twins = { "a4_twin_transition_rifle_to_handgun", "a4_twin_draw_rifle_sling_walk" },
}
ProjectALife.HoldStyleData = Data

return Data
