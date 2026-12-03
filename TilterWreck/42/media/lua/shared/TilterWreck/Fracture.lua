-- Collapse (TilterWreck) - bir duvar parcasini (1 kare kenari, 1 kat) kirilma parcalarina ayir: her parcanin
-- baslangic konumu (duvarin icinde, dokusu yerinde), kutlesi, darbe hizi ve donusu. Oyuna bagimsiz (saf Lua).
--
-- event: { x, y, z = kare, side = "N" | "W", sprite = ad, iu = darbe noktasi duvar boyunca 0..1, iv = yukseklik (m),
--          vel = darbe hizi (model uzayi, m/s), power = 0..1+ (enerji / dayaniklilik), seed }
require "TilterWreck/Core"

local TW = TilterWreck
local M = TW.Math
local D = TW.Data
local F = {}
TW.Fracture = F

local exp, sqrt, floor, min, max = math.exp, math.sqrt, math.floor, math.min, math.max

local function rnd(state)
  -- xorshift (deterministik: MP'de her istemci ayni tohumdan ayni dagilimi uretir)
  local s = state.s
  s = (s * 1103515245 + 12345) % 2147483648
  state.s = s
  return s / 2147483648
end

local QW = M.qaxis(0, 1, 0, math.pi / 2)    -- bati duvari: worldZRotation = 90

--- kirilma deseni KONUMDAN (tohumdan degil): oyun her (model, doku) cifti icin ayri bir model yukler (eszamansiz,
-- ModelManager.loadAdditionalModel - javap ItemModelRenderer.renderMain); yuklenene kadar parca HIC cizilmez.
-- Desen konumdan gelince istemci kirilmadan once ayni ciftleri on yukler (TW.Visual.warm); hizlar yine tohumdan.
-- key: 1 = kuzey, 2 = bati, 3 = mobilya, 4 = zemin
function F.patternAt(x, y, z, key, n)
  local st = { s = ((x or 0) * 92821 + (y or 0) * 68917 + (z or 0) * 7919 + key * 104729) % 2147483647 + 1 }
  rnd(st)
  return floor(rnd(st) * n) + 1
end
local function sideKey(side) return side == "N" and 1 or 2 end

-- ince desenler 1..FINE (20 hucre); kaba (LOD) FINE+1..#patterns (7 iri hucre). Duvar kaba ise ev.coarse.
local function fineN() return D.FINE or #D.patterns end
local function wallPattern(ev, coarse)
  local nf = fineN()
  if coarse and #D.patterns > nf then return nf + F.patternAt(ev.x, ev.y, ev.z, sideKey(ev.side), #D.patterns - nf) end
  return F.patternAt(ev.x, ev.y, ev.z, sideKey(ev.side), nf)
end
F.wallPattern = wallPattern

--- parca listesi: { item = "TilterWreck.TWF_d_h", face = doku sirasi, mass, pts, pos, q, v, w }
function F.pieces(ev)
  local info = TW.wallInfo(ev.sprite)
  if not info then return {} end
  local face = ev.side == "N" and info.faceN or info.faceW
  local mask = ev.side == "N" and info.maskN or info.maskW
  if face == nil then return {} end
  local mat = D.materials[info.mat] or D.materials.plaster
  local st = { s = (ev.seed or 1) % 2147483647 + 1 }
  rnd(st)
  local d = wallPattern(ev, ev.coarse)
  local cells = D.patterns[d]
  local LH, T = D.LEVEL_H, D.THICK
  local base = ev.z * LH
  local vel = ev.vel or { 0, 0, 0 }
  local speed = M.len(vel)
  local power = ev.power or 1
  local iu, iv = ev.iu or 0.5, ev.iv or 0.6
  -- duvarin normali (darbe yonunde): kuzey duvari dunya y boyunca -> model Z; bati duvari dunya x -> model X
  local nrm
  if ev.side == "N" then nrm = { 0, 0, vel[3] >= 0 and 1 or -1 } else nrm = { vel[1] >= 0 and 1 or -1, 0, 0 } end
  local out = {}
  for h, c in ipairs(cells) do
    if TW.cellAlive(mask, d, h) then
      local cu, cv = c[1], c[2]
      local pos, q
      if ev.side == "N" then
        pos = { ev.x + cu, base + cv, -ev.y }
        q = { 1, 0, 0, 0 }
      else
        pos = { ev.x, base + cv, -(ev.y + cu) }
        q = { QW[1], QW[2], QW[3], QW[4] }
      end
      local du, dv = cu - iu, (cv - iv) * 0.8
      local dist = sqrt(du * du + dv * dv)
      local k = exp(-dist / 0.55) * min(1.6, 0.55 + 0.45 * power)
      -- duvar boyunca / yukari dagilim (darbe noktasindan disari)
      local spread = speed * 0.3 * k
      local alongX, alongZ
      if ev.side == "N" then alongX, alongZ = 1, 0 else alongX, alongZ = 0, -1 end
      local su = dist > 1e-3 and du / dist or 0
      local sv = dist > 1e-3 and dv / dist or 0
      local f = (0.55 + 0.6 * rnd(st)) * k
      local v = {
        vel[1] * f + nrm[1] * speed * 0.12 * k + alongX * su * spread + (rnd(st) - 0.5) * 0.6,
        vel[2] * f + sv * spread + speed * 0.16 * k * rnd(st) + (rnd(st) - 0.3) * 0.5,
        vel[3] * f + nrm[3] * speed * 0.12 * k + alongZ * su * spread + (rnd(st) - 0.5) * 0.6,
      }
      local spin = (speed * 0.75 * k + 0.5) * (0.5 + rnd(st))
      -- darbeden uzak parca bir an asili kalir, sonra coker (darbe bolgesi hemen dagilir)
      local delay = dist > 0.45 and min(0.6, (dist - 0.45) * 0.4) * (0.6 + rnd(st) * 0.8) or 0
      local w = { (rnd(st) - 0.5) * spin, (rnd(st) - 0.5) * spin, (rnd(st) - 0.5) * spin }
      local pts = c[5]
      -- 9 Kas: kapi kanadi / cit ince levha - kutle (ve yigin hacmi) duvarin TW.THIN_SHARE kadari
      local mass = max(0.3, c[4] * T * mat.rho * TW.wallRubbleShare(info))
      out[#out + 1] = {
        item = "TilterWreck.TWF_" .. (d - 1) .. "_" .. (h - 1), face = face, mass = mass, pts = pts, thick = T,
        pos = pos, q = q, v = v, w = w, mat = info.mat, delay = delay,
        split = { kind = "F", pat = d, face = face, mat = info.mat, gen = 0, scale = 1 },
      }
    end
  end
  return out
end

local QF = M.qaxis(1, 0, 0, -math.pi / 2)   -- zemin: yerel Y (v) -> model -Z (dunya +y), kalinlik yukari

--- zemin karesi (x, y, z = zeminin kati) -> parcalar; ust yuz z * LEVEL_H'de, asagi dusmeye hazir
function F.floorPieces(ev)
  local info = TW.floorInfo(ev.sprite)
  if not info or not D.floorPatterns then return {} end
  local st = { s = (ev.seed or 1) % 2147483647 + 1 }
  rnd(st)
  local d = F.patternAt(ev.x, ev.y, ev.z, 4, #D.floorPatterns)
  local cells = D.floorPatterns[d]
  local T = D.FLOOR_THICK or 0.1
  local top = ev.z * D.LEVEL_H
  local mat = D.materials[info.mat] or D.materials.wood
  local out = {}
  -- butun cokme: buyuk bilesende kare basina parca seyrelir (ev.keep; en az 2 parca, gerisi tozda kaybolur)
  local keep = ev.keep or 1
  for h, c in ipairs(cells) do
    local cu, cv = c[1], c[2]
    if keep < 1 and #out >= 2 and rnd(st) > keep then
      -- atlanan hucre
    else
    -- ortadan coker: merkeze yakin parcalar once / hizli duser, kenardakiler yana devrilir
    local du, dv = cu - 0.5, cv - 0.5
    local v = { du * (0.6 + rnd(st)), -0.4 - rnd(st) * 0.8, -dv * (0.6 + rnd(st)) }
    local spin = 1.2 + rnd(st) * 2.5
    out[#out + 1] = {
      item = "TilterWreck.TWG_" .. (d - 1) .. "_" .. (h - 1), face = info.face, mass = max(0.3, c[4] * T * mat.rho),
      pts = c[5], thick = T, pos = { ev.x + cu, top - T * 0.5, -(ev.y + cv) }, q = { QF[1], QF[2], QF[3], QF[4] },
      v = v, w = { (rnd(st) - 0.5) * spin, (rnd(st) - 0.5) * spin, (rnd(st) - 0.5) * spin }, mat = info.mat, floor = true,
      split = { kind = "G", pat = d, face = info.face, mat = info.mat, gen = 0, scale = 1 },
    }
    end
  end
  return out
end

--- kopan parcalar: darbe noktasina en yakin hucrelerin kucultulmus (0.35-0.5) kopyalari, duvarin dokusuyla
function F.chips(ev)
  local info = TW.wallInfo(ev.sprite)
  if not info then return {} end
  local face = ev.side == "N" and info.faceN or info.faceW
  if face == nil then return {} end
  local mat = D.materials[info.mat] or D.materials.plaster
  local st = { s = (ev.seed or 1) % 2147483647 + 1 }
  rnd(st)
  local d = wallPattern(ev, false)
  local cells = D.patterns[d]
  local iu, iv = ev.iu or 0.5, ev.iv or 0.55
  local order = {}
  for h, c in ipairs(cells) do order[#order + 1] = { h = h, d = (c[1] - iu) ^ 2 + (c[2] - iv) ^ 2 } end
  table.sort(order, function(a, b) return a.d < b.d end)
  local vel = ev.vel or { ev.vx or 0, ev.vy or 0, ev.vz or 0 }
  local base = ev.z * D.LEVEL_H
  -- darbe yonunun TERSINE (darbe gelen tarafa) sekerler
  local nx, nz
  if ev.side == "N" then nx, nz = 0, (vel[3] >= 0 and -1 or 1) else nx, nz = (vel[1] >= 0 and -1 or 1), 0 end
  local out = {}
  for k = 1, math.min(ev.count or 2, #order) do
    local h = order[k].h
    local c = cells[h]
    local sc = 0.35 + rnd(st) * 0.15
    local pts = {}
    for i, v in ipairs(c[5]) do pts[i] = v * sc end
    local ou = iu + (c[1] - iu) * 0.5
    local ov = iv + (c[2] - iv) * 0.5
    local pos, q
    if ev.side == "N" then pos = { ev.x + ou, base + ov, -ev.y + nz * 0.09 }; q = { 1, 0, 0, 0 }
    else pos = { ev.x + nx * 0.09, base + ov, -(ev.y + ou) }; q = { QW[1], QW[2], QW[3], QW[4] } end
    local sp = 1.5 + rnd(st) * 2.5
    out[#out + 1] = {
      item = "TilterWreck.TWF_" .. (d - 1) .. "_" .. (h - 1), face = face, scale = sc, thick = D.THICK * sc,
      mass = max(0.05, c[4] * D.THICK * mat.rho * sc * sc * sc), pts = pts, pos = pos, q = q,
      v = { nx * sp + (rnd(st) - 0.5), 0.8 + rnd(st) * 1.5, nz * sp + (rnd(st) - 0.5) },
      w = { (rnd(st) - 0.5) * 12, (rnd(st) - 0.5) * 12, (rnd(st) - 0.5) * 12 }, mat = info.mat,
    }
  end
  return out
end

-- mobilya dayanimi (J): duvardan dayaniksiz olmali (alci duvar 8 kJ); arac enerjisinin %60'i (duvarla ayni pay)
local FURN_HP = { wood = 4000, fabric = 3000, metal = 9000, glass = 1500 }
F.FURN_HP = FURN_HP

--- mobilya parcalari: duvar hucrelerinin kucultulmus kopyalari, notr malzeme dokusu + mobilyanin ortalama rengi (ton)
function F.furniture(ev)
  -- veride olmayan nesne (merdiven, cihaz): olay kendi malzeme / rengini tasir (ev.info)
  local info = TW.furnInfo(ev.sprite) or ev.info
  if not info then return {} end
  local st = { s = (ev.seed or 1) % 2147483647 + 1 }
  rnd(st)
  local d = F.patternAt(ev.x, ev.y, ev.z, 3, fineN())
  local cells = D.patterns[d]
  local vel = ev.vel or { ev.vx or 0, ev.vy or 0, ev.vz or 0 }
  local base = ev.z * D.LEVEL_H
  local kind = (D.CHUNK_KINDS or {})[info.mat] or 0
  local rho = info.mat == "metal" and 1400 or (info.mat == "fabric" and 250 or 550)
  local n = ev.count or 9
  local out = {}
  for k = 1, n do
    local h = floor(rnd(st) * #cells) + 1
    local c = cells[h]
    local sc = 0.3 + rnd(st) * 0.25
    local pts = {}
    for i, v in ipairs(c[5]) do pts[i] = v * sc end
    local a = rnd(st) * math.pi * 2
    local q = M.qnorm({ rnd(st) - 0.5, rnd(st) - 0.5, rnd(st) - 0.5, rnd(st) - 0.5 })
    local f = 0.45 + rnd(st) * 0.55
    out[#out + 1] = {
      item = "TilterWreck.TWC_" .. (d - 1) .. "_" .. (h - 1), face = kind, scale = sc, thick = D.THICK * sc,
      mass = max(0.1, c[4] * D.THICK * rho * sc * sc * sc), pts = pts,
      pos = { ev.x + 0.5 + math.cos(a) * 0.25, base + 0.15 + rnd(st) * 0.6, -(ev.y + 0.5 + math.sin(a) * 0.25) }, q = q,
      v = { vel[1] * f + (rnd(st) - 0.5) * 1.5, 1 + rnd(st) * 2.2, vel[3] * f + (rnd(st) - 0.5) * 1.5 },
      w = { (rnd(st) - 0.5) * 14, (rnd(st) - 0.5) * 14, (rnd(st) - 0.5) * 14 },
      tint = { info.r, info.g, info.b }, mat = info.mat == "metal" and "metal" or "wood",
    }
  end
  return out
end

--- on yukleme: bu duvar (ev.sprite, ev.side) / mobilya (ev.furn) kirilinca kullanilacak (esya, doku) ciftleri -
-- desenin BUTUN hucreleri (parca, cip ve ikincil bolunme ayni desenin hucrelerini, ayni dokuyla kullanir)
function F.warmList(ev)
  local out = {}
  if ev.floorTile then
    local info = TW.floorInfo(ev.sprite)
    if not info or not D.floorPatterns then return out end
    local d = F.patternAt(ev.x, ev.y, ev.z, 4, #D.floorPatterns)
    for h = 1, #D.floorPatterns[d] do out[#out + 1] = { item = "TilterWreck.TWG_" .. (d - 1) .. "_" .. (h - 1), face = info.face } end
    return out
  end
  if ev.furn then
    local info = TW.furnInfo(ev.sprite)
    if not info then return out end
    local d = F.patternAt(ev.x, ev.y, ev.z, 3, fineN())
    local kind = (D.CHUNK_KINDS or {})[info.mat] or 0
    for h = 1, #D.patterns[d] do out[#out + 1] = { item = "TilterWreck.TWC_" .. (d - 1) .. "_" .. (h - 1), face = kind } end
    return out
  end
  local info = TW.wallInfo(ev.sprite)
  if not info then return out end
  local face = ev.side == "N" and info.faceN or info.faceW
  if face == nil then return out end
  -- ince + kaba (kirilma aninda hangisi secilecegi yuke bagli)
  for _, d in ipairs({ wallPattern(ev, false), wallPattern(ev, true) }) do
    for h = 1, #D.patterns[d] do out[#out + 1] = { item = "TilterWreck.TWF_" .. (d - 1) .. "_" .. (h - 1), face = face } end
    if d <= fineN() and #D.patterns <= fineN() then break end
  end
  return out
end

-- ikincil kirilma: yere / duvara bu hizdan (m/s, temas normali boyunca) sert carpan parca ikiye-uce bolunur.
-- Metal bukulur, bolunmez. Her kusak daha zor bolunur (kusak 2'de durur); kucuk parca bolunmez.
local BRITTLE = { glass = 3.2, plaster = 5.0, brick = 6.2, concrete = 7.5, wood = 9.5 }
local SPLIT_MIN_MASS = { glass = 0.35, plaster = 1.6, brick = 2.5, concrete = 3.0, wood = 3.0 }
F.BRITTLE = BRITTLE

--- s = parcanin bolunme kaydi (pieces / floorPieces / split ciktisi), hit = carpma hizi, m = kutle, fragility = sandbox
function F.shouldSplit(s, hit, m, fragility)
  if not s or not hit or (s.gen or 0) >= 2 or (s.scale or 1) < 0.3 then return false end
  local lim = BRITTLE[s.mat or "plaster"]
  if not lim then return false end
  lim = lim * (1 + 0.5 * (s.gen or 0)) / max(0.25, fragility or 1)
  return hit > lim and m > (SPLIT_MIN_MASS[s.mat] or 2)
end

--- govde b (fizik: p, R, v, w, m, r) carpmada bolunur -> 2-3 kucuk parca; ayni desenin hucreleri kucultulerek,
-- ayni dokuyla (UV = duvardaki konum, kucuk parca dokunun bir bolumunu tasir). Kutle korunur, parcalar
-- carpma noktasindan disari sekip savrulur.
function F.split(s, b, seed, hit)
  local pats = s.kind == "G" and D.floorPatterns or D.patterns
  local cells = pats and pats[s.pat]
  if not cells then return {} end
  local st = { s = (seed or 1) % 2147483647 + 1 }
  local prefix = s.kind == "G" and "TilterWreck.TWG_" or "TilterWreck.TWF_"
  local baseT = s.kind == "G" and (D.FLOOR_THICK or 0.1) or D.THICK
  local n = 2 + floor(rnd(st) * 2)
  local sc0 = s.scale or 1
  local R, p, v = b.R, b.p, b.v
  local kick = min(2.2, 0.5 + (hit or 4) * 0.18)
  local out = {}
  for k = 1, n do
    local h = floor(rnd(st) * #cells) + 1
    local c = cells[h]
    local sc = sc0 * (0.52 + rnd(st) * 0.14)
    local pts = {}
    for i, x in ipairs(c[5]) do pts[i] = x * sc end
    -- parcanin kendi duzleminde, esit acilarla dagilmis konumlar (yerel u, v eksenleri = R'nin 1. ve 2. sutunu)
    local a = (k + rnd(st) * 0.6) * (math.pi * 2 / n)
    local off = (b.r or 0.3) * 0.38
    local lu, lv = math.cos(a) * off, math.sin(a) * off
    local ox, oy, oz = R[1] * lu + R[2] * lv, R[4] * lu + R[5] * lv, R[7] * lu + R[8] * lv
    if oy < 0 then oy = -oy * 0.3 end          -- zemine gomulmesin: asagi bakan yarim yukari katlanir
    local ol = sqrt(ox * ox + oz * oz)
    local dx, dz = ol > 1e-4 and ox / ol or 0, ol > 1e-4 and oz / ol or 0
    local f = kick * (0.6 + rnd(st) * 0.8)
    out[#out + 1] = {
      item = prefix .. (s.pat - 1) .. "_" .. (h - 1), face = s.face, scale = sc, thick = baseT * sc,
      mass = max(0.1, b.m / n), pts = pts, pos = { p[1] + ox, p[2] + oy + 0.015, p[3] + oz },
      q = { b.q[1], b.q[2], b.q[3], b.q[4] },
      v = { v[1] * 0.45 + dx * f, max(0, v[2]) * 0.4 + 0.4 + rnd(st) * 0.9, v[3] * 0.45 + dz * f },
      w = { (rnd(st) - 0.5) * 9, (rnd(st) - 0.5) * 9, (rnd(st) - 0.5) * 9 }, mat = s.mat,
      split = { kind = s.kind, pat = s.pat, face = s.face, mat = s.mat, gen = (s.gen or 0) + 1, scale = sc },
    }
  end
  return out
end

--- cati karesi coker: kiremit / kaplama parcalari (notr kiremit dokusu + cati sprite'inin rengi), catinin egimi
-- boyunca dagilmis yukseklikten asagi duser. ev = { x, y, z (catinin kati), sprite, seed, count }
function F.roof(ev)
  local info = TW.roofInfo(ev.sprite)
  if not info then return {} end
  local st = { s = (ev.seed or 1) % 2147483647 + 1 }
  local d = floor(rnd(st) * fineN()) + 1
  local cells = D.patterns[d]
  local base = ev.z * D.LEVEL_H
  local kind = (D.CHUNK_KINDS or {}).shingle or 0
  local out = {}
  for k = 1, ev.count or 6 do
    local h = floor(rnd(st) * #cells) + 1
    local c = cells[h]
    local sc = 0.55 + rnd(st) * 0.3
    local pts = {}
    for i, v in ipairs(c[5]) do pts[i] = v * sc end
    -- egimli cati: parca kare icinde rastgele, yukseklik 0.1-1.2 m; levha yataya yakin (egim kadar egik)
    local tilt = (rnd(st) - 0.5) * 1.2
    local q = M.qmul(M.qaxis(1, 0, 0, -math.pi / 2 + tilt), M.qaxis(0, 0, 1, rnd(st) * math.pi * 2))
    out[#out + 1] = {
      item = "TilterWreck.TWC_" .. (d - 1) .. "_" .. (h - 1), face = kind, scale = sc, thick = D.THICK * sc,
      mass = max(0.3, c[4] * D.THICK * 700 * sc * sc * sc), pts = pts,
      pos = { ev.x + 0.15 + rnd(st) * 0.7, base + 0.1 + rnd(st) * 1.1, -(ev.y + 0.15 + rnd(st) * 0.7) }, q = q,
      v = { (rnd(st) - 0.5) * 1.2, -0.3 - rnd(st) * 0.8, (rnd(st) - 0.5) * 1.2 },
      w = { (rnd(st) - 0.5) * 4, (rnd(st) - 0.5) * 4, (rnd(st) - 0.5) * 4 },
      tint = { info.r, info.g, info.b }, mat = "wood", delay = rnd(st) * 0.25,
    }
  end
  return out
end

--- carpma enerjisi (J) ve duvar -> kirilir mi, kalan hiz orani
function F.resolve(info, energyJ)
  local mat = D.materials[info.mat] or D.materials.plaster
  local hp = mat.hp * 1000 * (TW.matStrength and TW.matStrength(info.mat) or 1)
  if info.fence then hp = hp * 0.3 end
  if info.window then hp = hp * 0.8 end
  if info.door then hp = hp * 0.7 end
  local power = energyJ / hp
  return power >= 1, power, hp
end

return F
