-- Collapse - moloz konteyneri geometrisi (tools/skip.js uretir, elle degistirme). Dunya birimi, fizik yerel eksen.
-- bed = { yari genislik, 0, z0, z1, taban y } (ust kenar acikligi); rear: arka kapak z; cap: m3
TilterWreck = TilterWreck or {}
TilterWreck.SkipData = {
  F = 1.82,
  ground = -0.613,
  bed = { 1, 0, -1.8, 1.55, 0.12 },
  rear = -1.9,
  cap = 4,
  loads = 4,
}
return TilterWreck.SkipData
