require "OptionScreens/CharacterCreationMain"
require "ISUI/ISLabel"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISPanel"
require "ISUI/ISTickBox"
require "ThisIsYourLife/TIYLAppearanceSkin"
require "ThisIsYourLife/TIYLOriginMapBoard"


TIYLFullClothingUIFix = TIYLFullClothingUIFix or {}
local Fix = TIYLFullClothingUIFix

if Fix.allClothesUnlockedEnabled == nil then
    Fix.allClothesUnlockedEnabled = true
end

local originalArrangeClothingUI = CharacterCreationMain.arrangeClothingUI
local originalArrangeRightSide = CharacterCreationMain.arrangeClothingRightSideElements
local originalDisableBtn = CharacterCreationMain.disableBtn
local originalUpdate = CharacterCreationMain.update
local originalPrerender = CharacterCreationMain.prerender
local originalTIYLApplyLayout = TIYL.AppearanceSkin.applyLayout
local originalTIYLRestoreLayout = TIYL.AppearanceSkin.restoreVanillaLayout
local originalTIYLDrawCentre = TIYL.TextLayout and TIYL.TextLayout.drawCentre
local originalRandomizeOutfitClicked = CharacterCreationMain.onRandomizeOutfitClicked
local originalOnClothingComboSelected = CharacterCreationMain.onClothingComboSelected
local originalOnOutfitSelected = CharacterCreationMain.onOutfitSelected
local originalOnSkinColorPicked = CharacterCreationMain.onSkinColorPicked
local originalOnGenderSelected = CharacterCreationMain.onGenderSelected

local PANEL_WIDTH_THRESHOLD = 700
local MARGIN = 10
local GAP = 5
local LABEL_GAP = 1
local ROW_GAP = 6
local CATEGORY_TOP_GAP = 8
local CATEGORY_BOTTOM_GAP = 3
local PINNED_RANDOM_TOP = 10
local PINNED_RANDOM_RIGHT = 18
local SCROLLBAR_INSET = 2
local BOX2_HEADER_RATIO = 0.105
local BOX4_ART_W = 704
local BOX4_ART_H = 172
-- Art units from the top edge of the Box 4 card down to the workflow button row
-- (backButton). Used to keep the appearance stack inside the card.
local BOX4_ART_HEADER_H = 105
local NAME_LABEL_GAP = 8
local CREATOR_UI_SCALE = 1.05
local APPROVAL_STAMP_PATH = "media/textures/ui/TIYL_Kentucky_DMV_Approved_Stamp.png"
local STATUS_APPROVED_PATH = "media/textures/ui/TIYL_Status_Approved.png"
local STATUS_INCOMPLETE_PATH = "media/textures/ui/TIYL_Status_Incomplete.png"

local function wardrobeTopInset(panel)
    return 6
end
local MIN_CONTROL_WIDTH = 80
local MIN_DECAL_WIDTH = 110

local CATEGORY_ORDER = {
    "HEAD",
    "FACE",
    "NECK",
    "TORSO",
    "FULL BODY / DRESSES",
    "HANDS",
    "WAIST",
    "LEGS",
    "FEET",
    "BACK",
    "ACCESSORIES",
    "WEAPON / SCABBARD SLOTS",
    "OTHER / SPECIAL SLOTS",
}

local function shiftCreatorRootsY(screen, offset)
    if not screen or offset == 0 then return end
    local widgets = {
        screen.characterPanel,
        screen.avatarPanel,
        screen.clothingPanel,
        screen.backButton,
        screen.randomButton,
        screen.presetPanel,
        screen.playButton,
    }
    for _, widget in ipairs(widgets) do
        if widget and widget.getY and widget.setY then
            widget:setY(widget:getY() - offset)
        end
    end
end

local function callScaledTIYLLayout(screen)
    if not screen or CREATOR_UI_SCALE == 1 then
        return originalTIYLApplyLayout(screen)
    end

    local realHeight = screen.height
    local virtualHeight = realHeight * CREATOR_UI_SCALE
    local offset = (virtualHeight - realHeight) * 0.5
    screen.height = virtualHeight
    local ok, result = pcall(originalTIYLApplyLayout, screen)
    screen.height = realHeight
    if not ok then error(result) end

    shiftCreatorRootsY(screen, offset)
    return result
end

local function callScaledTIYLPrerender(screen, ...)
    if not screen or CREATOR_UI_SCALE == 1 then
        return originalPrerender(screen, ...)
    end

    local drawTextureScaled = screen.drawTextureScaled
    screen.drawTextureScaled = function(panel, texture, x, y, w, h, ...)
        if TIYL.AppearanceSkin and texture == TIYL.AppearanceSkin.texture then
            local scaledW = w * CREATOR_UI_SCALE
            local scaledH = h * CREATOR_UI_SCALE
            x = x - (scaledW - w) * 0.5
            y = y - (scaledH - h) * 0.5
            w, h = scaledW, scaledH
        end
        return drawTextureScaled(panel, texture, x, y, w, h, ...)
    end

    local ok, result = pcall(originalPrerender, screen, ...)
    screen.drawTextureScaled = drawTextureScaled
    if not ok then error(result) end
    return result
end

local function syncAllClothesUnlocked(force, desiredOverride)
    local desired = desiredOverride
    if desired == nil then desired = Fix.allClothesUnlockedEnabled ~= false end
    if not force and Fix.tiylLastSyncedAllClothes == desired then return end

    if SandboxVars then
        SandboxVars.AllClothesUnlocked = desired
    end

    if getSandboxOptions then
        local ok, options = pcall(getSandboxOptions)
        if ok and options then
            local current = nil
            pcall(function()
                current = options:getAllClothesUnlocked() == true
            end)

            if current ~= desired then
                local setDirect = false
                pcall(function()
                    if options.allClothesUnlocked and options.allClothesUnlocked.setValue then
                        options.allClothesUnlocked:setValue(desired)
                        setDirect = true
                    end
                end)
                if not setDirect then
                    pcall(function() options:set("AllClothesUnlocked", desired) end)
                end
                pcall(function() options:toLua() end)
            end
        end
    end

    Fix.tiylLastSyncedAllClothes = desired
end

local function approvalReady(screen)
    if not (screen and screen.forenameEntry and screen.surnameEntry) then return false end
    local forename = screen.forenameEntry:getText():trim()
    local surname = screen.surnameEntry:getText():trim()
    return forename ~= "" and surname ~= ""
end

local function drawRotatedTexture(panel, tex, x, y, w, h, angle, alpha)
    if not (panel and tex) then return end
    local cx, cy = x + w / 2, y + h / 2
    local theta = math.rad(angle or 0)
    local cosT, sinT = math.cos(theta), math.sin(theta)
    local hw, hh = w / 2, h / 2
    local function point(px, py)
        return cx + px * cosT - py * sinT,
            cy + px * sinT + py * cosT
    end
    local tlx, tly = point(-hw, -hh)
    local trx, tryy = point(hw, -hh)
    local brx, bry = point(hw, hh)
    local blx, bly = point(-hw, hh)
    panel:drawTextureAllPoint(tex, tlx, tly, trx, tryy, brx, bry, blx, bly,
        alpha or 1, 1, 1, 1)
end

local function widgetOffsetToAncestor(widget, ancestor)
    if not widget or not ancestor then return 0, 0, false end

    local x, y = 0, 0
    local node = widget
    local guard = 0
    while node and node ~= ancestor and guard < 24 do
        if node.getX then x = x + (node:getX() or 0) end
        if node.getY then y = y + (node:getY() or 0) end
        node = node.parent
        guard = guard + 1
    end
    if node == ancestor then return x, y, true end

    local ok, wx, wy, ax, ay = pcall(function()
        return widget:getAbsoluteX(), widget:getAbsoluteY(),
            ancestor:getAbsoluteX(), ancestor:getAbsoluteY()
    end)
    if ok and wx and wy and ax and ay then
        return wx - ax, wy - ay, true
    end
    return 0, 0, false
end

local function ensureApprovalStampOverlay(screen)
    if not screen then return end

    if not Fix.approvalStampTexture then
        Fix.approvalStampTexture = getTexture(APPROVAL_STAMP_PATH)
    end
    if not Fix.approvalStampTexture then return end

    local overlay = screen.tiylApprovalStampOverlay
    if not overlay or overlay.parent ~= screen then
        if overlay and overlay.parent and overlay.parent.removeChild then
            overlay.parent:removeChild(overlay)
        end

        overlay = ISPanel:new(0, 0, screen:getWidth(), screen:getHeight())
        overlay:initialise()
        overlay.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
        overlay.borderColor = { r = 0, g = 0, b = 0, a = 0 }
        overlay.tiylApprovalOwner = screen
        overlay.prerender = function(_self) end
        overlay.render = function(_self)
            local owner = _self.tiylApprovalOwner
            if not owner or not approvalReady(owner) then return end

            local tex = Fix.approvalStampTexture or getTexture(APPROVAL_STAMP_PATH)
            if not tex then return end

            local outer = owner.avatarPanel
            local photo = outer and outer.avatarPanel or nil
            if not photo then return end

            local px, py, ok = widgetOffsetToAncestor(photo, owner)
            if not ok then
                local absOK, photoX, photoY, ownerX, ownerY = pcall(function()
                    return photo:getAbsoluteX(), photo:getAbsoluteY(),
                        owner:getAbsoluteX(), owner:getAbsoluteY()
                end)
                if not absOK then return end
                px, py = photoX - ownerX, photoY - ownerY
            end

            local pw, ph = photo:getWidth(), photo:getHeight()
            local stampW = math.max(130, math.floor(pw * 0.34))
            local stampH = math.max(72, math.floor(stampW * 0.66))
            stampW = math.min(stampW, math.max(95, pw - 24))
            stampH = math.min(stampH, math.max(68, ph * 0.40))

            local insetX = math.max(10, math.floor(pw * 0.025))
            local insetY = math.max(10, math.floor(ph * 0.025))
            local x = px + pw - stampW - insetX
            local y = py + insetY

            drawRotatedTexture(_self, tex, x, y, stampW, stampH, -5.0, 0.55)
        end

        pcall(function() overlay:setCapture(false) end)
        pcall(function()
            if overlay.javaObject and overlay.javaObject.setConsumeMouseEvents then
                overlay.javaObject:setConsumeMouseEvents(false)
            end
        end)

        screen:addChild(overlay)
        screen.tiylApprovalStampOverlay = overlay
    end

    overlay.tiylApprovalOwner = screen
    overlay:setX(0)
    overlay:setY(0)
    overlay:setWidth(screen:getWidth())
    overlay:setHeight(screen:getHeight())
    overlay:setVisible(true)
    pcall(function() overlay:bringToTop() end)
end

local function isVisible(widget)
    return widget and widget.isVisible and widget:isVisible()
end

local function getBounds(widget)
    if not widget then return nil end
    return {
        x = widget:getX(),
        y = widget:getY(),
        w = widget:getWidth(),
        h = widget:getHeight(),
        visible = widget.isVisible and widget:isVisible() or true,
    }
end

local function setBounds(widget, saved)
    if not widget or not saved then return end
    widget:setX(saved.x)
    widget:setY(saved.y)
    widget:setWidth(saved.w)
    widget:setHeight(saved.h)
    if widget.setVisible and saved.visible ~= nil then
        widget:setVisible(saved.visible)
    end
end

local function clothingComboCount(screen)
    if not screen or not screen.clothingCombo then return 0 end
    local combo = screen.clothingCombo
    if screen.tiylClothingComboCountFor == combo and screen.tiylClothingComboCountCache ~= nil then
        return screen.tiylClothingComboCountCache
    end
    local count = 0
    for _ in pairs(combo) do count = count + 1 end
    screen.tiylClothingComboCountFor = combo
    screen.tiylClothingComboCountCache = count
    return count
end

local function isFullWardrobe(screen)
    if not screen then return false end
    local full = clothingComboCount(screen) >= 40
    screen.tiylFullWardrobeDetected = full or nil
    return full
end

local function isTIYLBox2(screen)
    if not screen or not screen.clothingPanel then return false end
    if screen.tiylFullClothingInBox2 == true then return true end
    if not screen.tiylVanillaBounds then return false end
    local width = screen.clothingPanel:getWidth()
    return width > 0 and width < PANEL_WIDTH_THRESHOLD
end

local function shouldEnhance(screen)
    return isTIYLBox2(screen) and screen.clothingCombo ~= nil
end

local function shouldCompact(screen)
    return shouldEnhance(screen) and isFullWardrobe(screen)
end

local function nativeWardrobeMode(screen)
    return Fix.allClothesUnlockedEnabled == false and
        shouldEnhance(screen) and not shouldCompact(screen)
end

local function box1ContentTargetY(screen)
    if not screen or not screen.characterPanel or not screen.forenameEntry then return nil end
    local scrollY = 0
    pcall(function() scrollY = screen.characterPanel:getYScroll() or 0 end)
    return screen.characterPanel:getY() + screen.forenameEntry:getY() +
        math.floor(screen.forenameEntry:getHeight() * 0.5) + scrollY
end

local function applyViewportBounds(screen)
    if not screen or not screen.clothingPanel then return end
    local base = screen.tiylFullClothingBox2Base
    if not base then return end

    local desiredY = box1ContentTargetY(screen)
    local minHeaderH = math.max(34, math.floor(base.h * 0.060))
    local panelY = base.y + minHeaderH
    if desiredY then panelY = math.max(panelY, desiredY) end
    panelY = math.min(panelY, base.y + math.floor(base.h * 0.18))

    local panel = screen.clothingPanel
    panel:setX(base.x)
    panel:setY(panelY)
    panel:setWidth(base.w)
    panel:setHeight(math.max(120, (base.y + base.h) - panelY))
    screen.tiylFullClothingHeaderHeight = panelY - base.y
end

local function onAllClothingToggle(screen, _index, selected)
    Fix.allClothesUnlockedEnabled = selected == true
    if screen then screen.tiylAllClothesModeDirty = true end
end

local function ensureAllClothingToggle(screen)
    if not screen then return end
    local base = screen.tiylFullClothingBox2Base
    if not base then return end

    if not screen.tiylAllClothesLabel then
        local label = ISLabel:new(0, 0, 18, "Full Wardrobe",
            0.10, 0.20, 0.32, 1, UIFont.Small, false)
        label:initialise()
        screen:addChild(label)
        screen.tiylAllClothesLabel = label
    end

    if not screen.tiylAllClothesTick then
        local tick = ISTickBox:new(0, 0, 28, 28, "", screen,
            function(target, index, selected)
                onAllClothingToggle(target, index, selected)
            end)
        tick:initialise()
        tick.autoWidth = false
        tick:addOption("")
        tick.borderColor = { r = 0, g = 0, b = 0, a = 0.95 }
        screen:addChild(tick)
        screen.tiylAllClothesTick = tick
    end

    local label = screen.tiylAllClothesLabel
    local tick = screen.tiylAllClothesTick
    local avatar = screen.avatarPanel
    if not avatar then return end

    local labelX = avatar:getX() + 18
    local tickX = labelX + label:getWidth() + 5
    local tickY = avatar:getY() - tick:getHeight() - 18

    label:setX(labelX)
    label:setY(tickY + math.floor((tick:getHeight() - label:getHeight()) * 0.5))
    tick:setX(tickX)
    tick:setY(tickY)
    tick:setSelected(1, isFullWardrobe(screen))
    tick:setVisible(true)
    label:setVisible(true)
end

local function trim(s)
    s = tostring(s or "")
    return s:match("^%s*(.-)%s*$") or s
end

local function visibleLabelText(label, fallback)
    if label then
        local ok, value = pcall(function() return label:getName() end)
        if ok and value and tostring(value) ~= "" then
            return tostring(value)
        end
        if label.name and tostring(label.name) ~= "" then
            return tostring(label.name)
        end
    end
    return tostring(fallback or "")
end

local function cleanSlotName(bodyLocation, vanillaLabel)
    local raw = trim(visibleLabelText(vanillaLabel, bodyLocation))
    local id = trim(tostring(bodyLocation or ""))

    if raw:find("^UI_ClothingType_") then
        raw = raw:gsub("^UI_ClothingType_", "")
    end

    if raw == "" or raw:find("^UI_") then
        raw = id
    end

    raw = raw:gsub("^.-:", "")
    raw = raw:gsub("^.-%.", "")
    raw = raw:gsub("_", " ")
    raw = raw:gsub("%-", " ")
    raw = raw:gsub("([a-z0-9])([A-Z])", "%1 %2")
    raw = raw:gsub("([A-Z])([A-Z][a-z])", "%1 %2")
    raw = raw:gsub("%s+", " ")
    raw = trim(raw)

    if raw == "" then raw = "Clothing Slot" end

    local normalized = raw:lower():gsub("[^%w]", "")
    if normalized == "apron" then
        raw = "Outer Torso Layer"
    end
    return raw
end

