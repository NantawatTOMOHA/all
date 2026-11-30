ProjectALife = ProjectALife or {}

local Data = {
    settings = {
        classifyMs = 750,
        enterMs = 400,
        holdMinMs = 2200,
        holdSpanMs = 2200,
        coolMinMs = 1800,
        coolSpanMs = 2400,
        rePeekMs = 1500,
        upMinMs = 1400,
        upSpanMs = 1200,
        shotsPerPeek = 2,
        duckCooldownMs = 2500,
        clearMs = 600,
        blindWindowMs = 6000,
        blindScatterTiles = 1.2,
        minTiles = 3,
        cornerMinTiles = 6,
        cornerOnRetreat = false,
        maxTiles = 40,
        pinReleaseMs = 1200,
        pinHoldMs = 600,
        diveNearMisses = 3,
        diveWindowMs = 6000,
        diveMaxTiles = 5,
        diveAtFraction = 0.55,
        diveTolerance = 0.35,
        diveCooldownMs = 12000,
        hideMs = 4000,
        shuffleStopMs = 500,
        shuffleMaxMs = 2500,
        stepGapMs = 120,
    },
    classes = { "rifle", "handgun" },
    sides = { "left", "right" },
    steps = { "enter", "hold", "shot", "exit" },
    look = {
        glanceLeft = "a4_glance_left",
        glanceRight = "a4_glance_right",
        rifleGlanceLeft = "a4_rifle_glance_left",
        rifleGlanceRight = "a4_rifle_glance_right",
        noiseLeft = "a4_noise_snap_left",
        noiseRight = "a4_noise_snap_right",
        scanUp = "a4_scan_up_unarmed",
        earRaise = "a4_ear_listen_raise",
        earListen = "a4_ear_listen_listen",
        earLower = "a4_ear_listen_lower",
        cornerLeft = "a4_cornerlook_%s_left",
        cornerRight = "a4_cornerlook_%s_right",
    },
    unarmed = {
        diveCrouch = "a4_cover_unarmed_dive_crouch",
        dive = "a4_cover_unarmed_dive_dive",
        land = "a4_cover_unarmed_dive_land",
        enter = "a4_cover_unarmed_crouch_enter",
        idle = "a4_cover_unarmed_crouch_idle",
        exit = "a4_cover_unarmed_crouch_exit",
    },
}
ProjectALife.CoverAnimData = Data

function Data.build(cls)
    local c = cls
    local out = {
        base = { enter = "a4_cover_" .. c .. "_enter", hold = "a4_cover_" .. c .. "_idle", exit = "a4_cover_" .. c .. "_exit" },
        peek = { open = "a4_peek_" .. c .. "_rise", mid = "a4_peek_" .. c .. "_aim", shot = "a4_peek_" .. c .. "_shot",
            close = "a4_peek_" .. c .. "_drop" },
        blind = { open = "a4_blind_" .. c .. "_enter", mid = "a4_blind_" .. c .. "_hold", shot = "a4_blind_" .. c .. "_shot",
            close = "a4_blind_" .. c .. "_exit" },
        fence = { enter = "a4_fence_" .. c .. "_enter", hold = "a4_fence_" .. c .. "_hold", shot = "a4_fence_" .. c .. "_shot",
            exit = "a4_fence_" .. c .. "_exit" },
        high = { enter = "a4_high_wall_" .. c .. "_enter", hold = "a4_high_wall_" .. c .. "_hold",
            exit = "a4_high_wall_" .. c .. "_exit" },
        duck = { fromHold = "a4_cover_duck_" .. c .. "_fromhold", fromPeek = "a4_cover_duck_" .. c .. "_frompeek",
            hold = "a4_cover_duck_" .. c .. "_hold", recover = "a4_cover_duck_" .. c .. "_recover" },
        suppressed = { enter = "a4_suppressed_crouch_" .. c .. "_enter", hold = "a4_suppressed_crouch_" .. c .. "_hold",
            exit = "a4_suppressed_crouch_" .. c .. "_exit" },
        shuffle = { left = "a4_cover_shuffle_" .. c .. "_left", right = "a4_cover_shuffle_" .. c .. "_right" },
        corner = { crouch = {}, stand = {} },
    }
    for _, side in ipairs(Data.sides) do
        local crouch, stand = {}, {}
        for _, step in ipairs(Data.steps) do
            crouch[step] = "a4_corner_" .. c .. "_" .. side .. "_" .. step
            stand[step] = "a4_stand_corner_" .. c .. "_" .. side .. "_" .. step
        end
        out.corner.crouch[side] = { open = crouch.enter, mid = crouch.hold, shot = crouch.shot, close = crouch.exit }
        out.corner.stand[side] = { open = stand.enter, mid = stand.hold, shot = stand.shot, close = stand.exit }
    end
    return out
end

Data.ids = {}
for _, cls in ipairs(Data.classes) do Data.ids[cls] = Data.build(cls) end

return Data
