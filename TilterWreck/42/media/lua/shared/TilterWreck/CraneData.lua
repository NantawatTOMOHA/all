-- Collapse - vinc geometrisi (tools/crane.js uretir, elle degistirme). Dunya birimi (kare / metre), fizik yerel eksen
-- (+X sol, +Y yukari, +Z ileri). F: arac model olcegi (betik offset = fizik yerel / F). tip: dinlenme pozunda bom basi
-- (yaw 0, bom acisi boomDeg); donen vincte Crane.lua TW.craneTip(yaw, luff).
TilterWreck = TilterWreck or {}
TilterWreck.CraneData = {
  F = 1.82,
  tip = { 0.0000, 9.0391, 4.8953 },
  slew = { 0, 0.05, 0 },
  foot = { 0, 0.95, 0.95 },
  boomLen = 9,
  boomDeg = 64, luffMin = 40, luffMax = 78,
  ground = -1,
  ballR = 0.5,
  swivel = 0.55,
  cables = { 1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5, 6, 6.5, 7, 7.5 },
  front = 2.300,
}
return TilterWreck.CraneData
