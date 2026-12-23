Bridge = Bridge or {}
local CFG = Bridge.CFG
local log = Bridge.log
local vlog = Bridge.vlog
local warn = Bridge.warn
local split = Bridge.split
local decode = Bridge.decode
local dist2d = Bridge.dist2d
local ownerNearBody = Bridge.ownerNearBody
local tail = Bridge.tail
local isFragment = Bridge.isFragment
local sigOf = Bridge.sigOf
local perfAge = Bridge.perfAge
local bodyCacheOn = Bridge.bodyCacheOn
local zombieBodyVar = Bridge.zombieBodyVar
local zombieOutfitId = Bridge.zombieOutfitId
local aliveUncached = Bridge.aliveUncached
local engineState = Bridge.engineState
local traceState = Bridge.traceState
local handProbe = Bridge.handProbe
local probeT = Bridge.probeT
local probeAdd = Bridge.probeAdd
local setWant = Bridge.setWant
local outfitStore = Bridge.outfitStore
local checkInventoryWarning = Bridge.checkInventoryWarning
local updatePlayerBody = Bridge.updatePlayerBody
local carTick = Bridge.carTick
local driveTick = Bridge.driveTick
local speechOptsTick, speechOptsValue = nil, nil
local wrapFonts = setmetatable({}, { __mode = "k" })
local wrapCount = 0

function Bridge.speak(key, a, b, opts)
    local text = key
    pcall(function() text = BridgeSpeech.getSay(key, a, b) end)
    opts = { ack = opts and opts.ack, kind = (opts and opts.kind) or key }
    return Bridge.speakText(text, opts)
end

function Bridge.speakAck(key, a, b)
    return Bridge.speak(key, a, b, { ack = true })
end

function Bridge.speakAckText(text)
    return Bridge.speakText(text, { ack = true })
end

function Bridge.speakJob(key, a, b, opts)
    if Bridge ~= nil and type(Bridge.speechAllowed) == "function"
        and not Bridge.speechAllowed(key, "ambient") then return false end
    local red = BridgeData ~= nil and type(BridgeData.owner) == "function" and BridgeData.owner() or nil
    local body = Bridge ~= nil and Bridge.body or nil
    if red ~= nil and body ~= nil then
        local dx, dy = red:getX() - body:getX(), red:getY() - body:getY()
        if dx * dx + dy * dy > 144 or math.abs(red:getZ() - body:getZ()) >= 1 then
            return false
        end
    end
    local T = BridgeTask
    if T ~= nil then
        local stamp = T.jobId or 0
        if T.jobSayStamp ~= stamp then
            T.jobSayStamp = stamp
            T.jobSay = 0
        end
        if (T.jobSay or 0) >= (T.JOB_SAY_MAX or 2) then return false end
        T.jobSay = (T.jobSay or 0) + 1
    end
    return Bridge.speak(key, a, b, opts)
end

function Bridge.speakJobText(text, opts)
    if text == nil then return false end
    if Bridge ~= nil and type(Bridge.speechAllowed) == "function"
        and not Bridge.speechAllowed(tostring(text), "ambient") then return false end
    local red = BridgeData ~= nil and type(BridgeData.owner) == "function" and BridgeData.owner() or nil
    local body = Bridge ~= nil and Bridge.body or nil
    if red ~= nil and body ~= nil then
        local dx, dy = red:getX() - body:getX(), red:getY() - body:getY()
        if dx * dx + dy * dy > 144 or math.abs(red:getZ() - body:getZ()) >= 1 then
            return false
        end
    end
    local T = BridgeTask
    if T ~= nil then
        local stamp = T.jobId or 0
        if T.jobSayStamp ~= stamp then
            T.jobSayStamp = stamp
            T.jobSay = 0
        end
        if (T.jobSay or 0) >= (T.JOB_SAY_MAX or 2) then return false end
        T.jobSay = (T.jobSay or 0) + 1
    end
    opts = opts or {}
    if opts.kind == nil then opts.kind = "job" end
    return Bridge.speakText(text, opts)
end

function Bridge.carLine(text)
    local red = BridgeData.owner()
    if BridgeCar == nil or red == nil or not BridgeCar.withRed(red) then return false end
    local name = tostring(Bridge.companionName())
    local line = name .. ": " .. tostring(text)
    return Bridge.speechLineFor(red, line) == true
end

function Bridge.speechGraced()
    return Bridge.time < (Bridge.speakGraceUntil or 0)
end

function Bridge.noteSpawned()
    Bridge.speakGraceUntil = Bridge.time + CFG.SPAWN_SPEAK_GRACE
end

