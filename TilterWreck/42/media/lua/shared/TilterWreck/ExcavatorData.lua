-- Collapse - ekskavator geometrisi (tools/excavator.js uretir, elle degistirme). Dunya birimi, fizik yerel eksen
-- (+X sol, +Y yukari, +Z ileri). F: arac model olcegi (betik offset = fizik yerel / F). Acilar derece.
TilterWreck = TilterWreck or {}
TilterWreck.ExcavatorData = {
  F = 1.82,
  ground = -1,
  slew = { 0, -0.05, 0 },
  foot = { -0.85, 0.55, 0.78 },
  boomLen = 5,
  stickLen = 2.55,
  boomMin = -25, boomMax = 72,
  relMin = -165, relMax = -22,
  tools = {
    bucket = { model = "Bucket", len = 1.2, delta = -45 },
    breaker = { model = "Breaker", len = 1.5, delta = 0 },
    shear = { model = "Shear", len = 1.35, delta = 0 },
    grapple = { model = "Grapple", len = 1.45, delta = 0 },
    crushbucket = { model = "CrushBucket", len = 1.3, delta = -30 },
  },
}
return TilterWreck.ExcavatorData
