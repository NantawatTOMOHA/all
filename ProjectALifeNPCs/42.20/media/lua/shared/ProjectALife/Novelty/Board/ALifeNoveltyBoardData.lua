require "ProjectALife/Novelty/Core/ALifeNoveltyCore"

ProjectALife = ProjectALife or {}

ProjectALife.NoveltyData.board = {
    numbers = {
        placeTiles = 60,
        cap = 10,
        readTiles = 4,
        taskRows = 5,
        taskRadius = 250,
        rumorRows = 3,
        spotMin = 2,
        spotMax = 6,
    },
    item = "Base.Paperwork",
    itemName = "Notice board",
    text = {
        title = "Notice board",
        raidLive = "Raid on: {waves} waves left",
        raidLiveNoFaction = "Raid on, {waves} waves left",
        raidScouts = "Scouts about: someone is sizing you up",
        raidScoutsNoFaction = "Scouts about, somebody is being sized up",
        raidLast = "Last raid hit on day {day}",
        raidNone = "No raid on record",
        taskMan = "{name} holds a building",
        taskLookout = "{name} is on the lookout",
        taskOther = "{name} has a job going",
        lost = "{name} lost their {thing}, bring it back",
        noWork = "No work posted",
        noWord = "No word on the road",
        headRaid = "RAID WATCH",
        headWork = "WORK",
        headRequests = "REQUESTS",
        headWord = "WORD",
        close = "Close",
    },
}
