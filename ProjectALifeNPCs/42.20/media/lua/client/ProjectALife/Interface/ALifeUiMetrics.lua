ProjectALife = ProjectALife or {}

local Metrics = ProjectALife.UiMetrics or {}
ProjectALife.UiMetrics = Metrics

Metrics.scaledButton = nil

function Metrics.scale()
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.textScale) == "function" then
        local ok, value = pcall(prefs.textScale)
        if ok and type(value) == "number" and value >= 1 then return value end
    end
    return 1
end

function Metrics.baseFont()
    if type(UIFont) == "table" then return UIFont.Small end
    return nil
end

function Metrics.fontHeight(font)
    if type(getTextManager) == "function" then
        local manager = getTextManager()
        if manager ~= nil and type(manager.getFontHeight) == "function" then
            local ok, height = pcall(manager.getFontHeight, manager, font or Metrics.baseFont())
            if ok and tonumber(height) ~= nil then return tonumber(height) end
        end
    end
    return 16
end

function Metrics.lineHeight(font, scale)
    return math.ceil(Metrics.fontHeight(font) * (scale or Metrics.scale()))
end

function Metrics.measure(font, text, scale)
    local width
    if type(getTextManager) == "function" then
        local manager = getTextManager()
        if manager ~= nil and type(manager.MeasureStringX) == "function" then
            local ok, value = pcall(manager.MeasureStringX, manager, font or Metrics.baseFont(), text)
            if ok and tonumber(value) ~= nil then width = tonumber(value) end
        end
    end
    if width == nil then width = #tostring(text) * 7 end
    return width * (scale or Metrics.scale())
end

function Metrics.draw(element, text, x, y, r, g, b, a, font, scale)
    scale = scale or Metrics.scale()
    font = font or Metrics.baseFont()
    if scale > 1 and type(element.drawTextZoomed) == "function" then
        element:drawTextZoomed(text, x, y, scale, r, g, b, a, font)
    elseif type(element.drawText) == "function" then
        element:drawText(text, x, y, r, g, b, a, font)
    end
end

function Metrics.cutPoint(font, row, limit, scale)
    local cut = #row
    while cut > 1 do
        local nextByte = string.byte(row, cut + 1)
        local boundary = nextByte == nil or nextByte < 128 or nextByte >= 192
        if boundary and Metrics.measure(font, string.sub(row, 1, cut), scale) <= limit then break end
        cut = cut - 1
    end
    while cut < #row do
        local nextByte = string.byte(row, cut + 1)
        if nextByte < 128 or nextByte >= 192 then break end
        cut = cut + 1
    end
    return cut
end

function Metrics.wrap(font, text, limit, scale)
    text = tostring(text)
    if Metrics.measure(font, text, scale) <= limit then return { text } end
    local rows, row = {}, ""
    for word in string.gmatch(text, "%S+") do
        local joined = word
        if row ~= "" then joined = row .. " " .. word end
        if row ~= "" and Metrics.measure(font, joined, scale) > limit then
            rows[#rows + 1] = row
            row = word
        else
            row = joined
        end
        while #row > 1 and Metrics.measure(font, row, scale) > limit do
            local cut = Metrics.cutPoint(font, row, limit, scale)
            rows[#rows + 1] = string.sub(row, 1, cut)
            row = string.sub(row, cut + 1)
        end
    end
    if row ~= "" then rows[#rows + 1] = row end
    if #rows == 0 then rows[1] = text end
    return rows
end

function Metrics.buttonClass()
    if Metrics.scaledButton ~= nil then return Metrics.scaledButton end
    if type(ISButton) ~= "table" or type(ISButton.derive) ~= "function" then return nil end
    local class = ISButton:derive("ALifeScaledButton")
    function class:render()
        local title = self.title
        if type(title) ~= "string" or title == "" then return end
        local zoom = self.zoom or 1
        local font = self.font or Metrics.baseFont()
        local width = Metrics.measure(font, title, zoom)
        local height = Metrics.fontHeight(font) * zoom
        local color = self.textColor or { r = 1, g = 1, b = 1, a = 1 }
        local r, g, b, a = color.r, color.g, color.b, color.a
        if self.enable == false then r, g, b, a = 0.3, 0.3, 0.3, 1 end
        Metrics.draw(self, title, (self.width - width) / 2, (self.height - height) / 2,
            r, g, b, a, font, zoom)
    end
    Metrics.scaledButton = class
    return class
end

function Metrics.button(x, y, width, height, title, target, onClick, scale, dynamic)
    scale = scale or Metrics.scale()
    local class = nil
    if scale > 1 or dynamic == true then class = Metrics.buttonClass() end
    local button
    if class ~= nil then
        button = class:new(x, y, width, height, title, target, onClick)
        button.zoom = scale
    else
        button = ISButton:new(x, y, width, height, title, target, onClick)
    end
    button:initialise()
    button:instantiate()
    return button
end

function Metrics.buttonWidth(title, scale, minimum)
    local floor = (minimum or 100) * (scale or Metrics.scale())
    return math.max(floor, Metrics.measure(Metrics.baseFont(), title, scale) + 28 * (scale or Metrics.scale()))
end

function Metrics.listen(owner, callback)
    local prefs = ProjectALife.MenuPrefs
    if owner.scaleListener == true or prefs == nil or type(prefs.onTextScale) ~= "function" then return false end
    owner.scaleListener = true
    return prefs.onTextScale(callback) == true
end

return Metrics