local function isBox4DetailSlot(bodyLocation, displayName)
    local id = tostring(bodyLocation or ""):lower():gsub("[^%w]", "")
    local name = tostring(displayName or ""):lower():gsub("[^%w]", "")
    return id == "bodydetail" or id == "bodydetail2" or
        name == "bodydetail" or name == "bodydetail2"
end

local function box4DetailIndex(bodyLocation, displayName)
    local id = tostring(bodyLocation or ""):lower():gsub("[^%w]", "")
    local name = tostring(displayName or ""):lower():gsub("[^%w]", "")
    if id == "bodydetail2" or name == "bodydetail2" then return 2 end
    if id == "bodydetail" or name == "bodydetail" then return 1 end
    return nil
end

local function containsAny(text, patterns)
    for _, pattern in ipairs(patterns) do
        if text:find(pattern, 1, true) then return true end
    end
    return false
end

local function itemNamesForSlot(screen, bodyLocation)
    local items = screen and screen.tiylFullClothingValidItems and
        screen.tiylFullClothingValidItems[bodyLocation]
    if not items then return "" end
    local names = {}
    for _, entry in ipairs(items) do
        names[#names + 1] = tostring(entry.displayName or entry.fullType or ""):lower()
    end
    return table.concat(names, " ")
end

local function categoryFor(bodyLocation, displayName, itemNames)
    local key = (tostring(bodyLocation or "") .. " " .. tostring(displayName or "")):lower()
    local itemsKey = tostring(itemNames or ""):lower()

    local tailId = tostring(bodyLocation or ""):lower():gsub("^.-:", ""):gsub("[^%w]", "")
    local tailName = tostring(displayName or ""):lower():gsub("[^%w]", "")
    if tailId == "tail" or tailName == "tail" then
        if containsAny(itemsKey, { "field pack", "backpack", "rucksack", "ruck", "daypack" }) then
            return "BACK"
        end
        return "WAIST"
    end

    if containsAny(key, { "gas mask pouch", "gasmask pouch", "gasmaskpouch" }) then
        return "TORSO"
    end
    if containsAny(key, { "gas mask doff", "gasmask doff", "gasmaskdoff" }) then
        return "HEAD"
    end

    if containsAny(key, {
        "scabbard", "sheath", "weapon", "holster", "katana", "wakizashi",
        "sword", "pistol", "rifle", "firearm", "quiver",
    }) then
        return "WEAPON / SCABBARD SLOTS"
    end

    if containsAny(key, { "backpack", "rucksack", "ruck", "back slot", "back" }) then
        return "BACK"
    end

    if containsAny(key, {
        "dress", "gown", "robe", "full suit", "fullsuit", "full body", "fullbody",
        "jumpsuit", "jump suit", "coverall", "coveralls", "overall", "overalls",
        "one piece", "onepiece", "body suit", "bodysuit", "hazmat", "boilersuit",
        "boiler suit",
    }) then
        return "FULL BODY / DRESSES"
    end

    if containsAny(key, {
        "bulky hooded jacket", "hooded jacket", "poncho hood", "sweater hood",
        "jacket hood", "coat hood", "hoodie", "poncho", "sweater", "jacket", "coat",
    }) then
        return "TORSO"
    end

    if containsAny(key, {
        "gas mask", "gasmask", "mask", "helmet", "headset", "headsets",
        "head", "hat", "cap", "hood", "balaclava", "scba head", "hair",
    }) then
        return "HEAD"
    end

    if containsAny(key, {
        "glasses", "goggle", "eyewear", "eye right", "eye left", "eyes",
        "eye ", "eyeshadow", "eye shadow", "face", "nose", "mouth", "lip",
        "earring", "ear ring", "earrings", "facial piercing", "face piercing",
    }) then
        return "FACE"
    end

    if containsAny(key, {
        "necklace", "neck", "scarf", "necktie", " tie", "collar", "choker",
        "pendant",
    }) then
        return "NECK"
    end

    if containsAny(key, {
        "glove", "hands", "hand", "mitten", "wrist", "finger", "bracelet",
        "bangle", "ring", "watch",
    }) then
        return "HANDS"
    end

    if containsAny(key, { "belt", "waist", "hip" }) then
        return "WAIST"
    end

    if containsAny(key, {
        "shirt", "tshirt", "t-shirt", "blouse", "sweatshirt", "tank top",
        "tanktop", "undershirt", "jersey",
    }) then
        return "TORSO"
    end

    if containsAny(key, {
        "pants", "trouser", "shorts", "skirt", "underwearbottom", "underwear bottom",
        "lowerbody", "lower body", "thigh", "legs", "leg ", "leggings",
    }) then
        return "LEGS"
    end

    if containsAny(key, {
        "shoes", "shoe", "boots", "boot", "socks", "sock", "feet", "foot",
        "anklet", "ankle",
    }) then
        return "FEET"
    end

    if containsAny(key, {
        "shirt", "tshirt", "t-shirt", "torso", "chest", "upperbody", "upper body",
        "bra", "underweartop", "underwear top", "tank top", "tanktop", "vest",
        "apron", "high vis", "hi vis", "high-vis", "hi-vis",
        "bandolier", "body gear", "bodygear", "manpack", "radio pouch", "chest rig",
    }) then
        return "TORSO"
    end

    if containsAny(key, {
        "accessory", "accessories", "jewelry", "jewellery", "piercing", "brooch",
        "charm", "badge", "utility",
    }) then
        return "ACCESSORIES"
    end

    return "OTHER / SPECIAL SLOTS"
end

local CAMERA_PRESETS = {
    full        = { zoom = -3, y = 0.00,  x = 0.00 },
    face        = { zoom = 14, y = -0.85, x = 0.00 },
    neck        = { zoom = 15, y = -0.70, x = 0.00 },
    torso       = { zoom = 11, y = -0.70, x = 0.00 },
    waist       = { zoom = 14, y = 0.00,  x = 0.00 },
    hands       = { zoom = 16, y = -0.48, x = 0.00, dir = "W" },
    wrist_left  = { zoom = 16, y = -0.48, x = -0.08, dir = "W" },
    wrist_right = { zoom = 16, y = -0.48, x = 0.08,  dir = "E" },
    gloves      = { zoom = 14, y = -0.48, x = 0.00, dir = "SW" },
    rear        = { zoom = 6,  y = -0.55, x = 0.00,  dir = "NW" },
    legs        = { zoom = 9,  y = -0.32, x = 0.00 },
    feet        = { zoom = 14, y = -0.12, x = 0.00,  dir = "SW" },
    hip_angle   = { zoom = 1,  y = -0.02, x = 0.00,  dir = "SE" },
    torso_angle = { zoom = 10, y = -0.38, x = 0.00,  dir = "SE" },
}


local function isoDirectionByName(name)
    if not name or not IsoDirections then return nil end
    if name == "N" then return IsoDirections.N end
    if name == "NE" then return IsoDirections.NE end
    if name == "E" then return IsoDirections.E end
    if name == "SE" then return IsoDirections.SE end
    if name == "S" then return IsoDirections.S end
    if name == "SW" then return IsoDirections.SW end
    if name == "W" then return IsoDirections.W end
    if name == "NW" then return IsoDirections.NW end
    return nil
end

local function cameraFocusForSlot(screen, bodyLocation, displayName)
    local raw = tostring(bodyLocation or '') .. ' ' .. tostring(displayName or '')
    local key = raw:lower():gsub('[^%w]', '')
    local slotId = tostring(bodyLocation or ''):lower():gsub('^.-:', ''):gsub('[^%w]', '')
    local slotName = tostring(displayName or ''):lower():gsub('[^%w]', '')

    local tailId = tostring(bodyLocation or ''):lower():gsub('^.-:', ''):gsub('[^%w]', '')
    local tailName = tostring(displayName or ''):lower():gsub('[^%w]', '')
    if tailId == 'tail' or tailName == 'tail' then return 'rear' end

    if slotId == 'gloves' or slotName == 'gloves' then return 'gloves' end

    local left = key:find('left', 1, true) ~= nil
    local right = key:find('right', 1, true) ~= nil
    local handish = containsAny(key, {
        'wrist', 'watch', 'bracelet', 'bangle', 'hand', 'finger', 'ring', 'glove',
    })
    if handish and left then return 'wrist_left' end
    if handish and right then return 'wrist_right' end

    local itemNames = itemNamesForSlot(screen, bodyLocation)
    local category = categoryFor(bodyLocation, displayName, itemNames)
    if category == 'HEAD' or category == 'FACE' then return 'face' end
    if category == 'NECK' then return 'neck' end
    if category == 'HANDS' then return 'hands' end
    if category == 'TORSO' then return 'torso' end
    if category == 'WAIST' then return 'waist' end
    if category == 'LEGS' then return 'legs' end
    if category == 'FEET' then return 'feet' end
    if category == 'BACK' then return 'rear' end
    if category == 'FULL BODY / DRESSES' then return 'full' end

    if category == 'WEAPON / SCABBARD SLOTS' then
        if containsAny(key, {
            'katanascabbardback', 'odachiscabbardback', 'wakizashiscabbardback',
            'tantoscabbardback', 'swordscabbardback',
        }) then
            return 'rear'
        end
        if containsAny(key, {
            'katanascabbardhip', 'odachiscabbardhip', 'wakizashiscabbardhip',
            'tantoscabbardhip', 'swordscabbardhip',
        }) then
            return 'hip_angle'
        end
        if key:find('shoulderholster', 1, true) then return 'torso_angle' end
        return 'full'
    end

    if category == 'OTHER / SPECIAL SLOTS' then return 'full' end
    return 'full'
end

local function setCameraFocus(screen, focus, bodyLocation)
    if not screen then return end
    screen.tiylCameraFocus = CAMERA_PRESETS[focus] and focus or 'full'
    screen.tiylCameraFocusBodyLocation = bodyLocation
    screen.tiylCameraAppliedKey = nil
end

local function restoreLegacyWheelZoom(screen)
    local avatar = screen and screen.avatarPanel
    local viewer = avatar and avatar.avatarPanel
    if not viewer or not viewer.tiylWheelZoomPatched then return end
    if viewer.tiylWheelZoomOriginal then viewer.onMouseWheel = viewer.tiylWheelZoomOriginal end
    viewer.tiylWheelZoomOriginal = nil
    viewer.tiylWheelZoomScreen = nil
    viewer.tiylWheelZoomPatched = nil
end

local function applyCameraFocus(screen, force)
    local avatar = screen and screen.avatarPanel
    local viewer = avatar and avatar.avatarPanel
    if not viewer then return end

    restoreLegacyWheelZoom(screen)

    if screen.tiylCameraDefaultDirection == nil and viewer.getDirection then
        pcall(function() screen.tiylCameraDefaultDirection = viewer:getDirection() end)
    end

    local hairExpanded = screen.hairTypeCombo and screen.hairTypeCombo.expanded
    local beardExpanded = screen.beardTypeCombo and screen.beardTypeCombo.expanded
    local focus = (hairExpanded or beardExpanded) and 'face' or
        (screen.tiylCameraFocus or 'full')
    local bodyLocation = (hairExpanded or beardExpanded) and '__grooming' or
        screen.tiylCameraFocusBodyLocation
    local focusKey = tostring(focus) .. '|' .. tostring(bodyLocation or '')
    screen.tiylCameraResolvedFocus = focus
    screen.tiylCameraResolvedBodyLocation = bodyLocation

    if not force and screen.tiylCameraAppliedKey == focusKey then return end
    screen.tiylCameraAppliedKey = focusKey

    local preset = CAMERA_PRESETS[focus] or CAMERA_PRESETS.full
    local zoomValue = preset.zoom
    pcall(function() viewer:setZoom(zoomValue) end)
    pcall(function() viewer:setYOffset(preset.y) end)
    pcall(function() viewer:setXOffset(preset.x) end)

    local dir = isoDirectionByName(preset.dir)
    if dir and viewer.setDirection then
        pcall(function() viewer:setDirection(dir) end)
    elseif focus == 'full' and screen.tiylCameraDefaultDirection and viewer.setDirection then
        pcall(function() viewer:setDirection(screen.tiylCameraDefaultDirection) end)
    end
end

local function patchCameraFocusCombo(screen, combo, bodyLocation, displayName, focusOverride)
    if not screen or not combo then return end
    combo.tiylCameraScreen = screen
    combo.tiylCameraBodyLocation = bodyLocation
    combo.tiylCameraDisplayName = displayName
    combo.tiylCameraFocusOverride = focusOverride

    if combo.tiylCameraFocusPatched then return end
    combo.tiylCameraOriginalOnMouseDown = combo.onMouseDown

    combo.onMouseDown = function(_self, x, y)
        local owner = _self.tiylCameraScreen
        if owner then
            local focus = _self.tiylCameraFocusOverride or
                cameraFocusForSlot(owner, _self.tiylCameraBodyLocation,
                    _self.tiylCameraDisplayName)
            setCameraFocus(owner, focus, _self.tiylCameraBodyLocation)
            owner.tiylCameraActiveCombo = _self
            owner.tiylCameraSawExpanded = false
            owner.tiylCameraOpenGrace = 4
            pcall(function() applyCameraFocus(owner, true) end)
        end

        local original = _self.tiylCameraOriginalOnMouseDown
        if original then return original(_self, x, y) end
    end

    combo.tiylCameraFocusPatched = true
end

local function resetCameraIfPopupClosed(screen)
    if not screen then return end
    local combo = screen.tiylCameraActiveCombo
    if not combo then return end

    if (screen.tiylCameraOpenGrace or 0) > 0 then
        screen.tiylCameraOpenGrace = screen.tiylCameraOpenGrace - 1
        if combo.expanded == true then screen.tiylCameraSawExpanded = true end
        return
    end

    if combo.expanded == true then
        screen.tiylCameraSawExpanded = true
        return
    end

    if screen.tiylCameraSawExpanded then
        screen.tiylCameraActiveCombo = nil
        screen.tiylCameraSawExpanded = nil
        screen.tiylCameraOpenGrace = nil
        setCameraFocus(screen, 'full', nil)
        applyCameraFocus(screen, true)
    end
end

local function resetCameraToFull(screen)
    if not screen then return end
    screen.tiylCameraActiveCombo = nil
    screen.tiylCameraSawExpanded = nil
    screen.tiylCameraOpenGrace = nil
    screen.tiylCameraDebugLastKey = nil
    setCameraFocus(screen, 'full', nil)
    applyCameraFocus(screen, true)
end

local function patchAvailableCameraCombos(screen)
    if not screen or not screen.clothingCombo then return end
    for bodyLocation, combo in pairs(screen.clothingCombo) do
        local vanillaLabel = screen.clothingComboLabel and screen.clothingComboLabel[bodyLocation]
        local displayName = cleanSlotName(bodyLocation, vanillaLabel)
        local id = tostring(bodyLocation or ""):lower():gsub("[^%w]", "")
        local name = tostring(displayName or ""):lower():gsub("[^%w]", "")
        local skip = isBox4DetailSlot(bodyLocation, displayName) or
            id == "face" or id == "facemodel" or id == "bodyhair" or
            id == "stubble" or id == "stubblebeard" or id == "beardstubble" or
            id == "stubblehead" or id == "headstubble" or
            name == "face" or name == "facemodel" or name == "bodyhair" or
            name == "stubble" or name == "stubblebeard" or name == "beardstubble" or
            name == "stubblehead" or name == "headstubble"
        if not skip then
            patchCameraFocusCombo(screen, combo, bodyLocation, displayName, nil)
        end
    end
    if screen.outfitCombo then
        patchCameraFocusCombo(screen, screen.outfitCombo, '__outfit', 'Outfit', 'full')
    end
end

local function snapshot(screen)
    local current = screen.tiylFullClothingSnapshot
    if current and current.comboTable == screen.clothingCombo then return end

    local snap = {
        comboTable = screen.clothingCombo,
        scrollHeight = screen.clothingPanel and screen.clothingPanel:getScrollHeight() or 0,
        outfitLbl = getBounds(screen.outfitLbl),
        outfitCombo = getBounds(screen.outfitCombo),
        randomizeOutfitBtn = getBounds(screen.randomizeOutfitBtn),
        customisationButton = getBounds(screen.customisationButton),
        rows = {},
    }

    if screen.clothingCombo then
        for bodyLocation, combo in pairs(screen.clothingCombo) do
            snap.rows[bodyLocation] = {
                label = getBounds(screen.clothingComboLabel and screen.clothingComboLabel[bodyLocation]),
                combo = getBounds(combo),
                color = getBounds(screen.clothingColorBtn and screen.clothingColorBtn[bodyLocation]),
                texture = getBounds(screen.clothingTextureCombo and screen.clothingTextureCombo[bodyLocation]),
                decal = getBounds(screen.clothingDecalCombo and screen.clothingDecalCombo[bodyLocation]),
            }
        end
    end

    screen.tiylFullClothingSnapshot = snap
end

local function hideVanillaClothingLabels(screen)
    if screen.clothingComboLabel then
        for _, label in pairs(screen.clothingComboLabel) do
            if label and label.setVisible then label:setVisible(false) end
        end
    end

    local panel = screen.clothingPanel
    if not panel or not panel.getChildren then return end
    local children = panel:getChildren()
    if not children then return end
    for _, child in pairs(children) do
        if child and child.Type == "ISLabel" and not child.tiylWardrobeGenerated then
            local text = ""
            pcall(function() text = tostring(child:getName() or "") end)
            if text:find("^UI_ClothingType_") or text == "Torso" or text == "Outfit" then
                child:setVisible(false)
            end
        end
    end
end

local function hideGeneratedLabels(screen)
    if screen.tiylWardrobeCategoryLabels then
        for _, label in pairs(screen.tiylWardrobeCategoryLabels) do
            label:setVisible(false)
        end
    end
    if screen.tiylWardrobeSlotLabels then
        for _, label in pairs(screen.tiylWardrobeSlotLabels) do
            label:setVisible(false)
        end
    end
    if screen.tiylWardrobeOutfitLabel then
        screen.tiylWardrobeOutfitLabel:setVisible(false)
    end
end

local restoreMovedClothingComboCallbacks

function Fix.restore(screen)
    local snap = screen and screen.tiylFullClothingSnapshot
    if not snap then
        hideGeneratedLabels(screen)
        return
    end

    hideGeneratedLabels(screen)
    if screen.tiylPinnedRandomOutfitBtn then screen.tiylPinnedRandomOutfitBtn:setVisible(false) end
    setBounds(screen.outfitLbl, snap.outfitLbl)
    setBounds(screen.outfitCombo, snap.outfitCombo)
    setBounds(screen.randomizeOutfitBtn, snap.randomizeOutfitBtn)

    local customButton = screen.customisationButton
    if customButton then
        local originalParent = screen.tiylFullClothingCustomButtonOriginalParent
        if originalParent and customButton.parent ~= originalParent then
            if customButton.parent and customButton.parent.removeChild then
                customButton.parent:removeChild(customButton)
            end
            originalParent:addChild(customButton)
        end
        setBounds(customButton, snap.customisationButton)
    end
    screen.tiylFullClothingCustomButtonOriginalParent = nil
    screen.tiylFullClothingCustomButtonMoved = nil

    if screen.tiylBox4DetailLabels then
        for _, label in pairs(screen.tiylBox4DetailLabels) do label:setVisible(false) end
    end
    if screen.tiylBox4DetailProxies then
        for _, proxy in pairs(screen.tiylBox4DetailProxies) do proxy:setVisible(false) end
    end
    if screen.clothingCombo then
        for bodyLocation, combo in pairs(screen.clothingCombo) do
            local vanillaLabel = screen.clothingComboLabel and screen.clothingComboLabel[bodyLocation]
            local displayName = cleanSlotName(bodyLocation, vanillaLabel)
            local idx = box4DetailIndex(bodyLocation, displayName)
            if idx then
                local parentKey = "tiylFullClothingBodyDetailParent" .. tostring(idx)
                local originalParent = screen[parentKey]
                if originalParent and combo.parent ~= originalParent then
                    if combo.parent and combo.parent.removeChild then combo.parent:removeChild(combo) end
                    originalParent:addChild(combo)
                end
                restoreMovedClothingComboCallbacks(combo)
                screen[parentKey] = nil
            end
        end
    end

    if screen.clothingCombo then
        for bodyLocation, combo in pairs(screen.clothingCombo) do
            local row = snap.rows[bodyLocation]
            if row then
                setBounds(screen.clothingComboLabel and screen.clothingComboLabel[bodyLocation], row.label)
                setBounds(combo, row.combo)
                setBounds(screen.clothingColorBtn and screen.clothingColorBtn[bodyLocation], row.color)
                setBounds(screen.clothingTextureCombo and screen.clothingTextureCombo[bodyLocation], row.texture)
                setBounds(screen.clothingDecalCombo and screen.clothingDecalCombo[bodyLocation], row.decal)
            end
        end
    end

    if screen.clothingPanel then
        screen.clothingPanel:setScrollHeight(snap.scrollHeight)
        screen.clothingPanel:setYScroll(0)
    end

    screen.tiylFullClothingCompactActive = false
    screen.tiylFullClothingInBox2 = false
    screen.tiylFullClothingBox2Base = nil
    screen.tiylFullClothingHeaderHeight = nil
    screen.tiylFullClothingPopulationStamp = nil
    screen.tiylFullClothingLayoutSignature = nil
    screen.tiylEnhancementStructureSignature = nil
    screen.tiylFullClothingBox1BaseScrollHeight = nil
    screen.tiylCameraFocus = nil
    screen.tiylCameraFocusBodyLocation = nil
    screen.tiylCameraAppliedKey = nil
    screen.tiylCameraDebugLastKey = nil
    screen.tiylCameraActiveCombo = nil
    screen.tiylCameraSawExpanded = nil
    screen.tiylCameraOpenGrace = nil
    screen.tiylCameraResolvedFocus = nil
    screen.tiylCameraResolvedBodyLocation = nil
    restoreLegacyWheelZoom(screen)
    if screen.tiylApprovalStampOverlay then
        screen.tiylApprovalStampOverlay:setVisible(false)
    end
    if screen.avatarPanel and screen.avatarPanel.setFacePreview then
        screen.avatarPanel:setFacePreview(false)
    end
    if screen.avatarPanel and screen.avatarPanel.avatarPanel then
        local viewer = screen.avatarPanel.avatarPanel
        if viewer.setZoom then pcall(function() viewer:setZoom(CAMERA_PRESETS.full.zoom) end) end
        if viewer.setYOffset then pcall(function() viewer:setYOffset(CAMERA_PRESETS.full.y) end) end
        if viewer.setXOffset then pcall(function() viewer:setXOffset(CAMERA_PRESETS.full.x) end) end
        if screen.tiylCameraDefaultDirection and viewer.setDirection then
            pcall(function() viewer:setDirection(screen.tiylCameraDefaultDirection) end)
        end
    end
end

local function alignScrollBar(panel)
    if not panel or not panel.vscroll then return end
    local bar = panel.vscroll
    bar:setAnchorLeft(false)
    bar:setAnchorRight(false)
    bar:setX(panel:getWidth() - bar:getWidth())
    bar:setY(SCROLLBAR_INSET)
    bar:setHeight(math.max(1, panel:getHeight() - SCROLLBAR_INSET * 2))
end

local function originalRandomTitle(screen)
    local button = screen and screen.randomizeOutfitBtn
    if button then
        local ok, title = pcall(function() return button:getTitle() end)
        if ok and title and tostring(title) ~= "" then return tostring(title) end
        if button.title and tostring(button.title) ~= "" then return tostring(button.title) end
    end
    return getText("UI_mapspawn_random")
end

local function isRandomOutfitCandidate(data)
    if data == nil then return false end
    local value = tostring(data):lower()
    if value == '' or value == 'none' then return false end
    if value:match('^naked%d*$') then return false end
    return true
end

local function outfitComboHasUsableOptions(screen)
    local combo = screen and screen.outfitCombo
    if not combo then return false end
    local count = 0
    pcall(function() count = combo:getOptionCount() or 0 end)
    if count <= 0 then count = #(combo.options or {}) end
    if count <= 0 then return false end

    if combo.tiylUsableOptionsCount == count then
        return combo.tiylUsableOptionsResult == true
    end

    local usable = false
    for i = 1, count do
        local data = nil
        pcall(function() data = combo:getOptionData(i) end)
        if isRandomOutfitCandidate(data) then
            usable = true
            break
        end
    end
    combo.tiylUsableOptionsCount = count
    combo.tiylUsableOptionsResult = usable
    return usable
end

local function randomizeOutfitSafely(screen)
    local combo = screen and screen.outfitCombo
    if not combo then return false end

    local count = 0
    pcall(function() count = combo:getOptionCount() or 0 end)
    if count <= 0 then count = #(combo.options or {}) end
    if count <= 0 then return false end

    local choices = {}
    for i = 1, count do
        local data = nil
        pcall(function() data = combo:getOptionData(i) end)
        if isRandomOutfitCandidate(data) then
            table.insert(choices, i)
        end
    end
    if #choices == 0 then return false end

    local roll = 1
    if ZombRand then
        roll = ZombRand(#choices) + 1
    else
        roll = math.random(#choices)
    end
    local selected = choices[roll]
    combo:setSelected(selected)
    if combo.popup then combo.popup.selected = selected end

    if screen.onOutfitSelected then
        screen:onOutfitSelected(combo)
        return true
    end
    return false
end

local function patchOriginalRandomButton(screen)
    local source = screen and screen.randomizeOutfitBtn
    if not source then return end
    source.tiylSafeRandomScreen = screen
    if not source.tiylSafeRandomPatched then
        source.tiylSafeRandomOriginalOnClick = source.onclick
        source.onclick = function(target, _button)
            local owner = source.tiylSafeRandomScreen or target
            randomizeOutfitSafely(owner)
        end
        source.target = screen
        source.tiylSafeRandomPatched = true
    end
end

local function copyColor(c)
    if not c then return nil end
    return { r = c.r, g = c.g, b = c.b, a = c.a }
end

local function patchFileRecordButton(screen)
    local button = screen and screen.playButton
    if not button then return end

    if not button.tiylFileRecordPatched then
        button.tiylFileRecordOriginalOnClick = button.onclick
        button.tiylFileRecordOriginalBg = button.backgroundColor
        button.tiylFileRecordOriginalBgHover = button.backgroundColorMouseOver
        button.tiylFileRecordOriginalBorder = button.borderColor
        button.onclick = function(target, ...)
            if not approvalReady(screen) then
                return
            end
            local original = button.tiylFileRecordOriginalOnClick
            if original then return original(target, ...) end
        end
        button.tiylFileRecordPatched = true
    end

    if approvalReady(screen) then
        if button.tiylFileRecordOriginalBg then
            button.backgroundColor = button.tiylFileRecordOriginalBg
        end
        if button.tiylFileRecordOriginalBgHover then
            button.backgroundColorMouseOver = button.tiylFileRecordOriginalBgHover
        end
        if button.tiylFileRecordOriginalBorder then
            button.borderColor = button.tiylFileRecordOriginalBorder
        end
    else
        local backButton = screen.backButton
        if backButton and backButton.backgroundColor then
            button.backgroundColor = copyColor(backButton.backgroundColor)
            if backButton.backgroundColorMouseOver then
                button.backgroundColorMouseOver = copyColor(backButton.backgroundColorMouseOver)
            end
            if backButton.borderColor then
                button.borderColor = copyColor(backButton.borderColor)
            end
        end
    end
end

local function invokeOriginalRandom(screen)
    return randomizeOutfitSafely(screen)
end

local function ensurePinnedRandom(screen)
    if not screen or not screen.clothingPanel or not screen.randomizeOutfitBtn then return nil end
    if not outfitComboHasUsableOptions(screen) then return nil end
    local button = screen.tiylPinnedRandomOutfitBtn
    if not button then
        local source = screen.randomizeOutfitBtn
        local h = math.max(20, source:getHeight())
        local w = math.max(72, source:getWidth())
        button = ISButton:new(0, 0, w, h, originalRandomTitle(screen), screen,
            function(target, _button) invokeOriginalRandom(target) end)
        button:initialise()
        screen:addChild(button)
        screen.tiylPinnedRandomOutfitBtn = button
    end
    button:setTitle(originalRandomTitle(screen))
    button:setVisible(true)
    return button
end

local function positionPinnedRandom(screen)
    if not screen then return end
    patchOriginalRandomButton(screen)
    local usable = outfitComboHasUsableOptions(screen)

    if not shouldCompact(screen) and not nativeWardrobeMode(screen) then
        if screen.tiylPinnedRandomOutfitBtn then
            screen.tiylPinnedRandomOutfitBtn:setVisible(false)
        end
        if screen.randomizeOutfitBtn then
            local snap = screen.tiylFullClothingSnapshot
            local wanted = usable
            if snap and snap.randomizeOutfitBtn then
                wanted = wanted and snap.randomizeOutfitBtn.visible
            end
            screen.randomizeOutfitBtn:setVisible(wanted == true)
        end
        return
    end

    local panel = screen.clothingPanel
    local source = screen.randomizeOutfitBtn
    if source and source.setVisible then source:setVisible(false) end

    if not usable then
        if screen.tiylPinnedRandomOutfitBtn then screen.tiylPinnedRandomOutfitBtn:setVisible(false) end
        return
    end

    local button = ensurePinnedRandom(screen)
    if not button then return end

    local base = screen.tiylFullClothingBox2Base or {
        x = panel:getX(), y = panel:getY(), w = panel:getWidth(), h = panel:getHeight()
    }
    local barW = panel.vscroll and panel.vscroll:getWidth() or 0
    local w = math.min(math.max(72, button:getWidth()), math.max(72, math.floor(base.w * 0.25)))
    button:setWidth(w)
    button:setX(base.x + base.w - barW - PINNED_RANDOM_RIGHT - w)
    button:setY(base.y + PINNED_RANDOM_TOP)
    button:setVisible(true)
end

local function ensureLabel(panel, tableRef, key, text, font, r, g, b)
    local label = tableRef[key]
    if not label then
        label = ISLabel:new(0, 0, 18, text, r, g, b, 1, font, false)
        label:initialise()
        panel:addChild(label)
        label.tiylWardrobeGenerated = true
        tableRef[key] = label
    else
        label.name = text
    end
    label:setVisible(true)
    return label
end

local function ensureGeneratedTables(screen)
    screen.tiylWardrobeCategoryLabels = screen.tiylWardrobeCategoryLabels or {}
    screen.tiylWardrobeSlotLabels = screen.tiylWardrobeSlotLabels or {}
end

local function getValidItemsForBodyLocation(bodyLocation)
    local ok, items = pcall(function() return getAllItemsForBodyLocation(bodyLocation) end)
    if not ok or not items then return {} end

    local result = {}
    local seenFullType = {}
    for _, fullType in ipairs(items) do
        if fullType then
            local fullTypeText = tostring(fullType)
            if not seenFullType[fullTypeText] then
                seenFullType[fullTypeText] = true
                local item = ScriptManager.instance:FindItem(fullType)
                if item then
                    local displayName = item:getDisplayName() or fullTypeText
                    local displayKey = tostring(displayName):lower()
                    local suppress = displayKey:find("^skin ") and
                        displayKey:find("zed", 1, true)
                    if not suppress then
                        table.insert(result, {
                            fullType = fullTypeText,
                            displayName = displayName,
                        })
                    end
                end
            end
        end
    end

    table.sort(result, function(a, b)
        local aa = tostring(a.displayName):lower()
        local bb = tostring(b.displayName):lower()
        if aa == bb then return tostring(a.fullType) < tostring(b.fullType) end
        return aa < bb
    end)
    return result
end

local function comboMatchesItems(combo, items)
    if not combo then return false end
    local options = combo.options or {}
    if #options ~= (#items + 1) then return false end

    local existing = {}
    for i = 1, #options do
        local data = combo:getOptionData(i)
        if data ~= nil then existing[tostring(data)] = true end
    end
    for _, entry in ipairs(items) do
        if not existing[entry.fullType] then return false end
    end
    return true
end

local function rebuildComboFromItems(combo, items)
    if not combo then return end
    local selectedData = nil
    if combo.selected and combo.selected > 0 then
        selectedData = combo:getOptionData(combo.selected)
    end

    combo.options = {}
    combo.selected = 0
    combo:addOptionWithData(getText("UI_characreation_clothing_none"), nil)
    for _, entry in ipairs(items) do
        combo:addOptionWithData(entry.displayName, entry.fullType)
    end

    if selectedData ~= nil then
        combo:selectData(selectedData)
        if combo:getOptionData(combo.selected) ~= selectedData then
            combo.selected = 1
        end
    else
        combo.selected = 1
    end
end

local function ensureFullComboPopulation(screen)
    if not screen or not screen.clothingCombo or not screen.clothingDebugCreated then return 0 end

    local desc = MainScreen.instance and MainScreen.instance.desc
    local genderKey = desc and tostring(desc:isFemale()) or "unknown"
    local stamp = tostring(screen.clothingCombo) .. "|" .. genderKey
    if screen.tiylFullClothingPopulationStamp == stamp then return 0 end

    local rebuilt = 0
    screen.tiylFullClothingValidItems = {}

    for bodyLocation, combo in pairs(screen.clothingCombo) do
        if combo then
            local items = getValidItemsForBodyLocation(bodyLocation)
            screen.tiylFullClothingValidItems[bodyLocation] = items

            if not comboMatchesItems(combo, items) then
                rebuildComboFromItems(combo, items)
                rebuilt = rebuilt + 1
            end
        end
    end

    screen.tiylFullClothingPopulationStamp = stamp
    return rebuilt
end

local isPromotedPhysiqueSlot

local function isAppearanceOnlySlot(bodyLocation, displayName)
    local id = tostring(bodyLocation or ""):lower():gsub("[^%w]", "")
    local name = tostring(displayName or ""):lower():gsub("[^%w]", "")

    local appearanceOnly = {
        face = true,
        facemodel = true,
        bodyhair = true,
        stubble = true,
        stubblebeard = true,
        beardstubble = true,
        stubblehead = true,
        headstubble = true,
    }

    return appearanceOnly[id] == true or appearanceOnly[name] == true
end

local function hideWardrobeSlot(screen, bodyLocation, combo)
    if combo and combo.setVisible then combo:setVisible(false) end
    local label = screen.clothingComboLabel and screen.clothingComboLabel[bodyLocation]
    if label and label.setVisible then label:setVisible(false) end
    local color = screen.clothingColorBtn and screen.clothingColorBtn[bodyLocation]
    if color and color.setVisible then color:setVisible(false) end
    local texture = screen.clothingTextureCombo and screen.clothingTextureCombo[bodyLocation]
    if texture and texture.setVisible then texture:setVisible(false) end
    local decal = screen.clothingDecalCombo and screen.clothingDecalCombo[bodyLocation]
    if decal and decal.setVisible then decal:setVisible(false) end
end

local function comboHasSelectableClothing(screen, bodyLocation, combo)
    local cached = screen and screen.tiylFullClothingValidItems and screen.tiylFullClothingValidItems[bodyLocation]
    if cached ~= nil then
        return #cached > 0
    end

    local items = getValidItemsForBodyLocation(bodyLocation)
    if #items > 0 then return true end

    if not combo then return false end
    local options = combo.options or {}
    for i = 1, #options do
        local data = combo:getOptionData(i)
        if data ~= nil and tostring(data) ~= "" then return true end
    end
    return false
end

local function hideRedundantAppearanceSlots(screen)
    if not screen or not screen.clothingCombo then return end
    for bodyLocation, combo in pairs(screen.clothingCombo) do
        local vanillaLabel = screen.clothingComboLabel and screen.clothingComboLabel[bodyLocation]
        local displayName = cleanSlotName(bodyLocation, vanillaLabel)
        if isPromotedPhysiqueSlot(screen, bodyLocation, displayName) then
            hideWardrobeSlot(screen, bodyLocation, combo)
        elseif isAppearanceOnlySlot(bodyLocation, displayName) then
            hideWardrobeSlot(screen, bodyLocation, combo)
        elseif isBox4DetailSlot(bodyLocation, displayName) then
            hideWardrobeSlot(screen, bodyLocation, combo)
        end
    end
end

local function comboHasLoadedClothing(combo)
    if not combo then return false end
    local options = combo.options or {}
    for i = 1, #options do
        local data = combo:getOptionData(i)
        if data ~= nil and tostring(data) ~= "" then return true end
    end
    return false
end

local function rowsByCategory(screen, loadedOnly)
    local grouped = {}
    for _, category in ipairs(CATEGORY_ORDER) do grouped[category] = {} end

    if not screen.clothingCombo then return grouped end

    for bodyLocation, combo in pairs(screen.clothingCombo) do
        local vanillaLabel = screen.clothingComboLabel and screen.clothingComboLabel[bodyLocation]
        local displayName = cleanSlotName(bodyLocation, vanillaLabel)
        if isPromotedPhysiqueSlot(screen, bodyLocation, displayName) then
            hideWardrobeSlot(screen, bodyLocation, combo)
        elseif isBox4DetailSlot(bodyLocation, displayName) then
            if vanillaLabel then vanillaLabel:setVisible(false) end
            if combo and combo.setVisible then combo:setVisible(false) end
            local color = screen.clothingColorBtn and screen.clothingColorBtn[bodyLocation]
            local texture = screen.clothingTextureCombo and screen.clothingTextureCombo[bodyLocation]
            local decal = screen.clothingDecalCombo and screen.clothingDecalCombo[bodyLocation]
            if color then color:setVisible(false) end
            if texture then texture:setVisible(false) end
            if decal then decal:setVisible(false) end
        elseif isAppearanceOnlySlot(bodyLocation, displayName) then
            hideWardrobeSlot(screen, bodyLocation, combo)
        elseif not comboHasLoadedClothing(combo) then
            hideWardrobeSlot(screen, bodyLocation, combo)
        else
            if combo and combo.setVisible then combo:setVisible(true) end
            local itemNames = loadedOnly and "" or itemNamesForSlot(screen, bodyLocation)
            local category = categoryFor(bodyLocation, displayName, itemNames)
            table.insert(grouped[category], {
                bodyLocation = bodyLocation,
                combo = combo,
                vanillaLabel = vanillaLabel,
                displayName = displayName,
            })
        end
    end

    for _, category in ipairs(CATEGORY_ORDER) do
        table.sort(grouped[category], function(a, b)
            local aa, bb = a.displayName:lower(), b.displayName:lower()
            if aa == bb then return tostring(a.bodyLocation) < tostring(b.bodyLocation) end
            return aa < bb
        end)
    end
    return grouped
end

local function layoutVariantControls(screen, bodyLocation, y, x, width)
    local color = screen.clothingColorBtn and screen.clothingColorBtn[bodyLocation]
    local texture = screen.clothingTextureCombo and screen.clothingTextureCombo[bodyLocation]
    local decal = screen.clothingDecalCombo and screen.clothingDecalCombo[bodyLocation]

    local showColor = isVisible(color)
    local showTexture = isVisible(texture)
    local showDecal = isVisible(decal)
    if not showColor and not showTexture and not showDecal then return y end

    local lineH = 0
    local cursorX = x
    local remaining = width

    if showColor then
        color:setX(cursorX)
        color:setY(y)
        lineH = math.max(lineH, color:getHeight())
        cursorX = cursorX + color:getWidth() + GAP
        remaining = math.max(0, remaining - color:getWidth() - GAP)
    end

    if showTexture then
        local textureW
        if showDecal then
            textureW = math.min(130, math.max(80, math.floor(remaining * 0.40)))
        else
            textureW = math.max(MIN_CONTROL_WIDTH, remaining)
        end
        textureW = math.min(textureW, math.max(1, remaining))
        texture:setX(cursorX)
        texture:setY(y)
        texture:setWidth(textureW)
        lineH = math.max(lineH, texture:getHeight())
        cursorX = cursorX + textureW + GAP
        remaining = math.max(0, remaining - textureW - GAP)
    end

    if showDecal then
        if remaining < MIN_DECAL_WIDTH then
            y = y + math.max(1, lineH) + LABEL_GAP
            cursorX = x
            remaining = width
            lineH = 0
        end
        decal:setX(cursorX)
        decal:setY(y)
        decal:setWidth(math.max(1, remaining))
        lineH = math.max(lineH, decal:getHeight())
    end

    return y + math.max(1, lineH)
end

local function layoutOutfit(screen, panel, contentX, contentW, y)
    if not screen.outfitCombo then return y end

    ensureGeneratedTables(screen)
    local label = screen.tiylWardrobeOutfitLabel
    if not label then
        label = ISLabel:new(0, 0, 18, "OUTFIT", 0.10, 0.20, 0.32, 1, UIFont.Medium, false)
        label:initialise()
        panel:addChild(label)
        label.tiylWardrobeGenerated = true
        screen.tiylWardrobeOutfitLabel = label
    end
    label.name = "OUTFIT"
    label:setVisible(true)
    label:setX(contentX)
    label:setY(y)
    y = y + label:getHeight() + CATEGORY_BOTTOM_GAP

    if screen.outfitLbl then screen.outfitLbl:setVisible(false) end

    if screen.randomizeOutfitBtn then screen.randomizeOutfitBtn:setVisible(false) end
    local comboW = math.max(MIN_CONTROL_WIDTH, contentW)

    screen.outfitCombo:setX(contentX)
    screen.outfitCombo:setY(y)
    screen.outfitCombo:setWidth(comboW)
    patchCameraFocusCombo(screen, screen.outfitCombo, '__outfit', 'Outfit', 'full')

    return y + screen.outfitCombo:getHeight() + CATEGORY_TOP_GAP
end

local function characterScale(screen)
    if screen and screen.characterPanel and screen.characterPanel:getWidth() > 0 then
        return screen.characterPanel:getWidth() / 496
    end
    return 1
end

local function fitBox1Controls(screen)
    local panel = screen and screen.characterPanel
    if not panel or not panel.getChildren then return end
    local scrollbar = panel.vscroll
    local scrollbarW = 0
    if scrollbar and scrollbar.getWidth then
        scrollbarW = scrollbar:getWidth()
        local sx = panel:getWidth() - scrollbarW - 1
        if scrollbar.setX then scrollbar:setX(sx) end
        if scrollbar.setHeight then scrollbar:setHeight(panel:getHeight() - 2) end
    end

    local rightLimit = panel:getWidth() - scrollbarW - 8
    local children = panel:getChildren()
    if not children then return end
    for _, child in pairs(children) do
        if child and child ~= scrollbar and child.getX and child.getWidth and child.setWidth then
            local okType, childType = pcall(function() return child.Type end)
            childType = okType and childType or nil
            if childType ~= 'ISLabel' and child:getWidth() > 48 then
                if child.tiylFullClothingBox1BaseW == nil then
                    child.tiylFullClothingBox1BaseW = child:getWidth()
                end
                local x = child:getX()
                local maxW = math.floor(rightLimit - x)
                if maxW > 40 then
                    child:setWidth(math.min(child.tiylFullClothingBox1BaseW, maxW))
                end
            end
        end
    end
end

local function normalizedLabelName(widget)
    if not widget or widget.Type ~= "ISLabel" then return "" end
    local name = ""
    pcall(function() name = tostring(widget:getName() or "") end)
    if name == "" and widget.name then name = tostring(widget.name) end
    return name:lower():gsub("[^%w]", "")
end

local function findBox1SectionLabel(panel, wanted)
    if not panel or not panel.getChildren then return nil end
    local children = panel:getChildren()
    if not children then return nil end
    for _, child in pairs(children) do
        if normalizedLabelName(child) == wanted then
            return child
        end
    end
    return nil
end

local function americanizeAppearanceLabels(screen)
    local panel = screen and screen.characterPanel
    if panel and panel.getChildren then
        local children = panel:getChildren()
        if children then
            for _, child in pairs(children) do
                if child and child.Type == "ISLabel" then
                    local key = normalizedLabelName(child)
                    if key == "forename" or key == "firstname" then
                        child.name = "First Name"
                        local w = getTextManager():MeasureStringX(child.font or UIFont.Medium, child.name)
                        child:setWidth(w)
                        screen.tiylFirstNameLabel = child
                    elseif key == "surname" or key == "lastname" then
                        child.name = "Last Name"
                        local w = getTextManager():MeasureStringX(child.font or UIFont.Medium, child.name)
                        child:setWidth(w)
                        screen.tiylLastNameLabel = child
                    end
                end
            end
        end
    end

    if screen and screen.customisationButton and screen.customisationButton.setTitle then
        screen.customisationButton:setTitle("Customize Appearance")
    end
end

local function alignNameFieldsToScrollbar(screen)
    local panel = screen and screen.characterPanel
    local firstLabel, lastLabel = screen and screen.tiylFirstNameLabel, screen and screen.tiylLastNameLabel
    if not (panel and screen.forenameEntry and screen.surnameEntry and firstLabel and lastLabel) then
        return
    end

    -- TIYL right-aligns these labels against the text entries. "First Name" /
    -- "Last Name" are wider than the strings TIYL sized the column for, so the
    -- right-aligned X lands left of the scrolling panel's clip edge and the
    -- leading glyph gets eaten. Drive the column from the left instead.
    local firstFont = firstLabel.font or UIFont.Medium
    local lastFont = lastLabel.font or UIFont.Medium
    local firstW = getTextManager():MeasureStringX(firstFont, tostring(firstLabel.name or "First Name"))
    local lastW = getTextManager():MeasureStringX(lastFont, tostring(lastLabel.name or "Last Name"))
    firstLabel:setWidth(firstW)
    lastLabel:setWidth(lastW)

    local bodyHeader = findBox1SectionLabel(panel, "body")
    local leftEdge = bodyHeader and bodyHeader:getX() or 0
    if leftEdge < 0 then leftEdge = 0 end

    local scrollbarW = panel.vscroll and panel.vscroll:getWidth() or 0
    local rightEdge = panel:getWidth() - scrollbarW - 8

    -- Keep the entries lined up with the rest of Box 1's controls when there is
    -- room, but give way to the right as soon as the labels would be clipped.
    local refControl = screen.genderCombo or screen.voiceTypeCombo or screen.hairTypeCombo
    local preferredRight = nil
    if refControl and refControl.getX then
        preferredRight = refControl:getX() - NAME_LABEL_GAP
    end

    local labelColRight = leftEdge + math.max(firstW, lastW)
    if preferredRight and preferredRight > labelColRight then
        labelColRight = preferredRight
    end

    firstLabel:setX(labelColRight - firstW)
    lastLabel:setX(labelColRight - lastW)

    local fieldX = math.min(labelColRight + NAME_LABEL_GAP, rightEdge - 90)
    fieldX = math.max(fieldX, labelColRight + 2)
    screen.forenameEntry:setX(fieldX)
    screen.surnameEntry:setX(fieldX)
    screen.forenameEntry:setWidth(math.max(90, rightEdge - fieldX))
    screen.surnameEntry:setWidth(math.max(90, rightEdge - fieldX))
end


local function activatedMod(modID)
    Fix.activatedModCache = Fix.activatedModCache or {}
    if Fix.activatedModCache[modID] ~= nil then
        return Fix.activatedModCache[modID]
    end
    local found = false
    if getActivatedMods then
        local ok, mods = pcall(getActivatedMods)
        if ok and mods then
            pcall(function() found = mods:contains(modID) end)
        end
    end
    Fix.activatedModCache[modID] = found == true
    return Fix.activatedModCache[modID]
end

local function spongieCustomisationActive(screen)
    return activatedMod("SPNCC") or activatedMod("SpnCharCustom") or
        activatedMod("SPNCCDetails") or activatedMod("SPNCCDetailsHD") or
        (screen and screen.characterCustomisationPanel ~= nil)
end

local function spnMuscleControl(screen)
    local panel = screen and screen.characterCustomisationPanel
    local button = panel and panel.muscleButton or nil
    if button and button.isSelected and button.setSelected then
        return button
    end
    return nil
end

local function spnMuscleSandboxMode()
    local options = SandboxVars and SandboxVars.SPNCharCustom
    return options and tonumber(options.MuscleVisuals) or nil
end

local function spnMuscleChoiceControl(screen)
    return spnMuscleControl(screen)
end

local function storeTiylCosmeticMuscleChoice(enabled)
    local ok, data = pcall(
        require,
        "CharacterCustomisation/CharacterCreation/StoredCharacterData"
    )

    if ok and type(data) == "table" then
        data.tiylCosmeticMuscle = enabled == true
    end
end

local currentSkinTextureIndex

local _tiylSpnFaceManager = nil
local _tiylSpnData = nil
local _tiylSpnDepsTried = false

local function spnPhysiqueDeps()
    if not _tiylSpnDepsTried then
        _tiylSpnDepsTried = true
        local okFace, face = pcall(require, "CharacterCustomisation/FaceManager_Shared")
        local okData, data = pcall(require, "CharacterCustomisation/SPNCC_Data")
        if okFace and type(face) == "table" then _tiylSpnFaceManager = face end
        if okData and type(data) == "table" then _tiylSpnData = data end
    end
    return _tiylSpnFaceManager, _tiylSpnData
end

local function isMuscleCustomisationItem(item)
    if not item or not item.getBodyLocation then return false end
    local location = nil
    pcall(function() location = item:getBodyLocation() end)
    location = tostring(location or ""):lower():gsub("[^%w]", "")
    return location == "muscle"
end

local function removeSpnDirectMusclePreview(screen)
    if not screen then return end
    local desc = MainScreen and MainScreen.instance and MainScreen.instance.desc
    local wornItems = desc and desc.getWornItems and desc:getWornItems() or nil
    local list = screen.wornCustomisationItems

    if type(list) == "table" then
        for i = #list, 1, -1 do
            local item = list[i]
            if isMuscleCustomisationItem(item) then
                if wornItems then pcall(function() wornItems:remove(item) end) end
                table.remove(list, i)
            end
        end
    end

    local item = screen.tiylPhysiqueMuscleItem
    if item and wornItems then
        pcall(function() wornItems:remove(item) end)
    end
    screen.tiylPhysiqueMuscleItem = nil
end

local function spnDirectMusclePreviewPresent(screen)
    local target = screen and screen.tiylPhysiqueMuscleItem
    local list = screen and screen.wornCustomisationItems
    if not target or type(list) ~= "table" then return false end
    for _, item in ipairs(list) do
        if item == target then return true end
    end
    return false
end

local function refreshSpnPhysiquePreview(screen)
    if not screen then return end
    if screen.spn_set_preview_bodydetails and type(screen.wornCustomisationItems) == "table" then
        pcall(function() screen:spn_set_preview_bodydetails(screen.wornCustomisationItems) end)
    end
    if screen.setAvatarFromUI then
        pcall(function() screen:setAvatarFromUI() end)
    end
    if screen.spn_store_character_data then
        pcall(function() screen:spn_store_character_data() end)
    end
end

local function applySpnDirectMusclePreview(screen, enabled)
    if not screen then return false end
    local FaceManager, SPNCC_Data = spnPhysiqueDeps()
    if not FaceManager or not SPNCC_Data or type(SPNCC_Data.Muscle) ~= "table" then
        return false
    end

    local desc = MainScreen and MainScreen.instance and MainScreen.instance.desc
    if not desc then return false end

    removeSpnDirectMusclePreview(screen)

    if enabled then
        local id = desc:isFemale() and SPNCC_Data.Muscle[2] or SPNCC_Data.Muscle[1]
        if not id or not FaceManager.CreateItem then return false end

        local texture = currentSkinTextureIndex(screen)
        local item = nil
        local ok = pcall(function()
            item = FaceManager.CreateItem(id, texture)
        end)
        if not ok or not item then return false end

        screen.wornCustomisationItems = screen.wornCustomisationItems or {}
        table.insert(screen.wornCustomisationItems, item)
        pcall(function() desc:setWornItem(item:getBodyLocation(), item) end)
        screen.tiylPhysiqueMuscleItem = item
        screen.tiylPhysiqueTextureStamp = "SPNCC|" .. tostring(id) .. "|" .. tostring(texture)
    else
        screen.tiylPhysiqueTextureStamp = nil
    end

    refreshSpnPhysiquePreview(screen)
    return true
end

-- PERF: same shape as findBodyHairReferenceCheckbox's fix - caching only on
-- success isn't enough when the search can never succeed at all (e.g. no
-- vanilla Muscle body location exists because physique is provided via SPNCC
-- instead). Without a cap, that's a full scan of every clothingCombo entry -
-- 40+ of them with Full Wardrobe on - repeated on every single call, from
-- three different places in ensurePhysiqueControls. Give up after a
-- generous number of attempts, same as the checkbox search.
local function findMuscleSlot(screen)
    if not screen or not screen.clothingCombo then return nil, nil end

    local cachedLocation = screen.tiylMuscleBodyLocation
    if cachedLocation ~= nil then
        local combo = screen.clothingCombo[cachedLocation]
        if combo then return cachedLocation, combo end
    end

    if screen.tiylMuscleSlotSearchDone then
        return nil, nil
    end

    for bodyLocation, combo in pairs(screen.clothingCombo) do
        local vanillaLabel = screen.clothingComboLabel and
            screen.clothingComboLabel[bodyLocation]
        local displayName = cleanSlotName(bodyLocation, vanillaLabel)
        local id = tostring(bodyLocation or ""):lower():gsub("[^%w]", "")
        local name = tostring(displayName or ""):lower():gsub("[^%w]", "")
        if id == "muscle" or name == "muscle" then
            screen.tiylMuscleBodyLocation = bodyLocation
            return bodyLocation, combo
        end
    end

    screen.tiylMuscleSlotSearchAttempts = (screen.tiylMuscleSlotSearchAttempts or 0) + 1
    if screen.tiylMuscleSlotSearchAttempts >= 60 then
        screen.tiylMuscleSlotSearchDone = true
    end
    return nil, nil
end

local function comboContainsData(combo, wanted)
    if not combo then return false end
    local count = 0
    pcall(function() count = combo:getOptionCount() or 0 end)
    if count <= 0 then count = #(combo.options or {}) end
    for i = 1, count do
        local data = nil
        pcall(function() data = combo:getOptionData(i) end)
        if data == wanted then return true end
    end
    return false
end

local function rawMuscleSlotAvailable(screen)
    if not screen then return false end
    local bodyLocation, combo = findMuscleSlot(screen)
    return bodyLocation ~= nil and combo ~= nil and
        (comboContainsData(combo, "Base.F_Muscle") or
         comboContainsData(combo, "Base.M_Muscle"))
end

local physiqueMuscleAvailableUncached

local function physiqueMuscleAvailable(screen)
    if not screen then return false end

    local comboKey = screen.clothingCombo
    local panelKey = screen.characterCustomisationPanel
    if screen.tiylPhysiqueAvailCacheCombo == comboKey and
            screen.tiylPhysiqueAvailCachePanel == panelKey and
            screen.tiylPhysiqueAvailCacheResult ~= nil then
        return screen.tiylPhysiqueAvailCacheResult
    end

    local result = physiqueMuscleAvailableUncached(screen)
    screen.tiylPhysiqueAvailCacheCombo = comboKey
    screen.tiylPhysiqueAvailCachePanel = panelKey
    screen.tiylPhysiqueAvailCacheResult = result
    return result
end

physiqueMuscleAvailableUncached = function(screen)
    if rawMuscleSlotAvailable(screen) then
        screen.tiylPhysiqueConfirmed = true
        screen.tiylPhysiqueProvider = "RAW"
        if screen.tiylPhysiqueProviderLogged ~= "RAW" then
            print("[TIYL Full Clothing UI Fix] Physique provider: raw Muscle BodyLocation (direct preview path).")
            screen.tiylPhysiqueProviderLogged = "RAW"
        end
        return true
    end

    local providerButton = spnMuscleChoiceControl(screen)
    if providerButton then
        screen.tiylPhysiqueConfirmed = true
        screen.tiylPhysiqueProvider = "SPNCC"
        if screen.tiylPhysiqueProviderLogged ~= "SPNCC" then
            print("[TIYL Full Clothing UI Fix] Physique provider: SPNCC direct muscle preview (sandbox mode=" .. tostring(spnMuscleSandboxMode()) .. ").")
            screen.tiylPhysiqueProviderLogged = "SPNCC"
        end
        return true
    end

    screen.tiylPhysiqueConfirmed = nil
    screen.tiylPhysiqueProvider = nil
    return false
end

isPromotedPhysiqueSlot = function(screen, bodyLocation, displayName)
    if not physiqueMuscleAvailable(screen) then return false end
    local id = tostring(bodyLocation or ""):lower():gsub("[^%w]", "")
    local name = tostring(displayName or ""):lower():gsub("[^%w]", "")
    return id == "muscle" or name == "muscle"
end

currentSkinTextureIndex = function(screen)
    local desc = MainScreen and MainScreen.instance and MainScreen.instance.desc
    local index = nil
    if desc and desc.getHumanVisual then
        pcall(function() index = desc:getHumanVisual():getSkinTextureIndex() end)
    end
    if index == nil and screen and screen.colorPickerSkin then
        index = (screen.colorPickerSkin.index or 1) - 1
    end
    index = tonumber(index) or 0
    return math.max(0, math.min(4, math.floor(index)))
end

local function muscleSelected(screen)
    if not screen then return false end
    if screen.tiylPhysiqueChoice ~= nil then
        return screen.tiylPhysiqueChoice == true
    end

    return false
end

local function syncMuscleTextureToSkin(screen, force)
    if not physiqueMuscleAvailable(screen) or not muscleSelected(screen) then return end

    if not rawMuscleSlotAvailable(screen) and spnMuscleChoiceControl(screen) then
        local skinIndex = currentSkinTextureIndex(screen)
        local wantedStamp = "SPNCC|" .. tostring(skinIndex)
        local currentStamp = tostring(screen.tiylPhysiqueTextureStamp or "")
        local staleTexture = not currentStamp:match("|" .. tostring(skinIndex) .. "$")
        if force or staleTexture or not spnDirectMusclePreviewPresent(screen) then
            applySpnDirectMusclePreview(screen, true)
        end
        return
    end

    local bodyLocation = findMuscleSlot(screen)
    local textureCombo = bodyLocation and screen.clothingTextureCombo and
        screen.clothingTextureCombo[bodyLocation] or nil
    if not textureCombo then return end

    local skinIndex = currentSkinTextureIndex(screen)
    local count = 0
    pcall(function() count = textureCombo:getOptionCount() or 0 end)
    if count <= 0 then count = #(textureCombo.options or {}) end
    if count <= 0 then return end

    local desired = math.min(skinIndex + 1, math.min(5, count))
    local selected = textureCombo.getSelected and textureCombo:getSelected() or
        textureCombo.selected
    local itemData = nil
    local _, muscleCombo = findMuscleSlot(screen)
    if muscleCombo then
        pcall(function() itemData = muscleCombo:getOptionData(muscleCombo:getSelected()) end)
    end
    local stamp = tostring(itemData) .. "|" .. tostring(skinIndex)

    if force or selected ~= desired or screen.tiylPhysiqueTextureStamp ~= stamp then
        textureCombo.selected = desired
        pcall(function() textureCombo:setSelected(desired) end)
        screen.tiylPhysiqueTextureStamp = stamp
        pcall(function()
            screen:onClothingTextureComboSelected(textureCombo, bodyLocation)
        end)
    end

    textureCombo:setVisible(false)
end

local function setMusclePhysique(screen, enabled)
    if not screen or not physiqueMuscleAvailable(screen) then return end

    screen.tiylPhysiqueChoice = enabled == true
    storeTiylCosmeticMuscleChoice(screen.tiylPhysiqueChoice)

    if rawMuscleSlotAvailable(screen) then
        local bodyLocation, combo = findMuscleSlot(screen)
        if not bodyLocation or not combo then return end

        screen.tiylPhysiqueApplying = true
        if enabled then
            local desc = MainScreen and MainScreen.instance and MainScreen.instance.desc
            local wanted = (desc and desc:isFemale()) and "Base.F_Muscle" or "Base.M_Muscle"
            if comboContainsData(combo, wanted) then
                combo:selectData(wanted)
                screen:onClothingComboSelected(combo, bodyLocation)
                syncMuscleTextureToSkin(screen, true)
            end
        else
            combo.selected = 1
            pcall(function() combo:setSelected(1) end)
            screen:onClothingComboSelected(combo, bodyLocation)
            screen.tiylPhysiqueTextureStamp = nil
        end
        screen.tiylPhysiqueApplying = false
        return
    end

    local providerButton = spnMuscleChoiceControl(screen)
    if providerButton then
        screen.tiylPhysiqueApplying = true
        local wanted = enabled == true

        if wanted then
            if not applySpnDirectMusclePreview(screen, true) then
                if screen.spn_update_character_customisation then
                    pcall(function() screen:spn_update_character_customisation() end)
                end
            end
        else
            removeSpnDirectMusclePreview(screen)

            if screen.spn_update_character_customisation then
                pcall(function() screen:spn_update_character_customisation() end)
            else
                refreshSpnPhysiquePreview(screen)
            end
        end

        screen.tiylPhysiqueApplying = false
    end
end

local function onPhysiqueMuscleSelected(screen, index, selected)
    if not screen or screen.tiylPhysiqueSyncing then return end
    if index ~= 1 then return end
    setMusclePhysique(screen, selected == true)
end

-- PERF: this used to re-scan every child in the appearance panel twice, with
-- 4 Java getter calls per child, on every single call - and it's called from
-- ensurePhysiqueControls with no gating at all, twice a frame. The reference
-- checkbox is a fixed widget for the life of the screen, so cache it once
-- found (same pattern as findMuscleSlot above) instead of re-searching.
-- NOTE: caching only on success isn't enough if the search never succeeds at
-- all (e.g. no widget matches the size heuristic below with certain body/
-- customisation mods active) - that re-runs the full expensive scan forever.
-- So also give up and cache "not found" after a generous number of attempts.
local function findBodyHairReferenceCheckbox(screen)
    if screen and screen.tiylBodyHairRefCheckboxDone then
        return screen.tiylBodyHairRefCheckbox
    end

    local panel = screen and screen.characterPanel
    if not panel or not panel.getChildren then return nil end
    local children = panel:getChildren()
    if not children then return nil end

    local bodyHairLabel = nil
    for _, child in pairs(children) do
        if normalizedLabelName(child) == "bodyhair" then
            bodyHairLabel = child
            break
        end
    end

    local best, bestScore = nil, nil
    if bodyHairLabel then
        local targetCY = bodyHairLabel:getY() + bodyHairLabel:getHeight() * 0.5

        for _, child in pairs(children) do
            if child and child ~= bodyHairLabel and child ~= panel.vscroll and
                    child.Type ~= "ISLabel" and child.getX and child.getY and
                    child.getWidth and child.getHeight then
                local w, h = child:getWidth(), child:getHeight()
                local x, y = child:getX(), child:getY()
                if w >= 12 and w <= 48 and h >= 12 and h <= 48 and
                        x > bodyHairLabel:getX() then
                    local dy = math.abs((y + h * 0.5) - targetCY)
                    local dx = math.max(0, x - bodyHairLabel:getRight())
                    local score = dy * 4 + dx
                    if dy <= 18 and (not bestScore or score < bestScore) then
                        best, bestScore = child, score
                    end
                end
            end
        end
    end

    if screen then
        if best then
            screen.tiylBodyHairRefCheckboxDone = true
            screen.tiylBodyHairRefCheckbox = best
            if not TIYL_PROBE2.loggedBodyHairFound then
                TIYL_PROBE2.loggedBodyHairFound = true
                print("[TIYL Probe2] findBodyHairReferenceCheckbox: FOUND after " ..
                    tostring(screen.tiylBodyHairRefCheckboxAttempts or 0) .. " failed attempt(s).")
            end
        else
            screen.tiylBodyHairRefCheckboxAttempts = (screen.tiylBodyHairRefCheckboxAttempts or 0) + 1
            if screen.tiylBodyHairRefCheckboxAttempts >= 60 then
                screen.tiylBodyHairRefCheckboxDone = true
                screen.tiylBodyHairRefCheckbox = nil
                if not TIYL_PROBE2.loggedBodyHairGaveUp then
                    TIYL_PROBE2.loggedBodyHairGaveUp = true
                    print("[TIYL Probe2] findBodyHairReferenceCheckbox: GAVE UP after 60 attempts, caching nil.")
                end
            end
        end
    end
    return best
end

local function ensurePhysiqueControls(screen)
    if not screen or not screen.characterPanel then return end
    local panel = screen.characterPanel
    local profile = TIYL_PROBE2 and TIYL_PROBE2.enabled == true
    local epcT0 = profile and getTimestampMs() or nil
    local available = physiqueMuscleAvailable(screen)
    if profile and epcT0 then TIYL_PROBE2.buckets["EPC:physiqueMuscleAvailable"] = (TIYL_PROBE2.buckets["EPC:physiqueMuscleAvailable"] or 0) + (getTimestampMs() - epcT0) end

    if not available then
        for _, widget in ipairs({
            screen.tiylPhysiqueHeader,
            screen.tiylPhysiqueMuscleLabel,
            screen.tiylPhysiqueMuscleTick,
        }) do
            if widget and widget.setVisible then widget:setVisible(false) end
        end
        return
    end

    if not screen.tiylPhysiqueHeader then
        local header = ISLabel:new(0, 0, 18, "Physique",
            0.12, 0.14, 0.16, 1, UIFont.Medium, true)
        header:initialise()
        panel:addChild(header)
        header.tiylPhysiqueGenerated = true
        screen.tiylPhysiqueHeader = header
    end

    if not screen.tiylPhysiqueMuscleLabel then
        local label = ISLabel:new(0, 0, 16, "Muscle",
            0.12, 0.14, 0.16, 1, UIFont.Small, false)
        label:initialise()
        panel:addChild(label)
        label.tiylPhysiqueGenerated = true
        screen.tiylPhysiqueMuscleLabel = label
    end

    if not screen.tiylPhysiqueMuscleTick then
        local tick = ISTickBox:new(0, 0, 28, 28, "", screen,
            function(target, index, selected)
                onPhysiqueMuscleSelected(target, index, selected)
            end)
        tick:initialise()
        tick.autoWidth = false
        tick:addOption("")
        tick.borderColor = { r = 0, g = 0, b = 0, a = 0.95 }
        panel:addChild(tick)
        tick.tiylPhysiqueGenerated = true
        screen.tiylPhysiqueMuscleTick = tick
    end

    if not screen.tiylPhysiqueDefaultOffApplied then
        screen.tiylPhysiqueDefaultOffApplied = true
        screen.tiylPhysiqueChoice = false
        setMusclePhysique(screen, false)
    end

    -- PERF: same reasoning as findBodyHairReferenceCheckbox above - these are
    -- fixed section labels that don't move once the panel exists, but were
    -- being re-found via a full panel scan on every call. Only touching this
    -- call site, not findBox1SectionLabel itself, since its other callers
    -- weren't showing up as expensive in the profiling data.
    local epcT1 = profile and getTimestampMs() or nil
    local bodyHeader = screen.tiylBox1BodyHeaderCache or findBox1SectionLabel(panel, "body")
    local skinLabel = screen.tiylBox1SkinLabelCache or findBox1SectionLabel(panel, "skincolor") or screen.skinColorLbl
    if not bodyHeader or not skinLabel then return end
    screen.tiylBox1BodyHeaderCache = bodyHeader
    screen.tiylBox1SkinLabelCache = skinLabel
    if profile and epcT1 then TIYL_PROBE2.buckets["EPC:findBox1SectionLabel_x2"] = (TIYL_PROBE2.buckets["EPC:findBox1SectionLabel_x2"] or 0) + (getTimestampMs() - epcT1) end

    local scrollbarW = panel.vscroll and panel.vscroll:getWidth() or 0
    local rightEdge = panel:getWidth() - scrollbarW - 10
    local physiqueX = math.floor(panel:getWidth() * 0.62)

    local header = screen.tiylPhysiqueHeader
    local label = screen.tiylPhysiqueMuscleLabel
    local tick = screen.tiylPhysiqueMuscleTick

    local epcT2 = profile and getTimestampMs() or nil
    local refTick = findBodyHairReferenceCheckbox(screen)
    if profile and epcT2 then TIYL_PROBE2.buckets["EPC:findBodyHairReferenceCheckbox"] = (TIYL_PROBE2.buckets["EPC:findBodyHairReferenceCheckbox"] or 0) + (getTimestampMs() - epcT2) end
    local TICK_SCALE = 0.72
    local refW = refTick and refTick:getWidth() or 28
    local refH = refTick and refTick:getHeight() or 28
    refW = math.max(20, math.floor(refW * TICK_SCALE))
    refH = math.max(20, math.floor(refH * TICK_SCALE))

    header:setX(physiqueX)
    header:setY(bodyHeader:getY() + math.max(0,
        math.floor((bodyHeader:getHeight() - header:getHeight()) / 2)))
    label:setX(physiqueX)
    label:setY(skinLabel:getY() + math.max(0,
        math.floor((skinLabel:getHeight() - label:getHeight()) / 2)))

    tick:setWidth(refW)
    tick:setHeight(refH)
    if refTick and refTick.boxSize ~= nil then
        tick.boxSize = refTick.boxSize
    end
    tick:setX(math.min(rightEdge - refW,
        label:getRight() + math.max(10, math.floor(12 * characterScale(screen)))))
    tick:setY(skinLabel:getY() + math.max(0,
        math.floor((skinLabel:getHeight() - refH) / 2)))

    header:setVisible(true)
    label:setVisible(true)
    tick:setVisible(true)

    screen.tiylPhysiqueSyncing = true
    tick:setSelected(1, muscleSelected(screen))
    screen.tiylPhysiqueSyncing = false

    local epcT3 = profile and getTimestampMs() or nil
    syncMuscleTextureToSkin(screen, false)
    if profile and epcT3 then TIYL_PROBE2.buckets["EPC:syncMuscleTextureToSkin"] = (TIYL_PROBE2.buckets["EPC:syncMuscleTextureToSkin"] or 0) + (getTimestampMs() - epcT3) end

    local epcT4 = profile and getTimestampMs() or nil
    local bodyLocation, combo = findMuscleSlot(screen)
    if bodyLocation and combo then
        combo:setVisible(false)
        local vanillaLabel = screen.clothingComboLabel and
            screen.clothingComboLabel[bodyLocation]
        if vanillaLabel then vanillaLabel:setVisible(false) end
        local texture = screen.clothingTextureCombo and
            screen.clothingTextureCombo[bodyLocation]
        if texture then texture:setVisible(false) end
        local color = screen.clothingColorBtn and
            screen.clothingColorBtn[bodyLocation]
        if color then color:setVisible(false) end
        local decal = screen.clothingDecalCombo and
            screen.clothingDecalCombo[bodyLocation]
        if decal then decal:setVisible(false) end
    end
    if profile and epcT4 then TIYL_PROBE2.buckets["EPC:findMuscleSlot+hide"] = (TIYL_PROBE2.buckets["EPC:findMuscleSlot+hide"] or 0) + (getTimestampMs() - epcT4) end
end

local function styleBox1CheckboxOutlines(screen)
    local panel = screen and screen.characterPanel
    if not panel or not panel.getChildren then return end
    local children = panel:getChildren()
    if not children then return end

    for _, label in pairs(children) do
        local labelName = normalizedLabelName(label)
        if labelName == "bodyhair" or labelName == "stubble" then
            local labelCX = label:getX() + label:getWidth() * 0.5
            local labelCY = label:getY() + label:getHeight() * 0.5
            local best, bestScore = nil, nil

            for _, child in pairs(children) do
                if child and child ~= label and child ~= panel.vscroll and
                        child.Type ~= "ISLabel" and child.getX and child.getY and
                        child.getWidth and child.getHeight then
                    local w, h = child:getWidth(), child:getHeight()
                    local x, y = child:getX(), child:getY()
                    if w >= 12 and w <= 44 and h >= 12 and h <= 44 and x > labelCX then
                        local cy = y + h * 0.5
                        local dy = math.abs(cy - labelCY)
                        local dx = math.max(0, x - label:getRight())
                        local score = dy * 4 + dx
                        if dy <= 18 and (not bestScore or score < bestScore) then
                            best, bestScore = child, score
                        end
                    end
                end
            end

            if best then
                best.borderColor = { r = 0, g = 0, b = 0, a = 0.95 }
            end
        end
    end
end

local function box1Signature(screen)
    local panel = screen and screen.characterPanel
    if not panel then return "missing" end
    local desc = MainScreen.instance and MainScreen.instance.desc
    local genderKey = desc and tostring(desc:isFemale()) or "unknown"
    local children = panel.getChildren and panel:getChildren()
    local childCount = children and #children or 0
    local scrollbarW = panel.vscroll and math.floor(panel.vscroll:getWidth() or 0) or -1
    return table.concat({
        tostring(math.floor(panel:getWidth() or 0)),
        tostring(math.floor(panel:getHeight() or 0)),
        genderKey,
        tostring(childCount),
        tostring(physiqueMuscleAvailable(screen)),
        tostring(scrollbarW),
    }, "|")
end

local function enforceVoiceBelowBodyHair(screen)
    local panel = screen and screen.characterPanel
    if not panel or not panel.getChildren then return end
    local children = panel:getChildren()
    if not children then return end

    local bodyHairLabel = findBox1SectionLabel(panel, "bodyhair")
    local voiceHeader = findBox1SectionLabel(panel, "voice")
    if not bodyHairLabel or not voiceHeader then return end

    local visible = true
    if bodyHairLabel.isVisible then visible = bodyHairLabel:isVisible() end
    if not visible then return end

    local voiceBaseY = voiceHeader.tiylFullClothingBox1BaseY
    if voiceBaseY == nil then return end

    local scale = characterScale(screen)
    local sectionGap = math.max(8, math.floor(11 * scale))
    local desiredVoiceY = bodyHairLabel:getY() + bodyHairLabel:getHeight() + sectionGap
    local voiceY = voiceHeader:getY()
    if voiceY >= desiredVoiceY then return end

    local delta = desiredVoiceY - voiceY
    for _, child in pairs(children) do
        if child and child ~= panel.vscroll and child ~= screen.customisationButton and
                not child.tiylPhysiqueGenerated and child.getY and child.setY and
                child.tiylFullClothingBox1BaseY and
                child.tiylFullClothingBox1BaseY >= voiceBaseY then
            child:setY(child:getY() + delta)
        end
    end
end

local function shiftBox1Content(screen)
    local panel = screen and screen.characterPanel
    if not panel or not panel.getChildren then return end

    local signature = box1Signature(screen)
    if screen.tiylBox1LayoutApplied and screen.tiylBox1LayoutSignature == signature then
        return
    end

    local scale = characterScale(screen)
    local shift = math.max(8, math.floor(18 * scale))
    local children = panel:getChildren()
    if not children then return end

    for _, child in pairs(children) do
        if child and child ~= panel.vscroll and child ~= screen.customisationButton and
                not child.tiylPhysiqueGenerated and
                child.getY and child.setY then
            if child.tiylFullClothingBox1BaseY == nil then
                child.tiylFullClothingBox1BaseY = child:getY()
            end
        end
    end

    local bodyHeader = findBox1SectionLabel(panel, "body")
    local voiceHeader = findBox1SectionLabel(panel, "voice")
    local hairHeader = findBox1SectionLabel(panel, "hair")
    local beardHeader = findBox1SectionLabel(panel, "beard")
    local bodyBaseY = bodyHeader and bodyHeader.tiylFullClothingBox1BaseY or nil
    local voiceBaseY = voiceHeader and voiceHeader.tiylFullClothingBox1BaseY or nil
    local hairBaseY = hairHeader and hairHeader.tiylFullClothingBox1BaseY or nil
    local beardBaseY = beardHeader and beardHeader.tiylFullClothingBox1BaseY or nil

    local bodyBottom = nil
    if bodyBaseY and voiceBaseY then
        for _, child in pairs(children) do
            if child and child ~= panel.vscroll and child ~= screen.customisationButton and
                not child.tiylPhysiqueGenerated and
                    child.getHeight and child.tiylFullClothingBox1BaseY then
                local baseY = child.tiylFullClothingBox1BaseY
                local visible = true
                if child.isVisible then visible = child:isVisible() end
                if visible and baseY > bodyBaseY and baseY < voiceBaseY then
                    local bottom = baseY + shift + child:getHeight()
                    if not bodyBottom or bottom > bodyBottom then bodyBottom = bottom end
                end
            end
        end
    end

    local postBodyDelta = 0
    if bodyBottom and voiceBaseY then
        local sectionGap = math.max(8, math.floor(11 * scale))
        local desiredVoiceY = bodyBottom + sectionGap
        postBodyDelta = desiredVoiceY - (voiceBaseY + shift)
    end

    for _, child in pairs(children) do
        if child and child ~= panel.vscroll and child ~= screen.customisationButton and
                not child.tiylPhysiqueGenerated and
                child.getY and child.setY and child.tiylFullClothingBox1BaseY then
            local baseY = child.tiylFullClothingBox1BaseY
            local targetY = baseY + shift
            if voiceBaseY and baseY >= voiceBaseY then
                targetY = targetY + postBodyDelta
            end

            local interSectionTighten = math.max(7, math.floor(10 * scale))
            if hairBaseY and baseY >= hairBaseY then
                targetY = targetY - interSectionTighten
            end
            if beardBaseY and baseY >= beardBaseY then
                targetY = targetY - interSectionTighten
            end

            child:setY(targetY)
        end
    end

    if screen.tiylGenderLabel and screen.genderCombo then
        screen.tiylGenderLabel:setY(screen.genderCombo:getY())
    end

    if screen.tiylFullClothingBox1BaseScrollHeight == nil then
        screen.tiylFullClothingBox1BaseScrollHeight =
            panel:getScrollHeight() or panel:getHeight()
    end

    local contentBottom = 0
    for _, child in pairs(children) do
        if child and child ~= panel.vscroll and child ~= screen.customisationButton and
                not child.tiylPhysiqueGenerated and
                child.getY and child.getHeight then
            local visible = true
            if child.isVisible then visible = child:isVisible() end
            if visible then
                local bottom = child:getY() + child:getHeight()
                if bottom > contentBottom then contentBottom = bottom end
            end
        end
    end
    local bottomPad = math.max(16, math.floor(24 * scale))
    panel:setScrollHeight(math.max(panel:getHeight(), contentBottom + bottomPad))

    if panel.positionRelativeToScrollBar then panel:positionRelativeToScrollBar() end
    alignScrollBar(panel)
    fitBox1Controls(screen)
    styleBox1CheckboxOutlines(screen)
    americanizeAppearanceLabels(screen)
    ensurePhysiqueControls(screen)

    screen.tiylBox1LayoutApplied = true
    screen.tiylBox1LayoutSignature = box1Signature(screen)
end

local function ensureBox4DetailLabel(screen, index, text)
    screen.tiylBox4DetailLabels = screen.tiylBox4DetailLabels or {}
    local label = screen.tiylBox4DetailLabels[index]
    if not label then
        label = ISLabel:new(0, 0, 16, text, 0.12, 0.14, 0.16, 1, UIFont.Small, false)
        label:initialise()
        screen:addChild(label)
        label.tiylWardrobeGenerated = true
        screen.tiylBox4DetailLabels[index] = label
    end
    label.name = text
    label:setVisible(true)
    return label
end

local function reparentToScreen(screen, widget, parentKey)
    if not widget then return end
    if not screen[parentKey] then screen[parentKey] = widget.parent end
    if widget.parent ~= screen then
        if widget.parent and widget.parent.removeChild then widget.parent:removeChild(widget) end
        screen:addChild(widget)
    end
end

local function reconcileMovedClothingCombo(screen, combo, bodyLocation)
    local main = MainScreen and MainScreen.instance
    local desc = main and main.desc
    if not desc or not combo then return end
    local location = ItemBodyLocation.get(ResourceLocation.of(bodyLocation))
    local itemType = combo:getOptionData(combo:getSelected())
    local item = nil
    if itemType then item = instanceItem(itemType) end
    if screen.updateSelectedClothingCombo then
        screen:updateSelectedClothingCombo()
    end
    desc:setWornItem(location, item)
    if screen.avatarPanel and screen.avatarPanel.setSurvivorDesc then
        screen.avatarPanel:setSurvivorDesc(desc)
    end
end

local function patchMovedClothingComboCallbacks(screen, combo, bodyLocation)
    if not screen or not combo or combo.tiylFullClothingSafeHoverPatched then return end

    combo.tiylFullClothingOriginalPointOnItem = combo.pointOnItem
    combo.tiylFullClothingOriginalOnMouseMoveOutside = combo.onMouseMoveOutside
    combo.tiylFullClothingOriginalOnChange = combo.onChange

    combo.pointOnItem = function(_self, _index)
        if _self.lastIndex == nil then _self.lastIndex = _index end
        if _self.lastIndex == _index then return end
        local main = MainScreen and MainScreen.instance
        local desc = main and main.desc
        if not desc then
            _self.lastIndex = _index
            return
        end
        local location = ItemBodyLocation.get(ResourceLocation.of(bodyLocation))
        desc:setWornItem(location, nil)
        local itemType = _self:getOptionData(_index)
        if itemType then
            local item = instanceItem(itemType)
            if item then desc:setWornItem(location, item) end
        end
        if screen.updateSelectedClothingCombo then screen:updateSelectedClothingCombo() end
        if screen.avatarPanel and screen.avatarPanel.setSurvivorDesc then
            screen.avatarPanel:setSurvivorDesc(desc)
        end
        _self.lastIndex = _index
    end

    combo.onMouseMoveOutside = function(_self, _x, _y)
        reconcileMovedClothingCombo(screen, _self, bodyLocation)
    end

    combo.onChange = function(target, changedCombo, arg1, arg2)
        local original = changedCombo.tiylFullClothingOriginalOnChange
        if original then original(target, changedCombo, arg1, arg2) end
        reconcileMovedClothingCombo(screen, changedCombo, bodyLocation)
    end

    combo.tiylFullClothingSafeHoverPatched = true
end

restoreMovedClothingComboCallbacks = function(combo)
    if not combo then return end
    if combo.tiylFullClothingSafeHoverPatched then
        combo.pointOnItem = combo.tiylFullClothingOriginalPointOnItem
        combo.onMouseMoveOutside = combo.tiylFullClothingOriginalOnMouseMoveOutside
        combo.onChange = combo.tiylFullClothingOriginalOnChange
        combo.tiylFullClothingOriginalPointOnItem = nil
        combo.tiylFullClothingOriginalOnMouseMoveOutside = nil
        combo.tiylFullClothingOriginalOnChange = nil
        combo.tiylFullClothingSafeHoverPatched = nil
    end
    if combo.tiylFullClothingOriginalBaseHeight ~= nil then
        combo.baseHeight = combo.tiylFullClothingOriginalBaseHeight
        combo.tiylFullClothingOriginalBaseHeight = nil
    end
end

local function getSPNCCBodyDetailMenu(screen)
    local panel = screen and screen.characterCustomisationPanel
    local menu = panel and panel.bodyDetailMenu
    if not menu then return panel, nil end
    local count = 0
    local ok = pcall(function() count = menu:getOptionCount() or 0 end)
    if not ok then count = menu.optionCount or 0 end
    if count <= 0 and menu.options then
        for _ in pairs(menu.options) do count = count + 1 end
    end
    if count <= 0 then return panel, nil end
    return panel, menu
end

local function detailOptionNames(menu)
    if not menu then return {} end
    local names = nil
    if menu.getOptionListAlphabetical then
        local ok, result = pcall(function() return menu:getOptionListAlphabetical() end)
        if ok and type(result) == 'table' then names = result end
    end
    if not names and menu.getOptionList then
        local ok, result = pcall(function() return menu:getOptionList() end)
        if ok and type(result) == 'table' then names = result end
    end
    if not names then
        names = {}
        for name in pairs(menu.options or {}) do table.insert(names, name) end
        table.sort(names)
    end
    return names
end

local function selectedDetailNames(menu)
    if not menu or not menu.getSelectedOptionList then return {} end
    local ok, result = pcall(function() return menu:getSelectedOptionList() end)
    if not ok or type(result) ~= 'table' then return {} end
    local names = {}
    for _, name in pairs(result) do
        if name ~= nil then table.insert(names, tostring(name)) end
    end
    table.sort(names)
    return names
end

local function detailDisplayName(menu, name)
    if not name then return 'None' end
    local item = menu and menu.options and menu.options[name]
    local candidate = item and (item.displayName or item.label or item.name) or name
    candidate = tostring(candidate or name)
    candidate = candidate:gsub('^Base%.', '')
    return candidate
end

local function comboIndexForData(combo, wanted)
    if not combo then return 1 end
    local count = 0
    pcall(function() count = combo:getOptionCount() or 0 end)
    if count <= 0 then count = #(combo.options or {}) end
    for i = 1, count do
        local data = nil
        pcall(function() data = combo:getOptionData(i) end)
        if data == wanted then return i end
    end
    return 1
end

-- PERF: detailOptionNames(menu) walks every SPNCC-compatible body-detail
-- option across all active customisation mods, and building the signature
-- from it means concatenating all of those names into one string. This mod's
-- own proxy-level check below only tells us "does this ONE proxy match",
-- so without this, the expensive part (the fetch + concat) ran again for
-- every proxy, every call - up to 4x a single rendered frame. The menu
-- object is stable for the screen's life, so cache by its identity instead.
local function getCachedDetailOptionsSignature(screen, menu)
    if screen.tiylDetailOptionsMenu == menu and screen.tiylDetailOptionsNames and screen.tiylDetailOptionsSignature then
        return screen.tiylDetailOptionsNames, screen.tiylDetailOptionsSignature
    end

    local names = detailOptionNames(menu)
    local signature = table.concat(names, '\31')
    screen.tiylDetailOptionsMenu = menu
    screen.tiylDetailOptionsNames = names
    screen.tiylDetailOptionsSignature = signature
    return names, signature
end

local function rebuildDetailProxyOptions(screen, proxy, menu)
    if not proxy or not menu then return end
    local names, signature = getCachedDetailOptionsSignature(screen, menu)
    if proxy.tiylDetailMenu == menu and proxy.tiylDetailSignature == signature then return end

    proxy.tiylDetailSyncing = true
    proxy:clear()
    proxy:addOptionWithData('None', nil)
    for _, name in ipairs(names) do
        proxy:addOptionWithData(detailDisplayName(menu, name), name)
    end
    proxy:setSelected(1)
    proxy.tiylDetailMenu = menu
    proxy.tiylDetailSignature = signature
    proxy.tiylDetailSyncing = false
end

local function syncDetailProxies(screen)
    local panel, menu = getSPNCCBodyDetailMenu(screen)
    if not menu then return false end

    screen.tiylDetailSlotNames = screen.tiylDetailSlotNames or {}
    local selected = selectedDetailNames(menu)
    local selectedSet = {}
    for _, name in ipairs(selected) do selectedSet[name] = true end

    for idx = 1, 2 do
        local name = screen.tiylDetailSlotNames[idx]
        if name and not selectedSet[name] then screen.tiylDetailSlotNames[idx] = nil end
    end
    local used = {}
    for idx = 1, 2 do
        local name = screen.tiylDetailSlotNames[idx]
        if name then used[name] = true end
    end
    for _, name in ipairs(selected) do
        if not used[name] then
            for idx = 1, 2 do
                if screen.tiylDetailSlotNames[idx] == nil then
                    screen.tiylDetailSlotNames[idx] = name
                    used[name] = true
                    break
                end
            end
        end
    end

    for idx = 1, 2 do
        local proxy = screen.tiylBox4DetailProxies and screen.tiylBox4DetailProxies[idx]
        if proxy then
            rebuildDetailProxyOptions(screen, proxy, menu)
            local wanted = screen.tiylDetailSlotNames[idx]
            proxy.tiylDetailSyncing = true
            proxy:setSelected(comboIndexForData(proxy, wanted))
            proxy.tiylDetailSelectedName = wanted
            proxy.tiylDetailSyncing = false
        end
    end
    return true
end

local function onDetailProxyChange(screen, proxy)
    if not screen or not proxy or proxy.tiylDetailSyncing then return end
    local panel, menu = getSPNCCBodyDetailMenu(screen)
    if not menu then return end

    local idx = proxy.tiylDetailProxyIndex
    screen.tiylDetailSlotNames = screen.tiylDetailSlotNames or {}
    local oldName = screen.tiylDetailSlotNames[idx]
    local newName = nil
    pcall(function() newName = proxy:getOptionData(proxy:getSelected()) end)

    local nextNames = {}
    for _, name in ipairs(selectedDetailNames(menu)) do
        if name ~= oldName and name ~= newName then
            table.insert(nextNames, name)
        end
    end
    if newName ~= nil then table.insert(nextNames, newName) end

    menu:setSelectedOptions(nextNames)
    screen.tiylDetailSlotNames[idx] = newName

    if panel and panel.BodyDetailSelected then
        panel:BodyDetailSelected()
    elseif screen.spn_update_character_customisation then
        screen:spn_update_character_customisation()
    end

    syncDetailProxies(screen)
    resetCameraToFull(screen)
end

local function ensureDetailProxy(screen, index, menu)
    screen.tiylBox4DetailProxies = screen.tiylBox4DetailProxies or {}
    local proxy = screen.tiylBox4DetailProxies[index]
    if not proxy then
        proxy = ISComboBox:new(0, 0, 132, 22, screen,
            function(target, combo) onDetailProxyChange(target, combo) end)
        proxy:initialise()
        screen:addChild(proxy)
        proxy.tiylWardrobeGenerated = true
        proxy.tiylDetailProxyIndex = index
        screen.tiylBox4DetailProxies[index] = proxy
    end
    proxy.tiylCameraScreen = screen
    rebuildDetailProxyOptions(screen, proxy, menu)
    patchCameraFocusCombo(screen, proxy, '__spncc_body_detail_' .. tostring(index),
        'Body Detail ' .. tostring(index), 'face')
    proxy:setVisible(true)
    return proxy
end

local function hideBox4DetailClothingSlots(screen)
    if not screen or not screen.clothingCombo then return end
    local count = clothingComboCount(screen)

    if screen.tiylBox4DetailSlotsCount ~= count then
        local found = {}
        for bodyLocation, combo in pairs(screen.clothingCombo) do
            local vanillaLabel = screen.clothingComboLabel and
                screen.clothingComboLabel[bodyLocation]
            local displayName = cleanSlotName(bodyLocation, vanillaLabel)
            if box4DetailIndex(bodyLocation, displayName) then
                found[#found + 1] = bodyLocation
            end
        end
        screen.tiylBox4DetailSlots = found
        screen.tiylBox4DetailSlotsCount = count
    end

    for _, bodyLocation in ipairs(screen.tiylBox4DetailSlots or {}) do
        local combo = screen.clothingCombo[bodyLocation]
        if combo then
            restoreMovedClothingComboCallbacks(combo)
            combo:setVisible(false)
            local vanillaLabel = screen.clothingComboLabel and
                screen.clothingComboLabel[bodyLocation]
            if vanillaLabel then vanillaLabel:setVisible(false) end
        end
    end
end

local function placeBox4AppearanceControls(screen)
    if not screen or not screen.backButton or not screen.playButton then return end

    local box4X = screen.playButton:getX()
    local box4W = screen.playButton:getWidth()
    local workflowY = screen.backButton:getY()
    local scale = box4W > 0 and (box4W / BOX4_ART_W) or 1
    local gap = math.max(3, math.floor(5 * scale))
    local detailH = math.max(20, math.min(24, math.floor(screen.backButton:getHeight() * 0.86)))
    local buttonH = math.max(detailH + 2, math.min(27, math.floor(screen.backButton:getHeight() * 0.94)))

    -- The stack is built upwards from the workflow row, so at 1080p the button
    -- pokes out over the top border of the Box 4 card. Work out how much room
    -- the card actually has and shrink the rows to fit rather than spill.
    local bottomPad = math.max(1, math.floor(2 * scale))
    local box4Top = workflowY - math.floor(BOX4_ART_HEADER_H * scale)
    local stackTop = box4Top + math.max(3, math.floor(5 * scale))
    local capacity = workflowY - stackTop
    if capacity >= 50 and (buttonH + detailH * 2 + gap * 3 + bottomPad) > capacity then
        gap = math.max(2, gap - 1)
        local rows = capacity - gap * 3 - bottomPad
        detailH = math.max(16, math.min(detailH, math.floor((rows - 2) / 3)))
        buttonH = math.max(detailH + 2, math.min(buttonH, rows - detailH * 2))
    end

    local rightX = box4X + math.floor(box4W * 0.48)
    local rightW = math.max(150, box4X + box4W - rightX - math.floor(6 * scale))

    local buttonW = math.max(120, math.floor(rightW * 0.74))
    local buttonX = rightX + math.max(0, math.floor((rightW - buttonW) * 0.62))
    local detailRow2Y = workflowY - detailH - gap - math.max(1, math.floor(2 * scale))
    local detailRow1Y = detailRow2Y - detailH - gap
    local customY = detailRow1Y - buttonH - gap

    local spnActive = spongieCustomisationActive(screen)
    local button = screen.customisationButton
    if button then
        reparentToScreen(screen, button, "tiylFullClothingCustomButtonOriginalParent")
        button:setVisible(spnActive)
        if spnActive then
            button:setTitle("Customize Appearance")
            button:setX(buttonX)
            button:setY(customY)
            button:setWidth(buttonW)
            button:setHeight(buttonH)
            pcall(function()
                if TIYL.TextLayout then TIYL.TextLayout.fitWidgetFont(button, 14) end
            end)
        end
    end

    hideBox4DetailClothingSlots(screen)

    local spnPanel, detailMenu = getSPNCCBodyDetailMenu(screen)
    local allowDetails = spnActive and detailMenu ~= nil
    local rows = {
        [1] = { y = detailRow1Y, labelText = "Body Detail 1" },
        [2] = { y = detailRow2Y, labelText = "Body Detail 2" },
    }
    local labelColW = math.max(72, math.floor(rightW * 0.36))
    local comboX = rightX + labelColW + math.max(gap, math.floor(12 * scale))
    local comboW = math.max(132, math.floor(rightW * 0.52))
    local maxComboRight = box4X + box4W - math.floor(8 * scale)
    comboW = math.min(comboW, math.max(132, maxComboRight - comboX))

    for idx = 1, 2 do
        local row = rows[idx]
        if allowDetails then
            local proxy = ensureDetailProxy(screen, idx, detailMenu)
            local label = ensureBox4DetailLabel(screen, idx, row.labelText)
            label:setX(rightX)
            label:setY(row.y + math.max(0, math.floor((detailH - label:getHeight()) / 2)))
            proxy:setX(comboX)
            proxy:setY(row.y)
            proxy:setWidth(comboW)
            proxy:setHeight(detailH)
            proxy.baseHeight = detailH
        else
            if screen.tiylBox4DetailLabels and screen.tiylBox4DetailLabels[idx] then
                screen.tiylBox4DetailLabels[idx]:setVisible(false)
            end
            if screen.tiylBox4DetailProxies and screen.tiylBox4DetailProxies[idx] then
                screen.tiylBox4DetailProxies[idx]:setVisible(false)
            end
            if screen.tiylDetailSlotNames then screen.tiylDetailSlotNames[idx] = nil end
        end
    end
    if allowDetails then syncDetailProxies(screen) end
end

local function enhancementStructureSignature(screen)
    if not screen then return "missing" end
    return table.concat({
        tostring(screen.clothingCombo),
        tostring(clothingComboCount(screen)),
        tostring(spongieCustomisationActive(screen)),
        tostring(physiqueMuscleAvailable(screen)),
    }, "|")
end

local function refreshEnhancementHooks(screen, force)
    if not shouldEnhance(screen) then return end
    local signature = enhancementStructureSignature(screen)
    if not force and screen.tiylEnhancementStructureSignature == signature then return end

    hideRedundantAppearanceSlots(screen)
    patchAvailableCameraCombos(screen)
    screen.tiylEnhancementStructureSignature = signature
end

local function wardrobeLayoutSignature(screen)
    if not screen or not screen.clothingPanel then return "missing" end
    local desc = MainScreen.instance and MainScreen.instance.desc
    local genderKey = desc and tostring(desc:isFemale()) or "unknown"

    local base = screen.tiylFullClothingBox2Base
    local baseW = base and math.floor(base.w or 0) or 0
    local baseH = base and math.floor(base.h or 0) or 0

    return table.concat({
        tostring(screen.clothingCombo),
        tostring(clothingComboCount(screen)),
        tostring(baseW),
        tostring(baseH),
        genderKey,
    }, "|")
end

local function applyWardrobeLayout(screen, force, fullMode)
    if fullMode then
        if not shouldCompact(screen) then return end
    elseif not shouldEnhance(screen) or shouldCompact(screen) then
        return
    end
    if screen.tiylFullClothingApplying then return end

    local layoutSignature = wardrobeLayoutSignature(screen)
    local activeKey = fullMode and "tiylFullClothingCompactActive" or "tiylNativeWardrobeStyled"
    local signatureKey = fullMode and "tiylFullClothingLayoutSignature" or "tiylNativeWardrobeLayoutSignature"
    if not force and screen[activeKey] and screen[signatureKey] == layoutSignature then
        return
    end

    screen.tiylFullClothingApplying = true

    local ok, err = pcall(function()
        snapshot(screen)
        shiftBox1Content(screen)
        hideRedundantAppearanceSlots(screen)
        applyViewportBounds(screen)
        if fullMode then ensureFullComboPopulation(screen) end
        ensureGeneratedTables(screen)
        hideVanillaClothingLabels(screen)

        local panel = screen.clothingPanel
        panel:setScrollChildren(true)
        hideGeneratedLabels(screen)

        local scrollW = 0
        if panel.vscroll then scrollW = panel.vscroll:getWidth() + GAP end
        local contentX = MARGIN
        local contentW = math.max(MIN_CONTROL_WIDTH,
            panel:getWidth() - MARGIN - MARGIN - scrollW)
        local y = wardrobeTopInset(panel)

        if fullMode or isVisible(screen.outfitCombo) then
            y = layoutOutfit(screen, panel, contentX, contentW, y)
        end

        local grouped = rowsByCategory(screen, not fullMode)

        for _, category in ipairs(CATEGORY_ORDER) do
            local rows = grouped[category]
            if rows and #rows > 0 then
                local heading = ensureLabel(panel, screen.tiylWardrobeCategoryLabels,
                    category, category, UIFont.Medium, 0.10, 0.20, 0.32)
                heading:setX(contentX)
                heading:setY(y)
                y = y + heading:getHeight() + CATEGORY_BOTTOM_GAP

                for _, row in ipairs(rows) do
                    local bodyLocation = row.bodyLocation
                    local combo = row.combo

                    if row.vanillaLabel then row.vanillaLabel:setVisible(false) end

                    local slotLabel = ensureLabel(panel, screen.tiylWardrobeSlotLabels,
                        tostring(bodyLocation), row.displayName,
                        UIFont.Small, 0.12, 0.14, 0.16)
                    slotLabel:setX(contentX)
                    slotLabel:setY(y)
                    y = y + slotLabel:getHeight() + LABEL_GAP

                    combo:setX(contentX)
                    combo:setY(y)
                    combo:setWidth(contentW)
                    patchCameraFocusCombo(screen, combo, bodyLocation, row.displayName, nil)
                    y = y + combo:getHeight()

                    local variantBottom = layoutVariantControls(screen, bodyLocation,
                        y + LABEL_GAP, contentX, contentW)
                    if variantBottom > y + LABEL_GAP then y = variantBottom end
                    y = y + ROW_GAP
                end

                y = y + CATEGORY_TOP_GAP
            end
        end

        panel:setScrollHeight(math.max(panel:getHeight(), y + MARGIN))
        hideVanillaClothingLabels(screen)
        alignScrollBar(panel)
        positionPinnedRandom(screen)
        placeBox4AppearanceControls(screen)
        screen[activeKey] = true
        screen[signatureKey] = wardrobeLayoutSignature(screen)
    end)

    screen.tiylFullClothingApplying = false
    if not ok then
        print("[TIYL Full Clothing UI Fix] ERROR applying wardrobe layout: " .. tostring(err))
    end
end

function Fix.apply(screen, force)
    return applyWardrobeLayout(screen, force, true)
end

function Fix.applyNative(screen, force)
    return applyWardrobeLayout(screen, force, false)
end

function CharacterCreationMain:onSkinColorPicked(color, mouseUp, ...)
    local result = nil
    if originalOnSkinColorPicked then
        result = originalOnSkinColorPicked(self, color, mouseUp, ...)
    end
    if physiqueMuscleAvailable(self) and muscleSelected(self) then
        syncMuscleTextureToSkin(self, true)
        ensurePhysiqueControls(self)
    end
    return result
end

function CharacterCreationMain:onGenderSelected(combo, ...)
    local result = nil
    if originalOnGenderSelected then
        result = originalOnGenderSelected(self, combo, ...)
    end
    if nativeWardrobeMode(self) then
        self.tiylNativeWardrobeAllowOriginalArrange = true
        pcall(function() originalArrangeClothingUI(self) end)
        self.tiylNativeWardrobeAllowOriginalArrange = nil
        Fix.applyNative(self, true)
    end

    self.tiylPhysiqueChoice = false
    self.tiylPhysiqueGenderRebindPending = nil
    self.tiylPhysiqueGenderResetPending = true
    self.tiylPhysiqueTextureStamp = nil

    if physiqueMuscleAvailable(self) then
        setMusclePhysique(self, false)
    end
    ensurePhysiqueControls(self)
    return result
end

function CharacterCreationMain:onRandomizeOutfitClicked(...)
    local result = randomizeOutfitSafely(self)
    if nativeWardrobeMode(self) then
        self.tiylNativeWardrobeAllowOriginalArrange = true
        pcall(function() originalArrangeClothingUI(self) end)
        self.tiylNativeWardrobeAllowOriginalArrange = nil
        Fix.applyNative(self, true)
    end
    return result
end

function CharacterCreationMain:onClothingComboSelected(combo, bodyLocation, ...)
    local result = nil
    if originalOnClothingComboSelected then
        result = originalOnClothingComboSelected(self, combo, bodyLocation, ...)
    end
    if nativeWardrobeMode(self) then
        self.tiylNativeWardrobeAllowOriginalArrange = true
        pcall(function() originalArrangeRightSide(self, bodyLocation) end)
        self.tiylNativeWardrobeAllowOriginalArrange = nil
        Fix.applyNative(self, true)
    end
    if self.tiylCameraActiveCombo == combo then resetCameraToFull(self) end

    if not self.tiylPhysiqueApplying and muscleSelected(self) then
        self.tiylPhysiqueClothingRebindPending = true
    end
    return result
end

function CharacterCreationMain:onOutfitSelected(combo, ...)
    local result = nil
    if originalOnOutfitSelected then
        result = originalOnOutfitSelected(self, combo, ...)
    end
    if nativeWardrobeMode(self) then
        self.tiylNativeWardrobeAllowOriginalArrange = true
        pcall(function() originalArrangeClothingUI(self) end)
        self.tiylNativeWardrobeAllowOriginalArrange = nil
        Fix.applyNative(self, true)
    end
    if self.tiylCameraActiveCombo == combo then resetCameraToFull(self) end
    if not self.tiylPhysiqueApplying and muscleSelected(self) then
        self.tiylPhysiqueClothingRebindPending = true
    end
    return result
end

local function queueWardrobeLayoutRefresh(screen)
    if not screen or screen.tiylFullClothingApplying then return end
    screen.tiylFullClothingLayoutDirty = true
    screen.tiylFullClothingLayoutDebounce = 2
end

function CharacterCreationMain:arrangeClothingUI()
    if self.tiylNativeWardrobeAllowOriginalArrange then
        return originalArrangeClothingUI(self)
    end
    if self.tiylFullClothingCapturingBox2 then
        if Fix.allClothesUnlockedEnabled == false then
            return originalArrangeClothingUI(self)
        end
        return
    end
    if shouldCompact(self) then
        queueWardrobeLayoutRefresh(self)
        return
    end
    if nativeWardrobeMode(self) and self.tiylNativeWardrobeStyled then
        return
    end
    local result = originalArrangeClothingUI(self)
    if shouldEnhance(self) then
        self.tiylNativeWardrobeLayoutDirty = true
    end
    return result
end

function CharacterCreationMain:arrangeClothingRightSideElements(bodyLocation)
    if self.tiylNativeWardrobeAllowOriginalArrange then
        return originalArrangeRightSide(self, bodyLocation)
    end
    if shouldCompact(self) then
        queueWardrobeLayoutRefresh(self)
        return
    end
    if nativeWardrobeMode(self) and self.tiylNativeWardrobeStyled then
        return
    end
    local result = originalArrangeRightSide(self, bodyLocation)
    if shouldEnhance(self) then
        self.tiylNativeWardrobeLayoutDirty = true
    end
    return result
end

function CharacterCreationMain:disableBtn(...)
    local result = originalDisableBtn(self, ...)
    if shouldCompact(self) then
        Fix.apply(self)
    elseif shouldEnhance(self) then
        Fix.applyNative(self)
    end
    return result
end

if originalTIYLDrawCentre then
    function TIYL.TextLayout.drawCentre(panel, text, ...)
        if panel and panel.avatarPanel and (
            text == getText("UI_TIYL_Appearance_Approved") or
            text == getText("UI_TIYL_Appearance_Incomplete")) then
            return
        end
        return originalTIYLDrawCentre(panel, text, ...)
    end
end

-- TEMPORARY DIAGNOSTIC INSTRUMENTATION - remove this block and the
-- tiylProbeCall(...) wrappers below once we've isolated the remaining cost.
TIYL_PROBE2 = TIYL_PROBE2 or { buckets = {}, frames = 0 }
TIYL_PROBE2.enabled = TIYL_PROBE2.enabled == true -- set true manually only for a diagnostic capture
local function tiylProbeCall(name, fn)
    if not TIYL_PROBE2.enabled then return fn() end
    local t0 = getTimestampMs()
    fn()
    TIYL_PROBE2.buckets[name] = (TIYL_PROBE2.buckets[name] or 0) + (getTimestampMs() - t0)
end
local function tiylProbeTick()
    if not TIYL_PROBE2.enabled then return end
    TIYL_PROBE2.frames = TIYL_PROBE2.frames + 1
    if TIYL_PROBE2.frames < 120 then return end
    local parts = {}
    for name, total in pairs(TIYL_PROBE2.buckets) do
        parts[#parts + 1] = { name = name, avg = total / TIYL_PROBE2.frames }
    end
    table.sort(parts, function(a, b) return a.avg > b.avg end)
    local out = {}
    for _, p in ipairs(parts) do
        out[#out + 1] = string.format("%s=%.2fms", p.name, p.avg)
    end
    print("[TIYL Probe2] " .. table.concat(out, " | "))
    TIYL_PROBE2.buckets = {}
    TIYL_PROBE2.frames = 0
end

function CharacterCreationMain:update(...)
    local desiredAllClothes = Fix.allClothesUnlockedEnabled ~= false
    local actualFullWardrobe = isFullWardrobe(self)

    if desiredAllClothes and not actualFullWardrobe and
        self.tiylAllClothesApplied == nil and self.tiylAllClothesPrimeStage == nil then
        self.tiylAllClothesPrimeStage = 1
    end

    if self.tiylAllClothesPrimeStage == 1 then
        syncAllClothesUnlocked(true, false)
        self.tiylAllClothesPrimeStage = 2
    elseif self.tiylAllClothesPrimeStage == 2 then
        syncAllClothesUnlocked(true, true)
        self.tiylAllClothesPrimeStage = 3
    end

    local modeChanged = self.tiylAllClothesApplied ~= desiredAllClothes or
        self.tiylAllClothesModeDirty == true

    if modeChanged then
        self.tiylFullWardrobeDetected = nil
        hideGeneratedLabels(self)
        if self.tiylPinnedRandomOutfitBtn then
            self.tiylPinnedRandomOutfitBtn:setVisible(false)
        end
        self.tiylFullClothingCompactActive = false
        self.tiylFullClothingSnapshot = nil
        self.tiylFullClothingPopulationStamp = nil
        self.tiylFullClothingLayoutSignature = nil
        self.tiylNativeWardrobeStyled = nil
        self.tiylNativeWardrobeLayoutSignature = nil
        self.tiylNativeWardrobeLayoutDirty = nil
        self.tiylEnhancementStructureSignature = nil
        self.tiylBox4DetailSlots = nil
        self.tiylBox4DetailSlotsCount = nil
    end

    if modeChanged then syncAllClothesUnlocked(true) end
    local updateT0 = TIYL_PROBE2.enabled and getTimestampMs() or nil
    local result = originalUpdate(self, ...)
    if updateT0 then TIYL_PROBE2.buckets["U:originalUpdate(vanilla)"] = (TIYL_PROBE2.buckets["U:originalUpdate(vanilla)"] or 0) + (getTimestampMs() - updateT0) end

    if modeChanged then
        self.tiylAllClothesApplied = desiredAllClothes
        self.tiylAllClothesModeDirty = nil
        TIYL.AppearanceSkin.applyLayout(self)
    end

    if self.tiylAllClothesPrimeStage == 3 then
        if isFullWardrobe(self) then
            self.tiylAllClothesPrimeStage = nil
            self.tiylAllClothesApplied = true
            TIYL.AppearanceSkin.applyLayout(self)
        else
            self.tiylAllClothesPrimeStage = 1
        end
    end

    if shouldCompact(self) then
        if self.tiylFullClothingLayoutDirty then
            local ticks = tonumber(self.tiylFullClothingLayoutDebounce) or 1
            ticks = ticks - 1
            self.tiylFullClothingLayoutDebounce = ticks
            if ticks <= 0 then
                self.tiylFullClothingLayoutDirty = nil
                self.tiylFullClothingLayoutDebounce = nil
                tiylProbeCall("U:Fix.apply", function() Fix.apply(self, true) end)
            end
        elseif not self.tiylFullClothingCompactActive then
            tiylProbeCall("U:Fix.apply", function() Fix.apply(self, true) end)
        end
    elseif shouldEnhance(self) then
        if self.tiylNativeWardrobeLayoutDirty then
            self.tiylNativeWardrobeLayoutDirty = nil
            tiylProbeCall("U:Fix.applyNative", function() Fix.applyNative(self, true) end)
        elseif not self.tiylNativeWardrobeStyled then
            tiylProbeCall("U:Fix.applyNative", function() Fix.applyNative(self, true) end)
        end
    end
    if shouldEnhance(self) then
        tiylProbeCall("U:applyViewportBounds", function() applyViewportBounds(self) end)
        tiylProbeCall("U:ensureAllClothingToggle", function() ensureAllClothingToggle(self) end)
        tiylProbeCall("U:refreshEnhancementHooks", function() refreshEnhancementHooks(self, false) end)
        tiylProbeCall("U:patchOriginalRandomButton", function() patchOriginalRandomButton(self) end)
        tiylProbeCall("U:positionPinnedRandom", function() positionPinnedRandom(self) end)
        tiylProbeCall("U:syncDetailProxies", function() syncDetailProxies(self) end)

        if self.tiylPhysiqueGenderResetPending and physiqueMuscleAvailable(self) then
            self.tiylPhysiqueGenderResetPending = nil
            self.tiylPhysiqueTextureStamp = nil
            setMusclePhysique(self, false)
        end

        if self.tiylPhysiqueClothingRebindPending then
            self.tiylPhysiqueClothingRebindPending = nil
            if physiqueMuscleAvailable(self) and muscleSelected(self) then
                self.tiylPhysiqueTextureStamp = nil
                syncMuscleTextureToSkin(self, true)
            end
        end

        tiylProbeCall("U:ensurePhysiqueControls", function() ensurePhysiqueControls(self) end)
    end
    if self.tiylSkinWasActive or shouldEnhance(self) then ensureApprovalStampOverlay(self) end
    return result
end

local function drawApplicationStatus(screen)
    if not screen or not screen.backButton or not screen.playButton then return end

    if not Fix.statusApprovedTexture then
        Fix.statusApprovedTexture = getTexture(STATUS_APPROVED_PATH)
    end
    if not Fix.statusIncompleteTexture then
        Fix.statusIncompleteTexture = getTexture(STATUS_INCOMPLETE_PATH)
    end

    local ready = approvalReady(screen)
    local tex = ready and Fix.statusApprovedTexture or Fix.statusIncompleteTexture
    if not tex then return end

    local box4X = screen.playButton:getX()
    local box4W = screen.playButton:getWidth()
    local scale = box4W > 0 and (box4W / BOX4_ART_W) or 1
    local box4Y = screen.backButton:getY()
    local box4Bottom = box4Y + BOX4_ART_H * scale
    local top = screen.playButton:getBottom()

    local statusW = math.min(box4W * 0.43, 285 * scale)
    local statusH = statusW * (260 / 1200)
    local x = box4X + (box4W - statusW) / 2

    local y = box4Bottom - statusH + math.max(5, math.floor(9 * scale))
    y = math.max(top + 3, y)

    drawRotatedTexture(screen, tex, x, y, statusW, statusH, -3.5, 0.90)
end

function CharacterCreationMain:prerender(...)
    local result = callScaledTIYLPrerender(self, ...)
    if shouldEnhance(self) then
        tiylProbeCall("P:applyViewportBounds", function() applyViewportBounds(self) end)
        tiylProbeCall("P:ensureAllClothingToggle", function() ensureAllClothingToggle(self) end)
        tiylProbeCall("P:shiftBox1Content", function() shiftBox1Content(self) end)
        tiylProbeCall("P:enforceVoiceBelowBodyHair", function() enforceVoiceBelowBodyHair(self) end)
        tiylProbeCall("P:fitBox1Controls", function() fitBox1Controls(self) end)
        tiylProbeCall("P:alignNameFieldsToScrollbar", function() alignNameFieldsToScrollbar(self) end)
        tiylProbeCall("P:placeBox4AppearanceControls", function() placeBox4AppearanceControls(self) end)
        tiylProbeCall("P:ensurePhysiqueControls", function() ensurePhysiqueControls(self) end)
        tiylProbeCall("P:patchOriginalRandomButton", function() patchOriginalRandomButton(self) end)
        tiylProbeCall("P:patchFileRecordButton", function() patchFileRecordButton(self) end)
        tiylProbeCall("P:drawApplicationStatus", function() drawApplicationStatus(self) end)
        tiylProbeCall("P:resetCameraIfPopupClosed", function() resetCameraIfPopupClosed(self) end)
        local groomingExpanded =
            (self.hairTypeCombo and self.hairTypeCombo.expanded) or
            (self.beardTypeCombo and self.beardTypeCombo.expanded)
        local forceCamera = self.tiylCameraActiveCombo ~= nil or groomingExpanded == true
        tiylProbeCall("P:applyCameraFocus", function() pcall(function() applyCameraFocus(self, forceCamera) end) end)
        tiylProbeCall("P:ensureApprovalStampOverlay", function() ensureApprovalStampOverlay(self) end)
        if shouldCompact(self) then
            tiylProbeCall("P:alignScrollBar+positionPinnedRandom", function()
                alignScrollBar(self.clothingPanel)
                positionPinnedRandom(self)
            end)
        else
            tiylProbeCall("P:positionPinnedRandom", function() positionPinnedRandom(self) end)
        end
    elseif self.tiylPinnedRandomOutfitBtn then
        self.tiylPinnedRandomOutfitBtn:setVisible(false)
    end
    tiylProbeTick()
    return result
end

function TIYL.AppearanceSkin.applyLayout(screen)
    if screen then screen.tiylFullClothingCapturingBox2 = true end
    local result = callScaledTIYLLayout(screen)
    if screen then screen.tiylFullClothingCapturingBox2 = false end
    if screen and screen.clothingPanel then
        local panel = screen.clothingPanel
        screen.tiylFullClothingBox2Base = {
            x = panel:getX(), y = panel:getY(),
            w = panel:getWidth(), h = panel:getHeight(),
        }
        screen.tiylFullClothingInBox2 = true
        snapshot(screen)
        applyViewportBounds(screen)
        ensureAllClothingToggle(screen)
        shiftBox1Content(screen)
        placeBox4AppearanceControls(screen)
        ensurePhysiqueControls(screen)
        refreshEnhancementHooks(screen, true)
        patchOriginalRandomButton(screen)
        if shouldCompact(screen) then
            Fix.apply(screen, true)
        else
            Fix.applyNative(screen, true)
        end
        positionPinnedRandom(screen)
        ensureApprovalStampOverlay(screen)
    end
    return result
end

function TIYL.AppearanceSkin.restoreVanillaLayout(screen)
    if screen and screen.tiylAllClothesLabel then screen.tiylAllClothesLabel:setVisible(false) end
    if screen and screen.tiylAllClothesTick then screen.tiylAllClothesTick:setVisible(false) end
    Fix.restore(screen)
    return originalTIYLRestoreLayout(screen)
end

local originalLayoutWorldControls = TIYL.OriginMapBoard.layoutWorldControls
function TIYL.OriginMapBoard:layoutWorldControls()
    local result = originalLayoutWorldControls(self)
    if self.seedEntry and self.backButton then
        local targetY = self.backButton:getY()
        local targetH = self.backButton:getHeight()
        self.seedEntry:setY(targetY)
        self.seedEntry:setHeight(targetH)
        if self.randomSeedButton then
            self.randomSeedButton:setY(targetY)
            self.randomSeedButton:setHeight(targetH)
        end
        if self.seedLabel then
            self.seedLabel:setY(targetY + math.max(0,
                math.floor((targetH - self.seedLabel:getHeight()) / 2)))
        end
    end
    return result
end

syncAllClothesUnlocked(true)
