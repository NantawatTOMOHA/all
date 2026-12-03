-- Collapse - lastikli yukleyici geometrisi (tools/loader.js uretir, elle degistirme). Dunya birimi, fizik yerel eksen.
-- armPivot: kol pivotu, armLen: kol boyu, lip: kepce agzi (kepce yerel, egim 0), lift: kol acisi siniri (derece)
TilterWreck = TilterWreck or {}
TilterWreck.LoaderData = {
  F = 1.82,
  ground = -1.25,
  armPivot = { 0, 0.75, 1.15 },
  armLen = 2.65,
  liftMin = -29, liftMax = 48,
  lip = { 0, -0.7, 0.95 },
  width = 2.7,
  cap = 2.5,
}
return TilterWreck.LoaderData
