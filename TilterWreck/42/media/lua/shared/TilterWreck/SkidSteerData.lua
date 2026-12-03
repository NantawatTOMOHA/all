-- Collapse - mini yukleyici geometrisi (tools/skidsteer.js uretir, elle degistirme). Dunya birimi, fizik yerel eksen.
-- armPivot: kol pivotu, armLen: kol boyu, lip: kepce agzi (kepce yerel, egim 0), lift: kol acisi siniri (derece)
TilterWreck = TilterWreck or {}
TilterWreck.SkidSteerData = {
  F = 1.82,
  ground = -0.7,
  armPivot = { 0, 0.95, -0.85 },
  armLen = 2.15,
  liftMin = -32, liftMax = 55,
  lip = { 0, -0.5, 0.6 },
  width = 1.7,
  cap = 0.6,
}
return TilterWreck.SkidSteerData
