-- Collapse - mobil kirici geometrisi (tools/crusher.js uretir, elle degistirme). Dunya birimi, fizik yerel eksen.
-- hopper: { yari genislik, ust kenar y, z0, z1, ust kenar y } (kamyon kasasi bed duzeniyle ayni), cap: huni m3,
-- rate: kirma m3 / sn, outCap: cikis bolmesi agirlik, fly: volan ekseni, pile: cikis yigini
TilterWreck = TilterWreck or {}
TilterWreck.CrusherData = {
  F = 1.82,
  ground = -1,
  hopper = { 1.2, 1.65, -3.5, -1.4, 1.65 },
  cap = 6,
  rate = 0.25,
  outCap = 160,
  fly = { 0, 0.95, -0.45 },
  head = { 0, 1.35, 5.9 },
  pile = { 0, -1, 6.4 },
}
return TilterWreck.CrusherData
