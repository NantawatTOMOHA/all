-- Collapse (TilterWreck) - MAKINE KONTROL PANELI (30 Eki kullanici: "araca ozel UI'da kontrol unitesi koysak ve
-- bunlarin tus atamalarini o kontrol unitesinden kullanici belirlese"). Is makinesi surulurken acilir (Mod Ayarlari >
-- Collapse: kendiliginden acilma; panel tusu ile ac / kapa), surukle-tasi. Makine turune gore:
--   * ekskavator / uzun bomlu: sag tus nisani ac / kapa, kolu topla, uc tuslari; hedef + kalan dayanim cubugu (~darbe),
--     kepce / kiskac yuku, uc uzakligi / yuksekligi
--   * lastikli / mini yukleyici: kol yukari / asagi, is tuslari; kepce yuku, kol acisi, hedef
--   * damperli kamyon: bosalt tusu; kasa yuku
--   * buldozer: bicaktaki yuk; mobil kirici: huni / cikis
--   * hepsinde: yakit, hiz / sinir, durum
-- Her tusun dugmesi: tikla, yeni tusa bas (Esc vazgecer) - Mod Ayarlari'na yazilir (ModOptions.ini).
-- Makine mantigi TilterWreck_Machines.lua (MC.excKey, MC.mkey, MC.mouseAim, MC.armClear).
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "TilterWreck_Machines"

local TW = TilterWreck
local MC = TW.MachineClient
local M = TW.Machines
if not MC or not M then return end

local FONT = UIFont.Small
local P = { win = nil, kind = nil, closed = false, waiting = nil }
TW.ExcPanel = P

