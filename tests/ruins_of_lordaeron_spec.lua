-- Run from the repository root: luajit tests/ruins_of_lordaeron_spec.lua
-- QuestieDB 1.1.15 moved 13 Ruins of Lordaeron dungeon quests from the instance's area (16611, instance 2999) to
-- area 153, which is the outdoor Ruins of Lordaeron in Tirisfal Glades. The addon files only these exact records
-- back under the instance while they report 153, so the dungeon card keeps them without remapping other quests in
-- area 153 or overwriting a later upstream correction (#1107).
local harness = dofile("tests/harness.lua")
local checks = 0
local function equal(actual, expected, label)
	checks = checks + 1
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(label, tostring(expected), tostring(actual)), 2)
	end
end

local RUINS = {
	{ id = 92401, races = 8589934770, side = 2 },
	{ id = 92415, races = 4294967373, side = 1 },
	{ id = 92421, races = 8589934770, side = 2 },
	{ id = 92422, races = 8589934770, side = 2 },
	{ id = 95189, races = 4294967373, side = 1 },
	{ id = 95195, races = 4294967373, side = 1 },
	{ id = 95204, races = 8589934770, side = 2 },
	{ id = 95216, races = 8589934770, side = 2 },
	{ id = 95250, races = 4294967373, side = 1 },
	{ id = 97288, races = 8589934770, side = 2 },
	{ id = 97289, races = 8589934770, side = 2 },
	{ id = 97291, races = 8589934770, side = 2 },
	{ id = 97292, races = 8589934770, side = 2 },
}

local function Quest(races, zone)
	return {
		name = "Ruins quest",
		questLevel = 22,
		requiredLevel = 15,
		requiredRaces = races,
		requiredClasses = 0,
		zoneOrSort = zone,
		objectives = {},
	}
end

local function Load(quests)
	local fake = {
		quests = quests,
		npcs = {},
		objects = {},
		items = {},
		zones = { area = { [85] = 1420, [153] = 1420 }, instances = { [2999] = 16611 } },
	}
	return harness.load({ questiedb = fake })
end

-- The catalogue maps all 13 records from the pinned companion to instance 2999 and keeps their factions.
do
	local data = harness.data()
	for _, row in ipairs(RUINS) do
		local quest = data.quests[row.id]
		equal(quest ~= nil, true, ("released %d exists"):format(row.id))
		equal(quest and quest.dungeon, 2999, ("released %d is a Ruins of Lordaeron dungeon quest"):format(row.id))
		equal(quest and quest.side, row.side, ("released %d keeps its faction"):format(row.id))
	end
end

-- QuestieDB 1.1.15 misfiles the 13 as area 153; an outdoor quest there that is not one of them stays outdoors.
do
	local quests = { [900153] = Quest(0, 153) }
	for _, row in ipairs(RUINS) do
		quests[row.id] = Quest(row.races, 153)
	end
	local loaded = Load(quests)
	equal(#loaded.errors, 0, "misfiled: build errors\n" .. table.concat(loaded.errors, "\n"))
	for _, row in ipairs(RUINS) do
		local quest = loaded.ns.Data.quests[row.id]
		equal(quest and quest.dungeon, 2999, ("misfiled %d: Ruins of Lordaeron dungeon"):format(row.id))
		equal(quest and quest.raid, nil, ("misfiled %d: a dungeon, not a raid"):format(row.id))
		equal(quest and quest.side, row.side, ("misfiled %d: faction preserved"):format(row.id))
		equal(quest and quest.provider, true, ("misfiled %d: live policy stays in charge"):format(row.id))
	end
	local control = loaded.ns.Data.quests[900153]
	equal(control and control.dungeon, nil, "outdoor control: area 153 stays outdoors")
	equal(control and control.zone, 1420, "outdoor control: area 153 stays in Tirisfal Glades")
	equal(control and control.provider, true, "outdoor control: live policy stays in charge")
end

-- A record one of the 13 that upstream reports under another area already is not forced back to the instance.
do
	local loaded = Load({ [95250] = Quest(4294967373, 85) })
	local quest = loaded.ns.Data.quests[95250]
	equal(quest and quest.zone, 1420, "future upstream correction: keeps its zone")
	equal(quest and quest.dungeon, nil, "future upstream correction: stays outside the dungeon")
	equal(quest and quest.provider, true, "future upstream correction: live policy stays in charge")
end

print(("ruins_of_lordaeron_spec: %d checks passed"):format(checks))