local function speechOpts()
    local tick = Bridge ~= nil and Bridge.tick or 0
    if speechOptsTick == tick and speechOptsValue ~= nil then return speechOptsValue end
    local o = { mode = 1, maxLines = 5, fontIndex = 1, fontTypeIndex = 1, seconds = 1 }
    if BridgeData ~= nil and type(BridgeData.sandboxNumber) == "function" then
        local ok, v = pcall(BridgeData.sandboxNumber, "CompanionSpeech", 1, 1, 3)
        if ok then o.mode = tonumber(v) or 1 end
        ok, v = pcall(BridgeData.sandboxNumber, "MaxSpeechLines", 5, 1, 5)
        if ok then o.maxLines = tonumber(v) or 5 end
        ok, v = pcall(BridgeData.sandboxNumber, "SpeechFont", 1, 1, 3)
        if ok then o.fontIndex = tonumber(v) or 1 end
        ok, v = pcall(BridgeData.sandboxNumber, "SpeechFontType", 1, 1, 8)
        if ok then o.fontTypeIndex = tonumber(v) or 1 end
        ok, v = pcall(BridgeData.sandboxNumber, "SpeechDuration", 1, 1, 3)
        if ok then o.seconds = tonumber(v) or 1 end
    end
    o.mode = math.floor(o.mode)
    if o.mode < 1 then o.mode = 1 elseif o.mode > 3 then o.mode = 3 end
    o.maxLines = math.floor(o.maxLines)
    if o.maxLines < 1 then o.maxLines = 1 elseif o.maxLines > 5 then o.maxLines = 5 end
    o.fontIndex = math.floor(o.fontIndex)
    if o.fontIndex < 1 then o.fontIndex = 1 elseif o.fontIndex > 3 then o.fontIndex = 3 end
    o.fontTypeIndex = math.floor(o.fontTypeIndex)
    if o.fontTypeIndex < 1 then o.fontTypeIndex = 1 elseif o.fontTypeIndex > 8 then o.fontTypeIndex = 8 end
    o.seconds = math.floor(o.seconds)
    if o.seconds < 1 then o.seconds = 1 elseif o.seconds > 3 then o.seconds = 3 end
    speechOptsTick, speechOptsValue = tick, o
    return o
end

function Bridge.speechFontIndex()
    return speechOpts().fontIndex
end

function Bridge.speechFont()
    local face = Bridge.speechFontType()
    if face ~= nil then return face end
    local index = Bridge.speechFontIndex()
    local fonts = { UIFont.Dialogue, UIFont.Large, UIFont.Massive }
    return fonts[index] or UIFont.Dialogue
end

Bridge.SPEECH_FACES = {
    { font = nil, name = "Default" },
    { font = UIFont.Handwritten, name = "Handwritten" },
    { font = UIFont.SdfRobertoSans, name = "Roberto Sans" },
    { font = UIFont.SdfOldRegular, name = "Old Style" },
    { font = UIFont.SdfBold, name = "Bold" },
    { font = UIFont.Title, name = "Title" },
    { font = UIFont.CodeMedium, name = "Monospace" },
    { font = UIFont.SdfItalic, name = "Italic" },
}

function Bridge.speechFontTypeIndex()
    return speechOpts().fontTypeIndex
end

function Bridge.speechFontType()
    local index = Bridge.speechFontTypeIndex()
    if index <= 1 then return nil end
    local face = Bridge.SPEECH_FACES[index]
    if face == nil or face.font == nil then
        if Bridge.speechFaceWarned ~= true then
            Bridge.speechFaceWarned = true
            warn("speech font type unavailable: " .. tostring(face ~= nil and face.name or index))
        end
        return nil
    end
    return face.font
end

Bridge.SPEECH_COLOR_DEFAULT = { 242, 140, 191 }

local speechColorRawTick, speechColorRawValue = nil, nil

function Bridge.speechColorRaw()
    local tick = Bridge ~= nil and Bridge.tick or 0
    if speechColorRawTick == tick then return speechColorRawValue end
    local raw = nil
    if BridgeData ~= nil then
        local sandbox = nil
        pcall(function() sandbox = BridgeData.sandbox() end)
        if type(sandbox) == "table" then
            if sandbox.SpeechColorR ~= nil or sandbox.SpeechColorG ~= nil or sandbox.SpeechColorB ~= nil then
                local r = math.floor(BridgeData.sandboxNumber("SpeechColorR", Bridge.SPEECH_COLOR_DEFAULT[1], 0, 255))
                local g = math.floor(BridgeData.sandboxNumber("SpeechColorG", Bridge.SPEECH_COLOR_DEFAULT[2], 0, 255))
                local b = math.floor(BridgeData.sandboxNumber("SpeechColorB", Bridge.SPEECH_COLOR_DEFAULT[3], 0, 255))
                raw = string.format("%d,%d,%d", r, g, b)
            else
                local text = sandbox.SpeechColor
                if type(text) == "string" then raw = text end
            end
        end
    end
    speechColorRawTick, speechColorRawValue = tick, raw
    return raw
