-- Collapse - damperli kamyon geometrisi (tools/dumptruck.js uretir, elle degistirme). Dunya birimi, fizik yerel eksen.
-- bed = { yari genislik, 0, z0, z1, taban y }; hinge: kasa mentesesi; rear: arka tampon z
TilterWreck = TilterWreck or {}
TilterWreck.TruckData = {
  F = 1.82,
  ground = -0.9,
  hinge = { 0, 0.35, -3.55 },
  bed = { 1.2, 0, -3.7, 1.35, 0.5 },
  rear = -3.9,
  tiltMax = 52,
  loads = 6,
}
return TilterWreck.TruckData
