-- Collapse - uzun bomlu yikim ekskavatoru geometrisi (tools/highreach.js uretir, elle degistirme). Dunya birimi, fizik yerel eksen
-- (+X sol, +Y yukari, +Z ileri). F: arac model olcegi (betik offset = fizik yerel / F). Acilar derece.
TilterWreck = TilterWreck or {}
TilterWreck.HighReachData = {
  F = 1.82,
  ground = -1,
  slew = { 0, -0.05, 0 },
  foot = { -0.85, 0.55, 0.78 },
  boomLen = 8.5,
  stickLen = 5.5,
  boomMin = -10, boomMax = 85,
  relMin = -150, relMax = -10,
  reach = 15,
  models = { Breaker = true, Shear = true, Grapple = true, GrappleLoad = true },
  tools = {
    breaker = { model = "Breaker", len = 1.5, delta = 0 },
    shear = { model = "Shear", len = 1.35, delta = 0 },
    grapple = { model = "Grapple", len = 1.45, delta = 0 },
  },
}
return TilterWreck.HighReachData
