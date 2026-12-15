require "WolfBond/WolfBond_DialogueExtension"
-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.PairedDialogue = WolfBond.PairedDialogue or {
    loaded = true,
    version = "r14p15-v1.1.24-dialogue-priority",
    queue = {},
    scenes = {},
    tick = 0
}
WolfBond.PairedDialogue.version = "r14p15-v1.1.24-dialogue-priority"

-- v1.1.19 targeted diagnostics: the global TDDUP QuietConsole wrapper suppresses
-- routine messages beginning with TDDUP/WolfBond.  This had hidden *all* of the
-- v1.1.18 route/queue/draw/probe evidence, including successful draws.  Report
-- bounded, high-value diagnostics through the original print only; never turn
-- global console suppression off or spam one message per frame.
local function floatTrace(stage, detail, limit)
    local pd = WolfBond and WolfBond.PairedDialogue or nil
    if not pd then return end
    pd._floatTraceCount = pd._floatTraceCount or {}
    local count = tonumber(pd._floatTraceCount[stage]) or 0
    if count >= (tonumber(limit) or 10) then return end
    pd._floatTraceCount[stage] = count + 1
    local original = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
    original("[TDDUP FloatUI v1.1.21] " .. tostring(stage) .. " " .. tostring(detail or ""))
end

floatTrace("LOAD", "pairedDialogueModule=true quietConsoleBypass=true", 1)


-- HF67G3M51P2: a suspended passive spouse is intentionally not simulated as
-- present for ambient relationship chatter.  This blocks queued/direct paired
-- dialogue at the central surface rather than trying to patch individual
-- chatter packs.  Manual Follow/Guard states are unaffected because they are
-- never passive-order suspended.
function WolfBond.PairedDialogue.isPassiveOrderSpeechSuspended()
    local core = TDDUPCompanionCore
    if not core then return false end

    local state = core.state
    if state and state.passiveOrderSuspended == true then return true end

    local npc = state and state.npc or nil
    if npc and type(core.IsPassiveOrderSuspended) == "function" then
        local ok, value = pcall(function()
            return core.IsPassiveOrderSuspended(npc)
        end)
        if ok and value == true then return true end
    end

    return false
end

local function TDDUP_M51P2_ClearPassiveDialogueQueues()
    WolfBond.PairedDialogue.queue = {}
    WolfBond.PairedDialogue.directQueue = {}
    WolfBond.PairedDialogue.overhead = {}
    WolfBond.PairedDialogue.subtitles = {}
    WolfBond.PairedDialogue.directLeaseUntilTick = 0
    WolfBond.PairedDialogue.dialogueLeaseOwner = nil
    WolfBond.PairedDialogue.dialogueLeaseUntilTick = 0
end

WolfBond.Config = WolfBond.Config or {}
WolfBond.Config.pairedDialogueDebug = WolfBond.Config.pairedDialogueDebug == true
WolfBond.Config.pairedDialogueEnabled = WolfBond.Config.pairedDialogueEnabled ~= false
WolfBond.Config.pairedDialogueTimingMode = tostring(WolfBond.Config.pairedDialogueTimingMode or "fixed")
WolfBond.Config.pairedDialogueTimingScale = tonumber(WolfBond.Config.pairedDialogueTimingScale) or 1.0
WolfBond.Config.pairedDialogueLineSpacingTicks = tonumber(WolfBond.Config.pairedDialogueLineSpacingTicks) or 360
WolfBond.Config.pairedDialogueInitialDelayTicks = tonumber(WolfBond.Config.pairedDialogueInitialDelayTicks) or 70
WolfBond.Config.pairedDialogueSceneCompleteDelayTicks = tonumber(WolfBond.Config.pairedDialogueSceneCompleteDelayTicks) or 160
WolfBond.Config.pairedDialogueDirectLineGapTicks = tonumber(WolfBond.Config.pairedDialogueDirectLineGapTicks) or 260
WolfBond.Config.pairedDialogueDirectLineMinTicks = tonumber(WolfBond.Config.pairedDialogueDirectLineMinTicks) or 300
WolfBond.Config.pairedDialogueDirectLineMaxTicks = tonumber(WolfBond.Config.pairedDialogueDirectLineMaxTicks) or 480
WolfBond.Config.pairedDialogueMaxLineDelayTicks = tonumber(WolfBond.Config.pairedDialogueMaxLineDelayTicks) or 420
WolfBond.Config.pairedDialogueGlobalSpeechGapTicks = tonumber(WolfBond.Config.pairedDialogueGlobalSpeechGapTicks) or 300
WolfBond.Config.pairedDialogueUrgentPriority = tonumber(WolfBond.Config.pairedDialogueUrgentPriority) or 100
WolfBond.Config.pairedDialogueInactiveDisplayMode = tostring(WolfBond.Config.pairedDialogueInactiveDisplayMode or "custom") -- custom, say, halo, say_then_halo
WolfBond.Config.pairedDialogueUseHaloForInactiveSpouse = false
WolfBond.Config.pairedDialogueCustomOverheadTicks = tonumber(WolfBond.Config.pairedDialogueCustomOverheadTicks) or 210
WolfBond.Config.pairedDialogueCustomOverheadYOffset = tonumber(WolfBond.Config.pairedDialogueCustomOverheadYOffset) or 154
WolfBond.Config.pairedDialogueCustomOverheadDebug = WolfBond.Config.pairedDialogueCustomOverheadDebug == true
WolfBond.Config.pairedDialogueCustomOverheadLineGap = tonumber(WolfBond.Config.pairedDialogueCustomOverheadLineGap) or 22
WolfBond.Config.pairedDialogueCustomOverheadMaxStack = tonumber(WolfBond.Config.pairedDialogueCustomOverheadMaxStack) or 3
WolfBond.Config.pairedDialogueCustomOverheadStackMode = tostring(WolfBond.Config.pairedDialogueCustomOverheadStackMode or "stack") -- stack, replace
WolfBond.Config.pairedDialogueCustomOverheadRefreshActor = WolfBond.Config.pairedDialogueCustomOverheadRefreshActor ~= false
WolfBond.Config.pairedDialogueCustomOverheadUseLastGoodScreen = WolfBond.Config.pairedDialogueCustomOverheadUseLastGoodScreen ~= false
WolfBond.Config.pairedDialogueCustomOverheadSnapPixels = tonumber(WolfBond.Config.pairedDialogueCustomOverheadSnapPixels) or 0
WolfBond.Config.pairedDialogueFloatingEmotionStyle = WolfBond.Config.pairedDialogueFloatingEmotionStyle ~= false
WolfBond.Config.pairedDialogueFloatingEmotionFont = WolfBond.Config.pairedDialogueFloatingEmotionFont ~= false
WolfBond.Config.pairedDialogueFloatingEmotionOutline = WolfBond.Config.pairedDialogueFloatingEmotionOutline ~= false
WolfBond.Config.pairedDialogueFloatingForceBlackOutline = WolfBond.Config.pairedDialogueFloatingForceBlackOutline ~= false
WolfBond.Config.pairedDialogueFloatingNameTint = WolfBond.Config.pairedDialogueFloatingNameTint ~= false
WolfBond.Config.pairedDialogueUseCustomForActive = WolfBond.Config.pairedDialogueUseCustomForActive ~= false
WolfBond.Config.pairedDialogueShowSpeakerName = WolfBond.Config.pairedDialogueShowSpeakerName ~= false
WolfBond.Config.pairedDialogueRoleScreenOffset = tonumber(WolfBond.Config.pairedDialogueRoleScreenOffset) or 0
WolfBond.Config.pairedDialogueAnchorDebug = WolfBond.Config.pairedDialogueAnchorDebug == true
WolfBond.Config.pairedDialogueRoleColorA = WolfBond.Config.pairedDialogueRoleColorA or { r = 1.00, g = 0.74, b = 0.32 }
WolfBond.Config.pairedDialogueRoleColorB = WolfBond.Config.pairedDialogueRoleColorB or { r = 0.32, g = 0.64, b = 1.00 }
WolfBond.Config.pairedDialogueRoleColorChild = WolfBond.Config.pairedDialogueRoleColorChild or { r = 0.56, g = 0.86, b = 0.58 }
WolfBond.Config.pairedDialogueDisplayMode = tostring(WolfBond.Config.pairedDialogueDisplayMode or "subtitle") -- subtitle, portrait, floating/custom overhead, say, halo
WolfBond.Config.pairedDialogueSubtitleTicks = tonumber(WolfBond.Config.pairedDialogueSubtitleTicks) or 48 -- v26e: fast clear; approx 3-4 real seconds on B42 UI update rate
WolfBond.Config.pairedDialogueSubtitleYOffset = tonumber(WolfBond.Config.pairedDialogueSubtitleYOffset) or 230
WolfBond.Config.pairedDialogueSubtitleMaxWidth = tonumber(WolfBond.Config.pairedDialogueSubtitleMaxWidth) or 1500
WolfBond.Config.pairedDialogueSubtitleDebug = WolfBond.Config.pairedDialogueSubtitleDebug == true
WolfBond.Config.subtitlePanelFadeTicks = tonumber(WolfBond.Config.subtitlePanelFadeTicks) or 12 -- v26e: short fade window so old lines do not linger
WolfBond.Config.subtitlePanelEnabled = WolfBond.Config.subtitlePanelEnabled ~= false
WolfBond.Config.subtitlePanelAlpha = tonumber(WolfBond.Config.subtitlePanelAlpha) or 0.58
WolfBond.Config.subtitlePanelBorderAlpha = tonumber(WolfBond.Config.subtitlePanelBorderAlpha) or 0.78
WolfBond.Config.subtitlePanelWidth = tonumber(WolfBond.Config.subtitlePanelWidth) or 980
WolfBond.Config.subtitlePanelBottomOffset = tonumber(WolfBond.Config.subtitlePanelBottomOffset) or 170
WolfBond.Config.subtitlePanelPadding = tonumber(WolfBond.Config.subtitlePanelPadding) or 16
WolfBond.Config.subtitlePanelLineGap = tonumber(WolfBond.Config.subtitlePanelLineGap) or 6
WolfBond.Config.subtitlePanelSpeakerGap = tonumber(WolfBond.Config.subtitlePanelSpeakerGap) or 2
WolfBond.Config.subtitleSize = tostring(WolfBond.Config.subtitleSize or "large") -- normal, large, extraLarge
WolfBond.Config.subtitlePanelShowBackground = WolfBond.Config.subtitlePanelShowBackground ~= false
WolfBond.Config.subtitlePanelEmotionBackground = WolfBond.Config.subtitlePanelEmotionBackground ~= false
WolfBond.Config.subtitlePanelEmotionBackgroundStrength = tonumber(WolfBond.Config.subtitlePanelEmotionBackgroundStrength) or 1.0
WolfBond.Config.subtitlePanelMaxVisibleLines = 1 -- R14P4: one visible speech line; prevents subtitle overlap
WolfBond.Config.pairedDialoguePortraitTicks = tonumber(WolfBond.Config.pairedDialoguePortraitTicks) or 150
WolfBond.Config.pairedDialoguePortraitFadeTicks = tonumber(WolfBond.Config.pairedDialoguePortraitFadeTicks) or 40
WolfBond.Config.pairedDialoguePortraitWidth = tonumber(WolfBond.Config.pairedDialoguePortraitWidth) or 676
WolfBond.Config.pairedDialoguePortraitHeight = tonumber(WolfBond.Config.pairedDialoguePortraitHeight) or 146
WolfBond.Config.pairedDialoguePortraitTextScale = tonumber(WolfBond.Config.pairedDialoguePortraitTextScale) or 1.0
WolfBond.Config.pairedDialoguePortraitFaceWidth = tonumber(WolfBond.Config.pairedDialoguePortraitFaceWidth) or 64
WolfBond.Config.pairedDialoguePortraitImages = WolfBond.Config.pairedDialoguePortraitImages ~= false
WolfBond.Config.pairedDialoguePortraitGearVisible = WolfBond.Config.pairedDialoguePortraitGearVisible ~= false
WolfBond.Config.pairedDialogueFloatingGearVisible = true
WolfBond.Config.pairedDialogueProximityGuard = WolfBond.Config.pairedDialogueProximityGuard ~= false
WolfBond.Config.pairedDialogueMaxSceneDistance = math.min(
    tonumber(WolfBond.Config.pairedDialogueMaxSceneDistance) or 6.0,
    6.0
)
WolfBond.Config.pairedDialogueCrossBoundaryDistance = math.min(
    tonumber(WolfBond.Config.pairedDialogueCrossBoundaryDistance) or 2.5,
    2.5
)

local resolveDialogueDisplayMode

local function readEarlySavedDialogueMode()
    if WolfBond.__DialogueDisplayEarlyMode ~= nil then return WolfBond.__DialogueDisplayEarlyMode end
    WolfBond.__DialogueDisplayEarlyMode = false
    if not getFileReader then return false end

    local function clean(line)
        local s = string.lower(tostring(line or ""))
        s = string.gsub(s, "%s+", "")
        s = string.gsub(s, '"', "")
        s = string.gsub(s, "'", "")
        return s
    end

    local function idRank(id)
        id = tostring(id or "")
        if id == "MarriageCompanion" then return 4 end
        if id == "TDDUP" or id == "TillDeathDoUsPart" then return 3 end
        if id == "TDDUPMarriageCompanion" then return 2 end
        if id == "WolfBond" then return 1 end
        return 0
    end

    local function selectedMode(value)
        value = tonumber(tostring(value or ""):match("^(%d+)")) or 2
        -- v1.1.11: current three-choice ordering:
        -- 1 = Floating text, 2 = Subtitle box, 3 = Portrait chat.
        if value == 1 then return "floating" end
        if value == 2 then return "subtitle" end
        if value == 3 then return "portrait" end
        return "subtitle"
    end

    local function lineMode(line)
        local bestMode = nil
        local bestRank = -1
        local raw = tostring(line or "")
        for id, selected in string.gmatch(raw, "combobox|([^|]+)|DialogueDisplayMode|([^|%s]+)") do
            local rank = idRank(id)
            local mode = selectedMode(selected)
            if mode and rank > 0 and rank >= bestRank then
                bestMode = mode
                bestRank = rank
            end
        end
        if bestMode then return bestMode, bestRank end

        local s = clean(line)
        if not string.find(s, "dialoguedisplaymode", 1, true) then return nil end
        if string.find(s, "portrait", 1, true)
            or string.find(s, "facechat", 1, true)
            or string.find(s, "selected=3", 1, true)
            or string.find(s, "value=3", 1, true)
            or string.find(s, "|3", 1, true) then
            return "portrait", 0
        end
        if string.find(s, "subtitle", 1, true)
            or string.find(s, "chatterbox", 1, true)
            or string.find(s, "selected=2", 1, true)
            or string.find(s, "value=2", 1, true)
            or string.find(s, "|2", 1, true) then
            return "subtitle", 0
        end
        if string.find(s, "floating", 1, true)
            or string.find(s, "float", 1, true)
            or string.find(s, "overhead", 1, true)
            or string.find(s, "selected=1", 1, true)
            or string.find(s, "value=1", 1, true)
            or string.find(s, "|1", 1, true) then
            return "floating", 0
        end
        if string.find(s, "=3", 1, true) then return "portrait", 0 end
        if string.find(s, "=2", 1, true) then return "subtitle", 0 end
        if string.find(s, "=1", 1, true) then return "floating", 0 end
        return nil
    end

    local filenames = { "ModOptions.ini", "modOptions.ini", "modoptions.ini" }
    local bestMode = nil
    local bestRank = -1
    for _, filename in ipairs(filenames) do
        local reader = nil
        local okOpen = pcall(function() reader = getFileReader(filename, true) end)
        if okOpen and reader then
            while true do
                local line = nil
                local okRead = pcall(function() line = reader:readLine() end)
                if not okRead or line == nil then break end
                local mode, rank = lineMode(line)
                rank = tonumber(rank) or 0
                if mode and rank >= bestRank then
                    bestMode = mode
                    bestRank = rank
                end
            end
            pcall(function() reader:close() end)
        end
    end
    if bestMode then
        WolfBond.__DialogueDisplayEarlyMode = bestMode
    end

    return WolfBond.__DialogueDisplayEarlyMode
end

local __earlyDialogueMode = readEarlySavedDialogueMode()
if __earlyDialogueMode == "floating" then
    WolfBond.Config.pairedDialogueDisplayMode = "floating"
    WolfBond.Config.pairedDialogueInactiveDisplayMode = "custom"
    WolfBond.Config.pairedDialogueUseCustomForActive = false
    WolfBond.Config.subtitlePanelEnabled = false
elseif __earlyDialogueMode == "portrait" then
    WolfBond.Config.pairedDialogueDisplayMode = "portrait"
    WolfBond.Config.pairedDialogueInactiveDisplayMode = "custom"
    WolfBond.Config.pairedDialogueUseCustomForActive = false
    WolfBond.Config.subtitlePanelEnabled = false
elseif __earlyDialogueMode == "subtitle" then
    WolfBond.Config.pairedDialogueDisplayMode = "subtitle"
    WolfBond.Config.pairedDialogueInactiveDisplayMode = "custom"
    WolfBond.Config.pairedDialogueUseCustomForActive = false
    WolfBond.Config.subtitlePanelEnabled = true
end

require "WolfBond/WolfBond_State"
require "WolfBond/WolfBond_AddressBook"
require "WolfBond/WolfBond_BondIdentity"

local MEMORY_KEY = "WolfBond_DialogueMemory"

local function nowHours()
    return WolfBond.nowHours and WolfBond.nowHours() or 0
end

local function getMemory()
    local data = nil
    if ModData and ModData.getOrCreate then
        local ok, result = pcall(function() return ModData.getOrCreate(MEMORY_KEY) end)
        if ok and type(result) == "table" then data = result end
    end
    if not data then
        WolfBond.__DialogueMemoryFallback = WolfBond.__DialogueMemoryFallback or {}
        data = WolfBond.__DialogueMemoryFallback
    end

    data.version = WolfBond.PairedDialogue.version
    data.playedOnceScenes = data.playedOnceScenes or {}
    data.lastSceneAt = data.lastSceneAt or {}
    data.lastIdeaAt = data.lastIdeaAt or {}
    data.recentLineIds = data.recentLineIds or {}
    return data
end

local function transmitMemory()
    if ModData and ModData.transmit then
        pcall(function() ModData.transmit(MEMORY_KEY) end)
    end
end

local function debugPrint(msg)
    if WolfBond.Config.pairedDialogueDebug == true then
        print("WolfBond_PairedDialogue: " .. tostring(msg))
    end
end

local function clamp01(v)
    v = tonumber(v) or 0
    if v < 0 then return 0 end
    if v > 1 then return 1 end
    return v
end

local function normalizeRoleAlias(role)
    if role == nil or role == "" then return nil end
    local r = tostring(role)
    local lower = string.lower(r)
    -- v28fv: "spouse" and readable relationship aliases must resolve to the
    -- bonded partner body, not the active player. Older code only recognized
    -- spouseB/partner, so diagnostics and one-off spouse chatter could default
    -- to spouseA and float over the player.
    if r == "spouseB" or r == "B" or lower == "partner" or lower == "spouse"
        or lower == "wife" or lower == "husband" or lower == "companion"
        or lower == "bondedpartner" or lower == "bonded_partner" then
        return "spouseB"
    end
    if r == "spouseA" or r == "A" or lower == "self" or lower == "player" or lower == "you" then
        return "spouseA"
    end
    return r
end

local function getRoleColor(role)
    local r = normalizeRoleAlias(role) or "spouseA"
    local c
    if r == "child" then
        c = WolfBond.Config.pairedDialogueRoleColorChild or { r = 0.56, g = 0.86, b = 0.58 }
    elseif r == "spouseB" then
        c = WolfBond.Config.pairedDialogueRoleColorB or { r = 0.32, g = 0.64, b = 1.00 }
    else
        c = WolfBond.Config.pairedDialogueRoleColorA or { r = 1.00, g = 0.74, b = 0.32 }
    end
    return {
        r = clamp01(c.r),
        g = clamp01(c.g),
        b = clamp01(c.b)
    }
end

local function detectFloatingEmotion(text, role)
    local line = string.lower(tostring(text or ""))
    if string.find(line, "whisper", 1, true) or string.find(line, "quiet", 1, true) or string.find(line, "shh", 1, true) then
        return "whisper"
    end
    if string.find(line, "love", 1, true) or string.find(line, "missed you", 1, true)
        or string.find(line, "together", 1, true) or string.find(line, "death do us part", 1, true)
        or string.find(line, "kiss", 1, true) or string.find(line, "dear", 1, true) then
        return "affection"
    end
    if string.find(line, "scared", 1, true) or string.find(line, "afraid", 1, true)
        or string.find(line, "panic", 1, true) or string.find(line, "worried", 1, true)
        or string.find(line, "careful", 1, true) or string.find(line, "heard something", 1, true) then
        return "anxious"
    end
    if string.find(line, "hurt", 1, true) or string.find(line, "pain", 1, true)
        or string.find(line, "bleeding", 1, true) or string.find(line, "tired", 1, true)
        or string.find(line, "sad", 1, true) then
        return "sad"
    end
    if string.find(line, "!", 1, true) or string.find(line, "run", 1, true)
        or string.find(line, "zombie", 1, true) or string.find(line, "behind you", 1, true)
        or string.find(line, "move", 1, true) then
        return "shout"
    end
    return "normal"
end


-- HF67G3G integrated float-text sanitizer.
-- Keeps the dialogue sentence itself authoritative and avoids CP1252/mojibake
-- artifacts in the custom floating-text renderer.
local function sanitizeFloatingDialogueText(text)
    local s = tostring(text or "")
    local replacements = {
        { string.char(0xE2,0x80,0x98), "'" },
        { string.char(0xE2,0x80,0x99), "'" },
        { string.char(0xE2,0x80,0x9C), '"' },
        { string.char(0xE2,0x80,0x9D), '"' },
        { string.char(0xE2,0x80,0x93), "-" },
        { string.char(0xE2,0x80,0x94), "-" },
        { string.char(0xE2,0x80,0xA6), "..." },
        { string.char(0xC2,0xA0), " " },
    }
    for _, row in ipairs(replacements) do
        s = s:gsub(row[1], row[2])
    end
    return s:gsub("\r", " "):gsub("\n", " ")
end

local function getFloatingEmotionStyle(emotion, role)
    local e = string.lower(tostring(emotion or "normal"))
    local roleColor = getRoleColor(role)
    if e == "affection" or e == "affectionate" or e == "love" then
        return {
            text = { r = 1.00, g = 0.54, b = 0.72 },
            name = { r = 1.00, g = 0.72, b = 0.84 },
            outline = { r = 0.06, g = 0.02, b = 0.04 },
            font = "Small",
            prefix = ""
        }
    elseif e == "anxious" or e == "fear" then
        return {
            text = { r = 0.58, g = 0.92, b = 1.00 },
            name = { r = 0.72, g = 0.96, b = 1.00 },
            outline = { r = 0.02, g = 0.05, b = 0.06 },
            font = "Small",
            prefix = ""
        }
    elseif e == "shout" or e == "angry" or e == "urgent" then
        return {
            text = { r = 1.00, g = 0.72, b = 0.28 },
            name = { r = 1.00, g = 0.48, b = 0.32 },
            outline = { r = 0.08, g = 0.02, b = 0.00 },
            font = "Medium",
            prefix = ""
        }
    elseif e == "sad" or e == "hurt" then
        return {
            text = { r = 0.66, g = 0.78, b = 1.00 },
            name = { r = 0.72, g = 0.82, b = 1.00 },
            outline = { r = 0.02, g = 0.03, b = 0.08 },
            font = "Small",
            prefix = ""
        }
    elseif e == "whisper" then
        return {
            text = { r = 0.80, g = 0.86, b = 0.86 },
            name = { r = 0.74, g = 0.82, b = 0.82 },
            outline = { r = 0.02, g = 0.02, b = 0.02 },
            font = "NewSmall",
            prefix = ""
        }
    end
    return {
        text = { r = roleColor.r or 1, g = roleColor.g or 1, b = roleColor.b or 1 },
        name = { r = roleColor.r or 1, g = roleColor.g or 1, b = roleColor.b or 1 },
        outline = { r = 0, g = 0, b = 0 },
        font = "Small",
        prefix = ""
    }
end


local function getSubtitleEmotionBackground(emotion, role)
    local e = string.lower(tostring(emotion or "normal"))
    if e == "affection" or e == "affectionate" or e == "love" then
        return { r = 0.42, g = 0.07, b = 0.20 }
    elseif e == "anxious" or e == "fear" then
        return { r = 0.04, g = 0.24, b = 0.30 }
    elseif e == "shout" or e == "angry" or e == "urgent" then
        return { r = 0.44, g = 0.12, b = 0.04 }
    elseif e == "sad" or e == "hurt" then
        return { r = 0.07, g = 0.11, b = 0.34 }
    elseif e == "whisper" then
        return { r = 0.11, g = 0.13, b = 0.14 }
    end

    -- Neutral subtitle background keeps a low-key dark tone so spouse border color
    -- can carry identity without over-coloring every ordinary line.
    return { r = 0.04, g = 0.035, b = 0.03 }
end

local function blendSubtitleBackground(base, emotionColor, strength)
    strength = clamp01(tonumber(strength) or 1.0)
    base = base or { r = 0.02, g = 0.02, b = 0.025 }
    emotionColor = emotionColor or base
    return {
        r = clamp01((base.r or 0.02) * (1.0 - strength) + (emotionColor.r or 0.02) * strength),
        g = clamp01((base.g or 0.02) * (1.0 - strength) + (emotionColor.g or 0.02) * strength),
        b = clamp01((base.b or 0.025) * (1.0 - strength) + (emotionColor.b or 0.025) * strength)
    }
end

local function resolveFloatingFont(style)
    local scale = tonumber(WolfBond.Config.pairedDialogueTextScale) or 1.0
    if UIFont then
        if scale >= 1.22 and UIFont.Large then return UIFont.Large end
        if scale >= 1.05 and UIFont.Medium then return UIFont.Medium end
    end
    if WolfBond.Config.pairedDialogueFloatingEmotionFont == false then return UIFont and UIFont.Small or nil end
    local key = tostring(style and style.font or "Small")
    if UIFont then
        if key == "Medium" and scale > 0.80 and UIFont.Medium then return UIFont.Medium end
        if key == "Large" and scale > 0.80 and UIFont.Large then return UIFont.Large end
        if key == "NewSmall" and UIFont.NewSmall then return UIFont.NewSmall end
        if UIFont.Small then return UIFont.Small end
    end
    return nil
end

local function composeFloatingLabel(entry, style)
    local text = tostring(entry and entry.text or "")
    if style and style.prefix and style.prefix ~= "" then
        text = tostring(style.prefix) .. text
    end
    if WolfBond.Config.pairedDialogueShowSpeakerName ~= false then
        return tostring(entry and entry.name or "Spouse") .. ": " .. text
    end
    return text
end


function WolfBond.PairedDialogue.resolveRoleForCharacter(character, fallbackRole)
    local explicit = normalizeRoleAlias(fallbackRole)

    if character and WolfBond and WolfBond.BondIdentity
        and WolfBond.BondIdentity.getActivePairRecord
        and WolfBond.getCharacterKey then
        local okPair, pairRecord = pcall(function() return WolfBond.BondIdentity.getActivePairRecord() end)
        if okPair and pairRecord then
            local okKey, key = pcall(function() return WolfBond.getCharacterKey(character) end)
            if okKey and key ~= nil then
                if pairRecord.spouseAKey and tostring(key) == tostring(pairRecord.spouseAKey) then return "spouseA" end
                if pairRecord.spouseBKey and tostring(key) == tostring(pairRecord.spouseBKey) then return "spouseB" end
            end
        end
    end

    if explicit then return explicit end
    return "spouseA"
end

local function getRoleLaneOffset(role)
    -- TDDUP 0.1.36: spouses now have distinct adopted NPC bodies, so floating
    -- text should be locked over the speaking body, not offset into a left/right
    -- subtitle lane. A non-zero offset can still be forced by setting
    -- pairedDialogueAllowLaneOffset=true plus pairedDialogueRoleScreenOffset.
    if WolfBond.Config.pairedDialogueAllowLaneOffset ~= true then return 0 end
    local base = tonumber(WolfBond.Config.pairedDialogueRoleScreenOffset) or 0
    if base < 0 then base = -base end
    if base > 260 then base = 260 end
    local r = normalizeRoleAlias(role) or "spouseA"
    if r == "spouseB" then return base end
    return -base
end

