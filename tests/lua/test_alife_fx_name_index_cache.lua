-- Regression tests for ALifeChatPlus portrait-name lookup caching.
-- Run from repository root: lua5.1 tests/lua/test_alife_fx_name_index_cache.lua

local clock = 1000
getTimestampMs = function() return clock end

local builds = 0
local currentIndex = {
    parts = {
        alice = { full = "Alice Smith" },
        bob = { first = "Bob", last = "Jones" },
    },
}
ALifeLLMTalk = {
    settings = {},
    fileKeys = {},
    settingRows = {},
    buildNameIndex = function()
        builds = builds + 1
        return currentIndex
    end,
}
ALifeFx = nil
Events = { OnGameStart = { Add = function() end } }

local originalRequire = require
require = function() return true end
local ok, err = pcall(dofile, "patches/ALifeChatPlus/ALifeFx.lua")
require = originalRequire
if not ok then error(err) end

local function assertEqual(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
end

-- The first lookup builds the index; same-text and different-text lookups in
-- the cache window reuse it rather than rebuilding the full NPC name index.
assertEqual(ALifeFx.uidIn("Letter for Alice Smith"), "alice", "first name match")
assertEqual(builds, 1, "first index build")
assertEqual(ALifeFx.uidIn("Letter for Alice Smith"), "alice", "same-text cached match")
assertEqual(ALifeFx.uidIn("Letter for Bob Jones"), "bob", "different-text cached index")
assertEqual(builds, 1, "index reused inside TTL")

-- Expiry refreshes the index, so roster/name changes are visible promptly.
clock = clock + ALifeFx.nameIndexCacheMs + 1
currentIndex = { parts = { carol = { full = "Carol White" } } }
assertEqual(ALifeFx.uidIn("Letter for Carol White"), "carol", "refreshed name match")
assertEqual(builds, 2, "index rebuilt after TTL")

-- Explicit invalidation discards both the index and exact-text result cache.
ALifeFx.invalidateUidCache()
currentIndex = { parts = { alice = { full = "Alice Smith" }, carol = { full = "Carol White" } } }
assertEqual(ALifeFx.uidIn("Letter for Alice Smith"), "alice", "match after invalidation")
assertEqual(builds, 3, "index rebuilt after invalidation")

-- Ambiguous names must remain unresolved; cache must preserve the safe result.
clock = clock + ALifeFx.nameIndexCacheMs + 1
currentIndex = { parts = {
    alice = { full = "Alex Smith" },
    alex = { full = "Alex Smith" },
} }
assertEqual(ALifeFx.uidIn("Alex Smith is here"), nil, "ambiguous name")
assertEqual(ALifeFx.uidIn("Alex Smith is here"), nil, "cached ambiguous name")

print("ALifeFx name-index cache tests passed; index builds=" .. tostring(builds))
