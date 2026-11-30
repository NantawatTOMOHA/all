ProjectALife = ProjectALife or {}

local Limits = {
    maxSide = 80,
    maxFloors = 4,
    minZ = -32,
    maxZ = 31,
    maxRows = 60000,
    maxLines = 70000,
    maxLineBytes = 4000,
    maxBytes = 3000000,
    chunkLines = 40,
    chunkBytes = 8000,
    maxCoord = 200000,
    maxOffset = 16,
    maxBlueprints = 6,
    journalStamps = 12,
    journalEntries = 120000,
}
ProjectALife.BuilderLimits = Limits

return Limits