-- tur -> baslik, tus satirlari ({ secenek kimligi, etiket })
local function excRows()
  local t = {}
  for _, k in ipairs(MC.EXC_KEYS) do t[#t + 1] = { "exc_" .. k, "UI_TW_Exc_" .. k } end
  return t
end
-- help: "?" dugmesinin actigi kisa kilavuz satir sayisi (IGUI_TW_Help_<tur>_<n>)
P.KINDS = {
  excavator = { title = "IGUI_TW_ExcPanelTitle", rows = excRows(), arm = true, help = 6 },
  loader = { title = "IGUI_TW_LdrPanelTitle", rows = { { "ldr_up", "UI_TW_Ldr_up" }, { "ldr_down", "UI_TW_Ldr_down" }, { "ldr_work", "UI_TW_Ldr_work" } }, help = 3 },
  truck = { title = "IGUI_TW_TrkPanelTitle", rows = { { "trk_dump", "UI_TW_Trk_dump" } }, help = 2 },
  dozer = { title = "IGUI_TW_DozerPanelTitle", rows = {}, help = 2 },
  crusher = { title = "IGUI_TW_CrusherPanelTitle", rows = {}, help = 2 },
  -- 30 Eki: yikim gullesi vinci (tuslar TilterWreck_Crane.lua "crane_" secenekleri)
  crane = { title = "IGUI_TW_CranePanelTitle", rows = { { "crane_fwd", "UI_TW_Crane_fwd" }, { "crane_back", "UI_TW_Crane_back" },
    { "crane_left", "UI_TW_Crane_left" }, { "crane_right", "UI_TW_Crane_right" }, { "crane_up", "UI_TW_Crane_up" },
    { "crane_down", "UI_TW_Crane_down" }, { "crane_drop", "UI_TW_Crane_drop" } }, help = 3 },
}

do
  local C = TW.CraneClient
  if C and C.opts then C.opts:addKeyBind("exc_panelkey", getText("UI_TW_ExcPanelKey"), Keyboard.KEY_HOME or 0) end
end
function MC.panelKey()
  local o = MC.opt("exc_panelkey")
  local v = o and o:getValue()
  if v and v > 0 then return v end
  return Keyboard.KEY_HOME or 0
end
local function autoShow()
  local o = MC.opt("exc_panel")
  if o == nil or o:getValue() == nil then return true end
  return o:getValue() == true
end
local function save()
  if PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.save then pcall(function() PZAPI.ModOptions:save() end) end
end
--- secenek kimligi -> tus kodu (susturma yok sayilir)
local function keyOf(id)
  if id == "exc_panelkey" then return MC.panelKey() end
  if string.sub(id, 1, 4) == "exc_" then return MC.excKey(string.sub(id, 5), true) end
  if string.sub(id, 1, 6) == "crane_" then
    local C = TW.CraneClient
    return C and C.key and C.key(string.sub(id, 7), true) or 0
  end
  return MC.mkey(id, true)
end
P.keyOf = keyOf

-- 31 Eki tus cakismasi: ayni tus paneldeki iki satira ya da surerken kullanilan vanilla bir tusa (gaz, korna, motor ...)
-- atanmissa dugme kirmizi, ipucu cakisani soyler. Vanilla kimlikleri shared/keyBinding.lua (KeybindId).
P.VANILLA = { "FORWARD", "BACKWARD", "LEFT", "RIGHT", "INTERACT", "START_VEHICLE_ENGINE", "TOGGLE_VEHICLE_HEADLIGHTS", "VEHICLE_HORN",
  "VEHICLE_RADIAL_MENU", "VEHICLE_SWITCH_SEAT", "VEHICLE_HEATER", "VEHICLE_MECHANICS", "SHOUT", "TOGGLE_INVENTORY", "MAP", "PAUSE" }
P.RED, P.WHITE = { r = 1, g = 0.45, b = 0.35, a = 1 }, { r = 1, g = 1, b = 1, a = 1 }
--- tusu kullanan vanilla baglamanin adi (yoksa nil)
function P.vanillaClash(key)
  if not key or key <= 0 or not KeybindId then return nil end
  local core = getCore()
  for _, n in ipairs(P.VANILLA) do
    local kb = KeybindId[n]
    if kb and core:isKey(kb, key) then return getText("UI_optionscreen_binding_" .. kb:getId()) end
  end
  return nil
end
--- satirlar arasi + vanilla cakismalar: { [kimlik] = cakisanin adi }
function P.clashes(rows)
  local out, byKey = {}, {}
  for _, r in ipairs(rows) do
    local k = keyOf(r[1])
    if k and k > 0 then
      local o = byKey[k]
      if o then
        out[r[1]] = out[r[1]] or getText(o[2])
        out[o[1]] = out[o[1]] or getText(r[2])
      else
        byKey[k] = r
      end
      if not out[r[1]] then out[r[1]] = P.vanillaClash(k) end
    end
  end
  return out
end

P.TOOLS = { "bucket", "breaker", "shear", "grapple", "crushbucket" }
local Win = ISPanel:derive("TWMachinePanel")
local ROW = 20
local W = 300

function Win:new(x, y, kind)
  local o = ISPanel.new(self, x, y, W, 0)
  o.kind = kind
  o.def = P.KINDS[kind]
  o.moveWithMouse = true
  o.backgroundColor = { r = 0.08, g = 0.075, b = 0.07, a = 0.85 }
  o.borderColor = { r = 0.78, g = 0.68, b = 0.45, a = 0.9 }
  return o
end

function Win:createChildren()
  local y = 26
  local function btn(x, w, title, fn)
    local b = ISButton:new(x, y, w, ROW - 2, title, self, fn)
    b:initialise()
    b.borderColor = { r = 0.78, g = 0.68, b = 0.45, a = 0.6 }
    self:addChild(b)
    return b
  end
  self.close = ISButton:new(self.width - 22, 4, 18, 18, "X", self, Win.onClose)
  self.close:initialise()
  self:addChild(self.close)
  self.helpBtn = ISButton:new(self.width - 44, 4, 18, 18, "?", self, Win.onHelp)
  self.helpBtn:initialise()
  self:addChild(self.helpBtn)
  if self.def.arm then
    self.mouseBtn = btn(8, 140, "", Win.onMouse)
    self.stowBtn = btn(152, 140, getText("IGUI_TW_ExcStow"), Win.onStow)
    y = y + ROW + 4
    -- 30 Eki hizli baglanti: alet kutusundaki uca tek tikla gecis (takili olan koseli parantezli)
    self.toolBtns = {}
    local tw = math.floor((self.width - 16) / #P.TOOLS)
    for i, t in ipairs(P.TOOLS) do
      local b = btn(8 + (i - 1) * tw, tw - 2, getText("IGUI_TW_ToolShort_" .. t), Win.onTool)
      b.twTool = t
      self.toolBtns[#self.toolBtns + 1] = b
    end
    y = y + ROW + 6
  end
  self.keyBtns = {}
  self.rowY = {}
  local rows = {}
  for _, r in ipairs(self.def.rows) do rows[#rows + 1] = r end
  rows[#rows + 1] = { "exc_panelkey", "UI_TW_ExcPanelKey" }
  self.rows = rows
  for _, r in ipairs(rows) do
    self.rowY[r[1]] = y
    local b = btn(self.width - 98, 90, "", Win.onKey)
    b.twKey = r[1]
    self.keyBtns[r[1]] = b
    y = y + ROW
  end
  self.statusY = y + 4
  -- durum satirlari: hedef + cubuk, yuk cubugu, yakit cubugu, bilgi, durum
  self.baseH = self.statusY + 6 * 17 + 4
  self:fitHelp()
end
--- kilavuz satirlari panel genisligine sarilir
function Win:fitHelp()
  self.helpY = self.baseH
  self.helpLines = {}
  if P.help then
    local tm = getTextManager()
    local maxW = self.width - 20
    for i = 1, self.def.help or 0 do
      local line = ""
      for word in string.gmatch(getText("IGUI_TW_Help_" .. self.kind .. "_" .. i), "%S+") do
        local t = line == "" and word or (line .. " " .. word)
        if line ~= "" and tm:MeasureStringX(FONT, t) > maxW then
          self.helpLines[#self.helpLines + 1] = line
          line = word
        else
          line = t
        end
      end
      if line ~= "" then self.helpLines[#self.helpLines + 1] = line end
    end
  end
  self:setHeight(self.baseH + (P.help and #self.helpLines * 15 + 8 or 0))
end
function Win:onHelp()
  P.help = not P.help
  self:fitHelp()
end

function Win:onClose() P.closed = true; self:setVisible(false) end
function Win:onMouse()
  local o = MC.opt("exc_mouse")
  if o then o:setValue(not MC.mouseAim()); save() end
end
function Win:onStow()
  local veh = MC.driving
  if veh and M.kind(veh) == "excavator" then
    local st = MC.state(veh)
    st.stow = not st.stow
  end
end
function Win:onTool(b)
  local veh = MC.driving
  if veh and M.kind(veh) == "excavator" then MC.requestSwap(getPlayer(), veh, b.twTool, getTimestampMs()) end
end
function Win:onKey(b)
  P.waiting = (P.waiting == b.twKey) and nil or b.twKey
end

function Win:prerender()
  ISPanel.prerender(self)
  local veh = MC.driving
  local st = veh and MC.state(veh)
  if self.mouseBtn then
    self.mouseBtn:setTitle(getText(MC.mouseAim() and "IGUI_TW_ExcMouseOn" or "IGUI_TW_ExcMouseOff"))
    self.stowBtn:setTitle(getText((st and st.stow) and "IGUI_TW_ExcUnstow" or "IGUI_TW_ExcStow"))
  end
  if self.toolBtns and veh and M.kind(veh) == "excavator" then
    local D = M.excData(veh)
    local cur = M.excTool(veh)
    for _, b in ipairs(self.toolBtns) do
      local fits = D.tools[b.twTool] ~= nil
      b:setVisible(fits)
      local name = getText("IGUI_TW_ToolShort_" .. b.twTool)
      b:setTitle(cur == b.twTool and ("[" .. name .. "]") or name)
      b:setEnable(fits and cur ~= b.twTool and M.toolInBox(veh, b.twTool) ~= nil and not (st and st.swap))
    end
  end
  local now = getTimestampMs()
  if not self.clashT or now >= self.clashT then
    self.clashT = now + 500
    self.clash = P.clashes(self.rows)
  end
  for id, b in pairs(self.keyBtns) do
    local c = self.clash and self.clash[id]
    b:setTitle(P.waiting == id and getText("IGUI_TW_ExcPressKey") or ((Keyboard.getKeyName(keyOf(id)) or "?") .. (c and " !" or "")))
    b.textColor = c and P.RED or P.WHITE
    b:setTooltip(c and (getText("IGUI_TW_KeyClash") .. " " .. c) or nil)
  end
end

--- yatay cubuk: etiket, oran 0..1, renk, sag metin
function Win:bar(y, label, f, r, g, b, txt)
  self:drawText(label, 10, y, 0.9, 0.9, 0.85, 1, FONT)
  local x0, w = 96, self.width - 106
  self:drawRect(x0, y + 3, w, 10, 0.6, 0.15, 0.15, 0.15)
  self:drawRect(x0, y + 3, math.floor(w * math.max(0, math.min(1, f)) + 0.5), 10, 0.85, r, g, b)
  self:drawRectBorder(x0, y + 3, w, 10, 0.7, 0.5, 0.5, 0.5)
  if txt then self:drawTextRight(txt, x0 + w - 3, y, 1, 1, 1, 1, FONT) end
end

local function fuel(veh)
  local t = veh:getPartById("GasTank")
  local cap = t and t:getContainerCapacity()
  if not cap or cap <= 0 then return nil end
  return t:getContainerContentAmount(), cap
end

--- hedefin adi + kalan dayanim (0..1) + kac darbe (ekskavator)
local function targetInfo(veh, st, tool)
  local tgt = st.tgt
  if not tgt then return getText("IGUI_TW_ExcNoTarget"), nil, nil end
  if (tgt.kind == "wall" or tgt.kind == "floor") and tgt.sq and TW.jackHealth then
    local rem, full = TW.jackHealth(tgt.sq, tgt.kind == "floor" and "F" or tgt.side)
    if rem then
      local name = getText(tgt.kind == "wall" and "IGUI_TW_ExcWall" or "IGUI_TW_Exc_floor")
      local mat = TW.targetMat and TW.targetMat(tgt.sq, tgt.kind == "floor" and "F" or tgt.side)
      if mat then name = name .. " (" .. getText("IGUI_TW_Mat_" .. mat) .. ")" end
      local d = tool and M.TOOLS[tool]
      local hits = nil
      if d then
        local e = d.power * ((mat and d.mats[mat]) or 1) * (tgt.kind == "floor" and d.floor or 1)
        if e > 0 then hits = math.max(1, math.ceil(rem / e)) end
      end
      return name, rem / full, hits
    end
  end
  return getText("IGUI_TW_Exc_" .. tgt.kind), nil, nil
end

function Win:render()
  self:drawText(getText(self.def.title), 8, 5, 0.95, 0.85, 0.55, 1, UIFont.Medium)
  for _, r in ipairs(self.rows) do self:drawText(getText(r[2]), 10, self.rowY[r[1]] + 2, 0.9, 0.9, 0.85, 1, FONT) end
  local veh = MC.driving
  if not veh or M.kind(veh) ~= self.kind then return end
  local st = MC.state(veh)
  local y = self.statusY
  local kind = self.kind
  if kind == "excavator" then
    local tool = M.excTool(veh)
    local name, f, hits = targetInfo(veh, st, tool)
    if f then
      self:bar(y, getText("IGUI_TW_PanelTarget"), f, 0.85, 0.45, 0.3, string.format("%d", math.floor(f * 100 + 0.5)) .. "/100" .. (hits and ("  ~" .. hits .. " " .. getText("IGUI_TW_PanelHits")) or ""))
      self:drawText(name, 10, y + 17, 0.85, 0.85, 0.8, 1, FONT)
    else
      self:drawText(getText("IGUI_TW_PanelTarget") .. ": " .. name, 10, y, 0.85, 0.85, 0.8, 1, FONT)
    end
    local carry = tool and M.CARRY[tool]
    local arm = veh:getPartById("TW_Arm")
    if carry and arm then
      local v = M.total(M.loadOf(arm))
      self:bar(y + 34, getText("IGUI_TW_PanelLoad"), v / carry.cap, 0.55, 0.7, 0.85, string.format("%.1f / %.1f", v, carry.cap))
    else
      self:drawText(tool and getText("IGUI_TW_ExcTool_" .. tool) or getText("IGUI_TW_ExcNoToolShort"), 10, y + 34, 0.85, 0.9, 1, 1, FONT)
    end
  elseif kind == "loader" then
    local part = veh:getPartById("TW_Loader")
    local LD = M.loaderData(veh)
    local v = part and M.total(M.loadOf(part)) or 0
    self:bar(y, getText("IGUI_TW_PanelLoad"), v / LD.cap, 0.55, 0.7, 0.85, string.format("%.1f / %.1f", v, LD.cap))
    local lift = (st.lift or LD.liftMin * math.pi / 180) * 180 / math.pi
    self:bar(y + 17, getText("IGUI_TW_PanelLift"), (lift - LD.liftMin) / math.max(1, LD.liftMax - LD.liftMin), 0.75, 0.75, 0.55, string.format("%d", math.floor(lift + 0.5)))
    self:drawText(getText("IGUI_TW_PanelTarget") .. ": " .. (st.tgt and getText("IGUI_TW_Exc_" .. st.tgt.kind) or getText("IGUI_TW_ExcNoTarget")), 10, y + 34, 0.85, 0.85, 0.8, 1, FONT)
  elseif kind == "truck" then
    local part, cap = M.receiver(veh)
    local v = part and M.total(M.loadOf(part)) or 0
    self:bar(y, getText("IGUI_TW_PanelBed"), v / cap, 0.75, 0.6, 0.45, string.format("%.1f / %d", v, cap))
  elseif kind == "dozer" then
    local b = M.blades[veh:getId()]
    local v = b and M.total(b) or 0
    self:bar(y, getText("IGUI_TW_PanelBlade"), v / M.BLADE_CAP, 0.75, 0.6, 0.45, string.format("%.1f / %.1f", v, M.BLADE_CAP))
  elseif kind == "crane" then
    local C = TW.CraneClient
    local cs = C and C.states and C.states[veh:getId()]
    if cs and C.LMAX then
      self:bar(y, getText("IGUI_TW_PanelCable"), (cs.L - C.LMIN) / math.max(0.1, C.LMAX - C.LMIN), 0.7, 0.7, 0.6, string.format("%.1f m", cs.L))
      local v = math.sqrt((cs.vx or 0) ^ 2 + (cs.vy or 0) ^ 2 + (cs.vh or 0) ^ 2)
      self:bar(y + 17, getText("IGUI_TW_PanelSwing"), v / 6, 0.85, 0.5, 0.35, string.format("%.1f m/s", v))
      if cs.free then self:drawText(getText("IGUI_TW_PanelBallFree"), 10, y + 34, 1, 0.6, 0.4, 1, FONT) end
    end
  elseif kind == "crusher" then
    local part, cap = M.receiver(veh)
    local v = part and M.total(M.loadOf(part)) or 0
    self:bar(y, getText("IGUI_TW_PanelHopper"), v / cap, 0.75, 0.6, 0.45, string.format("%.1f / %d", v, cap))
  end
  -- yakit + hiz
  local fu, fc = fuel(veh)
  if fu then self:bar(y + 51, getText("IGUI_TW_PanelFuel"), fu / fc, 0.75, 0.68, 0.4, string.format("%d / %d L", math.floor(fu + 0.5), math.floor(fc + 0.5))) end
  local cap = MC.TOP_KMH[veh:getScript():getName()]
  local sp = string.format("%s %d km/h", getText("IGUI_TW_PanelSpeed"), math.floor(math.abs(veh:getCurrentSpeedKmHour()) + 0.5)) .. (cap and (" / " .. cap) or "")
  -- durum
  local s2, r, g, b
  if kind == "excavator" and st.swap then
    s2, r, g, b = getText("IGUI_TW_Swapping") .. " " .. getText("IGUI_TW_ExcTool_" .. st.swap.tool), 1, 0.85, 0.5
  elseif not M.hydraulics(veh) then s2, r, g, b = getText("IGUI_TW_HydraulicsOff"), 1, 0.55, 0.4
  elseif kind == "excavator" and st.moving then s2, r, g, b = getText("IGUI_TW_ExcTravel"), 1, 0.85, 0.5
  elseif kind == "excavator" and st.blocked then s2, r, g, b = getText("IGUI_TW_ExcBlocked"), 1, 0.55, 0.4
  elseif kind == "excavator" then s2, r, g, b = getText(MC.mouseAim() and "IGUI_TW_ExcReadyMouse" or "IGUI_TW_ExcReadyKeys"), 0.65, 0.95, 0.65
  else s2, r, g, b = getText("IGUI_TW_PanelReady"), 0.65, 0.95, 0.65 end
  self:drawText(sp, 10, y + 68, 0.8, 0.85, 0.9, 1, FONT)
  self:drawText(s2, 10, y + 85, r, g, b, 1, FONT)
  if P.help then
    self:drawRect(6, self.helpY - 2, self.width - 12, 1, 0.6, 0.78, 0.68, 0.45)
    for i, line in ipairs(self.helpLines or {}) do
      self:drawText(line, 10, self.helpY + 2 + (i - 1) * 15, 0.85, 0.82, 0.7, 1, FONT)
    end
  end
end

-- tus yakalama: paneldeki bir tusun dugmesine tiklaninca bir sonraki tus atanir (Esc vazgecer)
Events.OnKeyPressed.Add(function(key)
  if P.waiting then
    local id = P.waiting
    P.waiting = nil
    -- atanan tus hemen makineyi oynatmasin (basili kaldigi surece de)
    TW.keyMute = getTimestampMs() + 600
    if key == Keyboard.KEY_ESCAPE then return end
    local o = MC.opt(id)
    if o then o:setValue(key); save() end
    if P.win then P.win.clashT = nil end
    return
  end
  if key == MC.panelKey() and MC.driving and P.KINDS[M.kind(MC.driving) or ""] then
    P.closed = not P.closed
  end
end)

-- 31 Eki: panel konumu + kilavuz acik mi oturumlar arasi (Zomboid/Lua/TilterWreck_panel.ini; vanilla CheatPanel.ini gibi)
P.FILE = "TilterWreck_panel.ini"
function P.loadPrefs()
  local r = getFileReader and getFileReader(P.FILE, false)
  if not r then return end
  local line = r:readLine()
  r:close()
  local x, y, h = string.match(line or "", "^(%-?%d+),(%-?%d+),(%d)")
  if x then
    P.pos = { tonumber(x), tonumber(y) }
    P.help = h == "1"
  end
  P.saved = line
end
function P.savePrefs()
  if not P.pos or not getFileWriter then return end
  local line = math.floor(P.pos[1]) .. "," .. math.floor(P.pos[2]) .. "," .. (P.help and "1" or "0")
  if line == P.saved then return end
  local w = getFileWriter(P.FILE, true, false)
  if not w then return end
  w:write(line)
  w:close()
  P.saved = line
end
pcall(P.loadPrefs)

-- goster / gizle: is makinesi surulurken (panel kapatilmadiysa); makine turu degisince panel yeniden kurulur
local was = nil
Events.OnTick.Add(function()
  local veh = MC.driving
  local kind = veh and M.kind(veh) or nil
  if not P.KINDS[kind or ""] then kind = nil end
  if kind ~= was then
    -- yeni binis: Mod Ayarlari'ndaki "kendiliginden ac" secimi
    if kind then P.closed = not autoShow() end
    was = kind
  end
  if P.win and P.win.kind ~= kind and kind then
    P.pos = { P.win:getX(), P.win:getY() }
    P.win:removeFromUIManager()
    P.win = nil
  end
  local show = kind ~= nil and not P.closed
  if show and not P.win then
    local pos = P.pos or { 20, getCore():getScreenHeight() - 460 }
    local w = Win:new(pos[1], pos[2], kind)
    w:initialise()
    w:instantiate()
    w:addToUIManager()
    P.win = w
  end
  -- tus beklenirken makine tuslari susar (yeni tus basilinca oynamasin)
  if P.waiting then TW.keyMute = getTimestampMs() + 600 end
  -- ekran cozunurlugu degisince (ya da eski konum) panel ekran disinda kalmasin
  if P.win and show then
    local sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight()
    local x = math.max(0, math.min(P.win:getX(), sw - P.win:getWidth()))
    local y = math.max(0, math.min(P.win:getY(), sh - math.min(P.win:getHeight(), sh)))
    if x ~= P.win:getX() or y ~= P.win:getY() then P.win:setX(x); P.win:setY(y) end
  end
  -- konum degisti mi (surukle-tasi), en sik 2 sn de bir yazilir
  if P.win and show then
    local x, y = P.win:getX(), P.win:getY()
    if not P.pos or P.pos[1] ~= x or P.pos[2] ~= y then P.pos = { x, y } end
    local now = getTimestampMs()
    if now >= (P.saveT or 0) then P.saveT = now + 2000; pcall(P.savePrefs) end
  end
  if P.win and P.win:isVisible() ~= show then
    P.win:setVisible(show)
    if not show then P.waiting = nil end
  end
end)

return P
