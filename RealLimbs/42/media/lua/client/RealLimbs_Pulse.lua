if not Events then return end

local function hit()
    if RealLimbs_pulse then RealLimbs_pulse(1) end
end

local function window(text)
    if not text or text == "" or not ISModalRichText then return end
    local core = getCore()
    local w = math.min(600, core:getScreenWidth() - 40)
    local body = string.gsub(string.gsub("Project Real Limbs\n\n" .. text, "<", "under "), "\n", " <LINE> ")
    local d = ISModalRichText:new(math.floor((core:getScreenWidth() - w) / 2), math.floor(core:getScreenHeight() / 2 - 160), w, 320, body, false, nil, nil, nil)
    d.destroy = function(self)
        self:setVisible(false)
        self:removeFromUIManager()
    end
    d:initialise()
    d:addToUIManager()
    d:setAlwaysOnTop(true)
    d:bringToTop()
end

local function player()
    if RealLimbs_pulse then RealLimbs_pulse(0) end
    if not RealLimbs_notice then return end
    local ok, text = pcall(RealLimbs_notice)
    if ok and type(text) == "string" and text ~= "" then pcall(window, text) end
end

if Events.OnHitZombie then Events.OnHitZombie.Add(hit) end
if Events.OnPlayerUpdate then Events.OnPlayerUpdate.Add(player) end