end

function Bridge.speechColor()
    local raw = Bridge.speechColorRaw()
    if raw == nil then return 0.95, 0.55, 0.75 end
    local cache = Bridge.speechColorCache
    if cache ~= nil and cache.raw == raw then return cache.r, cache.g, cache.b end
    local values = {}
    for value in string.gmatch(raw, "%d+") do
        values[#values + 1] = tonumber(value)
        if #values >= 3 then break end
    end
    if #values < 3 then
        if Bridge.speechColorWarned ~= raw then
            Bridge.speechColorWarned = raw
            warn("speech color invalid: " .. tostring(raw) .. " (expected R,G,B)")
        end
        return 0.95, 0.55, 0.75
    end
    local r = math.min(255, math.max(0, values[1]))
    local g = math.min(255, math.max(0, values[2]))
    local b = math.min(255, math.max(0, values[3]))
    local nr, ng, nb = r / 255, g / 255, b / 255
    Bridge.speechColorCache = { raw = raw, r = nr, g = ng, b = nb }
    return nr, ng, nb
end

function Bridge.speechShadow()
    local r, g, b = Bridge.speechColor()
    local luminance = 0.299 * r + 0.587 * g + 0.114 * b
    if luminance < 0.35 then return 1, 1, 1, 0.55 end
    return 0, 0, 0, 0.65
end

CFG.SPEECH = {}

CFG.SPEECH.FONT_NAMES = { "Normal", "Large", "Huge" }

CFG.SPEECH.SECONDS = { 5.25, 7, 9 }

function Bridge.speechSeconds()
    return CFG.SPEECH.SECONDS[speechOpts().seconds] or 5.25
end

function Bridge.speechHoldMs()
    local seconds = Bridge.speechSeconds()
    local multiplier = 1
    pcall(function()
        local gameTime = getGameTime()
        if gameTime ~= nil then multiplier = tonumber(gameTime:getTrueMultiplier()) or 1 end
    end)
    if multiplier <= 0 then multiplier = 1 end
    local ms = seconds * 1000 / multiplier
    if ms < 1000 then ms = 1000 end
    if ms > 20000 then ms = 20000 end
    return ms + math.min(250, ms * 0.05)
end

function Bridge.speechTag(text)
    return "[cdt=" .. tostring(Bridge.speechSeconds()) .. "]" .. tostring(text)
end

function Bridge.speechMaxLines()
    return speechOpts().maxLines
end

function Bridge.companionSpeechMode()
    local mode = speechOpts().mode
    if Bridge.speechLoggedMode ~= mode then
        Bridge.speechLoggedMode = mode
        log("companion speech mode=" .. tostring(mode))
    end
    return mode
end

function Bridge.speechBubblesOn()
    local mode = Bridge.companionSpeechMode()
    return mode == 1 or mode == 3
end

function Bridge.subtitlesOn()
    local mode = Bridge.companionSpeechMode()
    return mode == 2 or mode == 3
end

function Bridge.clearSpeechOverlay()
    Bridge.speechLines = {}
end

local function speechOverlayApplies(z)
    if z == nil or z ~= Bridge.body then return false end
    if BridgeCar ~= nil and type(BridgeCar.withRed) == "function" then
        local ok, inCar = pcall(BridgeCar.withRed, BridgeData.owner())
        if ok and inCar then return false end
    end
    return true
end

local function speechClean(text)
    local s = tostring(text or "")
    s = s:gsub("%[img=[^%]]*%]", "")
    s = s:gsub("%[/?col[^%]]*%]", "")
    s = s:gsub("<[^>]*>", "")
    return s
end

function Bridge.speechOverlayAdd(z, text)
    local limit = Bridge.speechMaxLines()
    local s = speechClean(text)
    if s == "" then return end
    while #Bridge.speechLines >= limit do
        table.remove(Bridge.speechLines, 1)
    end
    pcall(function() z:addLineChatElement("", 1, 1, 1) end)
    Bridge.speechLines[#Bridge.speechLines + 1] = {
        text = s,
        untilMs = getTimestampMs() + Bridge.speechHoldMs(),
    }
end

function Bridge.speechOverlayPrune()
    local now = 0
    local okNow, nowGot = pcall(getTimestampMs)
    if okNow and nowGot ~= nil then now = nowGot end
    for i = #Bridge.speechLines, 1, -1 do
        if now >= Bridge.speechLines[i].untilMs then
            table.remove(Bridge.speechLines, i)
        end
    end
end

CFG.SPEECH.MAX_CHARS = 75

CFG.SPEECH.FADE_MS = 500

CFG.SPEECH.ANCHOR_Z = 0.6667

local function speechWrap(text)
    local rows = {}
    local source = tostring(text or "") .. "\n"
    for paragraph in source:gmatch("(.-)\n") do
        if paragraph == "" then
            rows[#rows + 1] = ""
        else
            local line = ""
            for word in paragraph:gmatch("%S+") do
                local attempt = line == "" and word or (line .. " " .. word)
                if line ~= "" and #attempt > CFG.SPEECH.MAX_CHARS then
                    rows[#rows + 1] = line
                    line = word
                else
                    line = attempt
                end
                while #line > CFG.SPEECH.MAX_CHARS do
                    rows[#rows + 1] = string.sub(line, 1, CFG.SPEECH.MAX_CHARS)
                    line = string.sub(line, CFG.SPEECH.MAX_CHARS + 1)
                end
            end
            if line ~= "" then rows[#rows + 1] = line end
        end
    end
    if #rows == 0 then rows[1] = "" end
    return rows
end

local plainWrapRows = {}
local plainWrapCount = 0

local function speechWrapCached(text)
    local key = text or ""
    local rows = plainWrapRows[key]
    if rows ~= nil then return rows end
    rows = speechWrap(key)
    plainWrapCount = plainWrapCount + 1
    if plainWrapCount > 256 then
        plainWrapRows = {}
        plainWrapCount = 0
    end
    plainWrapRows[key] = rows
    return rows
end

local function wrapRowsFor(font, maxWidth, hardSplit)
    local perFont = wrapFonts[font]
    if perFont == nil then perFont = {} wrapFonts[font] = perFont end
    local perWidth = perFont[maxWidth]
    if perWidth == nil then perWidth = {} perFont[maxWidth] = perWidth end
    local perSplit = perWidth[hardSplit]
    if perSplit == nil then perSplit = {} perWidth[hardSplit] = perSplit end
    return perSplit
end

local function speechWrapMeasured(font, text, maxWidth, hardSplit)
    maxWidth = maxWidth or 420
    local key = text or ""
    local cache = wrapRowsFor(font, maxWidth, hardSplit == true)
    local hit = cache[key]
    if hit ~= nil then return hit end
    local rows = {}
    local tm = getTextManager()
    local source = tostring(text or "") .. "\n"
    for paragraph in source:gmatch("(.-)\n") do
        if paragraph == "" then
            rows[#rows + 1] = ""
        else
            local line = ""
            for word in paragraph:gmatch("%S+") do
                local attempt = line == "" and word or (line .. " " .. word)
                local width = 0
                pcall(function() width = tm:MeasureStringX(font, attempt) end)
                if line ~= "" and width > maxWidth then
                    rows[#rows + 1] = line
                    line = word
                else
                    line = attempt
                end
                if hardSplit then
                    while #line > 1 do
                        local lineWidth = 0
                        pcall(function() lineWidth = tm:MeasureStringX(font, line) end)
                        if lineWidth <= maxWidth then break end
                        local cut = #line - 1
                        while cut > 1 do
                            local pieceWidth = 0
                            pcall(function() pieceWidth = tm:MeasureStringX(font, string.sub(line, 1, cut)) end)
                            if pieceWidth <= maxWidth then break end
                            cut = cut - 1
                        end
                        rows[#rows + 1] = string.sub(line, 1, cut)
                        line = string.sub(line, cut + 1)
                    end
                end
            end
            if line ~= "" then rows[#rows + 1] = line end
        end
    end
    if #rows == 0 then rows[1] = "" end
    wrapCount = wrapCount + 1
    if wrapCount > 256 then
        wrapFonts = setmetatable({}, { __mode = "k" })
        wrapCount = 0
        cache = wrapRowsFor(font, maxWidth, hardSplit == true)
    end
    cache[key] = rows
    return rows
end

function Bridge.speechWrapRows(font, text, maxWidth, hardSplit)
    return speechWrapMeasured(font, text, maxWidth, hardSplit)
end

function Bridge.speechOverlayDraw()
    if Bridge == nil then return end
    if not Bridge.speechBubblesOn() then
        if #Bridge.speechLines > 0 then Bridge.clearSpeechOverlay() end
        return
    end
    local body = Bridge.body
    local owner = BridgeData.owner()
    if body == nil or owner == nil then return end
    Bridge.speechOverlayPrune()
    if #Bridge.speechLines == 0 then return end
    if Bridge.speechMaxLines() <= 1 then Bridge.clearSpeechOverlay() return end
    if BridgeCar ~= nil and type(BridgeCar.withRed) == "function" then
        local carOK, inCar = pcall(BridgeCar.withRed, owner)
        if carOK and inCar then Bridge.clearSpeechOverlay() return end
    end
    if dist2d(body, owner) > 30 then return end
    local ok, err = pcall(function()
        local bx = body:getX()
        local by = body:getY()
        local sx, anchorY = Bridge.screenPoint(0, bx, by, body:getZ(), CFG.SPEECH.ANCHOR_Z)
        if sx == nil or anchorY == nil then return end
        sx = math.floor(sx)
        anchorY = math.floor(anchorY)
        local font = Bridge.speechFont()
        local typed = Bridge.speechFontType() ~= nil
        local cr, cg, cb = Bridge.speechColor()
        local sr, sg, sb, sa = Bridge.speechShadow()
        local tm = getTextManager()
        local fontH = tm:getFontHeight(font)
        local lineH = fontH + 1
        local now = 0
        local okNow, nowGot = pcall(getTimestampMs)
        if okNow and nowGot ~= nil then now = nowGot end
        local totalRows = 0
        for i = 1, #Bridge.speechLines do
            local line = Bridge.speechLines[i]
            local rows = typed and speechWrapMeasured(font, line.text) or speechWrapCached(line.text)
            totalRows = totalRows + #rows
        end
        if totalRows == 0 then return end
        local y = anchorY - totalRows * lineH
        for i = 1, #Bridge.speechLines do
            local line = Bridge.speechLines[i]
            local alpha = 1
            local remaining = (line.untilMs or 0) - now
            if remaining < CFG.SPEECH.FADE_MS then
                alpha = remaining / CFG.SPEECH.FADE_MS
                if alpha < 0 then alpha = 0 end
            end
            local rows = typed and speechWrapMeasured(font, line.text) or speechWrapCached(line.text)
            local a = sa * alpha
            for r = 1, #rows do
                local text = rows[r]
                if alpha > 0 then
                    tm:DrawStringCentre(font, sx - 1, y, text, sr, sg, sb, a)
                    tm:DrawStringCentre(font, sx + 1, y, text, sr, sg, sb, a)
                    tm:DrawStringCentre(font, sx, y - 1, text, sr, sg, sb, a)
                    tm:DrawStringCentre(font, sx, y + 1, text, sr, sg, sb, a)
                    tm:DrawStringCentre(font, sx, y, text, cr, cg, cb, alpha)
                end
                y = y + lineH
            end
        end
    end)
    if not ok then warn("speech overlay draw failed: " .. tostring(err)) end
end

function Bridge.clearSubtitles()
    Bridge.subtitleLines = {}
end

function Bridge.subtitleApplies(z)
    if z == nil then return false end
    if z == Bridge.body then return true end
    if z == BridgeData.owner() then return true end
    return false
end

function Bridge.subtitleAdd(z, text)
    local s = speechClean(text)
    if s == "" then return false end
    local name = tostring(Bridge.companionName())
    local prefix = name .. ": "
    if string.sub(s, 1, #prefix) ~= prefix then s = prefix .. s end
    local limit = Bridge.speechMaxLines()
    while #Bridge.subtitleLines >= limit do
        table.remove(Bridge.subtitleLines, 1)
    end
    Bridge.subtitleLines[#Bridge.subtitleLines + 1] = {
        text = s,
        untilMs = getTimestampMs() + Bridge.speechHoldMs(),
    }
    return true
end

function Bridge.subtitlePrune()
    local now = 0
    local okNow, nowGot = pcall(getTimestampMs)
    if okNow and nowGot ~= nil then now = nowGot end
    for i = #Bridge.subtitleLines, 1, -1 do
        if now >= Bridge.subtitleLines[i].untilMs then
            table.remove(Bridge.subtitleLines, i)
        end
    end
end

function Bridge.subtitlesBlockedByUI()
    local blocked = false
    pcall(function()
        if UIManager ~= nil and UIManager.isModalVisible ~= nil
            and UIManager.isModalVisible() then blocked = true end
        if not blocked and ISWorldMap_instance ~= nil
            and ISWorldMap_instance:isVisible() then blocked = true end
    end)
    return blocked
end

function Bridge.subtitleDraw()
    if Bridge == nil then return end
    if not Bridge.subtitlesOn() then
        if #Bridge.subtitleLines > 0 then Bridge.clearSubtitles() end
        return
    end
    Bridge.subtitlePrune()
    if #Bridge.subtitleLines == 0 then return end
    if Bridge.subtitlesBlockedByUI() then return end
    if BridgeData == nil or BridgeData.owner() == nil then return end
    local ok, err = pcall(function()
        local sw = getCore():getScreenWidth()
        local sh = getCore():getScreenHeight()
        local font = Bridge.speechFont()
        local cr, cg, cb = Bridge.speechColor()
        local sr, sg, sb, sa = Bridge.speechShadow()
        local tm = getTextManager()
        local lineH = tm:getFontHeight(font) + 1
        local maxWidth = sw * 0.55
        local now = 0
        local okNow, nowGot = pcall(getTimestampMs)
        if okNow and nowGot ~= nil then now = nowGot end
        local total = 0
        for i = 1, #Bridge.subtitleLines do
            local line = Bridge.subtitleLines[i]
            local alpha = 1
            local remaining = (line.untilMs or 0) - now
            if remaining < CFG.SPEECH.FADE_MS then
                alpha = remaining / CFG.SPEECH.FADE_MS
                if alpha < 0 then alpha = 0 end
            end
            if alpha > 0 then
                local rows = speechWrapMeasured(font, line.text, maxWidth, true)
                for r = 1, #rows do
                    if rows[r] ~= "" then total = total + 1 end
                end
            end
        end
        if total == 0 then return end
        local visible = total > 6 and 6 or total
        local skip = total - visible
        local y = math.floor(sh * 0.82) - visible * lineH
        local cx = sw / 2
        for i = 1, #Bridge.subtitleLines do
            local line = Bridge.subtitleLines[i]
            local alpha = 1
            local remaining = (line.untilMs or 0) - now
            if remaining < CFG.SPEECH.FADE_MS then
                alpha = remaining / CFG.SPEECH.FADE_MS
                if alpha < 0 then alpha = 0 end
            end
            if alpha > 0 then
                local rows = speechWrapMeasured(font, line.text, maxWidth, true)
                for r = 1, #rows do
                    local text = rows[r]
                    if text ~= "" then
                        if skip > 0 then
                            skip = skip - 1
                        else
                            tm:DrawStringCentre(font, cx + 1, y + 1, text, sr, sg, sb, sa * alpha)
                            tm:DrawStringCentre(font, cx, y, text, cr, cg, cb, alpha)
                            y = y + lineH
                        end
                    end
                end
            end
        end
    end)
    if not ok and Bridge.subtitleWarned ~= true then
        Bridge.subtitleWarned = true
        warn("subtitle draw failed: " .. tostring(err))
    end
end

function Bridge.speechLineFor(z, text, expectId)
    if z == nil then return false, "no body" end
    if expectId ~= nil then
        local pid = nil
        pcall(function() pid = z:getPersistentOutfitID() end)
        if pid ~= expectId then return false, "wrong body" end
        local marked = false
        pcall(function() marked = z:getVariableBoolean(Bridge.BODY_VAR) == true end)
        if not marked then return false, "not companion" end
    end
    local mode = Bridge.companionSpeechMode()
    local subtitles = (mode == 2 or mode == 3)
    local bubbles = (mode == 1 or mode == 3)
    local subtitleOK = false
    if subtitles and Bridge.subtitleApplies(z) then
        subtitleOK = Bridge.subtitleAdd(z, text) == true
    end
    local maxLines = Bridge.speechMaxLines()
    if bubbles and speechOverlayApplies(z) then
        if maxLines > 1 then
            Bridge.speechOverlayAdd(z, text)
            return true
        end
        Bridge.clearSpeechOverlay()
    end
    if not bubbles then
        if subtitleOK then return true end
        if subtitles and Bridge.subtitleApplies(z) and tostring(text or "") ~= "" then
            return true
        end
        return false, "speech display off"
    end
    local fontIndex = Bridge.speechFontIndex()
    local seconds = Bridge.speechSeconds()
    local typeIndex = Bridge.speechFontTypeIndex()
    local typeFace = Bridge.SPEECH_FACES[typeIndex]
    local typeName = typeFace ~= nil and typeFace.name or "Default"
    local rawColor = Bridge.speechColorRaw()
    if Bridge.speechLoggedFont ~= fontIndex or Bridge.speechLoggedSeconds ~= seconds
        or Bridge.speechLoggedType ~= typeIndex or Bridge.speechLoggedColor ~= rawColor then
        Bridge.speechLoggedFont, Bridge.speechLoggedSeconds = fontIndex, seconds
        Bridge.speechLoggedType, Bridge.speechLoggedColor = typeIndex, rawColor
        local cr, cg, cb = Bridge.speechColor()
        log(string.format("speech settings font=%s type=%s color=%d,%d,%d duration=%s s",
            tostring(CFG.SPEECH.FONT_NAMES[fontIndex] or "Dialogue"), tostring(typeName),
            math.floor(cr * 255 + 0.5), math.floor(cg * 255 + 0.5), math.floor(cb * 255 + 0.5),
            tostring(seconds)))
    end
    local cr, cg, cb = Bridge.speechColor()
    local displayText = Bridge.speechTag(text)
    local ok, err = pcall(function()
        z:addLineChatElement(displayText, cr, cg, cb,
            Bridge.speechFont(), 30.0, "default",
            true, false, false, false, false, true)
    end)
    if ok then return true end
    return false, err
end

function Bridge.speechBusy()
    Bridge.speechOverlayPrune()
    if #Bridge.speechLines > 0 then return true end
    if Bridge.subtitlesOn() then
        Bridge.subtitlePrune()
        if #Bridge.subtitleLines > 0 then return true end
    end
    local now = 0
    pcall(function() now = getTimestampMs() end)
    return now < (Bridge.speakUntilMs or 0)
end

function Bridge.noteSpoken(untilMs)
    Bridge.speakUntilMs = untilMs
end

function Bridge.speechInfo()
    local now = 0
    pcall(function() now = getTimestampMs() end)
    local remaining = math.max(0, (Bridge.speakUntilMs or 0) - now)
    local typeIndex = Bridge.speechFontTypeIndex()
    local typeFace = Bridge.SPEECH_FACES[typeIndex]
    local typeName = typeFace ~= nil and typeFace.name or "Default"
    local cr, cg, cb = Bridge.speechColor()
    if Bridge.subtitlesOn() then Bridge.subtitlePrune() end
    return string.format("font=%s type=%s color=%d,%d,%d seconds=%s remaining=%dms mode=%d subtitles=%d overlay=%d",
        tostring(CFG.SPEECH.FONT_NAMES[Bridge.speechFontIndex()] or "Dialogue"),
        tostring(typeName),
        math.floor(cr * 255 + 0.5), math.floor(cg * 255 + 0.5), math.floor(cb * 255 + 0.5),
        tostring(Bridge.speechSeconds()), remaining,
        Bridge.companionSpeechMode(), #Bridge.subtitleLines, #Bridge.speechLines)
end

Bridge.speechGapAt = Bridge.speechGapAt or {}

CFG.SPEECH.GAP_FOOT = 8 * 60

CFG.SPEECH.GAP_CAR = 12 * 60

CFG.SPEECH.HEALTH_EVENTS = {
    EvHealthHalf = true, EvDying = true, EvDyingLast = true,
    EvBite = true, EvBullet = true, EvBulletNoTools = true,
    EvGlass = true, EvGlassNoTweezers = true, EvDeep = true, EvDeepNoSuture = true,
    EvFracture = true, EvFractureNoSplint = true, EvBurn = true, EvCut = true,
    EvScratch = true, EvBleed = true, EvBleedNoBandage = true, EvHurtAsk = true,
    EvFightBite = true, EvFightHurt = true, EvPlayerHit = true,
}

function Bridge.speechContext()
    local owner = nil
    pcall(function() owner = BridgeData ~= nil and BridgeData.owner() or nil end)
    if owner == nil then return "foot" end
    local car = false
    pcall(function()
        if BridgeCar ~= nil and type(BridgeCar.withRed) == "function" then
            car = BridgeCar.withRed(owner) == true
        end
    end)
    if not car then
        pcall(function() car = owner:getVehicle() ~= nil end)
    end
    return car and "car" or "foot"
end

function Bridge.markSpeech(ctx)
    if Bridge.speechGapAt == nil then Bridge.speechGapAt = {} end
    ctx = ctx or Bridge.speechContext()
    Bridge.speechGapAt[ctx] = tonumber(Bridge.time) or 0
end

local function speechGapFor(ctx)
    return ctx == "car" and CFG.SPEECH.GAP_CAR or CFG.SPEECH.GAP_FOOT
end

function Bridge.speechGapActive(ctx)
    ctx = ctx or Bridge.speechContext()
    local at = Bridge.speechGapAt ~= nil and Bridge.speechGapAt[ctx] or nil
    if at == nil then return false end
    return (tonumber(Bridge.time) or 0) - at < speechGapFor(ctx)
end

function Bridge.speechGapRemaining(ctx)
    ctx = ctx or Bridge.speechContext()
    local at = Bridge.speechGapAt ~= nil and Bridge.speechGapAt[ctx] or nil
    if at == nil then return 0 end
    local left = speechGapFor(ctx) - ((tonumber(Bridge.time) or 0) - at)
    if left < 0 then left = 0 end
    return left / 60
end

function Bridge.isHealthSpeech(event)
    local name = tostring(event or "")
    if name == "" then return false end
    name = name:gsub("Quiet$", "")
    if name:sub(1, 5) == "Heal_" or name:sub(1, 5) == "Fire_" or name:sub(1, 3) == "We_" then
        return true
    end
    return CFG.SPEECH.HEALTH_EVENTS[name] == true
end

function Bridge.speechInCombat()
    if BridgeFight == nil then return false end
    if BridgeFight.state ~= nil and BridgeFight.state ~= "idle" then return true end
    return BridgeFight.target ~= nil
end

function Bridge.speechAllowed(event, kind, ctx)
    kind = kind or "ambient"
    if kind == "health" or Bridge.isHealthSpeech(event) then return true end
    ctx = ctx or Bridge.speechContext()
    if ctx == "car" then
        if kind ~= "drive" then return false end
    elseif kind == "drive" then
        return false
    end
    if Bridge.speechGapActive(ctx) then return false end
    if ctx == "foot" and Bridge.speechInCombat() then return kind == "combat" end
    return true
end

function Bridge.speechNoise(body)
    local mode = Bridge.talkNoise
    if mode ~= "normal" and mode ~= "far" then return end
    if body == nil then return end
    local radius, volume = 6, 1
    if mode == "far" then radius, volume = 12, 2 end
    if Bridge.talkWhisper == true then
        local sneaking = false
        pcall(function()
            local red = BridgeData ~= nil and type(BridgeData.owner) == "function" and BridgeData.owner() or nil
            if red ~= nil and red:isSneaking() == true then sneaking = true end
        end)
        if not sneaking then
            pcall(function()
                if body:getVariableBoolean("NotAloneSneak") == true then sneaking = true end
            end)
        end
        local near = false
        pcall(function()
            if BridgeZScan ~= nil and type(BridgeZScan.count) == "function" then
                near = BridgeZScan.count(body:getX(), body:getY(), body:getZ(), 12, "social", { tag = "speech.noise" }) > 0
            end
        end)
        local calm = true
        pcall(function()
            if BridgeSocial ~= nil and type(BridgeSocial.recentFight) == "function" then
                calm = BridgeSocial.recentFight() ~= true
            end
        end)
        if (sneaking or near) and calm then
            radius, volume = 2, 1
        end
    end
    pcall(function()
        addSound(body, math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ()), radius, volume)
    end)
end

function Bridge.speakText(text, opts)
    if Bridge.quiet() and not (opts ~= nil and opts.ack == true) then
        Bridge.lastSpokeText = tostring(text)
        Bridge.lastSpokeWhere = "quiet"
        Bridge.lastSpokeShown = false
        if type(Bridge.markSpeech) == "function" then Bridge.markSpeech() end
        pcall(function() Bridge.bridgeEvent((opts ~= nil and opts.kind) or "line", tostring(text)) end)
        return text
    end
    Bridge.lastSpokeText = tostring(text)
    Bridge.lastSpokeWhere = "none"
    Bridge.lastSpokeShown = false

    local inCar = BridgeCar ~= nil and BridgeCar.withRed(BridgeData.owner())
        and (not Bridge.alive() or BridgeCar.holdHidden())

    if Bridge.speechGraced() and not inCar then
        Bridge.lastSpokeWhere = "grace"
        log("speech held during spawn grace (" .. tostring(math.ceil((Bridge.speakGraceUntil or 0) - Bridge.time)) .. "t): " .. tostring(text))
        return text
    end

    if type(Bridge.markSpeech) == "function" then Bridge.markSpeech() end

    if Bridge.speechHook ~= nil then
        pcall(Bridge.speechHook, (opts ~= nil and opts.kind) or "line", tostring(text))
    end

    Bridge.lastSpokeAt = Bridge.time

    if BridgeSocial ~= nil and type(BridgeSocial.noteSaid) == "function" then
        pcall(function() BridgeSocial.noteSaid(text) end)
    end


    pcall(function() log("line hex:" .. BridgeChat.toHex(tostring(text))) end)


    local shown, where = false, "blocked"
    if inCar then
        shown = Bridge.carLine(text) == true
        where = shown and "car" or "blocked"
        if shown then
            local untilMs = getTimestampMs() + Bridge.speechHoldMs()
            Bridge.noteSpoken(untilMs)
        end
    elseif Bridge.alive() then
        local okLine, lineErr = Bridge.speechLineFor(Bridge.body, text)
        if not okLine then warn("overhead line failed: " .. tostring(lineErr)) end
        shown = okLine == true
        where = shown and "overhead" or "blocked"
        if shown then
            local untilMs = getTimestampMs() + Bridge.speechHoldMs()
            Bridge.noteSpoken(untilMs)
            if BridgeName ~= nil then BridgeName.spoke(Bridge.body, untilMs) end
        end
    end
    if Bridge.mp then

        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "say", { text = text, chat = false, car = inCar or nil }) end)
        shown, where = true, "mp"
    elseif BridgeChat ~= nil and BridgeChat.sayCompanion ~= nil then
        pcall(function() BridgeChat.sayCompanion(text) end)
    end
    Bridge.lastSpokeShown = shown == true
    Bridge.lastSpokeWhere = where
    return text
end
