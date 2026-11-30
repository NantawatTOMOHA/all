require "ProjectALife/Interface/Creator/ALifeCreatorCore"

ProjectALife = ProjectALife or {}

local Creator = ProjectALife.CreatorScreen

local Tile = { sprites = {}, fallback = nil, versionText = nil }
Creator.menuTile = Tile

Tile.files = {
    cut = "media/textures/ALifeCreatorTileCut.png",
    line = "media/textures/ALifeCreatorTileLine.png",
    glowH = "media/textures/ALifeCreatorTileGlowH.png",
    glowV = "media/textures/ALifeCreatorTileGlowV.png",
}

function Tile.sprite(key)
    local hit = Tile.sprites[key]
    if hit ~= nil then return hit or nil end
    local texture = nil
    if type(getTexture) == "function" then texture = getTexture(Tile.files[key]) end
    Tile.sprites[key] = texture or false
    return texture
end

function Tile.tones()
    local ux = Creator.ux
    local c = ux ~= nil and type(ux.theme) == "function" and ux.theme() or nil
    if c ~= nil and c.optSelect ~= nil and c.panel ~= nil and c.text ~= nil and c.dim ~= nil
            and c.faint ~= nil and c.line ~= nil then
        return c
    end
    if Tile.fallback == nil then
        local p = Creator.palette
        Tile.fallback = { optSelect = p.ROSE, panel = p.CARD_BG, text = p.TEXT, dim = p.MUTED,
            faint = p.MUTED, line = p.CONTROL_BORDER }
    end
    return Tile.fallback
end

function Tile.version()
    local text = Tile.versionText
    if text == nil then
        local number = ProjectALife.Version.number()
        text = "v" .. number
        if number ~= "unknown" then Tile.versionText = text end
    end
    return text
end

function Tile.title(self, str, x, y, font, color, track)
    local chrome = ProjectALife.UI2Chrome
    if chrome ~= nil and ProjectALife.Version.clean() and (track or 0) <= 0 then
        chrome.softText(self, str, x, y, color, 1, font)
    elseif chrome ~= nil then
        chrome.boldText(self, str, x, y, color, 1, font, track)
    else
        self:drawText(str, x, y, color.r, color.g, color.b, 1, font)
    end
end

function Tile.titleWidth(str, font, track)
    local chrome = ProjectALife.UI2Chrome
    if chrome ~= nil then return chrome.boldWidth(font, str, track) end
    return getTextManager():MeasureStringX(font, str) + 1
end

function Tile.glow(self, w, h, cut, g, a)
    local horizontal, vertical = Tile.sprite("glowH"), Tile.sprite("glowV")
    if horizontal ~= nil then
        self:drawTextureScaled(horizontal, cut, -g, w - cut, g * 2, a, 1, 1, 1)
        self:drawTextureScaled(horizontal, 0, h - g, w, g * 2, a, 1, 1, 1)
    end
    if vertical ~= nil then
        self:drawTextureScaled(vertical, -g, cut, g * 2, h - cut, a, 1, 1, 1)
        self:drawTextureScaled(vertical, w - g, 0, g * 2, h, a, 1, 1, 1)
    end
end

function Tile.draw(self, icon)
    local c = Tile.tones()
    local w, h = self.width, self.height
    local button = self.openButton
    local hot = button ~= nil and button:isMouseOver() == true
    local down = hot and button.pressed == true
    local cut = math.max(5, math.min(math.floor(h * 0.2), 16))
    local plate, accent, line = c.panel, c.optSelect, c.line
    local lift = hot and 0.035 or 0
    local pr, pg, pb = plate.r + lift, plate.g + lift, plate.b + lift
    local alpha = hot and 0.98 or 0.92
    if hot then Tile.glow(self, w, h, cut, math.max(3, math.floor(h * 0.06)), down and 1 or 0.8) end
    self:drawRect(0, cut, w, h - cut, alpha, pr, pg, pb)
    self:drawRect(cut, 0, w - cut, cut, alpha, pr, pg, pb)
    local fill, diagonal = Tile.sprite("cut"), Tile.sprite("line")
    local edge = hot and accent or line
    if fill ~= nil then self:drawTextureScaled(fill, 0, 0, cut, cut, alpha, pr, pg, pb) end
    if down then
        self:drawRect(0, cut, w, h - cut, 0.10, accent.r, accent.g, accent.b)
        self:drawRect(cut, 0, w - cut, cut, 0.10, accent.r, accent.g, accent.b)
    end
    self:drawRect(cut, 0, w - cut, 1, 1, edge.r, edge.g, edge.b)
    self:drawRect(0, cut, 1, h - cut, 1, edge.r, edge.g, edge.b)
    self:drawRect(0, h - 1, w, 1, 1, edge.r, edge.g, edge.b)
    self:drawRect(w - 1, 0, 1, h, 1, edge.r, edge.g, edge.b)
    if diagonal ~= nil then self:drawTextureScaled(diagonal, 0, 0, cut, cut, 1, edge.r, edge.g, edge.b) end
    self:drawRect(0, cut, 2, h - cut, hot and 1 or 0.85, accent.r, accent.g, accent.b)

    local shift = down and 1 or 0
    local manager = getTextManager()
    local iconSize = math.max(0, math.min(66, h - 16, w * 0.20))
    if icon then
        self:drawTextureScaledAspect2(icon, 10, math.floor((h - iconSize) / 2) + shift, iconSize, iconSize,
            hot and 1 or 0.92, 1, 1, 1)
    end
    local textX = iconSize + 24
    local titleFont = ProjectALife.Version.calmFont(w < 360 and UIFont.Medium or UIFont.Large)
    local titleHeight = manager:getFontHeight(titleFont)
    local smallHeight = manager:getFontHeight(UIFont.Small)
    local textY = math.max(8, math.floor((h - titleHeight - smallHeight - 6) / 2))
    local room = w - textX - 34
    if textX + 34 < w and textY + titleHeight <= h - 8 then
        local version = Tile.version()
        local versionW = manager:MeasureStringX(UIFont.Small, version)
        local track = (w >= 360 and ProjectALife.UI2Chrome ~= nil) and ProjectALife.UI2Chrome.track(1) or 0
        local title = "A-LIFE CREATOR"
        local titleW = Tile.titleWidth(title, titleFont, track)
        local showVersion = not ProjectALife.Version.clean() and titleW + versionW + 14 <= room
        if not showVersion and titleW > room then
            title = ProjectALife.UI2Chrome ~= nil and ProjectALife.UI2Chrome.capsFit(titleFont, title, 0, room)
                or Creator.fitText(title, titleFont, room)
            track = 0
        end
        Tile.title(self, title, textX, textY + shift, titleFont, hot and c.optLight or c.text, track)
        if showVersion then
            self:drawText(version, w - 34 - versionW, textY + titleHeight - smallHeight + shift,
                c.faint.r, c.faint.g, c.faint.b, 1, UIFont.Small)
        end
        if textY + titleHeight + 6 + smallHeight <= h - 8 then
            self:drawText(Creator.fitText(Creator.menuSubtitle(), UIFont.Small, room), textX,
                textY + titleHeight + 6 + shift, c.dim.r, c.dim.g, c.dim.b, 1, UIFont.Small)
        end
    end
    local arrowHeight = manager:getFontHeight(UIFont.Large)
    if w >= 48 and h >= arrowHeight then
        local tone = hot and accent or c.faint
        self:drawText(">", w - 32 + (hot and 2 or 0), math.floor((h - arrowHeight) / 2) + shift,
            tone.r, tone.g, tone.b, 1, UIFont.Large)
    end
end

return Tile
