-- v0.10.100: messages over the survivor that the original files send in English only (the server sends the
-- English text): each client shows them in its own language. Unknown text is shown as it came.
local S={}
S.KEYS={
 ["You obtained an Evil Soul."]="Say_EvilSoul",
 ["You obtained an Evil Sacrifice."]="Say_EvilSacrifice",
 ["You obtained an Evil Soul. Lucky day."]="Say_EvilSoulLucky",
 ["You obtained an Evil Sacrifice. Lucky day."]="Say_EvilSacrificeLucky",
 ["Someone has obtained an Evil Sacrifice."]="Say_EvilSacrificeAll",
 ["You obtained a Memory Stone."]="Say_MemoryStone",
 ["!Memory Stone found.!"]="Say_MemoryFound",
 ["!! Rare Memory Stone !!"]="Say_MemoryRare",
 ["!!! Legendary Memory Stone !!!"]="Say_MemoryLegendary",
 ["Someone has obtained a Legendary Memory Stone."]="Say_MemoryLegendaryAll",
 ["Memory Saved"]="Say_MemorySaved",
 ["Memory Restored"]="Say_MemoryRestored",
 ["No memories stored"]="Say_MemoryNone",
 ["You can't restore memories at this level."]="Say_MemoryLevel",
 ["No Skill Reset Points."]="ResetNone",
}
local function text(key) local k='UI_PRPGE_'..key;local v=getText and getText(k);if v and v~=k then return (v:gsub('%%%%','%%')) end end
function S.T(s)
 if type(s)~='string' then return s end
 local key=S.KEYS[s];if key then return text(key) or s end
 local lv=s:match('^Level up! Now level (%d+)!')
 if lv then local v=text('Say_LevelUp');if v then local ok,out=pcall(string.format,v,tonumber(lv));if ok then return out end end end
 return s
end
PRPGE_SayText=S
return S
