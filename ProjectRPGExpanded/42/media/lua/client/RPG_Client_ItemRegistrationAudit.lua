-- Build 42.21: log script-registration failures for newly added RPG artifacts.
-- Prints once after the game starts, without creating or granting items.
local required={
    'RPGSkillTree.LuckyChoker_Normal',
    'RPGSkillTree.LuckyChoker_Rare',
    'RPGSkillTree.LuckyChoker_Legendary',
    'RPGSkillTree.SkeletonKey_Normal',
    'RPGSkillTree.MythicElixir',
    'RPGSkillTree.HydrationBackpack_Mythic',
    'RPGSkillTree.ScoutArtifact_Mythic',
}
local function check()
    local mgr=ScriptManager and ScriptManager.instance
    if not mgr or not mgr.FindItem then
        print('[Project RPG][ItemAudit] ScriptManager not available; could not verify items.')
        return
    end
    local registered=0
    for _,ft in ipairs(required) do
        local ok,item=pcall(function() return mgr:FindItem(ft) end)
        if not ok or not item then
            print('[Project RPG][ItemAudit] MISSING item script: '..ft)
        else
            registered=registered+1
        end
    end
    print('[Project RPG][ItemAudit] Registered artifacts: '..registered..'/'..#required)
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(check) end
