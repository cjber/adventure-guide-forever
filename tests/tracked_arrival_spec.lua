-- Run from the repository root: luajit tests/tracked_arrival_spec.lua
-- #1025: a chosen, planned tracked journey should start from a new arrival point.
local harness = dofile("tests/harness.lua")

local function equal(actual, expected, label)
	assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local h = harness.load({
	planned = true,
	db = { autoStart = false, maxQuestLevelOffset = 10 },
	charDB = { journey = "tracked" },
	player = { level = 60, faction = "Horde", raceID = 2, classID = 3, map = 1434, x = 0.278, y = 0.771 },
	log = {
		{ id = 94226, title = "Craftsman's Writ: Green Iron Gauntlets", level = 60, complete = true },
		{ id = 2975, title = "The Ogres of Feralas", level = 43, complete = true },
		{ id = 843, title = "Gann's Reclamation", level = 23, complete = true },
	},
	setup = function(host)
		host.watched = { 94226 }
	end,
})

local function First()
	local route = h.ns.Route()
	equal(route.journey, "tracked", "the chosen journey")
	return route.steps[1].map
end

local function Move(map, x, y, event, reloading)
	h.MovePlayer(map, x, y)
	h.fire(event, false, reloading or false)
	h.flush()
end

h.flush()
equal(First(), 1434, "Booty Bay: the writ leads")
Move(1413, 0.45, 0.8, "PLAYER_ENTERING_WORLD")
equal(First(), 1434, "Kalimdor: the only tracked hand-in still leads after the crossing")
for _, id in ipairs({ 2975, 843 }) do
	h.G.C_QuestLog.AddQuestWatch(id)
	h.fire("QUEST_WATCH_LIST_CHANGED", id, true)
end
h.flush()
Move(1444, 0.756, 0.496, "ZONE_CHANGED_NEW_AREA")
equal(First(), 1434, "Feralas: walking into a new zone keeps the held writ")
Move(1413, 0.45, 0.8, "ZONE_CHANGED_NEW_AREA")
Move(1444, 0.756, 0.496, "PLAYER_ENTERING_WORLD", true)
equal(First(), 1434, "Feralas: a /reload is no loading screen into a new zone")
Move(1413, 0.45, 0.8, "ZONE_CHANGED_NEW_AREA")
Move(1444, 0.756, 0.496, "PLAYER_ENTERING_WORLD")
equal(First(), 1444, "Feralas: the nearby hand-in leads after a loading screen")

h.SetCombat(true)
Move(nil, nil, nil, "PLAYER_ENTERING_WORLD")
equal(First(), 1444, "loading: an unknown place keeps the held step")
Move(1413, 0.45, 0.8, "ZONE_CHANGED_NEW_AREA")
equal(First(), 1444, "Barrens: combat keeps the held step")
h.SetCombat(false)
h.flush()
equal(First(), 1413, "Barrens: the full build after combat reorders from the landing")
equal(#h.errors, 0, table.concat(h.errors, "\n"))
print("tracked_arrival_spec: passed")
