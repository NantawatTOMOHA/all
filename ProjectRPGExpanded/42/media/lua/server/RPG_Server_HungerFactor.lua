-- B42.21 compatibility. The combined RPG_Server_ApplyFactors.lua now
-- handles this CharacterStat on MP; the SP client watcher handles SP.
-- Keep this filename for compatibility but DO NOT register a second
-- OnTick handler, which would apply the same multiplier twice.
return true