local function estimateTicks(text, line)
    -- v25c3: dynamic timing is retained as an optional fallback, but the
    -- onboarding dialogue defaults to fixed spacing because v25c1 drifted too
    -- slow and the previous build overcorrected too fast.
    local scale = tonumber(WolfBond.Config.pairedDialogueTimingScale) or 1.0
    local len = string.len(tostring(text or ""))
    local minTicks = tonumber(line and line.minDurationTicks) or 90
    local perChar = tonumber(line and line.ticksPerChar) or 2.0
    local pauseAfter = tonumber(line and line.pauseAfter) or 90

    local estimated = math.floor((len * perChar + pauseAfter) * scale)
    if estimated < minTicks then estimated = minTicks end

    local maxTicks = tonumber(WolfBond.Config.pairedDialogueMaxLineDelayTicks) or 260
    if maxTicks > 0 and estimated > maxTicks then estimated = maxTicks end
    return estimated
end

local function getFixedLineSpacing(scene, line)
    local spacing = tonumber(line and line.lineSpacingTicks)
        or tonumber(scene and scene.lineSpacingTicks)
        or tonumber(WolfBond.Config.pairedDialogueLineSpacingTicks)
        or 260
    -- R14P5: R14P4 stopped subtitle stacking, but live logs still showed
    -- consecutive lines replacing a still-visible subtitle. Keep paired scenes
    -- conversational rather than machine-gunning the shared speech rail.
    if spacing < 360 then spacing = 360 end
    if spacing > 600 then spacing = 600 end
    return spacing
end

local function getPairId(pairRecord)
    if pairRecord and pairRecord.pairId then return tostring(pairRecord.pairId) end
    return "no_pair"
end

function WolfBond.PairedDialogue.registerScene(sceneId, scene)
    if not sceneId or type(scene) ~= "table" then return false end
    scene.id = scene.id or tostring(sceneId)
    WolfBond.PairedDialogue.scenes[tostring(sceneId)] = scene
    return true
end

function WolfBond.PairedDialogue.getScene(sceneId)
    if not sceneId then return nil end
    return WolfBond.PairedDialogue.scenes[tostring(sceneId)]
end

function WolfBond.PairedDialogue.resolveSpeaker(pairRecord, speakerRole)
    if not pairRecord then return nil, "no_pair_record" end

    local key = nil
    local role = normalizeRoleAlias(speakerRole) or "spouseA"

    if role == "child" then
        if WolfBond.FamilyDialogueAugmenter
            and type(WolfBond.FamilyDialogueAugmenter.resolveChild) == "function" then
            local child, source = WolfBond.FamilyDialogueAugmenter.resolveChild()
            if child then
                local childKey = WolfBond.getCharacterKey
                    and WolfBond.getCharacterKey(child)
                    or ("family_child:" .. tostring(source or "resolved"))
                return child, "child", childKey
            end
        end
        return nil, "child", "family_child_missing"
    end

    if role == "spouseB" or role == "B" or role == "partner" then
        key = pairRecord.spouseBKey
    elseif role == "spouseA" or role == "A" or role == "player" then
        key = pairRecord.spouseAKey
    elseif role == "random_spouse" then
        if ZombRand and ZombRand(2) == 1 then
            key = pairRecord.spouseBKey
            role = "spouseB"
        else
            key = pairRecord.spouseAKey
            role = "spouseA"
        end
    else
        key = pairRecord.spouseAKey
        role = "spouseA"
    end

    if WolfBond.BondIdentity and WolfBond.BondIdentity.findCharacterByKey then
        local character = WolfBond.BondIdentity.findCharacterByKey(key)
        if character then return character, role, key end
    end

    return nil, role, key
end

function WolfBond.PairedDialogue.resolveTargetName(pairRecord, speakerRole)
    if not pairRecord then return "Unknown" end
    speakerRole = normalizeRoleAlias(speakerRole) or speakerRole
    if speakerRole == "child" then
        return tostring(pairRecord.spouseAName or "Parent")
            .. " + " .. tostring(pairRecord.spouseBName or "Parent")
    end
    if speakerRole == "spouseB" or speakerRole == "B" then
        return tostring(pairRecord.spouseAName or "Spouse")
    end
    return tostring(pairRecord.spouseBName or "Spouse")
end

function WolfBond.PairedDialogue.renderLine(pairRecord, speakerRole, template)
    if WolfBond.AddressBook and WolfBond.AddressBook.render then
        return WolfBond.AddressBook.render(pairRecord, speakerRole, template)
    end
    return tostring(template or "")
end

local function getActivePlayerSafe()
    if getSpecificPlayer then
        local ok, player = pcall(function() return getSpecificPlayer(0) end)
        if ok then return player end
    end
    return nil
end

local function sameCharacter(a, b)
    if not a or not b then return false end
    if a == b then return true end
    local ak = WolfBond.getCharacterKey and WolfBond.getCharacterKey(a) or nil
    local bk = WolfBond.getCharacterKey and WolfBond.getCharacterKey(b) or nil
    return ak ~= nil and bk ~= nil and tostring(ak) == tostring(bk)
end

local function resolvePortraitCharacterForRole(role)
    local r = normalizeRoleAlias(role) or "spouseA"

    if r == "child" then
        if WolfBond.FamilyDialogueAugmenter
            and type(WolfBond.FamilyDialogueAugmenter.resolveChild) == "function" then
            local child = WolfBond.FamilyDialogueAugmenter.resolveChild()
            if child then return child, "family_child" end
        end
        if TDDUPChildIdentityNames
            and type(TDDUPChildIdentityNames.ResolveChild) == "function" then
            local okChild, child = pcall(function()
                return TDDUPChildIdentityNames.ResolveChild()
            end)
            if okChild and child then return child, "child_identity_owner" end
        end
        if TDDUPChildRetention and TDDUPChildRetention._lastActor then
            return TDDUPChildRetention._lastActor, "child_retention_owner"
        end
        return nil, "missing_family_child"
    end

    if r == "spouseA" then
        return getActivePlayerSafe(), "active_player"
    end

    local active = getActivePlayerSafe()
    if TDDUPCompanionCore and TDDUPCompanionCore.state and TDDUPCompanionCore.state.npc then
        local npc = TDDUPCompanionCore.state.npc
        if npc and not sameCharacter(npc, active) then
            return npc, "companion_core_npc"
        end
    end

    if WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord
        and WolfBond.PairedDialogue and WolfBond.PairedDialogue.resolveSpeaker then
        local okPair, pairRecord = pcall(function() return WolfBond.BondIdentity.getActivePairRecord() end)
        if okPair and pairRecord then
            local okSpeaker, speaker = pcall(function()
                local resolved = WolfBond.PairedDialogue.resolveSpeaker(pairRecord, r)
                return resolved
            end)
            if okSpeaker and speaker and not sameCharacter(speaker, active) then
                return speaker, "bond_identity"
            end
        end
    end

    return nil, "missing_portrait_character"
end

-- v25c4: Vanilla Say() and HaloTextHelper both render inactive IsoPlayer
-- speech over the active/local player in B42. This lightweight renderer stores
-- text entries with the intended character object and draws them above that
-- actor's current world position.
WolfBond.PairedDialogue.overhead = WolfBond.PairedDialogue.overhead or {}

local function getActorCoordinates(character)
    if not character then return nil end

    local x, y, z = nil, nil, nil
    if character.getX then
        local ok, value = pcall(function() return character:getX() end)
        if ok then x = tonumber(value) end
    end
    if character.getY then
        local ok, value = pcall(function() return character:getY() end)
        if ok then y = tonumber(value) end
    end
    if character.getZ then
        local ok, value = pcall(function() return character:getZ() end)
        if ok then z = tonumber(value) end
    end
    if x and y then return x, y, z or 0 end
    return nil
end

local function getFloatingAnchorZoom()
    local zoom = 1.0
    if getCore then
        local okCore, core = pcall(function() return getCore() end)
        if okCore and core and core.getZoom then
            local okZoom, value = pcall(function() return core:getZoom(0) end)
            if okZoom and value then zoom = tonumber(value) or zoom end
        end
    end
    if zoom <= 0 then zoom = 1.0 end
    return zoom
end

local function actorToScreen(character)
    local x, y, z = getActorCoordinates(character)
    if not x or not y then return nil, nil, "missing_actor_coordinates" end

    local sx, sy
    -- v28fv: use the same zoom-aware projection path vanilla foraging/player UI
    -- uses. The older IsoUtils + camera-offset math stayed near-correct at one
    -- zoom level but drifted away from the spouse while zooming in/out.
    if isoToScreenX and isoToScreenY then
        local okX, rawX = pcall(function() return isoToScreenX(0, x, y, z or 0) end)
        local okY, rawY = pcall(function() return isoToScreenY(0, x, y, z or 0) end)
        if okX and okY and rawX ~= nil and rawY ~= nil then
            sx = tonumber(rawX)
            sy = tonumber(rawY)
            if getPlayerScreenLeft then
                local ok, left = pcall(function() return getPlayerScreenLeft(0) end)
                if ok and left then sx = sx - (tonumber(left) or 0) end
            end
            if getPlayerScreenTop then
                local ok, top = pcall(function() return getPlayerScreenTop(0) end)
                if ok and top then sy = sy - (tonumber(top) or 0) end
            end
        end
    end

    -- Conservative fallback for older environments.
    if (not sx or not sy) and IsoUtils and IsoUtils.XToScreen and IsoUtils.YToScreen then
        local okX, rawX = pcall(function() return IsoUtils.XToScreen(x, y, z or 0, 0) end)
        local okY, rawY = pcall(function() return IsoUtils.YToScreen(x, y, z or 0, 0) end)
        if okX and okY and rawX ~= nil and rawY ~= nil then
            sx = tonumber(rawX)
            sy = tonumber(rawY)
            if getCameraOffX then
                local ok, offX = pcall(function() return getCameraOffX() end)
                if ok and offX then sx = sx - (tonumber(offX) or 0) end
            elseif IsoCamera and IsoCamera.getOffX then
                local ok, offX = pcall(function() return IsoCamera.getOffX() end)
                if ok and offX then sx = sx - (tonumber(offX) or 0) end
            end
            if getCameraOffY then
                local ok, offY = pcall(function() return getCameraOffY() end)
                if ok and offY then sy = sy - (tonumber(offY) or 0) end
            elseif IsoCamera and IsoCamera.getOffY then
                local ok, offY = pcall(function() return IsoCamera.getOffY() end)
                if ok and offY then sy = sy - (tonumber(offY) or 0) end
            end
        end
    end

    if not sx or not sy then return nil, nil, "projection_failed" end
    if not tonumber(sx) or not tonumber(sy) then return nil, nil, "projection_not_numeric" end

    local zoom = getFloatingAnchorZoom()
    local yOffset = tonumber(WolfBond.Config.pairedDialogueCustomOverheadYOffset) or 154
    -- Keep the text attached to the actor at any zoom, like player/world icons.
    sy = sy - (yOffset / zoom)

    return sx, sy, "ok_zoom_aware"
end

-- HF67G3M37: forward declaration required because floating overhead uses this helper
-- before its full implementation appears later in the file.
local dialogueSpeakerDisplayName

