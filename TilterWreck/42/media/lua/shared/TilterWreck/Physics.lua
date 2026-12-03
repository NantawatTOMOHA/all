-- Collapse (TilterWreck) - kati cisim fizigi (saf Lua, oyuna bagimsiz; oyun dunyasi "world" arayuzunden sorulur).
--
-- Her parca bir prizma: kose noktalari (cokgen x iki yuz) ile carpisir -> zemine kosesiyle carpan parca devrilir,
-- yuvarlanir, kayar. Sirali darbe yontemi: temas listesi -> 6 hiz iterasyonu (normal + Coulomb surtunme) -> tek konum
-- duzeltmesi; sekme yalniz gercek carpmada (dinlenen parca titremez). Parca - parca: kure yaklasimi.
-- Arac: hareketli yonlu kutu (iter, hizini aktarir).
-- PERFORMANS (Kahlua yorumlanan VM): sicak yollar SKALER matematik - adim basina tablo uretilmez; havadaki parca
-- (zeminden ve kare kenarindan uzak) temas aramaz. Temas basina Jacobian on hesabi (etkin kutleler + birim darbenin
-- acisal tepkisi Iw (r x n)) -> cozucu iterasyonu satir ici, yalniz toplama; kose dongusu once dikey bileseni hesaplar
-- (havadaki kose atlanir); zemin / tavan sorgusu adimlar arasi onbellekte (dunya degisince / 1 sn'de bir yenilenir);
-- genis faz izgarasi nesil damgasiyla yeniden kullanilir.
--
-- world arayuzu (model uzayi, metre):
--   world:floor(x, z, y)  -> (x, z) noktasinin altindaki en yuksek zemin yuksekligi
--   world:ceil(x, z, y)   -> ustteki tavan yuksekligi ya da nil
--   world:blockedX(tx, tz, dir, y) / world:blockedZ(...) -> kare kenari duvarla kapali mi
--   (tx = floor(x), tz = floor(-z) dunya karesi; dir = +1 / -1)
--   world:hitEdge(tx, tz, "X" | "Z", dir, y, hiz, kutle) -> (istege bagli) kapali kenara bu hizla carpan parca
--     kenari acti mi (pencere camini kirip gecer); true ise bu adimda temas yok, parca biraz yavaslar
require "TilterWreck/Core"

local TW = TilterWreck
local M = TW.Math
local P = {}
TW.Physics = P

local sqrt, floor, abs, min, max = math.sqrt, math.floor, math.abs, math.min, math.max
local LEVEL_H = TW.Data.LEVEL_H
local GRAVITY = 9.81
local REST = 0.22           -- sekme
local MU = 0.62             -- surtunme
local SLEEP_V2, SLEEP_W2, SLEEP_T = 0.01, 0.1, 0.4
local SLEEP_LATE = 3.0       -- bu yastan sonra 10 kat gevsek esik: yiginda titresen parca uyusun (kuyruk)
local BUSY_HARD = 140         -- ust sinir: bundan cok hareketlide yerdeki < 1.4 m/s govde 0.05 sn sakinlikte uyur
local BUSY_N = 100          -- uyku butcesi: bundan cok hareketli govde varken yerde yavaslamis (tembel) govde 0.1 sn sakinlikte uyur
local MAX_LIFE = 14.0
local SLOP = 0.004          -- bu kadar yakin kose temas sayilir (dinlenme kararliligi)
local BOUNCE_MIN = 0.6      -- bundan yavas yaklasma sekmez
local ITER = 4
local MAX_CONTACTS = 8       -- en derin 8 kose

local Sim = {}
Sim.__index = Sim

function P.new(world)
  local s = setmetatable({}, Sim)
  s.world = world
  s.bodies = {}
  s.obstacles = {}
  s.time = 0
  s.cacheT = 0
  s.gridKeys = 0
  s.onSleep = nil
  return s
end

local function setR(b)
  local q = b.q
  local w, x, y, z = q[1], q[2], q[3], q[4]
  local R = b.R
  R[1] = 1 - 2 * (y * y + z * z); R[2] = 2 * (x * y - w * z); R[3] = 2 * (x * z + w * y)
  R[4] = 2 * (x * y + w * z); R[5] = 1 - 2 * (x * x + z * z); R[6] = 2 * (y * z - w * x)
  R[7] = 2 * (x * z - w * y); R[8] = 2 * (y * z + w * x); R[9] = 1 - 2 * (x * x + y * y)
end

--- spec: { pts = {u1,v1,...} (yerel kose 2B), thick, mass, pos = {x,y,z} model, q = kuaterniyon, v, w, data = herhangi }
function Sim:add(spec)
  local pts, T = spec.pts, spec.thick or 0.12
  local verts, vf = {}, {}
  local minu, maxu, minv, maxv = 1e9, -1e9, 1e9, -1e9
  for i = 1, #pts, 2 do
    local u, v = pts[i], pts[i + 1]
    verts[#verts + 1] = { u, v, T * 0.5 }
    verts[#verts + 1] = { u, v, -T * 0.5 }
    -- duz dizi (u, v, t, ...): sicak kose dongusu tablo ici tablo okumaz
    vf[#vf + 1] = u; vf[#vf + 1] = v; vf[#vf + 1] = T * 0.5
    vf[#vf + 1] = u; vf[#vf + 1] = v; vf[#vf + 1] = -T * 0.5
    if u < minu then minu = u end; if u > maxu then maxu = u end
    if v < minv then minv = v end; if v > maxv then maxv = v end
  end
  local a, bb, c = maxu - minu, maxv - minv, T
  local m = spec.mass or 5
  local r = 0
  for _, p in ipairs(verts) do r = max(r, sqrt(p[1] * p[1] + p[2] * p[2] + p[3] * p[3])) end
  local pos, v, w = spec.pos, spec.v or { 0, 0, 0 }, spec.w or { 0, 0, 0 }
  local q = spec.q or { 1, 0, 0, 0 }
  local body = {
    verts = verts, vf = vf, m = m, im = 1 / m,
    -- kutu yaklasimi eylemsizlik (yerel eksenler)
    i1 = 12 / (m * (bb * bb + c * c)), i2 = 12 / (m * (a * a + c * c)), i3 = 12 / (m * (a * a + bb * bb)),
    p = { pos[1], pos[2], pos[3] }, q = { q[1], q[2], q[3], q[4] }, v = { v[1], v[2], v[3] }, w = { w[1], w[2], w[3] },
    R = { 1, 0, 0, 0, 1, 0, 0, 0, 1 },
    r = r, rs = max(0.05, r * 0.55), calm = 0, life = 0, asleep = false, data = spec.data,
    -- kademeli kopma: bu sureye kadar yerinde (sabit engel), sonra serbest
    pin = (spec.delay and spec.delay > 0) and (self.time + spec.delay) or nil,
  }
  setR(body)
  self.bodies[#self.bodies + 1] = body
  return body
end

function Sim:activeCount()
  local n = 0
  for _, b in ipairs(self.bodies) do if not b.asleep then n = n + 1 end end
  return n
end

local function floorAt(world, cache, x, z, y)
  local tx, tz = floor(x), floor(-z)
  local key = ((tx % 4096) * 4096 + (tz % 4096)) * 64 + floor(y / LEVEL_H + 0.2) % 64
  local fl = cache[key]
  if fl == nil then
    fl = world:floor(x, z, y) or -1e9
    cache[key] = fl
  end
  return fl
end

-- tavan: ayni anahtar uzayi, negatif (yok = false)
local function ceilAt(world, cache, x, z, y)
  local tx, tz = floor(x), floor(-z)
  local key = -1 - (((tx % 4096) * 4096 + (tz % 4096)) * 64 + floor(y / LEVEL_H + 0.12) % 64)
  local ce = cache[key]
  if ce == nil then
    ce = world:ceil(x, z, y) or false
    cache[key] = ce
  end
  return ce or nil
end

--- dunya degisti (duvar / zemin kalkti): zemin-tavan onbellegi bosalir
function Sim:invalidate() self.cache = nil end

--- temas listesi + hiz iterasyonlari + konum duzeltmesi. donus: temas var mi
-- temas c: 1-3 r, 4-6 n, 7 sekme hedefi, 8 normal etkin kutle^-1, 9-11 t1, 12 kt1, 13-15 t2, 16 kt2, 17-19 birikimler,
-- 20-22 Iw (r x n), 23-25 Iw (r x t1), 26-28 Iw (r x t2)
function Sim:solveWorld(b, cache)
  local world = self.world
  local p = b.p
  local px, py, pz = p[1], p[2], p[3]
  local r = b.r
  local ctx = floor(px)
  local ctz = floor(-pz)
  -- erken cikis: zeminden, tavandan ve kare kenarlarindan govde yaricapindan uzaksa temas olamaz
  local fl0 = floorAt(world, cache, px, pz, py)
  local fx, fz = px - ctx, -pz - ctz
  local nearEdge = fx < r or fx > 1 - r or fz < r or fz > 1 - r
  -- tavan yalniz govde ust katin tabanina yetisebiliyorsa sorulur
  local ce0 = nil
  if world.ceil and py + r > (floor(py / LEVEL_H + 0.12) + 1) * LEVEL_H - 0.05 then ce0 = ceilAt(world, cache, px, pz, py) end
  if py - r > fl0 + SLOP and not nearEdge and not (ce0 and py + r > ce0) then return false end
  local R = b.R
  local R1, R2, R3, R4, R5, R6, R7, R8, R9 = R[1], R[2], R[3], R[4], R[5], R[6], R[7], R[8], R[9]
  local cs, n = b.cs, 0
  if not cs then cs = {}; b.cs = cs end
  local maxUp, maxDown, pushX, pushZ = 0, 0, 0, 0
  local askX, openX, askZ, openZ = nil, nil, nil, nil
  local vf = b.vf
  for i = 1, #vf, 3 do
    local u, v, t = vf[i], vf[i + 1], vf[i + 2]
    local ry = R4 * u + R5 * v + R6 * t
    local wy = py + ry
    -- dikey on eleme: kenardan, zeminden ve tavandan uzak kose temas uretmez (x / z hic hesaplanmaz); kenara
    -- yakin govdede de yalniz komsu kareye tasan kose zemin / duvar sorar, kendi karesindeki havadaki kose atlanir
    local low = wy - fl0 < SLOP or (ce0 and wy > ce0)
    local rx, rz, wx, wz, tx, tz
    local other = false
    if nearEdge or low then
      rx = R1 * u + R2 * v + R3 * t
      rz = R7 * u + R8 * v + R9 * t
      wx, wz = px + rx, pz + rz
      if nearEdge then
        tx, tz = floor(wx), floor(-wz)
        other = tx ~= ctx or tz ~= ctz
      end
    end
    if low or other then
      local fl = other and floorAt(world, cache, wx, wz, py) or fl0
      local d = fl - wy
      if d > -SLOP then
        n = n + 1; cs[n] = cs[n] or {}
        local c = cs[n]; c[1], c[2], c[3], c[4], c[5], c[6], c[9] = rx, ry, rz, 0, 1, 0, d
        if d > maxUp then maxUp = d end
      end
      if ce0 and wy > ce0 then
        n = n + 1; cs[n] = cs[n] or {}
        local c = cs[n]; c[1], c[2], c[3], c[4], c[5], c[6], c[9] = rx, ry, rz, 0, -1, 0, wy - ce0
        if wy - ce0 > maxDown then maxDown = wy - ce0 end
      end
      if other then
        if tx ~= ctx then
          local dir = tx > ctx and 1 or -1
          local blk = world:blockedX(ctx, ctz, dir, py)
          if blk and world.hitEdge and askX ~= dir then
            askX = dir
            local sp = b.v[1] * dir
            if sp > 2.5 and world:hitEdge(ctx, ctz, "X", dir, py, sp, b.m) then
              openX = dir
              b.v[1], b.v[2], b.v[3] = b.v[1] * 0.8, b.v[2] * 0.8, b.v[3] * 0.8
            end
          end
          if blk and openX ~= dir then
            local pen = (wx - (dir > 0 and (ctx + 1) or ctx)) * dir
            if pen > -SLOP then
              n = n + 1; cs[n] = cs[n] or {}
              local c = cs[n]; c[1], c[2], c[3], c[4], c[5], c[6], c[9] = rx, ry, rz, -dir, 0, 0, pen
              if pen > abs(pushX) then pushX = -dir * pen end
            end
          end
        end
        if tz ~= ctz then
          local dir = tz > ctz and 1 or -1       -- dunya y yonu; dunya +y = model -Z
          local blk = world:blockedZ(ctx, ctz, dir, py)
          if blk and world.hitEdge and askZ ~= dir then
            askZ = dir
            local sp = -b.v[3] * dir
            if sp > 2.5 and world:hitEdge(ctx, ctz, "Z", dir, py, sp, b.m) then
              openZ = dir
              b.v[1], b.v[2], b.v[3] = b.v[1] * 0.8, b.v[2] * 0.8, b.v[3] * 0.8
            end
          end
          if blk and openZ ~= dir then
            local pen = (-wz - (dir > 0 and (ctz + 1) or ctz)) * dir
            if pen > -SLOP then
              n = n + 1; cs[n] = cs[n] or {}
              local c = cs[n]; c[1], c[2], c[3], c[4], c[5], c[6], c[9] = rx, ry, rz, 0, 0, dir, pen
              if pen > abs(pushZ) then pushZ = dir * pen end
            end
          end
        end
      end
    end
  end
  if n == 0 then return false end
  -- en derin MAX_CONTACTS kose (secmeli siralama, n kucuk)
  if n > MAX_CONTACTS then
    for i = 1, MAX_CONTACTS do
      local bi = i
      for j = i + 1, n do if cs[j][9] > cs[bi][9] then bi = j end end
      cs[i], cs[bi] = cs[bi], cs[i]
    end
    n = MAX_CONTACTS
  end
  -- dunya cercevesi ters eylemsizlik Iw = R diag(i) R^T (simetrik; R adim boyunca sabit)
  local i1, i2, i3 = b.i1, b.i2, b.i3
  local I11 = R1 * R1 * i1 + R2 * R2 * i2 + R3 * R3 * i3
  local I12 = R1 * R4 * i1 + R2 * R5 * i2 + R3 * R6 * i3
  local I13 = R1 * R7 * i1 + R2 * R8 * i2 + R3 * R9 * i3
  local I22 = R4 * R4 * i1 + R5 * R5 * i2 + R6 * R6 * i3
  local I23 = R4 * R7 * i1 + R5 * R8 * i2 + R6 * R9 * i3
  local I33 = R7 * R7 * i1 + R8 * R8 * i2 + R9 * R9 * i3
  local im = b.im
  -- sekme hedefi ilk yaklasma hizindan; Jacobian (etkin kutle + birim darbenin acisal tepkisi) temas basina bir kez
  local vv, ww = b.v, b.w
  local hit = 0
  for i = 1, n do
    local c = cs[i]
    local rx, ry, rz = c[1], c[2], c[3]
    local nx, ny, nz = c[4], c[5], c[6]
    local vn = (vv[1] + ww[2] * rz - ww[3] * ry) * nx + (vv[2] + ww[3] * rx - ww[1] * rz) * ny + (vv[3] + ww[1] * ry - ww[2] * rx) * nz
    if -vn > hit then hit = -vn end
    c[7] = vn < -BOUNCE_MIN and -REST * vn or 0
    -- teget eksenler: normal eksen hizali (zemin / tavan / duvar)
    local t1x, t1y, t1z, t2x, t2y, t2z
    if ny ~= 0 then t1x, t1y, t1z, t2x, t2y, t2z = 1, 0, 0, 0, 0, 1
    elseif nx ~= 0 then t1x, t1y, t1z, t2x, t2y, t2z = 0, 1, 0, 0, 0, 1
    else t1x, t1y, t1z, t2x, t2y, t2z = 1, 0, 0, 0, 1, 0 end
    -- k = im + (r x a) . Iw (r x a);  acisal tepki = Iw (r x a)
    if ny ~= 0 then
      -- zemin / tavan (en sik): r x n = (-rz ny, 0, rx ny), r x t1 = (0, rz, -ry), r x t2 = (ry, -rx, 0)
      local cx, cz = -rz * ny, rx * ny
      local ax, ay, az = I11 * cx + I13 * cz, I12 * cx + I23 * cz, I13 * cx + I33 * cz
      c[8] = 1 / (im + cx * ax + cz * az)
      c[20], c[21], c[22] = ax, ay, az
      ax, ay, az = I12 * rz - I13 * ry, I22 * rz - I23 * ry, I23 * rz - I33 * ry
      c[9], c[10], c[11], c[12] = 1, 0, 0, 1 / (im + rz * ay - ry * az)
      c[23], c[24], c[25] = ax, ay, az
      ax, ay, az = I11 * ry - I12 * rx, I12 * ry - I22 * rx, I13 * ry - I23 * rx
      c[13], c[14], c[15], c[16] = 0, 0, 1, 1 / (im + ry * ax - rx * ay)
      c[26], c[27], c[28] = ax, ay, az
    else
      local cx, cy, cz = ry * nz - rz * ny, rz * nx - rx * nz, rx * ny - ry * nx
      local ax, ay, az = I11 * cx + I12 * cy + I13 * cz, I12 * cx + I22 * cy + I23 * cz, I13 * cx + I23 * cy + I33 * cz
      c[8] = 1 / (im + cx * ax + cy * ay + cz * az)
      c[20], c[21], c[22] = ax, ay, az
      cx, cy, cz = ry * t1z - rz * t1y, rz * t1x - rx * t1z, rx * t1y - ry * t1x
      ax, ay, az = I11 * cx + I12 * cy + I13 * cz, I12 * cx + I22 * cy + I23 * cz, I13 * cx + I23 * cy + I33 * cz
      c[9], c[10], c[11], c[12] = t1x, t1y, t1z, 1 / (im + cx * ax + cy * ay + cz * az)
      c[23], c[24], c[25] = ax, ay, az
      cx, cy, cz = ry * t2z - rz * t2y, rz * t2x - rx * t2z, rx * t2y - ry * t2x
      ax, ay, az = I11 * cx + I12 * cy + I13 * cz, I12 * cx + I22 * cy + I23 * cz, I13 * cx + I23 * cy + I33 * cz
      c[13], c[14], c[15], c[16] = t2x, t2y, t2z, 1 / (im + cx * ax + cy * ay + cz * az)
      c[26], c[27], c[28] = ax, ay, az
    end
    c[17], c[18], c[19] = 0, 0, 0
  end
  -- birikimli sirali darbe (Catto), satir ici: normal birikimi >= 0, surtunme |Pt| <= MU * Pn (kutu yaklasimi)
  local v1, v2, v3, w1, w2, w3 = vv[1], vv[2], vv[3], ww[1], ww[2], ww[3]
  -- yerde yavaslamis govde (onceki adimda tembel) kucuk darbelerle 2 iterasyonda yakinsar
  for _ = 1, b.lazy and 2 or ITER do
    for i = 1, n do
      local c = cs[i]
      local rx, ry, rz = c[1], c[2], c[3]
      local vx = v1 + w2 * rz - w3 * ry
      local vy = v2 + w3 * rx - w1 * rz
      local vz = v3 + w1 * ry - w2 * rx
      local nx, ny, nz = c[4], c[5], c[6]
      local pn = c[17]
      local npn = pn + (c[7] - (vx * nx + vy * ny + vz * nz)) * c[8]
      if npn < 0 then npn = 0 end
      local dn = npn - pn
      c[17] = npn
      local lim = MU * npn
      local t1x, t1y, t1z, t2x, t2y, t2z = c[9], c[10], c[11], c[13], c[14], c[15]
      local p1 = c[18]
      local np1 = p1 - (vx * t1x + vy * t1y + vz * t1z) * c[12]
      if np1 > lim then np1 = lim elseif np1 < -lim then np1 = -lim end
      local d1 = np1 - p1
      c[18] = np1
      local p2 = c[19]
      local np2 = p2 - (vx * t2x + vy * t2y + vz * t2z) * c[16]
      if np2 > lim then np2 = lim elseif np2 < -lim then np2 = -lim end
      local d2 = np2 - p2
      c[19] = np2
      if dn ~= 0 or d1 ~= 0 or d2 ~= 0 then
        v1 = v1 + (nx * dn + t1x * d1 + t2x * d2) * im
        v2 = v2 + (ny * dn + t1y * d1 + t2y * d2) * im
        v3 = v3 + (nz * dn + t1z * d1 + t2z * d2) * im
        w1 = w1 + c[20] * dn + c[23] * d1 + c[26] * d2
        w2 = w2 + c[21] * dn + c[24] * d1 + c[27] * d2
        w3 = w3 + c[22] * dn + c[25] * d1 + c[28] * d2
      end
    end
  end
  vv[1], vv[2], vv[3], ww[1], ww[2], ww[3] = v1, v2, v3, w1, w2, w3
  if hit > (b.impact or 0) then b.impact = hit end     -- bu adimin en sert carpmasi (istemci ses calar)
  if maxUp > 0 then p[2] = p[2] + maxUp * 0.8 end
  if maxDown > 0 then p[2] = p[2] - maxDown * 0.8 end
  if pushX ~= 0 then p[1] = p[1] + pushX * 0.8 end
  if pushZ ~= 0 then p[3] = p[3] + pushZ * 0.8 end
  return true
end

-- PZ Kahlua'da math.random yok (MathLib); ZombRand de test kosumunda yok -> kendi LCG'miz
local seed = 12345
local function rnd()
  seed = (seed * 16807) % 2147483647
  return seed / 2147483647
end

local function wake(b) b.asleep = false; b.calm = 0; b.life = MAX_LIFE * 0.5 end

function Sim:solvePairs()
  local bs = self.bodies
  -- 2B izgara (0.5 m): yalniz en az biri uyanik ciftler. Hucre tablolari adimlar arasi yeniden kullanilir
  -- (gen = bu adimin damgasi, [0] = doluluk); anahtar sayisi buyurse izgara sifirlanir.
  -- Dizi yapisi (SoA): konum + yaricap duz dizilerde -> uzaklik reddi govde tablosu okumaz (ciftlerin cogu uzak).
  local grid = self.grid
  if not grid or self.gridKeys > 4000 then grid = {}; self.grid = grid; self.gridKeys = 0 end
  local gen = (self.gridGen or 0) + 1
  self.gridGen = gen
  local X, Y, Z, RS = self.sx, self.sy, self.sz, self.srs
  if not X then X, Y, Z, RS = {}, {}, {}, {}; self.sx, self.sy, self.sz, self.srs = X, Y, Z, RS end
  local nb = #bs
  for i = 1, nb do
    local b = bs[i]
    local p = b.p
    local x, z = p[1], p[3]
    X[i], Y[i], Z[i], RS[i] = x, p[2], z, b.rs
    local k = floor(x * 2) * 100003 + floor(z * 2)
    local cell = grid[k]
    if not cell then cell = { gen = gen, [0] = 0 }; grid[k] = cell; self.gridKeys = self.gridKeys + 1 end
    if cell.gen ~= gen then cell.gen = gen; cell[0] = 0 end
    local c0 = cell[0] + 1
    cell[0] = c0
    cell[c0] = i
  end
  for i = 1, nb do
    local a = bs[i]
    -- tembel govde (yerde, < 0.5 m/s) komsu aramaz: yavas yer ciftleri zaten itismez; hizli / havadaki komsu
    -- onu kendi aramasinda bulur (asagida b.lazy kabul edilir)
    if not a.asleep and not a.pin and not a.lazy then
      local ax, ay, az, ars = X[i], Y[i], Z[i], RS[i]
      local gx, gz = floor(ax * 2), floor(az * 2)
      for dx = -1, 1 do
        for dz = -1, 1 do
          local cell = grid[(gx + dx) * 100003 + (gz + dz)]
          if cell and cell.gen == gen then
            for ci = 1, cell[0] do
              local j = cell[ci]
              local ddx, ddy, ddz = X[j] - ax, Y[j] - ay, Z[j] - az
              local rr = ars + RS[j]
              local d2 = ddx * ddx + ddy * ddy + ddz * ddz
              if d2 < rr * rr and d2 > 1e-12 and j ~= i then
                local b = bs[j]
                if b.asleep or b.pin or b.lazy or j > i then
                  -- yerde yatan komsu levhalar birbirini itmez (kure yaklasimi yassi parcada titretir); yalniz
                  -- havadaki ya da hizli carpmalar
                  local av, bv = a.v, b.v
                  local rvx, rvy, rvz = bv[1] - av[1], bv[2] - av[2], bv[3] - av[3]
                  if not (rvx * rvx + rvy * rvy + rvz * rvz < 1.0 and a.gnd and (b.asleep or b.gnd)) then
                    -- canli konumlar (bu adimda onceki ciftler itmis olabilir)
                    local ap, bp = a.p, b.p
                    ddx, ddy, ddz = bp[1] - ap[1], bp[2] - ap[2], bp[3] - ap[3]
                    d2 = ddx * ddx + ddy * ddy + ddz * ddz
                    if d2 < rr * rr and d2 > 1e-12 then
                      local dist = sqrt(d2)
                      a.touch = true; b.touch = true
                      local nx, ny, nz = ddx / dist, ddy / dist, ddz / dist
                      local pen = rr - dist
                      local ima, imb = a.im, (b.asleep or b.pin) and 0 or b.im
                      local wa, wb = ima / (ima + imb), imb / (ima + imb)
                      ap[1], ap[2], ap[3] = ap[1] - nx * pen * wa, ap[2] - ny * pen * wa, ap[3] - nz * pen * wa
                      bp[1], bp[2], bp[3] = bp[1] + nx * pen * wb, bp[2] + ny * pen * wb, bp[3] + nz * pen * wb
                      local rv = (bv[1] - av[1]) * nx + (bv[2] - av[2]) * ny + (bv[3] - av[3]) * nz
                      if rv < 0 then
                        local jj = -1.2 * rv / (ima + imb)
                        av[1], av[2], av[3] = av[1] - nx * jj * ima, av[2] - ny * jj * ima, av[3] - nz * jj * ima
                        bv[1], bv[2], bv[3] = bv[1] + nx * jj * imb, bv[2] + ny * jj * imb, bv[3] + nz * jj * imb
                        -- buyuk carpma uyuyani uyandirir
                        if b.asleep and jj * ima > 0.8 then wake(b) end
                      end
                    end
                  end
                end
              end
            end
          end
        end
      end
    end
  end
end

-- obstacle: { c = model merkez, ax = sag birim (model), az = ileri birim (model), hx, hz, y0, y1, v = model hiz }
function Sim:solveObstacles(b)
  for _, o in ipairs(self.obstacles) do
    local p, c = b.p, o.c
    local dx, dy, dz = p[1] - c[1], p[2] - c[2], p[3] - c[3]
    if dy + b.rs > o.y0 and dy - b.rs < o.y1 then
      local ax, az = o.ax, o.az
      local lx = dx * ax[1] + dy * ax[2] + dz * ax[3]
      local lz = dx * az[1] + dy * az[2] + dz * az[3]
      local ex, ez = o.hx + b.rs, o.hz + b.rs
      if abs(lx) < ex and abs(lz) < ez then
        local penX, penZ = ex - abs(lx), ez - abs(lz)
        local nx, ny, nz, pen
        if penX < penZ then
          local s = lx >= 0 and 1 or -1
          nx, ny, nz, pen = ax[1] * s, ax[2] * s, ax[3] * s, penX
        else
          local s = lz >= 0 and 1 or -1
          nx, ny, nz, pen = az[1] * s, az[2] * s, az[3] * s, penZ
        end
        p[1], p[2], p[3] = p[1] + nx * pen, p[2] + ny * pen, p[3] + nz * pen
        local ov, bv = o.v, b.v
        local on = ov[1] * nx + ov[2] * ny + ov[3] * nz
        local bn = bv[1] * nx + bv[2] * ny + bv[3] * nz
        if bn < on * 1.05 then
          local dv = on * 1.05 - bn
          bv[1], bv[2], bv[3] = bv[1] + nx * dv, bv[2] + ny * dv + dv * 0.18, bv[3] + nz * dv
          -- aracin parcalara aktardigi momentum (istemci araci o kadar yavaslatir: moloz yiginina girmek)
          o.push = (o.push or 0) + b.m * dv
          o.hit = b
          -- dondurme: carpma kenara isabet eder
          local w = b.w
          w[1] = w[1] + (rnd() - 0.5) * dv * 3
          w[2] = w[2] + (rnd() - 0.5) * dv * 2
          w[3] = w[3] + (rnd() - 0.5) * dv * 3
        end
        if b.asleep then wake(b) end
        -- kademeli kopmayi bekleyen (asili) parcaya arac degdi: hemen serbest (yoksa arac etrafinda havada donar)
        b.pin = nil
      end
    end
  end
end

local function integrate(b, dt)
  local q, w = b.q, b.w
  local wx, wy, wz = w[1] * dt * 0.5, w[2] * dt * 0.5, w[3] * dt * 0.5
  local qw, qx, qy, qz = q[1], q[2], q[3], q[4]
  qw, qx, qy, qz = qw - wx * qx - wy * qy - wz * qz, qx + wx * qw + wy * qz - wz * qy,
    qy - wx * qz + wy * qw + wz * qx, qz + wx * qy - wy * qx + wz * qw
  local l = sqrt(qw * qw + qx * qx + qy * qy + qz * qz)
  if l < 1e-9 then qw, qx, qy, qz, l = 1, 0, 0, 0, 1 end
  q[1], q[2], q[3], q[4] = qw / l, qx / l, qy / l, qz / l
  setR(b)
end

function Sim:step(dt)
  self.time = self.time + dt
  -- zemin / tavan onbellegi adimlar arasi; dunyanin disaridan degisimi (oyuncu insa eder) icin 1 sn'de bir yenilenir
  local cache = self.cache
  if not cache or self.time - self.cacheT > 1.0 then cache = {}; self.cache = cache; self.cacheT = self.time end
  local bodies = self.bodies
  local damp, wd = 1 - 0.02 * dt, 1 - 0.15 * dt
  local busy = (self.nAct or 0) > BUSY_N
  local hard = (self.nAct or 0) > BUSY_HARD
  local nAct = 0
  for _, b in ipairs(bodies) do
    if b.pin and self.time >= b.pin then b.pin = nil end
    if not b.asleep and not b.pin then
      b.life = b.life + dt
      local v, w = b.v, b.w
      v[2] = v[2] - GRAVITY * dt
      v[1], v[2], v[3] = v[1] * damp, v[2] * damp, v[3] * damp
      w[1], w[2], w[3] = w[1] * wd, w[2] * wd, w[3] * wd
    end
  end
  if #self.obstacles > 0 then for _, b in ipairs(bodies) do self:solveObstacles(b) end end
  for _, b in ipairs(bodies) do
    b.gnd = not b.asleep and not b.pin and self:solveWorld(b, cache)
    local v = b.v
    b.lazy = b.gnd and v[1] * v[1] + v[2] * v[2] + v[3] * v[3] < 0.25
  end
  self:solvePairs()
  for _, b in ipairs(bodies) do
    if not b.asleep and not b.pin then
      local v, w, p = b.v, b.w, b.p
      -- yuvarlanma direnci: yere / baska parcaya degen levha kenari ustunde tekerlek gibi donmesin
      local contactNow = b.gnd or b.touch
      b.touch = false
      local w2 = w[1] * w[1] + w[2] * w[2] + w[3] * w[3]
      if contactNow then
        local rd = 1 - (w2 > 36 and 7 or 4) * dt
        w[1], w[2], w[3] = w[1] * rd, w[2] * rd, w[3] * rd
        w2 = w2 * rd * rd
      end
      p[1], p[2], p[3] = p[1] + v[1] * dt, p[2] + v[2] * dt, p[3] + v[3] * dt
      integrate(b, dt)
      local v2 = v[1] * v[1] + v[2] * v[2] + v[3] * v[3]
      -- temas bayragi yigin ustunde adim adim titreyebilir: son 0.25 sn icinde temas yeterli
      if contactNow then b.lastTouch = self.time end
      local resting = b.lastTouch and self.time - b.lastTouch < 0.25
      -- enerji olcusu ustel ortalamayla: dinlenen yiginda tek adimlik temas sicramasi uykuyu sifirlamasin
      local e = v2 + 0.2 * w2
      b.ema = (b.ema or e) * 0.85 + e * 0.15
      local lim = SLEEP_V2 + 0.2 * SLEEP_W2 * 0.5
      if b.life > SLEEP_LATE then lim = lim * 10 end
      if hard then lim = lim * 20 end
      if resting and b.ema < lim then b.calm = b.calm + dt else b.calm = 0 end
      if b.calm > SLEEP_T or (busy and b.lazy and b.calm > 0.1) or (hard and b.gnd and v2 < 2 and b.calm > 0.05) or b.life > MAX_LIFE or p[2] < -50 then
        b.asleep = true
        v[1], v[2], v[3] = 0, 0, 0
        w[1], w[2], w[3] = 0, 0, 0
        local cb = self.onSleep
        if cb then cb(b) end
      end
      b.moved = true
      if not b.asleep then nAct = nAct + 1 end
    end
  end
  self.nAct = nAct
end

--- dunyadaki konum + esya acilari: x, y, kat z, aX, aZ(dikey), aY
function P.pose(b)
  local x, y, z = M.toWorld(b.p)
  local a, bb, c = M.euler(b.R)
  return x, y, z, a, bb, c
end

return P