local function addCustomOverhead(character, text, role)
    if not character then return false, "missing_character" end
    text = sanitizeFloatingDialogueText(text)
    local x, y, z = getActorCoordinates(character)
    if not x or not y then return false, "missing_actor_coordinates" end

    local key = WolfBond.getCharacterKey and WolfBond.getCharacterKey(character) or tostring(character)
    local name = dialogueSpeakerDisplayName(character, role)
    local ticks = tonumber(WolfBond.Config.pairedDialogueCustomOverheadTicks) or 210
    if ticks < 90 then ticks = 90 end
    if ticks > 420 then ticks = 420 end

    local active = getActivePlayerSafe()
    local ax, ay, az = getActorCoordinates(active)
    local sx, sy, projectionReason = actorToScreen(character)
    local laneOffset = getRoleLaneOffset(role)
    local color = getRoleColor(role)

    local dist = nil
    if ax and ay and x and y then
        local dx = x - ax
        local dy = y - ay
        dist = math.sqrt(dx * dx + dy * dy)
    end

    local nowTick = tonumber(WolfBond.PairedDialogue.tick) or 0
    for i = #WolfBond.PairedDialogue.overhead, 1, -1 do
        local entry = WolfBond.PairedDialogue.overhead[i]
        if entry
            and tostring(entry.key or "") == tostring(key or "")
            and tostring(entry.text or "") == tostring(text or "")
            and (nowTick - (tonumber(entry.createdAtTick) or nowTick)) <= 18 then
            entry.ticks = ticks
            entry.maxTicks = ticks
            entry.character = character
            entry.worldX = x
            entry.worldY = y
            entry.worldZ = z or 0
            entry.initialScreenX = sx
            entry.initialScreenY = sy
            if sx and sy then
                entry.lastScreenX = sx
                entry.lastScreenY = sy
                entry.lastProjectionReason = projectionReason or "duplicate_refresh"
            end
            entry.emotion = detectFloatingEmotion(text, role)
            return true, "custom_overhead_duplicate_suppressed"
        end
    end

    WolfBond.PairedDialogue.overhead[#WolfBond.PairedDialogue.overhead + 1] = {
        character = character,
        key = tostring(key or "unknown"),
        name = tostring(name or ((tostring(role or "") == "child") and "Child" or "Spouse")),
        text = tostring(text or ""),
        role = tostring(role or "spouseA"),
        emotion = detectFloatingEmotion(text, role),
        ticks = ticks,
        maxTicks = ticks,
        createdAtTick = WolfBond.PairedDialogue.tick or 0,
        color = color,
        laneOffset = laneOffset,
        worldX = x,
        worldY = y,
        worldZ = z or 0,
        activeX = ax,
        activeY = ay,
        activeZ = az or 0,
        initialScreenX = sx,
        initialScreenY = sy,
        lastScreenX = sx,
        lastScreenY = sy,
        projectionReason = projectionReason,
        lastProjectionReason = projectionReason,
        distanceFromActive = dist
    }

    if WolfBond.Config.pairedDialogueAnchorDebug == true then
        print("WolfBond_PairedDialogue: custom overhead add"
            .. " role=" .. tostring(role)
            .. " speaker=" .. tostring(name)
            .. " key=" .. tostring(key)
            .. " world=" .. tostring(x) .. "," .. tostring(y) .. "," .. tostring(z or 0)
            .. " activeWorld=" .. tostring(ax) .. "," .. tostring(ay) .. "," .. tostring(az or 0)
            .. " distFromActive=" .. tostring(dist)
            .. " screen=" .. tostring(sx) .. "," .. tostring(sy)
            .. " projection=" .. tostring(projectionReason)
            .. " laneOffset=" .. tostring(laneOffset)
            .. " color=" .. tostring(color.r) .. "," .. tostring(color.g) .. "," .. tostring(color.b)
            .. " text=" .. tostring(text)
        )
    end

    WolfBond.PairedDialogue._floatDiagPending = {
        queuedDrawCount = tonumber(WolfBond.PairedDialogue._floatRenderCalls) or 0,
        age = 0,
    }
    floatTrace("QUEUED", "role=" .. tostring(role)
        .. " speaker=" .. tostring(name)
        .. " projection=" .. tostring(projectionReason)
        .. " screen=" .. tostring(sx) .. "," .. tostring(sy)
        .. " entries=" .. tostring(#WolfBond.PairedDialogue.overhead), 18)
    return true, "custom_overhead_" .. tostring(role or "spouse")
end

-- v28dw public-safe helper for audits/bridges; does not bypass the selected
-- display mode unless a caller intentionally asks for floating text.
WolfBond.PairedDialogue.addFloatingText = function(character, text, role, opts)
    local ok, reason = addCustomOverhead(character, text, role)
    -- PartnerCare has a deliberate actor-anchored Floating route which bypasses
    -- sayImmediate.  It still occupies the shared speech clock when successful.
    if ok == true then
        WolfBond.PairedDialogue.lastAnySpeechTick =
            tonumber(WolfBond.PairedDialogue.tick) or 0
    end
    return ok, reason
end

-- Opt-in diagnostic, never executed automatically: run
-- TDDUPFloatSpouseProbe() in the in-game Lua console while the spouse is nearby.
-- This isolates projection/drawing from scene scheduling and role resolution.
function TDDUPFloatSpouseProbe()
    local core = rawget(_G, "TDDUPCompanionCore")
    local npc = core and core.state and core.state.npc or nil
    local options = WolfBond and WolfBond.DialogueOptions or nil
    local configured = options and type(options.getDisplayMode) == "function"
        and options.getDisplayMode() or "(dialogue-options-missing)"
    local mode = resolveDialogueDisplayMode()
    floatTrace("PROBE", "begin mode=" .. tostring(mode)
        .. " options=" .. tostring(configured)
        .. " hasNpc=" .. tostring(npc ~= nil)
        .. " eventRegistered=" .. tostring(
            WolfBond.PairedDialogue.overheadPostUIDrawRegistered == true
                or WolfBond.PairedDialogue.overheadPreUIDrawRegistered == true)
        .. " drawCalls=" .. tostring(WolfBond.PairedDialogue._floatRenderCalls or 0)
        .. " quiet=" .. tostring(TDDUP and TDDUP.Console and TDDUP.Console.isNoiseSuppressionEnabled
            and TDDUP.Console.isNoiseSuppressionEnabled()), 30)
    if not npc then
        floatTrace("PROBE", "FAILED reason=no_core_spouse", 30)
        return false, "no_core_spouse"
    end
    local ok, reason = addCustomOverhead(npc, "Spouse floating text test", "spouseB")
    local active = getActivePlayerSafe()
    floatTrace("PROBE", "result actorIsActive=" .. tostring(npc == active)
        .. " pairKeyAlias=" .. tostring(sameCharacter(npc, active))
        .. " queued=" .. tostring(ok)
        .. " reason=" .. tostring(reason), 30)
    return ok, reason
end

-- Manual check available even when the spouse has not spoken yet:
-- TDDUPFloatStatus() prints through the original console writer.
function TDDUPFloatStatus()
    local pd = WolfBond.PairedDialogue
    local opts = WolfBond and WolfBond.DialogueOptions or nil
    local configured = opts and type(opts.getDisplayMode) == "function"
        and opts.getDisplayMode() or "(dialogue-options-missing)"
    floatTrace("STATUS", "mode=" .. tostring(resolveDialogueDisplayMode())
        .. " sandboxResolved=" .. tostring(configured)
        .. " config=" .. tostring(WolfBond.Config.pairedDialogueDisplayMode)
        .. " queuedEntries=" .. tostring(#(pd.overhead or {}))
        .. " sceneQueue=" .. tostring(#(pd.queue or {}))
        .. " directQueue=" .. tostring(#(pd.directQueue or {}))
        .. " suspended=" .. tostring(pd.isPassiveOrderSpeechSuspended())
        .. " eventRegistered=" .. tostring(
            pd.overheadPostUIDrawRegistered == true or pd.overheadPreUIDrawRegistered == true)
        .. " drawCalls=" .. tostring(pd._floatRenderCalls or 0), 30)
    return resolveDialogueDisplayMode()
end

function TDDUP_ChildPortraitTools_Status()
    local data = portraitLayoutStore()
    local childStyle = portraitRoleStyle("child")
    local childCam = portraitCameraStore("child")
    local childPanel = WolfBond.PairedDialogue
        and WolfBond.PairedDialogue.portraitPanels
        and WolfBond.PairedDialogue.portraitPanels.child
        or nil
    local bounds = childPanel and getPanelBounds(childPanel) or nil

    print("[TDDUP ChildPortraitTools] STATUS"
        .. " version=HF67G3I2"
        .. " childFaceTab=true"
        .. " childTextTab=true"
        .. " box="
            .. tostring(bounds and bounds.x or "nil") .. ","
            .. tostring(bounds and bounds.y or "nil") .. ","
            .. tostring(bounds and bounds.w or "nil") .. ","
            .. tostring(bounds and bounds.h or "nil")
        .. " faceWidth=" .. tostring(childStyle.faceWidth)
        .. " textScale=" .. tostring(childStyle.textScale)
        .. " zoom=" .. tostring(childCam.zoom)
        .. " xoff=" .. tostring(childCam.xoff)
        .. " yoff=" .. tostring(childCam.yoff)
        .. " dir=" .. tostring(childCam.dir)
        .. " independentRoleStyle=true")

    return {
        faceWidth = childStyle.faceWidth,
        textScale = childStyle.textScale,
        zoom = childCam.zoom,
        xoff = childCam.xoff,
        yoff = childCam.yoff,
        dir = childCam.dir,
        bounds = bounds,
    }
end

function TDDUP_FloatTextFix_Status()
    print("[TDDUP DialogueFloat] integrated=HF67G3G"
        .. " sourceFix=true"
        .. " questionMarksDoNotImplyAnxiety=true"
        .. " emotionPrefix=false"
        .. " smartPunctuation=ascii")
    return true
end
WolfBond.PairedDialogue.getSurfaceMode = function()
    return resolveDialogueDisplayMode and resolveDialogueDisplayMode() or tostring(WolfBond.Config.pairedDialogueDisplayMode or "subtitle")
end

local function refreshOverheadEntryCharacter(entry)
    if not entry then return nil, "missing_entry" end

    -- B42 adopted spouse/NPC shells can be re-created or swapped while the dialogue
    -- line is still visible. Re-resolve by the stable WolfBond character key each
    -- draw so the floating line follows the current body, not a stale object.
    if WolfBond.Config.pairedDialogueCustomOverheadRefreshActor == false then
        if entry.character then return entry.character, "refresh_disabled" end
        return nil, "refresh_disabled_missing_character"
    end

    local active = getActivePlayerSafe()
    local roleName = normalizeRoleAlias(entry.role)

    -- v1.1.18: the original queued actor stays authoritative while it
    -- remains in the world. Character keys may mutate while switching control,
    -- but that must not teleport a spouse's spoken words to the original player.
    if entry.character then
        local px, py = getActorCoordinates(entry.character)
        if px ~= nil and py ~= nil then
            return entry.character, "pinned_live_queued_speaker"
        end
    end

    -- v28dw: spouse floating text must follow the spouse body even if an older
    -- caller accidentally stored the active player object/key with a spouse role.
    -- Resolve explicit spouse roles by pair role first, then fall back to key.
    if roleName and roleName ~= "player" and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord
        and WolfBond.PairedDialogue and WolfBond.PairedDialogue.resolveSpeaker then
        local okPair, pairRecord = pcall(function() return WolfBond.BondIdentity.getActivePairRecord() end)
        if okPair and pairRecord then
            local okSpeaker, speaker = pcall(function()
                local resolved = WolfBond.PairedDialogue.resolveSpeaker(pairRecord, roleName)
                return resolved
            end)
            if okSpeaker and speaker and not sameCharacter(speaker, active) then
                entry.character = speaker
                return speaker, "resolved_by_explicit_role"
            end
        end
    end

    local key = entry.key
    if key ~= nil and WolfBond.BondIdentity and WolfBond.BondIdentity.findCharacterByKey then
        local ok, resolved = pcall(function() return WolfBond.BondIdentity.findCharacterByKey(key) end)
        if ok and resolved then
            -- If the key resolves to the active player but the role says spouse,
            -- keep trying role fallback below instead of pinning over the player.
            if not (roleName and roleName ~= "player" and sameCharacter(resolved, active)) then
                entry.character = resolved
                return resolved, "resolved_by_key"
            end
        end
    end

    if WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord
        and WolfBond.PairedDialogue and WolfBond.PairedDialogue.resolveSpeaker then
        local okPair, pairRecord = pcall(function() return WolfBond.BondIdentity.getActivePairRecord() end)
        if okPair and pairRecord then
            local okSpeaker, speaker = pcall(function()
                local resolved = WolfBond.PairedDialogue.resolveSpeaker(pairRecord, entry.role)
                return resolved
            end)
            if okSpeaker and speaker then
                entry.character = speaker
                return speaker, "resolved_by_role"
            end
        end
    end

    if entry.character then return entry.character, "existing_character" end
    return nil, "missing_character"
end

local function normalizeOverheadStackKey(entry)
    if not entry then return "unknown" end
    if entry.key ~= nil then return tostring(entry.key) end
    if entry.role ~= nil then return tostring(entry.role) end
    return tostring(entry.character or "unknown")
end

-- If loaded into an existing Lua session, retire the old fullscreen overlay
-- before creating any local labels. A clean game restart already starts clear.
if WolfBond.PairedDialogue.floatingUiPanel then
    pcall(function()
        local oldPanel = WolfBond.PairedDialogue.floatingUiPanel
        if oldPanel.setVisible then oldPanel:setVisible(false) end
        if oldPanel.removeFromUIManager then oldPanel:removeFromUIManager() end
    end)
    WolfBond.PairedDialogue.floatingUiPanel = nil
end

-- v1.1.21: B42.21 UIManager renders ISPanel text reliably, but a fullscreen
-- transparent panel still steals world/inventory mouse hit-testing.  Use a tiny
-- *per-line* panel, sized and moved to the actual projected speech text only.
-- No letterbox: vanilla-like text with a narrow dark outline above the head.
local function floatingUiTextWidth(font, label)
    local width = math.max(1, #tostring(label or "")) * 8
    local tm = nil
    pcall(function() tm = getTextManager and getTextManager() or nil end)
    if tm and tm.MeasureStringX then
        local ok, measured = pcall(function()
            return tm:MeasureStringX(font, tostring(label or ""))
        end)
        if ok and tonumber(measured) then width = tonumber(measured) end
    end
    return math.max(42, math.min(640, math.ceil(width + 12)))
end

local function removeFloatingUiPanel(entry)
    if not entry then return end
    local panel = entry._floatUiPanel
    entry._floatUiPanel = nil
    entry._floatUiDraw = nil
    if not panel then return end
    pcall(function()
        if panel.setVisible then panel:setVisible(false) end
        if panel.removeFromUIManager then panel:removeFromUIManager() end
    end)
end

local function pruneFloatingUiPanels(entries)
    local pd = WolfBond and WolfBond.PairedDialogue or nil
    if not pd then return end
    pd._floatingUiPanelEntries = pd._floatingUiPanelEntries or {}
    local kept = {}
    for _, entry in ipairs(pd._floatingUiPanelEntries) do
        local active = false
        if entry and (tonumber(entry.ticks) or 0) > 0 then
            for _, live in ipairs(entries or {}) do
                if live == entry then active = true; break end
            end
        end
        if active then
            kept[#kept + 1] = entry
        else
            removeFloatingUiPanel(entry)
        end
    end
    pd._floatingUiPanelEntries = kept
end

local function ensureFloatingUiPanel(entry, data)
    if not entry or not data then return false, "missing_entry" end
    local pd = WolfBond and WolfBond.PairedDialogue or nil
    if not pd then return false, "missing_dialogue" end

    if not ISPanel then pcall(require, "ISUI/ISPanel") end
    if not ISPanel then
        floatTrace("UI_PANEL_UNAVAILABLE", "reason=ISPanel_missing", 3)
        return false, "missing_ispanel"
    end

    if not WolfBondFloatingDialoguePanel then
        WolfBondFloatingDialoguePanel = ISPanel:derive("WolfBondFloatingDialoguePanel")

        function WolfBondFloatingDialoguePanel:initialise()
            ISPanel.initialise(self)
        end

        function WolfBondFloatingDialoguePanel:new(x, y, w, h)
            local o = ISPanel:new(x, y, w, h)
            setmetatable(o, self)
            self.__index = self
            o.background = false
            o.moveWithMouse = false
            return o
        end

        function WolfBondFloatingDialoguePanel:prerender()
            -- Everything here is relative to this small label rectangle.
            ISPanel.prerender(self)
            local entry = self._floatEntry
            local data = entry and entry._floatUiDraw or nil
            if not data or (tonumber(entry.ticks) or 0) <= 0 then return end
            local ok, err = pcall(function()
                local x = math.floor(self:getWidth() / 2)
                local y = 2
                local label = tostring(data.label or "")
                local font = data.font or (UIFont and UIFont.Small or nil)
                local alpha = tonumber(data.alpha) or 1.0
                local r = tonumber(data.r) or 1
                local g = tonumber(data.g) or 1
                local b = tonumber(data.b) or 1

                -- Native-looking outlined world speech: no boxed UI background.
                self:drawTextCentre(label, x - 1, y, 0, 0, 0, alpha * 0.85, font)
                self:drawTextCentre(label, x + 1, y, 0, 0, 0, alpha * 0.85, font)
                self:drawTextCentre(label, x, y - 1, 0, 0, 0, alpha * 0.85, font)
                self:drawTextCentre(label, x, y + 1, 0, 0, 0, alpha * 0.85, font)
                self:drawTextCentre(label, x, y, r, g, b, alpha, font)
            end)
            if ok and not entry._floatUiDrawConfirmed then
                entry._floatUiDrawConfirmed = true
                floatTrace("UI_PANEL_DRAW", "speaker=" .. tostring(entry.name)
                    .. " role=" .. tostring(entry.role)
                    .. " screen=" .. tostring(data.x) .. "," .. tostring(data.y)
                    .. " panelBounds=" .. tostring(self:getX()) .. "," .. tostring(self:getY())
                    .. " " .. tostring(self:getWidth()) .. "x" .. tostring(self:getHeight())
                    .. " style=vanilla_outlined", 24)
            elseif not ok and not entry._floatUiDrawFailed then
                entry._floatUiDrawFailed = true
                floatTrace("UI_PANEL_FAILED", "speaker=" .. tostring(entry.name)
                    .. " reason=" .. tostring(err), 24)
            end
        end

        -- ISPanel has no interactive controls; the localized label is never a
        -- draggable/focusable/modal window. Return false for all mouse callbacks.
        function WolfBondFloatingDialoguePanel:onMouseDown(x, y) return false end
        function WolfBondFloatingDialoguePanel:onRightMouseDown(x, y) return false end
        function WolfBondFloatingDialoguePanel:onMouseUp(x, y) return false end
        function WolfBondFloatingDialoguePanel:onRightMouseUp(x, y) return false end
        function WolfBondFloatingDialoguePanel:onMouseMove(dx, dy) return false end
        function WolfBondFloatingDialoguePanel:onMouseWheel(delta) return false end
    end

    local w = floatingUiTextWidth(data.font, data.label)
    local h = 28
    local x = math.floor((tonumber(data.x) or 0) - w / 2)
    local y = math.floor(tonumber(data.y) or 0)
    local panel = entry._floatUiPanel
    if not panel then
        panel = WolfBondFloatingDialoguePanel:new(x, y, w, h)
        local ok, err = pcall(function()
            panel:initialise()
            if panel.instantiate then panel:instantiate() end
            if panel.setConsumeMouseEvents then panel:setConsumeMouseEvents(false) end
            panel._floatEntry = entry
            panel:setVisible(true)
            panel:addToUIManager()
        end)
        if not ok then
            floatTrace("UI_PANEL_FAILED", "reason=create_failed error=" .. tostring(err), 3)
            return false, "create_failed"
        end
        entry._floatUiPanel = panel
        pd._floatingUiPanelEntries = pd._floatingUiPanelEntries or {}
        pd._floatingUiPanelEntries[#pd._floatingUiPanelEntries + 1] = entry
        floatTrace("UI_PANEL_REGISTER", "bounds=" .. tostring(x) .. "," .. tostring(y)
            .. " " .. tostring(w) .. "x" .. tostring(h)
            .. " passiveMouse=true style=vanilla_outlined", 3)
    else
        pcall(function()
            if panel.setX then panel:setX(x) else panel.x = x end
            if panel.setY then panel:setY(y) else panel.y = y end
            if panel.setWidth then panel:setWidth(w) else panel.width = w end
            if panel.setHeight then panel:setHeight(h) else panel.height = h end
            if panel.setConsumeMouseEvents then panel:setConsumeMouseEvents(false) end
            if panel.setVisible then panel:setVisible(true) end
        end)
    end
    return true, "localized_panel"
end

function WolfBond.PairedDialogue.drawOverhead()
    local entries = WolfBond.PairedDialogue.overhead
    -- Sweep every frame, including when the queue is empty or was reset by a
    -- dialogue-mode switch.  Otherwise stale UI panels could remain interactive.
    pruneFloatingUiPanels(entries)
    if not entries or #entries == 0 then return end
    WolfBond.PairedDialogue._floatRenderCalls = (tonumber(WolfBond.PairedDialogue._floatRenderCalls) or 0) + 1

    local textManager = nil
    if getTextManager then
        local ok, tm = pcall(function() return getTextManager() end)
        if ok and tm then textManager = tm end
    end
    if not textManager and TextManager and TextManager.instance then
        textManager = TextManager.instance
    end
    local stackCounts = {}
    local maxStack = tonumber(WolfBond.Config.pairedDialogueCustomOverheadMaxStack) or 3
    if maxStack < 1 then maxStack = 1 end
    if maxStack > 6 then maxStack = 6 end

    local lineGap = tonumber(WolfBond.Config.pairedDialogueCustomOverheadLineGap) or 22
    if lineGap < 12 then lineGap = 12 end
    if lineGap > 48 then lineGap = 48 end

    local stackMode = string.lower(tostring(WolfBond.Config.pairedDialogueCustomOverheadStackMode or "stack"))

    -- Oldest entries are lower in the table and newer entries append at the end.
    -- Iterate newest-to-oldest so the newest line remains closest to the spouse,
    -- and older still-visible lines stack upward instead of drawing on top of it.
    for i = #entries, 1, -1 do
        local entry = entries[i]
        if entry then
            entry.ticks = (tonumber(entry.ticks) or 0) - 1
        end

        if not entry or entry.ticks <= 0 then
            table.remove(entries, i)
        else
            local character, refreshReason = refreshOverheadEntryCharacter(entry)
            local currentX, currentY, currentZ = getActorCoordinates(character)
            local sx, sy, reason = actorToScreen(character)
            if sx and sy then
                entry.worldX = currentX or entry.worldX
                entry.worldY = currentY or entry.worldY
                entry.worldZ = currentZ or entry.worldZ
                local snap = tonumber(WolfBond.Config.pairedDialogueCustomOverheadSnapPixels) or 0
                if snap > 0 then
                    sx = math.floor((sx / snap) + 0.5) * snap
                    sy = math.floor((sy / snap) + 0.5) * snap
                end
                entry.lastScreenX = sx
                entry.lastScreenY = sy
                entry.lastProjectionReason = reason or refreshReason or "ok"
            elseif WolfBond.Config.pairedDialogueCustomOverheadUseLastGoodScreen ~= false and entry.lastScreenX and entry.lastScreenY then
                sx = entry.lastScreenX
                sy = entry.lastScreenY
                reason = "last_good_screen_after_" .. tostring(reason or refreshReason or "projection_failed")
            end
            if sx and sy then
                local stackKey = normalizeOverheadStackKey(entry)
                local stackIndex = stackCounts[stackKey] or 0

                if stackMode == "replace" and stackIndex > 0 then
                    -- Optional behavior for players who only want one active float line
                    -- per spouse. Keep the newest line and retire older same-speaker
                    -- lines immediately.
                    table.remove(entries, i)
                else
                    stackCounts[stackKey] = stackIndex + 1

                    local alpha = 1.0
                    local maxTicks = tonumber(entry.maxTicks) or 1
                    if entry.ticks < 45 then
                        alpha = entry.ticks / 45.0
                        if alpha < 0.2 then alpha = 0.2 end
                    end

                    if stackIndex >= maxStack then
                        -- Too many active lines for one actor becomes unreadable.
                        -- Fade older overflow entries quickly rather than overlapping.
                        alpha = alpha * 0.35
                    end

                    sx = sx + (tonumber(entry.laneOffset) or 0)
                    sy = sy - (stackIndex * lineGap)

                    entry.emotion = entry.emotion or detectFloatingEmotion(entry.text, entry.role)
                    local style = getFloatingEmotionStyle(entry.emotion, entry.role)
                    local label = composeFloatingLabel(entry, style)
                    local font = resolveFloatingFont(style)
                    local c = (WolfBond.Config.pairedDialogueFloatingEmotionStyle ~= false and style and style.text) or entry.color or getRoleColor(entry.role)
                    local outline = (style and style.outline) or { r = 0, g = 0, b = 0 }

                    if WolfBond.Config.pairedDialogueAnchorDebug == true and not entry.reportedDrawAnchor then
                        entry.reportedDrawAnchor = true
                        print("WolfBond_PairedDialogue: custom overhead draw"
                            .. " role=" .. tostring(entry.role)
                            .. " speaker=" .. tostring(entry.name)
                            .. " key=" .. tostring(entry.key)
                            .. " refresh=" .. tostring(refreshReason)
                            .. " stackIndex=" .. tostring(stackIndex)
                            .. " screenFinal=" .. tostring(sx) .. "," .. tostring(sy)
                            .. " world=" .. tostring(entry.worldX) .. "," .. tostring(entry.worldY) .. "," .. tostring(entry.worldZ)
                        )
                    end

                    entry._floatUiDraw = {
                        x = sx, y = sy, label = label, font = font,
                        alpha = alpha, r = c.r or 1, g = c.g or 1, b = c.b or 1,
                    }
                    local useUiPanel, panelReason = ensureFloatingUiPanel(entry, entry._floatUiDraw)
                    local ok, err = pcall(function()
                        if not useUiPanel then
                            -- Keep TextManager only as emergency fallback if the
                            -- localized panel cannot be created.
                            if not textManager or not textManager.DrawStringCentre then
                                error("no_ui_panel_or_text_manager:" .. tostring(panelReason))
                            end
                            if WolfBond.Config.pairedDialogueFloatingEmotionOutline ~= false then
                                local o = outline or { r = 0, g = 0, b = 0 }
                                textManager:DrawStringCentre(font, sx - 1, sy, label, o.r or 0, o.g or 0, o.b or 0, alpha)
                                textManager:DrawStringCentre(font, sx + 1, sy, label, o.r or 0, o.g or 0, o.b or 0, alpha)
                                textManager:DrawStringCentre(font, sx, sy - 1, label, o.r or 0, o.g or 0, o.b or 0, alpha)
                                textManager:DrawStringCentre(font, sx, sy + 1, label, o.r or 0, o.g or 0, o.b or 0, alpha)
                            end
                            textManager:DrawStringCentre(font, sx, sy, label, c.r or 1, c.g or 1, c.b or 1, alpha)
                        end
                    end)

                    if ok and not entry.reportedDrawSuccess then
                        entry.reportedDrawSuccess = true
                        local sw, sh = nil, nil
                        pcall(function()
                            local core = getCore and getCore() or nil
                            sw = core and core:getScreenWidth() or nil
                            sh = core and core:getScreenHeight() or nil
                        end)
                        local offscreen = sw and sh
                            and (sx < -100 or sy < -100 or sx > sw + 100 or sy > sh + 100)
                            or false
                        floatTrace(useUiPanel and "UI_PANEL_SUBMIT" or "DRAW_OK", "role=" .. tostring(entry.role)
                            .. " speaker=" .. tostring(entry.name)
                            .. " screen=" .. tostring(sx) .. "," .. tostring(sy)
                            .. " viewport=" .. tostring(sw) .. "x" .. tostring(sh)
                            .. " offscreen=" .. tostring(offscreen)
                            .. " refresh=" .. tostring(refreshReason)
                            .. " font=" .. tostring(font)
                            .. " textLength=" .. tostring(string.len(tostring(label))), 18)
                    elseif not ok and not entry.reportedDrawError then
                        entry.reportedDrawError = true
                        floatTrace("DRAW_FAILED", "role=" .. tostring(entry.role)
                            .. " speaker=" .. tostring(entry.name)
                            .. " reason=" .. tostring(err), 18)
                    end
                end
            elseif not entry.reportedProjectionError then
                entry.reportedProjectionError = true
                floatTrace("PROJECTION_FAILED", "role=" .. tostring(entry.role)
                    .. " speaker=" .. tostring(entry.name)
                    .. " reason=" .. tostring(reason or refreshReason), 18)
            end
        end
    end
end

if Events and Events.OnPostUIDraw and not WolfBond.PairedDialogue.overheadPostUIDrawRegistered then
    Events.OnPostUIDraw.Add(WolfBond.PairedDialogue.drawOverhead)
    WolfBond.PairedDialogue.overheadPostUIDrawRegistered = true
    floatTrace("REGISTER", "event=OnPostUIDraw", 1)
elseif Events and Events.OnPreUIDraw and not WolfBond.PairedDialogue.overheadPreUIDrawRegistered then
    Events.OnPreUIDraw.Add(WolfBond.PairedDialogue.drawOverhead)
    WolfBond.PairedDialogue.overheadPreUIDrawRegistered = true
    floatTrace("REGISTER", "event=OnPreUIDraw", 1)
else
    floatTrace("REGISTER", "WARNING no_UI_draw_event_available", 1)
end

-- If a line was queued but the UI event never invoked drawOverhead, report that
-- once independently of QuietConsole.  This monitor has no dialogue ownership.
if Events and Events.OnTick and WolfBond.PairedDialogue._floatDiagTickInstalled ~= true then
    WolfBond.PairedDialogue._floatDiagTickInstalled = true
    Events.OnTick.Add(function()
        local pd = WolfBond and WolfBond.PairedDialogue or nil
        local pending = pd and pd._floatDiagPending or nil
        if not pending then return end
        pending.age = (tonumber(pending.age) or 0) + 1
        if pending.age >= 120 then
            local calls = tonumber(pd._floatRenderCalls) or 0
            if calls <= (tonumber(pending.queuedDrawCount) or 0) then
                floatTrace("DRAW_EVENT_MISSING", "queuedLine=true registered="
                    .. tostring(pd.overheadPostUIDrawRegistered == true
                        or pd.overheadPreUIDrawRegistered == true)
                    .. " entries=" .. tostring(#(pd.overhead or {})), 10)
            end
            pd._floatDiagPending = nil
        end
    end)
end


-- v25c7: transparent paired subtitle panel. This is now the official WolfBond
-- married-chatter display path. It avoids Build 42 inactive-player speech-bubble
-- routing issues and gives bonded-pair dialogue its own readable UI layer.
WolfBond.PairedDialogue.subtitles = WolfBond.PairedDialogue.subtitles or {}

local function getScreenSize()
    local sw, sh = 1280, 720
    if getCore then
        local ok, core = pcall(function() return getCore() end)
        if ok and core then
            local okw, w = pcall(function() return core:getScreenWidth() end)
            local okh, h = pcall(function() return core:getScreenHeight() end)
            if okw and w then sw = tonumber(w) or sw end
            if okh and h then sh = tonumber(h) or sh end
        end
    end
    return sw, sh
end

local function getSubtitleFont()
    local size = tostring(WolfBond.Config.subtitleSize or "large")
    if UIFont then
        -- v28da: GeistFont.zip replaces vanilla font assets rather than adding a
        -- UIFont.Geist enum. The bridge returns the correct normal UIFont value
        -- when that provider mod is active.
        if tostring(WolfBond.Config.dialoguePreferredFontFace or "") == "Geist"
            and TDDUPGeistFontBridge and type(TDDUPGeistFontBridge.preferredUIFont) == "function" then
            local font = TDDUPGeistFontBridge.preferredUIFont(size, nil)
            if font then return font end
        end
        if tostring(WolfBond.Config.dialoguePreferredFontFace or "") == "Geist" and UIFont.Geist then return UIFont.Geist end
        if size == "extraLarge" and UIFont.Large then return UIFont.Large end
        if (size == "large" or size == "normal") and UIFont.Medium then return UIFont.Medium end
        if UIFont.Small then return UIFont.Small end
    end
    return nil
end

local function getFontHeightSafe(font)
    local tm = nil
    if getTextManager then
        local ok, result = pcall(function() return getTextManager() end)
        if ok then tm = result end
    end
    if tm and tm.getFontHeight then
        local ok, h = pcall(function() return tm:getFontHeight(font) end)
        if ok and h then return tonumber(h) or 22 end
    end
    return 22
end

local function measureTextSafe(font, text)
    local tm = nil
    if getTextManager then
        local ok, result = pcall(function() return getTextManager() end)
        if ok then tm = result end
    end
    if tm and tm.MeasureStringX then
        local ok, w = pcall(function() return tm:MeasureStringX(font, tostring(text or "")) end)
        if ok and w then return tonumber(w) or 0 end
    end
    return string.len(tostring(text or "")) * 8
end

local function wrapText(font, text, maxWidth)
    text = tostring(text or "")
    maxWidth = tonumber(maxWidth) or 800
    local lines = {}
    local current = ""

    for word in string.gmatch(text, "%S+") do
        local candidate = current
        if candidate == "" then candidate = word else candidate = candidate .. " " .. word end

        if current ~= "" and measureTextSafe(font, candidate) > maxWidth then
            table.insert(lines, current)
            current = word
        else
            current = candidate
        end
    end

    if current ~= "" then table.insert(lines, current) end
    if #lines == 0 then table.insert(lines, "") end
    return lines
end

local function getPanelWidth()
    local sw = getScreenSize()
    local configured = tonumber(WolfBond.Config.subtitlePanelWidth) or 980
    local maxW = sw - 120
    if configured > maxW then configured = maxW end
    if configured < 420 then configured = 420 end
    return configured
end

local function getVisibleSubtitleEntries()
    local source = WolfBond.PairedDialogue.subtitles or {}
    local maxLines = tonumber(WolfBond.Config.subtitlePanelMaxVisibleLines) or 3
    if maxLines < 1 then maxLines = 1 end
    if maxLines > 5 then maxLines = 5 end

    local result = {}
    -- Stored newest-first; render oldest-to-newest for conversational reading.
    for i = #source, 1, -1 do
        table.insert(result, source[i])
        if #result >= maxLines then break end
    end
    return result
end

local function ensureSubtitlePanelClass()
    if WolfBondPairedSubtitlePanel then return true end

    if not ISPanel then
        pcall(require, "ISUI/ISPanel")
    end
    if not ISPanel then return false end

    WolfBondPairedSubtitlePanel = ISPanel:derive("WolfBondPairedSubtitlePanel")

    function WolfBondPairedSubtitlePanel:initialise()
        ISPanel.initialise(self)
    end

    function WolfBondPairedSubtitlePanel:update()
        ISPanel.update(self)

        local entries = WolfBond.PairedDialogue and WolfBond.PairedDialogue.subtitles or nil
        if not entries then
            if self.setVisible then pcall(function() self:setVisible(false) end) end
            return
        end

        for i = #entries, 1, -1 do
            local entry = entries[i]
            entry.ticks = (tonumber(entry.ticks) or 0) - 1
            if entry.ticks <= 0 then
                table.remove(entries, i)
            end
        end

        -- HF67G3M27: an empty transparent subtitle rail must not remain as a
        -- bottom-center UI hitbox after the last line expires.
        if #entries == 0 and self.setVisible then
            pcall(function() self:setVisible(false) end)
        end
    end

    function WolfBondPairedSubtitlePanel:prerender()
        local entries = getVisibleSubtitleEntries()
        if #entries == 0 then return end

        local sw, sh = getScreenSize()
        local panelW = getPanelWidth()
        local pad = tonumber(WolfBond.Config.subtitlePanelPadding) or 16
        local lineGap = tonumber(WolfBond.Config.subtitlePanelLineGap) or 6
        local speakerGap = tonumber(WolfBond.Config.subtitlePanelSpeakerGap) or 2
        local font = getSubtitleFont()
        local fontH = getFontHeightSafe(font)
        local lineH = fontH + 4
        local textW = panelW - (pad * 2)

        local totalH = pad
        local maxAlpha = 0.0

        for _, entry in ipairs(entries) do
            local ticks = tonumber(entry.ticks) or 0
            local alpha = 1.0
            local fadeTicks = tonumber(WolfBond.Config.subtitlePanelFadeTicks) or 36
            if fadeTicks < 6 then fadeTicks = 6 end
            if fadeTicks > 48 then fadeTicks = 48 end
            if ticks < fadeTicks then
                alpha = ticks / fadeTicks
                if alpha < 0.18 then alpha = 0.18 end
            end
            if alpha > maxAlpha then maxAlpha = alpha end

            local wrapped = wrapText(font, entry.text or "", textW)
            entry.__wrapped = wrapped
            entry.__alpha = alpha

            totalH = totalH + lineH + speakerGap + (#wrapped * lineH) + lineGap
        end

        totalH = totalH + pad - lineGap
        if totalH < 76 then totalH = 76 end

        local bottomOffset = tonumber(WolfBond.Config.subtitlePanelBottomOffset) or 170
        local x = math.floor((sw - panelW) / 2)
        local y = math.floor(sh - bottomOffset - totalH)
        if y < 60 then y = 60 end

        self:setX(x)
        self:setY(y)
        self:setWidth(panelW)
        self:setHeight(totalH)

        if WolfBond.Config.subtitlePanelShowBackground ~= false then
            local bgA = (tonumber(WolfBond.Config.subtitlePanelAlpha) or 0.58) * maxAlpha
            local borderA = (tonumber(WolfBond.Config.subtitlePanelBorderAlpha) or 0.78) * maxAlpha

            -- v28b: subtitle panel keeps the spouse role border, but the transparent
            -- background tint follows the current/newest line emotion.
            local activeEntry = entries[#entries] or entries[1]
            local roleColor = activeEntry and (activeEntry.color or getRoleColor(activeEntry.role)) or { r = 0.78, g = 0.78, b = 0.78 }
            local bg = { r = 0.02, g = 0.02, b = 0.025 }
            if WolfBond.Config.subtitlePanelEmotionBackground ~= false and activeEntry then
                local emotionBg = getSubtitleEmotionBackground(activeEntry.emotion, activeEntry.role)
                bg = blendSubtitleBackground(bg, emotionBg, WolfBond.Config.subtitlePanelEmotionBackgroundStrength)
            end

            self:drawRect(0, 0, panelW, totalH, bgA, bg.r, bg.g, bg.b)
            self:drawRectBorder(0, 0, panelW, totalH, borderA, roleColor.r or 0.78, roleColor.g or 0.78, roleColor.b or 0.78)
            self:drawRectBorder(1, 1, panelW - 2, totalH - 2, borderA * 0.45, bg.r * 0.45, bg.g * 0.45, bg.b * 0.45)
        end
    end

    function WolfBondPairedSubtitlePanel:render()
        local entries = getVisibleSubtitleEntries()
        if #entries == 0 then return end

        local pad = tonumber(WolfBond.Config.subtitlePanelPadding) or 16
        local lineGap = tonumber(WolfBond.Config.subtitlePanelLineGap) or 6
        local speakerGap = tonumber(WolfBond.Config.subtitlePanelSpeakerGap) or 2
        local font = getSubtitleFont()
        local fontH = getFontHeightSafe(font)
        local lineH = fontH + 4
        local y = pad

        for _, entry in ipairs(entries) do
            local c = entry.color or getRoleColor(entry.role)
            local alpha = tonumber(entry.__alpha) or 1.0
            local speaker = tostring(entry.name or "Spouse")
            local wrapped = entry.__wrapped or wrapText(font, entry.text or "", self:getWidth() - (pad * 2))

            -- Speaker name in spouse role color.
            self:drawText(speaker, pad, y, c.r or 1, c.g or 1, c.b or 1, alpha, font)
            y = y + lineH + speakerGap

            -- Dialogue text in readable off-white with a subtle shadow.
            for _, line in ipairs(wrapped) do
                self:drawText(tostring(line), pad + 1, y + 1, 0, 0, 0, alpha * 0.85, font)
                self:drawText(tostring(line), pad, y, 0.94, 0.94, 0.90, alpha, font)
                y = y + lineH
            end

            y = y + lineGap
        end
    end

    return true
end

local function resolvedDialogueMode()
    if WolfBond.DialogueOptions and WolfBond.DialogueOptions.getDisplayMode then
        local ok, mode = pcall(WolfBond.DialogueOptions.getDisplayMode)
        if ok and mode then return string.lower(tostring(mode)) end
    end
    return string.lower(tostring(WolfBond.Config.pairedDialogueDisplayMode or "subtitle"))
end

local function isFloatingDialogueModeActive()
    local mode = resolvedDialogueMode()
    return mode == "floating" or mode == "overhead" or mode == "say"
end

local function isPortraitDialogueModeActive()
    local mode = resolvedDialogueMode()
    return mode == "portrait" or mode == "facechat" or mode == "face_chat"
end

local function hideSubtitlePanelForFloatingMode()
    WolfBond.PairedDialogue.subtitles = {}
    if WolfBond.PairedDialogue.subtitlePanel then
        pcall(function() WolfBond.PairedDialogue.subtitlePanel:setVisible(false) end)
    end
end

local function isSubtitleSuppressedByDisplayMode()
    return isFloatingDialogueModeActive() or isPortraitDialogueModeActive()
end

local function isWorldUiActive()
    local player = nil
    pcall(function()
        if getSpecificPlayer then player = getSpecificPlayer(0) end
    end)
    if not player then
        pcall(function()
            if getPlayer then player = getPlayer() end
        end)
    end
    if not player then return false end

    local dead = false
    pcall(function()
        if player.isDead then dead = player:isDead() == true end
    end)
    return dead ~= true
end

function WolfBond.PairedDialogue.ensureSubtitlePanel()
    if isWorldUiActive() ~= true then
        hideSubtitlePanelForFloatingMode()
        return false, "no_active_world"
    end
    if isSubtitleSuppressedByDisplayMode() then
        hideSubtitlePanelForFloatingMode()
        return false, "panel_disabled_non_subtitle_mode"
    end
    if WolfBond.Config.subtitlePanelEnabled == false then return false, "panel_disabled" end
    if WolfBond.PairedDialogue.subtitlePanel then
        local existing = WolfBond.PairedDialogue.subtitlePanel
        if existing.setConsumeMouseEvents then
            pcall(function() existing:setConsumeMouseEvents(false) end)
        end
        if existing.setVisible then
            pcall(function() existing:setVisible(true) end)
        end
        return true, "existing"
    end

    if not ensureSubtitlePanelClass() then
        return false, "missing_ispanel"
    end

    local panelW = getPanelWidth()
    local sw, sh = getScreenSize()
    local panel = WolfBondPairedSubtitlePanel:new(math.floor((sw - panelW) / 2), sh - 300, panelW, 120)
    local ok, err = pcall(function()
        panel:initialise()
        if panel.instantiate then panel:instantiate() end
        -- HF67G3M27: subtitles are display-only.  Do not consume world mouse
        -- clicks (notably RMB aim + LMB attack over the bottom-center rail).
        if panel.setConsumeMouseEvents then panel:setConsumeMouseEvents(false) end
        panel:setVisible(true)
        panel:addToUIManager()
    end)
    if not ok then
        print("WolfBond_PairedDialogue: transparent subtitle panel create failed reason=" .. tostring(err))
        return false, "panel_create_failed"
    end
    if panel.bringToTop then pcall(function() panel:bringToTop() end) end

    WolfBond.PairedDialogue.subtitlePanel = panel
    print("WolfBond_PairedDialogue: transparent subtitle panel registered role-colors=true emotion-background=true size=" .. tostring(WolfBond.Config.subtitleSize) .. " version=v28b")
    return true, "created"
end

dialogueSpeakerDisplayName = function(character, role)
    local r = tostring(role or "")

    if r == "child" and character then
        if TDDUPChildIdentityNames
            and type(TDDUPChildIdentityNames.GetPortraitName) == "function" then
            local okName, resolved = pcall(function()
                return TDDUPChildIdentityNames.GetPortraitName(character)
            end)
            if okName and resolved and tostring(resolved) ~= "" then
                return tostring(resolved)
            end
        end

        if character.getDescriptor then
            local okDesc, desc = pcall(function() return character:getDescriptor() end)
            if okDesc and desc then
                local first, last = "", ""

                if desc.getForename then
                    local okFirst, value = pcall(function() return desc:getForename() end)
                    if okFirst and value then first = tostring(value) end
                end

                if desc.getSurname then
                    local okLast, value = pcall(function() return desc:getSurname() end)
                    if okLast and value then last = tostring(value) end
                end

                local genericFirst = string.lower(first or "")
                local firstIsPlaceholder = genericFirst == "child"
                    or genericFirst == "baby"
                    or genericFirst == "kid"
                    or genericFirst == "toddler"
                if not firstIsPlaceholder and (first ~= "" or last ~= "") then
                    if first ~= "" and last ~= "" then return first .. " " .. last end
                    return first ~= "" and first or last
                end
            end
        end

        if character.getModData then
            local okMD, m = pcall(function() return character:getModData() end)
            if okMD and m then
                local record = m.WolfBondChildhood or m.WolfBondChildRecord
                if type(record) == "table" then
                    for _, key in ipairs({
                        "displayName", "name", "childName", "forename"
                    }) do
                        local value = record[key]
                        if value and tostring(value) ~= "" then
                            return tostring(value)
                        end
                    end
                end
            end
        end

        return "Child"
    end

    if WolfBond.getDisplayName and character then
        local okName, value = pcall(function()
            return WolfBond.getDisplayName(character)
        end)
        if okName and value and tostring(value) ~= "" then
            return tostring(value)
        end
    end

    if r == "spouseA" then return "You" end
    if r == "child" then return "Child" end
    return "Spouse"
end

local function addSubtitle(character, text, role, remoteName)
    if isSubtitleSuppressedByDisplayMode() then
        hideSubtitlePanelForFloatingMode()
        return false, "subtitle_suppressed_non_subtitle_mode"
    end
    if not character and not remoteName then return false, "missing_character" end
    local key = remoteName and "tddup_radio_remote" or (WolfBond.getCharacterKey and WolfBond.getCharacterKey(character) or tostring(character))
    local name = remoteName or ((tostring(role or "") == "child")
        and dialogueSpeakerDisplayName(character, "child")
        or (WolfBond.getDisplayName and WolfBond.getDisplayName(character) or tostring(key)))
    local ticks = tonumber(WolfBond.Config.pairedDialogueSubtitleTicks) or 48
    if ticks < 24 then ticks = 24 end
    if ticks > 240 then ticks = 240 end

    local color = getRoleColor(role)

    -- R14P4: subtitle mode is a single-speaker rail. The previous stack of up
    -- to three still-live entries made consecutive dialogue look overlapped.
    -- Replace the visible line instead of stacking it; the dialogue queue still
    -- preserves conversation order and timing.
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then
        perf.Count("dialogue.subtitleLine", 1)
        if #(WolfBond.PairedDialogue.subtitles or {}) > 0 then
            perf.Count("dialogue.subtitleReplace", 1)
        end
    end
    -- R14P5 central speech clock. Scene and direct queues both consult this
    -- timestamp so unrelated systems cannot immediately talk over one another.
    WolfBond.PairedDialogue.lastSubtitleSpeechTick = tonumber(WolfBond.PairedDialogue.tick) or 0
    WolfBond.PairedDialogue.subtitles = {}

    table.insert(WolfBond.PairedDialogue.subtitles, 1, {
        key = tostring(key or "unknown"),
            name = tostring(name or ((tostring(role or self.slotRole or "") == "child") and "Child" or "Spouse")),
        text = tostring(text or ""),
        role = tostring(role or "spouseA"),
        emotion = detectFloatingEmotion(text, role),
        ticks = ticks,
        maxTicks = ticks,
        color = color
    })

    -- Keep the rail compact.
    local maxLines = tonumber(WolfBond.Config.subtitlePanelMaxVisibleLines) or 3
    if maxLines < 1 then maxLines = 1 end
    if maxLines > 5 then maxLines = 5 end
    while #WolfBond.PairedDialogue.subtitles > maxLines do
        table.remove(WolfBond.PairedDialogue.subtitles)
    end

    local panelOk, panelReason = WolfBond.PairedDialogue.ensureSubtitlePanel()
    if panelOk and WolfBond.PairedDialogue.subtitlePanel and WolfBond.PairedDialogue.subtitlePanel.bringToTop then
        pcall(function() WolfBond.PairedDialogue.subtitlePanel:bringToTop() end)
    end

    if WolfBond.Config.pairedDialogueSubtitleDebug == true then
        print("WolfBond_PairedDialogue: subtitle panel add"
            .. " role=" .. tostring(role)
            .. " speaker=" .. tostring(name)
            .. " key=" .. tostring(key)
            .. " panel=" .. tostring(panelReason)
            .. " color=" .. tostring(color.r) .. "," .. tostring(color.g) .. "," .. tostring(color.b)
            .. " text=" .. tostring(text)
        )
    end

    if panelOk then
        return true, "subtitle_panel_" .. tostring(role or "spouse")
    end
    return true, "subtitle_panel_fallback_" .. tostring(panelReason)
end

local PORTRAIT_LAYOUT_KEY = "TDDUPPortraitLayout_v28hg" -- keep v28hg key so newer-UI layout positions survive v28hs.
local layoutPortraitPanels
local PORTRAIT_BASE_W = 520
local PORTRAIT_BASE_H = 112
local FLOATING_GEAR_W = 62
local FLOATING_GEAR_H = 34
local DEFAULT_PORTRAIT_CAMERA = { zoom = 14, xoff = 0, yoff = -0.85, dir = 4 }

local function boolLikePortrait(value)
    if value == true or value == 1 or value == "1" then return true end
    if value == false or value == 0 or value == "0" then return false end
    local s = string.lower(tostring(value or ""))
    s = string.gsub(s, "%s+", "")
    if s == "true" or s == "yes" or s == "on" or s == "enabled" then return true end
    if s == "false" or s == "no" or s == "off" or s == "disabled" then return false end
    return nil
end

local function getPortraitSandboxValue(key)
    if not SandboxVars then return nil end
    local tables = {
        SandboxVars.TDDUP,
        SandboxVars.MarriageCompanion,
        SandboxVars.TDDUPMarriageCompanion,
        SandboxVars.TillDeathDoUsPart,
        SandboxVars.WolfBond
    }
    for _, sv in ipairs(tables) do
        if type(sv) == "table" and sv[key] ~= nil then return sv[key] end
    end
    local directKeys = {
        "TDDUP" .. tostring(key),
        "MarriageCompanion" .. tostring(key)
    }
    for _, directKey in ipairs(directKeys) do
        if SandboxVars[directKey] ~= nil then return SandboxVars[directKey] end
    end
    return nil
end

local function readPortraitImagesDefault()
    -- One source of truth: Sandbox wins over cached layout/mod-options values.
    local sandboxValue = getPortraitSandboxValue("DialoguePortraitImages")
    local parsed = boolLikePortrait(sandboxValue)
    if parsed ~= nil then return parsed end
    if WolfBond.DialogueOptions and WolfBond.DialogueOptions.portraitImagesVisible ~= nil and WolfBond.DialogueOptions.getPortraitImagesVisible then
        local ok, visible = pcall(WolfBond.DialogueOptions.getPortraitImagesVisible)
        if ok and visible ~= nil then return visible ~= false end
    end
    if WolfBond.Config.pairedDialoguePortraitImages ~= nil then
        return WolfBond.Config.pairedDialoguePortraitImages ~= false
    end
    return true
end

local function clampNumber(value, lo, hi, fallback)
    value = tonumber(value)
    if value == nil then value = fallback or lo end
    if value < lo then return lo end
    if value > hi then return hi end
    return value
end

local function portraitLayoutStore()
    local data = nil
    if ModData and ModData.getOrCreate then
        local ok, result = pcall(function() return ModData.getOrCreate(PORTRAIT_LAYOUT_KEY) end)
        if ok and type(result) == "table" then data = result end
    end

    if not data then
        WolfBond.PairedDialogue.__portraitLayoutFallback = WolfBond.PairedDialogue.__portraitLayoutFallback or {}
        data = WolfBond.PairedDialogue.__portraitLayoutFallback
    end

    local priorVersion = tostring(data.version or "")
    data.mode = tostring(data.mode or "split")
    data.custom = data.custom == true
    data.panels = data.panels or {}
    data.gear = data.gear or {}
    data.toolbox = data.toolbox or {}
    data.camera = data.camera or {}
    data.roleStyle = data.roleStyle or {}
    data.toolbox.tab = tostring(data.toolbox.tab or "spouseFace")

    -- Preserve the existing HF67E/G3I card geometry migration. G3I.2 adds
    -- role-specific text/face styling without resetting customized positions.
    if priorVersion ~= "v28hs-hf67e"
        and priorVersion ~= "hf67g3i2-role-style"
        and data.custom ~= true then
        data.cardW = PORTRAIT_BASE_W * 1.30
        data.cardH = PORTRAIT_BASE_H * 1.30
        data.panels = {}
    end
    data.version = "hf67g3i2-role-style"
    data.cardW = clampNumber(data.cardW or WolfBond.Config.pairedDialoguePortraitWidth, 320, 900, PORTRAIT_BASE_W * 1.30)
    data.cardH = clampNumber(data.cardH or WolfBond.Config.pairedDialoguePortraitHeight, 92, 220, PORTRAIT_BASE_H * 1.30)

    -- Sandbox text scale remains the family-wide default. When the sandbox
    -- value itself changes, all three cards inherit that new baseline once.
    -- Afterward each toolbox tab can diverge independently.
    local sandboxTextScale = clampNumber(
        WolfBond.Config.pairedDialogueSandboxTextScale
            or WolfBond.Config.pairedDialoguePortraitTextScale,
        0.75, 1.75, 0.75)

    local sandboxChanged = tonumber(data.lastSandboxTextScale) ~= sandboxTextScale
    if sandboxChanged then
        data.textScale = sandboxTextScale
        data.lastSandboxTextScale = sandboxTextScale
    end

    data.textScale = clampNumber(
        data.textScale or sandboxTextScale,
        0.75, 1.75, sandboxTextScale)

    data.faceWidth = clampNumber(
        data.faceWidth or WolfBond.Config.pairedDialoguePortraitFaceWidth,
        44, 128, 64)

    for _, role in ipairs({ "spouseA", "spouseB", "child" }) do
        data.roleStyle[role] = data.roleStyle[role] or {}
        local style = data.roleStyle[role]

        if sandboxChanged then
            style.textScale = sandboxTextScale
        end

        style.textScale = clampNumber(
            style.textScale or data.textScale,
            0.75, 1.75, data.textScale)

        style.faceWidth = clampNumber(
            style.faceWidth or data.faceWidth,
            44, 128, data.faceWidth)
    end

    local sandboxImages = boolLikePortrait(getPortraitSandboxValue("DialoguePortraitImages"))
    if sandboxImages ~= nil then
        data.imagesVisible = sandboxImages
    elseif data.imagesVisible == nil then
        data.imagesVisible = readPortraitImagesDefault()
    end
    data.imagesVisible = data.imagesVisible ~= false

    WolfBond.Config.pairedDialoguePortraitWidth = data.cardW
    WolfBond.Config.pairedDialoguePortraitHeight = data.cardH
    WolfBond.Config.pairedDialoguePortraitTextScale = data.textScale
    WolfBond.Config.pairedDialoguePortraitFaceWidth = data.faceWidth
    WolfBond.Config.pairedDialoguePortraitImages = data.imagesVisible
    WolfBond.PairedDialogue.portraitLayout = data
    return data
end

local function isPortraitLayoutPanelVisible()
    local panel = WolfBond.PairedDialogue and WolfBond.PairedDialogue.portraitLayoutPanel or nil
    if not panel then return false end
    if panel.getIsVisible then return panel:getIsVisible() == true end
    if panel.isVisible then return panel:isVisible() == true end
    return panel.visible == true
end

local function refreshPortraitPanelVisibility()
    local panels = WolfBond.PairedDialogue and WolfBond.PairedDialogue.portraitPanels or nil
    if not panels then return false end
    local editing = isPortraitLayoutPanelVisible()
    for _, panel in pairs(panels) do
        if panel then
            local role = tostring(panel.slotRole or "spouseB")
            if editing ~= true and panel.line and panel.line.layoutPreview == true then
                panel.line = nil
                panel:setVisible(false)
            end
            if editing == true and not panel.lastLine then
                panel.lastLine = {
                    key = role .. "_layout_preview",
                    name = (role == "spouseA") and "You"
                        or ((role == "child")
                            and dialogueSpeakerDisplayName(
                                resolvePortraitCharacterForRole("child"), "child")
                            or "Spouse"),
                    text = "",
                    role = role,
                    emotion = "neutral",
                    color = getRoleColor(role),
                    fadeStartTick = tonumber(WolfBond.PairedDialogue.tick) or 0,
                    expireTick = (tonumber(WolfBond.PairedDialogue.tick) or 0) + 120,
                    fadeTicks = 40,
                    layoutPreview = true
                }
            end
            if editing == true and panel.lastLine and not panel.line then
                panel.line = panel.lastLine
            end
            if editing == true and panel.setPortraitCharacter then
                local previewCharacter = resolvePortraitCharacterForRole(role)
                if previewCharacter then
                    panel.lastCharacter = previewCharacter
                end
                if panel.lastCharacter then
                    panel:setPortraitCharacter(panel.lastCharacter)
                end
            end
            if editing == true and (panel.line or panel.lastLine) then
                panel:setVisible(true)
                if panel.bringToTop then pcall(function() panel:bringToTop() end) end
            end
        end
    end
    return true
end

local function transmitPortraitLayout(reason)
    if ModData and ModData.transmit then
        pcall(function() ModData.transmit(PORTRAIT_LAYOUT_KEY) end)
    end
    if WolfBond.Config.pairedDialogueDebug == true then
        print("WolfBond_PairedDialogue: portrait layout saved reason=" .. tostring(reason or "set"))
    end
end

local function clampPanelBounds(x, y, w, h)
    local sw, sh = getScreenSize()
    w = clampNumber(w, 320, math.max(320, sw - 24), 520)
    h = clampNumber(h, 92, math.max(92, math.floor(sh * 0.36)), 112)
    x = clampNumber(x, 0, math.max(0, sw - 24), 24)
    y = clampNumber(y, 0, math.max(0, sh - 24), 24)
    if x + w > sw then x = math.max(0, sw - w) end
    if y + h > sh then y = math.max(0, sh - h) end
    return math.floor(x), math.floor(y), math.floor(w), math.floor(h)
end

local function setPanelBounds(panel, x, y, w, h)
    if not panel then return end
    x, y, w, h = clampPanelBounds(x, y, w, h)
    panel:setX(x)
    panel:setY(y)
    panel:setWidth(w)
    panel:setHeight(h)
    if panel.layoutPortraitChildren then panel:layoutPortraitChildren() end
end

local function getPanelBounds(panel)
    if not panel then return nil end
    local x = panel.getX and panel:getX() or panel.x or 24
    local y = panel.getY and panel:getY() or panel.y or 24
    local w = panel.getWidth and panel:getWidth() or panel.width or 520
    local h = panel.getHeight and panel:getHeight() or panel.height or 112
    x, y, w, h = clampPanelBounds(x, y, w, h)
    return { x = x, y = y, w = w, h = h }
end

local function portraitRoleStyle(role)
    local data = portraitLayoutStore()
    local key = tostring(role or "spouseB")
    data.roleStyle = data.roleStyle or {}
    data.roleStyle[key] = data.roleStyle[key] or {}
    local style = data.roleStyle[key]

    style.textScale = clampNumber(
        style.textScale or data.textScale,
        0.75, 1.75, data.textScale or 1.0)

    style.faceWidth = clampNumber(
        style.faceWidth or data.faceWidth,
        44, 128, data.faceWidth or 64)

    return style
end

local function getPortraitTextScale(role)
    local style = portraitRoleStyle(role)
    return clampNumber(style.textScale, 0.75, 1.75, 1.0)
end

local function getPortraitFaceWidth(role)
    local style = portraitRoleStyle(role)
    return clampNumber(style.faceWidth, 44, 128, 64)
end

local function getPortraitImagesVisible()
    -- v1.1.17: portraitLayout.imagesVisible is a UI layout cache, not policy.
    -- It must never outrank the current Sandbox value or the Face/Text toggle
    -- will appear to revert after DialogueOptions' periodic mirror runs.
    local parsed = boolLikePortrait(getPortraitSandboxValue("DialoguePortraitImages"))
    if parsed ~= nil then return parsed end
    if WolfBond.DialogueOptions and WolfBond.DialogueOptions.getPortraitImagesVisible then
        local ok, visible = pcall(WolfBond.DialogueOptions.getPortraitImagesVisible)
        if ok and visible ~= nil then return visible ~= false end
    end
    local data = WolfBond.PairedDialogue and WolfBond.PairedDialogue.portraitLayout or nil
    if data and data.imagesVisible ~= nil then return data.imagesVisible ~= false end
    return readPortraitImagesDefault()
end

local function applyPortraitImagesToPanels()
    local panels = WolfBond.PairedDialogue and WolfBond.PairedDialogue.portraitPanels or nil
    if not panels then return false end
    local visible = getPortraitImagesVisible()
    for _, panel in pairs(panels) do
        if panel then
            if visible == true and panel.lastCharacter and panel.setPortraitCharacter then
                panel:setPortraitCharacter(panel.lastCharacter)
            elseif panel.faceModel then
                panel.faceModel:setVisible(false)
            end
            if panel.layoutPortraitChildren then panel:layoutPortraitChildren() end
        end
    end
    return true
end

local function setPortraitImagesVisible(value, reason)
    local visible = boolLikePortrait(value)
    if visible == nil then visible = true end
    -- Face/Text card, Mod Options, and saved portrait-layout state all update
    -- the same Sandbox-backed setting. Do not keep a second persistent toggle.
    local options = WolfBond.DialogueOptions
    if options and type(options.setSandboxDialogueBool) == "function" then
        pcall(options.setSandboxDialogueBool, "DialoguePortraitImages", visible)
        options.portraitImagesVisible = visible
    end
    local data = portraitLayoutStore()
    local wasVisible = data.imagesVisible
    data.imagesVisible = visible
    WolfBond.Config.pairedDialoguePortraitImages = visible
    if options and options._portraitImagesTick and options._portraitImagesTick.setValue then
        local tick = options._portraitImagesTick
        local current = nil
        if tick.getValue then
            local ok, result = pcall(function() return tick:getValue() end)
            if ok then current = result end
        end
        if current ~= visible then
            options._portraitImagesSyncing = true
            pcall(function() tick:setValue(visible) end)
            options._portraitImagesSyncing = false
        end
    end
    applyPortraitImagesToPanels()
    if wasVisible ~= visible then
        print("[TDDUP PortraitSync v1.1.17] change visible=" .. tostring(visible)
            .. " reason=" .. tostring(reason)
            .. " sandbox=" .. tostring(getPortraitSandboxValue("DialoguePortraitImages")))
        transmitPortraitLayout(reason or "portrait-images")
    end
    return visible
end

function WolfBond.PairedDialogue.getPortraitImagesVisible()
    return getPortraitImagesVisible()
end

function WolfBond.PairedDialogue.applyPortraitImagesVisibility(value)
    if value ~= nil then return setPortraitImagesVisible(value, "external-toggle") end
    applyPortraitImagesToPanels()
    return getPortraitImagesVisible()
end

local function portraitCameraStore(role)
    local data = portraitLayoutStore()
    local key = tostring(role or "spouseB")
    data.camera = data.camera or {}
    data.camera[key] = data.camera[key] or {}
    local cam = data.camera[key]
    cam.zoom = clampNumber(cam.zoom or DEFAULT_PORTRAIT_CAMERA.zoom, 8.0, 34.0, DEFAULT_PORTRAIT_CAMERA.zoom)
    cam.xoff = clampNumber(cam.xoff or DEFAULT_PORTRAIT_CAMERA.xoff, -1.4, 1.4, DEFAULT_PORTRAIT_CAMERA.xoff)
    cam.yoff = clampNumber(cam.yoff or DEFAULT_PORTRAIT_CAMERA.yoff, -1.9, 0.4, DEFAULT_PORTRAIT_CAMERA.yoff)
    cam.dir = clampNumber(cam.dir or DEFAULT_PORTRAIT_CAMERA.dir, 0, 7, DEFAULT_PORTRAIT_CAMERA.dir)
    return cam
end

local function resolvePortraitDirection(index)
    index = math.floor(clampNumber(index, 0, 7, DEFAULT_PORTRAIT_CAMERA.dir))
    if not IsoDirections then return nil end
    if IsoDirections.fromIndex then
        local ok, dir = pcall(function() return IsoDirections.fromIndex(index) end)
        if ok and dir then return dir end
    end
    local labels = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
    return IsoDirections[labels[index + 1]] or IsoDirections.S
end

local function setPortraitCameraField(role, key, value)
    local cam = portraitCameraStore(role)
    if key == "zoom" then
        cam.zoom = clampNumber(value, 8.0, 34.0, cam.zoom)
    elseif key == "xoff" then
        cam.xoff = clampNumber(value, -1.4, 1.4, cam.xoff)
    elseif key == "yoff" then
        cam.yoff = clampNumber(value, -1.9, 0.4, cam.yoff)
    elseif key == "dir" then
        cam.dir = math.floor(clampNumber(value, 0, 7, cam.dir))
    else
        return false
    end

    local panels = WolfBond.PairedDialogue and WolfBond.PairedDialogue.portraitPanels or nil
    local panel = panels and panels[role] or nil
    if panel and panel.faceModel and panel.faceModel.applyPortraitView then
        panel.faceModel:applyPortraitView()
    end
    transmitPortraitLayout("camera-" .. tostring(role) .. "-" .. tostring(key))
    return true
end

local function getPortraitFont(role)
    local scale = getPortraitTextScale(role)
    if UIFont then
        if scale >= 1.22 and UIFont.Large then return UIFont.Large end
        if scale >= 0.96 and UIFont.Medium then return UIFont.Medium end
        if UIFont.Small then return UIFont.Small end
    end
    return getSubtitleFont()
end

local function getPortraitSmallFont(role)
    local scale = getPortraitTextScale(role)
    if UIFont then
        if scale >= 1.25 and UIFont.Medium then return UIFont.Medium end
        if UIFont.Small then return UIFont.Small end
        if UIFont.NewSmall then return UIFont.NewSmall end
    end
    return getPortraitFont(role)
end

local function applyPresetPortraitLayout(panels, data)
    local sw, sh = getScreenSize()
    local mode = tostring(data.mode or "split")
    local w = clampNumber(data.cardW, 320, math.max(320, sw - 48), 520)
    local h = clampNumber(data.cardH, 92, math.max(92, math.floor(sh * 0.36)), 112)
    if mode ~= "stack" and mode ~= "left" and mode ~= "right" and mode ~= "split" then mode = "split" end

    if sw < 980 and mode == "split" then mode = "stack" end

    if mode == "split" then
        local maxPairW = math.floor((sw - 72) / 2)
        if w > maxPairW then w = maxPairW end
        if w < 360 then w = 360 end
        local y = sh - h - 54
        setPanelBounds(panels.spouseA, 24, y, w, h)
        setPanelBounds(panels.spouseB, sw - w - 24, y, w, h)
        if panels.child then
            setPanelBounds(panels.child, math.floor((sw - w) / 2), y - h - 10, w, h)
        end
        return
    end

    if w > sw - 48 then w = sw - 48 end
    if w < 320 then w = 320 end
    local gap = 10
    local bottomY = sh - h - 44
    local middleY = bottomY - h - gap
    local topY = middleY - h - gap
    if topY < 28 then
        topY = 28
        middleY = topY + h + gap
        bottomY = middleY + h + gap
    end

    local x = math.floor((sw - w) / 2)
    if mode == "left" then x = 24 end
    if mode == "right" then x = sw - w - 24 end
    setPanelBounds(panels.spouseA, x, topY, w, h)
    if panels.child then setPanelBounds(panels.child, x, middleY, w, h) end
    setPanelBounds(panels.spouseB, x, bottomY, w, h)
end

local function applyPortraitLayoutToPanels(panels)
    if not panels then return false end
    local data = portraitLayoutStore()
    if data.custom == true and data.panels and data.panels.spouseA and data.panels.spouseB then
        local a = data.panels.spouseA
        local b = data.panels.spouseB
        setPanelBounds(panels.spouseA, a.x, a.y, a.w, a.h)
        setPanelBounds(panels.spouseB, b.x, b.y, b.w, b.h)
        if panels.child then
            local c = data.panels.child
            if c then
                setPanelBounds(panels.child, c.x, c.y, c.w, c.h)
            else
                local sw, sh = getScreenSize()
                setPanelBounds(panels.child,
                    math.floor((sw - (a.w or 520)) / 2),
                    math.max(28, math.min(a.y or 28, b.y or 28) - (a.h or 112) - 10),
                    a.w or 520, a.h or 112)
            end
        end
    else
        applyPresetPortraitLayout(panels, data)
    end
    return true
end

local function capturePortraitLayoutFromPanels(reason)
    local panels = WolfBond.PairedDialogue.portraitPanels
    if not panels then return false end
    local data = portraitLayoutStore()
    data.custom = true
    data.panels.spouseA = getPanelBounds(panels.spouseA)
    data.panels.spouseB = getPanelBounds(panels.spouseB)
    if panels.child then data.panels.child = getPanelBounds(panels.child) end
    local a = data.panels.spouseA
    local b = data.panels.spouseB
    if a then
        data.cardW = a.w
        data.cardH = a.h
    elseif b then
        data.cardW = b.w
        data.cardH = b.h
    end
    transmitPortraitLayout(reason or "capture")
    return true
end

local function nudgePortraitLayout(dx, dy, reason)
    local panels = WolfBond.PairedDialogue.portraitPanels
    if not panels then return false end
    capturePortraitLayoutFromPanels("before-nudge")
    local data = portraitLayoutStore()
    for _, role in ipairs({ "spouseA", "child", "spouseB" }) do
        local b = data.panels[role]
        if b then
            b.x, b.y, b.w, b.h = clampPanelBounds((b.x or 0) + dx, (b.y or 0) + dy, b.w, b.h)
        end
    end
    applyPortraitLayoutToPanels(panels)
    transmitPortraitLayout(reason or "nudge")
    return true
end

local function resizePortraitLayout(dw, dh, reason)
    local panels = WolfBond.PairedDialogue.portraitPanels
    if not panels then return false end
    capturePortraitLayoutFromPanels("before-resize")
    local data = portraitLayoutStore()
    for _, role in ipairs({ "spouseA", "child", "spouseB" }) do
        local b = data.panels[role]
        if b then
            b.x, b.y, b.w, b.h = clampPanelBounds(b.x, b.y, (b.w or data.cardW) + dw, (b.h or data.cardH) + dh)
        end
    end
    data.cardW = clampNumber((data.cardW or 520) + dw, 320, 900, 520)
    data.cardH = clampNumber((data.cardH or 112) + dh, 92, 220, 112)
    applyPortraitLayoutToPanels(panels)
    transmitPortraitLayout(reason or "resize")
    return true
end

local function setPortraitPreset(mode, reason)
    local data = portraitLayoutStore()
    data.mode = tostring(mode or "split")
    data.custom = false
    data.panels = {}
    local panels = WolfBond.PairedDialogue.portraitPanels
    if panels then applyPortraitLayoutToPanels(panels) end
    transmitPortraitLayout(reason or "preset")
    return true
end

local function bumpPortraitTextScale(delta, reason)
    local data = portraitLayoutStore()
    data.textScale = clampNumber((data.textScale or 1.0) + (tonumber(delta) or 0), 0.75, 1.75, 1.0)
    WolfBond.Config.pairedDialoguePortraitTextScale = data.textScale
    transmitPortraitLayout(reason or "text-scale")
    return data.textScale
end

local function bumpPortraitFaceWidth(delta, reason)
    local data = portraitLayoutStore()
    data.faceWidth = clampNumber((data.faceWidth or 64) + (tonumber(delta) or 0), 44, 128, 64)
    WolfBond.Config.pairedDialoguePortraitFaceWidth = data.faceWidth
    transmitPortraitLayout(reason or "face-width")
    return data.faceWidth
end

local function resetPortraitLayout(reason)
    local data = portraitLayoutStore()
    data.mode = "split"
    data.custom = false
    data.panels = {}
    data.cardW = PORTRAIT_BASE_W * 1.30
    data.cardH = PORTRAIT_BASE_H * 1.30
    data.textScale = clampNumber(WolfBond.Config.pairedDialogueSandboxTextScale or 0.75, 0.75, 1.75, 0.75)
    data.lastSandboxTextScale = data.textScale
    data.faceWidth = 64
    data.camera = {}
    WolfBond.Config.pairedDialoguePortraitWidth = data.cardW
    WolfBond.Config.pairedDialoguePortraitHeight = data.cardH
    WolfBond.Config.pairedDialoguePortraitTextScale = data.textScale
    WolfBond.Config.pairedDialoguePortraitFaceWidth = data.faceWidth
    local panels = WolfBond.PairedDialogue.portraitPanels
    if panels then applyPortraitLayoutToPanels(panels) end
    transmitPortraitLayout(reason or "reset")
    return true
end

local function clampWidgetPosition(x, y, w, h)
    local sw, sh = getScreenSize()
    w = tonumber(w) or 28
    h = tonumber(h) or 28
    x = clampNumber(x, 0, math.max(0, sw - w), sw - w - 24)
    y = clampNumber(y, 0, math.max(0, sh - h), sh - h - 180)
    return math.floor(x), math.floor(y)
end

local function inRect(x, y, rx, ry, rw, rh)
    return x >= rx and y >= ry and x <= rx + rw and y <= ry + rh
end

local function percentFromValue(def, value)
    if not def then return 0 end
    local minValue = tonumber(def.min) or 0
    local maxValue = tonumber(def.max) or 1
    if maxValue <= minValue then return 0 end
    return clampNumber(((tonumber(value) or minValue) - minValue) / (maxValue - minValue), 0, 1, 0)
end

local function valueFromPercent(def, pct)
    pct = clampNumber(pct, 0, 1, 0)
    local minValue = tonumber(def and def.min) or 0
    local maxValue = tonumber(def and def.max) or 1
    local step = tonumber(def and def.step) or 0
    local value = minValue + ((maxValue - minValue) * pct)
    if step > 0 then
        value = math.floor((value / step) + 0.5) * step
    end
    return clampNumber(value, minValue, maxValue, minValue)
end

local function drawPortraitGearGlyph(ui, x, y, size, accent, alpha)
    if not ui then return end
    size = tonumber(size) or 22
    alpha = tonumber(alpha) or 1.0
    accent = accent or { r = 0.78, g = 0.78, b = 0.78 }
    ui:drawRect(x, y, size, size, 0.42 * alpha, 0.025, 0.025, 0.030)
    ui:drawRectBorder(x, y, size, size, 0.82 * alpha, accent.r or 1, accent.g or 1, accent.b or 1)
    local cx = x + math.floor(size / 2)
    local cy = y + math.floor(size / 2)
    ui:drawRect(cx - 1, y + 3, 2, 3, 0.90 * alpha, accent.r or 1, accent.g or 1, accent.b or 1)
    ui:drawRect(cx - 1, y + size - 6, 2, 3, 0.90 * alpha, accent.r or 1, accent.g or 1, accent.b or 1)
    ui:drawRect(x + 3, cy - 1, 3, 2, 0.90 * alpha, accent.r or 1, accent.g or 1, accent.b or 1)
    ui:drawRect(x + size - 6, cy - 1, 3, 2, 0.90 * alpha, accent.r or 1, accent.g or 1, accent.b or 1)
    ui:drawRect(cx - 5, cy - 5, 10, 10, 0.30 * alpha, accent.r or 1, accent.g or 1, accent.b or 1)
    ui:drawRectBorder(cx - 5, cy - 5, 10, 10, 0.86 * alpha, accent.r or 1, accent.g or 1, accent.b or 1)
    ui:drawRect(cx - 2, cy - 2, 4, 4, 0.82 * alpha, 0.02, 0.02, 0.025)
end

local function isUiVisible(panel)
    if not panel then return false end
    if panel.getIsVisible then return panel:getIsVisible() == true end
    if panel.isVisible then return panel:isVisible() == true end
    return panel.visible == true
end

local function releaseUiPanel(panel)
    if not panel then return false end
    pcall(function() if panel.setCapture then panel:setCapture(false) end end)
    panel.dragging = false
    panel.draggingCard = false
    panel.wasDragged = false
    panel.sliderDrag = nil
    panel.dragDef = nil
    if panel.faceModel then
        pcall(function() panel.faceModel:setVisible(false) end)
    end
    pcall(function() panel:setVisible(false) end)
    pcall(function() if panel.removeFromUIManager then panel:removeFromUIManager() end end)
    return true
end

local function hasSessionUi()
    local dialogue = WolfBond.PairedDialogue
    if not dialogue then return false end
    if dialogue.portraitGear or dialogue.portraitLayoutPanel or dialogue.portraitPanels or dialogue.subtitlePanel or dialogue.floatingUiPanel then return true end
    if dialogue.queue and #dialogue.queue > 0 then return true end
    if dialogue.subtitles and #dialogue.subtitles > 0 then return true end
    return false
end

local function selectedPortraitPanel(tab)
    local panels = WolfBond.PairedDialogue and WolfBond.PairedDialogue.portraitPanels or nil
    if not panels then return nil, nil end
    tab = tostring(tab or "layout")

    if tab == "you"
        or tab == "youFace"
        or tab == "youText"
        or tab == "spouseA" then
        return panels.spouseA, "spouseA"
    end

    if tab == "spouse"
        or tab == "spouseFace"
        or tab == "spouseText"
        or tab == "spouseB" then
        return panels.spouseB, "spouseB"
    end

    if tab == "child"
        or tab == "childFace"
        or tab == "childText" then
        return panels.child, "child"
    end

    return nil, nil
end

local function portraitToolKind(tab)
    tab = tostring(tab or "spouseFace")
    if string.find(tab, "Text", 1, true) then return "text" end
    if tab == "layout" then return "layout" end
    return "face"
end

local function setPortraitPanelField(role, key, value)
    local panels = WolfBond.PairedDialogue and WolfBond.PairedDialogue.portraitPanels or nil
    if not panels or not role or not key then return false end
    capturePortraitLayoutFromPanels("before-slider-" .. tostring(key))
    local data = portraitLayoutStore()
    data.custom = true
    data.panels = data.panels or {}
    local bounds = data.panels[role] or getPanelBounds(panels[role])
    if not bounds then return false end
    if key == "x" then bounds.x = tonumber(value) or bounds.x end
    if key == "y" then bounds.y = tonumber(value) or bounds.y end
    if key == "w" then bounds.w = tonumber(value) or bounds.w end
    if key == "h" then bounds.h = tonumber(value) or bounds.h end
    bounds.x, bounds.y, bounds.w, bounds.h = clampPanelBounds(bounds.x, bounds.y, bounds.w, bounds.h)
    data.panels[role] = bounds
    applyPortraitLayoutToPanels(panels)
    transmitPortraitLayout("slider-" .. tostring(role) .. "-" .. tostring(key))
    return true
end

local function setPortraitPanelScale(role, value)
    local panels = WolfBond.PairedDialogue and WolfBond.PairedDialogue.portraitPanels or nil
    if not panels or not role then return false end
    capturePortraitLayoutFromPanels("before-scale")
    local data = portraitLayoutStore()
    data.custom = true
    data.panels = data.panels or {}
    local bounds = data.panels[role] or getPanelBounds(panels[role])
    if not bounds then return false end
    local scale = clampNumber(value, 0.65, 2.40, 1.0)
    bounds.w = PORTRAIT_BASE_W * scale
    bounds.h = PORTRAIT_BASE_H * scale
    bounds.x, bounds.y, bounds.w, bounds.h = clampPanelBounds(bounds.x, bounds.y, bounds.w, bounds.h)
    data.panels[role] = bounds
    applyPortraitLayoutToPanels(panels)
    transmitPortraitLayout("slider-" .. tostring(role) .. "-scale")
    return true
end

local function ensurePortraitLayoutWidgetClasses()
    if WolfBondPortraitGearButton and WolfBondPortraitLayoutPanel then return true end

    if not ISPanel then
        pcall(require, "ISUI/ISPanel")
    end
    if not ISPanel then return false end

    WolfBondPortraitGearButton = ISPanel:derive("WolfBondPortraitGearButton")

    function WolfBondPortraitGearButton:new(x, y)
        local o = ISPanel:new(x, y, FLOATING_GEAR_W, FLOATING_GEAR_H)
        setmetatable(o, self)
        self.__index = self
        o.width = FLOATING_GEAR_W
        o.height = FLOATING_GEAR_H
        o.background = false
        o.dragging = false
        o.wasDragged = false
        o.clickArmed = false
        o.downX = 0
        o.downY = 0
        return o
    end

    function WolfBondPortraitGearButton:initialise()
        ISPanel.initialise(self)
    end

    function WolfBondPortraitGearButton:prerender()
        local c = { r = 0.82, g = 0.86, b = 0.90 }
        self:drawRect(0, 0, self:getWidth(), self:getHeight(), 0.64, 0.018, 0.020, 0.026)
        self:drawRectBorder(0, 0, self:getWidth(), self:getHeight(), 0.92, c.r, c.g, c.b)
        drawPortraitGearGlyph(self, 5, 5, 24, c, 1.0)
        self:drawText("UI", 36, 10, 0.94, 0.94, 0.88, 0.96, UIFont and UIFont.Small or nil)
    end

    function WolfBondPortraitGearButton:isLocalHit(x, y)
        x = tonumber(x) or -9999
        y = tonumber(y) or -9999
        local w = self.getWidth and self:getWidth() or self.width or FLOATING_GEAR_W
        local h = self.getHeight and self:getHeight() or self.height or FLOATING_GEAR_H
        return x >= 0 and y >= 0 and x <= w and y <= h
    end

    function WolfBondPortraitGearButton:onMouseDown(x, y)
        if not self:isLocalHit(x, y) then
            self.dragging = false
            self.wasDragged = false
            self.clickArmed = false
            return false
        end
        self.dragging = true
        self.wasDragged = false
        self.clickArmed = true
        self.downX = tonumber(x) or 0
        self.downY = tonumber(y) or 0
        self.startX = self:getX()
        self.startY = self:getY()
        if self.setCapture then self:setCapture(true) end
        return true
    end

    function WolfBondPortraitGearButton:onMouseMove(dx, dy)
        if self.dragging == true then
            local x, y = clampWidgetPosition((self:getX() or 0) + (tonumber(dx) or 0), (self:getY() or 0) + (tonumber(dy) or 0), self:getWidth(), self:getHeight())
            self:setX(x)
            self:setY(y)
            if math.abs((x or 0) - (self.startX or x)) > 2 or math.abs((y or 0) - (self.startY or y)) > 2 then
                self.wasDragged = true
            end
            return true
        end
        return false
    end

    function WolfBondPortraitGearButton:onMouseMoveOutside(dx, dy)
        return self:onMouseMove(dx, dy)
    end

    function WolfBondPortraitGearButton:onMouseUp(x, y)
        local wasDragging = self.dragging == true
        local clickArmed = self.clickArmed == true
        local releaseInside = self:isLocalHit(x, y)
        self.dragging = false
        self.clickArmed = false
        if self.setCapture then self:setCapture(false) end
        if wasDragging ~= true or clickArmed ~= true then
            return false
        end
        local data = portraitLayoutStore()
        data.gear.x = self:getX()
        data.gear.y = self:getY()
        transmitPortraitLayout("floating-gear-move")
        if self.wasDragged ~= true and releaseInside == true and WolfBond.PairedDialogue and WolfBond.PairedDialogue.togglePortraitLayoutPanel then
            WolfBond.PairedDialogue.togglePortraitLayoutPanel()
        end
        return true
    end

    function WolfBondPortraitGearButton:onMouseUpOutside(x, y)
        local wasDragging = self.dragging == true
        self.dragging = false
        self.clickArmed = false
        if self.setCapture then self:setCapture(false) end
        if wasDragging == true and self.wasDragged == true then
            local data = portraitLayoutStore()
            data.gear.x = self:getX()
            data.gear.y = self:getY()
            transmitPortraitLayout("floating-gear-move-outside")
            return true
        end
        return false
    end

    WolfBondPortraitLayoutPanel = ISPanel:derive("WolfBondPortraitLayoutPanel")

    function WolfBondPortraitLayoutPanel:new(x, y)
        local o = ISPanel:new(x, y, 390, 340)
        setmetatable(o, self)
        self.__index = self
        o.background = false
        o.dragging = false
        o.sliderDragging = nil
        local tab = tostring((portraitLayoutStore().toolbox or {}).tab or "spouseFace")
        local validTabs = {
            youFace = true,
            youText = true,
            spouseFace = true,
            spouseText = true,
            childFace = true,
            childText = true,
        }
        if validTabs[tab] ~= true then tab = "spouseFace" end
        o.selectedTab = tab
        return o
    end

    function WolfBondPortraitLayoutPanel:initialise()
        ISPanel.initialise(self)
    end

    function WolfBondPortraitLayoutPanel:isLocalHit(x, y)
        x = tonumber(x) or -9999
        y = tonumber(y) or -9999
        local w = self.getWidth and self:getWidth() or self.width or 390
        local h = self.getHeight and self:getHeight() or self.height or 300
        return x >= 0 and y >= 0 and x <= w and y <= h
    end

    function WolfBondPortraitLayoutPanel:tabs()
        return {
            { id = "youFace", label = "You face" },
            { id = "youText", label = "You text" },
            { id = "spouseFace", label = "Spouse face" },
            { id = "spouseText", label = "Spouse text" },
            { id = "childFace", label = "Child face" },
            { id = "childText", label = "Child text" },
        }
    end

    function WolfBondPortraitLayoutPanel:tabAt(x, y)
        local tabY = 40
        local tabW = math.floor((self.width - 18) / 2)
        local tabH = 28
        for i, tab in ipairs(self:tabs()) do
            local col = ((i - 1) % 2)
            local row = math.floor((i - 1) / 2)
            local rx = 9 + (col * tabW)
            local ry = tabY + (row * (tabH + 6))
            if inRect(x, y, rx, ry, tabW - 7, tabH) then return tab end
        end
        return nil
    end

    function WolfBondPortraitLayoutPanel:modeAt(x, y)
        return nil
    end

    function WolfBondPortraitLayoutPanel:sliderDefs()
        local sw, sh = getScreenSize()
        if portraitToolKind(self.selectedTab) == "face" then
            return {
                { key = "scale", label = "Box size", min = 0.65, max = 2.40, step = 0.05 },
                { key = "faceWidth", label = "Face slot", min = 44, max = 128, step = 4 },
                { key = "zoom", label = "Zoom", min = 8.0, max = 34.0, step = 0.45 },
                { key = "yoff", label = "Up/Down", min = -1.9, max = 0.4, step = 0.045 },
                { key = "xoff", label = "Left/Right", min = -1.4, max = 1.4, step = 0.045 },
                { key = "dir", label = "Rotate", min = 0, max = 7, step = 1 },
            }
        end
        return {
            { key = "scale", label = "Box size", min = 0.65, max = 2.40, step = 0.05 },
            { key = "textScale", label = "Text size", min = 0.75, max = 1.75, step = 0.05 },
            { key = "x", label = "Box X", min = 0, max = math.max(320, sw - 24), step = 4 },
            { key = "y", label = "Box Y", min = 0, max = math.max(92, sh - 24), step = 4 },
        }
    end

    function WolfBondPortraitLayoutPanel:sliderGeometry(index)
        local rowY = 148 + ((index - 1) * 25)
        local labelW = 116
        local barX = labelW + 16
        local barW = math.max(110, self.width - barX - 18)
        return barX, rowY + 12, barW, 8, rowY
    end

    function WolfBondPortraitLayoutPanel:getSliderAt(x, y)
        for i, def in ipairs(self:sliderDefs()) do
            local barX, barY, barW, barH, rowY = self:sliderGeometry(i)
            if inRect(x, y, 8, rowY - 2, self.width - 16, 30) then
                return def, barX, barW
            end
        end
        return nil
    end

    function WolfBondPortraitLayoutPanel:sliderValue(def)
        local data = portraitLayoutStore()
        local panel, role = selectedPortraitPanel(self.selectedTab)
        if role and panel then
            local b = getPanelBounds(panel)
            if b and def and def.key == "scale" then
                return clampNumber((b.w or PORTRAIT_BASE_W) / PORTRAIT_BASE_W, 0.65, 2.40, 1.0)
            end
            if b and def and b[def.key] ~= nil then return b[def.key] end

            if def and (def.key == "textScale" or def.key == "faceWidth") then
                local style = portraitRoleStyle(role)
                if style[def.key] ~= nil then return style[def.key] end
            end

            local cam = portraitCameraStore(role)
            if def and cam and cam[def.key] ~= nil then return cam[def.key] end
        end
        if def and def.key == "cardW" then return data.cardW end
        if def and def.key == "cardH" then return data.cardH end
        if def and def.key == "textScale" then return data.textScale end
        if def and def.key == "faceWidth" then return data.faceWidth end
        return def and def.min or 0
    end

    function WolfBondPortraitLayoutPanel:setSliderValue(def, value)
        if not def then return false end
        local panel, role = selectedPortraitPanel(self.selectedTab)
        if role and panel and def.key == "scale" then
            return setPortraitPanelScale(role, value)
        end
        if role and panel and (def.key == "x" or def.key == "y" or def.key == "w" or def.key == "h") then
            return setPortraitPanelField(role, def.key, value)
        end
        if role and panel and (def.key == "zoom" or def.key == "xoff" or def.key == "yoff" or def.key == "dir") then
            return setPortraitCameraField(role, def.key, value)
        end
        if role and panel and (def.key == "textScale" or def.key == "faceWidth") then
            local style = portraitRoleStyle(role)
            style[def.key] = clampNumber(value, def.min, def.max, style[def.key])

            if def.key == "faceWidth" and panel.layoutPortraitChildren then
                panel:layoutPortraitChildren()
            end

            transmitPortraitLayout(
                "role-style-" .. tostring(role) .. "-" .. tostring(def.key))
            return true
        end

        local data = portraitLayoutStore()
        if def.key == "cardW" then
            data.cardW = clampNumber(value, def.min, def.max, data.cardW)
            data.custom = false
        elseif def.key == "cardH" then
            data.cardH = clampNumber(value, def.min, def.max, data.cardH)
            data.custom = false
        elseif def.key == "textScale" then
            data.textScale = clampNumber(value, def.min, def.max, data.textScale)
            WolfBond.Config.pairedDialoguePortraitTextScale = data.textScale
        elseif def.key == "faceWidth" then
            data.faceWidth = clampNumber(value, def.min, def.max, data.faceWidth)
            WolfBond.Config.pairedDialoguePortraitFaceWidth = data.faceWidth
        end
        local panels = WolfBond.PairedDialogue.portraitPanels
        if panels then applyPortraitLayoutToPanels(panels) end
        transmitPortraitLayout("slider-" .. tostring(def.key))
        return true
    end

    function WolfBondPortraitLayoutPanel:updateSliderFromMouse(def, barX, barW)
        local mx = self:localMouse()
        local pct = clampNumber((mx - barX) / math.max(1, barW), 0, 1, 0)
        return self:setSliderValue(def, valueFromPercent(def, pct))
    end

    function WolfBondPortraitLayoutPanel:localMouse()
        local mx = getMouseX and getMouseX() or 0
        local my = getMouseY and getMouseY() or 0
        local ax = self.getAbsoluteX and self:getAbsoluteX() or self:getX()
        local ay = self.getAbsoluteY and self:getAbsoluteY() or self:getY()
        return mx - ax, my - ay
    end

    function WolfBondPortraitLayoutPanel:hoverHelpText()
        local x, y = self:localMouse()
        if inRect(x, y, self.width - 78, 5, 68, 24) then return "Lock the layout tools." end
        if self:tabAt(x, y) then return "Pick the card to tune." end
        local mode = self:modeAt(x, y)
        if mode then return "Restore the original preset placement." end
        local def = self:getSliderAt(x, y)
        if def then
            if def.key == "scale" then return "Box size for selected card." end
            if def.key == "textScale" then return "Text size for selected card." end
            if def.key == "faceWidth" then return "Face slot width." end
            if def.key == "zoom" then return "Face zoom." end
            if def.key == "xoff" then return "Face left/right." end
            if def.key == "yoff" then return "Face up/down." end
            if def.key == "dir" then return "Portrait direction." end
            return "Drag or wheel to adjust " .. tostring(def.label or "value") .. "."
        end
        return "Drag panel. Tabs choose target. Sliders save automatically."
    end

    function WolfBondPortraitLayoutPanel:drawTabs(accent)
        local tabY = 40
        local tabW = math.floor((self.width - 18) / 2)
        local tabH = 28
        for i, tab in ipairs(self:tabs()) do
            local col = ((i - 1) % 2)
            local row = math.floor((i - 1) / 2)
            local rx = 9 + (col * tabW)
            local ry = tabY + (row * (tabH + 6))
            local selected = tab.id == self.selectedTab
            local _, tabRole = selectedPortraitPanel(tab.id)
            local c = tabRole and getRoleColor(tabRole) or accent
            self:drawRect(rx, ry, tabW - 7, tabH, selected and 0.58 or 0.24, c.r * 0.18, c.g * 0.18, c.b * 0.18)
            self:drawRectBorder(rx, ry, tabW - 7, tabH, selected and 0.86 or 0.34, c.r, c.g, c.b)
            self:drawTextCentre(tostring(tab.label), rx + ((tabW - 7) / 2), ry + 8, c.r, c.g, c.b, 0.95, UIFont and UIFont.Small or nil)
        end
    end

    function WolfBondPortraitLayoutPanel:drawModeButtons(accent)
    end

    function WolfBondPortraitLayoutPanel:prerender()
        local accent = { r = 0.70, g = 0.76, b = 0.82 }
        self:drawRect(0, 0, self:getWidth(), self:getHeight(), 0.86, 0.016, 0.016, 0.020)
        self:drawRectBorder(0, 0, self:getWidth(), self:getHeight(), 0.96, accent.r, accent.g, accent.b)
        self:drawRect(0, 0, self:getWidth(), 34, 0.72, 0.08, 0.09, 0.10)
        self:drawText("Portrait tools", 12, 9, accent.r, accent.g, accent.b, 0.96, UIFont and UIFont.Small or nil)
        self:drawRect(self.width - 78, 5, 68, 24, 0.38, 0.025, 0.025, 0.03)
        self:drawRectBorder(self.width - 78, 5, 68, 24, 0.72, accent.r, accent.g, accent.b)
        self:drawTextCentre("Lock", self.width - 44, 10, 0.96, 0.96, 0.90, 0.92, UIFont and UIFont.Small or nil)
        self:drawTabs(accent)
        self:drawModeButtons(accent)

        for i, def in ipairs(self:sliderDefs()) do
            local barX, barY, barW, barH, rowY = self:sliderGeometry(i)
            local value = self:sliderValue(def)
            local pct = percentFromValue(def, value)
            self:drawText(tostring(def.label), 12, rowY + 8, 0.90, 0.90, 0.84, 0.96, UIFont and UIFont.Small or nil)
            self:drawRect(barX, barY, barW, barH, 0.50, 0.12, 0.12, 0.13)
            self:drawRect(barX, barY, math.floor(barW * pct), barH, 0.84, accent.r, accent.g, accent.b)
            local knobX = barX + math.floor(barW * pct) - 5
            self:drawRect(knobX, barY - 5, 10, 18, 0.94, math.min(1, accent.r + 0.12), math.min(1, accent.g + 0.12), math.min(1, accent.b + 0.12))
            local label = tostring(math.floor((tonumber(value) or 0) * 100 + 0.5) / 100)
            self:drawText(label, self.width - 58, rowY + 8, 0.74, 0.78, 0.82, 0.92, UIFont and UIFont.Small or nil)
        end

        local helpY = self.height - 38
        self:drawRect(9, helpY, self.width - 18, 24, 0.38, 0.018, 0.020, 0.026)
        self:drawRectBorder(9, helpY, self.width - 18, 24, 0.50, accent.r, accent.g, accent.b)
        self:drawText(tostring(self:hoverHelpText()), 16, helpY + 5, 0.86, 0.86, 0.80, 0.88, UIFont and UIFont.Small or nil)
    end

    function WolfBondPortraitLayoutPanel:onMouseDown(x, y)
        if not self:isLocalHit(x, y) then return false end
        if inRect(x, y, self.width - 78, 5, 68, 24) then
            self:setVisible(false)
            refreshPortraitPanelVisibility()
            return true
        end
        local tab = self:tabAt(x, y)
        if tab then
            self.selectedTab = tab.id
            local data = portraitLayoutStore()
            data.toolbox.tab = self.selectedTab
            transmitPortraitLayout("toolbox-tab")
            return true
        end
        local mode = self:modeAt(x, y)
        if mode then return setPortraitPreset(mode.id, "toolbox-mode-" .. tostring(mode.id)) end
        local def, barX, barW = self:getSliderAt(x, y)
        if def then
            self.sliderDragging = { field = def.key, barX = barX, barW = barW }
            self:updateSliderFromMouse(def, barX, barW)
            if self.setCapture then self:setCapture(true) end
            return true
        end
        if y <= 28 then
            self.dragging = true
            self.dragStartMouseX = getMouseX and getMouseX() or 0
            self.dragStartMouseY = getMouseY and getMouseY() or 0
            self.dragStartX = self:getX()
            self.dragStartY = self:getY()
            if self.setCapture then self:setCapture(true) end
            return true
        end
        return true
    end

    function WolfBondPortraitLayoutPanel:onMouseMove(dx, dy)
        if self.sliderDragging then
            local active = self.sliderDragging
            local def = nil
            for _, d in ipairs(self:sliderDefs()) do if d.key == active.field then def = d end end
            if def then self:updateSliderFromMouse(def, active.barX or 0, active.barW or 1) end
            return true
        end
        if self.dragging == true then
            local mx = getMouseX and getMouseX() or 0
            local my = getMouseY and getMouseY() or 0
            local x, y = clampWidgetPosition((self.dragStartX or self:getX()) + (mx - (self.dragStartMouseX or mx)), (self.dragStartY or self:getY()) + (my - (self.dragStartMouseY or my)), self:getWidth(), self:getHeight())
            self:setX(x)
            self:setY(y)
            local data = portraitLayoutStore()
            data.toolbox.x = x
            data.toolbox.y = y
            return true
        end
        return false
    end

    function WolfBondPortraitLayoutPanel:onMouseMoveOutside(dx, dy)
        return self:onMouseMove(dx, dy)
    end

    function WolfBondPortraitLayoutPanel:onMouseUp(x, y)
        if self.sliderDragging then
            self.sliderDragging = nil
            if self.setCapture then self:setCapture(false) end
            transmitPortraitLayout("toolbox-slider-release")
            return true
        end
        self.dragging = false
        if self.setCapture then self:setCapture(false) end
        local data = portraitLayoutStore()
        data.toolbox.x = self:getX()
        data.toolbox.y = self:getY()
        transmitPortraitLayout("toolbox-move")
        return true
    end

    function WolfBondPortraitLayoutPanel:onMouseUpOutside(x, y)
        local hadDrag = self.dragging == true or self.sliderDragging ~= nil
        self.sliderDragging = nil
        self.dragging = false
        if self.setCapture then self:setCapture(false) end
        if hadDrag == true then
            local data = portraitLayoutStore()
            data.toolbox.x = self:getX()
            data.toolbox.y = self:getY()
            transmitPortraitLayout("toolbox-release-outside")
            return true
        end
        return false
    end

    function WolfBondPortraitLayoutPanel:onMouseWheel(del)
        local x, y = self:localMouse()
        local def = self:getSliderAt(x, y)
        if not def then return true end
        local direction = 1
        if tonumber(del) and tonumber(del) > 0 then direction = -1 end
        local current = self:sliderValue(def)
        self:setSliderValue(def, (tonumber(current) or def.min) + ((def.step or 0.05) * direction))
        return true
    end

    return true
end

function WolfBond.PairedDialogue.ensurePortraitLayoutGear()
    if isWorldUiActive() ~= true then
        if WolfBond.PairedDialogue.destroySessionUi then
            WolfBond.PairedDialogue.destroySessionUi("gear-no-world")
        end
        return false, "no_active_world"
    end
    if not ensurePortraitLayoutWidgetClasses() then return false, "missing_ispanel" end
    WolfBond.Config.pairedDialogueFloatingGearVisible = true

    local data = portraitLayoutStore()
    local sw, sh = getScreenSize()
    local defaultX = sw - FLOATING_GEAR_W - 24
    local defaultY = sh - 220

    if not WolfBond.PairedDialogue.portraitGear then
        local x, y = clampWidgetPosition(data.gear.x or defaultX, data.gear.y or defaultY, FLOATING_GEAR_W, FLOATING_GEAR_H)
        local gear = WolfBondPortraitGearButton:new(x, y)
        local ok, err = pcall(function()
            gear:initialise()
            if gear.instantiate then gear:instantiate() end
            gear:setVisible(true)
            gear:addToUIManager()
            if gear.setAlwaysOnTop then gear:setAlwaysOnTop(true) end
            if gear.bringToTop then gear:bringToTop() end
        end)
        if not ok then
            print("WolfBond_PairedDialogue: portrait floating gear create failed reason=" .. tostring(err))
            return false, "gear_create_failed"
        end
        WolfBond.PairedDialogue.portraitGear = gear
    else
        local gear = WolfBond.PairedDialogue.portraitGear
        if gear.dragging ~= true then
            local x, y = clampWidgetPosition(data.gear.x or gear:getX() or defaultX, data.gear.y or gear:getY() or defaultY, gear:getWidth(), gear:getHeight())
            gear:setX(x)
            gear:setY(y)
        end
        gear:setVisible(true)
        if gear.setAlwaysOnTop then pcall(function() gear:setAlwaysOnTop(true) end) end
    end

    if WolfBond.PairedDialogue.portraitGear and WolfBond.PairedDialogue.portraitGear.bringToTop then
        pcall(function() WolfBond.PairedDialogue.portraitGear:bringToTop() end)
    end
    return true, "gear_visible"
end

function WolfBond.PairedDialogue.togglePortraitLayoutPanel(anchorPanel)
    if isWorldUiActive() ~= true then
        if WolfBond.PairedDialogue.destroySessionUi then
            WolfBond.PairedDialogue.destroySessionUi("toolbox-no-world")
        end
        return false, "no_active_world"
    end
    if not ensurePortraitLayoutWidgetClasses() then return false, "missing_ispanel" end
    local data = portraitLayoutStore()
    local sw, sh = getScreenSize()
    local panelW = 390
    local panelH = 340

    if not WolfBond.PairedDialogue.portraitLayoutPanel then
        local defaultX = sw - panelW - 24
        local defaultY = 80
        if anchorPanel then
            local ax = anchorPanel.getX and anchorPanel:getX() or anchorPanel.x or defaultX
            local ay = anchorPanel.getY and anchorPanel:getY() or anchorPanel.y or defaultY
            local aw = anchorPanel.getWidth and anchorPanel:getWidth() or anchorPanel.width or 292
            defaultX = ax + aw + 8
            if defaultX + panelW > sw then defaultX = ax - panelW - 8 end
            defaultY = ay
        elseif WolfBond.PairedDialogue.portraitGear then
            local gear = WolfBond.PairedDialogue.portraitGear
            local gx = gear.getX and gear:getX() or gear.x or defaultX
            local gy = gear.getY and gear:getY() or gear.y or defaultY
            local gw = gear.getWidth and gear:getWidth() or FLOATING_GEAR_W
            defaultX = gx - panelW - 8
            if defaultX < 0 then defaultX = gx + gw + 8 end
            defaultY = gy
        end
        local x, y = clampWidgetPosition(data.toolbox.x or defaultX, data.toolbox.y or defaultY, panelW, panelH)
        local panel = WolfBondPortraitLayoutPanel:new(x, y)
        local ok, err = pcall(function()
            panel:initialise()
            if panel.instantiate then panel:instantiate() end
            panel:setVisible(true)
            panel:addToUIManager()
        end)
        if not ok then
            print("WolfBond_PairedDialogue: portrait layout panel create failed reason=" .. tostring(err))
            return false, "toolbox_create_failed"
        end
        WolfBond.PairedDialogue.portraitLayoutPanel = panel
    else
        local panel = WolfBond.PairedDialogue.portraitLayoutPanel
        local visible = false
        if panel.getIsVisible then
            visible = panel:getIsVisible() == true
        elseif panel.isVisible then
            visible = panel:isVisible() == true
        else
            visible = panel.visible == true
        end
        local nextVisible = not visible
        if nextVisible then
            local x, y = clampWidgetPosition(data.toolbox.x or panel:getX(), data.toolbox.y or panel:getY(), panel:getWidth(), panel:getHeight())
            panel:setX(x)
            panel:setY(y)
        end
        panel:setVisible(nextVisible)
    end

    WolfBond.PairedDialogue.ensurePortraitLayoutGear()
    if isUiVisible(WolfBond.PairedDialogue.portraitLayoutPanel) and WolfBond.PairedDialogue.ensurePortraitPanels then
        pcall(function() WolfBond.PairedDialogue.ensurePortraitPanels() end)
    end
    refreshPortraitPanelVisibility()
    if WolfBond.PairedDialogue.portraitLayoutPanel and WolfBond.PairedDialogue.portraitLayoutPanel.bringToTop then
        pcall(function() WolfBond.PairedDialogue.portraitLayoutPanel:bringToTop() end)
    end
    return true, "toolbox_toggled"
end

function WolfBond.PairedDialogue.destroySessionUi(reason)
    if WolfBond.PairedDialogue.__sessionUiDestroying == true then return false end
    if hasSessionUi() ~= true then return false end
    WolfBond.PairedDialogue.__sessionUiDestroying = true

    pcall(function()
        if WolfBond.PairedDialogue.portraitPanels then
            capturePortraitLayoutFromPanels("session-ui-cleanup")
        end
    end)

    releaseUiPanel(WolfBond.PairedDialogue.portraitGear)
    WolfBond.PairedDialogue.portraitGear = nil

    releaseUiPanel(WolfBond.PairedDialogue.portraitLayoutPanel)
    WolfBond.PairedDialogue.portraitLayoutPanel = nil

    local panels = WolfBond.PairedDialogue.portraitPanels
    if panels then
        for _, panel in pairs(panels) do
            releaseUiPanel(panel)
        end
    end
    WolfBond.PairedDialogue.portraitPanels = nil

    releaseUiPanel(WolfBond.PairedDialogue.subtitlePanel)
    WolfBond.PairedDialogue.subtitlePanel = nil

    releaseUiPanel(WolfBond.PairedDialogue.floatingUiPanel)
    WolfBond.PairedDialogue.floatingUiPanel = nil
    WolfBond.PairedDialogue.overhead = {}

    WolfBond.PairedDialogue.subtitles = {}
    WolfBond.PairedDialogue.queue = {}
    WolfBond.PairedDialogue.__portraitLayoutGearHeartbeat = 0
    WolfBond.PairedDialogue.__sessionUiDestroying = false

    print("WolfBond_PairedDialogue: session UI cleaned reason=" .. tostring(reason or "unknown") .. " version=v28hs")
    return true
end

function WolfBond.PairedDialogue.applyPortraitGearVisibility()
    if isWorldUiActive() ~= true then
        WolfBond.PairedDialogue.destroySessionUi("apply-no-world")
        return false
    end
    WolfBond.Config.pairedDialogueFloatingGearVisible = true
    WolfBond.PairedDialogue.ensurePortraitLayoutGear()
    refreshPortraitPanelVisibility()
    return true
end

if Events and Events.OnGameStart and WolfBond.PairedDialogue.__portraitLayoutGameStartHooked ~= true then
    Events.OnGameStart.Add(function()
        if WolfBond.PairedDialogue and WolfBond.PairedDialogue.applyPortraitGearVisibility then
            WolfBond.PairedDialogue.applyPortraitGearVisibility()
        end
    end)
    WolfBond.PairedDialogue.__portraitLayoutGameStartHooked = true
end

if Events and Events.OnCreatePlayer and WolfBond.PairedDialogue.__portraitLayoutCreatePlayerHooked ~= true then
    Events.OnCreatePlayer.Add(function()
        if WolfBond.PairedDialogue and WolfBond.PairedDialogue.applyPortraitGearVisibility then
            WolfBond.PairedDialogue.applyPortraitGearVisibility()
        end
    end)
    WolfBond.PairedDialogue.__portraitLayoutCreatePlayerHooked = true
end

if Events and Events.EveryOneMinute and WolfBond.PairedDialogue.__portraitLayoutGearMinuteHooked ~= true then
    Events.EveryOneMinute.Add(function()
        if WolfBond.PairedDialogue and WolfBond.PairedDialogue.applyPortraitGearVisibility and isWorldUiActive() == true then
            pcall(function() WolfBond.PairedDialogue.applyPortraitGearVisibility() end)
        end
    end)
    WolfBond.PairedDialogue.__portraitLayoutGearMinuteHooked = true
end

if Events and Events.OnMainMenuEnter and WolfBond.PairedDialogue.__sessionUiMainMenuHooked ~= true then
    Events.OnMainMenuEnter.Add(function()
        if WolfBond.PairedDialogue and WolfBond.PairedDialogue.destroySessionUi then
            WolfBond.PairedDialogue.destroySessionUi("main-menu-enter")
        end
    end)
    WolfBond.PairedDialogue.__sessionUiMainMenuHooked = true
end

local function ensurePortraitPanelClass()
    if WolfBondUnifiedPortraitPanel then return true end

    if not ISPanel then
        pcall(require, "ISUI/ISPanel")
    end
    if not ISUI3DModel then
        pcall(require, "ISUI/ISUI3DModel")
    end
    if not ISPanel then return false end

    if ISUI3DModel and not WolfBondPortraitFaceModel then
        WolfBondPortraitFaceModel = ISUI3DModel:derive("WolfBondPortraitFaceModel")

        function WolfBondPortraitFaceModel:prerender()
            if getPortraitImagesVisible() ~= true then
                self:setVisible(false)
                return
            end
            ISUI3DModel.prerender(self)
            if self.javaObject and self.javaObject.setAnimate then
                pcall(function() self.javaObject:setAnimate(not isGamePaused()) end)
            end
        end

        function WolfBondPortraitFaceModel:applyPortraitView()
            local role = self.owner and self.owner.slotRole or "spouseB"
            local cam = portraitCameraStore(role)
            pcall(function()
                self:setZoom(cam.zoom or DEFAULT_PORTRAIT_CAMERA.zoom)
                self:setXOffset(cam.xoff or DEFAULT_PORTRAIT_CAMERA.xoff)
                self:setYOffset(cam.yoff or DEFAULT_PORTRAIT_CAMERA.yoff)
                self:setIsometric(false)
                local dir = resolvePortraitDirection(cam.dir)
                if dir then self:setDirection(dir) end
                self:setState("idle")
                if self.setDoRandomExtAnimations then self:setDoRandomExtAnimations(false) end
            end)
        end

        function WolfBondPortraitFaceModel:setPortraitCharacter(character)
            if getPortraitImagesVisible() ~= true then
                self.currentCharacter = character
                self.portraitReady = false
                self:setVisible(false)
                return false
            end
            if not character then
                self.currentCharacter = nil
                self.portraitReady = false
                self:setVisible(false)
                return false
            end

            if self.currentCharacter == character and self.portraitReady == true then
                self:setVisible(true)
                self:applyPortraitView()
                return true
            end

            if self.javaObject == nil and self.instantiate then
                pcall(function() self:instantiate() end)
            end

            local ok = pcall(function()
                self:setCharacter(character)
                self:setVisible(true)
                self:applyPortraitView()
            end)
            if not ok then
                local desc = nil
                pcall(function()
                    if character.getDescriptor then desc = character:getDescriptor() end
                end)
                if desc and self.setSurvivorDesc then
                    ok = pcall(function()
                        self:setSurvivorDesc(desc)
                        self:setVisible(true)
                        self:applyPortraitView()
                    end)
                end
            end
            if not ok then
                self.currentCharacter = nil
                self.portraitReady = false
                self:setVisible(false)
            else
                self.currentCharacter = character
                self.portraitReady = true
            end
            return ok == true
        end

        function WolfBondPortraitFaceModel:onMouseDown(x, y)
            if self.owner and self.owner.beginCardDrag then
                return self.owner:beginCardDrag()
            end
            return true
        end

        function WolfBondPortraitFaceModel:onMouseMove(dx, dy)
            if self.owner and self.owner.onMouseMove then
                return self.owner:onMouseMove(dx, dy)
            end
            return false
        end

        function WolfBondPortraitFaceModel:onMouseMoveOutside(dx, dy)
            return self:onMouseMove(dx, dy)
        end

        function WolfBondPortraitFaceModel:onMouseUp(x, y)
            if self.owner and self.owner.onMouseUp then
                return self.owner:onMouseUp(x, y)
            end
            return true
        end

        function WolfBondPortraitFaceModel:onMouseUpOutside(x, y)
            return self:onMouseUp(x, y)
        end

        function WolfBondPortraitFaceModel:new(x, y, width, height, owner)
            local o = ISUI3DModel.new(self, x, y, width, height)
            setmetatable(o, self)
            self.__index = self
            o.owner = owner
            o.currentCharacter = nil
            o.portraitReady = false
            o.background = false
            o.borderColor = { r = 0, g = 0, b = 0, a = 0 }
            o.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
            return o
        end
    end

    WolfBondUnifiedPortraitPanel = ISPanel:derive("WolfBondUnifiedPortraitPanel")

    function WolfBondUnifiedPortraitPanel:initialise()
        ISPanel.initialise(self)
    end

    function WolfBondUnifiedPortraitPanel:createChildren()
        ISPanel.createChildren(self)
        if self.ensureFaceModel then self:ensureFaceModel() end
        self:layoutPortraitChildren()
    end

    function WolfBondUnifiedPortraitPanel:ensureFaceModel()
        if self.faceModel or not WolfBondPortraitFaceModel then return self.faceModel end
        local faceW = getPortraitFaceWidth(self.slotRole)
        local model = WolfBondPortraitFaceModel:new(14, 14, math.max(24, faceW - 4), math.max(24, self.height - 28), self)
        self.faceModel = model
        self:addChild(model)
        model:setVisible(false)
        return model
    end

    function WolfBondUnifiedPortraitPanel:new(x, y, w, h, slotRole)
        local o = ISPanel:new(x, y, w, h)
        setmetatable(o, self)
        self.__index = self
        o.slotRole = tostring(slotRole or "spouseA")
        o.line = nil
        o.lastLine = nil
        o.lastCharacter = nil
        o.background = false
        o.moveWithMouse = false
        o.draggingCard = false
        o.wasDragged = false
        return o
    end

    function WolfBondUnifiedPortraitPanel:layoutPortraitChildren()
        local faceW = getPortraitFaceWidth(self.slotRole)
        local w = self:getWidth()
        local h = self:getHeight()
        if faceW > w - 150 then faceW = math.max(44, w - 150) end
        local faceModel = self.faceModel or (self.ensureFaceModel and self:ensureFaceModel()) or nil
        if faceModel then
            if getPortraitImagesVisible() ~= true then
                faceModel:setVisible(false)
                return
            end
            faceModel:setX(14)
            faceModel:setY(14)
            faceModel:setWidth(math.max(24, faceW - 4))
            faceModel:setHeight(math.max(24, h - 28))
            faceModel:applyPortraitView()
        end
    end

    function WolfBondUnifiedPortraitPanel:setPortraitCharacter(character)
        self.lastCharacter = character
        if getPortraitImagesVisible() ~= true then
            if self.faceModel then self.faceModel:setVisible(false) end
            return false
        end
        local faceModel = self.faceModel or (self.ensureFaceModel and self:ensureFaceModel()) or nil
        if faceModel and faceModel.setPortraitCharacter then
            return faceModel:setPortraitCharacter(character)
        end
        return false
    end

    function WolfBondUnifiedPortraitPanel:setLine(character, text, role, remoteName)
        local key = remoteName and "tddup_radio_remote" or (WolfBond.getCharacterKey and WolfBond.getCharacterKey(character) or tostring(character))
        local name = remoteName or dialogueSpeakerDisplayName(character, role or self.slotRole)
        local holdTicks = tonumber(WolfBond.Config.pairedDialoguePortraitTicks) or 150
        local fadeTicks = tonumber(WolfBond.Config.pairedDialoguePortraitFadeTicks) or 40
        if holdTicks < 48 then holdTicks = 48 end
        if holdTicks > 360 then holdTicks = 360 end
        if fadeTicks < 12 then fadeTicks = 12 end
        if fadeTicks > 120 then fadeTicks = 120 end

        local now = tonumber(WolfBond.PairedDialogue.tick) or 0
        self.line = {
            key = tostring(key or "unknown"),
            remoteRadio = remoteName ~= nil,
            name = tostring(name or "Spouse"),
            text = tostring(text or ""),
            role = tostring(role or self.slotRole or "spouseA"),
            emotion = detectFloatingEmotion(text, role),
            color = getRoleColor(role),
            fadeStartTick = now + holdTicks,
            expireTick = now + holdTicks + fadeTicks,
            fadeTicks = fadeTicks
        }
        self.lastLine = self.line
        self.lastCharacter = character
        if remoteName then
            -- No live actor or private body snapshot yet. Use the existing initial tile.
            if self.faceModel then
                self.faceModel.currentCharacter=nil
                self.faceModel.portraitReady=false
                self.faceModel:setVisible(false)
            end
        else
            self:setPortraitCharacter(character)
        end
        self:layoutPortraitChildren()
        self:setVisible(true)
        if self.bringToTop then pcall(function() self:bringToTop() end) end
    end

    function WolfBondUnifiedPortraitPanel:update()
        ISPanel.update(self)
        if self.line and self.line.layoutPreview == true and not isPortraitLayoutPanelVisible() then
            self.line = nil
            self:setVisible(false)
            return
        end
        if not self.line then
            if isPortraitLayoutPanelVisible() and self.lastLine then
                self.line = self.lastLine
                self:setPortraitCharacter(self.lastCharacter)
                self:setVisible(true)
            end
            return
        end
        local now = tonumber(WolfBond.PairedDialogue.tick) or 0
        if now > (tonumber(self.line.expireTick) or 0) then
            if isPortraitLayoutPanelVisible() and self.lastLine then
                self.line = self.lastLine
                self:setPortraitCharacter(self.lastCharacter)
                self:setVisible(true)
            else
                self.line = nil
                self:setVisible(false)
            end
        end
    end

    function WolfBondUnifiedPortraitPanel:isGearHot(x, y)
        if WolfBond.Config.pairedDialoguePortraitGearVisible == false then return false end
        x = tonumber(x) or -9999
        y = tonumber(y) or -9999
        if x < 0 or y < 0 or x > self:getWidth() or y > self:getHeight() then return false end
        local size = 22
        local gx = math.max(0, self:getWidth() - size - 6)
        local gy = 6
        return x >= gx and y >= gy and x <= gx + size and y <= gy + size
    end

    function WolfBondUnifiedPortraitPanel:isPortraitToggleHot(x, y)
        x = tonumber(x) or -9999
        y = tonumber(y) or -9999
        if x < 0 or y < 0 or x > self:getWidth() or y > self:getHeight() then return false end
        local size = 22
        local toggleW = 42
        local gx = math.max(0, self:getWidth() - size - 6)
        local tx = math.max(0, gx - toggleW - 6)
        local ty = 6
        return x >= tx and y >= ty and x <= tx + toggleW and y <= ty + size
    end

    function WolfBondUnifiedPortraitPanel:drawEmbeddedGear(accent, alpha)
        if WolfBond.Config.pairedDialoguePortraitGearVisible == false then return end
        local size = 22
        local x = math.max(0, self:getWidth() - size - 6)
        local y = 6
        drawPortraitGearGlyph(self, x, y, size, accent or { r = 0.78, g = 0.78, b = 0.78 }, tonumber(alpha) or 1.0)
    end

    function WolfBondUnifiedPortraitPanel:drawPortraitToggle(accent, alpha)
        local size = 22
        local toggleW = 42
        local gx = math.max(0, self:getWidth() - size - 6)
        local x = math.max(0, gx - toggleW - 6)
        local y = 6
        alpha = tonumber(alpha) or 1.0
        accent = accent or { r = 0.78, g = 0.78, b = 0.78 }
        local enabled = getPortraitImagesVisible()
        local fillAlpha = enabled and 0.42 or 0.24
        self:drawRect(x, y, toggleW, size, fillAlpha * alpha, 0.025, 0.025, 0.030)
        self:drawRectBorder(x, y, toggleW, size, 0.72 * alpha, accent.r or 1, accent.g or 1, accent.b or 1)
        self:drawTextCentre(enabled and "Face" or "Text", x + math.floor(toggleW / 2), y + 6, 0.92, 0.92, 0.86, 0.92 * alpha, UIFont and UIFont.Small or nil)
    end

    function WolfBondUnifiedPortraitPanel:onMouseDown(x, y)
        if self:isPortraitToggleHot(x, y) then
            setPortraitImagesVisible(not getPortraitImagesVisible(), "card-toggle")
            return true
        end
        if self:isGearHot(x, y) then
            if WolfBond.PairedDialogue and WolfBond.PairedDialogue.togglePortraitLayoutPanel then
                WolfBond.PairedDialogue.togglePortraitLayoutPanel(self)
            end
            return true
        end
        return self:beginCardDrag()
    end

    function WolfBondUnifiedPortraitPanel:beginCardDrag()
        self.draggingCard = true
        self.wasDragged = false
        self.dragStartMouseX = getMouseX and getMouseX() or 0
        self.dragStartMouseY = getMouseY and getMouseY() or 0
        self.dragStartX = self:getX()
        self.dragStartY = self:getY()
        if self.setCapture then self:setCapture(true) end
        return true
    end

    function WolfBondUnifiedPortraitPanel:onMouseMove(dx, dy)
        if self.draggingCard == true then
            local mx = getMouseX and getMouseX() or 0
            local my = getMouseY and getMouseY() or 0
            local x, y = clampPanelBounds((self.dragStartX or self:getX()) + (mx - (self.dragStartMouseX or mx)), (self.dragStartY or self:getY()) + (my - (self.dragStartMouseY or my)), self:getWidth(), self:getHeight())
            self:setX(x)
            self:setY(y)
            if math.abs((x or 0) - (self.dragStartX or x)) > 2 or math.abs((y or 0) - (self.dragStartY or y)) > 2 then
                self.wasDragged = true
            end
            return true
        end
        return false
    end

    function WolfBondUnifiedPortraitPanel:onMouseMoveOutside(dx, dy)
        return self:onMouseMove(dx, dy)
    end

    function WolfBondUnifiedPortraitPanel:onMouseUp(x, y)
        if self.draggingCard == true then
            self.draggingCard = false
            if self.setCapture then self:setCapture(false) end
            if self.wasDragged == true then
                capturePortraitLayoutFromPanels("card-drag")
            end
            return true
        end
        if self.setCapture then self:setCapture(false) end
        return true
    end

    function WolfBondUnifiedPortraitPanel:onMouseUpOutside(x, y)
        return self:onMouseUp(x, y)
    end

    function WolfBondUnifiedPortraitPanel:prerender()
        local line = self.line or (isPortraitLayoutPanelVisible() and self.lastLine) or nil
        if not line then return end
        if not self.line then self.line = line end

        local now = tonumber(WolfBond.PairedDialogue.tick) or 0
        local alpha = 1.0
        if isPortraitLayoutPanelVisible() then
            alpha = 1.0
        elseif now >= (tonumber(line.fadeStartTick) or 0) then
            local remaining = (tonumber(line.expireTick) or now) - now
            alpha = remaining / (tonumber(line.fadeTicks) or 40)
            if alpha < 0 then alpha = 0 end
            if alpha > 1 then alpha = 1 end
        end
        if alpha <= 0 then return end

        local w = self:getWidth()
        local h = self:getHeight()
        local c = line.color or getRoleColor(line.role)
        local bg = blendSubtitleBackground({ r = 0.025, g = 0.025, b = 0.03 }, getSubtitleEmotionBackground(line.emotion, line.role), 0.72)
        local showFace = getPortraitImagesVisible()
        local role = tostring(line.role or self.slotRole or "spouseB")
        local faceW = showFace and getPortraitFaceWidth(role) or 0
        if faceW > w - 150 then faceW = math.max(44, w - 150) end

        self:drawRect(0, 0, w, h, 0.66 * alpha, bg.r, bg.g, bg.b)
        self:drawRectBorder(0, 0, w, h, 0.88 * alpha, c.r or 1, c.g or 1, c.b or 1)
        if showFace == true then
            self:drawRect(12, 12, faceW, h - 24, 0.22 * alpha, c.r or 1, c.g or 1, c.b or 1)
            self:drawRectBorder(12, 12, faceW, h - 24, 0.72 * alpha, c.r or 1, c.g or 1, c.b or 1)
        elseif self.faceModel then
            self.faceModel:setVisible(false)
        end
        self:drawPortraitToggle(c, alpha)
        self:drawEmbeddedGear(c, alpha)
        self.__renderAlpha = alpha
    end

    function WolfBondUnifiedPortraitPanel:render()
        local line = self.line or (isPortraitLayoutPanelVisible() and self.lastLine) or nil
        if not line then return end
        if not self.line then self.line = line end

        local alpha = tonumber(self.__renderAlpha) or 1.0
        local w = self:getWidth()
        local h = self:getHeight()
        local c = line.color or getRoleColor(line.role)
        local role = tostring(line.role or self.slotRole or "spouseB")
        local font = getPortraitFont(role)
        local smallFont = getPortraitSmallFont(role)
        local fontH = getFontHeightSafe(font)
        local smallH = getFontHeightSafe(smallFont)
        local showFace = getPortraitImagesVisible()
        local faceW = showFace and getPortraitFaceWidth(role) or 0
        if faceW > w - 150 then faceW = math.max(44, w - 150) end
        local textX = showFace and (24 + faceW) or 18
        local textW = math.max(180, w - textX - 14)
        local initial = string.sub(tostring(line.name or "?"), 1, 1)
        if initial == "" then initial = "?" end

        local faceReady = not line.remoteRadio and self.faceModel and self.faceModel.portraitReady == true and self.faceModel.currentCharacter ~= nil
        if showFace == true and not faceReady then
            local initialW = measureTextSafe(font, initial)
            self:drawText(initial, 12 + math.floor((faceW - initialW) / 2), math.floor((h - fontH) / 2), c.r or 1, c.g or 1, c.b or 1, alpha, font)
        end
        local fallbackName = tostring(line.role or self.slotRole or "") == "child"
            and "Child" or "Spouse"
        self:drawText(tostring(line.name or fallbackName), textX, 14,
            c.r or 1, c.g or 1, c.b or 1, alpha, smallFont)

        local wrapped = wrapText(font, line.text or "", textW)
        local y = 14 + smallH + 8
        local lineStep = fontH + 5
        local maxLines = math.floor(math.max(1, h - y - 8) / lineStep)
        if maxLines < 1 then maxLines = 1 end
        if maxLines > 4 then maxLines = 4 end
        for i = 1, #wrapped do
            if i > maxLines then break end
            self:drawText(tostring(wrapped[i]), textX + 1, y + 1, 0, 0, 0, alpha * 0.82, font)
            self:drawText(tostring(wrapped[i]), textX, y, 0.94, 0.94, 0.90, alpha, font)
            y = y + lineStep
        end
    end

    return true
end

layoutPortraitPanels = function()
    if isWorldUiActive() ~= true then
        if WolfBond.PairedDialogue and WolfBond.PairedDialogue.destroySessionUi then
            WolfBond.PairedDialogue.destroySessionUi("layout-no-world")
        end
        return
    end
    local panels = WolfBond.PairedDialogue.portraitPanels
    if not panels then return end

    applyPortraitLayoutToPanels(panels)
    if WolfBond.PairedDialogue and WolfBond.PairedDialogue.ensurePortraitLayoutGear then
        WolfBond.PairedDialogue.ensurePortraitLayoutGear()
    end
end

function WolfBond.PairedDialogue.ensurePortraitPanels()
    if isWorldUiActive() ~= true then
        if WolfBond.PairedDialogue.destroySessionUi then
            WolfBond.PairedDialogue.destroySessionUi("panels-no-world")
        end
        return false, "no_active_world"
    end
    if not ensurePortraitPanelClass() then return false, "missing_ispanel" end
    if WolfBond.PairedDialogue.portraitPanels then
        layoutPortraitPanels()
        return true, "existing"
    end

    local panels = {
        spouseA = WolfBondUnifiedPortraitPanel:new(24, 24, 520, 112, "spouseA"),
        child = WolfBondUnifiedPortraitPanel:new(24, 148, 520, 112, "child"),
        spouseB = WolfBondUnifiedPortraitPanel:new(24, 272, 520, 112, "spouseB")
    }

    local ok, err = pcall(function()
        for _, panel in pairs(panels) do
            panel:initialise()
            if panel.instantiate then panel:instantiate() end
            panel:setVisible(false)
            panel:addToUIManager()
        end
    end)
    if not ok then
        print("WolfBond_PairedDialogue: portrait panel create failed reason=" .. tostring(err))
        return false, "portrait_panel_create_failed"
    end

    WolfBond.PairedDialogue.portraitPanels = panels
    layoutPortraitPanels()
    print("WolfBond_PairedDialogue: unified portrait panels registered version=hf67g3i2-six-tab-role-style floatingUILauncherAlwaysAvailable=true directCardDrag=true portraitImagesToggle=true sliderTools=true embeddedGear=true portraitClickFix=true portraitPreviewFaces=true floatingGearStrictClick=true faceModel=" .. tostring(WolfBondPortraitFaceModel ~= nil))
    return true, "created"
end

local function addPortraitLine(character, text, role, remoteName)
    if not character and not remoteName then return false, "missing_character" end
    hideSubtitlePanelForFloatingMode()

    local panelOk, panelReason = WolfBond.PairedDialogue.ensurePortraitPanels()
    if not panelOk then return false, panelReason end

    local normalizedRole = normalizeRoleAlias(role) or "spouseA"
    local panels = WolfBond.PairedDialogue.portraitPanels
    local panel = panels and panels[normalizedRole] or nil
    if not panel then panel = panels and panels.spouseB or nil end
    if not panel then return false, "portrait_panel_missing" end

    layoutPortraitPanels()
    panel:setLine(character, text, normalizedRole, remoteName)
    return true, "portrait_panel_" .. tostring(normalizedRole)
end


-- Retained as a no-op compatibility entry point for old debug builds that
-- registered drawSubtitles directly. v25c7 uses an ISPanel instance instead.
function WolfBond.PairedDialogue.drawSubtitles()
    WolfBond.PairedDialogue.ensureSubtitlePanel()
end

-- Panel is created lazily on the first subtitle line, after the in-world UI is ready.
local function characterDistance(a, b)
    local ax, ay = getActorCoordinates(a)
    local bx, by = getActorCoordinates(b)
    if not ax or not ay or not bx or not by then return nil end
    local dx = ax - bx
    local dy = ay - by
    return math.sqrt(dx * dx + dy * dy)
end

local function dialogueActorSquare(character)
    if not character or not character.getSquare then return nil end
    local ok, sq = pcall(function() return character:getSquare() end)
    if ok then return sq end
    return nil
end

local function dialogueSquareBuilding(square)
    if not square or not square.getBuilding then return nil end
    local ok, building = pcall(function() return square:getBuilding() end)
    if ok then return building end
    return nil
end

local function dialogueSquareOutside(square)
    if not square then return nil end
    if square.isOutside then
        local ok, outside = pcall(function() return square:isOutside() end)
        if ok then return outside and true or false end
    end
    if square.getRoom then
        local ok, room = pcall(function() return square:getRoom() end)
        if ok then return room == nil end
    end
    return nil
end

local function dialogueActorFloor(character)
    if not character or not character.getZ then return nil end
    local ok, z = pcall(function() return character:getZ() end)
    if not ok then return nil end
    local n = tonumber(z)
    return n
end

function WolfBond.PairedDialogue.isSceneProximityOk(pairRecord)
    if WolfBond.Config.pairedDialogueProximityGuard ~= true then return true, "disabled" end
    if not pairRecord then return false, "missing_pair" end

    local spouseA = nil
    local spouseB = nil
    if WolfBond.BondIdentity and WolfBond.BondIdentity.findCharacterByKey then
        local okA, valueA = pcall(function()
            return WolfBond.BondIdentity.findCharacterByKey(pairRecord.spouseAKey)
        end)
        local okB, valueB = pcall(function()
            return WolfBond.BondIdentity.findCharacterByKey(pairRecord.spouseBKey)
        end)
        if okA then spouseA = valueA end
        if okB then spouseB = valueB end
    end

    -- Fail closed: a missing identity must never turn into remote dialogue.
    if not spouseA or not spouseB then return false, "missing_actor" end

    local dist = characterDistance(spouseA, spouseB)
    if not dist then return false, "missing_distance" end

    local zA = dialogueActorFloor(spouseA)
    local zB = dialogueActorFloor(spouseB)
    if zA and zB and math.abs(zA - zB) > 0.10 then
        return false, "different_floor:" .. tostring(zA) .. ":" .. tostring(zB)
    end

    local maxDist = tonumber(WolfBond.Config.pairedDialogueMaxSceneDistance) or 6.0
    if dist > maxDist then
        return false, "distance_exceeded:" .. tostring(dist)
    end

    local sqA = dialogueActorSquare(spouseA)
    local sqB = dialogueActorSquare(spouseB)
    local outsideA = dialogueSquareOutside(sqA)
    local outsideB = dialogueSquareOutside(sqB)
    local crossMax = tonumber(WolfBond.Config.pairedDialogueCrossBoundaryDistance) or 2.5

    -- Indoor <-> outdoor speech is allowed only at doorway-close distance.
    if outsideA ~= nil and outsideB ~= nil and outsideA ~= outsideB and dist > crossMax then
        return false, "indoor_outdoor_boundary:" .. tostring(dist)
    end

    -- Two indoor actors in different buildings cannot hold a paired conversation.
    if outsideA == false and outsideB == false then
        local buildingA = dialogueSquareBuilding(sqA)
        local buildingB = dialogueSquareBuilding(sqB)
        if buildingA and buildingB and buildingA ~= buildingB then
            return false, "different_buildings:" .. tostring(dist)
        end
    end

    return true, "ok:" .. tostring(dist)
end

function WolfBond.PairedDialogue.cancelCurrentScene(reason, item)
    local sceneId = item and item.sceneId or "unknown"
    local pairId = item and item.pairId or "unknown"
    WolfBond.PairedDialogue.queue = {}
    WolfBond.PairedDialogue.subtitles = WolfBond.PairedDialogue.subtitles or {}

    -- HF67G3M38: cancellation must be silent.  Speaking a "stay close" line
    -- after proximity has already failed creates telepathic spouse dialogue.
    print("WolfBond_PairedDialogue: scene canceled " .. tostring(sceneId) .. " pair=" .. tostring(pairId) .. " reason=" .. tostring(reason) .. " silent=true")
end

function WolfBond.PairedDialogue.describeActor(character)
    local active = getActivePlayerSafe()
    local info = {
        name = character and WolfBond.getDisplayName and WolfBond.getDisplayName(character) or "nil",
        key = character and WolfBond.getCharacterKey and WolfBond.getCharacterKey(character) or "nil",
        isActive = sameCharacter(character, active),
        object = tostring(character),
        class = "nil"
    }

    if character and character.getClass then
        local ok, cls = pcall(function() return character:getClass() end)
        if ok and cls then info.class = tostring(cls) end
    end

    if character and character.isLocalPlayer then
        local ok, value = pcall(function() return character:isLocalPlayer() end)
        if ok then info.isLocalPlayer = value and true or false end
    end

    return info
end

local function sayWithHalo(character, text)
    if not character or text == nil then return false, "missing_character_or_text" end
    if not HaloTextHelper or not HaloTextHelper.addText then return false, "halo_unavailable" end

    local ok, err = pcall(function()
        HaloTextHelper.addText(character, tostring(text), HaloTextHelper.getColorWhite())
    end)
    if ok then return true, "halo" end
    return false, tostring(err)
end

local function sayDirect(character, text, isActive)
    if not character or text == nil then return false, "missing_character_or_text" end
    local line = tostring(text)

    if character.Say then
        local ok, err = pcall(function() character:Say(line) end)
        if ok then return true, "vanilla_say" end
        local low = string.lower(tostring(err))
        if not string.find(low, "attempt to call") then
            return false, tostring(err)
        end
    end

    if character.say then
        local ok, err = pcall(function() character:say(line) end)
        if ok then return true, "vanilla_say_lower" end
        return false, tostring(err)
    end

    return false, "say_unavailable"
end

function resolveDialogueDisplayMode()
    if WolfBond.DialogueOptions and WolfBond.DialogueOptions.getDisplayMode then
        local ok, mode = pcall(WolfBond.DialogueOptions.getDisplayMode)
        if ok and mode then
            mode = string.lower(tostring(mode))
            if mode == "portrait" or mode == "facechat" or mode == "face_chat" then return "portrait" end
            if mode == "floating" or mode == "overhead" or mode == "say" then return "floating" end
            return "subtitle"
        end
    end

    -- HF67F: stale pre-world ModOptions values are bootstrap-only diagnostics.
    -- Once this renderer is live, the current resolved/Sandbox-backed config wins.
    local displayMode = string.lower(tostring(WolfBond.Config.pairedDialogueDisplayMode or "subtitle"))
    if displayMode == "portrait" or displayMode == "facechat" or displayMode == "face_chat" then return "portrait" end
    if displayMode == "floating" or displayMode == "overhead" or displayMode == "say" then return "floating" end
    return "subtitle"
end

-- A named radio contact is a presentation-only speaker, never a world actor.
function WolfBond.PairedDialogue.sayRemoteRadio(name, text)
    name=tostring(name or "Radio contact")
    local mode=resolveDialogueDisplayMode()
    local ok,reason
    if mode=="subtitle" then
        ok,reason=addSubtitle(nil,text,"spouseB",name)
    else
        -- Floating speech has no remote world coordinates: use a temporary portrait card.
        ok,reason=addPortraitLine(nil,text,"spouseB",name)
    end
    print("[TDDUP HF94 R10 RadioSurface] role=spouseB name="..name.." mode="..mode.." result="..tostring(reason))
    return ok,reason
end

function WolfBond.PairedDialogue.sayImmediate(character, text, role)
    if WolfBond.PairedDialogue.isPassiveOrderSpeechSuspended() then
        floatTrace("ROUTE_BLOCK", "reason=passive_order_suspended role=" .. tostring(role), 10)
        return false, "passive_order_suspended"
    end
    if not character then
        floatTrace("ROUTE_BLOCK", "reason=missing_speaker role=" .. tostring(role), 10)
        return false, "missing_speaker"
    end
    local requestedRole = normalizeRoleAlias(role)
    role = WolfBond.PairedDialogue.resolveRoleForCharacter(character, role)

    local displayMode = resolveDialogueDisplayMode()
    if displayMode == "floating" then
        floatTrace("ROUTE", "mode=" .. tostring(displayMode)
            .. " role=" .. tostring(role)
            .. " requestedRole=" .. tostring(requestedRole)
            .. " actorIsActive=" .. tostring(character == getActivePlayerSafe())
            .. " actor=" .. tostring(character), 18)
    elseif WolfBond.PairedDialogue._floatReportedNonFloating ~= true then
        WolfBond.PairedDialogue._floatReportedNonFloating = true
        floatTrace("MODE", "notFloating=" .. tostring(displayMode)
            .. " config=" .. tostring(WolfBond.Config.pairedDialogueDisplayMode), 1)
    end

    -- v1.1.18: restore the v1.0.1 speaker-first behavior.  The live
    -- character supplied by a scene or command is authoritative.  Phase A
    -- unconditionally substituted a pair-record lookup for *every* line;
    -- that lookup can resolve to the original/local player rather than the
    -- visible spouse shell and make her floating reply disappear.
    --
    -- Only repair a known bad active-player/spouse-role mismatch.  In Direct
    -- Control the spouse herself can be active, so identity must be checked
    -- against the pair's stable key rather than assuming active = spouseA.
    if (displayMode == "floating" or displayMode == "portrait") and requestedRole
        and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord
        and WolfBond.PairedDialogue.resolveSpeaker then
        local okPair, pairRecord = pcall(function()
            return WolfBond.BondIdentity.getActivePairRecord()
        end)
        if okPair and pairRecord then
            local wantedKey = requestedRole == "spouseB" and pairRecord.spouseBKey
                or requestedRole == "spouseA" and pairRecord.spouseAKey
                or nil
            local suppliedKey = nil
            if WolfBond.getCharacterKey then
                local okKey, found = pcall(WolfBond.getCharacterKey, character)
                if okKey then suppliedKey = found end
            end
            local active = getActivePlayerSafe()
            local clearlyWrongActor = wantedKey ~= nil and suppliedKey ~= nil
                and tostring(wantedKey) ~= tostring(suppliedKey)
                and character == active
            if clearlyWrongActor then
                local replacement = nil
                local source = nil
                -- For a spouseB reply the live Core NPC actor is more reliable
                -- than a saved pair lookup, which may be the stale actor that
                -- originally caused the misroute.
                if requestedRole == "spouseB" and TDDUPCompanionCore
                    and TDDUPCompanionCore.state then
                    local npc = TDDUPCompanionCore.state.npc
                    if npc and npc ~= character then
                        replacement = npc
                        source = "core_live_spouse"
                    end
                end
                if not replacement then
                    local okSpeaker, speaker = pcall(function()
                        return WolfBond.PairedDialogue.resolveSpeaker(pairRecord, requestedRole)
                    end)
                    if okSpeaker and speaker and speaker ~= character then
                        replacement = speaker
                        source = "bond_identity"
                    end
                end
                if replacement then
                    print("[TDDUP FloatSurface v1.1.18] repairedWrongSpeaker"
                        .. " requestedRole=" .. tostring(requestedRole)
                        .. " suppliedKey=" .. tostring(suppliedKey)
                        .. " wantedKey=" .. tostring(wantedKey)
                        .. " source=" .. tostring(source))
                    character = replacement
                end
            end
        end
    end
    -- Keep the requested relationship/portrait lane even if a stale character
    -- key temporarily prevents the identity mapper from recognizing the actor.
    role = requestedRole or role

    if displayMode == "portrait" then
        return addPortraitLine(character, text, role)
    end

    if displayMode ~= "floating" then
        return addSubtitle(character, text, role)
    end

    local active = getActivePlayerSafe()
    -- Inactive adopted IsoPlayer shells can share a cached/legacy WolfBond
    -- identity key with the active actor.  Key equality is not proof that
    -- B42's *actual local player object* owns native speech.
    local isActive = character == active
    if not isActive and sameCharacter(character, active) then
        print("[TDDUP FloatSurface v1.1.18] keyAliasCollision role="
            .. tostring(role) .. " nativeSaySuppressed=true")
    end

    -- Phase A v1.1.14 actor-aware Floating:
    -- B42 native Say() is safe only for the current active/local player.  Calling
    -- Say() on the inactive spouse shell visually re-homes the bubble to player 0,
    -- which makes both partners appear to speak over the same body.
    --
    -- Active actor   -> native Say() first (vanilla bubble, correct owner)
    -- Inactive actor -> WolfBond custom overhead only (real actor coordinates)
    -- Portrait/subtitle never use native Say().
    if isActive then
        local directOk, directReason = sayDirect(character, text, true)
        print("[TDDUP FloatSurface v1.1.18] activeNativeSay"
            .. " role=" .. tostring(role)
            .. " speaker=" .. tostring(dialogueSpeakerDisplayName(character, role))
            .. " ok=" .. tostring(directOk)
            .. " reason=" .. tostring(directReason))
        if directOk then
            return true, tostring(directReason) .. "_floating_active"
        end

        local customOk, customReason = addCustomOverhead(character, text, role)
        if customOk then
            return true, tostring(customReason) .. "_active_after_say_fail"
        end

        local subtitleOk, subtitleReason = addSubtitle(character, text, role)
        if subtitleOk then
            return true, tostring(subtitleReason) .. "_after_active_floating_fail"
        end
        return false, tostring(directReason) .. "|" .. tostring(customReason) .. "|" .. tostring(subtitleReason)
    end

    -- Never call native Say() for an inactive spouse.  A wrong-owner bubble is
    -- worse than a graceful fallback because it reverses who the player thinks
    -- is speaking.
    local customOk, customReason = addCustomOverhead(character, text, role)
    print("[TDDUP FloatSurface v1.1.18] inactiveAnchored"
        .. " role=" .. tostring(role)
        .. " speaker=" .. tostring(dialogueSpeakerDisplayName(character, role))
        .. " ok=" .. tostring(customOk)
        .. " reason=" .. tostring(customReason))
    if customOk then
        return true, tostring(customReason) .. "_floating_inactive"
    end

    local subtitleOk, subtitleReason = addSubtitle(character, text, role)
    if subtitleOk then
        return true, tostring(subtitleReason) .. "_after_inactive_anchor_fail"
    end
    return false, tostring(customReason) .. "|" .. tostring(subtitleReason)
end


WolfBond.PairedDialogue.directQueue = WolfBond.PairedDialogue.directQueue or {}
WolfBond.PairedDialogue.directLeaseUntilTick = tonumber(WolfBond.PairedDialogue.directLeaseUntilTick) or 0
-- HF52: exclusive dialogue ownership for manual interactions such as Relationship -> How are you?.
-- Scene/direct queues are paused, not discarded, while a lease is active.
WolfBond.PairedDialogue.dialogueLeaseOwner = WolfBond.PairedDialogue.dialogueLeaseOwner or nil
WolfBond.PairedDialogue.dialogueLeaseUntilTick = tonumber(WolfBond.PairedDialogue.dialogueLeaseUntilTick) or 0

local function activeDialogueLeaseOwner()
    local now = tonumber(WolfBond.PairedDialogue.tick) or 0
    local untilTick = tonumber(WolfBond.PairedDialogue.dialogueLeaseUntilTick) or 0
    if WolfBond.PairedDialogue.dialogueLeaseOwner and now < untilTick then
        return tostring(WolfBond.PairedDialogue.dialogueLeaseOwner)
    end
    if now >= untilTick then
        WolfBond.PairedDialogue.dialogueLeaseOwner = nil
        WolfBond.PairedDialogue.dialogueLeaseUntilTick = 0
    end
    return nil
end

-- v1.1.24: cancel only pending ambient conversation turns when a more important
-- event arrives.  Never clear a manual lease, treatment line, intro/onboarding
-- scene, or an unrecognized scene source.  Already visible text may finish.
local function isCancelableAmbientItem(item)
    local scene = item and item.scene
    if type(scene) ~= "table" then return false end
    if scene.onComplete ~= nil or scene.oncePerPair == true then return false end
    local severity = tonumber(scene.severity) or 1
    local urgentSeverity = tonumber(WolfBond.Config.chatterUrgentSeverity) or 4
    if severity >= urgentSeverity then return false end
    local source = tostring(scene.source or "")
    if source == "TDDUP_HomeChatter_PhaseC" then return true end
    if string.sub(source, 1, #"WolfBond_ChatterPack_") == "WolfBond_ChatterPack_" then
        return true
    end
    if source == "WolfBond_ChatterFramework" and scene.category then return true end
    return false
end

function WolfBond.PairedDialogue.preemptAmbientScenes(reason)
    -- We may retire ambient turns while a manual lease exists; that lease
    -- itself is untouched and the urgent line waits for its owner to release.
    local q = WolfBond.PairedDialogue.queue or {}
    local kept, removed, scenes = {}, 0, {}
    for i = 1, #q do
        local item = q[i]
        if isCancelableAmbientItem(item) then
            removed = removed + 1
            scenes[tostring(item.sceneId or "unknown")] = true
        else
            kept[#kept + 1] = item
        end
    end
    if removed == 0 then return false, "no_ambient_scene" end
    WolfBond.PairedDialogue.queue = kept
    local count = 0
    for _ in pairs(scenes) do count = count + 1 end
    local original = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
    original("[TDDUP SpeechPriority v1.1.24] AMBIENT_PREEMPT reason="
        .. tostring(reason or "priority") .. " items=" .. tostring(removed)
        .. " scenes=" .. tostring(count))
    return true, "ambient_preempted"
end

-- Optional in-game diagnostics; does not trigger or enqueue speech.
function TDDUPSpeechPriority_Status()
    local P = WolfBond and WolfBond.PairedDialogue
    if not P then return false, "paired_dialogue_unavailable" end
    local now = tonumber(P.tick) or 0
    local last = math.max(
        tonumber(P.lastAnySpeechTick) or -999999,
        tonumber(P.lastSubtitleSpeechTick) or -999999)
    local owner = P.getDialogueLeaseOwner and P.getDialogueLeaseOwner() or nil
    local original = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
    original("[TDDUP SpeechPriority v1.1.24] STATUS tick=" .. tostring(now)
        .. " lastSpeech=" .. tostring(last)
        .. " sceneItems=" .. tostring(#(P.queue or {}))
        .. " directItems=" .. tostring(#(P.directQueue or {}))
        .. " manualLease=" .. tostring(owner or "none"))
    return true
end

-- Low-priority producers outside the scene framework use the same quiet lane.
-- This is an admission probe only; it does not consume a cooldown.
function WolfBond.PairedDialogue.isAmbientSpeechReady()
    if WolfBond.PairedDialogue.isPassiveOrderSpeechSuspended() then
        return false, "passive_order_suspended"
    end
    if WolfBond.PairedDialogue.isDialogueBusy
        and WolfBond.PairedDialogue.isDialogueBusy() then
        return false, "dialogue_busy"
    end
    local now = tonumber(WolfBond.PairedDialogue.tick) or 0
    local last = math.max(
        tonumber(WolfBond.PairedDialogue.lastAnySpeechTick) or -999999,
        tonumber(WolfBond.PairedDialogue.lastSubtitleSpeechTick) or -999999)
    local gap = tonumber(WolfBond.Config.pairedDialogueGlobalSpeechGapTicks) or 300
    if now < last + gap then return false, "speech_cooldown" end
    return true, "ready"
end

function WolfBond.PairedDialogue.acquireDialogueLease(owner, ticks)
    owner = tostring(owner or "")
    if owner == "" then return false, "missing_owner" end
    local active = activeDialogueLeaseOwner()
    if active then return false, "lease_busy:" .. active end
    local now = tonumber(WolfBond.PairedDialogue.tick) or 0
    WolfBond.PairedDialogue.dialogueLeaseOwner = owner
    WolfBond.PairedDialogue.dialogueLeaseUntilTick = now + math.max(1, tonumber(ticks) or 360)
    return true, owner
end

function WolfBond.PairedDialogue.extendDialogueLease(owner, ticks)
    if activeDialogueLeaseOwner() ~= tostring(owner or "") then return false, "not_owner" end
    local now = tonumber(WolfBond.PairedDialogue.tick) or 0
    WolfBond.PairedDialogue.dialogueLeaseUntilTick = math.max(
        tonumber(WolfBond.PairedDialogue.dialogueLeaseUntilTick) or 0,
        now + math.max(1, tonumber(ticks) or 1))
    return true
end

function WolfBond.PairedDialogue.releaseDialogueLease(owner, graceTicks)
    if activeDialogueLeaseOwner() ~= tostring(owner or "") then return false, "not_owner" end
    local grace = math.max(0, tonumber(graceTicks) or 0)
    if grace > 0 then
        WolfBond.PairedDialogue.dialogueLeaseUntilTick = (tonumber(WolfBond.PairedDialogue.tick) or 0) + grace
    else
        WolfBond.PairedDialogue.dialogueLeaseOwner = nil
        WolfBond.PairedDialogue.dialogueLeaseUntilTick = 0
    end
    return true
end

function WolfBond.PairedDialogue.getDialogueLeaseOwner()
    return activeDialogueLeaseOwner()
end

function WolfBond.PairedDialogue.isDialogueLeaseActive()
    return activeDialogueLeaseOwner() ~= nil
end

local function globalSpeechPaceReady(priority)
    local urgentPriority = tonumber(WolfBond.Config.pairedDialogueUrgentPriority) or 100
    if (tonumber(priority) or 0) >= urgentPriority then return true, 0 end

    local nowTick = tonumber(WolfBond.PairedDialogue.tick) or 0
    local lastTick = math.max(
        tonumber(WolfBond.PairedDialogue.lastSubtitleSpeechTick) or -999999,
        tonumber(WolfBond.PairedDialogue.lastAnySpeechTick) or -999999)
    local gap = tonumber(WolfBond.Config.pairedDialogueGlobalSpeechGapTicks) or 300
    local remaining = (lastTick + gap) - nowTick
    if remaining > 0 then return false, remaining end
    return true, 0
end

local function directLineLeaseTicks(text, priority)
    local urgentPriority = tonumber(WolfBond.Config.pairedDialogueUrgentPriority) or 100
    local p = tonumber(priority) or 0
    local minTicks, maxTicks, gap
    if p >= urgentPriority then
        -- Explicit/manual exchanges keep a responsive lane but still avoid
        -- immediate same-frame speech replacement.
        minTicks, maxTicks, gap = 150, 300, 120
    else
        minTicks = tonumber(WolfBond.Config.pairedDialogueDirectLineMinTicks) or 300
        maxTicks = tonumber(WolfBond.Config.pairedDialogueDirectLineMaxTicks) or 480
        gap = tonumber(WolfBond.Config.pairedDialogueDirectLineGapTicks) or 260
    end
    local chars = string.len(tostring(text or ""))
    local estimate = math.floor(gap + (chars * 1.15))
    if estimate < minTicks then estimate = minTicks end
    if estimate > maxTicks then estimate = maxTicks end
    return estimate
end

-- All three dialogue surfaces share a timestamp.  Previously only the
-- Subtitle panel advanced the speech clock, allowing independent Portrait/
-- Floating producers to queue into the same visible reading interval.
-- This wrapper changes no rendering or actor selection behavior.
local TDDUP_v124_sayImmediate = WolfBond.PairedDialogue.sayImmediate
WolfBond.PairedDialogue.sayImmediate = function(character, text, role)
    local ok, reason = TDDUP_v124_sayImmediate(character, text, role)
    if ok == true then
        WolfBond.PairedDialogue.lastAnySpeechTick =
            tonumber(WolfBond.PairedDialogue.tick) or 0
    end
    return ok, reason
end

function WolfBond.PairedDialogue.queueDirect(character, text, role, opts)
    if not character then return false, "missing_speaker" end
    text = tostring(text or "")
    if text == "" then return false, "empty_text" end
    opts = opts or {}

    local queue = WolfBond.PairedDialogue.directQueue
    local priority = tonumber(opts.priority) or 0

    -- Urgent queued speech removes only pending ambient scene turns.  A manual
    -- lease still wins; the urgent direct item waits rather than being lost.
    if priority >= (tonumber(WolfBond.Config.pairedDialogueUrgentPriority) or 100) then
        WolfBond.PairedDialogue.preemptAmbientScenes(
            "urgent_direct:" .. tostring(opts.source or "direct"))
    end

    -- Do not accumulate ambient chatter behind a long intro/scene.
    for i = math.max(1, #queue - 3), #queue do
        local existing = queue[i]
        if existing and existing.character == character
            and tostring(existing.text or "") == text
        then
            return true, "duplicate_direct_suppressed"
        end
    end
    if #queue >= 12 and priority <= 0 then
        return true, "direct_queue_full_drop_ambient"
    end

    local item = {
        character = character,
        text = text,
        role = role,
        source = tostring(opts.source or "direct"),
        priority = priority,
        leaseOwner = opts.leaseOwner and tostring(opts.leaseOwner) or nil,
        releaseLeaseAfter = opts.releaseLeaseAfter == true,
        releaseLeaseGraceTicks = math.max(0, tonumber(opts.releaseLeaseGraceTicks) or 0),
        queuedTick = tonumber(WolfBond.PairedDialogue.tick) or 0,
        notBeforeTick = (tonumber(WolfBond.PairedDialogue.tick) or 0)
            + math.max(0, tonumber(opts.deferTicks) or 0),
    }

    local inserted = false
    if priority > 0 then
        for i = 1, #queue do
            if (tonumber(queue[i].priority) or 0) < priority then
                table.insert(queue, i, item)
                inserted = true
                break
            end
        end
    end
    if not inserted then queue[#queue + 1] = item end
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count then perf.Count("dialogue.directQueued", 1) end
    return true, "queued_direct"
end

function WolfBond.PairedDialogue.say(character, text, role, opts)
    opts = opts or {}

    -- Phase B: personalize only speech content, never speaker/portrait ownership.
    -- Scene lines are already rendered through AddressBook.render in playScene.
    -- Manual household/care/order lines pass through this single direct gateway.
    if opts.petNamesPrepared ~= true and character
        and WolfBond.PetNames and type(WolfBond.PetNames.prepareDirectLine) == "function" then
        local ok, prepared = pcall(WolfBond.PetNames.prepareDirectLine,
            character, text, opts.source)
        if ok and type(prepared) == "string" then
            text = prepared
        elseif not ok then
            print("[TDDUP PhaseB PetNames] direct preparation failed: " .. tostring(prepared))
        end
    end

    local immediate = opts.immediate == true or WolfBond.PairedDialogue._processingImmediate == true
    -- Household acknowledgements are synchronous for responsiveness, but
    -- should retire any remaining low-priority home/Chatterbox turns rather
    -- than leaving a half-conversation to resume over the completed command.
    local source = tostring(opts.source or "")
    local priority = tonumber(opts.priority) or 0
    if immediate and ((priority >= 80
        and (source == "household.command" or source == "partnercare.command"))
        or priority >= (tonumber(WolfBond.Config.pairedDialogueUrgentPriority) or 100)) then
        WolfBond.PairedDialogue.preemptAmbientScenes("manual:" .. source)
    end
    local ok, why
    if immediate then
        ok, why = WolfBond.PairedDialogue.sayImmediate(character, text, role)
    else
        ok, why = WolfBond.PairedDialogue.queueDirect(character, text, role, opts)
    end

    -- Phase A: one public speech gateway.  Household/relationship systems use
    -- this function even for immediate lines, so the selected surface is always
    -- resolved by PairedDialogue instead of falling through to actor:Say().
    if opts.source and opts.traceSurface ~= false then
        local resolvedRole = role
        if character and WolfBond.PairedDialogue.resolveRoleForCharacter then
            local rOk, r = pcall(WolfBond.PairedDialogue.resolveRoleForCharacter, character, role)
            if rOk then resolvedRole = r end
        end
        print("[TDDUP DialogueRouter v1.1.9] source=" .. tostring(opts.source)
            .. " mode=" .. tostring(resolveDialogueDisplayMode())
            .. " role=" .. tostring(resolvedRole)
            .. " immediate=" .. tostring(immediate)
            .. " ok=" .. tostring(ok ~= false)
            .. " reason=" .. tostring(why))
    end
    return ok, why
end

function WolfBond.PairedDialogue.processDirectQueue()
    if WolfBond.PairedDialogue.isPassiveOrderSpeechSuspended() then
        if #(WolfBond.PairedDialogue.directQueue or {}) > 0 then
            TDDUP_M51P2_ClearPassiveDialogueQueues()
        end
        return false, "passive_order_suspended"
    end
    local sceneQueue = WolfBond.PairedDialogue.queue or {}
    local leaseOwner = activeDialogueLeaseOwner()
    -- Normal scene dialogue has priority only when no exclusive manual lease owns the channel.
    if #sceneQueue > 0 and not leaseOwner then return false, "scene_priority" end

    local queue = WolfBond.PairedDialogue.directQueue or {}
    if #queue == 0 then return false, "empty" end

    local nowTick = tonumber(WolfBond.PairedDialogue.tick) or 0
    if nowTick < (tonumber(WolfBond.PairedDialogue.directLeaseUntilTick) or 0) then
        return false, "speaker_lease"
    end

    local index = 1
    if leaseOwner then
        index = nil
        for i, queued in ipairs(queue) do
            if queued and tostring(queued.leaseOwner or "") == leaseOwner then
                index = i
                break
            end
        end
        if not index then return false, "exclusive_lease_wait" end
    end

    local item = queue[index]
    if not item or not item.character then
        table.remove(queue, index or 1)
        return false, "invalid_item"
    end
    if nowTick < (tonumber(item.notBeforeTick) or 0) then
        return false, "direct_not_before"
    end
    local paceReady = globalSpeechPaceReady(item.priority)
    if paceReady ~= true then
        local perf = rawget(_G, "WolfBondPerf")
        if perf and perf.Active then perf.Active("dialogue.globalPaceWait", 1) end
        return false, "global_speech_pace"
    end
    table.remove(queue, index)

    WolfBond.PairedDialogue._processingImmediate = true
    local ok, said, why = pcall(WolfBond.PairedDialogue.sayImmediate,
        item.character, item.text, item.role)
    WolfBond.PairedDialogue._processingImmediate = false

    local lineLease = directLineLeaseTicks(item.text, item.priority)
    WolfBond.PairedDialogue.directLeaseUntilTick = nowTick + lineLease
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count and ok and said ~= false then
        perf.Count("dialogue.directPlayed", 1)
    end
    if item.releaseLeaseAfter == true and item.leaseOwner then
        -- Keep the exclusive owner through the response's own reading lease,
        -- then add the requested grace period before queued scenes resume.
        WolfBond.PairedDialogue.releaseDialogueLease(item.leaseOwner,
            lineLease + (tonumber(item.releaseLeaseGraceTicks) or 0))
    end

    if not ok then
        print("[TDDUPDialogueQueue] direct line failed source=" .. tostring(item.source)
            .. " reason=" .. tostring(said))
        return false, tostring(said)
    end
    return said ~= false, why or "played_direct"
end

function WolfBond.PairedDialogue.isDialogueBusy()
    return activeDialogueLeaseOwner() ~= nil
        or #(WolfBond.PairedDialogue.queue or {}) > 0
        or #(WolfBond.PairedDialogue.directQueue or {}) > 0
        or (tonumber(WolfBond.PairedDialogue.tick) or 0)
            < (tonumber(WolfBond.PairedDialogue.directLeaseUntilTick) or 0)
end

function WolfBond.PairedDialogue.sayLegacy(character, text, role)
    if not character then return false, "missing_speaker" end
    role = WolfBond.PairedDialogue.resolveRoleForCharacter(character, role)

    local active = getActivePlayerSafe()
    local isActive = sameCharacter(character, active)

    if not isActive then
        local mode = tostring(WolfBond.Config.pairedDialogueInactiveDisplayMode or "custom")

        -- v25c4 default: draw our own overhead line anchored to the intended
        -- spouse. Direct Say() and HaloTextHelper both routed visually through
        -- the local player during testing.
        if mode == "custom" or mode == "overhead" then
            local customOk, customReason = addCustomOverhead(character, text, role)
            if customOk then return true, customReason end

            -- Last-ditch fallback so dialogue is not lost if projection/UI
            -- drawing is unavailable.
            local directOk, directReason = sayDirect(character, text, isActive)
            if directOk then return true, directReason .. "_after_custom_fail" end
            local haloOk, haloReason = sayWithHalo(character, text)
            if haloOk then return true, haloReason .. "_after_custom_fail" end
            return false, tostring(customReason) .. "|" .. tostring(directReason) .. "|" .. tostring(haloReason)
        end

        if mode == "halo" then
            local haloOk, haloReason = sayWithHalo(character, text)
            if haloOk then return true, haloReason end
            local customOk, customReason = addCustomOverhead(character, text, role)
            if customOk then return true, customReason .. "_after_halo_fail" end
            local directOk, directReason = sayDirect(character, text, isActive)
            if directOk then return true, directReason .. "_after_halo_custom_fail" end
            return false, tostring(haloReason) .. "|" .. tostring(customReason) .. "|" .. tostring(directReason)
        end

        if mode == "say" or mode == "say_then_halo" then
            local directOk, directReason = sayDirect(character, text, isActive)
            if directOk then return true, directReason end
            local customOk, customReason = addCustomOverhead(character, text, role)
            if customOk then return true, customReason .. "_after_say_fail" end
            local haloOk, haloReason = sayWithHalo(character, text)
            if haloOk then return true, haloReason .. "_after_say_custom_fail" end
            return false, tostring(directReason) .. "|" .. tostring(customReason) .. "|" .. tostring(haloReason)
        end

        local customOk, customReason = addCustomOverhead(character, text, role)
        if customOk then return true, customReason end
        return false, tostring(customReason)
    end

    if WolfBond.Config.pairedDialogueUseCustomForActive == true then
        local customOk, customReason = addCustomOverhead(character, text, role)
        if customOk then return true, customReason .. "_active" end
    end

    return sayDirect(character, text, isActive)
end

function WolfBond.PairedDialogue.canPlay(sceneId, pairRecord)
    if WolfBond.Config.pairedDialogueEnabled ~= true then return false, "disabled" end

    local scene = WolfBond.PairedDialogue.getScene(sceneId)
    if not scene then return false, "missing_scene" end
    if not pairRecord then return false, "missing_pair_record" end

    local pairId = getPairId(pairRecord)
    local memory = getMemory()
    local memoryKey = pairId .. "::" .. tostring(sceneId)

    if scene.oncePerPair == true and memory.playedOnceScenes[memoryKey] == true then
        return false, "already_played_once"
    end

    local cooldownMinutes = tonumber(scene.cooldownMinutes) or 0
    if cooldownMinutes > 0 and memory.lastSceneAt[memoryKey] then
        local elapsedHours = nowHours() - (tonumber(memory.lastSceneAt[memoryKey]) or 0)
        if elapsedHours < (cooldownMinutes / 60.0) then
            return false, "cooldown"
        end
    end

    return true, "ok"
end

function WolfBond.PairedDialogue.markSceneStarted(sceneId, pairRecord)
    local scene = WolfBond.PairedDialogue.getScene(sceneId)
    local pairId = getPairId(pairRecord)
    local memory = getMemory()
    local memoryKey = pairId .. "::" .. tostring(sceneId)
    memory.lastSceneAt[memoryKey] = nowHours()
    if scene and scene.oncePerPair == true then
        memory.playedOnceScenes[memoryKey] = true
    end
    transmitMemory()
end

function WolfBond.PairedDialogue.markIdea(line, pairRecord)
    if not line then return end
    local idea = line.idea or line.lineId
    if not idea then return end

    local pairId = getPairId(pairRecord)
    local memory = getMemory()
    memory.lastIdeaAt[pairId .. "::" .. tostring(idea)] = nowHours()

    local lineId = line.lineId or idea
    table.insert(memory.recentLineIds, 1, tostring(lineId))
    while #memory.recentLineIds > 30 do
        table.remove(memory.recentLineIds)
    end
    transmitMemory()
end

function WolfBond.PairedDialogue.clearQueue()
    -- Scene ownership only. Deferred relationship/lockbox lines intentionally
    -- survive a clearExisting intro scene and wait behind it.
    WolfBond.PairedDialogue.queue = {}
end

function WolfBond.PairedDialogue.clearAllDialogue()
    WolfBond.PairedDialogue.queue = {}
    WolfBond.PairedDialogue.directQueue = {}
    WolfBond.PairedDialogue.directLeaseUntilTick = tonumber(WolfBond.PairedDialogue.tick) or 0
end

function WolfBond.PairedDialogue.queueItem(item)
    WolfBond.PairedDialogue.queue = WolfBond.PairedDialogue.queue or {}
    WolfBond.PairedDialogue.queue[#WolfBond.PairedDialogue.queue + 1] = item
end

function WolfBond.PairedDialogue.playScene(sceneId, pairRecord, opts)
    opts = opts or {}

    if WolfBond.PairedDialogue.isPassiveOrderSpeechSuspended()
        and opts.allowWhilePassiveSuspended ~= true then
        return false, "passive_order_suspended"
    end

    local scene = WolfBond.PairedDialogue.getScene(sceneId)
    if not scene then
        print("WolfBond_PairedDialogue: scene skipped " .. tostring(sceneId) .. " reason=missing_scene")
        return false, "missing_scene"
    end

    local chronology = WolfBond.DialogueExtension
    scene = chronology.opening(scene, tostring(sceneId))
    local eraOk, eraWhy = chronology.allowed(scene)
    if not eraOk then return false, eraWhy end

    local ok, reason = WolfBond.PairedDialogue.canPlay(sceneId, pairRecord)
    if not ok then
        print("WolfBond_PairedDialogue: scene skipped " .. tostring(sceneId) .. " reason=" .. tostring(reason))
        return false, reason
    end

    -- HF67G3M38: reject face-to-face paired scenes before queueing if the
    -- bonded actors are already outside conversation range.
    local proxOk, proxReason = WolfBond.PairedDialogue.isSceneProximityOk(pairRecord)
    if proxOk == false then
        print("WolfBond_PairedDialogue: scene skipped " .. tostring(sceneId) .. " reason=" .. tostring(proxReason) .. " prequeue=true")
        return false, proxReason
    end

    -- Urgent warnings move ahead of pending ambient lines only.  Unknown
    -- scenes, intros and manual treatment leases are deliberately preserved.
    if opts.preemptAmbient == true
        and (tonumber(scene.severity) or 0)
            >= (tonumber(WolfBond.Config.chatterUrgentSeverity) or 4) then
        WolfBond.PairedDialogue.preemptAmbientScenes(
            "urgent_scene:" .. tostring(sceneId))
    end

    local startDelay = tonumber(opts.startDelayTicks)
        or tonumber(scene.startDelayTicks)
        or tonumber(WolfBond.Config.pairedDialogueInitialDelayTicks)
        or 70
    local pairId = getPairId(pairRecord)

    if opts.clearExisting == true then
        WolfBond.PairedDialogue.clearQueue()
    end

    local previousAbsolute = 0
    local timingMode = tostring(scene.timingMode or WolfBond.Config.pairedDialogueTimingMode or "fixed")
    local cumulative = startDelay

    for i = 1, #(scene.lines or {}) do
        local line = scene.lines[i]
        local speakerRole = line.speaker or "spouseA"
        local renderedPreview = WolfBond.PairedDialogue.renderLine(pairRecord, speakerRole, line.text or line.template or "")

        local absoluteDelay
        if timingMode == "fixed" then
            local lineSpacing = getFixedLineSpacing(scene, line)
            absoluteDelay = startDelay + ((i - 1) * lineSpacing) + (tonumber(line.pauseBefore) or 0)
        else
            absoluteDelay = cumulative + math.floor((tonumber(line.pauseBefore) or 0) * (tonumber(WolfBond.Config.pairedDialogueTimingScale) or 1.0))
        end

        local relativeDelay = absoluteDelay - previousAbsolute
        if relativeDelay < 1 then relativeDelay = 1 end

        WolfBond.PairedDialogue.queueItem({
            delay = relativeDelay,
            absoluteDelay = absoluteDelay,
            sceneId = tostring(sceneId),
            scene = scene,
            pairRecord = pairRecord,
            speakerRole = speakerRole,
            line = line,
            template = line.text or line.template or "",
            pairId = pairId
        })

        previousAbsolute = absoluteDelay
        if timingMode ~= "fixed" then
            cumulative = absoluteDelay + estimateTicks(renderedPreview, line)
        end
    end

    local scenePause = tonumber(scene.pauseAfter) or tonumber(WolfBond.Config.pairedDialogueSceneCompleteDelayTicks) or 160
    if scenePause < 60 then scenePause = 60 end

    local completeAbsolute
    if timingMode == "fixed" then
        completeAbsolute = previousAbsolute + scenePause
    else
        completeAbsolute = cumulative + scenePause
    end

    local completeRelative = completeAbsolute - previousAbsolute
    if completeRelative < 1 then completeRelative = 1 end

    WolfBond.PairedDialogue.queueItem({
        delay = completeRelative,
        absoluteDelay = completeAbsolute,
        action = "scene_complete",
        sceneId = tostring(sceneId),
        scene = scene,
        pairRecord = pairRecord,
        pairId = pairId
    })

    WolfBond.PairedDialogue.markSceneStarted(sceneId, pairRecord)
    print("WolfBond_PairedDialogue: scene queued " .. tostring(sceneId) .. " pair=" .. tostring(pairId) .. " lines=" .. tostring(#(scene.lines or {})) .. " timing=" .. tostring(timingMode))
    return true, "queued"
end

-- Compatibility aliases. Older IntroScene/test code may call queueScene while
-- newer branches use playScene. Keep both public entry points stable.
WolfBond.PairedDialogue.queueScene = WolfBond.PairedDialogue.playScene
WolfBond.PairedDialogue.startScene = WolfBond.PairedDialogue.playScene

function WolfBond.PairedDialogue.processQueue()
    local queue = WolfBond.PairedDialogue.queue
    if not queue or #queue == 0 then return end
    if WolfBond.PairedDialogue.isPassiveOrderSpeechSuspended() then
        local item = queue[1]
        TDDUP_M51P2_ClearPassiveDialogueQueues()
        print("WolfBond_PairedDialogue: scene canceled "
            .. tostring(item and item.sceneId or "unknown")
            .. " reason=passive_order_suspended silent=true")
        return
    end
    if activeDialogueLeaseOwner() then return end

    local item = queue[1]
    -- v1.1.23: only passive Phase C scenes yield when treatment, an active
    -- household job, separation or a threat appears. Other scene ownership,
    -- urgent alerts, direct queues and all rendering paths are unchanged.
    if item and item.scene and item.scene.source == "TDDUP_HomeChatter_PhaseC"
        and WolfBond.HomeChatter
        and type(WolfBond.HomeChatter.canContinueScene) == "function"
        and (((tonumber(WolfBond.PairedDialogue.tick) or 0) % 30 == 0)
            or (tonumber(item.delay) or 0) <= 1) then
        local okCheck, allowed, why = pcall(WolfBond.HomeChatter.canContinueScene)
        if not okCheck or allowed ~= true then
            WolfBond.PairedDialogue.cancelCurrentScene(
                "home_policy:" .. tostring(okCheck and why or allowed), item)
            return
        end
    end
    item.delay = (tonumber(item.delay) or 0) - 1
    if item.delay > 0 then return end

    if item.action ~= "scene_complete" then
        local sceneSeverity = tonumber(item.scene and item.scene.severity) or 0
        local urgentPriority = tonumber(WolfBond.Config.pairedDialogueUrgentPriority) or 100
        local pacePriority = sceneSeverity >= 4 and urgentPriority or 0
        local paceReady = globalSpeechPaceReady(pacePriority)
        if paceReady ~= true then
            local perf = rawget(_G, "WolfBondPerf")
            if perf and perf.Active then perf.Active("dialogue.globalPaceWait", 1) end
            return
        end
    end

    table.remove(queue, 1)

    if item.action == "scene_complete" then
        print("WolfBond_PairedDialogue: scene complete " .. tostring(item.sceneId) .. " pair=" .. tostring(item.pairId))
        if item.scene and item.scene.onComplete == "new_save_intro_complete" then
            if WolfBond.IntroScene and WolfBond.IntroScene.onPairedSceneComplete then
                pcall(function() WolfBond.IntroScene.onPairedSceneComplete(item.sceneId, item.pairRecord) end)
            end
        elseif item.scene and item.scene.onComplete == "radio_onboarding_complete" then
            if WolfBond.RadioOnboarding and WolfBond.RadioOnboarding.onPairedSceneComplete then
                pcall(function() WolfBond.RadioOnboarding.onPairedSceneComplete(item.sceneId, item.pairRecord) end)
            end
        end
        return
    end

    local proxOk, proxReason = WolfBond.PairedDialogue.isSceneProximityOk(item.pairRecord)
    if proxOk == false then
        WolfBond.PairedDialogue.cancelCurrentScene(proxReason, item)
        return
    end

    local line = item.line or {}
    if item.speakerRole == "child" and line.familyChatterChildActor ~= nil then
        local F = WolfBond.FamilyDialogueAugmenter
        local okCheck, allowed, why = pcall(function()
            if F and type(F.isChildTurnEligible) == "function" then
                return F.isChildTurnEligible(item.scene, item.pairRecord,
                    line.familyChatterChildActor)
            end
            return false, "child_safety_unavailable"
        end)
        if not okCheck or allowed ~= true then
            if item.scene then item.scene.familyChildSkipped = true end
            print("[TDDUP FamilyScene v1.1.23] CHILD_TURN_SKIPPED scene="
                .. tostring(item.sceneId)
                .. " reason=" .. tostring(okCheck and why or allowed))
            return
        end
    end

    local speaker, resolvedRole, speakerKey = WolfBond.PairedDialogue.resolveSpeaker(item.pairRecord, item.speakerRole)
    local speakerName = speaker and WolfBond.getDisplayName and WolfBond.getDisplayName(speaker) or "nil"
    local targetName = WolfBond.PairedDialogue.resolveTargetName(item.pairRecord, resolvedRole)
    -- If the child left after scheduling, do not finish the adult reply by
    -- addressing an absent child; restore the original adult-only wording.
    local template = item.template
    if item.scene and item.scene.familyChildSkipped == true
        and line.familyAwareOriginalText ~= nil then
        template = line.familyAwareOriginalText
    end
    local rendered = WolfBond.PairedDialogue.renderLine(item.pairRecord, resolvedRole, template)

    local actorInfo = WolfBond.PairedDialogue.describeActor(speaker)
    WolfBond.PairedDialogue._processingImmediate = true
    local said, sayReason = WolfBond.PairedDialogue.sayImmediate(speaker, rendered, resolvedRole)
    WolfBond.PairedDialogue._processingImmediate = false
    WolfBond.PairedDialogue.markIdea(line, item.pairRecord)
    if line.familyChatterChildActor ~= nil and said ~= false
        and TDDUPChildDevelopment
        and type(TDDUPChildDevelopment.RecordFamilyConversation) == "function" then
        pcall(TDDUPChildDevelopment.RecordFamilyConversation)
    end
    local perf = rawget(_G, "WolfBondPerf")
    if perf and perf.Count and said ~= false then
        perf.Count("dialogue.sceneLinePlayed", 1)
    end

    print(
        "WolfBond_PairedDialogue: line scene=" .. tostring(item.sceneId)
        .. " role=" .. tostring(resolvedRole)
        .. " intendedSpeaker=" .. tostring(speakerName)
        .. " speakerKey=" .. tostring(speakerKey)
        .. " actualName=" .. tostring(actorInfo.name)
        .. " actualKey=" .. tostring(actorInfo.key)
        .. " actualIsActive=" .. tostring(actorInfo.isActive)
        .. " actualIsLocalPlayer=" .. tostring(actorInfo.isLocalPlayer)
        .. " actualClass=" .. tostring(actorInfo.class)
        .. " target=" .. tostring(targetName)
        .. " said=" .. tostring(said)
        .. " display=" .. tostring(sayReason)
        .. " absDelay=" .. tostring(item.absoluteDelay)
        .. " text=" .. tostring(rendered)
    )
end

function WolfBond.PairedDialogue.onTick()
    WolfBond.PairedDialogue.tick = (WolfBond.PairedDialogue.tick or 0) + 1
    WolfBond.PairedDialogue.processQueue()
    WolfBond.PairedDialogue.processDirectQueue()
end

-- polished: paired-dialogue debug test scene removed

WolfBond.PairedDialogue.registerScene("new_save_outbreak_intro", {
    category = "bond",
    subcategory = "new_save_outbreak_intro",
    severity = 3,
    source = "WolfBond_IntroScene",
    oncePerPair = true,
    cooldownMinutes = 999999,
    adultPartnerOnly = false,
    familyCareAllowed = true,
    timingMode = "fixed",
    startDelayTicks = 80,
    lineSpacingTicks = 220,
    pauseAfter = 160,
    onComplete = "new_save_intro_complete",
    lines = {
        {
            speaker = "spouseA",
            lineId = "new_save_outbreak_intro_01",
            idea = "danger_seen",
            text = "{partner_combat_warning}, they're everywhere now.",
            pauseAfter = 55
        },
        {
            speaker = "spouseB",
            lineId = "new_save_outbreak_intro_02",
            idea = "confirm_escape",
            text = "{partner_combat_warning}, you're thinking we should make a run for it?",
            pauseAfter = 65
        },
        {
            speaker = "spouseA",
            lineId = "new_save_outbreak_intro_03",
            idea = "decision_pressure",
            text = "We might not have a choice, {partner_combat_urgent}.",
            pauseAfter = 60
        },
        {
            speaker = "spouseB",
            lineId = "new_save_outbreak_intro_04",
            idea = "commitment_prompt",
            text = "Together then?",
            pauseAfter = 60
        },
        {
            speaker = "spouseA",
            lineId = "new_save_outbreak_intro_05",
            idea = "vow_reply",
            text = "Till death do us part, {partner_vow}.",
            pauseAfter = 60
        }
    }
})

if Events and Events.OnTick and not WolfBond.PairedDialogue.tickRegistered then
    Events.OnTick.Add(WolfBond.PairedDialogue.onTick)
    WolfBond.PairedDialogue.tickRegistered = true
end


-- ===== HF24 ABSORBED: Dialogue Surface Guard v0.4 =====
do
    local function __tdd_up_dialogue_surface_guard()
        -- TDDUP Dialogue Surface Guard v0.4
        -- Keeps spouse/player chatter on the selected TDDUP dialogue surface:
        --   1 = floating, 2 = subtitle, 3 = portrait.
        -- This is intentionally UI-only: no pathing, no orders, no animations.
        
        TDDUP = TDDUP or {}
        TDDUP.DialogueSurfaceGuard = TDDUP.DialogueSurfaceGuard or {}
        TDDUP.DialogueSurfaceGuard.version = "0.5-hf53-surface-opts-preserved"
        
        local Guard = TDDUP.DialogueSurfaceGuard
        
        local function safe(label, fn, fallback)
            local ok, result = pcall(fn)
            if ok then return result end
            if Guard.debug == true then
                print("[TDDUPDialogueSurfaceGuard] " .. tostring(label) .. " failed: " .. tostring(result))
            end
            return fallback
        end
        
        local function normalizeMode(mode)
            mode = string.lower(tostring(mode or ""))
            if mode == "portrait" or mode == "facechat" or mode == "face_chat" then return "portrait" end
            if mode == "subtitle" or mode == "subtitles" or mode == "rail" or mode == "chatterbox" then return "subtitle" end
            if mode == "floating" or mode == "float" or mode == "overhead" or mode == "say" then return "floating" end
            return "portrait"
        end
        
        function Guard.getSelectedMode()
            if WolfBond and WolfBond.DialogueOptions and type(WolfBond.DialogueOptions.getDisplayMode) == "function" then
                local mode = safe("DialogueOptions.getDisplayMode", function() return WolfBond.DialogueOptions.getDisplayMode() end, nil)
                if mode then return normalizeMode(mode) end
            end
        
            if WolfBond and WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.getSurfaceMode) == "function" then
                local mode = safe("PairedDialogue.getSurfaceMode", function() return WolfBond.PairedDialogue.getSurfaceMode() end, nil)
                if mode then return normalizeMode(mode) end
            end
        
            if WolfBond and WolfBond.Config then
                return normalizeMode(WolfBond.Config.pairedDialogueDisplayMode)
            end
        
            return "portrait"
        end
        
        function Guard.clearFloatingIfNotSelected(reason)
            local mode = Guard.getSelectedMode()
            if mode == "floating" then return false, "floating_selected" end
            if WolfBond and WolfBond.PairedDialogue then
                WolfBond.PairedDialogue.overhead = {}
                return true, tostring(reason or "non_floating_surface") .. ":" .. mode
            end
            return false, "paired_dialogue_missing"
        end
        
        function Guard.install()
            if not WolfBond or not WolfBond.PairedDialogue then return false, "paired_dialogue_missing" end
            local PD = WolfBond.PairedDialogue
            Guard.installCount = (tonumber(Guard.installCount) or 0) + 1
        
            WolfBond.Config = WolfBond.Config or {}
            local selected = Guard.getSelectedMode()
            WolfBond.Config.pairedDialogueDisplayMode = selected
            if selected ~= "floating" then
                WolfBond.Config.pairedDialogueUseCustomForActive = false
                Guard.clearFloatingIfNotSelected("install")
            end
        
            if type(PD.say) == "function" and PD.__TDDUPSurfaceGuardSayWrapped ~= true then
                local rawSay = PD.say
                -- HF53: preserve the fourth options argument. HF52's recovered
                -- surface wrapper accidentally discarded it, which stripped
                -- dialogue lease ownership/defer/release metadata from manual
                -- relationship exchanges and could deadlock their own queue.
                PD.say = function(character, text, role, opts)
                    local mode = Guard.getSelectedMode()
                    WolfBond.Config = WolfBond.Config or {}
                    WolfBond.Config.pairedDialogueDisplayMode = mode
                    if mode ~= "floating" then
                        WolfBond.Config.pairedDialogueUseCustomForActive = false
                        if PD.overhead and #PD.overhead > 0 then PD.overhead = {} end
                    end
                    return rawSay(character, text, role, opts)
                end
                PD.__TDDUPSurfaceGuardSayWrapped = true
            end
        
            if type(PD.addFloatingText) == "function" and PD.__TDDUPSurfaceGuardFloatingWrapped ~= true then
                local rawFloating = PD.addFloatingText
                PD.addFloatingText = function(character, text, role, opts)
                    opts = opts or {}
                    if opts.forceFloating == true then
                        return rawFloating(character, text, role, opts)
                    end
                    local mode = Guard.getSelectedMode()
                    if mode == "portrait" or mode == "subtitle" then
                        if type(PD.say) == "function" then
                            return PD.say(character, text, role)
                        end
                        return false, "selected_surface_not_floating_and_say_missing"
                    end
                    return rawFloating(character, text, role)
                end
                PD.__TDDUPSurfaceGuardFloatingWrapped = true
            end
        
            print("[TDDUPDialogueSurfaceGuard] installed " .. tostring(Guard.version)
                .. " mode=" .. tostring(selected)
                .. " pairedVersion=" .. tostring(PD.version)
                .. " sayWrapped=" .. tostring(PD.__TDDUPSurfaceGuardSayWrapped)
                .. " floatingWrapped=" .. tostring(PD.__TDDUPSurfaceGuardFloatingWrapped))
            return true, "installed"
        end
        
        function TDDUP_DialogueSurface_Status()
            local pd = WolfBond and WolfBond.PairedDialogue or nil
            local mode = Guard.getSelectedMode()
            print("[TDDUPDialogueSurfaceStatus]"
                .. " guard=" .. tostring(Guard.version)
                .. " mode=" .. tostring(mode)
                .. " pairedVersion=" .. tostring(pd and pd.version)
                .. " hasPortrait=" .. tostring(pd and type(pd.ensurePortraitPanels) == "function")
                .. " hasSurfaceMode=" .. tostring(pd and type(pd.getSurfaceMode) == "function")
                .. " overheadCount=" .. tostring(pd and pd.overhead and #pd.overhead or 0)
                .. " queueCount=" .. tostring(pd and pd.queue and #pd.queue or 0)
                .. " floatDrawCalls=" .. tostring(pd and pd._floatRenderCalls or 0)
                .. " portraitVisible=" .. tostring(pd and pd.getPortraitImagesVisible and pd.getPortraitImagesVisible())
                .. " sandboxPortrait=" .. tostring(getPortraitSandboxValue("DialoguePortraitImages")))
            return true
        end
        
        local function bootInstall()
            Guard.install()
        end
        
        if Events and Events.OnGameBoot then Events.OnGameBoot.Add(bootInstall) end
        if Events and Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function() Guard.install() end) end
        
        -- Retry briefly because optional family/private modules may finish loading after this file
        -- depending on mod order.
        Guard.retryTicks = 0
        local function retryInstall()
            Guard.retryTicks = (tonumber(Guard.retryTicks) or 0) + 1
            if Guard.retryTicks > 180 then
                if Events and Events.OnTick then Events.OnTick.Remove(retryInstall) end
                return
            end
            if WolfBond and WolfBond.PairedDialogue and type(WolfBond.PairedDialogue.say) == "function" then
                Guard.install()
                if Events and Events.OnTick then Events.OnTick.Remove(retryInstall) end
            end
        end
        if Events and Events.OnTick then Events.OnTick.Add(retryInstall) end
        
        print("[TDDUPDialogueSurfaceGuard] loaded " .. tostring(Guard.version) .. "; console: TDDUP_DialogueSurface_Status()")
    end
    __tdd_up_dialogue_surface_guard()
end
